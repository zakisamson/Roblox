--!strict
--[[
	LobbyService
	Lobby, mode selection and ready queue (Lobby & Mode Selection SDD v1.0).

	The server owns everything that matters:
		* which platform a player is standing on (server-side volume check),
		* per-mode queue state and ready counts,
		* countdown start / cancel / acceleration,
		* queue lock and the roster snapshot handed to MatchService.

	Clients only send RequestReady / RequestUnready intents and render the
	payloads they receive. They never decide that a queue is ready, full or
	locked.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)
local Net = require(ReplicatedStorage.Shared.Net)

local MapBuilder = require(script.Parent.Parent.MapBuilder)
local AnalyticsService = require(script.Parent.AnalyticsService)

local LobbyService = {}

-- ---------------------------------------------------------------------------
-- Queue states (SDD §8.2)
-- ---------------------------------------------------------------------------

local QueueState = {
	WAITING = "WAITING_FOR_PLAYERS",
	COUNTDOWN = "COUNTDOWN",
	LOCKED = "LOCKED",
	DISPATCHING = "DISPATCHING",
	COOLDOWN = "COOLDOWN",
	DISABLED = "DISABLED",
}

-- Player states (SDD §8.1)
local PlayerState = {
	LOBBY = "LOBBY",
	READY = "READY",
	LOCKED = "LOCKED",
	DISPATCHING = "DISPATCHING",
	IN_MATCH = "IN_MATCH",
}

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------

local queues: { [string]: any } = {}
local playerMode: { [number]: string } = {}
local playerState: { [number]: string } = {}
local lastPlatform: { [number]: string? } = {}
local platformExitAt: { [number]: number } = {}
local lastActionAt: { [number]: number } = {}
local lastReason: { [number]: string? } = {}

local zones: { [string]: BasePart } = {}
local signs: { [string]: { [string]: TextLabel } } = {}

local pendingDispatch: any = nil
local matchRunning = false
local started = false
local tickThread: thread? = nil
local lastSignRefresh = 0

-- DevMode helper: when GameConfig.DevAutoReadyMode names a mode, lobby players
-- are placed on that mode platform and queued automatically.
local devAutoMode: string? = nil

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function send(name: string, player: Player, payload: any)
	local remote = Net.get(name)
	if remote then
		remote:FireClient(player, payload)
	end
end

local function broadcast(name: string, payload: any)
	local remote = Net.get(name)
	if remote then
		remote:FireAllClients(payload)
	end
end

local function stateOf(player: Player): string
	return playerState[player.UserId] or PlayerState.LOBBY
end

local function minPlayersFor(modeId: string): number
	return ModeConfig.MinPlayersFor(modeId, GameConfig.DevMode, GameConfig.DevMinPlayers)
end

local function countdownFor(modeId: string, full: boolean): number
	local mode = ModeConfig.Get(modeId)
	if GameConfig.DevMode then
		local value = if full then GameConfig.DevFullQueueCountdown else GameConfig.DevQueueCountdown
		return math.min(if full then mode.fullQueueCountdown else mode.queueCountdown, value)
	end
	return if full then mode.fullQueueCountdown else mode.queueCountdown
end

local function isOverPlatform(zone: BasePart, position: Vector3): boolean
	local localPosition = zone.CFrame:PointToObjectSpace(position)
	local half = zone.Size / 2
	return localPosition.Y >= -half.Y
		and math.abs(localPosition.X) <= half.X
		and math.abs(localPosition.Z) <= half.Z
end

-- Server-side platform validation. The client never tells us where it stands.
local function platformOf(player: Player): string?
	local character = player.Character
	if not character then
		return nil
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		root = character.PrimaryPart
	end
	if not root or not root:IsA("BasePart") then
		return nil
	end

	local position = root.Position
	for _, modeId in ipairs(ModeConfig.Order) do
		local zone = zones[modeId]
		-- Only the horizontal footprint matters. Jumping or flying above a
		-- platform should not count as leaving it.
		if zone and zone.Parent and isOverPlatform(zone, position) then
			return modeId
		end
	end
	return nil
end

-- DevMode only: move a lobby character onto the mode platform so the
-- server-side platform check above can pass without manual walking.
local function placeOnModePlatform(player: Player, modeId: string): boolean
	local zone = zones[modeId]
	local character = player.Character
	if not zone or not zone.Parent or not character then
		return false
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		root = character.PrimaryPart
	end
	if not root or not root:IsA("BasePart") then
		return false
	end

	character:PivotTo(CFrame.new(zone.Position + Vector3.new(0, -zone.Size.Y / 2 + 3, 0)))
	return true
end

local function queueSnapshot(): any
	local snapshot = {}
	for _, modeId in ipairs(ModeConfig.Order) do
		local queue = queues[modeId]
		if queue then
			snapshot[modeId] = {
				state = queue.state,
				readyCount = #queue.players,
				minPlayers = minPlayersFor(modeId),
				maxPlayers = ModeConfig.Get(modeId).maxPlayers,
				deadline = queue.deadline,
			}
		end
	end
	return snapshot
end

local function broadcastQueues()
	broadcast("QueueUpdate", {
		queues = queueSnapshot(),
		matchRunning = matchRunning,
	})
end

-- ---------------------------------------------------------------------------
-- Panels
-- ---------------------------------------------------------------------------

local function buttonFor(player: Player, modeId: string?)
	local userId = player.UserId
	if not modeId then
		return "STEP_ON_PLATFORM", false, "Step onto a mode platform to pick a mode"
	end

	local mode = ModeConfig.Modes[modeId]
	if not mode or not mode.enabled then
		return "UNAVAILABLE", false, "This mode is currently unavailable"
	end

	local queue = queues[modeId]
	if not queue then
		return "UNAVAILABLE", false, "This mode is currently unavailable"
	end

	local active = playerMode[userId]
	if queue.state == QueueState.LOCKED or queue.state == QueueState.DISPATCHING then
		if active == modeId then
			return "STARTING", false, "Roster locked - match is starting"
		end
		return "STARTING", false, "Queue locked - match is starting"
	end

	if active == modeId then
		return "UNREADY", true, lastReason[userId]
	end

	if active then
		local other = ModeConfig.Get(active)
		return "SWITCH", false, `Unready from {other.shortLabel} first`
	end

	if queue.state == QueueState.COOLDOWN then
		return "WAIT", false, "Queue is cooling down after the last match"
	end

	if #queue.players >= mode.maxPlayers then
		return "FULL", false, "Queue is full"
	end

	return "READY", true, lastReason[userId]
end

local function sendPanel(player: Player)
	local onPlatform = platformOf(player)
	local active = playerMode[player.UserId]
	local panelMode = onPlatform or active
	local queue = if panelMode then queues[panelMode] else nil
	local button, canAct, reason = buttonFor(player, panelMode)

	lastPlatform[player.UserId] = onPlatform

	send("ModePanelUpdate", player, {
		modeId = panelMode,
		label = if panelMode then ModeConfig.Modes[panelMode].label else "LOBBY",
		shortLabel = if panelMode then ModeConfig.Modes[panelMode].shortLabel else "",
		description = if panelMode then ModeConfig.Modes[panelMode].description else "Walk onto a platform to choose a mode.",
		accent = if panelMode then ModeConfig.Modes[panelMode].accent else Color3.fromRGB(160, 168, 184),
		onPlatform = onPlatform ~= nil,
		activeMode = active,
		ready = active ~= nil and active == panelMode,
		playerState = stateOf(player),
		queueState = if queue then queue.state else QueueState.DISABLED,
		readyCount = if queue then #queue.players else 0,
		minPlayers = if panelMode then minPlayersFor(panelMode) else 0,
		maxPlayers = if panelMode then ModeConfig.Modes[panelMode].maxPlayers else 0,
		deadline = if queue then queue.deadline else 0,
		button = button,
		canAct = canAct,
		reason = reason,
	})
end

local function sendState(player: Player)
	send("LobbyStateUpdate", player, {
		state = stateOf(player),
		modeId = playerMode[player.UserId],
		reason = lastReason[player.UserId],
	})
end

local function broadcastPanels()
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateOf(player)
		if state ~= PlayerState.IN_MATCH and state ~= PlayerState.LOCKED and state ~= PlayerState.DISPATCHING then
			sendPanel(player)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Signs
-- ---------------------------------------------------------------------------

local function statusLabel(modeId: string): (string, Color3)
	local queue = queues[modeId]
	if not queue then
		return "UNAVAILABLE", Color3.fromRGB(160, 168, 184)
	end

	if queue.state == QueueState.COUNTDOWN then
		local remaining = math.max(0, math.ceil(queue.deadline - now()))
		return `STARTING IN {remaining}`, Color3.fromRGB(120, 200, 255)
	elseif queue.state == QueueState.LOCKED or queue.state == QueueState.DISPATCHING then
		return "STARTING", Color3.fromRGB(120, 200, 255)
	elseif queue.state == QueueState.COOLDOWN then
		return "COOLDOWN", Color3.fromRGB(226, 190, 92)
	elseif #queue.players >= ModeConfig.Get(modeId).maxPlayers then
		return "FULL", Color3.fromRGB(255, 108, 108)
	elseif matchRunning then
		return "MATCH IN PROGRESS", Color3.fromRGB(226, 190, 92)
	elseif #queue.players >= minPlayersFor(modeId) then
		return "QUEUE READY", Color3.fromRGB(86, 220, 140)
	end

	return "WAITING FOR PLAYERS", Color3.fromRGB(160, 168, 184)
end

local function refreshSigns()
	for _, modeId in ipairs(ModeConfig.Order) do
		local sign = signs[modeId]
		local queue = queues[modeId]
		if sign and queue then
			sign.count.Text = string.format(
				"%d / %d READY · MIN %d",
				#queue.players,
				ModeConfig.Get(modeId).maxPlayers,
				minPlayersFor(modeId)
			)
			local text, color = statusLabel(modeId)
			sign.status.Text = text
			sign.status.TextColor3 = color
		end
	end
end

-- ---------------------------------------------------------------------------
-- Queue engine
-- ---------------------------------------------------------------------------

local function removeFromQueue(modeId: string, player: Player)
	local queue = queues[modeId]
	if not queue then
		return
	end
	for index, queued in ipairs(queue.players) do
		if queued == player then
			table.remove(queue.players, index)
			return
		end
	end
end

local function evaluateQueue(modeId: string)
	local queue = queues[modeId]
	if not queue then
		return
	end
	if
		queue.state == QueueState.LOCKED
		or queue.state == QueueState.DISPATCHING
		or queue.state == QueueState.COOLDOWN
	then
		return
	end

	local mode = ModeConfig.Get(modeId)
	if not mode.enabled then
		queue.state = QueueState.DISABLED
		queue.deadline = 0
		return
	end

	local count = #queue.players
	local minPlayers = minPlayersFor(modeId)

	if count < minPlayers then
		if queue.state == QueueState.COUNTDOWN then
			AnalyticsService.RecordLobbyEvent("QueueCountdownCancelled", modeId)
		end
		queue.state = QueueState.WAITING
		queue.deadline = 0
		return
	end

	-- Only one match may run per server. A queue can still fill up while the
	-- current match plays, but its countdown does not start yet.
	if matchRunning then
		queue.state = QueueState.WAITING
		queue.deadline = 0
		return
	end

	local full = count >= mode.maxPlayers
	if queue.state ~= QueueState.COUNTDOWN then
		queue.state = QueueState.COUNTDOWN
		queue.full = full
		queue.deadline = now() + countdownFor(modeId, full)
		AnalyticsService.RecordLobbyEvent("QueueCountdownStarted", modeId)
	elseif full and not queue.full then
		queue.full = true
		local fullDeadline = now() + countdownFor(modeId, true)
		if queue.deadline > fullDeadline then
			queue.deadline = fullDeadline
		end
	elseif not full and queue.full then
		-- SDD §7.7: dropping below maximum restarts the normal countdown so
		-- the behaviour stays consistent and easy to test.
		queue.full = false
		queue.deadline = now() + countdownFor(modeId, false)
	elseif not full and queue.deadline <= 0 then
		queue.deadline = now() + countdownFor(modeId, false)
	end
end

local function lockQueue(modeId: string)
	local queue = queues[modeId]
	if not queue then
		return
	end

	local mode = ModeConfig.Get(modeId)
	local roster = {}
	for _, player in ipairs(queue.players) do
		if player.Parent and #roster < mode.maxPlayers then
			table.insert(roster, player)
		end
	end

	if #roster < minPlayersFor(modeId) then
		-- Do not mutate player state before the roster is known to be valid.
		evaluateQueue(modeId)
		return
	end

	for _, player in ipairs(roster) do
		playerState[player.UserId] = PlayerState.LOCKED
	end

	queue.state = QueueState.LOCKED
	queue.deadline = 0
	queue.lockedRoster = roster
	queue.state = QueueState.DISPATCHING
	pendingDispatch = { modeId = modeId, roster = roster }

	AnalyticsService.RecordLobbyEvent("QueueLocked", modeId)
	AnalyticsService.RecordLobbyEvent("MatchDispatchStarted", modeId)

	broadcastQueues()
	broadcastPanels()
	refreshSigns()
end

-- Removes a player from the queue without a client request (platform exit,
-- character reset, disconnect).
local function dropFromQueue(player: Player, reason: string?)
	platformExitAt[player.UserId] = nil
	local modeId = playerMode[player.UserId]
	if not modeId then
		return
	end

	local queue = queues[modeId]
	if queue and (queue.state == QueueState.LOCKED or queue.state == QueueState.DISPATCHING) then
		return
	end

	removeFromQueue(modeId, player)
	playerMode[player.UserId] = nil
	playerState[player.UserId] = PlayerState.LOBBY
	lastReason[player.UserId] = reason

	evaluateQueue(modeId)
	AnalyticsService.RecordLobbyEvent("QueueUnready", modeId)
	broadcastQueues()
	broadcastPanels()
	refreshSigns()

	local current = Players:GetPlayerByUserId(player.UserId)
	if current then
		sendPanel(current)
		sendState(current)
	end
end

-- ---------------------------------------------------------------------------
-- Client requests
-- ---------------------------------------------------------------------------

local function acceptsRequest(player: Player): boolean
	if not player.Parent then
		return false
	end

	local last = lastActionAt[player.UserId] or 0
	if os.clock() - last < GameConfig.LobbyActionCooldown then
		return false
	end
	lastActionAt[player.UserId] = os.clock()
	return true
end

local function reject(player: Player, modeId: string?, reason: string)
	lastReason[player.UserId] = reason
	sendPanel(player)
	sendState(player)
end

-- Shared join path for a client READY request and for dev auto-ready.
-- Validates the same rules either way: mode enabled, player physically on the
-- mode platform, not already queued, and the queue accepting players.
local function joinQueue(player: Player, modeId: string): (boolean, string?)
	local mode = ModeConfig.Get(modeId)
	if not mode.enabled then
		return false, "This mode is unavailable"
	end

	-- SDD §7.3.4: server validates the player is actually on the platform.
	if platformOf(player) ~= modeId then
		return false, `Stand on the {mode.shortLabel} platform to ready up`
	end

	if playerMode[player.UserId] then
		return false, "You are already in another queue"
	end

	local queue = queues[modeId]
	if not queue then
		return false, "This mode is unavailable"
	end

	if
		queue.state == QueueState.LOCKED
		or queue.state == QueueState.DISPATCHING
		or queue.state == QueueState.COOLDOWN
	then
		return false, "Queue is locked - wait for the next round"
	end

	if #queue.players >= mode.maxPlayers then
		return false, "Queue is full"
	end

	table.insert(queue.players, player)
	playerMode[player.UserId] = modeId
	playerState[player.UserId] = PlayerState.READY
	platformExitAt[player.UserId] = nil
	lastReason[player.UserId] = nil

	evaluateQueue(modeId)
	AnalyticsService.RecordLobbyEvent("QueueReady", modeId)

	broadcastQueues()
	broadcastPanels()
	refreshSigns()
	return true, nil
end

function LobbyService.HandleReady(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	if not acceptsRequest(player) then
		return
	end

	local modeId = payload.modeId
	if not ModeConfig.IsValid(modeId) then
		reject(player, nil, "Unknown mode")
		return
	end
	modeId = ModeConfig.Resolve(modeId) or modeId

	local state = stateOf(player)
	if state ~= PlayerState.LOBBY then
		reject(player, modeId, "You are already queued or in a match")
		return
	end

	local joined, reason = joinQueue(player, modeId)
	if not joined then
		reject(player, modeId, reason or "Unable to queue right now")
	end
end

function LobbyService.HandleUnready(player: Player, payload: any)
	if not acceptsRequest(player) then
		return
	end

	local requested = if typeof(payload) == "table" then payload.modeId else nil
	if type(requested) == "string" then
		requested = ModeConfig.Resolve(requested) or requested
	end
	local modeId = playerMode[player.UserId]
	if not modeId then
		reject(player, if ModeConfig.IsValid(requested) then requested else nil, "You are not in a queue")
		return
	end

	if requested and requested ~= modeId then
		reject(player, modeId, "You are queued for a different mode")
		return
	end

	local queue = queues[modeId]
	if queue and (queue.state == QueueState.LOCKED or queue.state == QueueState.DISPATCHING) then
		reject(player, modeId, "Roster is locked")
		return
	end

	dropFromQueue(player, nil)
end

-- ---------------------------------------------------------------------------
-- Match hand-off
-- ---------------------------------------------------------------------------

-- Called by MatchService's cycle: returns one locked roster at a time.
function LobbyService.TakeDispatch(): (string?, { Player })
	if pendingDispatch then
		local dispatch = pendingDispatch
		pendingDispatch = nil
		return dispatch.modeId, dispatch.roster
	end
	return nil, {}
end

function LobbyService.ConfirmDispatch(modeId: string, roster: { Player })
	matchRunning = true
	for _, player in ipairs(roster) do
		playerState[player.UserId] = PlayerState.IN_MATCH
		playerMode[player.UserId] = nil
		lastPlatform[player.UserId] = nil
		platformExitAt[player.UserId] = nil
		if player.Parent then
			sendState(player)
		end
	end

	local queue = queues[modeId]
	if queue then
		queue.state = QueueState.DISPATCHING
	end

	AnalyticsService.RecordLobbyEvent("MatchDispatchSucceeded", modeId)
	broadcastQueues()
	refreshSigns()
end

function LobbyService.FailDispatch(modeId: string, roster: { Player })
	matchRunning = false
	pendingDispatch = nil

	for _, player in ipairs(roster) do
		playerState[player.UserId] = PlayerState.LOBBY
		playerMode[player.UserId] = nil
		if player.Parent then
			sendState(player)
			sendPanel(player)
		end
	end

	local queue = queues[modeId]
	if queue then
		table.clear(queue.players)
		queue.lockedRoster = nil
		queue.state = if ModeConfig.Get(modeId).enabled then QueueState.WAITING else QueueState.DISABLED
		queue.deadline = 0
	end

	-- Other modes were paused while this dispatch was in flight.
	for _, otherModeId in ipairs(ModeConfig.Order) do
		if otherModeId ~= modeId then
			local other = queues[otherModeId]
			if other and other.state ~= QueueState.DISABLED then
				evaluateQueue(otherModeId)
			end
		end
	end

	AnalyticsService.RecordLobbyEvent("MatchDispatchFailed", modeId)
	broadcastQueues()
	broadcastPanels()
	refreshSigns()
end

function LobbyService.OnPlayerEliminated(player: Player)
	if playerState[player.UserId] ~= PlayerState.IN_MATCH then
		return
	end

	-- The player is back in the lobby physically (MatchService teleports them)
	-- and may queue again while the current match continues.
	playerState[player.UserId] = PlayerState.LOBBY
	playerMode[player.UserId] = nil
	lastPlatform[player.UserId] = nil
	platformExitAt[player.UserId] = nil
	lastReason[player.UserId] = "Eliminated - you can queue again from a platform"

	if player.Parent then
		sendState(player)
		sendPanel(player)
	end
	broadcastQueues()
	refreshSigns()
end

function LobbyService.OnMatchEnd(roster: { Player })
	matchRunning = false

	-- The roster snapshot is separate from queue.players, and playerMode is
	-- cleared at dispatch. Remove every participant explicitly from every
	-- queue so an old roster entry can never re-enter the next countdown.
	for _, player in ipairs(roster) do
		for _, modeId in ipairs(ModeConfig.Order) do
			local queue = queues[modeId]
			if queue then
				for index = #queue.players, 1, -1 do
					if queue.players[index] == player then
						table.remove(queue.players, index)
					end
				end
			end
		end

		playerMode[player.UserId] = nil
		if
			playerState[player.UserId] == PlayerState.IN_MATCH
			or playerState[player.UserId] == PlayerState.LOCKED
			or playerState[player.UserId] == PlayerState.DISPATCHING
			or playerState[player.UserId] == PlayerState.READY
		then
			playerState[player.UserId] = PlayerState.LOBBY
		end
		lastPlatform[player.UserId] = nil
		platformExitAt[player.UserId] = nil
		lastReason[player.UserId] = nil
		if player.Parent then
			sendPanel(player)
			sendState(player)
		end
	end

	-- Only the dispatched queue enters cooldown. Players who queued for it
	-- after the roster was locked are preserved for the next countdown.
	for _, modeId in ipairs(ModeConfig.Order) do
		local queue = queues[modeId]
		if queue then
			if queue.state == QueueState.LOCKED or queue.state == QueueState.DISPATCHING then
				queue.lockedRoster = nil
				queue.deadline = 0
				queue.full = false
				queue.state = if ModeConfig.Get(modeId).enabled then QueueState.COOLDOWN else QueueState.DISABLED
				queue.cooldownUntil = now() + GameConfig.QueueCooldown
			elseif queue.state ~= QueueState.DISABLED then
				evaluateQueue(modeId)
			end
		end
	end

	broadcastQueues()
	broadcastPanels()
	refreshSigns()
end

function LobbyService.HandlePlayerRemoving(player: Player)
	if playerMode[player.UserId] then
		removeFromQueue(playerMode[player.UserId], player)
		evaluateQueue(playerMode[player.UserId])
	end

	playerMode[player.UserId] = nil
	playerState[player.UserId] = nil
	lastPlatform[player.UserId] = nil
	platformExitAt[player.UserId] = nil
	lastActionAt[player.UserId] = nil
	lastReason[player.UserId] = nil

	broadcastQueues()
	broadcastPanels()
	refreshSigns()
end

-- ---------------------------------------------------------------------------
-- Reads for MatchService
-- ---------------------------------------------------------------------------

function LobbyService.GetMinPlayers(modeId: string): number
	return minPlayersFor(modeId)
end

function LobbyService.GetQueueState(modeId: string): string?
	local queue = queues[modeId]
	return queue and queue.state
end

function LobbyService.GetReadyCount(modeId: string): number
	local queue = queues[modeId]
	return if queue then #queue.players else 0
end

function LobbyService.GetPlayerMode(player: Player): string?
	return playerMode[player.UserId]
end

function LobbyService.IsMatchRunning(): boolean
	return matchRunning
end

function LobbyService.SendSnapshot(player: Player)
	local state = stateOf(player)
	sendState(player)
	broadcastQueues()
	if state ~= PlayerState.IN_MATCH then
		sendPanel(player)
	end
end

-- ---------------------------------------------------------------------------
-- Tick loop
-- ---------------------------------------------------------------------------

local function tick()
	for _, player in ipairs(Players:GetPlayers()) do
		local state = stateOf(player)
		if state == PlayerState.LOBBY or state == PlayerState.READY then
			local onPlatform = platformOf(player)
			if onPlatform ~= lastPlatform[player.UserId] then
				sendPanel(player)
			end

			-- A short exit (such as a movement/physics correction) is tolerated.
			-- Leaving for the full grace period removes the player before lock.
			-- The roster is frozen after the lock.
			local modeId = playerMode[player.UserId]
			if state == PlayerState.READY and modeId then
				if onPlatform == modeId then
					platformExitAt[player.UserId] = nil
				elseif onPlatform ~= nil then
					-- Landing on another mode platform is an intentional switch,
					-- not a brief detection gap, so unready immediately.
					dropFromQueue(player, "You moved to another platform - removed from the queue")
				else
					local exitedAt = platformExitAt[player.UserId]
					if not exitedAt then
						platformExitAt[player.UserId] = now()
					elseif now() - exitedAt >= GameConfig.LobbyPlatformExitGrace then
						dropFromQueue(player, "You left the platform - removed from the queue")
					end
				end
			else
				platformExitAt[player.UserId] = nil
			end
		end
	end

	-- DevMode auto-ready: keep lobby players on the target platform and in its
	-- queue so a playtest starts without pressing READY. It reuses the same
	-- server-side validation as a manual request.
	local autoMode = devAutoMode
	if autoMode then
		for _, player in ipairs(Players:GetPlayers()) do
			if stateOf(player) == PlayerState.LOBBY then
				if platformOf(player) ~= autoMode then
					placeOnModePlatform(player, autoMode)
				else
					local queue = queues[autoMode]
					if queue and queue.state == QueueState.WAITING then
						joinQueue(player, autoMode)
					end
				end
			end
		end
	end

	for _, modeId in ipairs(ModeConfig.Order) do
		local queue = queues[modeId]
		if queue then
			if queue.state == QueueState.COUNTDOWN and queue.deadline > 0 and now() >= queue.deadline then
				lockQueue(modeId)
			elseif queue.state == QueueState.COOLDOWN and now() >= (queue.cooldownUntil or 0) then
				queue.state = if ModeConfig.Get(modeId).enabled then QueueState.WAITING else QueueState.DISABLED
				queue.deadline = 0
				evaluateQueue(modeId)
				broadcastQueues()
			end
		end
	end

	if now() - lastSignRefresh >= 1 then
		lastSignRefresh = now()
		refreshSigns()
	end
end

function LobbyService.Start()
	if started then
		return
	end
	started = true

	zones = MapBuilder.GetModeZones()
	signs = MapBuilder.GetModeSigns()

	local configured = GameConfig.DevAutoReadyMode
	devAutoMode = nil
	if GameConfig.DevMode and type(configured) == "string" then
		local resolved = ModeConfig.Resolve(configured)
		if resolved and ModeConfig.Get(resolved).enabled then
			devAutoMode = resolved
		end
	end
	local autoMode = devAutoMode
	if autoMode then
		print(`[LobbyService] Dev auto-ready enabled for {autoMode}; READY is not required`)
	end

	for _, modeId in ipairs(ModeConfig.Order) do
		local mode = ModeConfig.Get(modeId)
		queues[modeId] = {
			state = if mode.enabled then QueueState.WAITING else QueueState.DISABLED,
			players = {},
			deadline = 0,
			cooldownUntil = 0,
			full = false,
		}
	end

	local function bindPlayer(player: Player)
		playerState[player.UserId] = PlayerState.LOBBY
		lastReason[player.UserId] = nil

		player.CharacterAdded:Connect(function()
			task.wait(0.2)
			if playerState[player.UserId] == PlayerState.READY then
				dropFromQueue(player, "Character reset - removed from the queue")
			end
			platformExitAt[player.UserId] = nil
			lastPlatform[player.UserId] = nil
			if player.Parent then
				sendPanel(player)
			end
		end)

		task.spawn(function()
			task.wait(0.5)
			if player.Parent then
				LobbyService.SendSnapshot(player)
			end
		end)
	end

	for _, player in ipairs(Players:GetPlayers()) do
		bindPlayer(player)
	end

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(LobbyService.HandlePlayerRemoving)

	-- The sign boards only exist after MapBuilder.Build(); refresh once so
	-- they show 0 / max before the first score change.
	refreshSigns()

	tickThread = task.spawn(function()
		while started do
			local ok, err = pcall(tick)
			if not ok then
				warn(`[LobbyService] Tick error: {err}`)
			end
			task.wait(GameConfig.QueueTick)
		end
	end)
end

function LobbyService.Stop()
	started = false
	if tickThread then
		task.cancel(tickThread)
		tickThread = nil
	end
end

return LobbyService
