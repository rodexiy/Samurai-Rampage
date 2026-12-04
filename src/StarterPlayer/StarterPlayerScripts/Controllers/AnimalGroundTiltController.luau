local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.AnimalConfig)

local AnimalGroundTiltController = {}

local SAMPLE_INTERVAL = 0.12
local IDLE_SAMPLE_INTERVAL = 0.35
local RESPONSE = 12
local MAX_TILT_Y = math.cos(math.rad(45))
local MAX_TILT_HORIZONTAL = math.sin(math.rad(45))
local MIN_SUPPORT_NORMAL_Y = 0.64
local PROBE_HEIGHT = Vector3.yAxis * 3
local PROBE_DIRECTION = -Vector3.yAxis * 7
local FORWARD = -Vector3.zAxis

export type State = {
	Bone: Bone,
	ProbeSpacing: number,
	Normal: Vector3,
	TargetNormal: Vector3,
	SampleElapsed: number,
	HasSample: boolean,
	GroundMaterial: Enum.Material?,
	Frozen: boolean,
	AnimationTransform: CFrame?,
}

local Params = RaycastParams.new()
Params.FilterType = Enum.RaycastFilterType.Exclude
Params.RespectCanCollide = true
Params.IgnoreWater = true

function AnimalGroundTiltController.SetExcluded(VisualsFolder: Folder, Character: Model?)
	local Excluded: { Instance } = { VisualsFolder }
	if Character then
		table.insert(Excluded, Character)
	end
	for _, Name in { "Entity", "NPCs" } do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Excluded, Folder)
		end
	end

	Params.FilterDescendantsInstances = Excluded
end

function AnimalGroundTiltController.Create(Model: Model, Species: Config.Species): State?
	local Name = Species.GroundBone
	local Bone = Name and Model:FindFirstChild(Name, true)
	if not Bone or not Bone:IsA("Bone") then
		return nil
	end

	return {
		Bone = Bone,
		ProbeSpacing = Species.HitboxSize.Z * 0.27,
		Normal = Vector3.yAxis,
		TargetNormal = Vector3.yAxis,
		SampleElapsed = 0,
		HasSample = false,
		Frozen = false,
		AnimationTransform = nil,
	}
end

local function ProbeGround(Position: Vector3): RaycastResult?
	local Hit = workspace:Raycast(Position + PROBE_HEIGHT, PROBE_DIRECTION, Params)
	return if Hit and Hit.Normal.Y >= MIN_SUPPORT_NORMAL_Y then Hit else nil
end

local function SampleGround(Frame: CFrame, Spacing: number): (Vector3, Enum.Material?)
	local Center = ProbeGround(Frame.Position)
	if not Center then
		return Vector3.yAxis, nil
	end

	local Offset = Frame.LookVector * Spacing
	local Front = ProbeGround(Frame.Position + Offset) or Center
	local Back = ProbeGround(Frame.Position - Offset) or Center
	local Normal = (Center.Normal * 2 + Front.Normal + Back.Normal).Unit
	if Normal.Y < MAX_TILT_Y then
		local Horizontal = Vector3.new(Normal.X, 0, Normal.Z).Unit
		Normal = Horizontal * MAX_TILT_HORIZONTAL + Vector3.yAxis * MAX_TILT_Y
	end

	return Normal, Center.Material
end

function AnimalGroundTiltController.Restore(State: State)
	local AnimationTransform = State.AnimationTransform
	if AnimationTransform then
		State.Bone.Transform = AnimationTransform
		State.AnimationTransform = nil
	end
end

function AnimalGroundTiltController.Apply(
	State: State,
	Frame: CFrame,
	DeltaTime: number,
	Moving: boolean,
	Frozen: boolean
)
	State.SampleElapsed += DeltaTime
	local Interval = if Moving then SAMPLE_INTERVAL else IDLE_SAMPLE_INTERVAL
	if not State.HasSample or (if Frozen then not State.Frozen else State.SampleElapsed >= Interval) then
		State.TargetNormal, State.GroundMaterial = SampleGround(Frame, State.ProbeSpacing)
		if not State.HasSample then
			State.Normal = State.TargetNormal
		end
		State.HasSample = true
		State.SampleElapsed = 0
	end
	State.Frozen = Frozen

	local Alpha = 1 - math.exp(-RESPONSE * DeltaTime)
	State.Normal = State.Normal:Lerp(State.TargetNormal, Alpha).Unit
	if State.Normal.Y >= 0.999998 then
		return
	end

	local Up = Frame:VectorToObjectSpace(State.Normal)
	local Forward = FORWARD - Up * FORWARD:Dot(Up)
	local Slope = CFrame.lookAlong(Vector3.zero, Forward, Up)
	local Bind = Frame:ToObjectSpace(State.Bone.WorldCFrame)
	local AnimationTransform = State.Bone.Transform

	-- Rotate the animated rig around its ground pivot, in the root bone's bind space.
	State.AnimationTransform = AnimationTransform
	State.Bone.Transform = Bind:Inverse() * Slope * Bind * AnimationTransform
end

return AnimalGroundTiltController
