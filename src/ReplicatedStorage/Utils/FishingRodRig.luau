local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)

local FishingRodRig = {}

local ANIMATED_PART_NAME = "StylizedFishingRod"
local ANIMATED_GRIP = CFrame.new(-0.160919189, -0.971358061, -2.32939148) * CFrame.Angles(0, math.pi, 0)

function FishingRodRig.Detach(Character: Model, Rod: Instance?)
	local Arm = Character:FindFirstChild("Right Arm")
	local Motor = Arm and Arm:FindFirstChild(ANIMATED_PART_NAME)
	if not Motor or not Motor:IsA("Motor6D") then
		return
	end

	local AnimatedPart = Motor.Part1
	if Rod and (not AnimatedPart or AnimatedPart.Parent ~= Rod) then
		return
	end

	Motor:Destroy()
	if AnimatedPart then
		AnimatedPart:Destroy()
	end
end

function FishingRodRig.Attach(Character: Model, Rod: Instance): Motor6D?
	local Arm = Character:FindFirstChild("Right Arm")
	local Mesh = Rod:FindFirstChild(FishingConfig.RodPartName)
	if not Arm or not Arm:IsA("BasePart") or not Mesh or not Mesh:IsA("BasePart") then
		return nil
	end

	FishingRodRig.Detach(Character)

	-- The animation moves the original grip. The visible rod follows it at its own offset.
	local AnimatedPart = Instance.new("Part")
	AnimatedPart.Name = ANIMATED_PART_NAME
	AnimatedPart.Size = Vector3.one * 0.1
	AnimatedPart.Transparency = 1
	AnimatedPart.CanCollide = false
	AnimatedPart.CanTouch = false
	AnimatedPart.CanQuery = false
	AnimatedPart.Massless = true
	AnimatedPart.CFrame = Arm.CFrame * ANIMATED_GRIP

	local Weld = Instance.new("Weld")
	Weld.Part0 = AnimatedPart
	Weld.Part1 = Mesh
	Weld.C0 = ANIMATED_GRIP:ToObjectSpace(FishingConfig.RodGrip)
	Weld.Parent = AnimatedPart
	AnimatedPart.Parent = Rod

	local Motor = Instance.new("Motor6D")
	Motor.Name = ANIMATED_PART_NAME
	Motor.Part0 = Arm
	Motor.Part1 = AnimatedPart
	Motor.C0 = ANIMATED_GRIP
	Motor.Parent = Arm

	return Motor
end

return FishingRodRig
