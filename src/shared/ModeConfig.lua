--!strict
--[[
	ModeConfig
	Canonical mode catalogue shared by the server and the client
	(True or False - Lobby & Mode Selection SDD v1.0 §4.2 / §6).

	`ModeId` is the stable identity of a mode. Visual names, platform parts
	and decorations can change freely; code, queues and match dispatch must
	always key on the ModeId.

	Mode gameplay differences (MVP):
		BattleGround  - battle royale: no health recovery, ends at 1 survivor
		CasualStage   - SDD rules: recovery at 1 HP, top-3 podium ends the match
		RankedRace    - casual rules, statistics stored separately; disabled
		                by default and shown as Coming Soon

	Queue configuration lives on each entry (SDD §6): Enabled, MinPlayers,
	MaxPlayers, QueueCountdownSeconds and FullQueueCountdownSeconds. The
	server validates these values at startup in ModeRegistry.
]]

local GameConfig = require(script.Parent.GameConfig)

local ModeConfig = {}

ModeConfig.Order = {
	-- "BattleGround", -- temporarily hidden from the lobby
	"CasualStage",
	"RankedRace",
}
ModeConfig.Default = "CasualStage"

-- Old ids kept only for save-data / analytics compatibility. Gameplay and
-- networking must always use the canonical ModeId above.
ModeConfig.LegacyAliases = {
	CASUAL = "CasualStage",
	BG = "BattleGround",
	RANKED = "RankedRace",
}

ModeConfig.Modes = {
	BattleGround = {
		id = "BattleGround",
		label = "BATTLE GROUND",
		shortLabel = "BATTLE GROUND",
		tagline = "Last one standing",
		description = "Answer correctly and survive.",
		accent = Color3.fromRGB(230, 132, 70),
		allowRecovery = false,
		podiumSize = 1,
		ranked = false,

		queue = {
			Enabled = false, -- temporarily disabled; restore when Battle Ground returns
			MinPlayers = 8, -- proposed default; confirm with playtesting
			MaxPlayers = 20, -- MVP target
			QueueCountdownSeconds = 15,
			FullQueueCountdownSeconds = 5,
		},
	},

	CasualStage = {
		id = "CasualStage",
		label = "CASUAL STAGE",
		shortLabel = "CASUAL",
		tagline = "Classic quiz",
		description = "Play for fun and reach the podium.",
		accent = Color3.fromRGB(84, 148, 255),
		allowRecovery = true,
		podiumSize = 3,
		ranked = false,

		queue = {
			Enabled = true,
			MinPlayers = 2, -- placeholder for playtesting
			MaxPlayers = 20,
			QueueCountdownSeconds = 15,
			FullQueueCountdownSeconds = 5,
		},
	},

	RankedRace = {
		id = "RankedRace",
		label = "RANKED RACE",
		shortLabel = "RANKED",
		tagline = "Competitive ladder",
		description = "Casual rules with a separate ranked leaderboard.",
		accent = Color3.fromRGB(226, 190, 92),
		allowRecovery = true,
		podiumSize = 3,
		ranked = true,

		queue = {
			Enabled = true,
			MinPlayers = 2, -- placeholder for playtesting
			MaxPlayers = 10,
			QueueCountdownSeconds = 15,
			FullQueueCountdownSeconds = 5,
		},
	},
}

--[[
	Server-facing aliases. The lobby/queue layer reads flat fields
	(`enabled`, `maxPlayers`, countdown names, `platform`) while gameplay
	reads the canonical nested `queue` table. Keeping both in one module makes
	configuration a single edit point (SDD §6).
]]
local PLATFORM_LAYOUT: { [string]: { position: Vector3, size: Vector3 } } = {
	BattleGround = {
		position = Vector3.new(-26, 0, 366),
		size = Vector3.new(20, 0.8, 20),
	},
	CasualStage = {
		position = Vector3.new(0, 0, 366),
		size = Vector3.new(20, 0.8, 20),
	},
	RankedRace = {
		position = Vector3.new(26, 0, 366),
		size = Vector3.new(20, 0.8, 20),
	},
}

local modesTable = ModeConfig.Modes :: any
for modeId, mode in pairs(modesTable) do
	local queue = mode.queue
	mode.enabled = queue.Enabled
	mode.minPlayers = queue.MinPlayers
	mode.maxPlayers = queue.MaxPlayers
	mode.queueCountdown = queue.QueueCountdownSeconds
	mode.fullQueueCountdown = queue.FullQueueCountdownSeconds
	mode.platform = PLATFORM_LAYOUT[modeId]
end

-- Resolves a raw id (canonical or legacy) to a canonical ModeId, or nil.
function ModeConfig.Resolve(modeId: any): string?
	if type(modeId) ~= "string" then
		return nil
	end
	if ModeConfig.Modes[modeId] then
		return modeId
	end
	local alias = ModeConfig.LegacyAliases[modeId]
	if alias and ModeConfig.Modes[alias] then
		return alias
	end
	return nil
end

function ModeConfig.IsValid(modeId: any): boolean
	return ModeConfig.Resolve(modeId) ~= nil
end

function ModeConfig.Get(modeId: any)
	local resolved = ModeConfig.Resolve(modeId)
	if resolved then
		return ModeConfig.Modes[resolved]
	end
	return ModeConfig.Modes[ModeConfig.Default]
end

-- Effective minimum for the current environment. DevMode lowers every mode
-- to a single player so the flow can be tested solo.
function ModeConfig.MinPlayersFor(modeId: any, devMode: boolean?, devMinPlayers: number?): number
	local mode = ModeConfig.Get(modeId)
	if devMode then
		local dev = devMinPlayers or GameConfig.DevMinPlayers
		return math.max(1, math.min(mode.queue.MinPlayers, dev))
	end
	return mode.queue.MinPlayers
end

function ModeConfig.EffectiveMinPlayers(modeId: any): number
	return ModeConfig.MinPlayersFor(modeId, GameConfig.DevMode, GameConfig.DevMinPlayers)
end

-- DevMode also shortens countdowns so local tests do not sit idle for 15s.
function ModeConfig.EffectiveCountdown(modeId: any, full: boolean): number
	local mode = ModeConfig.Get(modeId)
	local configured = if full then mode.queue.FullQueueCountdownSeconds else mode.queue.QueueCountdownSeconds
	if GameConfig.DevMode then
		return if full then GameConfig.DevFullQueueCountdown else GameConfig.DevQueueCountdown
	end
	return configured
end

return ModeConfig
