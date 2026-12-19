--!strict
--[[
	MapBuilder
	Procedurally builds the lobby, the battle-ground island arena and the
	central sniper tower (SDD §5.1 / §8.2 / §13).

	Gameplay code finds interactable geometry through CollectionService tags,
	never through hard-coded asset names, so themes can be swapped.

	Tags:
		LobbySpawn   - where players wait before a match
		ArenaSpawn   - individual arena spawn positions
		SniperTower  - tower structure root
		SniperBarrel - the part the client aims/fires from for visual effects
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ThemeConfig = require(ReplicatedStorage.Shared.ThemeConfig)
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)
local TriviaConfig = require(ReplicatedStorage.Shared.TriviaConfig)

local MapBuilder = {}

local LOBBY_POSITION = Vector3.new(0, 0, 340)
local ARENA_RADIUS = 72
local SPAWN_COUNT = 20
local SPAWN_RADIUS = 58

local mapFolder: Folder? = nil
local lobbySpawn: BasePart? = nil
local arenaSpawns: { BasePart } = {}
local sniperBarrel: BasePart? = nil
local modeZones: { [string]: BasePart } = {}
local modeSigns: { [string]: { [string]: TextLabel } } = {}
local triviaZone: BasePart? = nil

local function tag(instance: Instance, tagName: string)
	CollectionService:AddTag(instance, tagName)
end

local function makePart(props: { [string]: any }, parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function label(parent: Instance, name: string, text: string, font: Enum.Font, textSize: number, color: Color3): TextLabel
	local instance = Instance.new("TextLabel")
	instance.Name = name
	instance.BackgroundTransparency = 1
	instance.Font = font
	instance.Text = text
	instance.TextColor3 = color
	instance.TextSize = textSize
	instance.TextXAlignment = Enum.TextXAlignment.Center
	instance.TextYAlignment = Enum.TextYAlignment.Center
	instance.Parent = parent
	return instance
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
-- Lobby
-- ---------------------------------------------------------------------------

local function buildSign(parent: Instance)
	local sign = makePart({
		Name = "Sign",
		Size = Vector3.new(40, 12, 1.5),
		CFrame = CFrame.new(LOBBY_POSITION + Vector3.new(0, 16, -42)),
		Color = Color3.fromRGB(28, 30, 38),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	}, parent)

	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Back
	surface.CanvasSize = Vector2.new(800, 240)
	surface.Parent = sign

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = "TRUE OR FALSE"
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextScaled = true
	label.Parent = surface

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.PaddingTop = UDim.new(0.2, 0)
	padding.PaddingBottom = UDim.new(0.2, 0)
	padding.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = ThemeConfig.Current().accentColor
	stroke.Parent = label
end

-- Trivia pad: solo mode, no queue. The client opens the Trivia panel while
-- the player stands on it; TriviaService checks the same zone on start.
local function buildTriviaPad(parent: Instance)
	local config = TriviaConfig.Pad
	local position = config.position
	local size = config.size

	local folder = Instance.new("Folder")
	folder.Name = "TriviaPad"
	folder.Parent = parent

	local pad = makePart({
		Name = "Pad_Trivia",
		Size = size,
		CFrame = CFrame.new(position + Vector3.new(0, size.Y / 2, 0)),
		Color = config.accent,
		Material = Enum.Material.Neon,
		Transparency = 0.15,
	}, folder)

	local glow = Instance.new("PointLight")
	glow.Brightness = 1.4
	glow.Range = 22
	glow.Color = config.accent
	glow.Parent = pad

	local zone = makePart({
		Name = "Zone_Trivia",
		Size = Vector3.new(size.X, 14, size.Z),
		CFrame = CFrame.new(position + Vector3.new(0, 7 + size.Y / 2, 0)),
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Transparency = 1,
	}, folder)
	tag(zone, "TriviaZone")
	triviaZone = zone

	local board = makePart({
		Name = "Sign_Trivia",
		Size = Vector3.new(12, 6, 0.6),
		CFrame = pad.CFrame * CFrame.new(0, 8.4, -0.2),
		Color = Color3.fromRGB(24, 27, 34),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Transparency = 1,
	}, folder)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Info"
	billboard.Adornee = board
	billboard.Size = UDim2.new(0, 260, 0, 84)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
	billboard.MaxDistance = 140
	billboard.Parent = board

	local surface = Instance.new("Frame")
	surface.Size = UDim2.fromScale(1, 1)
	surface.BackgroundColor3 = Color3.fromRGB(18, 20, 27)
	surface.BackgroundTransparency = 0.15
	surface.BorderSizePixel = 0
	surface.Parent = billboard

	local rounded = Instance.new("UICorner")
	rounded.CornerRadius = UDim.new(0, 10)
	rounded.Parent = surface

	local outline = Instance.new("UIStroke")
	outline.Color = config.accent
	outline.Thickness = 1.5
	outline.Parent = surface

	local title = label(surface, "Title", config.label, Enum.Font.GothamBlack, 21, config.accent)
	title.Size = UDim2.new(1, -16, 0, 28)
	title.Position = UDim2.new(0, 8, 0, 10)
	title.TextScaled = true

	local tagline = label(surface, "Tagline", config.tagline, Enum.Font.Gotham, 12, Color3.fromRGB(190, 196, 208))
	tagline.Size = UDim2.new(1, -16, 0, 16)
	tagline.Position = UDim2.new(0, 8, 0, 40)
	tagline.TextScaled = true

	local hint = label(surface, "Hint", "STEP ON TO PLAY · SOLO", Enum.Font.GothamBold, 12, Color3.fromRGB(255, 255, 255))
	hint.Size = UDim2.new(1, -16, 0, 16)
	hint.Position = UDim2.new(0, 8, 0, 60)
	hint.TextScaled = true
end

local buildModePlatforms

local function buildLobby(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Lobby"
	folder.Parent = parent
	local theme = ThemeConfig.Current()

	local floor = makePart({
		Name = "LobbyFloor",
		Size = Vector3.new(96, 2, 96),
		CFrame = CFrame.new(LOBBY_POSITION - Vector3.new(0, 1, 0)),
		Color = theme.floorColor,
		Material = Enum.Material.Pebble,
	}, folder)
	floor.CanCollide = true

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "LobbySpawnLocation"
	spawnLocation.Size = Vector3.new(16, 1, 16)
	spawnLocation.CFrame = CFrame.new(LOBBY_POSITION + Vector3.new(0, 0.5, 6))
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = true
	spawnLocation.Transparency = 1
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Parent = folder
	lobbySpawn = spawnLocation
	tag(spawnLocation, "LobbySpawn")

	-- Railing around the lobby keeps players from walking off the edge.
	for _, offset in ipairs({
		Vector3.new(0, 3, 47),
		Vector3.new(0, 3, -47),
		Vector3.new(-47, 3, 0),
		Vector3.new(47, 3, 0),
	}) do
		makePart({
			Name = "LobbyRail",
			Size = Vector3.new(94, 6, 2),
			CFrame = CFrame.new(LOBBY_POSITION + offset)
				* CFrame.Angles(0, offset.X ~= 0 and math.rad(90) or 0, 0),
			Color = theme.accentColor,
			Material = Enum.Material.Granite,
			CanCollide = true,
		}, folder)
	end

	for i = 1, 4 do
		local x = (i - 2.5) * 16
		local pillar = makePart({
			Name = "Pillar",
			Size = Vector3.new(3, 18, 3),
			CFrame = CFrame.new(LOBBY_POSITION + Vector3.new(x, 9, -44)),
			Color = theme.accentColor,
			Material = Enum.Material.Marble,
		}, folder)

		local light = Instance.new("PointLight")
		light.Brightness = 1.2
		light.Range = 18
		light.Color = Color3.fromRGB(255, 236, 200)
		light.Parent = pillar
	end

	buildSign(folder)
	buildModePlatforms(folder)
	buildTriviaPad(folder)
end

-- ---------------------------------------------------------------------------
-- Mode platforms (Lobby SDD §4)
-- ---------------------------------------------------------------------------

local function buildModeSign(pad: BasePart, mode): { [string]: TextLabel }
	local board = makePart({
		Name = `Sign_{mode.id}`,
		Size = Vector3.new(15, 8, 0.6),
		CFrame = pad.CFrame * CFrame.new(0, 8.4, -0.2),
		Color = Color3.fromRGB(24, 27, 34),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Transparency = 0.05,
	}, pad.Parent)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Info"
	billboard.Adornee = board
	billboard.Size = UDim2.new(0, 300, 0, 118)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0)
	billboard.MaxDistance = 140
	billboard.AlwaysOnTop = false
	billboard.Parent = board

	local surface = Instance.new("Frame")
	surface.Size = UDim2.fromScale(1, 1)
	surface.BackgroundColor3 = Color3.fromRGB(18, 20, 27)
	surface.BackgroundTransparency = 0.15
	surface.BorderSizePixel = 0
	surface.Parent = billboard

	local corner4 = Instance.new("UICorner")
	corner4.CornerRadius = UDim.new(0, 10)
	corner4.Parent = surface

	local outline = Instance.new("UIStroke")
	outline.Color = mode.accent
	outline.Thickness = 1.5
	outline.Parent = surface

	local title = label(surface, "Title", mode.label, Enum.Font.GothamBlack, 21, mode.accent)
	title.Size = UDim2.new(1, -16, 0, 26)
	title.Position = UDim2.new(0, 8, 0, 8)
	title.TextScaled = true

	local tagline = label(surface, "Tagline", mode.tagline, Enum.Font.Gotham, 12, Color3.fromRGB(190, 196, 208))
	tagline.Size = UDim2.new(1, -16, 0, 18)
	tagline.Position = UDim2.new(0, 8, 0, 34)
	tagline.TextScaled = true

	local count = label(surface, "Count", "0 / 0 READY", Enum.Font.GothamBold, 17, Color3.fromRGB(255, 255, 255))
	count.Size = UDim2.new(1, -16, 0, 26)
	count.Position = UDim2.new(0, 8, 0, 56)
	count.TextScaled = true

	local status = label(surface, "Status", "WAITING FOR PLAYERS", Enum.Font.GothamBold, 13, Color3.fromRGB(160, 168, 184))
	status.Size = UDim2.new(1, -16, 0, 20)
	status.Position = UDim2.new(0, 8, 0, 84)
	status.TextScaled = true

	return { title = title, tagline = tagline, count = count, status = status }
end

function buildModePlatforms(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "ModePlatforms"
	folder.Parent = parent

	for _, modeId in ipairs(ModeConfig.Order) do
		local mode = ModeConfig.Modes[modeId]
		local position = mode.platform.position
		local size = mode.platform.size

		local pad = makePart({
			Name = `Pad_{mode.id}`,
			Size = size,
			CFrame = CFrame.new(position + Vector3.new(0, size.Y / 2, 0)),
			Color = mode.accent,
			Material = Enum.Material.Neon,
			Transparency = 0.15,
		}, folder)
		pad:SetAttribute("ModeId", mode.id)
		tag(pad, "ModePad")

		local glow = Instance.new("PointLight")
		glow.Brightness = 1.4
		glow.Range = 26
		glow.Color = mode.accent
		glow.Parent = pad

		-- Server-authoritative build volume. Invisible and non-collidable; the
		-- server checks the character's position against it.
		local zone = makePart({
			Name = `Zone_{mode.id}`,
			Size = Vector3.new(size.X, 14, size.Z),
			CFrame = CFrame.new(position + Vector3.new(0, 7 + size.Y / 2, 0)),
			Color = mode.accent,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanTouch = false,
			Transparency = 1,
		}, folder)
		zone:SetAttribute("ModeId", mode.id)
		tag(zone, "ModeZone")

		modeZones[mode.id] = zone
		modeSigns[mode.id] = buildModeSign(pad, mode)
	end
end

-- ---------------------------------------------------------------------------
-- Arena + tower
-- ---------------------------------------------------------------------------

local function buildArena(parent: Instance)
	local theme = ThemeConfig.Current()

	local arenaFolder = Instance.new("Folder")
	arenaFolder.Name = "Arena"
	arenaFolder.Parent = parent

	-- Circular island floor. A Part with Shape = Cylinder has its axis on X,
	-- so it is rotated 90 degrees around Z to lie flat.
	local floor = makePart({
		Name = "ArenaFloor",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8, ARENA_RADIUS * 2, ARENA_RADIUS * 2),
		CFrame = CFrame.new(0, -4, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = theme.floorColor,
		Material = Enum.Material.Sandstone,
	}, arenaFolder)
	floor.CanCollide = true

	-- Rim wall so players cannot fall off the island.
	local wallSegments = 36
	local segmentLength = (2 * math.pi * ARENA_RADIUS) / wallSegments + 1.5
	for i = 1, wallSegments do
		local angle = ((i - 1) / wallSegments) * math.pi * 2
		local position = Vector3.new(math.cos(angle) * ARENA_RADIUS, 5, math.sin(angle) * ARENA_RADIUS)
		makePart({
			Name = "Rim",
			Size = Vector3.new(segmentLength, 14, 2),
			CFrame = CFrame.new(position) * CFrame.Angles(0, -angle + math.pi / 2, 0),
			Color = theme.accentColor,
			Material = Enum.Material.Brick,
		}, arenaFolder)
	end

	-- Spawn positions arranged in a ring around the tower.
	for i = 1, SPAWN_COUNT do
		local angle = ((i - 1) / SPAWN_COUNT) * math.pi * 2
		local position = Vector3.new(math.cos(angle) * SPAWN_RADIUS, 1, math.sin(angle) * SPAWN_RADIUS)
		local pad = makePart({
			Name = `ArenaSpawn_{i}`,
			Size = Vector3.new(8, 1, 8),
			CFrame = CFrame.new(position),
			Color = Color3.fromRGB(235, 230, 220),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Transparency = 0.55,
		}, arenaFolder)
		tag(pad, "ArenaSpawn")
		table.insert(arenaSpawns, pad)
	end

	-- Central sniper tower.
	local towerFolder = Instance.new("Folder")
	towerFolder.Name = "SniperTower"
	towerFolder.Parent = arenaFolder
	tag(towerFolder, "SniperTower")

	makePart({
		Name = "Base",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(8, 26, 26),
		CFrame = CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(64, 66, 74),
		Material = Enum.Material.Concrete,
	}, towerFolder)

	makePart({
		Name = "Column",
		Size = Vector3.new(12, 22, 12),
		CFrame = CFrame.new(0, 15, 0),
		Color = Color3.fromRGB(86, 88, 96),
		Material = Enum.Material.Concrete,
	}, towerFolder)

	makePart({
		Name = "Platform",
		Size = Vector3.new(22, 2, 22),
		CFrame = CFrame.new(0, 27, 0),
		Color = theme.accentColor,
		Material = Enum.Material.Metal,
	}, towerFolder)

	-- Decorative guard figure, so the tower does not look empty.
	makePart({
		Name = "Guard",
		Size = Vector3.new(4, 5, 2.4),
		CFrame = CFrame.new(0, 30.5, 0),
		Color = Color3.fromRGB(34, 36, 44),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	}, towerFolder)

	makePart({
		Name = "GuardHead",
		Size = Vector3.new(2.6, 2.6, 2.6),
		CFrame = CFrame.new(0, 34.3, 0),
		Color = Color3.fromRGB(210, 190, 160),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	}, towerFolder)

	local barrel = makePart({
		Name = "Barrel",
		Size = Vector3.new(2, 2, 16),
		CFrame = CFrame.new(0, 31.5, 8),
		Color = Color3.fromRGB(28, 30, 36),
		Material = Enum.Material.Metal,
		CanCollide = false,
	}, towerFolder)
	tag(barrel, "SniperBarrel")
	sniperBarrel = barrel

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0, -8)
	muzzle.Parent = barrel

	local muzzleLight = Instance.new("PointLight")
	muzzleLight.Brightness = 0
	muzzleLight.Range = 24
	muzzleLight.Color = Color3.fromRGB(255, 140, 90)
	muzzleLight.Parent = barrel
	muzzleLight.Name = "MuzzleFlash"
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function MapBuilder.Build()
	if mapFolder and mapFolder.Parent then
		mapFolder:Destroy()
	end

	arenaSpawns = {}
	lobbySpawn = nil
	sniperBarrel = nil
	table.clear(modeZones)
	table.clear(modeSigns)
	triviaZone = nil

	local folder = Instance.new("Folder")
	folder.Name = "Map"
	folder.Parent = Workspace
	mapFolder = folder

	buildLobby(folder)
	buildArena(folder)
	MapBuilder.SetupLighting()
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
