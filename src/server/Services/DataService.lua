--!strict
--[[
	DataService
	Persistent player data through DataStoreService (SDD Â§11.3).

	Safety rules:
	- a failed load never overwrites stored data with defaults
	- saves are skipped when the load failed
	- retries use pcall with backoff
	- a session cache prevents duplicate requests within one server
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local STORE_NAME = "TrueOrFalse_PlayerData_v1"
local RETRIES = 3

local DataService = {}

type Session = {
	data: any,
	loaded: boolean,
	canSave: boolean,
}

-- DataStoreService:GetDataStore can throw when the place is not published to
-- the web (the default for a freshly opened .rbxlx) or when API access is
-- disabled. The game must stay playable in that case, just without saving.
local storeOk, storeResult = pcall(function()
	return DataStoreService:GetDataStore(STORE_NAME)
end)

local store = if storeOk then storeResult else nil
local sessions: { [number]: Session } = {}

if not store then
	warn(`[DataService] DataStore unavailable ({storeResult}); statistics will not be saved this session`)
end

local function emptyStatistics()
	return {
		totalMatches = 0,
		totalWins = 0,
		totalPodiums = 0,
		totalQuestionsAnswered = 0,
		totalCorrectAnswers = 0,
		highestStreak = 0,
		totalScore = 0,
	}
end

-- Trivia Mode progress (see TriviaService). seenFacts drives "no repeats
-- until the pool runs out"; learnedFacts counts facts the player opened.
local function emptyTrivia()
	return {
		seenFacts = {},
		learnedFacts = {},
		factsLearned = 0,
		perfectRuns = 0,
		runsCompleted = 0,
		streak = 0,
		streakDay = 0,
		rewardDay = 0,
		rewardsToday = 0,
		-- Trivia true/false questions answered correctly, all time.
		correctAnswers = 0,
	}
end

-- Wins across every mode (casual, battle royale and ranked together).
-- `week` is only valid while `weekIndex` matches GameConfig.WeekIndex(now);
-- an older weekIndex means the counter belongs to a past week and reads as 0.
local function emptyWins()
	return {
		allTime = 0,
		week = 0,
		weekIndex = 0,
	}
end

local function currentWeek(): number
	return GameConfig.WeekIndex(os.time())
end

local function defaultData()
	return {
		version = 1,
		-- Soft currency. Trivia Mode is the first source.
		coins = 0,
		wins = emptyWins(),
		trivia = emptyTrivia(),
		-- Casual + battle royale share this aggregate.
		statistics = emptyStatistics(),
		-- Ranked keeps its own counters so casual games never affect rank.
		statisticsRanked = emptyStatistics(),
		collection = {
			books = {},
			equippedBook = nil,
		},
		-- Ranked free daily power-ups; day = 0 refills on first use (see DailyPowerups).
		dailyPowerups = { day = 0 },
		-- Ranked power-ups bought with Robux; they never expire.
		purchasedPowerups = {},
		-- Recent ProcessReceipt purchase ids, so a retried receipt is not granted twice.
		processedReceipts = {},
	}
end

-- Forward-compatible migration point. Bump `version` and migrate here.
local function migrate(data: any)
	if type(data) ~= "table" then
		return defaultData()
	end

	data.version = data.version or 1
	if type(data.statistics) ~= "table" then
		data.statistics = emptyStatistics()
	end
	if type(data.statisticsRanked) ~= "table" then
		data.statisticsRanked = emptyStatistics()
	end
	if type(data.collection) ~= "table" then
		data.collection = { books = {}, equippedBook = nil }
	end
	if type(data.collection.books) ~= "table" then
		data.collection.books = {}
	end
	if type(data.dailyPowerups) ~= "table" then
		data.dailyPowerups = { day = 0 }
	end
	if type(data.purchasedPowerups) ~= "table" then
		data.purchasedPowerups = {}
	end
	if type(data.processedReceipts) ~= "table" then
		data.processedReceipts = {}
	end
	if type(data.coins) ~= "number" then
		data.coins = 0
	end
	if type(data.wins) ~= "table" then
		-- Profiles saved before `wins` existed: carry the per-mode win counts
		-- over so the all-time total does not start from zero.
		data.wins = emptyWins()
		data.wins.allTime = (tonumber(data.statistics.totalWins) or 0)
			+ (tonumber(data.statisticsRanked.totalWins) or 0)
	else
		for key, value in emptyWins() do
			if type(data.wins[key]) ~= type(value) then
				data.wins[key] = value
			end
		end
	end
	if type(data.trivia) ~= "table" then
		data.trivia = emptyTrivia()
	else
		for key, value in emptyTrivia() do
			if type(data.trivia[key]) ~= type(value) then
				data.trivia[key] = value
			end
		end
	end
	return data
end

-- Conditions that can never succeed by retrying: Studio without "Enable Studio
-- Access to API Services", or a place that is not published. Retrying only
-- spams the output window and stalls the player for several seconds.
local PERMANENT_ERRORS = {
	"studio access to apis is not allowed",
	"not published",
	"studioaccessnotallowed",
}

local function isPermanentFailure(err: any): boolean
	local message = string.lower(tostring(err))
	for _, fragment in PERMANENT_ERRORS do
		if string.find(message, fragment, 1, true) then
			return true
		end
	end
	return false
end

local function loadWithRetry(player: Player)
	local key = `player_{player.UserId}`

	if not store then
		return false, defaultData()
	end

	for attempt = 1, RETRIES do
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)

		if ok then
			return true, if result then migrate(result) else defaultData()
		end

		warn(`[DataService] Load attempt {attempt} failed for {player.Name}: {result}`)
		if isPermanentFailure(result) then
			break
		end
		task.wait(attempt * 1.5)
	end

	return false, defaultData()
end

function DataService.Load(player: Player)
	if sessions[player.UserId] then
		return
	end

	local session: Session = {
		data = defaultData(),
		loaded = false,
		canSave = false,
	}
	sessions[player.UserId] = session

	task.spawn(function()
		local ok, data = loadWithRetry(player)

		-- The player may have left while loading.
		if not sessions[player.UserId] then
			return
		end

		session.data = data
		session.loaded = true
		session.canSave = ok

		if not ok then
			warn(`[DataService] Using temporary data for {player.Name}; saving disabled this session`)
		end
	end)
end

function DataService.Get(player: Player)
	local session = sessions[player.UserId]
	if not session then
		return defaultData()
	end
	return session.data
end

function DataService.IsReady(player: Player): boolean
	local session = sessions[player.UserId]
	return session ~= nil and session.loaded
end

-- Returns the statistics block for the mode that was just played. Ranked gets
-- its own counters; every other mode shares the general block.
function DataService.GetStatistics(player: Player, modeId: string?)
	local session = sessions[player.UserId]
	if not session then
		return emptyStatistics()
	end
	if modeId == "RankedRace" then
		return session.data.statisticsRanked
	end
	return session.data.statistics
end

-- Applies one completed match to the player's cached statistics and appends a
-- reward. Ranked matches use a separate counter so they never mix with casual
-- or battle-royale games. Saving is deferred to Save().
function DataService.RecordMatch(player: Player, entry: any, reward: any?, modeId: string?)
	local session = sessions[player.UserId]
	if not session then
		return
	end

	local stats = if modeId == "RankedRace" then session.data.statisticsRanked else session.data.statistics
	stats.totalMatches += 1
	if entry.rank == 1 then
		stats.totalWins += 1

		local wins = session.data.wins
		local week = currentWeek()
		if wins.weekIndex ~= week then
			wins.weekIndex = week
			wins.week = 0
		end
		wins.allTime += 1
		wins.week += 1
	end
	if entry.rank <= 3 then
		stats.totalPodiums += 1
	end
	stats.totalQuestionsAnswered += entry.correctAnswers + entry.incorrectAnswers + entry.unansweredQuestions
	stats.totalCorrectAnswers += entry.correctAnswers
	stats.highestStreak = math.max(stats.highestStreak, entry.highestStreak)
	stats.totalScore += entry.score

	if reward then
		table.insert(session.data.collection.books, reward)
	end
end

-- Adds correctly answered Trivia questions from one finished run.
function DataService.RecordTriviaCorrect(player: Player, count: number)
	local session = sessions[player.UserId]
	if not session or count <= 0 then
		return
	end
	session.data.trivia.correctAnswers += count
end

-- Player records in one read. `winsThisWeek` is already 0 when the stored
-- counter belongs to a past week, so callers never see last week's wins.
function DataService.GetRecords(player: Player)
	local data = DataService.Get(player)
	local wins = data.wins
	local week = currentWeek()
	return {
		winsAllTime = wins.allTime,
		winsThisWeek = if wins.weekIndex == week then wins.week else 0,
		weekEndsAt = GameConfig.WeekEndsAt(week),
		triviaCorrect = data.trivia.correctAnswers,
	}
end

-- False when this session runs on temporary data (load failed or no DataStore).
function DataService.CanSave(player: Player): boolean
	local session = sessions[player.UserId]
	return store ~= nil and session ~= nil and session.canSave
end

-- Returns true once the data is stored.
function DataService.Save(player: Player): boolean
	local session = sessions[player.UserId]
	if not store or not session or not session.canSave then
		return false
	end

	local key = `player_{player.UserId}`
	local payload = session.data

	for attempt = 1, RETRIES do
		local ok, err = pcall(function()
			store:SetAsync(key, payload)
		end)

		if ok then
			return true
		end

		warn(`[DataService] Save attempt {attempt} failed for {player.Name}: {err}`)
		task.wait(attempt)
	end

	warn(`[DataService] Giving up saving {player.Name} this session`)
	return false
end

function DataService.Release(player: Player)
	DataService.Save(player)
	sessions[player.UserId] = nil
end

function DataService.SaveAll()
	for userId in pairs(sessions) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			DataService.Save(player)
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	DataService.Load(player)
end)

Players.PlayerRemoving:Connect(function(player)
	task.spawn(function()
		DataService.Release(player)
	end)
end)

-- Load players who were already in the server (e.g. Studio play-test order).
for _, player in ipairs(Players:GetPlayers()) do
	DataService.Load(player)
end

return DataService
