--!strict
--[[
	TriviaService
	Solo Trivia Mode (Trivia Mode MVP). The server owns every decision:
	which facts and questions a run gets, whether an answer is correct, the
	score, the daily streak and the coin reward.

	Flow (client intents on TriviaRequest, server payloads on TriviaUpdate):
		status                    -> { kind = "status" }
		start   (on the pad)      -> { kind = "run", facts, questions }
		view    { runId, index }  -> (records a fact as learned, no reply)
		answer  { runId, index, value }
		                          -> { kind = "feedback" } and, after the
		                             last question, { kind = "result" }
		quit    { runId }         -> run discarded, { kind = "status" }
		(server)                  -> { kind = "closed" } when the player
		                             leaves the pad during a run

	Facts may be skipped: the quiz can start at any time. Answers must come in
	order and each question can be answered once. Quitting forfeits the run.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Net = require(ReplicatedStorage.Shared.Net)
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TriviaConfig = require(ReplicatedStorage.Shared.TriviaConfig)

local TriviaBank = require(script.Parent.Parent.Data.TriviaBank)
local DataService = require(script.Parent.DataService)
local MapBuilder = require(script.Parent.Parent.MapBuilder)
local RankedRaceService = require(script.Parent.Parent.RankedRace.RankedRaceService)

type Fact = TriviaBank.Fact
type Question = TriviaBank.Question

type Run = {
	id: string,
	facts: { Fact },
	questions: { Question },
	viewed: { [number]: boolean },
	answers: { boolean },
}

local TriviaService = {}

local MIN_ACTION_GAP = 0.1
local MIN_START_GAP = 1

local runs: { [number]: Run } = {}
local lastActionAt: { [number]: number } = {}
local lastStartAt: { [number]: number } = {}
local padExitAt: { [number]: number } = {}

local PAD_CHECK_INTERVAL = 0.2
local rng = Random.new()

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function send(player: Player, payload: any)
	local remote = Net.get("TriviaUpdate")
	if remote then
		remote:FireClient(player, payload)
	end
end

local function sendError(player: Player, message: string)
	send(player, { kind = "error", message = message })
end

local function today(): number
	return TriviaConfig.DayIndex(os.time())
end

local function shuffle<T>(list: { T }): { T }
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

local function triviaData(player: Player): any
	return DataService.Get(player).trivia
end

-- The streak shown to the player: it is broken once a whole day is missed.
local function currentStreak(trivia: any): number
	if trivia.streakDay >= today() - 1 then
		return trivia.streak
	end
	return 0
end

local function rewardsUsedToday(trivia: any): number
	if trivia.rewardDay == today() then
		return trivia.rewardsToday
	end
	return 0
end

local function buildStatus(player: Player)
	local data = DataService.Get(player)
	local trivia = data.trivia
	local streak = currentStreak(trivia)
	return {
		kind = "status",
		ready = DataService.IsReady(player),
		coins = data.coins,
		rewardCoins = TriviaConfig.RewardCoins,
		dailyLimit = TriviaConfig.DailyRewardLimit,
		rewardsUsed = rewardsUsedToday(trivia),
		streak = streak,
		streakBonus = TriviaConfig.StreakBonus(streak),
		factsLearned = trivia.factsLearned,
		perfectRuns = trivia.perfectRuns,
		nextResetAt = TriviaConfig.DayEndsAt(today()),
		factsPerRun = TriviaConfig.FactsPerRun,
		questionsPerRun = TriviaConfig.QuestionsPerRun,
	}
end

-- Same rule as the mode platforms (LobbyService): only the horizontal
-- footprint counts, so jumping above the pad is not leaving it. `reach`
-- widens the footprint (used on start to absorb latency).
local function isOnPad(player: Player, reach: number): boolean
	local zone = MapBuilder.GetTriviaZone()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not zone or not root or not root:IsA("BasePart") then
		return false
	end
	local localPosition = zone.CFrame:PointToObjectSpace(root.Position)
	local half = zone.Size / 2
	return localPosition.Y >= -half.Y - reach
		and math.abs(localPosition.X) <= half.X + reach
		and math.abs(localPosition.Z) <= half.Z + reach
end

-- Unseen facts first. When fewer unseen facts remain than a run needs, the
-- pool starts a new cycle: the run is topped up with seen facts and only the
-- facts of this run count as seen afterwards.
local function pickFacts(trivia: any): { Fact }
	local unseen: { Fact } = {}
	local seen: { Fact } = {}
	for _, entry in TriviaBank.Facts do
		if trivia.seenFacts[entry.id] then
			table.insert(seen, entry)
		else
			table.insert(unseen, entry)
		end
	end
	shuffle(unseen)
	shuffle(seen)

	local count = math.min(TriviaConfig.FactsPerRun, #TriviaBank.Facts)
	local picked: { Fact } = {}
	for _, entry in unseen do
		if #picked >= count then
			break
		end
		table.insert(picked, entry)
	end

	local newCycle = #picked < count
	for _, entry in seen do
		if #picked >= count then
			break
		end
		table.insert(picked, entry)
	end

	if newCycle then
		trivia.seenFacts = {}
	end
	for _, entry in picked do
		trivia.seenFacts[entry.id] = true
	end
	return shuffle(picked)
end

-- One question each from QuestionsPerRun different facts of the run.
local function pickQuestions(facts: { Fact }): { Question }
	local pool = table.clone(facts)
	shuffle(pool)
	local questions: { Question } = {}
	for i = 1, math.min(TriviaConfig.QuestionsPerRun, #pool) do
		local options = pool[i].questions
		table.insert(questions, options[rng:NextInteger(1, #options)])
	end
	return questions
end

local function activeRun(player: Player, runId: any): Run?
	local run = runs[player.UserId]
	if run and run.id == runId then
		return run
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------

local function handleStart(player: Player)
	local nowClock = os.clock()
	if nowClock - (lastStartAt[player.UserId] or 0) < MIN_START_GAP then
		return
	end
	lastStartAt[player.UserId] = nowClock

	if not DataService.IsReady(player) then
		sendError(player, "Your data is still loading. Try again in a moment.")
		return
	end
	if RankedRaceService.IsParticipant(player) then
		sendError(player, "Finish your race first.")
		return
	end
	if not isOnPad(player, TriviaConfig.PadReachStuds) then
		sendError(player, "Stand on the TRIVIA pad to play.")
		return
	end

	local trivia = triviaData(player)
	local facts = pickFacts(trivia)
	local run: Run = {
		id = HttpService:GenerateGUID(false),
		facts = facts,
		questions = pickQuestions(facts),
		viewed = {},
		answers = {},
	}
	runs[player.UserId] = run

	local factPayload = {}
	for _, entry in facts do
		table.insert(factPayload, {
			id = entry.id,
			theme = entry.theme,
			headline = entry.headline,
			body = entry.body,
			extra = entry.extra,
			visual = entry.visual,
		})
	end
	local questionPayload = {}
	for _, question in run.questions do
		table.insert(questionPayload, { statement = question.statement })
	end

	send(player, { kind = "run", runId = run.id, facts = factPayload, questions = questionPayload })
end

local function handleView(player: Player, payload: any)
	local run = activeRun(player, payload.runId)
	local index = payload.index
	if not run or type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #run.facts then
		return
	end
	run.viewed[index] = true
end

local function finish(player: Player, run: Run)
	runs[player.UserId] = nil

	local data = DataService.Get(player)
	local trivia = data.trivia
	local day = today()

	local score = 0
	local review = {}
	for i, question in run.questions do
		local correct = run.answers[i] == question.answer
		if correct then
			score += 1
		end
		table.insert(review, {
			statement = question.statement,
			answer = question.answer,
			correct = correct,
			why = question.why,
		})
	end
	local total = #run.questions
	local perfect = score == total

	-- Streak: any finished quiz counts, once per day.
	if trivia.streakDay ~= day then
		trivia.streak = if trivia.streakDay == day - 1 then trivia.streak + 1 else 1
		trivia.streakDay = day
	end

	-- Facts learned = facts the player actually opened (skipped ones do not count).
	local factsSeen = 0
	for index in run.viewed do
		factsSeen += 1
		local id = run.facts[index].id
		if not trivia.learnedFacts[id] then
			trivia.learnedFacts[id] = true
			trivia.factsLearned += 1
		end
	end

	trivia.runsCompleted += 1
	DataService.RecordTriviaCorrect(player, score)
	if perfect then
		trivia.perfectRuns += 1
	end

	if trivia.rewardDay ~= day then
		trivia.rewardDay = day
		trivia.rewardsToday = 0
	end

	local bonus = TriviaConfig.StreakBonus(trivia.streak)
	local coinsAwarded = 0
	local rewardCapped = false
	if perfect then
		if trivia.rewardsToday < TriviaConfig.DailyRewardLimit then
			trivia.rewardsToday += 1
			coinsAwarded = TriviaConfig.RewardCoins + bonus
			data.coins += coinsAwarded
			player:SetAttribute("Coins", data.coins)
		else
			rewardCapped = true
		end
	end

	send(player, {
		kind = "result",
		runId = run.id,
		score = score,
		total = total,
		perfect = perfect,
		coinsAwarded = coinsAwarded,
		baseCoins = TriviaConfig.RewardCoins,
		streakBonus = if coinsAwarded > 0 then bonus else 0,
		rewardCapped = rewardCapped,
		factsSeen = factsSeen,
		factsTotal = #run.facts,
		review = review,
		status = buildStatus(player),
	})

	-- Save when a stored counter moved; a run with no correct answer and no
	-- coins waits for the next save (leave / shutdown).
	if coinsAwarded > 0 or score > 0 then
		task.spawn(DataService.Save, player)
	end
end

local function handleAnswer(player: Player, payload: any)
	local run = activeRun(player, payload.runId)
	local index = payload.index
	local value = payload.value
	if not run or type(value) ~= "boolean" or type(index) ~= "number" then
		return
	end
	-- In order, once each.
	if index ~= #run.answers + 1 or index > #run.questions then
		return
	end

	local question = run.questions[index]
	run.answers[index] = value
	send(player, {
		kind = "feedback",
		runId = run.id,
		index = index,
		correct = value == question.answer,
		answer = question.answer,
		why = question.why,
		extra = question.extra,
	})

	if #run.answers == #run.questions then
		finish(player, run)
	end
end

local function handleQuit(player: Player, payload: any)
	if activeRun(player, payload.runId) then
		runs[player.UserId] = nil
	end
	send(player, buildStatus(player))
end

-- Like a mode queue: a player who stays off the pad for the lobby's exit
-- grace loses the run, and the client is told to close the panel.
local function checkPadExits()
	local nowClock = os.clock()
	for userId in pairs(runs) do
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			runs[userId] = nil
			padExitAt[userId] = nil
		elseif isOnPad(player, 0) then
			padExitAt[userId] = nil
		elseif not padExitAt[userId] then
			padExitAt[userId] = nowClock
		elseif nowClock - padExitAt[userId] >= GameConfig.LobbyPlatformExitGrace then
			runs[userId] = nil
			padExitAt[userId] = nil
			send(player, { kind = "closed", message = "You left the Trivia pad." })
		end
	end
	for userId in pairs(padExitAt) do
		if not runs[userId] then
			padExitAt[userId] = nil
		end
	end
end

local function handleRequest(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return
	end

	local nowClock = os.clock()
	if nowClock - (lastActionAt[player.UserId] or 0) < MIN_ACTION_GAP then
		return
	end
	lastActionAt[player.UserId] = nowClock

	local action = payload.action
	if action == "status" then
		send(player, buildStatus(player))
	elseif action == "start" then
		handleStart(player)
	elseif action == "view" then
		handleView(player, payload)
	elseif action == "answer" then
		handleAnswer(player, payload)
	elseif action == "quit" then
		handleQuit(player, payload)
	end
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function TriviaService.Init()
	local request = Net.get("TriviaRequest")
	if request then
		request.OnServerEvent:Connect(handleRequest)
	else
		warn("[TriviaService] TriviaRequest remote is unavailable")
	end

	Players.PlayerRemoving:Connect(function(player)
		runs[player.UserId] = nil
		padExitAt[player.UserId] = nil
		lastActionAt[player.UserId] = nil
		lastStartAt[player.UserId] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(PAD_CHECK_INTERVAL)
			local ok, err = pcall(checkPadExits)
			if not ok then
				warn(`[TriviaService] Pad check error: {err}`)
			end
		end
	end)
end

return TriviaService
