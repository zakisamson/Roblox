--!strict
--[[
	RankedRaceConfig
	Single source of truth for the Ranked Race prototype (PRD §10).

	Every gameplay value used by the race modules lives here. Keep pure math
	out of this file; RankedRaceMath accepts these values as arguments so the
	calculation rules stay testable without Roblox Instances.
]]

local RankedRaceConfig = {}

RankedRaceConfig.Version = "1.0.0"

-- Logical track: 0 is the start, 25 is the finish. One logical unit is one
-- physical landing node built by RankedRace/MapService.
RankedRaceConfig.TrackLength = 25
RankedRaceConfig.SafetyGap = 7

RankedRaceConfig.AnswerTimers = {
	{ Min = 0, Max = 4, Duration = 7 },
	{ Min = 5, Max = 9, Duration = 6 },
	{ Min = 10, Max = 14, Duration = 5 },
	{ Min = 15, Max = 19, Duration = 4 },
	{ Min = 20, Max = 24, Duration = 3 },
}

RankedRaceConfig.Movement = {
	Correct = 1,
	WrongEarly = -1,
	WrongLate = -2,
	-- Wrong answers only drop -2 on the final 5 logical positions (21–25).
	-- Positions 0–20 use the normal -1 penalty.
	LatePenaltyStart = 21,
}

RankedRaceConfig.Effects = {
	SelfBuffModifier = 1,
	DebuffModifier = -1,

	-- Shared across every player for the whole match, not per player.
	GlobalDebuffMaxActivations = 3,
	-- PRD leaves the initial duration open. Change this one value to tune it.
	GlobalDebuffCooldown = 30,

	-- Free daily power-ups, saved with player data. Each new day refills every
	-- kind back to this amount; unused ones expire instead of stacking.
	-- A Global Debuff also needs the shared server pool above to be available.
	DailyFree = {
		SelfBuff = 1,
		TargetedDebuff = 1,
		GlobalDebuff = 1,
	},
	-- The day rolls over at 00:00 at this UTC offset (0 = midnight UTC).
	DailyResetUtcOffsetHours = 0,
	MaxPendingDebuffsPerPlayer = 8,

	-- Robux developer products sold once the free daily one is used up.
	-- Prices are set in Creator Hub > Monetization > Developer Products.
	Products = {
		SelfBuff = 3748045368,
		TargetedDebuff = 3748045451,
		GlobalDebuff = 3748045453,
	},
	-- A purchase completed within this many seconds of its prompt is used
	-- right away on the same target; otherwise it is kept as a saved charge.
	PurchaseIntentSeconds = 120,
}

RankedRaceConfig.Platform = {
	-- Visual warning duration before a logically Unstable node becomes
	-- Crumbled. Survival is still resolved by the question-based escape rule,
	-- never by this presentation timer alone.
	WarningDuration = 3,
	UnstableEscapeQuestions = 1,
	RegenerationEnabled = false,
}

RankedRaceConfig.Match = {
	StartingDuration = 2.5,
	QuestionGap = 0.65,
	ResultsDuration = 6,
	EliminationLobbyDelay = 2.25,
	TickInterval = 0.04,
	PowerupTickInterval = 0.5,
	-- Safety valve for a prototype server. A race that hits this limit ends
	-- without a winner instead of leaving the server stuck forever.
	MaxDuration = 900,
}

RankedRaceConfig.Security = {
	AnswerRateLimit = 0.08,
	PowerupRateLimit = 0.35,
	RequestIdTTL = 20,
	MaxStringLength = 64,
}

RankedRaceConfig.Map = {
	-- Both maps are prebuilt, editable Models under Workspace.RankedRaceMaps.
	-- MapService never derives gameplay from geometry: every Model must expose
	-- exactly one landing node per logical Progress ID (0..25), identified by
	-- its ProgressId IntValue (or its Start / Progress_NN / Finish name).
	ContainerName = "RankedRaceMaps",

	-- If a place has not synced the editable map Models (for example a Rojo
	-- session that only pushed scripts), MapService builds both layouts at
	-- runtime so a match can still start. The editor-authored Models always
	-- win when present.
	AllowRuntimeFallback = true,

	Maps = {
		{
			Name = "Straight Track",
			ModelName = "StraightTrack",
			Layout = "Linear",
			IntactColor = Color3.fromRGB(118, 196, 132),
			UnstableColor = Color3.fromRGB(232, 170, 72),
			CrumbledColor = Color3.fromRGB(70, 62, 58),
			StartColor = Color3.fromRGB(94, 172, 240),
			FinishColor = Color3.fromRGB(235, 204, 92),
		},
		{
			Name = "Spiraling Tower",
			ModelName = "SpiralingTower",
			Layout = "Spiral",
			IntactColor = Color3.fromRGB(104, 210, 226),
			UnstableColor = Color3.fromRGB(244, 132, 202),
			CrumbledColor = Color3.fromRGB(58, 45, 72),
			StartColor = Color3.fromRGB(118, 228, 160),
			FinishColor = Color3.fromRGB(198, 152, 255),
		},
	},
}

RankedRaceConfig.Logging = true

return RankedRaceConfig
