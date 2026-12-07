--!strict
--[[
	MatchService
	Match lifecycle, state machine, round progression, question evaluation and
	match-end handling (SDD §2, §5, §7, §9).

	All gameplay decisions happen here on the server. Clients only send
	SubmitAnswer payloads and receive presentation data.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local RoundConfig = require(ReplicatedStorage.Shared.RoundConfig)
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)
local Net = require(ReplicatedStorage.Shared.Net)

local QuestionService = require(script.Parent.QuestionService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local ScoringService = require(script.Parent.ScoringService)
local DamageService = require(script.Parent.DamageService)
local RankingService = require(script.Parent.RankingService)
local RewardService = require(script.Parent.RewardService)
local DataService = require(script.Parent.DataService)
local AnalyticsService = require(script.Parent.AnalyticsService)
local MapBuilder = require(script.Parent.Parent.MapBuilder)
local LobbyService = require(script.Parent.LobbyService)

-- Defaults keep result handling safe if an older config copy is running.
local RESULTS_DURATION = GameConfig.ResultsDuration or 5
local RESULTS_SLIDE_DURATION = GameConfig.ResultsSlideDuration or 0.45
local RESULTS_RETURN_BUFFER = GameConfig.ResultsReturnBuffer or 0.25

local State = PlayerStateService

local MatchService = {}

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------

local TRANSITIONS: { [string]: { [string]: boolean } } = {
	WAITING = { STARTING = true },
	STARTING = { ROUND_INTRO = true },
	ROUND_INTRO = { QUESTION_START = true, MATCH_END = true },
	QUESTION_START = { QUESTION_ACTIVE = true },
	QUESTION_ACTIVE = { QUESTION_EVALUATION = true },
	QUESTION_EVALUATION = { ELIMINATION = true },
	ELIMINATION = { ROUND_INTRO = true, QUESTION_START = true, MATCH_END = true },
	MATCH_END = { RESULTS = true },
	RESULTS = { RETURN_TO_LOBBY = true },
	RETURN_TO_LOBBY = { WAITING = true },
}

local state = "WAITING"
local participants: { Player } = {}
local activeMode = ModeConfig.Default
local initialParticipantCount = 0
local matchId = ""
local matchStartedAt = 0
local activeRound = 0
local roundQuestionTotal = 0
local currentQuestionNumber = 0
local currentDeadline = 0
local currentDuration = 0
local resultsDeadline = 0

local arenaSpawnIndex: { [number]: number } = {}
local publishedQuestions: { [number]: any } = {}
local lastResults: { [number]: any } = {}
local lastSubmitAt: { [number]: number } = {}

-- Lobby / mode selection is owned by ServerScriptService.Server.Lobby.
-- MatchService only runs a match for a roster that was already locked by the
-- queue engine (Lobby & Mode Selection SDD v1.0 §11).

local running = false
local matchThread: thread? = nil

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function send(name: string, target: Player, payload: any)
	local remote = Net.get(name)
	if remote then
		remote:FireClient(target, payload)
	end
end

local function broadcast(name: string, payload: any)
	local remote = Net.get(name)
	if remote then
		remote:FireAllClients(payload)
	end
end

local function matchPayload()
	local playerCount = #participants
	if state == "WAITING" then
		playerCount = #Players:GetPlayers()
	end

	return {
		state = state,
		matchId = matchId,
		mode = activeMode,
		modeLabel = ModeConfig.Get(activeMode).label,
		round = activeRound,
		questionNumber = currentQuestionNumber,
		roundQuestionTotal = roundQuestionTotal,
		deadline = currentDeadline,
		duration = currentDuration,
		resultsDeadline = resultsDeadline,
		playerCount = playerCount,
		minPlayers = LobbyService.GetMinPlayers(activeMode),
	}
end

local function setState(nextState: string): boolean
	if nextState ~= state then
		local allowed = TRANSITIONS[state]
		if not allowed or not allowed[nextState] then
			warn(`[MatchService] Rejected transition {state} -> {nextState}`)
			return false
		end
	end

	state = nextState
	broadcast("MatchUpdate", matchPayload())
	return true
end

-- Emergency escape hatch: keeps the match loop from ever getting stuck if an
-- unexpected state combination is reached.
local function forceState(nextState: string)
	warn(`[MatchService] Forcing state {state} -> {nextState}`)
	state = nextState
	broadcast("MatchUpdate", matchPayload())
end

function MatchService.GetState(): string
	return state
end

function MatchService.IsParticipant(player: Player): boolean
	for _, participant in ipairs(participants) do
		if participant == player then
			return true
		end
	end
	return false
end

function MatchService.GetParticipantCount(): number
	return #participants
end

-- ---------------------------------------------------------------------------
-- Placement helpers
-- ---------------------------------------------------------------------------
local function waitForCharacter(player: Player, timeout: number): Model?
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		local character = player.Character
		if character and character.PrimaryPart then
			return character
		end
		task.wait(0.1)
	end
	return player.Character
end

local function lobbyCFrame(): CFrame?
	local lobby = MapBuilder.GetLobbySpawn()
	if not lobby then
		return nil
	end
	return lobby.CFrame * CFrame.new(0, 4, 0)
end

local function arenaCFrame(player: Player): CFrame?
	local spawns = MapBuilder.GetArenaSpawns()
	if #spawns == 0 then
		return lobbyCFrame()
	end
	local index = arenaSpawnIndex[player.UserId] or 1
	local pad = spawns[((index - 1) % #spawns) + 1]
	return pad.CFrame * CFrame.new(0, 4, 0)
end

local function teleport(player: Player, cframe: CFrame?)
	if not cframe then
		return
	end
	local character = waitForCharacter(player, 5)
	if character then
		character:PivotTo(cframe)
	end
end

function MatchService.TeleportToLobby(player: Player)
	teleport(player, lobbyCFrame())
end

-- Called when a character spawns (join, respawn) to keep the player in the
-- right place for the current match state.
function MatchService.PlaceCharacter(player: Player)
	local playerState = State.Get(player.UserId)
	if playerState and playerState.status == "ALIVE" and MatchService.IsParticipant(player) then
		teleport(player, arenaCFrame(player))
	else
		teleport(player, lobbyCFrame())
	end
end

local function aliveParticipants(): { Player }
	local alive = {}
	for _, player in ipairs(participants) do
		local playerState = State.Get(player.UserId)
		if player and player.Parent and playerState and playerState.status == "ALIVE" then
			table.insert(alive, player)
		end
	end
	return alive
end

local function sessionExpired(): boolean
	return now() - matchStartedAt >= GameConfig.SessionDuration
end

local function shouldEndMatch(): boolean
	local alive = State.AliveCount()

	if alive <= 0 then
		return true
	end

	-- Mode-specific podium: casual/ranked stop at 3 survivors, battle royale
	-- only stops when a single player is left.
	local podiumSize = ModeConfig.Get(activeMode).podiumSize or GameConfig.PodiumSize
	if initialParticipantCount > podiumSize and alive <= podiumSize then
		return true
	end

	return sessionExpired()
end

-- ---------------------------------------------------------------------------
-- Match preparation
-- ---------------------------------------------------------------------------

-- Prepares a roster that was already locked by LobbyService. The lobby/queue
-- layer owns minimum players and the roster snapshot; this function validates
-- the roster once more before the arena loads.
local function prepareMatch(modeId: string, roster: { Player }): boolean
	local mode = ModeConfig.Get(modeId)
	activeMode = mode.id
	participants = {}

	for _, player in ipairs(roster) do
		if player.Parent and #participants < mode.maxPlayers then
			table.insert(participants, player)
		end
	end

	if #participants < LobbyService.GetMinPlayers(modeId) then
		return false
	end

	initialParticipantCount = #participants
	matchId = string.format("%s-%04d", os.date("%Y%m%d%H%M%S"), math.random(0, 9999))
	matchStartedAt = now()
	activeRound = 0
	roundQuestionTotal = 0
	currentQuestionNumber = 0
	currentDeadline = 0
	currentDuration = 0

	State.Clear()
	QuestionService.ResetAll()
	table.clear(arenaSpawnIndex)
	table.clear(publishedQuestions)
	table.clear(lastResults)
	table.clear(lastSubmitAt)

	for index, player in ipairs(participants) do
		arenaSpawnIndex[player.UserId] = index
		State.Create(player)
		State.MarkSurvivalStart(player.UserId, matchStartedAt)
	end

	return true
end

-- ---------------------------------------------------------------------------
-- Question loop
-- ---------------------------------------------------------------------------

local function waitForAnswers(eligible: { Player }, deadline: number)
	while now() < deadline do
		local allAnswered = true
		for _, player in ipairs(eligible) do
			if not QuestionService.HasAnswered(player.UserId) then
				allAnswered = false
				break
			end
		end

		if allAnswered then
			break
		end

		task.wait(GameConfig.AnswerTick)
	end

	-- Small grace window for answers already in flight when the deadline
	-- expired. Submissions after the deadline are still rejected by the
	-- authoritative check in HandleSubmit.
	task.wait(GameConfig.AnswerGrace)
end

local function evaluateQuestion(eligible: { Player }): boolean
	local eliminatedAny = false
	local evaluatedAt = now()

	for _, player in ipairs(eligible) do
		local playerState = State.Get(player.UserId)
		local result = QuestionService.Collect(player.UserId)

		if playerState and result and player.Parent then
			if result.isCorrect then
				local earned, multiplier, healEligible = ScoringService.ApplyCorrect(playerState)
				local healed = false

				if healEligible and ModeConfig.Get(activeMode).allowRecovery then
					State.Heal(player.UserId)
					healed = true
				end

				send("AnswerFeedback", player, {
					isCorrect = true,
					earnedPoints = earned,
					totalScore = playerState.score,
					streak = playerState.streak,
					multiplier = multiplier,
					health = playerState.health,
					healed = healed,
					correctAnswer = result.correctAnswer,
					explanation = result.explanation,
				})
			else
				ScoringService.ApplyMiss(playerState, result.timedOut)

				local damage = DamageService.Apply(player.UserId, result.timedOut and "TIMEOUT" or "INCORRECT_ANSWER")
				local reason = result.timedOut and "TIMEOUT" or "INCORRECT_ANSWER"

				broadcast("SniperEvent", {
					player = player,
					damage = damage.damage,
					eliminated = damage.eliminated,
					reason = reason,
				})

				send("AnswerFeedback", player, {
					isCorrect = false,
					earnedPoints = 0,
					totalScore = playerState.score,
					streak = 0,
					multiplier = ScoringService.Multiplier(0),
					health = damage.remainingHealth,
					timedOut = result.timedOut,
					correctAnswer = result.correctAnswer,
					explanation = result.explanation,
				})

				if damage.eliminated then
					State.Eliminate(player.UserId, evaluatedAt)
					eliminatedAny = true

					broadcast("EliminationEvent", {
						playerUserId = player.UserId,
						name = playerState.displayName,
						remainingHealth = 0,
						reason = reason,
					})

					-- Keep the final eliminated player with the results screen.
					-- Earlier eliminations still return to the lobby immediately.
					if not shouldEndMatch() then
						task.spawn(MatchService.TeleportToLobby, player)
						task.spawn(LobbyService.OnPlayerEliminated, player)
					end
				end
			end

			AnalyticsService.RecordAnswer(result.questionId, result.isCorrect, result.timedOut)
			State.Publish(player.UserId)
			QuestionService.EndQuestion(player.UserId)
		end
	end

	table.clear(publishedQuestions)
	return eliminatedAny
end

local function runQuestions(): number
	local roundsReached = 0

	for roundIndex, roundDefinition in ipairs(RoundConfig) do
		activeRound = roundIndex
		roundQuestionTotal = roundDefinition.questions
		roundsReached = roundIndex

		-- Show a single title card at the start of each round, not before
		-- every question within that round.
		setState("ROUND_INTRO")
		task.wait(GameConfig.RoundIntroDuration or 2)

		for questionNumber = 1, roundDefinition.questions do
			if shouldEndMatch() then
				return roundsReached
			end

			local remainingSession = GameConfig.SessionDuration - (now() - matchStartedAt)
			if remainingSession <= 0.5 then
				return roundsReached
			end

			currentQuestionNumber = questionNumber
			local duration = math.min(roundDefinition.secondsPerQuestion, remainingSession)
			local deadline = now() + duration
			currentDeadline = deadline
			currentDuration = duration

			local eligible = aliveParticipants()
			if #eligible == 0 then
				return roundsReached
			end

			setState("QUESTION_START")

			for _, player in ipairs(eligible) do
				local playerState = State.Get(player.UserId)
				if playerState then
					playerState.hasAnswered = false
					playerState.currentQuestionId = nil
				end

				local question = QuestionService.BeginQuestion(player.UserId, roundDefinition)
				if question then
					if playerState then
						playerState.currentQuestionId = question.id
					end

					publishedQuestions[player.UserId] = {
						questionId = question.id,
						statement = question.statement,
						category = question.category,
						duration = duration,
						deadline = deadline,
						round = roundIndex,
						questionNumber = questionNumber,
						roundQuestionTotal = roundDefinition.questions,
					}
				end
			end

			-- QUESTION_ACTIVE also broadcasts the authoritative deadline.
			setState("QUESTION_ACTIVE")

			for _, player in ipairs(eligible) do
				local payload = publishedQuestions[player.UserId]
				if payload then
					send("QuestionUpdate", player, payload)
				end
			end

			waitForAnswers(eligible, deadline)
			setState("QUESTION_EVALUATION")

			local eliminated = evaluateQuestion(eligible)
			setState("ELIMINATION")

			if eliminated then
				-- Give the sniper/elimination presentation a brief beat.
				task.wait(0.9)
			end

			currentDeadline = 0

			if shouldEndMatch() then
				return roundsReached
			end
		end

		activeRound = roundIndex
	end

	return roundsReached
end

-- ---------------------------------------------------------------------------
-- Results
-- ---------------------------------------------------------------------------

local function finishMatch(roundsReached: number)
	if not setState("MATCH_END") then
		forceState("MATCH_END")
	end

	local finishedAt = now()
	local duration = math.max(0, finishedAt - matchStartedAt)

	local entries = {}
	local totalCorrect = 0
	local totalAnswered = 0
	local eliminations = 0

	for _, player in ipairs(participants) do
		local playerState = State.Get(player.UserId)
		if playerState then
			State.FreezeSurvival(player.UserId, finishedAt)

			if playerState.status == "ELIMINATED" then
				eliminations += 1
			end

			totalCorrect += playerState.correctAnswers
			totalAnswered += playerState.correctAnswers + playerState.incorrectAnswers + playerState.unansweredQuestions

			table.insert(entries, {
				userId = playerState.userId,
				displayName = playerState.displayName,
				score = playerState.score,
				highestStreak = playerState.highestStreak,
				status = playerState.status,
				survivalTime = playerState.survivalTime,
				correctAnswers = playerState.correctAnswers,
				incorrectAnswers = playerState.incorrectAnswers,
				unansweredQuestions = playerState.unansweredQuestions,
				health = playerState.health,
			})
		end
	end

	local ranked = RankingService.Rank(entries)

	-- Compute rewards once, then publish an ordered ranking table.
	for _, entry in ipairs(ranked) do
		entry.reward = RewardService.AwardFor(entry, #ranked)
		local player = State.GetPlayer(entry.userId)
		if player then
			DataService.RecordMatch(player, entry, entry.reward, activeMode)
		end
	end

	local rankings = {}
	for _, entry in ipairs(ranked) do
		table.insert(rankings, {
			rank = entry.rank,
			userId = entry.userId,
			name = entry.displayName,
			score = entry.score,
			highestStreak = entry.highestStreak,
			status = entry.status,
			survivalTime = entry.survivalTime,
			correctAnswers = entry.correctAnswers,
			incorrectAnswers = entry.incorrectAnswers,
			unansweredQuestions = entry.unansweredQuestions,
			reward = entry.reward,
		})
	end

	resultsDeadline = now() + RESULTS_DURATION
	if not setState("RESULTS") then
		forceState("RESULTS")
	end

	for _, entry in ipairs(ranked) do
		local player = State.GetPlayer(entry.userId)
		if player then
			local payload = {
				matchId = matchId,
				mode = activeMode,
				modeLabel = ModeConfig.Get(activeMode).label,
				roundsReached = roundsReached,
				duration = duration,
				rankings = rankings,
				yourRank = entry.rank,
				reward = entry.reward,
				stats = DataService.GetStatistics(player, activeMode),
				resultsDeadline = resultsDeadline,
				resultsExitDuration = RESULTS_SLIDE_DURATION,
			}

			lastResults[player.UserId] = payload
			send("ResultsUpdate", player, payload)
			task.spawn(DataService.Save, player)
		end
	end

	AnalyticsService.RecordMatch({
		matchId = matchId,
		mode = activeMode,
		playerCount = #ranked,
		duration = duration,
		roundsReached = roundsReached,
		eliminations = eliminations,
		averageAccuracy = if totalAnswered > 0 then totalCorrect / totalAnswered else 0,
	})

	local remainingCountdown = math.max(0, resultsDeadline - now())
	task.wait(remainingCountdown + RESULTS_SLIDE_DURATION + RESULTS_RETURN_BUFFER)
	if not setState("RETURN_TO_LOBBY") then
		forceState("RETURN_TO_LOBBY")
	end

	for _, player in ipairs(participants) do
		task.spawn(MatchService.TeleportToLobby, player)
	end

	task.wait(1)

	participants = {}
	initialParticipantCount = 0
	activeRound = 0
	currentQuestionNumber = 0
	roundQuestionTotal = 0
	currentDeadline = 0
	currentDuration = 0
	resultsDeadline = 0
	State.Clear()
	QuestionService.ResetAll()
	if not setState("WAITING") then
		forceState("WAITING")
	end
end

-- ---------------------------------------------------------------------------
-- Match entry point
-- ---------------------------------------------------------------------------

local resetToWaiting: () -> ()

--[[
	Runs one match for a roster locked by QueueService. This call blocks until
	the match has fully finished and everyone is back in the lobby, so the
	dispatch layer can serialise matches. It is the ONLY way a match starts;
	the lobby never bypasses the queue.

	Returns (ok, reason).
]]
function MatchService.RunMatch(modeId: string, roster: { Player }): (boolean, string?)
	if running then
		return false, "MATCH_ALREADY_RUNNING"
	end
	if state ~= "WAITING" then
		forceState("WAITING")
	end
	if not prepareMatch(modeId, roster) then
		return false, "EMPTY_ROSTER"
	end

	running = true

	local ok, err = pcall(function()
		if not setState("STARTING") then
			forceState("STARTING")
		end

		-- Players who stayed in the lobby (or joined late) must not see the
		-- quiz HUD. A snapshot marks them as spectators.
		for _, player in ipairs(Players:GetPlayers()) do
			if not MatchService.IsParticipant(player) then
				MatchService.SendSnapshot(player)
			end
		end

		for index, player in ipairs(participants) do
			arenaSpawnIndex[player.UserId] = index
			task.spawn(teleport, player, arenaCFrame(player))
		end

		task.wait(GameConfig.StartingDuration)

		local roundsReached = runQuestions()
		finishMatch(roundsReached)
	end)

	running = false
	if matchThread then
		task.cancel(matchThread)
		matchThread = nil
	end

	if not ok then
		warn(`[MatchService] Match run failed: {err}`)
		pcall(resetToWaiting)
		return false, tostring(err)
	end
	return true, nil
end

-- Emergency recovery used only if a match run throws, so the server can
-- never get stuck in a half-finished state.
resetToWaiting = function()
	participants = {}
	initialParticipantCount = 0
	activeRound = 0
	roundQuestionTotal = 0
	currentQuestionNumber = 0
	currentDeadline = 0
	currentDuration = 0
	resultsDeadline = 0
	State.Clear()
	QuestionService.ResetAll()
	table.clear(arenaSpawnIndex)
	table.clear(publishedQuestions)
	table.clear(lastResults)
	table.clear(lastSubmitAt)

	state = "WAITING"
	broadcast("MatchUpdate", matchPayload())

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(MatchService.TeleportToLobby, player)
	end
end

-- Gives existing players their first snapshot. Queue/lobby lifecycle is
-- owned by LobbyService.
function MatchService.Init()
	task.spawn(function()
		task.wait(0.5)
		for _, player in ipairs(Players:GetPlayers()) do
			MatchService.SendSnapshot(player)
			MatchService.PlaceCharacter(player)
		end
	end)
end

-- Serialises one locked roster at a time: LobbyService (queue engine) hands
-- over a roster, MatchService runs it to completion, then the queue is
-- released. Runs forever while the server is alive.
local dispatchRunning = false

function startDispatchLoop()
	if dispatchRunning then
		return
	end
	dispatchRunning = true

	task.spawn(function()
		while dispatchRunning do
			local modeId, roster = LobbyService.TakeDispatch()
			if modeId and #roster > 0 then
				LobbyService.ConfirmDispatch(modeId, roster)
				local ok
				if modeId == "RankedRace" then
					-- Ranked Race has its own server-authoritative life cycle
					-- (independent per-player question loops, track, power-ups).
					local RankedRaceService = require(script.Parent.Parent.RankedRace.RankedRaceService)
					ok = RankedRaceService.RunMatch(modeId, roster)
				else
					ok = MatchService.RunMatch(modeId, roster)
				end
				if ok then
					LobbyService.OnMatchEnd(roster)
				else
					LobbyService.FailDispatch(modeId, roster)
				end
			end
			task.wait(0.2)
		end
	end)
end

function MatchService.Start()
	MatchService.Init()
	startDispatchLoop()
end

function MatchService.IsRunning(): boolean
	return running
end

function MatchService.Stop()
	running = false
	dispatchRunning = false
	if matchThread then
		task.cancel(matchThread)
		matchThread = nil
	end
end

-- ---------------------------------------------------------------------------
-- Client messages
-- ---------------------------------------------------------------------------

function MatchService.SendSnapshot(player: Player)
	local payload = matchPayload()
	-- Outside a match everyone belongs in the lobby, so a snapshot there must
	-- not mark the player as a spectator. During a match the flag is exact.
	local inMatch = state ~= "WAITING" and state ~= "RETURN_TO_LOBBY"
	payload.participating = (not inMatch) or MatchService.IsParticipant(player)
	payload.snapshot = true
	send("MatchUpdate", player, payload)

	local playerState = State.Get(player.UserId)
	if playerState then
		send("PlayerStateUpdate", player, State.Snapshot(playerState))
	end

	if state == "QUESTION_ACTIVE" then
		local question = publishedQuestions[player.UserId]
		if question and not QuestionService.HasAnswered(player.UserId) then
			send("QuestionUpdate", player, question)
		end
	end

	if state == "RESULTS" or state == "MATCH_END" then
		local results = lastResults[player.UserId]
		if results then
			send("ResultsUpdate", player, results)
		end
	end
end

--[[
	Authoritative answer handler. Everything is validated again here:
	types, payload shape, participant, alive status, match state, deadline,
	duplicate submissions and request rate.
]]
function MatchService.HandleSubmit(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local questionId = payload.questionId
	local answer = payload.answer

	if typeof(questionId) ~= "string" or #questionId == 0 or #questionId > 64 then
		return
	end

	if typeof(answer) ~= "boolean" then
		return
	end

	if state ~= "QUESTION_ACTIVE" then
		return
	end

	if not MatchService.IsParticipant(player) then
		return
	end

	local playerState = State.Get(player.UserId)
	if not playerState or playerState.status ~= "ALIVE" then
		return
	end

	if currentDeadline <= 0 or now() > currentDeadline then
		return
	end

	local lastSubmit = lastSubmitAt[player.UserId]
	if lastSubmit and os.clock() - lastSubmit < GameConfig.AnswerCooldown then
		return
	end
	lastSubmitAt[player.UserId] = os.clock()

	local ok = QuestionService.Submit(player.UserId, questionId, answer)
	if ok and playerState then
		playerState.hasAnswered = true
	end
end

-- ---------------------------------------------------------------------------
-- Player lifecycle
-- ---------------------------------------------------------------------------

Players.PlayerAdded:Connect(function(player)
	task.spawn(function()
		task.wait(0.5)
		MatchService.SendSnapshot(player)
		MatchService.PlaceCharacter(player)
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	State.Remove(player.UserId)
	arenaSpawnIndex[player.UserId] = nil
	publishedQuestions[player.UserId] = nil
	lastResults[player.UserId] = nil
	lastSubmitAt[player.UserId] = nil

	for index, participant in ipairs(participants) do
		if participant == player then
			table.remove(participants, index)
			break
		end
	end
end)

return MatchService
