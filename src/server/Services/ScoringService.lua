--!strict
--[[
	ScoringService
	Pure scoring rules: base points, streak tiers, streak reset and the health
	recovery condition (SDD §4).

	It mutates the running score/streak fields of the player state, but health
	is applied by the caller through PlayerStateService so damage and healing
	stay in one place.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local ScoringService = {}

function ScoringService.Multiplier(streak: number): number
	for _, tier in ipairs(GameConfig.StreakTiers) do
		if streak >= tier.min then
			return tier.multiplier
		end
	end
	return 1.0
end

function ScoringService.PointsFor(streak: number): number
	return math.floor(GameConfig.BaseScore * ScoringService.Multiplier(streak) + 0.5)
end

--[[
	Applies a correct answer.

	Returns:
		earnedPoints  - points awarded for this question
		multiplier    - multiplier used for this question
		healEligible  - true when the recovery rule is triggered
]]
function ScoringService.ApplyCorrect(state: any): (number, number, boolean)
	state.streak += 1
	state.correctAnswers += 1
	state.highestStreak = math.max(state.highestStreak, state.streak)

	local multiplier = ScoringService.Multiplier(state.streak)
	local earned = ScoringService.PointsFor(state.streak)
	state.score += earned

	local healEligible = state.health == 1
		and state.streak > 0
		and state.streak % GameConfig.RecoveryStreak == 0
		and (GameConfig.AllowRepeatRecovery or not state.recovered)

	return earned, multiplier, healEligible
end

--[[
	Applies an incorrect answer or a timeout: resets the streak and records
	the miss. Damage is applied separately by DamageService.
]]
function ScoringService.ApplyMiss(state: any, timedOut: boolean)
	state.streak = 0
	if timedOut then
		state.unansweredQuestions += 1
	else
		state.incorrectAnswers += 1
	end
end

return ScoringService
