--!strict
--[[
	RankedRace/RankedRaceService
	Server-authoritative Ranked Race match (PRD v1.0).

	The service owns:
		* player race state and independent question cycles,
		* server deadlines and first-answer validation,
		* movement, escape requirements, elimination and winner selection,
		* power-up activation and shared Global Debuff counter,
		* results and lobby return.

	Clients only send SubmitAnswer / UsePowerup intents. Position, platform
	state, answer keys, deadlines and winners never come from the client.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.RankedRaceConfig)
local RankedRaceMath = require(ReplicatedStorage.Shared.RankedRaceMath)
local Net = require(ReplicatedStorage.Shared.Net)

local MapBuilder = require(script.Parent.Parent.MapBuilder)
local LobbyService = require(script.Parent.Parent.Services.LobbyService)
local DataService = require(script.Parent.Parent.Services.DataService)
local RewardService = require(script.Parent.Parent.Services.RewardService)
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)

local MapService = require(script.Parent.MapService)
local QuestionService = require(script.Parent.QuestionService)
local EffectService = require(script.Parent.EffectService)
local DailyPowerups = require(script.Parent.DailyPowerups)
local PurchasedPowerups = require(script.Parent.PurchasedPowerups)
local ProductService = require(script.Parent.Parent.Services.ProductService)

local RankedRaceService = {}

local State = {
	STARTING = "STARTING",
	RUNNING = "RUNNING",
	RESULTS = "RESULTS",
	DONE = "DONE",
}

local active = false
local phase = "WAITING"
local matchId = ""
local matchGeneration = 0
local matchStartedAt = 0
local matchEnding = false
local endReason: string? = nil
local winnerUserId: number? = nil
local resultsDeadline = 0
local initialParticipantCount = 0

local raceStates: { [number]: any } = {}
local raceOrder: { any } = {}
local participants: { Player } = {}

local answerRate: { [number]: number } = {}
local powerupRate: { [number]: number } = {}
local seenRequests: { [number]: { [string]: number } } = {}
-- What a player tried to use when they were offered a Robux purchase.
local purchaseIntents: { [number]: { kind: string, targetUserId: number?, at: number } } = {}
local questionSequence = 0
local lastThreshold = 0

local finishMatch: (any?, string) -> ()
local eliminateState: (any, string, string?) -> ()

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function log(message: string)
	if Config.Logging then
		print(`[RankedRace] {message}`)
	end
end

local function isString(value: any, maxLength: number?): boolean
	return type(value) == "string"
		and #value > 0
		and #value <= (maxLength or Config.Security.MaxStringLength)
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

local function stateOf(player: Player): any?
	return raceStates[player.UserId]
end

local function statusRank(status: string): number
	if status == "Finished" then
		return 3
	elseif status == "Racing" then
		return 2
	elseif status == "Eliminated" then
		return 1
	end
	return 0
end

-- ---------------------------------------------------------------------------
-- Networking snapshots
-- ---------------------------------------------------------------------------

local function makeRacePayload(): any
	local playerList = {}
	for _, state in ipairs(raceOrder) do
		table.insert(playerList, {
			userId = state.userId,
			name = state.name,
			position = state.position,
			status = state.status,
			escapeRequired = state.escapeRequired == true,
			isWinner = state.userId == winnerUserId,
			connected = state.player ~= nil,
		})
	end

	table.sort(playerList, function(a, b)
		if a.position ~= b.position then
			return a.position > b.position
		end
		if statusRank(a.status) ~= statusRank(b.status) then
			return statusRank(a.status) > statusRank(b.status)
		end
		return a.userId < b.userId
	end)

	return {
		matchId = matchId,
		phase = phase,
		serverNow = now(),
		finishPosition = Config.TrackLength,
		globalPeak = MapService.GetGlobalPeak(),
		destructionThreshold = MapService.GetThreshold(),
		platforms = MapService.GetPlatformArray(),
		players = playerList,
		winnerUserId = winnerUserId,
		endReason = endReason,
		resultsDeadline = resultsDeadline,
	}
end

local function sendRaceState(state: any)
	if not state or not state.player or not state.player.Parent or state.returned then
		return
	end
	send("RankedRaceState", state.player, makeRacePayload())
end

local function broadcastRaceState()
	for _, state in ipairs(raceOrder) do
		if state.player and state.player.Parent and not state.returned then
			send("RankedRaceState", state.player, makeRacePayload())
		end
	end
end

