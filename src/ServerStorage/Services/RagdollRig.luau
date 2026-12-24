local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.RagdollConfig)

local RagdollRig = {}
local ColliderGroup = "RagdollCollider"

local AttachmentCFrames = {
	Neck = CFrame.new(0, 1, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1),
	["Left Shoulder"] = CFrame.new(-1.3, 0.75, 0, -1, 0, 0, 0, -1, 0, 0, 0, 1),
	["Right Shoulder"] = CFrame.new(1.3, 0.75, 0),
	["Left Hip"] = CFrame.new(-0.5, -1, 0, 0, 1, 0, -1, 0, 0, 0, 0, 1),
	["Right Hip"] = CFrame.new(0.5, -1, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1),
}

type RigState = {
	Humanoid: Humanoid,
	RequiresNeck: boolean,
	BreakJointsOnDeath: boolean,
	Root: BasePart,
	RootCanCollide: boolean,
	Motors: { Motor6D },
	Objects: { Instance },
	Colliders: { BasePart },
	Facing: AlignOrientation?,
	FacingTorque: number,
	CarryConnection: RBXScriptConnection?,
	DestroyConnection: RBXScriptConnection?,
}

local Active: { [Model]: RigState } = setmetatable({}, { __mode = "k" })

function RagdollRig.ConfigureCollision()
	if not PhysicsService:IsCollisionGroupRegistered(ColliderGroup) then
		PhysicsService:RegisterCollisionGroup(ColliderGroup)
	end
	for _, Group in { ColliderGroup, "Entity", "BigEntity", "ForceField", "Carried", "Debris", "WanderingNpc", "LayerEntity", "LayerHorseMount" } do
		if PhysicsService:IsCollisionGroupRegistered(Group) then
			PhysicsService:CollisionGroupSetCollidable(ColliderGroup, Group, false)
		end
	end
end

local function Attach(Part: BasePart, Frame: CFrame): Attachment
	local Attachment = Instance.new("Attachment")
	Attachment.Name = "RagdollAttachment"
	Attachment.CFrame = Frame
	Attachment.Parent = Part
	return Attachment
end

local function CreateCollider(Part: BasePart): BasePart
	local Collider = Instance.new("Part")
	Collider.Name = "RagdollCollider"
	Collider.Size = Part.Size / 1.7
	Collider.CFrame = Part.CFrame
	Collider.Transparency = 1
	Collider.Massless = true
	Collider.CanTouch = false
	Collider.CollisionGroup = ColliderGroup
	Collider:SetAttribute("__Ragdoll", true)

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Part
	Weld.Part1 = Collider
	Weld.Parent = Collider
	Collider.Parent = Part

	-- Resolved after parenting: the collider of a character in a private Layer uses its private group.
	Knit.GetService("LayerService"):SetCollisionGroup(Collider, ColliderGroup)

	return Collider
end

local function ReplaceJoint(Motor: Motor6D, Part0: BasePart, Part1: BasePart, Frame: CFrame, State: RigState)
	-- Start both ends of the socket at the same world pose to avoid snapping animated limbs.
	local Attachment0 = Attach(Part0, Frame)
	local Attachment1 = Attach(Part1, Part1.CFrame:ToObjectSpace(Part0.CFrame * Frame))
	local Socket = Instance.new("BallSocketConstraint")
	Socket.Name = "RagdollConstraint"
	Socket.Attachment0 = Attachment0
	Socket.Attachment1 = Attachment1
	Socket.Radius = 0.15
	Socket.LimitsEnabled = true
	Socket.UpperAngle = 45
	Socket.TwistLimitsEnabled = true
	Socket.TwistLowerAngle = -70
	Socket.TwistUpperAngle = 70
	Socket.MaxFrictionTorque = Config.JointFrictionTorque
	Socket:SetAttribute("__Ragdoll", true)
	Socket.Parent = Motor.Parent

	local Collider = CreateCollider(Part1)
	table.insert(State.Objects, Socket)
	table.insert(State.Objects, Attachment0)
	table.insert(State.Objects, Attachment1)
	table.insert(State.Objects, Collider)
	table.insert(State.Colliders, Collider)

	Motor.Enabled = false
	table.insert(State.Motors, Motor)
end

function RagdollRig.Enable(Character: Model, Humanoid: Humanoid, Root: BasePart): boolean
	if Active[Character] then
		return false
	end

	-- What turns an NPC to whoever it looks at (AIService). Whoever enables it meanwhile, on a limp body it only
	-- makes it thrash around, and one that never lies still never gets up.
	local Facing = Root:FindFirstChild("LookPlayer") :: AlignOrientation?
	local State: RigState = {
		Humanoid = Humanoid,
		RequiresNeck = Humanoid.RequiresNeck,
		BreakJointsOnDeath = Humanoid.BreakJointsOnDeath,
		Root = Root,
		RootCanCollide = Root.CanCollide,
		Motors = {},
		Objects = {},
		Colliders = {},
		Facing = Facing,
		FacingTorque = if Facing then Facing.MaxTorque else 0,
	}
	Active[Character] = State
	State.DestroyConnection = Character.Destroying:Once(function()
		Active[Character] = nil
	end)
	Humanoid.RequiresNeck = false
	Humanoid.BreakJointsOnDeath = false
	Root.CanCollide = false
	if Facing then
		Facing.MaxTorque = 0
	end

	for _, Motor: Motor6D in Character:QueryDescendants("Motor6D") do
		local Frame = AttachmentCFrames[Motor.Name]
		local Part0, Part1 = Motor.Part0, Motor.Part1
		if Frame and Part0 and Part1 and Part0.Parent == Character and Part1.Parent == Character
			and Motor.Enabled and not Motor:GetAttribute("NotRagdoll") then
			ReplaceJoint(Motor, Part0, Part1, Frame, State)
		end
	end

	local function UpdateColliders()
		local CanCollide = not Character:GetAttribute("Carried")
		for _, Collider in State.Colliders do
			Collider.CanCollide = CanCollide
		end
	end
	State.CarryConnection = Character:GetAttributeChangedSignal("Carried"):Connect(UpdateColliders)
	UpdateColliders()
	return true
end

function RagdollRig.Restore(Character: Model)
	local State = Active[Character]
	if not State then
		return
	end
	Active[Character] = nil
	if State.CarryConnection then
		State.CarryConnection:Disconnect()
	end
	if State.DestroyConnection then
		State.DestroyConnection:Disconnect()
	end

	for _, Object in State.Objects do
		Object:Destroy()
	end
	for _, Motor in State.Motors do
		if Motor:IsDescendantOf(Character) then
			Motor.Transform = CFrame.identity
			Motor.Enabled = true
		end
	end
	if State.Root.Parent then
		State.Root.CanCollide = State.RootCanCollide
	end
	if State.Facing then
		State.Facing.MaxTorque = State.FacingTorque
	end
	if State.Humanoid.Parent then
		State.Humanoid.RequiresNeck = State.RequiresNeck
		State.Humanoid.BreakJointsOnDeath = State.BreakJointsOnDeath
	end
end

return RagdollRig
