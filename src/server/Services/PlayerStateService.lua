--!strict
--[[
	PlayerStateService
	Owns per-match player state (SDD §8.3 / §11.1) and publishes sanitized
	state snapshots to the owning client.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Net = require(ReplicatedStorage.Shared.Net)
local ScoringService = require(script.Parent.ScoringService)

local PlayerStateService = {}

local states: { [number]: any } = {}
local playerRefs: { [number]: Player } = {}

local function newState(player: Player)
	local userId = player.UserId
	local displayName = player.DisplayName

	return {
		userId = userId,
		displayName = displayName,
		health = GameConfig.InitialHealth,
		score = 0,
		streak = 0,
		highestStreak = 0,
		correctAnswers = 0,
		incorrectAnswers = 0,
		unansweredQuestions = 0,
		status = "ALIVE",
		survivalTime = 0,
		currentQuestionId = nil,
		hasAnswered = false,
		recovered = false,
		survivalStartedAt = 0,
	}
end

function PlayerStateService.Create(player: Player)
	states[player.UserId] = newState(player)
	playerRefs[player.UserId] = player
	return states[player.UserId]
end

function PlayerStateService.Get(userId: number)
	return states[userId]
end

function PlayerStateService.GetPlayer(userId: number): Player?
	local player = playerRefs[userId]
	if player and player.Parent then
		return player
	end
	return nil
end

function PlayerStateService.Remove(userId: number)
	states[userId] = nil
	playerRefs[userId] = nil
end

function PlayerStateService.Clear()
	table.clear(states)
	table.clear(playerRefs)
end

function PlayerStateService.All(): { any }
	local list = {}
	for _, state in pairs(states) do
		table.insert(list, state)
	end
	return list
end

function PlayerStateService.AliveCount(): number
	local count = 0
	for _, state in pairs(states) do
		if state.status == "ALIVE" then
			count += 1
		end
	end
	return count
end

function PlayerStateService.MarkSurvivalStart(userId: number, serverNow: number)
	local state = states[userId]
	if state then
		state.survivalStartedAt = serverNow
	end
end

function PlayerStateService.FreezeSurvival(userId: number, serverNow: number)
	local state = states[userId]
	if state and state.status == "ALIVE" then
		state.survivalTime = math.max(0, serverNow - state.survivalStartedAt)
	end
end

function PlayerStateService.Eliminate(userId: number, serverNow: number)
	local state = states[userId]
	if not state then
		return
	end
	state.status = "ELIMINATED"
	state.health = 0
	state.survivalTime = math.max(0, serverNow - state.survivalStartedAt)
end

function PlayerStateService.Heal(userId: number): number
	local state = states[userId]
	if not state then
		return 0
	end
	state.health = math.min(GameConfig.MaxHealth, state.health + 1)
	state.recovered = true
	return state.health
end

-- ---------------------------------------------------------------------------
-- Networking
-- ---------------------------------------------------------------------------

function PlayerStateService.Snapshot(state): any
	return {
		health = state.health,
		maxHealth = GameConfig.MaxHealth,
		score = state.score,
		streak = state.streak,
		multiplier = ScoringService.Multiplier(state.streak),
		status = state.status,
	}
end

function PlayerStateService.Publish(userId: number)
	local state = states[userId]
	local player = PlayerStateService.GetPlayer(userId)
	if not state or not player then
		return
	end

	local remote = Net.get("PlayerStateUpdate")
	if remote then
		remote:FireClient(player, PlayerStateService.Snapshot(state))
	end
end

function PlayerStateService.PublishAll()
	for userId in pairs(states) do
		PlayerStateService.Publish(userId)
	end
end

-- Allow reconnection within a match: when a player rejoins they get a fresh
-- character. Re-register the player reference and republish the state.
function PlayerStateService.Reattach(player: Player)
	local state = states[player.UserId]
	if state then
		playerRefs[player.UserId] = player
		state.displayName = player.DisplayName
		PlayerStateService.Publish(player.UserId)
	end
end

return PlayerStateService
