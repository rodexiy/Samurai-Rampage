local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local GetAssemblyMass = require(ReplicatedStorage.Shared.Utils.GetAssemblyMass)

local KnockbackService = Knit.CreateService({
	Name = "KnockbackService",
	Client = {},
})

local RagdollService
local FlingSpeed = 50
local FlingForceDuration = 0.2
local FlingRagdollDuration = 1
local MaxAcceleration = 900

function KnockbackService:Push(Character: Model, Velocity: Vector3, Duration: number): Attachment?
	local Root = Character.PrimaryPart
	if not Root or Root.Anchored then
		return nil
	end

	local Mass = GetAssemblyMass(Character)
	if Mass <= 0 or not (Velocity.Magnitude < math.huge) then
		return nil
	end

	local Previous = Root:FindFirstChild("Knockback")
	if Previous and Previous:IsA("Attachment") then
		Previous:Destroy()
	end

	local Attachment = Instance.new("Attachment")
	Attachment.Name = "Knockback"

	local Force = Instance.new("LinearVelocity")
	Force.Attachment0 = Attachment
	Force.RelativeTo = Enum.ActuatorRelativeTo.World
	Force.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	Force.VectorVelocity = Velocity
	Force.ForceLimitsEnabled = true
	Force.MaxForce = Mass * MaxAcceleration
	Force.Parent = Attachment
	Attachment.Parent = Root
	Debris:AddItem(Attachment, Duration)
	return Attachment
end

local function PrepareFling(Character: Model, ShouldRagdoll: boolean?): boolean
	if not Character.PrimaryPart or Character.PrimaryPart.Anchored or Character:GetAttribute("RoninYielding") then
		return false
	end

	if ShouldRagdoll ~= false or Character:GetAttribute("Ragdoll") then
		RagdollService:Ragdoll(Character, 0, nil, FlingRagdollDuration)
	end
	return Character.PrimaryPart ~= nil and not Character.PrimaryPart.Anchored
end

function KnockbackService:FlingWithVelocity(Character: Model, Velocity: Vector3, ShouldRagdoll: boolean?)
	if PrepareFling(Character, ShouldRagdoll) then
		self:Push(Character, Velocity, FlingForceDuration)
	end
end

function KnockbackService:FlingInDirection(
	Character: Model,
	Direction: Vector3,
	ShouldRagdoll: boolean?,
	Speed: number?
)
	if Direction.Magnitude <= 0.001 or not PrepareFling(Character, ShouldRagdoll) then
		return
	end
	Direction = Direction.Unit
	self:Push(Character, Direction * (Speed or FlingSpeed), FlingForceDuration)
end

function KnockbackService:Fling(Character: Model, Attacker: Model, ShouldRagdoll: boolean?, Speed: number?)
	local AttackerFrame = Attacker:GetPivot()
	local Offset = Character:GetPivot().Position - AttackerFrame.Position
	local Direction = Vector3.new(Offset.X, 0, Offset.Z)
	if Direction.Magnitude <= 0.001 then
		local Look = AttackerFrame.LookVector
		Direction = Vector3.new(Look.X, 0, Look.Z)
	end
	self:FlingInDirection(Character, Direction, ShouldRagdoll, Speed)
end

function KnockbackService.KnitInit()
	RagdollService = Knit.GetService("RagdollService")
end

return KnockbackService
