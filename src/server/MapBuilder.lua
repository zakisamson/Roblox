--!strict
--[[
	MapBuilder
	Finds the lobby, the arena and the Trivia pad that are saved in the place
	(Workspace.Map) and hands their parts to gameplay code. Nothing is built
	here: move, resize or restyle anything in Studio's editor, save the place,
	and the game follows. Only lighting is still set from code.

	Lookups go through CollectionService tags (and the ModeId attribute), so
	the parts can sit in any folder under Workspace.Map:
		LobbySpawn   - where players wait before a match
		ArenaSpawn   - individual arena spawn positions (sorted by name)
		SniperBarrel - the part the client aims/fires from for visual effects
		ModeZone     - invisible volume over a mode pad; attribute ModeId
		TriviaZone   - invisible volume over the Trivia pad
	A mode's sign is the part named Sign_<ModeId>; LobbyService writes its
	Count and Status labels.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)

local MapBuilder = {}

local MAP_NAME = "Map"

local lobbySpawn: BasePart? = nil
local arenaSpawns: { BasePart } = {}
local sniperBarrel: BasePart? = nil
local modeZones: { [string]: BasePart } = {}
local modeSigns: { [string]: { [string]: TextLabel } } = {}
local triviaZone: BasePart? = nil

local function missing(what: string)
	warn(`[MapBuilder] {what} not found under Workspace.{MAP_NAME}; check the place in Studio`)
end

-- Tagged BaseParts that live under the map folder, so stray copies elsewhere
-- (a model in ServerStorage, a test part) are ignored.
local function taggedParts(map: Instance, tagName: string): { BasePart }
	local parts = {}
	for _, instance in ipairs(CollectionService:GetTagged(tagName)) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(map) then
			table.insert(parts, instance)
		end
	end
	return parts
end

local function firstTagged(map: Instance, tagName: string): BasePart?
	return taggedParts(map, tagName)[1]
end

-- "ArenaSpawn_2" before "ArenaSpawn_10".
local function spawnOrder(a: BasePart, b: BasePart): boolean
	local na = tonumber(string.match(a.Name, "(%d+)$")) or 0
	local nb = tonumber(string.match(b.Name, "(%d+)$")) or 0
	if na ~= nb then
		return na < nb
	end
	return a.Name < b.Name
end

local function signLabels(sign: Instance): { [string]: TextLabel }?
	local labels = {}
	for _, key in ipairs({ "Title", "Tagline", "Count", "Status" }) do
		local label = sign:FindFirstChild(key, true)
		if not (label and label:IsA("TextLabel")) then
			return nil
		end
		labels[string.lower(key)] = label
	end
	return labels
end

-- ---------------------------------------------------------------------------
-- Lighting
-- ---------------------------------------------------------------------------

function MapBuilder.SetupLighting()
	Lighting.Ambient = Color3.fromRGB(90, 92, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 124, 134)
	Lighting.Brightness = 2.4
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 8
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.6

	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.32
		atmosphere.Offset = 0.15
		atmosphere.Color = Color3.fromRGB(199, 206, 214)
		atmosphere.Decay = Color3.fromRGB(106, 112, 125)
		atmosphere.Glare = 0.15
		atmosphere.Haze = 1.6
		atmosphere.Parent = Lighting
	end

	-- Keep the skybox faces at their built-in defaults (rbxasset://sky/*.tex).
	-- The old rbxassetid://1011290..1011295 IDs are no longer sky textures, so
	-- assigning them logs "Asset type does not match requested type" and leaves
	-- the sky unfinished.
	if not Lighting:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.StarCount = 0
		sky.Parent = Lighting
	end
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function MapBuilder.Bind()
	lobbySpawn = nil
	arenaSpawns = {}
	sniperBarrel = nil
	table.clear(modeZones)
	table.clear(modeSigns)
	triviaZone = nil

	MapBuilder.SetupLighting()

	local map = Workspace:FindFirstChild(MAP_NAME)
	if not map then
		warn(`[MapBuilder] Workspace.{MAP_NAME} is missing; the lobby and arena must be saved in the place`)
		return
	end

	lobbySpawn = firstTagged(map, "LobbySpawn")
	if not lobbySpawn then
		missing("LobbySpawn")
	end

	arenaSpawns = taggedParts(map, "ArenaSpawn")
	table.sort(arenaSpawns, spawnOrder)
	if #arenaSpawns == 0 then
		missing("ArenaSpawn")
	end

	sniperBarrel = firstTagged(map, "SniperBarrel")
	if not sniperBarrel then
		missing("SniperBarrel")
	end

	for _, zone in ipairs(taggedParts(map, "ModeZone")) do
		local modeId = ModeConfig.Resolve(zone:GetAttribute("ModeId"))
		if modeId then
			modeZones[modeId] = zone
		end
	end
	for _, modeId in ipairs(ModeConfig.Order) do
		if not modeZones[modeId] then
			missing(`ModeZone for {modeId}`)
		end
		local sign = map:FindFirstChild(`Sign_{modeId}`, true)
		local labels = sign and signLabels(sign)
		if labels then
			modeSigns[modeId] = labels
		else
			missing(`Sign_{modeId} with Title/Tagline/Count/Status labels`)
		end
	end

	triviaZone = firstTagged(map, "TriviaZone")
	if not triviaZone then
		missing("TriviaZone")
	end
end

function MapBuilder.GetLobbySpawn(): BasePart?
	return lobbySpawn
end

function MapBuilder.GetArenaSpawns(): { BasePart }
	return arenaSpawns
end

function MapBuilder.GetSniperBarrel(): BasePart?
	return sniperBarrel
end

function MapBuilder.GetModeZones(): { [string]: BasePart }
	return modeZones
end

function MapBuilder.GetModeSigns(): { [string]: { [string]: TextLabel } }
	return modeSigns
end

function MapBuilder.GetTriviaZone(): BasePart?
	return triviaZone
end

return MapBuilder
