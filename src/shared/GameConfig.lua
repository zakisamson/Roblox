--!strict
--[[
	GameConfig
	Central, editable match configuration (SDD §2.1, §4).
	Only the server should treat these values as authoritative; the client
	receives the values it needs through remote payloads.
]]

local GameConfig = {}

GameConfig.Version = "1.2"

-- ---------------------------------------------------------------------------
-- Match / lobby
-- ---------------------------------------------------------------------------

GameConfig.MinPlayers = 8
GameConfig.MaxPlayers = 50

-- DevMode lowers the minimum player requirement so the game can be tested
-- solo or with a friend. Set DevMode = false before a real release.
GameConfig.DevMode = true
GameConfig.DevMinPlayers = 1

-- DevMode convenience: when this names a mode, every player in the lobby is
-- moved onto that mode platform and queued automatically, so a playtest goes
-- straight into a match without pressing READY. Honoured only while DevMode
-- is true. Set to nil before a real release.
GameConfig.DevAutoReadyMode = nil :: string?

GameConfig.InitialHealth = 3
GameConfig.MaxHealth = 3
GameConfig.DamagePerMiss = 1

GameConfig.BaseScore = 10

-- Consecutive correct answers required to recover 1 HP while at 1 HP.
GameConfig.RecoveryStreak = 5

-- SDD §4.4 / §17.1: allow recovery to happen multiple times per match.
-- Set to false if playtesting shows it is too generous.
GameConfig.AllowRepeatRecovery = true

-- SDD §6.3: match ends when this many (or fewer) players remain.
GameConfig.PodiumSize = 3

-- ---------------------------------------------------------------------------
-- Timing (seconds)
-- ---------------------------------------------------------------------------

GameConfig.SessionDuration = 300
GameConfig.StartingDuration = 2.5
GameConfig.RoundIntroDuration = 2
-- Results stay on screen for a synchronized five-second countdown.
GameConfig.ResultsDuration = 5
GameConfig.ResultsSlideDuration = 0.45
GameConfig.ResultsReturnBuffer = 0.25

-- Queue timing lives per mode in Shared/ModeConfig. DevMode shortens the
-- countdowns so a full 15 second wait is not needed during local tests.
GameConfig.DevQueueCountdown = 3
GameConfig.DevFullQueueCountdown = 2

-- How often the lobby queue engine validates platforms and countdowns.
GameConfig.QueueTick = 0.2

-- Lobby queue hardening / UX timing (Lobby & Mode Selection SDD §7 / §10).
-- Minimum seconds between accepted Ready/Unready requests from one player.
GameConfig.LobbyActionCooldown = 0.35
-- A ready player must remain outside their platform this long before being
-- automatically removed from the queue.
GameConfig.LobbyPlatformExitGrace = 0.5
-- Mode cooldown after a dispatch finishes, before the queue accepts players.
GameConfig.QueueCooldown = 1

-- Server loop timing.
GameConfig.AnswerTick = 0.05
GameConfig.AnswerGrace = 0.06

-- ---------------------------------------------------------------------------
-- Scoring
-- ---------------------------------------------------------------------------

-- Multiplier tiers, highest matching tier wins.
GameConfig.StreakTiers = {
	{ min = 10, multiplier = 2.0 },
	{ min = 5, multiplier = 1.5 },
	{ min = 3, multiplier = 1.2 },
	{ min = 1, multiplier = 1.0 },
}

-- ---------------------------------------------------------------------------
-- Networking
-- ---------------------------------------------------------------------------

-- Minimum seconds between accepted submissions from one player.
GameConfig.AnswerCooldown = 0.15

-- ---------------------------------------------------------------------------
-- Presentation
-- ---------------------------------------------------------------------------
-- Sound ids are optional. Empty strings are ignored safely by AudioController,
-- so the game runs with no audio assets configured.
GameConfig.Sounds = {
	AnswerCorrect = "",
	AnswerWrong = "",
	SniperShot = "",
	Eliminated = "",
	Victory = "",
	Countdown = "",
}

-- ---------------------------------------------------------------------------
-- Player records
-- ---------------------------------------------------------------------------

-- Weekly win counters reset every Monday 00:00 at this UTC offset (0 = UTC,
-- same convention as TriviaConfig.DailyResetUtcOffsetHours).
GameConfig.WeeklyResetUtcOffsetHours = 0

local SECONDS_PER_WEEK = 7 * 86400
-- Unix time 0 is a Thursday; Monday 1970-01-05 00:00 UTC is 4 days later.
local FIRST_MONDAY = 4 * 86400

-- Week number used to tell whether a stored weekly counter is still current.
function GameConfig.WeekIndex(unixTime: number): number
	local shifted = unixTime + GameConfig.WeeklyResetUtcOffsetHours * 3600
	return math.floor((shifted - FIRST_MONDAY) / SECONDS_PER_WEEK)
end

-- Unix time when the week after `weekIndex` starts.
function GameConfig.WeekEndsAt(weekIndex: number): number
	return (weekIndex + 1) * SECONDS_PER_WEEK + FIRST_MONDAY - GameConfig.WeeklyResetUtcOffsetHours * 3600
end

function GameConfig.MinimumPlayers(): number
	if GameConfig.DevMode then
		return math.max(1, math.min(GameConfig.MinPlayers, GameConfig.DevMinPlayers))
	end
	return GameConfig.MinPlayers
end

return GameConfig
