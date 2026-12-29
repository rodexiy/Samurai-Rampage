local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Moves the race parts that never stay still, such as a raijin's drums. Every Motor6D tagged RaceMotion
-- says how with its attributes, and they can be combined:
--   Center + OrbitPeriod: circles the center, one lap each OrbitPeriod seconds (negative turns the other way).
--   Center + StepPeriod: hops to the place of the next part of the same model every StepPeriod seconds.
--   Bob + BobPeriod: floats up and down by Bob studs.
--   SpinPeriod: turns around itself.
--   Sway: tilts by that many degrees along with the bob.
--   Phase: part of the bob cycle it starts at, from 0 to 1.
local RaceMotionController = Knit.CreateController({
	Name = "RaceMotionController",
})

type Slot = { Angle: number, Radius: number }

type Motion = {
	Rest: CFrame,
	InverseRest: CFrame,
	Center: Vector3?,
	OrbitPeriod: number?,
	StepPeriod: number?,
	SpinPeriod: number?,
	Bob: number,
	BobPeriod: number,
	Sway: number,
	Phase: number,
	-- Places the parts of a stepping group take turns in, and which one this part starts at.
	Slots: { Slot }?,
	SlotIndex: number?,
}

local TAG = "RaceMotion"
local RENDER_DISTANCE = 200
-- Part of each step spent moving; the rest is a pause.
local STEP_MOVE_PORTION = 0.35
local TAU = math.pi * 2

local Motions: { [Motor6D]: Motion } = {}
local UpdateConnection: RBXScriptConnection? = nil

local function GetSlot(Position: Vector3, Center: Vector3): Slot
	local Offset = Position - Center
	return { Angle = math.atan2(Offset.Y, Offset.X) % TAU, Radius = Vector2.new(Offset.X, Offset.Y).Magnitude }
end

local function GetSlots(Motor: Motor6D, Center: Vector3): ({ Slot }, number)
	local Own = GetSlot(Motor.C0.Position, Center)
	local Slots = {}
	for _, Other in (Motor.Parent :: Instance):GetChildren() do
		if Other:IsA("Motor6D") and Other:GetAttribute("StepPeriod") then
			table.insert(Slots, GetSlot(Other.C0.Position, Center))
		end
	end

	table.sort(Slots, function(A: Slot, B: Slot): boolean
		return A.Angle < B.Angle
	end)

	for Index, Slot in Slots do
		if Slot.Angle == Own.Angle then
			return Slots, Index
		end
	end

	return { Own }, 1
end

local function CreateMotion(Motor: Motor6D): Motion
	local Center = Motor:GetAttribute("Center")
	local StepPeriod = Motor:GetAttribute("StepPeriod")
	local Motion: Motion = {
		Rest = Motor.C0,
		InverseRest = Motor.C0:Inverse(),
		Center = Center,
		OrbitPeriod = Motor:GetAttribute("OrbitPeriod"),
		StepPeriod = StepPeriod,
		SpinPeriod = Motor:GetAttribute("SpinPeriod"),
		Bob = Motor:GetAttribute("Bob") or 0,
		BobPeriod = Motor:GetAttribute("BobPeriod") or 1,
		Sway = math.rad(Motor:GetAttribute("Sway") or 0),
		Phase = Motor:GetAttribute("Phase") or 0,
	}

	if Center and StepPeriod then
		Motion.Slots, Motion.SlotIndex = GetSlots(Motor, Center)
	end

	return Motion
end

local function Orbit(Rest: CFrame, Center: Vector3, Angle: number): CFrame
	return CFrame.new(Center) * CFrame.Angles(0, 0, Angle) * CFrame.new(-Center) * Rest
end

local function Step(Motion: Motion, Center: Vector3, Slots: { Slot }, SlotIndex: number, Time: number): CFrame
	local Steps = Time / (Motion.StepPeriod :: number)
	local Current = (SlotIndex - 1 + math.floor(Steps)) % #Slots + 1
	local From, To = Slots[Current], Slots[Current % #Slots + 1]

	local Portion = math.min(Steps % 1 / STEP_MOVE_PORTION, 1)
	local Alpha = TweenService:GetValue(Portion, Enum.EasingStyle.Back, Enum.EasingDirection.InOut)
	local Angle = From.Angle + (To.Angle - From.Angle) % TAU * Alpha
	local Radius = math.lerp(From.Radius, To.Radius, Alpha)

	-- Rolls along the way, like a wheel following the arc.
	local Position = Vector3.new(
		Center.X + math.cos(Angle) * Radius,
		Center.Y + math.sin(Angle) * Radius,
		Motion.Rest.Position.Z
	)
	return CFrame.new(Position) * CFrame.Angles(0, 0, Angle - Slots[SlotIndex].Angle) * Motion.Rest.Rotation
end

local function GetTransform(Motion: Motion, Time: number): CFrame
	local Target = Motion.Rest
	if Motion.Center and Motion.Slots and Motion.SlotIndex then
		Target = Step(Motion, Motion.Center, Motion.Slots, Motion.SlotIndex, Time)
	elseif Motion.Center and Motion.OrbitPeriod then
		Target = Orbit(Target, Motion.Center, Time / Motion.OrbitPeriod % 1 * TAU)
	end

	local Wave = (Time / Motion.BobPeriod + Motion.Phase) % 1 * TAU
	if Motion.Bob ~= 0 then
		Target = CFrame.new(0, math.sin(Wave) * Motion.Bob, 0) * Target
	end
	if Motion.Sway ~= 0 then
		Target *= CFrame.Angles(0, 0, math.cos(Wave) * Motion.Sway)
	end
	if Motion.SpinPeriod then
		Target *= CFrame.Angles(0, 0, Time / Motion.SpinPeriod % 1 * TAU)
	end

	return Motion.InverseRest * Target
end

local function Update()
	local Camera = workspace.CurrentCamera
	if not Camera then
		return
	end

	-- The server clock keeps the drums in the same place for everyone.
	local Time = workspace:GetServerTimeNow()
	local CameraPosition = Camera.CFrame.Position
	for Motor, Motion in Motions do
		local Root = Motor.Part0
		if Root and (Root.Position - CameraPosition).Magnitude < RENDER_DISTANCE then
			Motor.Transform = GetTransform(Motion, Time)
		end
	end
end

local function AddMotor(Motor: Instance)
	-- The models in ReplicatedStorage have the tag too.
	if not Motor:IsA("Motor6D") or not Motor:IsDescendantOf(workspace) then
		return
	end

	Motions[Motor] = CreateMotion(Motor)
	if not UpdateConnection then
		UpdateConnection = RunService.PreSimulation:Connect(Update)
	end
end

local function RemoveMotor(Motor: Instance)
	Motions[Motor :: Motor6D] = nil
	if UpdateConnection and next(Motions) == nil then
		UpdateConnection:Disconnect()
		UpdateConnection = nil
	end
end

function RaceMotionController.KnitStart()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(AddMotor)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(RemoveMotor)

	for _, Motor in CollectionService:GetTagged(TAG) do
		AddMotor(Motor)
	end
end

return RaceMotionController
