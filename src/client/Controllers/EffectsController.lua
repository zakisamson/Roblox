--[[
	EffectsController
	Purely visual sniper sequence (SDD §5.3): aim, tracer, impact, damage
	flash. Damage has already been applied by the server before this event
	arrives; nothing here can change health or scores.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local localPlayer = Players.LocalPlayer

local EffectsController = {}

local ui = nil

local function findBarrel()
	local tagged = CollectionService:GetTagged("SniperBarrel")
	return tagged[1]
end

local function muzzlePosition(barrel)
	if not barrel then
		return nil
	end

	local muzzle = barrel:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end

	return barrel.Position
end

local function spawnTracer(origin, target)
	local distance = (target - origin).Magnitude
	local tracer = Instance.new("Part")
	tracer.Name = "SniperTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.CanTouch = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 196, 120)
	tracer.Size = Vector3.new(0.35, 0.35, distance)
	tracer.CFrame = CFrame.lookAt(origin, target) * CFrame.new(0, 0, -distance / 2)
	tracer.Transparency = 0.15
	tracer.Parent = Workspace

	TweenService:Create(tracer, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
		Transparency = 1,
	}):Play()

	task.delay(0.4, function()
		tracer:Destroy()
	end)
end

local function spawnImpact(position)
	local impact = Instance.new("Part")
	impact.Name = "SniperImpact"
	impact.Shape = Enum.PartType.Ball
	impact.Anchored = true
	impact.CanCollide = false
	impact.CanQuery = false
	impact.CanTouch = false
	impact.Material = Enum.Material.Neon
	impact.Color = Color3.fromRGB(255, 110, 90)
	impact.Size = Vector3.new(1.5, 1.5, 1.5)
	impact.Position = position
	impact.Transparency = 0.1
	impact.Parent = Workspace

	TweenService:Create(impact, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(7, 7, 7),
		Transparency = 1,
	}):Play()

	task.delay(0.5, function()
		impact:Destroy()
	end)
end

local function flashMuzzle(barrel)
	if not barrel then
		return
	end

	local light = barrel:FindFirstChild("MuzzleFlash")
	if light and light:IsA("PointLight") then
		light.Brightness = 5
		TweenService:Create(light, TweenInfo.new(0.3), { Brightness = 0 }):Play()
	end
end

local function aimBarrel(barrel, target)
	if not barrel then
		return
	end

	local flatTarget = Vector3.new(target.X, barrel.Position.Y, target.Z)
	if (flatTarget - barrel.Position).Magnitude < 1 then
		return
	end

	barrel.CFrame = CFrame.lookAt(barrel.Position, flatTarget)
end

function EffectsController.Init(uiController)
	ui = uiController

	local sniperEvent = Net.get("SniperEvent")
	if not sniperEvent then
		return
	end

	sniperEvent.OnClientEvent:Connect(function(payload)
		local targetPlayer = payload.player
		if not targetPlayer then
			return
		end

		local character = targetPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end

		local targetPosition = root.Position
		local barrel = findBarrel()
		local origin = muzzlePosition(barrel) or (targetPosition + Vector3.new(0, 30, 0))

		aimBarrel(barrel, targetPosition)
		flashMuzzle(barrel)
		spawnTracer(origin, targetPosition)
		spawnImpact(targetPosition)

		if targetPlayer == localPlayer then
			ui.FlashDamage()
		end
	end)
end

return EffectsController