local function makePowerupPayload(state: any): any
	local daily = DailyPowerups.Remaining(state.player)
	local purchased = PurchasedPowerups.Remaining(state.player)
	local global = EffectService.GlobalSnapshot()
	local pending = EffectService.PendingCounts(state.userId)
	local targets = {}

	for _, other in ipairs(raceOrder) do
		if other ~= state and other.status == "Racing" and other.player and other.player.Parent then
			table.insert(targets, {
				userId = other.userId,
				name = other.name,
				position = other.position,
			})
		end
	end

	-- Effects already attached to the open question (display only).
	local activeEffects = {}
	local question = state.activeQuestion
	if question and question.status == "Issued" then
		for _, effect in ipairs(question.effects) do
			table.insert(activeEffects, { kind = effect.kind, modifier = effect.modifier })
		end
	end

	return {
		-- Usable now: today's free ones plus bought ones. The global pool below still applies.
		selfBuff = daily.SelfBuff + purchased.SelfBuff,
		targetedDebuff = daily.TargetedDebuff + purchased.TargetedDebuff,
		globalDebuff = daily.GlobalDebuff + purchased.GlobalDebuff,
		purchased = purchased,
		dailyResetAt = DailyPowerups.NextResetAt(),
		activeEffects = activeEffects,
		pendingEffects = EffectService.PendingByKind(state.userId),
		globalCharges = global.charges,
		globalMaxCharges = global.maxCharges,
		globalCooldownEndsAt = global.cooldownEndsAt,
		globalCooldownRemaining = EffectService.GlobalCooldownRemaining(),
		pendingSelf = pending.self,
		pendingDebuff = pending.debuff,
		serverNow = now(),
		targets = targets,
	}
end

local function sendPowerupState(state: any)
	if
		not state
		or not state.player
		or not state.player.Parent
		or state.returned
		or state.status ~= "Racing"
	then
		return
	end
	send("RankedRacePowerupState", state.player, makePowerupPayload(state))
end

local function broadcastPowerupStates()
	for _, state in ipairs(raceOrder) do
		if state.status == "Racing" then
			sendPowerupState(state)
		end
	end
end

local function sendLifecycle(state: any, eventPhase: string, extra: any?)
	if not state or not state.player or not state.player.Parent or state.returned then
		return
	end
	local payload = {
		state = eventPhase,
		matchId = matchId,
		mode = "RankedRace",
		serverNow = now(),
	}
	if extra then
		for key, value in pairs(extra) do
			payload[key] = value
		end
	end
	send("RankedRaceLifecycle", state.player, payload)
end

local function broadcastLifecycle(eventPhase: string, extra: any?)
	for _, state in ipairs(raceOrder) do
		sendLifecycle(state, eventPhase, extra)
	end
end

local function sendEventTo(state: any, payload: any)
	if state and state.player and state.player.Parent and not state.returned then
		send("RankedRaceEvent", state.player, payload)
	end
end

local function broadcastEvent(payload: any)
	for _, state in ipairs(raceOrder) do
		sendEventTo(state, payload)
	end
end

-- ---------------------------------------------------------------------------
-- Character placement
-- ---------------------------------------------------------------------------

local function waitForCharacter(player: Player, timeout: number): Model?
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		local character = player.Character
		if character and character.PrimaryPart then
			return character
		end
		task.wait(0.08)
	end
	return player.Character
end

local function rootOf(character: Model?): BasePart?
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	if character.PrimaryPart and character.PrimaryPart:IsA("BasePart") then
		return character.PrimaryPart
	end
	return nil
end

local function humanoidOf(character: Model?): Humanoid?
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function lockCharacter(state: any)
	local player = state.player
	if not player or not player.Parent then
		return
	end
	task.spawn(function()
		local character = waitForCharacter(player, 4)
		if not character then
			return
		end
		if state.returned or (state.status ~= "Racing" and state.status ~= "Finished") then
			return
		end
		local humanoid = humanoidOf(character)
		if humanoid then
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			humanoid.UseJumpPower = true
			humanoid.PlatformStand = false
		end
		local root = rootOf(character)
		if root then
			root.Anchored = true
		end
		local target = MapService.GetSpawnCFrame(state.position, state.slot)
		character:PivotTo(target)
		if root then
			root.CFrame = target
		end
		log(string.format(
			"placed user=%d at node %d (%.1f, %.1f)",
			state.userId,
			state.position,
			target.Position.X,
			target.Position.Z
		))
	end)
end

local function dropCharacter(state: any)
	local player = state.player
	if not player then
		return
	end
	local character = player.Character
	local root = rootOf(character)
	if not root then
		return
	end
	root.Anchored = false
	root.AssemblyLinearVelocity = Vector3.new(0, -55, 0)
	local humanoid = humanoidOf(character)
	if humanoid then
		humanoid.PlatformStand = true
	end
end

local function returnToLobby(state: any)
	local player = state.player
	if not player or not player.Parent then
		return
	end
	state.returned = true

	local character = waitForCharacter(player, 4)
	if character then
		local root = rootOf(character)
		if root then
			root.Anchored = false
		end
		local humanoid = humanoidOf(character)
		if humanoid then
			humanoid.WalkSpeed = 16
			humanoid.JumpPower = 50
			humanoid.UseJumpPower = true
			humanoid.PlatformStand = false
		end
		local lobby = MapBuilder.GetLobbySpawn()
		if lobby then
			character:PivotTo(lobby.CFrame * CFrame.new(0, 4, 0))
		end
	end

	send("RankedRaceLifecycle", player, {
		state = "EXIT",
		matchId = matchId,
		mode = "RankedRace",
		reason = state.status,
		serverNow = now(),
	})
end

function RankedRaceService.PlaceCharacter(player: Player)
	local state = stateOf(player)
	if not active or not state then
		return
	end

	if state.status == "Racing" or state.status == "Finished" then
		lockCharacter(state)
	elseif state.status == "Eliminated" then
		local character = player.Character
		local root = rootOf(character)
		if root then
			root.Anchored = false
		end
	end
end

