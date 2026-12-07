--!strict
--[[
	RankedRaceMath
	Pure calculation rules for Ranked Race. No Roblox services, Instances,
	timers or state are used here, which keeps the rules independently
	testable.
]]

local RankedRaceMath = {}

export type TimerTier = {
	Min: number,
	Max: number,
	Duration: number,
}

export type MovementConfig = {
	Correct: number,
	WrongEarly: number,
	WrongLate: number,
	LatePenaltyStart: number,
}

export type EffectEvent = {
	id: string?,
	kind: string?,
	modifier: number,
	sourceUserId: number?,
	createdAt: number?,
}

function RankedRaceMath.ClampPosition(position: number, trackLength: number): number
	return math.clamp(math.floor(position + 0.5), 0, trackLength)
end

function RankedRaceMath.TimerTierFor(position: number, tiers: { TimerTier }): TimerTier?
	for _, tier in ipairs(tiers) do
		if position >= tier.Min and position <= tier.Max then
			return tier
		end
	end
	return nil
end

function RankedRaceMath.TimerDurationFor(position: number, tiers: { TimerTier }, fallback: number?): number
	local tier = RankedRaceMath.TimerTierFor(position, tiers)
	if tier then
		return tier.Duration
	end
	return fallback or 0
end

-- A question captures whether it started in the late penalty zone. This is
-- why the result never depends on the position at answer/submission time.
function RankedRaceMath.IsLatePenaltyPosition(position: number, movement: MovementConfig): boolean
	return position >= movement.LatePenaltyStart
end

function RankedRaceMath.BaseMovement(isCorrect: boolean, penaltyZoneLate: boolean, movement: MovementConfig): number
	if isCorrect then
		return movement.Correct
	end
	if penaltyZoneLate then
		return movement.WrongLate
	end
	return movement.WrongEarly
end

function RankedRaceMath.SumModifiers(effects: { EffectEvent }): number
	local total = 0
	for _, effect in ipairs(effects) do
		total += effect.modifier or 0
	end
	return total
end

function RankedRaceMath.FinalMovement(baseMovement: number, modifier: number): number
	return baseMovement + modifier
end

function RankedRaceMath.DestructionThreshold(globalProgressPeak: number, safetyGap: number): number
	return math.max(0, globalProgressPeak - safetyGap)
end

-- "Behind the threshold" is a strict comparison: positions 0 .. threshold-1
-- are eligible. The threshold position itself remains safe.
function RankedRaceMath.IsBehindThreshold(position: number, threshold: number): boolean
	return position >= 0 and position < threshold
end

function RankedRaceMath.NextPosition(position: number, movement: number, trackLength: number): number
	return RankedRaceMath.ClampPosition(position + movement, trackLength)
end

function RankedRaceMath.NetModifier(selfBuffActive: boolean, debuffEvents: number, selfModifier: number, debuffModifier: number): number
	local total = if selfBuffActive then selfModifier else 0
	total += math.max(0, debuffEvents) * debuffModifier
	return total
end

export type LandingResolution = {
	eliminated: boolean,
	escapeRequired: boolean,
	escapeCleared: boolean,
	escapeQuestionsRemaining: number,
	reachedFinish: boolean,
	reason: string?,
}-- Pure landing/escape rule (PRD §6.5 / §7.1). A player who already has an
-- escape requirement must land on Intact; merely landing on another Unstable
-- node is not an escape.
function RankedRaceMath.ResolveLanding(
	hadEscapeRequirement: boolean,
	landingState: string,
	targetPosition: number,
	trackLength: number,
	escapeOpportunities: number?
): LandingResolution
	local opportunities = math.max(1, escapeOpportunities or 1)

	if landingState == "Crumbled" then
		return {
			eliminated = true,
			escapeRequired = false,
			escapeCleared = false,
			escapeQuestionsRemaining = 0,
			reachedFinish = false,
			reason = "CRUMBLED",
		}
	end

	if hadEscapeRequirement and landingState ~= "Intact" then
		-- Configurable grace: with N opportunities, landing on Unstable while
		-- N > 1 consumes one opportunity and survives. The baseline N = 1 is
		-- eliminated on the first failed escape.
		if landingState == "Unstable" and opportunities > 1 then
			return {
				eliminated = false,
				escapeRequired = true,
				escapeCleared = false,
				escapeQuestionsRemaining = opportunities - 1,
				reachedFinish = false,
				reason = nil,
			}
		end
		return {
			eliminated = true,
			escapeRequired = false,
			escapeCleared = false,
			escapeQuestionsRemaining = 0,
			reachedFinish = false,
			reason = "ESCAPE_FAILED",
		}
	end

	local intact = landingState == "Intact"
	return {
		eliminated = false,
		escapeRequired = landingState == "Unstable",
		escapeCleared = hadEscapeRequirement and intact,
		escapeQuestionsRemaining = if landingState == "Unstable" then opportunities else 0,
		reachedFinish = intact and targetPosition >= trackLength,
		reason = nil,
	}
end

-- Match-end rule for Last Player Standing / no winner. First-to-finish is
-- claimed directly by the finish path and never passes through this helper.
function RankedRaceMath.MatchEndCondition(remainingRacing: number, initialPlayers: number): string?
	if remainingRacing <= 0 then
		return "NO_WINNER"
	end
	if initialPlayers > 1 and remainingRacing == 1 then
		return "LAST_PLAYER_STANDING"
	end
	return nil
end

return RankedRaceMath
