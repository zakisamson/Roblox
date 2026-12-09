--!strict
--[[
	RankedRace/MapService
	Owns the authoritative 0..25 logical track for both Ranked Race maps.

	The maps are prebuilt, editable Models under Workspace.RankedRaceMaps
	(StraightTrack and SpiralingTower). MapService validates and adopts them;
	it never derives gameplay from world coordinates. Every node is addressed
	by its logical Progress ID (0..25), so the same destruction event affects
	the same logical node on either map.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.RankedRaceConfig)
local Math = require(ReplicatedStorage.Shared.RankedRaceMath)

local MapService = {}

type PlatformState = "Intact" | "Unstable" | "Crumbled"

type Snapshot = {
	CFrame: CFrame,
	Size: Vector3,
	Color: Color3,
	Material: Enum.Material,
	Transparency: number,
	CanCollide: boolean,
}

local container: Folder? = nil
local stash: Folder? = nil
local mapModels: { [string]: Model } = {}
local currentModel: Model? = nil
local nodes: { [number]: BasePart } = {}
local pristine: { [Model]: { [number]: Snapshot } } = {}
local states: { [number]: PlatformState } = {}
local warningLabels: { [number]: TextLabel } = {}
local lights: { [number]: PointLight } = {}
local tweens: { [number]: Tween } = {}
local generations: { [number]: number } = {}
local destructionThreshold = 0
local globalPeak = 0
local trackGeneration = 0
local stateChangedCallback: ((number, string) -> ())? = nil
local activeIndex = 1
local loading = false

local function mapConfig(): any
	local maps = Config.Map.Maps
	return maps[activeIndex] or maps[1]
end

local function log(message: string)
	if Config.Logging then
		print(`[RankedRace/Map] {message}`)
	end
end

-- ---------------------------------------------------------------------------
-- Map discovery / validation
-- ---------------------------------------------------------------------------

local function getStash(): Folder
	if stash and stash.Parent then
		return stash
	end
	local found = ServerStorage:FindFirstChild("RankedRaceMapStash")
	if found and found:IsA("Folder") then
		stash = found
	else
		local created = Instance.new("Folder")
		created.Name = "RankedRaceMapStash"
		created.Parent = ServerStorage
		stash = created
	end
	return stash :: Folder
end

local function scanMaps(): Folder?
	local existing = Workspace:FindFirstChild(Config.Map.ContainerName)
	if not existing or not existing:IsA("Folder") then
		if Config.Logging then
			warn(
				`[RankedRace/Map] Workspace.{Config.Map.ContainerName} is missing. `
					.. "Open TrueOrFalse.rbxlx (or sync the Rojo map assets) to restore it."
			)
		end
		return nil
	end
	container = existing
	table.clear(mapModels)
	for _, child in existing:GetChildren() do
		if child:IsA("Model") then
			mapModels[child.Name] = child
		end
	end
	-- The inactive map is stashed outside Workspace during a match. Keep it
	-- discoverable so LoadMap can switch back and ValidateMap can still test it.
	local stashed = ServerStorage:FindFirstChild("RankedRaceMapStash")
	if stashed and stashed:IsA("Folder") then
		for _, child in stashed:GetChildren() do
			if child:IsA("Model") then
				mapModels[child.Name] = child
			end
		end
	end
	return existing
end

-- ---------------------------------------------------------------------------
-- Runtime fallback builder
--
-- This path only runs when the editable Models are not present in Workspace
-- (for example a place that synced scripts but not src/maps). Geometry here
-- mirrors build.py's generator; gameplay still reads Progress IDs.
-- ---------------------------------------------------------------------------

local function ensureContainer(): Folder
	if container and container.Parent then
		return container
	end
	local existing = Workspace:FindFirstChild(Config.Map.ContainerName)
	if existing and existing:IsA("Folder") then
		container = existing
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = Config.Map.ContainerName
	created.Parent = Workspace
	container = created
	return created
end

local function runtimeNode(
	parent: Instance,
	name: string,
	progressId: number,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent

	local id = Instance.new("IntValue")
	id.Name = "ProgressId"
	id.Value = progressId
	id.Parent = part
	return part
end

local function runtimeDecor(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

local function buildLinearMap(definition: any, model: Model)
	local containerFolder = ensureContainer()
	local nodesFolder = Instance.new("Folder")
	nodesFolder.Name = "Nodes"
	nodesFolder.Parent = model
	local decorFolder = Instance.new("Folder")
	decorFolder.Name = "Decor"
	decorFolder.Parent = model

	local originX, startZ, spacing = 130, -125, 15
	for position = 0, Config.TrackLength do
		local name, size, color
		if position == 0 then
			name, size, color = "Start", Vector3.new(18, 1, 18), definition.StartColor
		elseif position == Config.TrackLength then
			name, size, color = "Finish", Vector3.new(18, 1, 18), definition.FinishColor
		else
			name = string.format("Progress_%02d", position)
			size, color = Vector3.new(14, 1, 14), definition.IntactColor
		end
		local z = startZ + position * spacing
		runtimeNode(nodesFolder, name, position, size, CFrame.new(originX, 1, z), color)
	end

	local finishZ = startZ + Config.TrackLength * spacing
	for side = -1, 1, 2 do
		runtimeDecor(
			decorFolder,
			"FinishPillar",
			Vector3.new(1, 16, 1),
			CFrame.new(originX + side * 9.5, 9, finishZ),
			definition.FinishColor,
			Enum.Material.Neon
		)
	end
	runtimeDecor(
		decorFolder,
		"FinishBeam",
		Vector3.new(19, 1.4, 1),
		CFrame.new(originX, 17, finishZ),
		definition.FinishColor,
		Enum.Material.Neon
	)
	runtimeDecor(
		decorFolder,
		"StartMarker",
		Vector3.new(18, 0.3, 1),
		CFrame.new(originX, 1.65, startZ + 6),
		definition.StartColor,
		Enum.Material.Neon
	)
	model.Parent = containerFolder
end

local function buildSpiralMap(definition: any, model: Model)
	local containerFolder = ensureContainer()
	local nodesFolder = Instance.new("Folder")
	nodesFolder.Name = "Nodes"
	nodesFolder.Parent = model
	local decorFolder = Instance.new("Folder")
	decorFolder.Name = "Decor"
	decorFolder.Parent = model

	local centerX, centerZ = -120, 120
	local radius, verticalStep = 36, 4
	local angularStep = math.rad(30)
	local baseY = 2

	for position = 0, Config.TrackLength do
		local angle = position * angularStep
		local x = centerX + math.cos(angle) * radius
		local z = centerZ + math.sin(angle) * radius
		local y = baseY + position * verticalStep
		local name, size, color
		if position == 0 then
			name, size, color = "Start", Vector3.new(18, 1, 18), definition.StartColor
		elseif position == Config.TrackLength then
			name, size, color = "Finish", Vector3.new(22, 2, 22), definition.FinishColor
		else
			name = string.format("Progress_%02d", position)
			size, color = Vector3.new(14, 1, 14), definition.IntactColor
		end
		runtimeNode(
			nodesFolder,
			name,
			position,
			size,
			CFrame.new(x, y, z) * CFrame.Angles(0, angle, 0),
			color
		)
	end

	local totalHeight = baseY + Config.TrackLength * verticalStep + 8
	local core = Instance.new("Part")
	core.Name = "CentralCore"
	core.Shape = Enum.PartType.Cylinder
	core.Anchored = true
	core.CanCollide = false
	core.Size = Vector3.new(totalHeight, 12, 12)
	core.CFrame = CFrame.new(centerX, totalHeight / 2, centerZ) * CFrame.Angles(0, 0, math.rad(90))
	core.Color = Color3.fromRGB(62, 66, 82)
	core.Material = Enum.Material.Concrete
	core.Parent = decorFolder

	local finishAngle = Config.TrackLength * angularStep
	local finishX = centerX + math.cos(finishAngle) * radius
	local finishZ = centerZ + math.sin(finishAngle) * radius
	local finishY = baseY + Config.TrackLength * verticalStep
	for index = 0, 3 do
		local angle = finishAngle + index * (math.pi / 2)
		runtimeDecor(
			decorFolder,
			"FinishPost",
			Vector3.new(0.8, 12, 0.8),
			CFrame.new(finishX + math.cos(angle) * 11, finishY + 7, finishZ + math.sin(angle) * 11),
			definition.FinishColor,
			Enum.Material.Neon
		)
	end
	runtimeDecor(
		decorFolder,
		"FinishCrown",
		Vector3.new(21, 1, 21),
		CFrame.new(finishX, finishY + 13, finishZ),
		definition.FinishColor,
		Enum.Material.Neon
	)
	model.Parent = containerFolder
end

local function buildRuntimeMap(index: number): Model?
	if not Config.Map.AllowRuntimeFallback then
		return nil
	end
	local definition = Config.Map.Maps[index]
	if not definition then
		return nil
	end

	local model = Instance.new("Model")
	model.Name = definition.ModelName
	model:SetAttribute("RuntimeGenerated", true)

	if definition.Layout == "Spiral" then
		buildSpiralMap(definition, model)
	else
		buildLinearMap(definition, model)
	end

	mapModels[definition.ModelName] = model
	log(`built runtime fallback map {definition.Name} ({definition.ModelName})`)
	return model
end

local function parseProgressId(instance: Instance): number?
	local attribute = instance:GetAttribute("ProgressId")
	if typeof(attribute) == "number" then
		return math.floor(attribute)
	end

	local idValue = instance:FindFirstChild("ProgressId")
	if idValue and idValue:IsA("IntValue") then
		return idValue.Value
	end

	local name = instance.Name
	if name == "Start" then
		return 0
	end
	if name == "Finish" or name == "Finish_25" then
		return Config.TrackLength
	end
	local digits = string.match(name, "^Progress_?(%d+)$")
	if digits then
		return tonumber(digits)
	end
	return nil
end

local function collectNodes(model: Model): ({ [number]: BasePart }, { string })
	local found: { [number]: BasePart } = {}
	local errors: { string } = {}

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local position = parseProgressId(descendant)
			if position ~= nil and position >= 0 and position <= Config.TrackLength then
				local existing = found[position]
				if existing then
					table.insert(
						errors,
						string.format(
							"duplicate ProgressId %d (%s and %s)",
							position,
							existing:GetFullName(),
							descendant:GetFullName()
						)
					)
				else
					found[position] = descendant
				end
			end
		end
	end

	for position = 0, Config.TrackLength do
		local part = found[position]
		if not part then
			table.insert(errors, string.format("missing ProgressId %d", position))
		elseif not part.CanCollide then
			table.insert(
				errors,
				string.format("ProgressId %d (%s) has no collision landing surface", position, part.Name)
			)
		elseif part.Size.X <= 0 or part.Size.Z <= 0 then
			table.insert(errors, string.format("ProgressId %d (%s) has invalid size", position, part.Name))
		end
	end

	return found, errors
end

local function modelFor(index: number): Model?
	local definition = Config.Map.Maps[index]
	if not definition then
		return nil
	end
	if not container or not container.Parent then
		scanMaps()
	end
	local model = mapModels[definition.ModelName]
	if model and model.Parent == getStash() then
		return model
	end
	return model
end

-- ---------------------------------------------------------------------------
-- Visual state (replicated properties; server remains authoritative)
-- ---------------------------------------------------------------------------

local function makeLabel(part: BasePart, position: number)
	local existing = part:FindFirstChild("NodeInfo")
	local billboard: BillboardGui
	if existing and existing:IsA("BillboardGui") then
		billboard = existing
	else
		billboard = Instance.new("BillboardGui")
		billboard.Name = "NodeInfo"
		billboard.Size = UDim2.fromOffset(86, 38)
		billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
		billboard.AlwaysOnTop = false
		billboard.MaxDistance = 120
		billboard.Parent = part
	end

	local warning = billboard:FindFirstChild("Warning")
	if warning and warning:IsA("TextLabel") then
		warningLabels[position] = warning
	else
		local label = Instance.new("TextLabel")
		label.Name = "Warning"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.Text = "UNSTABLE"
		label.TextColor3 = mapConfig().UnstableColor
		label.TextScaled = true
		label.Visible = false
		label.Parent = billboard
		warningLabels[position] = label
	end

	if position == 0 or position == Config.TrackLength or position % 5 == 0 then
		local progress = billboard:FindFirstChild("Progress")
		if not (progress and progress:IsA("TextLabel")) then
			local label = Instance.new("TextLabel")
			label.Name = "Progress"
			label.Size = UDim2.fromScale(1, 0.55)
			label.Position = UDim2.fromScale(0, 0.45)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBold
			label.Text = if position == Config.TrackLength
				then "FINISH"
				elseif position == 0 then "START"
				else tostring(position)
			label.TextColor3 = Color3.fromRGB(245, 247, 250)
			label.TextStrokeTransparency = 0.35
			label.TextScaled = true
			label.Parent = billboard
		end
	end
end

local function makeLight(part: BasePart, position: number)
	local existing = part:FindFirstChild("WarningLight")
	if existing and existing:IsA("PointLight") then
		lights[position] = existing
		return
	end
	local light = Instance.new("PointLight")
	light.Name = "WarningLight"
	light.Brightness = 0
	light.Range = 16
	light.Color = mapConfig().UnstableColor
	light.Parent = part
	lights[position] = light
end

local function snapshot(part: BasePart): Snapshot
	return {
		CFrame = part.CFrame,
		Size = part.Size,
		Color = part.Color,
		Material = part.Material,
		Transparency = part.Transparency,
		CanCollide = part.CanCollide,
	}
end

local function applySnapshot(position: number)
	local part = nodes[position]
	local model = currentModel
	if not part or not model then
		return
	end
	local snap = pristine[model] and pristine[model][position]
	if not snap then
		return
	end
	part.CFrame = snap.CFrame
	part.Size = snap.Size
	part.Color = snap.Color
	part.Material = snap.Material
	part.Transparency = snap.Transparency
	part.CanCollide = snap.CanCollide
end

local function refreshNodeCache(model: Model)
	table.clear(nodes)
	table.clear(warningLabels)
	table.clear(lights)

	local found = collectNodes(model)
	nodes = found

	if not pristine[model] then
		local snapshots: { [number]: Snapshot } = {}
		for position, part in found do
			snapshots[position] = snapshot(part)
		end
		pristine[model] = snapshots
	end

	for position, part in found do
		makeLabel(part, position)
		makeLight(part, position)
	end
end

-- ---------------------------------------------------------------------------
-- Loading / switching
-- ---------------------------------------------------------------------------

function MapService.ValidateMap(map: number | string): (boolean, { string })
	scanMaps()
	local index = if typeof(map) == "number"
		then (map :: number)
		else MapService.FindMapIndex(map :: string)
	if not index then
		return false, { `unknown map "{tostring(map)}"` }
	end
	local model = modelFor(index)
	if not model then
		return false, { `map Model "{Config.Map.Maps[index].ModelName}" is missing` }
	end
	local _, errors = collectNodes(model)
	return #errors == 0, errors
end

function MapService.FindMapIndex(name: string): number?
	for index, definition in ipairs(Config.Map.Maps) do
		if definition.Name == name or definition.ModelName == name then
			return index
		end
	end
	return nil
end

function MapService.LoadMap(map: number | string): (boolean, string?)
	if loading then
		return false, "MAP_LOAD_IN_PROGRESS"
	end
	loading = true

	local index = if typeof(map) == "number"
		then (map :: number)
		else MapService.FindMapIndex(map :: string)
	if not index or not Config.Map.Maps[index] then
		loading = false
		return false, "UNKNOWN_MAP"
	end

	if not container or not container.Parent then
		scanMaps()
	end
	local model = modelFor(index)
	if not model then
		-- A place may have synced the scripts but not the editable map Models
		-- (for example an old Rojo session). Build the same layout at runtime
		-- rather than blocking the whole match.
		model = buildRuntimeMap(index)
	end
	if not model then
		loading = false
		local message = `map Model "{Config.Map.Maps[index].ModelName}" is missing`
		warn(`[RankedRace/Map] {message}`)
		return false, `MAP_MISSING: {message}`
	end

	local found, errors = collectNodes(model)
	if #errors > 0 then
		loading = false
		local message = table.concat(errors, "; ")
		warn(`[RankedRace/Map] validation failed for {model.Name}: {message}`)
		return false, `MAP_INVALID: {message}`
	end

	-- Keep exactly one editable map active in the Workspace. The other map is
	-- stashed (not destroyed) so switching back is instant and lossless.
	for _, other in mapModels do
		if other ~= model and container and other.Parent == container then
			other.Parent = getStash()
		end
	end
	if container and model.Parent ~= container then
		model.Parent = container
	end

	currentModel = model
	activeIndex = index
	trackGeneration += 1
	refreshNodeCache(model)

	table.clear(tweens)
	table.clear(generations)
	table.clear(states)
	destructionThreshold = 0
	globalPeak = 0

	for position = 0, Config.TrackLength do
		states[position] = "Intact"
		generations[position] = trackGeneration
		applySnapshot(position)
		local warning = warningLabels[position]
		if warning then
			warning.Visible = false
			warning.TextColor3 = mapConfig().UnstableColor
		end
		local light = lights[position]
		if light then
			light.Brightness = 0
			light.Color = mapConfig().UnstableColor
		end
	end

	loading = false
	log(`loaded {mapConfig().Name} ({model.Name}) with {Config.TrackLength + 1} landing nodes`)
	return true, nil
end

function MapService.LoadRandomMap(): (boolean, string?)
	local count = #Config.Map.Maps
	if count == 0 then
		return false, "NO_MAPS_CONFIGURED"
	end
	return MapService.LoadMap(math.random(1, count))
end

function MapService.SelectVariant(index: number)
	MapService.LoadMap(index)
end

function MapService.EnsureBuilt()
	if currentModel and currentModel.Parent then
		return
	end
	if not container or not container.Parent then
		scanMaps()
	end
	if not currentModel then
		MapService.LoadMap(activeIndex)
	end
end

function MapService.Reset()
	if not currentModel then
		MapService.EnsureBuilt()
	end
	if not currentModel then
		return
	end

	trackGeneration += 1
	destructionThreshold = 0
	globalPeak = 0

	for position = 0, Config.TrackLength do
		local tween = tweens[position]
		if tween then
			tween:Cancel()
			tweens[position] = nil
		end

		states[position] = "Intact"
		generations[position] = trackGeneration
		applySnapshot(position)

		local warning = warningLabels[position]
		if warning then
			warning.Visible = false
		end
		local light = lights[position]
		if light then
			light.Brightness = 0
		end
	end

	log(`reset {mapConfig().Name} to Intact`)
end

-- ---------------------------------------------------------------------------
-- Platform lifecycle
-- ---------------------------------------------------------------------------

local function setState(position: number, nextState: PlatformState)
	local current = states[position]
	if current == nextState then
		return
	end

	-- Allowed transition is strictly one-way.
	if current == "Crumbled" then
		return
	end
	if current == "Unstable" and nextState == "Intact" then
		return
	end
	if current == "Intact" and nextState == "Crumbled" then
		-- Allowed logically, but production code always passes through Unstable.
		warn(`[RankedRace/Map] Node {position} skipped Unstable warning state`)
	end

	states[position] = nextState
	local part = nodes[position]
	if not part then
		return
	end

	local previousTween = tweens[position]
	if previousTween then
		previousTween:Cancel()
		tweens[position] = nil
	end

	local palette = mapConfig()
	local light = lights[position]
	local warning = warningLabels[position]

	if nextState == "Unstable" then
		part.CanCollide = true
		part.Color = palette.UnstableColor
		part.Transparency = 0.05
		if light then
			light.Brightness = 1.1
		end
		if warning then
			warning.Visible = true
		end
		local tween = TweenService:Create(
			part,
			TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.22 }
		)
		tweens[position] = tween
		tween:Play()
		log(`node {position} -> Unstable ({mapConfig().Name})`)
	elseif nextState == "Crumbled" then
		-- Logical state changes immediately. Visual animation may still be
		-- playing on a client; landing validation always reads `states`.
		part.CanCollide = false
		if light then
			light.Brightness = 0
		end
		if warning then
			warning.Visible = false
		end
		local tween = TweenService:Create(
			part,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{
				Transparency = 1,
				CFrame = part.CFrame * CFrame.new(0, -8, 0),
				Color = palette.CrumbledColor,
			}
		)
		tweens[position] = tween
		tween:Play()
		log(`node {position} -> Crumbled ({mapConfig().Name})`)
	end

	if stateChangedCallback then
		stateChangedCallback(position, nextState)
	end
end

local function scheduleCrumble(position: number, generation: number)
	local duration = math.max(0, Config.Platform.WarningDuration or 3)
	task.delay(duration, function()
		if generation ~= trackGeneration then
			return
		end
		if states[position] ~= "Unstable" then
			return
		end
		setState(position, "Crumbled")
	end)
end

function MapService.SetProgressPeak(peak: number): number
	globalPeak = math.max(globalPeak, peak)
	destructionThreshold = Math.DestructionThreshold(globalPeak, Config.SafetyGap)

	for position = 0, Config.TrackLength do
		if Math.IsBehindThreshold(position, destructionThreshold) and states[position] == "Intact" then
			setState(position, "Unstable")
			generations[position] = trackGeneration
			scheduleCrumble(position, trackGeneration)
		end
	end

	return destructionThreshold
end

function MapService.GetPlatformState(position: number): PlatformState
	return states[position] or "Intact"
end

function MapService.GetThreshold(): number
	return destructionThreshold
end

function MapService.GetGlobalPeak(): number
	return globalPeak
end

function MapService.GetPlatformArray(): { string }
	local result = {}
	for position = 0, Config.TrackLength do
		result[position + 1] = states[position] or "Intact"
	end
	return result
end

function MapService.GetSpawnCFrame(position: number, slot: number): CFrame
	local part = nodes[position]
	if not part then
		return CFrame.new(Vector3.new(0, 20, 0))
	end

	local base = part.CFrame.Position + Vector3.new(0, 3.2, 0)
	local nextPart = nodes[math.min(position + 1, Config.TrackLength)]
	local forward = part.CFrame.LookVector
	if nextPart then
		local delta = nextPart.CFrame.Position - part.CFrame.Position
		local flat = Vector3.new(delta.X, 0, delta.Z)
		if flat.Magnitude > 0.1 then
			forward = flat.Unit
		end
	end
	forward = Vector3.new(forward.X, 0, forward.Z)
	if forward.Magnitude < 0.1 then
		forward = Vector3.new(0, 0, 1)
	end
	forward = forward.Unit

	local look = CFrame.lookAt(base, base + forward)
	-- Capacity is 10 players per platform using a roomy 3x4 grid (3 stud
	-- spacing). Rosters above 10 fall back to a denser 5x4 grid so the full
	-- 20-player mode maximum still has a valid spawn slot.
	local index = math.max(0, slot - 1)
	local offset: Vector3
	if slot <= 10 then
		local column = (index % 3) - 1
		local row = math.floor(index / 3) - 1.5
		offset = look.RightVector * (column * 3.0) + look.LookVector * (row * 3.0)
	else
		local column = (index % 5) - 2
		local rowIndex = math.floor(index / 5) % 4
		local row = rowIndex - 1.5
		offset = look.RightVector * (column * 2.3) + look.LookVector * (row * 2.6)
	end
	local target = base + offset
	return CFrame.lookAt(target, target + forward)
end

function MapService.GetNode(position: number): BasePart?
	return nodes[position]
end

function MapService.GetTrackOrigin(): Vector3
	local part = nodes[0]
	if part then
		return part.Position
	end
	return Vector3.new(0, 3.2, 0)
end

function MapService.GetVariantIndex(): number
	return activeIndex
end

function MapService.GetVariantName(): string
	return mapConfig().Name
end

function MapService.GetMapName(): string
	return mapConfig().Name
end

function MapService.GetMapCount(): number
	return #Config.Map.Maps
end

function MapService.OnStateChanged(callback: ((number, string) -> ())?)
	stateChangedCallback = callback
end

return MapService