function RankedRaceService.IsParticipant(player: Player): boolean
	local state = raceStates[player.UserId]
	return active and state ~= nil and not state.returned
end

-- ---------------------------------------------------------------------------
-- Questions
-- ---------------------------------------------------------------------------

local function effectSummary(effects: { any }): { any }
	local summary = {}
	for _, effect in ipairs(effects) do
		table.insert(summary, {
			kind = effect.kind,
			modifier = effect.modifier,
		})
	end
	return summary
end

local function sendQuestion(state: any, question: any)
	send("RankedRaceQuestion", state.player, {
		questionId = question.id,
		statement = question.statement,
		category = question.category,
		position = question.positionAtIssue,
		duration = question.duration,
		issuedAt = question.issuedAt,
		expiresAt = question.expiresAt,
		escapeRequired = state.escapeRequired == true,
		modifiers = effectSummary(question.effects),
		serverNow = now(),
	})
end

local function issueQuestion(state: any): any?
	if phase ~= State.RUNNING or state.status ~= "Racing" then
		return nil
	end

	local picked = QuestionService.Pick(state.userId)
	if not picked then
		return nil
	end

	local position = state.position
	local duration = RankedRaceMath.TimerDurationFor(position, Config.AnswerTimers, 3)
	if duration <= 0 then
		duration = 3
	end

	local issuedAt = now()
	questionSequence += 1
	local question = {
		id = string.format("%s:%d:%d", matchId, state.userId, questionSequence),
		questionId = picked.id,
		statement = picked.statement,
		category = picked.category,
		correctAnswer = picked.answer,
		explanation = picked.explanation,
		positionAtIssue = position,
		penaltyZoneLate = RankedRaceMath.IsLatePenaltyPosition(position, Config.Movement),
		issuedAt = issuedAt,
		expiresAt = issuedAt + duration,
		duration = duration,
		status = "Issued",
		answer = nil,
		answeredAt = nil,
		effects = {},
		selfAttached = false,
		debuffAttached = false,
	}

	local selfEvent = EffectService.TakeSelf(state.userId)
	if selfEvent then
		question.selfAttached = true
		table.insert(question.effects, selfEvent)
	end
	local debuffEvent = EffectService.TakeDebuff(state.userId)
	if debuffEvent then
		question.debuffAttached = true
		table.insert(question.effects, debuffEvent)
	end

	state.activeQuestion = question
	sendQuestion(state, question)
	-- Queued effects may have just moved onto this question; refresh the client's counts.
	sendPowerupState(state)
	log(
		string.format(
			"question issued user=%d pos=%d duration=%.2f penaltyLate=%s effects=%d",
			state.userId,
			position,
			duration,
			tostring(question.penaltyZoneLate),
			#question.effects
		)
	)
	return question
end

local function applyCorrectProgress(state: any)
	state.correct += 1
	state.correctStreak += 1
	state.highestStreak = math.max(state.highestStreak, state.correctStreak)
end

local function applyWrongProgress(state: any, timedOut: boolean)
	state.wrong += 1
	state.correctStreak = 0
	if timedOut then
		state.timeouts += 1
	end
end

local function resolveQuestion(state: any, question: any)
	if not question or question.status ~= "Issued" then
		return
	end
	question.status = "Resolving"

	local accepted = question.answer ~= nil
		and question.answeredAt ~= nil
		and question.answeredAt <= question.expiresAt
	local isCorrect = accepted and question.answer == question.correctAnswer
	local timedOut = not accepted

	local modifier = RankedRaceMath.SumModifiers(question.effects)
	local baseMovement = RankedRaceMath.BaseMovement(
		isCorrect,
		question.penaltyZoneLate,
		Config.Movement
	)
	local finalMovement = RankedRaceMath.FinalMovement(baseMovement, modifier)
	local fromPosition = state.position
	local targetPosition = RankedRaceMath.NextPosition(fromPosition, finalMovement, Config.TrackLength)
	local landingState = MapService.GetPlatformState(targetPosition)

	local wasEscaping = state.escapeRequired == true
	local escapeOpportunities = if wasEscaping
		then state.escapeQuestionsRemaining
		else Config.Platform.UnstableEscapeQuestions
	local landing = RankedRaceMath.ResolveLanding(
		wasEscaping,
		landingState,
		targetPosition,
		Config.TrackLength,
		escapeOpportunities
	)
	local eliminated = landing.eliminated
	local reachedFinish = landing.reachedFinish

	if isCorrect then
		applyCorrectProgress(state)
	else
		applyWrongProgress(state, timedOut)
	end

	state.activeQuestion = nil
	question.status = "Resolved"

	local feedback = {
		questionId = question.id,
		isCorrect = isCorrect,
		timedOut = timedOut,
		correctAnswer = question.correctAnswer,
		explanation = question.explanation,
		baseMovement = baseMovement,
		modifier = modifier,
		finalMovement = finalMovement,
		fromPosition = fromPosition,
		targetPosition = targetPosition,
		landingState = landingState,
		eliminated = eliminated,
		reachedFinish = reachedFinish,
		escapeRequired = false,
		escapeCleared = landing.escapeCleared,
	}

	log(
		string.format(
			"resolved user=%d correct=%s timeout=%s move=%d (%d%+d) %d->%d landing=%s",
			state.userId,
			tostring(isCorrect),
			tostring(timedOut),
			finalMovement,
			baseMovement,
			modifier,
			fromPosition,
			targetPosition,
			landingState
		)
	)

	if eliminated then
		feedback.eliminated = true
		feedback.reason = landing.reason or "LANDING_INVALID"
		feedback.escapeRequired = false
		send("RankedRaceFeedback", state.player, feedback)
		eliminateState(state, feedback.reason, question.explanation)
		return
	end

	if reachedFinish then
		state.position = Config.TrackLength
		state.status = "Finished"
		state.finishedAt = now()
		state.winReason = "FIRST_TO_FINISH"
		lockCharacter(state)
		feedback.reachedFinish = true
		send("RankedRaceFeedback", state.player, feedback)

		-- Finish is claimed before platform destruction caused by the peak.
		MapService.SetProgressPeak(Config.TrackLength)
		broadcastRaceState()
		finishMatch(state, "FIRST_TO_FINISH")
		return
	end

	state.position = targetPosition
	state.escapeRequired = landing.escapeRequired
	state.escapeQuestionsRemaining = landing.escapeQuestionsRemaining
	lockCharacter(state)
	feedback.escapeRequired = state.escapeRequired == true

	local previousThreshold = MapService.GetThreshold()
	local threshold = MapService.SetProgressPeak(state.position)
	if threshold > previousThreshold then
		local positions = {}
		for position = previousThreshold, threshold - 1 do
			table.insert(positions, position)
		end
		broadcastEvent({
			kind = "PlatformWarning",
			threshold = threshold,
			globalPeak = MapService.GetGlobalPeak(),
			positions = positions,
		})
	end
	lastThreshold = threshold

	send("RankedRaceFeedback", state.player, feedback)
	broadcastRaceState()
	broadcastPowerupStates()
