--!strict
--[[
	RankedRace/MapService
	Builds and owns the authoritative 0..25 logical track.

	The physical nodes are presentation + collision only. Gameplay always reads
	`states[position]` from this server module, so a client that has not played
	a crumble animation cannot disagree with the server about a landing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.RankedRaceConfig)
local Math = require(ReplicatedStorage.Shared.RankedRaceMath)

local MapService = {}

type PlatformState = "Intact" | "Unstable" | "Crumbled"

local folder: Folder? = nil
local nodes: { [number]: BasePart } = {}
local states: { [number]: PlatformState } = {}
local warningLabels: { [number]: TextLabel } = {}
local lights: { [number]: PointLight } = {}
local tweens: { [number]: Tween } = {}
local generations: { [number]: number } = {}
local destructionThreshold = 0
local globalPeak = 0
local trackGeneration = 0
local stateChangedCallback: ((number, string) -> ())? = nil
local activeVariantIndex = 1

local function variant(): any
	local variants = Config.Map.Variants
	return variants[activeVariantIndex] or variants[1]
end

local function log(message: string)
	if Config.Logging then
		print(`[RankedRace/Map] {message}`)
	end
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

local function nodeCFrame(position: number): CFrame
	local map = variant()
	local z = map.StartZ + position * map.Spacing
	return CFrame.new(Vector3.new(map.OriginX, 0, z))
end

local function addNodeLabel(part: BasePart, position: number)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NodeInfo"
	billboard.Size = UDim2.fromOffset(86, 38)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 120
	billboard.Parent = part

	local warning = Instance.new("TextLabel")
	warning.Name = "Warning"
	warning.Size = UDim2.fromScale(1, 1)
	warning.BackgroundTransparency = 1
	warning.Font = Enum.Font.GothamBlack
	warning.Text = "UNSTABLE"
	warning.TextColor3 = variant().UnstableColor
	warning.TextScaled = true
	warning.Visible = false
	warning.Parent = billboard
	warningLabels[position] = warning

	if position == 0 or position == Config.TrackLength or position % 5 == 0 then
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

local function buildFinishGate(parent: Instance)
	local finish = Config.TrackLength
	local center = nodeCFrame(finish)
	for side = -1, 1, 2 do
		makePart({
			Name = "FinishPillar",
			Size = Vector3.new(1, 14, 1),
			CFrame = center * CFrame.new(side * 6, 7, 0),
			Color = variant().FinishColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
		}, parent)
	end
	makePart({
		Name = "FinishBeam",
		Size = Vector3.new(13, 1.6, 1),
		CFrame = center * CFrame.new(0, 13.5, 0),
		Color = variant().FinishColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, parent)
end

function MapService.EnsureBuilt()
	if folder and folder.Parent and nodes[0] then
		return
	end

	local old = Workspace:FindFirstChild("RankedRaceTrack")
	if old then
		old:Destroy()
	end

	local track = Instance.new("Folder")
	track.Name = "RankedRaceTrack"
	track.Parent = Workspace
	folder = track

	table.clear(nodes)
	table.clear(states)
	table.clear(warningLabels)
	table.clear(lights)
	table.clear(tweens)
	table.clear(generations)

	for position = 0, Config.TrackLength do
		local palette = variant()
		local color = if position == 0
			then palette.StartColor
			elseif position == Config.TrackLength then palette.FinishColor
			else palette.IntactColor
		local part = makePart({
			Name = string.format("Node_%02d", position),
			Size = Config.Map.NodeSize,
			CFrame = nodeCFrame(position),
			Color = color,
			Material = if position == Config.TrackLength then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		}, track)
		part:SetAttribute("ProgressPosition", position)
		nodes[position] = part
		states[position] = "Intact"

		local light = Instance.new("PointLight")
		light.Name = "WarningLight"
		light.Brightness = 0
		light.Range = 16
		light.Color = palette.UnstableColor
		light.Parent = part
		lights[position] = light

		addNodeLabel(part, position)
	end

	buildFinishGate(track)
	log(`built {variant().Name} with {Config.TrackLength + 1} landing nodes`)
end

function MapService.SelectVariant(index: number)
	local variants = Config.Map.Variants
	if #variants == 0 then
		return
	end
	local nextIndex = ((math.floor(index) - 1) % #variants) + 1
	if nextIndex == activeVariantIndex and folder and folder.Parent and nodes[0] then
		return
	end

	activeVariantIndex = nextIndex
	trackGeneration += 1
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(nodes)
	table.clear(states)
	table.clear(warningLabels)
	table.clear(lights)
	table.clear(tweens)
	table.clear(generations)
	MapService.EnsureBuilt()
end

function MapService.Reset()
	MapService.EnsureBuilt()
	trackGeneration += 1
	destructionThreshold = 0
	globalPeak = 0

	for position = 0, Config.TrackLength do
		local part = nodes[position]
		local palette = variant()
		local tween = tweens[position]
		if tween then
			tween:Cancel()
			tweens[position] = nil
		end

		states[position] = "Intact"
		generations[position] = trackGeneration

		if part then
			part.CanCollide = true
			part.Transparency = 0
			part.Size = Config.Map.NodeSize
			part.CFrame = nodeCFrame(position)
			part.Color = if position == 0
				then palette.StartColor
				elseif position == Config.TrackLength then palette.FinishColor
				else palette.IntactColor
			part.Material = if position == Config.TrackLength then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end

		local light = lights[position]
		if light then
			light.Brightness = 0
		end
		local warning = warningLabels[position]
		if warning then
			warning.Visible = false
		end
	end

	log(`reset {variant().Name} to Intact`)
end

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

	local light = lights[position]
	local warning = warningLabels[position]

	if nextState == "Unstable" then
		part.CanCollide = true
		part.Color = variant().UnstableColor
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
		log(`node {position} -> Unstable`)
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
				Color = variant().CrumbledColor,
			}
		)
		tweens[position] = tween
		tween:Play()
		log(`node {position} -> Crumbled`)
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
		if
			Math.IsBehindThreshold(position, destructionThreshold)
			and states[position] == "Intact"
		then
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
		local map = variant()
		return CFrame.new(map.OriginX, 5, map.StartZ + position * map.Spacing)
	end

	local column = (slot - 1) % 5
	local row = math.floor((slot - 1) / 5) % 4
	local offset = Vector3.new((column - 2) * 1.55, 3.2, (row - 1.5) * 1.45)
	local base = part.CFrame * CFrame.new(offset)
	return CFrame.lookAt(base.Position, base.Position + Vector3.new(0, 0, 1))
end

function MapService.GetNode(position: number): BasePart?
	return nodes[position]
end

function MapService.GetTrackOrigin(): Vector3
	local map = variant()
	return Vector3.new(map.OriginX, 3.2, map.StartZ)
end

function MapService.GetVariantIndex(): number
	return activeVariantIndex
end

function MapService.GetVariantName(): string
	return variant().Name
end

function MapService.OnStateChanged(callback: ((number, string) -> ())?)
	stateChangedCallback = callback
end

return MapService
