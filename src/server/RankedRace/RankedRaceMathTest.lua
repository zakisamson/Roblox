--!strict
--[[
	RankedRaceMathTest
	Pure-rule unit tests for Ranked Race (PRD §12).
	Run in Studio (server command bar):

		require(game.ServerScriptService.Server.RankedRace.RankedRaceMathTest).Run()

	No Instance, networking or player state is touched.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Math = require(ReplicatedStorage.Shared.RankedRaceMath)
local Config = require(ReplicatedStorage.Shared.RankedRaceConfig)

local RankedRaceMathTest = {}

function RankedRaceMathTest.Run(): (boolean, { string })
	local failures = {}

	local function check(name: string, actual: any, expected: any)
		if actual ~= expected then
			table.insert(
				failures,
				string.format("%s: got %s expected %s", name, tostring(actual), tostring(expected))
			)
		end
	end

	-- Question timers: Q01–Q05, Q11
	check("Q01", Math.TimerDurationFor(0, Config.AnswerTimers), 7)
	check("Q02", Math.TimerDurationFor(8, Config.AnswerTimers), 6)
	check("Q03", Math.TimerDurationFor(13, Config.AnswerTimers), 5)
	check("Q04", Math.TimerDurationFor(17, Config.AnswerTimers), 4)
	check("Q05", Math.TimerDurationFor(22, Config.AnswerTimers), 3)
	check("Q11", Math.TimerDurationFor(15, Config.AnswerTimers), 4)

	-- Movement: M01–M09
	check("M01", Math.NextPosition(5, Math.BaseMovement(true, false, Config.Movement), 25), 6)
	check("M02", Math.NextPosition(5, Math.BaseMovement(false, false, Config.Movement), 25), 4)
	check("M03", Math.NextPosition(15, Math.BaseMovement(false, false, Config.Movement), 25), 14)
	check("M04", Math.NextPosition(16, Math.BaseMovement(false, true, Config.Movement), 25), 14)
	check("M05", Math.NextPosition(24, 1, 25), 25)
	check("M06", Math.NextPosition(0, Math.BaseMovement(false, false, Config.Movement), 25), 0)
	check("M07", Math.NextPosition(25, 1, 25), 25)
	check("M08", Math.NextPosition(0, -2, 25), 0)
	check("M09", Math.BaseMovement(false, true, Config.Movement), -2)
	-- LateZone: only the final 5 logical positions use the -2 penalty.
	check("M10-pos20", Math.IsLatePenaltyPosition(20, Config.Movement), false)
	check("M10-pos21", Math.IsLatePenaltyPosition(21, Config.Movement), true)
	check("M10-pos25", Math.IsLatePenaltyPosition(25, Config.Movement), true)

	-- Crumbling thresholds: C01–C03, C13
	check("C01", Math.DestructionThreshold(8, 7), 1)
	check("C02", Math.DestructionThreshold(12, 7), 5)
	check("C03", Math.DestructionThreshold(18, 7), 11)
	check("C13", Math.DestructionThreshold(18, 5), 13)

	-- Landing/escape: C07–C11, C14
	local intact = Math.ResolveLanding(false, "Intact", 12, 25)
	check("C07", intact.eliminated, false)
	local unstable = Math.ResolveLanding(false, "Unstable", 12, 25)
	check("C08-survive", unstable.eliminated, false)
	check("C08-escape", unstable.escapeRequired, true)
	local escaped = Math.ResolveLanding(true, "Intact", 13, 25)
	check("C09-survive", escaped.eliminated, false)
	check("C09-clear", escaped.escapeCleared, true)
	local failedEscape = Math.ResolveLanding(true, "Unstable", 13, 25)
	check("C10", failedEscape.eliminated, true)
	check("C10-reason", failedEscape.reason, "ESCAPE_FAILED")
	local grace1 = Math.ResolveLanding(false, "Unstable", 12, 25, 2)
	check("C10-config-1", grace1.escapeQuestionsRemaining, 2)
	local grace2 = Math.ResolveLanding(true, "Unstable", 13, 25, grace1.escapeQuestionsRemaining)
	check("C10-config-2-survive", grace2.eliminated, false)
	check("C10-config-2-remaining", grace2.escapeQuestionsRemaining, 1)
	local grace3 = Math.ResolveLanding(true, "Unstable", 14, 25, grace2.escapeQuestionsRemaining)
	check("C10-config-3", grace3.eliminated, true)
	local crumbled = Math.ResolveLanding(false, "Crumbled", 13, 25)
	check("C11", crumbled.eliminated, true)
	check("C11-reason", crumbled.reason, "CRUMBLED")
	local finish = Math.ResolveLanding(false, "Intact", 25, 25)
	check("C14-finish", finish.reachedFinish, true)
	check("C14-eliminated", finish.eliminated, false)

	-- Match end: E07/E08/E12
	check("E07", Math.MatchEndCondition(1, 2), "LAST_PLAYER_STANDING")
	check("E08", Math.MatchEndCondition(0, 4), "NO_WINNER")
	check("E12", Math.MatchEndCondition(0, 1), "NO_WINNER")

	-- Power-up modifier combination: P16
	check("P16", Math.FinalMovement(1, Math.NetModifier(true, 1, 1, -1)), 1)

	return #failures == 0, failures
end

return RankedRaceMathTest
