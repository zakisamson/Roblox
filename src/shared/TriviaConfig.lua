--!strict
--[[
	TriviaConfig
	Tunable values for the solo Trivia Mode (Trivia Mode MVP).

	One run = FactsPerRun random facts, then QuestionsPerRun True/False
	questions about those facts. A perfect run pays RewardCoins plus the
	streak bonus, at most DailyRewardLimit times per day. The day starts at
	00:00 UTC shifted by DailyResetUtcOffsetHours.

	The daily streak goes up once per day when the player finishes at least
	one quiz (any score) and resets when a whole day is missed.
]]

local TriviaConfig = {}

TriviaConfig.FactsPerRun = 10
TriviaConfig.QuestionsPerRun = 5

TriviaConfig.RewardCoins = 10
TriviaConfig.DailyRewardLimit = 3
TriviaConfig.DailyResetUtcOffsetHours = 0

-- Highest tier first: the first entry whose minDays the streak reaches wins.
TriviaConfig.StreakBonuses = {
	{ minDays = 5, coins = 2 },
	{ minDays = 3, coins = 1 },
}

-- Lobby pad. Kept away from the mode platforms (z = 366) and the spawn.
TriviaConfig.Pad = {
	position = Vector3.new(-30, 0, 322),
	size = Vector3.new(14, 0.8, 14),
	accent = Color3.fromRGB(150, 110, 230),
	label = "TRIVIA",
	tagline = "Learn 10 facts, earn coins",
}

-- Extra studs around the pad the server accepts when a run is started, so
-- a player standing on the edge is not refused because of latency.
TriviaConfig.PadReachStuds = 6

local SECONDS_PER_DAY = 86400

function TriviaConfig.DayIndex(unixTime: number): number
	return math.floor((unixTime + TriviaConfig.DailyResetUtcOffsetHours * 3600) / SECONDS_PER_DAY)
end

-- Unix time when the day after `dayIndex` starts.
function TriviaConfig.DayEndsAt(dayIndex: number): number
	return (dayIndex + 1) * SECONDS_PER_DAY - TriviaConfig.DailyResetUtcOffsetHours * 3600
end

function TriviaConfig.StreakBonus(streakDays: number): number
	for _, tier in TriviaConfig.StreakBonuses do
		if streakDays >= tier.minDays then
			return tier.coins
		end
	end
	return 0
end

return TriviaConfig