end

-- ---------------------------------------------------------------------------
-- Elimination / match end
-- ---------------------------------------------------------------------------

local function invalidateQuestion(state: any)
	local question = state.activeQuestion
	if question and question.status == "Issued" then
		question.status = "Invalidated"
	end
	state.activeQuestion = nil
end

local function countRacing(): number
	local count = 0
	for _, state in ipairs(raceOrder) do
		if state.status == "Racing" then
			count += 1
		end
	end
	return count
end

local function racingStates(): { any }
	local list = {}
	for _, state in ipairs(raceOrder) do
		if state.status == "Racing" then
			table.insert(list, state)
		end
	end
	return list
end

finishMatch = function(winner: any?, reason: string)
	if matchEnding then
		return
	end
	matchEnding = true
	phase = State.RESULTS
	endReason = reason
	winnerUserId = if winner then winner.userId else nil

	if winner then
		winner.status = "Finished"
		winner.finishedAt = winner.finishedAt or now()
		winner.winReason = reason
	end

	for _, state in ipairs(raceOrder) do
		invalidateQuestion(state)
	end

	resultsDeadline = now() + Config.Match.ResultsDuration
	broadcastLifecycle("RESULTS", {
		winnerUserId = winnerUserId,
		endReason = reason,
		resultsDeadline = resultsDeadline,
	})

	local results = RankedRaceService.BuildResults()
	for _, state in ipairs(raceOrder) do
		if state.player and state.player.Parent then
			send("RankedRaceResults", state.player, results)
		end
	end

	broadcastRaceState()
	log(
		string.format(
			"MATCH END reason=%s winner=%s duration=%.1fs",
			reason,
			if winner then tostring(winner.userId) else "none",
			now() - matchStartedAt
		)
	)

	local generation = matchGeneration
	local duration = Config.Match.ResultsDuration
	task.spawn(function()
		task.wait(duration)
		if generation ~= matchGeneration then
			return
		end

		for _, state in ipairs(raceOrder) do
			if not state.returned then
				state.returned = true
				task.spawn(returnToLobby, state)
			end
		end

		task.wait(0.4)
		if generation == matchGeneration then
			MapService.Reset()
			phase = State.DONE
		end
	end)
end

