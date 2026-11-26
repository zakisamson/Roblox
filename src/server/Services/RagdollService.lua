--!strict
--[[
	RagdollService
	Server-authoritative, reversible ragdoll handling for both legacy Motor6D
	rigs and the newer AnimationConstraint-based avatar joints.
]]

local RagdollService = {}

type Snapshot = {
	humanoid: Humanoid,
	walkSpeed: number,
	jumpPower: number,
	jumpHeight: number,
	useJumpPower: boolean,
	autoRotate: boolean,
	platformStand: boolean,
	gettingUpEnabled: boolean,
	ragdollStateEnabled: boolean,
	joints: { [Instance]: boolean },
	collisions: { [BasePart]: boolean },
	created: { Instance },
}

local snapshots: { [Model]: Snapshot } = setmetatable({}, { __mode = "k" }) :: any

local function isBodyPart(part: BasePart, character: Model): boolean
	local ancestor = part.Parent
	while ancestor and ancestor ~= character do
		if ancestor:IsA("Accessory") or ancestor:IsA("Tool") then
			return false
		end
		ancestor = ancestor.Parent
	end
	return ancestor == character
end

local function createSocket(
	character: Model,
	snapshot: Snapshot,
	joint: Instance,
	part0: BasePart,
	part1: BasePart,
	attachment0: Attachment,
	attachment1: Attachment
)
	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "RagdollConstraint_" .. joint.Name
	socket.Attachment0 = attachment0
	socket.Attachment1 = attachment1
	socket.LimitsEnabled = true
	socket.UpperAngle = 55
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -45
	socket.TwistUpperAngle = 45
	socket.Parent = character
	table.insert(snapshot.created, socket)

	local noCollision = Instance.new("NoCollisionConstraint")
	noCollision.Name = "RagdollNoCollision_" .. joint.Name
	noCollision.Part0 = part0
	noCollision.Part1 = part1
	noCollision.Parent = character
	table.insert(snapshot.created, noCollision)
end

local function addJoint(
	character: Model,
	snapshot: Snapshot,
	joint: Instance,
	part0: BasePart?,
	part1: BasePart?,
	attachment0: Attachment?,
	attachment1: Attachment?
)
	if not part0 or not part1 or not attachment0 or not attachment1 then
		return
	end
	if not isBodyPart(part0, character) or not isBodyPart(part1, character) then
		return
	end

	local enabled = (joint :: any).Enabled
	snapshot.joints[joint] = enabled
	createSocket(character, snapshot, joint, part0, part1, attachment0, attachment1)
	local mutableJoint = joint :: any
	mutableJoint.Enabled = false
end

local function addMotor6D(character: Model, snapshot: Snapshot, joint: Motor6D)
	local part0 = joint.Part0
	local part1 = joint.Part1
	if not part0 or not part1 then
		return
	end

	local attachment0 = Instance.new("Attachment")
	attachment0.Name = "RagdollAttachment0_" .. joint.Name
	attachment0.CFrame = joint.C0
	attachment0.Parent = part0
	table.insert(snapshot.created, attachment0)

	local attachment1 = Instance.new("Attachment")
	attachment1.Name = "RagdollAttachment1_" .. joint.Name
	attachment1.CFrame = joint.C1
	attachment1.Parent = part1
	table.insert(snapshot.created, attachment1)

	addJoint(character, snapshot, joint, part0, part1, attachment0, attachment1)
end

local function addAnimationConstraint(character: Model, snapshot: Snapshot, joint: Instance)
	local animationJoint = joint :: any
	local attachment0 = animationJoint.Attachment0 :: Attachment?
	local attachment1 = animationJoint.Attachment1 :: Attachment?
	local part0 = if attachment0 then attachment0.Parent else nil
	local part1 = if attachment1 then attachment1.Parent else nil

	if part0 and part0:IsA("BasePart") and part1 and part1:IsA("BasePart") then
		addJoint(
			character,
			snapshot,
			joint,
			part0,
			part1,
			attachment0,
			attachment1
		)
	end
end

function RagdollService.Ragdoll(character: Model?)
	if not character or snapshots[character] then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local snapshot: Snapshot = {
		humanoid = humanoid,
		walkSpeed = humanoid.WalkSpeed,
		jumpPower = humanoid.JumpPower,
		jumpHeight = humanoid.JumpHeight,
		useJumpPower = humanoid.UseJumpPower,
		autoRotate = humanoid.AutoRotate,
		platformStand = humanoid.PlatformStand,
		gettingUpEnabled = humanoid:GetStateEnabled(Enum.HumanoidStateType.GettingUp),
		ragdollStateEnabled = humanoid:GetStateEnabled(Enum.HumanoidStateType.Ragdoll),
		joints = {},
		collisions = {},
		created = {},
	}
	snapshots[character] = snapshot

	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("Motor6D") then
			addMotor6D(character, snapshot, descendant)
		elseif descendant:IsA("AnimationConstraint") then
			addAnimationConstraint(character, snapshot, descendant)
		end
	end

	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") and isBodyPart(descendant, character) then
			snapshot.collisions[descendant] = descendant.CanCollide
			-- Keep the body supported by the map while preventing the invisible
			-- root part from snagging on geometry.
			descendant.CanCollide = descendant.Name ~= "HumanoidRootPart"
			if not descendant.Anchored then
				pcall(function()
					descendant:SetNetworkOwner(nil)
				end)
			end
		end
	end

	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false
	humanoid.PlatformStand = true
	humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
	pcall(function()
		humanoid:ChangeState(Enum.HumanoidStateType.Ragdoll)
	end)
end

function RagdollService.Recover(character: Model?)
	if not character then
		return
	end

	local snapshot = snapshots[character]
	if not snapshot then
		return
	end
	snapshots[character] = nil

	for index = #snapshot.created, 1, -1 do
		local instance = snapshot.created[index]
		if instance.Parent then
			instance:Destroy()
		end
	end

	for joint, wasEnabled in pairs(snapshot.joints) do
		if joint.Parent then
			local mutableJoint = joint :: any
			mutableJoint.Enabled = wasEnabled
		end
	end

	for part, canCollide in pairs(snapshot.collisions) do
		if part.Parent then
			part.CanCollide = canCollide
		end
	end

	local humanoid = snapshot.humanoid
	if humanoid.Parent then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, snapshot.ragdollStateEnabled)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, snapshot.gettingUpEnabled)
		humanoid.PlatformStand = snapshot.platformStand
		humanoid.WalkSpeed = snapshot.walkSpeed
		humanoid.JumpPower = snapshot.jumpPower
		humanoid.JumpHeight = snapshot.jumpHeight
		humanoid.UseJumpPower = snapshot.useJumpPower
		humanoid.AutoRotate = snapshot.autoRotate
	end

	for part in pairs(snapshot.collisions) do
		if part.Parent and not part.Anchored then
			pcall(function()
				part:SetNetworkOwnershipAuto()
			end)
		end
	end

	if humanoid.Parent and snapshot.gettingUpEnabled and not snapshot.platformStand then
		pcall(function()
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end)
	end
end

return RagdollService