local function evaluateEndConditions()
	if matchEnding then
		return
	end

	local remaining = racingStates()
	local condition = RankedRaceMath.MatchEndCondition(#remaining, initialParticipantCount)
	if condition == "NO_WINNER" then
		finishMatch(nil, "NO_WINNER")
	elseif condition == "LAST_PLAYER_STANDING" then
		finishMatch(remaining[1], "LAST_PLAYER_STANDING")
	end
end

eliminateState = function(state: any, reason: string, explanation: string?)
	if state.status ~= "Racing" then
		return
	end

	state.status = "Eliminated"
	state.eliminatedAt = now()
	state.eliminationReason = reason
	state.escapeRequired = false
	state.escapeQuestionsRemaining = 0
	invalidateQuestion(state)
	EffectService.Purge(state.userId)
	dropCharacter(state)

	broadcastEvent({
		kind = "Eliminated",
		userId = state.userId,
		name = state.name,
		reason = reason,
		explanation = explanation,
	})
	broadcastRaceState()
	broadcastPowerupStates()
	log(`eliminated user={state.userId} reason={reason} pos={state.position}`)

	local generation = matchGeneration
	local player = state.player
	task.delay(Config.Match.EliminationLobbyDelay, function()
		if generation ~= matchGeneration then
			return
		end
		if state.returned then
			return
		end

		state.returned = true
		task.spawn(returnToLobby, state)
		if player and player.Parent then
			LobbyService.OnPlayerEliminated(player)
		end
	end)

	evaluateEndConditions()
end

-- ---------------------------------------------------------------------------
-- Results
-- ---------------------------------------------------------------------------

function RankedRaceService.BuildResults(): any
	local entries = {}
	for _, state in ipairs(raceOrder) do
		table.insert(entries, {
			userId = state.userId,
			displayName = state.name,
			rank = 0,
			position = state.position,
			status = state.status,
			correctAnswers = state.correct,
			incorrectAnswers = state.wrong,
			unansweredQuestions = state.timeouts,
			highestStreak = state.highestStreak,
			score = state.position * 100 + state.correct * 10 - state.wrong * 2,
			isWinner = state.userId == winnerUserId,
			reward = nil,
		})
	end

	table.sort(entries, function(a, b)
		if a.isWinner ~= b.isWinner then
			return a.isWinner
		end
		if statusRank(a.status) ~= statusRank(b.status) then
			return statusRank(a.status) > statusRank(b.status)
		end
		if a.position ~= b.position then
			return a.position > b.position
		end
		if a.correctAnswers ~= b.correctAnswers then
			return a.correctAnswers > b.correctAnswers
		end
		if a.userId ~= b.userId then
			return a.userId < b.userId
		end
		return a.displayName < b.displayName
	end)

	for index, entry in ipairs(entries) do
		entry.rank = index
		entry.reward = RewardService.AwardFor(entry, #entries)

		local state = raceStates[entry.userId]
		if state and state.player and state.player.Parent then
			DataService.RecordMatch(state.player, entry, entry.reward, "RankedRace")
			task.spawn(DataService.Save, state.player)
		end
	end

	local rankings = {}
	for _, entry in ipairs(entries) do
		table.insert(rankings, {
			rank = entry.rank,
			userId = entry.userId,
			name = entry.displayName,
			position = entry.position,
			status = entry.status,
			correctAnswers = entry.correctAnswers,
			incorrectAnswers = entry.incorrectAnswers,
			unansweredQuestions = entry.unansweredQuestions,
			score = entry.score,
			isWinner = entry.isWinner,
			reward = entry.reward,
		})
	end

	return {
		matchId = matchId,
		phase = State.RESULTS,
		mode = "RankedRace",
		winnerUserId = winnerUserId,
		endReason = endReason,
		duration = math.max(0, now() - matchStartedAt),
		globalPeak = MapService.GetGlobalPeak(),
		resultsDeadline = resultsDeadline,
		serverNow = now(),
		rankings = rankings,
	}
end

-- ---------------------------------------------------------------------------
-- Server-wide tick / player question loop
-- ---------------------------------------------------------------------------

local function globalTickLoop(generation: number)
	while active and generation == matchGeneration do
		local ok, err = pcall(function()
			if EffectService.TickGlobal() then
				broadcastPowerupStates()
				broadcastEvent({
					kind = "GlobalCooldownReset",
					message = "Global Debuff is available again",
				})
			end
		end)
		if not ok then
			warn(`[RankedRace] Global tick error: {err}`)
		end

		if phase == State.RUNNING and now() - matchStartedAt >= Config.Match.MaxDuration then
			finishMatch(nil, "TIME_LIMIT")
			return
		end
		task.wait(Config.Match.PowerupTickInterval)
	end
end

local function playerQuestionLoop(state: any, generation: number)
	while active and generation == matchGeneration and phase == State.RUNNING and state.status == "Racing" do
		local waitUntil = state.nextQuestionAt or 0
		while
			active
			and generation == matchGeneration
			and phase == State.RUNNING
			and now() < waitUntil
		do
			task.wait(Config.Match.TickInterval)
		end

		if not active or generation ~= matchGeneration or phase ~= State.RUNNING then
			return
		end
		if state.status ~= "Racing" then
			return
		end

		local question = issueQuestion(state)
		if not question then
			task.wait(0.5)
		else
			while
				active
				and generation == matchGeneration
				and question.status == "Issued"
			do
				if question.answer ~= nil or now() >= question.expiresAt then
					resolveQuestion(state, question)
					break
				end
				task.wait(Config.Match.TickInterval)
			end
		end

		if
			not active
			or generation ~= matchGeneration
			or phase ~= State.RUNNING
			or state.status ~= "Racing"
		then
			return
		end

		state.nextQuestionAt = now() + Config.Match.QuestionGap
	end
end

local function startPlayerLoop(state: any, generation: number)
	task.spawn(function()
		local ok, err = xpcall(function()
			playerQuestionLoop(state, generation)
		end, debug.traceback)
		if not ok then
			warn(`[RankedRace] Player loop error for {state.userId}: {err}`)
			if active and generation == matchGeneration and not matchEnding then
				finishMatch(nil, "SERVER_ERROR")
			end
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Power-up activation
-- ---------------------------------------------------------------------------

local function rejectPowerup(state: any, reason: string)
	sendEventTo(state, {
		kind = "PowerupRejected",
		reason = reason,
	})
end

local function attachEventToActiveQuestion(state: any, event: any, isSelf: boolean)
	local question = state.activeQuestion
	if not question or question.status ~= "Issued" then
		return false
	end

	if isSelf and question.selfAttached then
		return false
	elseif not isSelf and question.debuffAttached then
		return false
	end

	local detached
	if isSelf then
		detached = EffectService.TakeSpecificSelf(state.userId, event.id)
	else
		detached = EffectService.TakeSpecificDebuff(state.userId, event.id)
	end
	if not detached then
		return false
	end

	if isSelf then
		question.selfAttached = true
	else
		question.debuffAttached = true
	end
	table.insert(question.effects, detached)
	return true
end

-- Spends today's free one first, then a bought one. Returns which was spent.
local function spendPowerup(state: any, kind: string): string?
	if DailyPowerups.TryConsume(state.player, kind) then
		return "daily"
	end
	if PurchasedPowerups.TryConsume(state.player, kind) then
		return "purchased"
	end
	return nil
end

local function refundPowerup(state: any, kind: string, source: string)
	if source == "daily" then
		DailyPowerups.Refund(state.player, kind)
	else
		PurchasedPowerups.Refund(state.player, kind)
	end
end

-- Nothing left to spend: remember the attempt and offer it for Robux. The
-- receipt handler below uses it right away once the purchase goes through.
local function offerPurchase(state: any, kind: string, targetUserId: number?)
	if not DataService.IsReady(state.player) then
		rejectPowerup(state, "DATA_NOT_READY")
		return
	end
	local productId = Config.Effects.Products[kind]
	if type(productId) ~= "number" then
		rejectPowerup(state, "PURCHASE_UNAVAILABLE")
		return
	end

	purchaseIntents[state.userId] = { kind = kind, targetUserId = targetUserId, at = os.clock() }
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(state.player, productId)
	end)
	if not ok then
		purchaseIntents[state.userId] = nil
		warn(`[RankedRace] Purchase prompt failed for {state.userId}: {err}`)
		rejectPowerup(state, "PURCHASE_UNAVAILABLE")
		return
	end
	log(`purchase offered user={state.userId} powerup={kind}`)
end

local function activateSelfBuff(state: any)
	local source = spendPowerup(state, "SelfBuff")
	if not source then
		offerPurchase(state, "SelfBuff", nil)
		return
	end

	local event = EffectService.QueueSelf(state.userId, state.userId)
	local immediate = attachEventToActiveQuestion(state, event, true)

	broadcastEvent({
		kind = "PowerupUsed",
		powerupId = "SelfBuff",
		sourceUserId = state.userId,
		sourceName = state.name,
		targetUserId = state.userId,
		message = if immediate
			then "Self Buff applies to the active question"
			else "Self Buff queued for the next question",
	})
	sendPowerupState(state)
end

local function activateTargetedDebuff(state: any, targetUserId: number)
	local target = raceStates[targetUserId]
	if not target then
		rejectPowerup(state, "TARGET_NOT_FOUND")
		return
	end
	if target == state then
		rejectPowerup(state, "CANNOT_TARGET_SELF")
		return
	end
	if target.status ~= "Racing" or not target.player or not target.player.Parent then
		rejectPowerup(state, "TARGET_NOT_ELIGIBLE")
		return
	end
	if not EffectService.CanQueueDebuff(target.userId) then
		rejectPowerup(state, "TARGET_EFFECT_QUEUE_FULL")
		return
	end
	local source = spendPowerup(state, "TargetedDebuff")
	if not source then
		offerPurchase(state, "TargetedDebuff", target.userId)
		return
	end

	local event = EffectService.QueueDebuff(target.userId, "TargetedDebuff", state.userId)
	if not event then
		refundPowerup(state, "TargetedDebuff", source)
		rejectPowerup(state, "TARGET_EFFECT_QUEUE_FULL")
		return
	end

	-- Targeted debuffs never hit the question the target is already answering;
	-- they always wait in the queue and start on the target's next question.
	broadcastEvent({
		kind = "PowerupUsed",
		powerupId = "TargetedDebuff",
		sourceUserId = state.userId,
		sourceName = state.name,
		targetUserId = target.userId,
		targetName = target.name,
		message = `Debuff queued for {target.name}'s next question`,
	})
	sendPowerupState(state)
	sendPowerupState(target)
end

local function activateGlobalDebuff(state: any)
	local eligible = {}
	for _, other in ipairs(raceOrder) do
		if other ~= state and other.status == "Racing" and other.player and other.player.Parent then
			table.insert(eligible, other)
		end
	end

	if #eligible == 0 then
		rejectPowerup(state, "NO_ELIGIBLE_OPPONENTS")
		return
	end

	-- Needs a slot in the shared server pool and one of the player's own
	-- (free or bought). The pool is checked first so nobody pays for a
	-- Global Debuff that cannot be used.
	EffectService.TickGlobal()
	local pool = EffectService.GlobalSnapshot()
	if pool.inCooldown then
		rejectPowerup(state, "GLOBAL_COOLDOWN")
		return
	end
	if pool.charges <= 0 then
		rejectPowerup(state, "NO_GLOBAL_CHARGES")
		return
	end

	local source = spendPowerup(state, "GlobalDebuff")
	if not source then
		offerPurchase(state, "GlobalDebuff", nil)
		return
	end

	local accepted, reason = EffectService.TryConsumeGlobal()
	if not accepted then
		refundPowerup(state, "GlobalDebuff", source)
		rejectPowerup(state, reason or "GLOBAL_UNAVAILABLE")
		return
	end

	for _, target in ipairs(eligible) do
		local event = EffectService.QueueDebuff(target.userId, "GlobalDebuff", state.userId)
		if event then
			attachEventToActiveQuestion(target, event, false)
			sendPowerupState(target)
		end
	end

	broadcastEvent({
		kind = "PowerupUsed",
		powerupId = "GlobalDebuff",
		sourceUserId = state.userId,
		sourceName = state.name,
		targetCount = #eligible,
		message = `Global Debuff hit {#eligible} opponent(s)`,
	})
	broadcastPowerupStates()
end

-- A finished Robux purchase is saved first, then used right away when the
-- player bought it from a fresh prompt and is still racing. If it cannot be
-- used (match over, target gone, pool on cooldown) it stays as a saved charge.
local function usePurchasedNow(player: Player, kind: string)
	local intent = purchaseIntents[player.UserId]
	if not intent or intent.kind ~= kind then
		return
	end
	purchaseIntents[player.UserId] = nil
	if os.clock() - intent.at > Config.Effects.PurchaseIntentSeconds then
		return
	end

	local state = stateOf(player)
	if not active or phase ~= State.RUNNING or not state or state.status ~= "Racing" then
		return
	end
	if kind == "SelfBuff" then
		activateSelfBuff(state)
	elseif kind == "TargetedDebuff" and intent.targetUserId then
		activateTargetedDebuff(state, intent.targetUserId)
	elseif kind == "GlobalDebuff" then
		activateGlobalDebuff(state)
	end
end

for kind, productId in pairs(Config.Effects.Products) do
	ProductService.Register(productId, function(receiptInfo: any, player: Player): boolean
		if not PurchasedPowerups.Grant(player, kind, tostring(receiptInfo.PurchaseId)) then
			return false
		end
		log(`purchase granted user={player.UserId} powerup={kind} receipt={receiptInfo.PurchaseId}`)
		task.defer(function()
			local state = stateOf(player)
			if state then
				sendPowerupState(state)
			end
			usePurchasedNow(player, kind)
		end)
		return true
	end)
end

function RankedRaceService.HandleUsePowerup(player: Player, payload: any)
	if phase ~= State.RUNNING or not active then
		return
	end
	if typeof(payload) ~= "table" then
		return
	end

	local state = stateOf(player)
	if not state or state.status ~= "Racing" then
		return
	end

	local powerupId = payload.powerupId
	local requestId = payload.requestId
	if not isString(powerupId, 24) or not isString(requestId) then
		return
	end

	local last = powerupRate[player.UserId]
	if last and os.clock() - last < Config.Security.PowerupRateLimit then
		return
	end
	powerupRate[player.UserId] = os.clock()

	local seen = seenRequests[player.UserId]
	if not seen then
		seen = {}
		seenRequests[player.UserId] = seen
	end
	local currentTime = now()
	for id, createdAt in pairs(seen) do
		if currentTime - createdAt > Config.Security.RequestIdTTL then
			seen[id] = nil
		end
	end
	if seen[requestId] then
		rejectPowerup(state, "DUPLICATE_REQUEST")
		return
	end
	seen[requestId] = currentTime

	if powerupId == "SelfBuff" then
		activateSelfBuff(state)
	elseif powerupId == "TargetedDebuff" then
		local targetUserId = payload.targetUserId
		if type(targetUserId) ~= "number" or targetUserId % 1 ~= 0 then
			rejectPowerup(state, "INVALID_TARGET")
			return
		end
		activateTargetedDebuff(state, targetUserId)
	elseif powerupId == "GlobalDebuff" then
		activateGlobalDebuff(state)
	else
		rejectPowerup(state, "UNKNOWN_POWERUP")
	end
end

-- ---------------------------------------------------------------------------
-- Answer validation
-- ---------------------------------------------------------------------------

function RankedRaceService.HandleSubmit(player: Player, payload: any)
	if phase ~= State.RUNNING or not active then
		return
	end
	if typeof(payload) ~= "table" then
		return
	end

	local questionId = payload.questionId
	local answer = payload.answer
	if not isString(questionId) or type(answer) ~= "boolean" then
		return
	end

	local state = stateOf(player)
	if not state or state.status ~= "Racing" then
		return
	end

	local question = state.activeQuestion
	if not question or question.status ~= "Issued" then
		return
	end
	if question.id ~= questionId then
		return
	end
	if question.answer ~= nil then
		return
	end

	local submittedAt = now()
	if submittedAt > question.expiresAt then
		return
	end

	local last = answerRate[player.UserId]
	if last and os.clock() - last < Config.Security.AnswerRateLimit then
		return
	end
	answerRate[player.UserId] = os.clock()

	question.answer = answer
	question.answeredAt = submittedAt
end

-- ---------------------------------------------------------------------------
-- Match preparation / entry point
-- ---------------------------------------------------------------------------

local function prepareMatch(roster: { Player }): (boolean, string?)
	-- PRD: both maps share one logical system. Pick one at random per match so
	-- a session can land on either Straight Track or Spiraling Tower.
	local loaded, loadError = MapService.LoadRandomMap()
	if not loaded then
		return false, loadError or "MAP_NOT_READY"
	end
	MapService.Reset()
	QuestionService.ResetAll()

	raceStates = {}
	raceOrder = {}
	participants = {}
	answerRate = {}
	powerupRate = {}
	seenRequests = {}
	purchaseIntents = {}
	questionSequence = 0
	lastThreshold = 0
	winnerUserId = nil
	endReason = nil
	matchEnding = false

	local userIds = {}
	for _, player in ipairs(roster) do
		if player.Parent and #raceOrder < ModeConfig.Get("RankedRace").maxPlayers then
			table.insert(participants, player)
			table.insert(userIds, player.UserId)
		end
	end

	if #participants == 0 then
		return false, "EMPTY_ROSTER"
	end

	initialParticipantCount = #participants
	for index, player in ipairs(participants) do
		local state = {
			userId = player.UserId,
			name = player.DisplayName,
			player = player,
			slot = index,
			position = 0,
			status = "Racing",
			escapeRequired = false,
			escapeQuestionsRemaining = 0,
			activeQuestion = nil,
			nextQuestionAt = 0,
			correct = 0,
			wrong = 0,
			timeouts = 0,
			correctStreak = 0,
			highestStreak = 0,
			finishedAt = nil,
			winReason = nil,
			eliminatedAt = nil,
			eliminationReason = nil,
			returned = false,
		}
		raceStates[player.UserId] = state
		table.insert(raceOrder, state)
	end

	EffectService.Reset(userIds)
	return true, nil
end

function RankedRaceService.RunMatch(modeId: string, roster: { Player }): (boolean, string?)
	if active then
		return false, "MATCH_ALREADY_RUNNING"
	end
	if modeId ~= "RankedRace" then
		return false, "UNSUPPORTED_MODE"
	end
	local prepared, prepareError = prepareMatch(roster)
	if not prepared then
		return false, prepareError or "EMPTY_ROSTER"
	end

	active = true
	matchGeneration += 1
	matchStartedAt = now()
	matchId = string.format("RR-%s-%04d", os.date("%Y%m%d%H%M%S"), math.random(0, 9999))
	phase = State.STARTING
	matchEnding = false
	winnerUserId = nil
	endReason = nil

	local generation = matchGeneration
	log(`match start id={matchId} map={MapService.GetVariantName()} players={#participants}`)

	local ok, err = pcall(function()
		for _, state in ipairs(raceOrder) do
			sendLifecycle(state, "STARTING", {
				startingEndsAt = now() + Config.Match.StartingDuration,
				finishPosition = Config.TrackLength,
			})
			lockCharacter(state)
		end
		broadcastRaceState()
		broadcastPowerupStates()

		task.wait(Config.Match.StartingDuration)
		if not active or generation ~= matchGeneration or phase ~= State.STARTING then
			return
		end

		phase = State.RUNNING
		for _, state in ipairs(raceOrder) do
			if state.player and state.player.Parent then
				state.nextQuestionAt = now()
				sendLifecycle(state, "RUNNING")
				startPlayerLoop(state, generation)
			end
		end
		broadcastRaceState()

		task.spawn(globalTickLoop, generation)

		while active and generation == matchGeneration and phase ~= State.DONE do
			task.wait(0.15)
		end
	end)

	if not ok then
		warn(`[RankedRace] Match error: {err}`)
		if not matchEnding then
			finishMatch(nil, "SERVER_ERROR")
		end
		task.wait(Config.Match.ResultsDuration + 0.5)
	end

	active = false
	phase = "WAITING"
	matchEnding = false
	participants = {}
	raceStates = {}
	raceOrder = {}
	answerRate = {}
	powerupRate = {}
	seenRequests = {}
	purchaseIntents = {}
	winnerUserId = nil
	endReason = nil
	resultsDeadline = 0
	matchId = ""

	return ok, if ok then nil else tostring(err)
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function RankedRaceService.Init()
	-- Pick a random map for this server session too, so the first match does
	-- not always begin on the same track.
	local loaded = MapService.LoadRandomMap()
	if not loaded then
		MapService.EnsureBuilt()
	end
	MapService.Reset()

	MapService.OnStateChanged(function(position: number, state: string)
		if not active or phase ~= State.RUNNING then
			return
		end
		if state == "Crumbled" then
			broadcastEvent({
				kind = "PlatformCrumbled",
				position = position,
			})
		end
		broadcastRaceState()
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local state = stateOf(player)
		if not state then
			return
		end

		state.player = nil
		EffectService.RemovePlayer(player.UserId)
		if state.status == "Racing" then
			state.status = "Disconnected"
			state.escapeRequired = false
			invalidateQuestion(state)
			log(`disconnected user={player.UserId} pos={state.position}`)
			broadcastRaceState()
			broadcastPowerupStates()
			evaluateEndConditions()
		end
	end)

	log(`initialized on track {Config.TrackLength} with safety gap {Config.SafetyGap}`)
end

function RankedRaceService.GetPhase(): string
	return phase
end

function RankedRaceService.IsRunning(): boolean
	return active
end

function RankedRaceService.GetGlobalPeak(): number
	return MapService.GetGlobalPeak()
end

return RankedRaceService
