local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseBalanceController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseBalanceController)
local HorseTerrainPredictionController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseTerrainPredictionController)
local HorseRiderController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseRiderController)
local HorseTailController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseTailController)
local HorseJumpPoseController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseJumpPoseController)
local HorseJumpClipController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseJumpClipController)
local HorseMotionController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseMotionController)
local HorseExpressionController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseExpressionController)
local HorseSpringController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseSpringController)
local HorseHoofSoundController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseHoofSoundController)
local HorseMovementEffectsController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseMovementEffectsController)
local HorseClipController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseClipController)
local Settings = HorseConfig.Animation
local Running = Settings.Running
local MinimumSupportNormal = math.cos(HorseConfig.Grounding.MaximumSupportSlope)
local GALLOP_EFFECT_WEIGHT = 0.5
local HorseRigController = {}

local function IsLocalMount(Model: Model): boolean
	local UserId = Players.LocalPlayer.UserId
	return Model:GetAttribute("RiderUserId") == UserId or Model:GetAttribute("PassengerUserId") == UserId
end

local function Blend(From: number, To: number, Weight: number): number
	return From + (To - From) * Weight
end

local function Ease(Value: number): number
	local Alpha = math.clamp(Value, 0, 1)

	return Alpha * Alpha * Alpha * (10 + Alpha * (-15 + Alpha * 6))
end

type Pose = { Bone: Bone, Transform: CFrame }
export type JumpPhase = HorseJumpPoseController.Phase
export type Joint = {
	Bone: Bone,
	Rest: CFrame,
	Axis: Vector3,
	Angle: number,
	FrameAngle: number,
	AngleStep: number,
	Minimum: number,
	Maximum: number,
	Point: Vector2,
}
export type Foot = {
	Prefix: string,
	Target: Attachment,
	Hoof: Bone,
	Joints: { Joint },
	SolveRoot: number,
	ShoulderAngle: number,
	Sound: HorseHoofSoundController.State,
	ShoeEffect: HorseMovementEffectsController.Shoe?,
	ParentAxis: Vector3,
	MaximumReach: number,
	UpperLength: number,
	LowerLength: number,
	UpperRestAngle: number,
	ElbowRestAngle: number,
	DownAxis: Vector3,
	Rest: CFrame,
	Phase: number,
	GallopPhase: number,
	RunPhase: number,
	Cycle: number,
	Front: boolean,
	Plant: Vector3?,
	Support: BasePart?,
	SupportPoint: Vector3?,
	Normal: Vector3,
	Grounded: boolean,
	InSwing: boolean,
	ForcedSwing: boolean,
	SwingAlpha: number,
	SwingDuration: number,
	SwingReady: boolean,
	SwingLocalStart: Vector3,
	SwingStartVelocity: Vector3,
	JustStarted: boolean,
	SwingGoal: Vector3,
	LastTarget: Vector3,
	SolverEnabled: boolean,
	Seeded: boolean,
	StartStep: boolean,
	GroundHit: RaycastResult?,
	GroundFrame: CFrame?,
	Prediction: HorseTerrainPredictionController.Contact,
}
export type Rig = {
	Model: Model,
	Root: BasePart,
	Body: Bone,
	BodyRest: CFrame,
	BodyTransform: CFrame,
	BodyMotion: CFrame,
	SaddleBone: Bone,
	SaddleRest: CFrame,
	SaddleMotion: CFrame,
	Rider: HorseRiderController.State,
	Passenger: HorseRiderController.State,
	Neck: Bone?,
	NeckAxis: Vector3,
	NeckYawAxis: Vector3,
	NeckYaw: number,
	LookPitch: number,
	NeckPitch: number,
	NeckPitchVelocity: number,
	BodyPitch: number,
	BodyPitchVelocity: number,
	TailMotion: HorseTailController.State,
	Expression: HorseExpressionController.State,
	Clips: HorseClipController.State,
	UsingClip: boolean,
	Motion: HorseMotionController.State,
	MotionTime: number,
	Poses: { Pose },
	Original: { [Bone]: CFrame },
	Feet: { Foot },
	Targets: BasePart,
	SpeedEffect: HorseMovementEffectsController.Speed?,
	Params: RaycastParams,
	Scale: number,
	Phase: number,
	Speed: number,
	-- 1 while walking forward, -1 while backing up.
	Direction: number,
	Gallop: number,
	Sprint: number,
	Frequency: number,
	Velocity: Vector3,
	Quality: number,
	Elapsed: number,
	ProbeElapsed: number,
	LastFrame: CFrame,
	Normal: Vector3,
	BodyOffset: number,
	GaitBounce: number,
	BalanceOffset: number,
	Balance: HorseBalanceController.State,
	Epoch: number,
	Smooth: boolean,
	Prediction: HorseTerrainPredictionController.Motion,
	PredictionContacts: { HorseTerrainPredictionController.Contact },
	PredictionElapsed: number,
	IdleWeight: number,
	Resting: boolean,
	Jump: HorseJumpPoseController.State,
	JumpClips: HorseJumpClipController.State,
	Airborne: boolean,
}

local function GetBoneFrame(Bone: Bone, Cache: { [Instance]: CFrame }): CFrame
	local Existing = Cache[Bone]
	if Existing then
		return Existing
	end

	local Parent = Bone.Parent
	local Frame = CFrame.identity
	if Parent and Parent:IsA("Bone") then
		Frame = GetBoneFrame(Parent, Cache)
	elseif Parent and Parent:IsA("BasePart") then
		Frame = Parent.CFrame
	end

	Frame *= Bone.CFrame * Bone.Transform
	Cache[Bone] = Frame
	return Frame
end

local function GetPlant(Foot: Foot): Vector3?
	if Foot.Support and Foot.Support:IsDescendantOf(workspace) and Foot.SupportPoint then
		return Foot.Support.CFrame:PointToWorldSpace(Foot.SupportPoint)
	end

	return Foot.Plant
end

local function PlantFoot(Foot: Foot, Position: Vector3, Surface: Instance?)
	Foot.Plant = Position
	Foot.Support = if Surface and Surface:IsA("BasePart") then Surface else nil
	Foot.SupportPoint = if Foot.Support then Foot.Support.CFrame:PointToObjectSpace(Position) else nil
	Foot.InSwing = false
	Foot.ForcedSwing = false
end

local function ClearContacts(Rig: Rig)
	Rig.BalanceOffset = 0
	HorseBalanceController.Reset(Rig.Balance)
	Rig.NeckYaw = 0
	Rig.LookPitch = 0
	Rig.NeckPitch = 0
	Rig.NeckPitchVelocity = 0
	Rig.BodyPitch = 0
	Rig.BodyPitchVelocity = 0
	HorseTailController.Reset(Rig.TailMotion)
	HorseExpressionController.Reset(Rig.Expression)
	Rig.Prediction = HorseTerrainPredictionController.Create()
	local Heading = Rig.Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	Rig.Prediction.Heading = if Heading.Magnitude > 0.001 then Heading.Unit else -Vector3.zAxis
	Rig.PredictionContacts = {}
	for _, Foot in Rig.Feet do
		HorseHoofSoundController.Reset(Foot.Sound)
		Foot.Plant = nil
		Foot.Support = nil
		Foot.SupportPoint = nil
		Foot.InSwing = false
		Foot.ForcedSwing = false
		Foot.SwingReady = true
		Foot.Grounded = false
		Foot.Seeded = false
		Foot.StartStep = false
		Foot.ShoulderAngle = 0
		Foot.GroundHit = nil
		Foot.GroundFrame = nil
		Foot.Prediction = HorseTerrainPredictionController.CreateContact(Foot.Front)
		table.insert(Rig.PredictionContacts, Foot.Prediction)
	end
	Rig.ProbeElapsed = Settings.FullInterval
	Rig.PredictionElapsed = Settings.Prediction.Interval
end

local function RestoreClipPose(Rig: Rig)
	-- Animation tracks can key bones the procedural rig leaves alone, including the tail.
	for Bone, Transform in Rig.Original do
		if Bone.Parent then
			Bone.Transform = Transform
		end
	end
end

function HorseRigController.SetQuality(Rig: Rig, Quality: number)
	if Rig.Quality == Quality then
		return
	end

	Rig.Quality = Quality
	HorseJumpClipController.Stop(Rig.JumpClips)
	if Quality == 0 then
		HorseClipController.Stop(Rig.Clips)
		if Rig.UsingClip then
			RestoreClipPose(Rig)
			Rig.UsingClip = false
		end
		if Rig.SpeedEffect then
			HorseMovementEffectsController.SetSpeedEnabled(Rig.SpeedEffect, false)
		end
	end
	HorseRiderController.Reset(Rig.Rider)
	HorseRiderController.Reset(Rig.Passenger)
	for _, Foot in Rig.Feet do
		Foot.SolverEnabled = Quality == 2
	end
	if not Rig.UsingClip then
		for _, Pose in Rig.Poses do
			Pose.Bone.Transform = Pose.Transform
		end
	end

	ClearContacts(Rig)
	Rig.LastFrame = Rig.Root.CFrame
	Rig.Elapsed = 0
end

local function CreateFoot(Rig: Rig, Bones: { [string]: Bone }, Definition: any): Foot
	local Hoof = Bones[Definition.Prefix .. Definition.Hoof]
	local SolveRoot = if Definition.Front then 2 else 1
	local RootBone = Bones[Definition.Prefix .. SolveRoot]
	local Elbow = Bones[Definition.Prefix .. (SolveRoot + 1)]
	local Parent = RootBone.Parent :: Bone
	local Upper = Elbow.WorldPosition - RootBone.WorldPosition
	local Lower = Hoof.WorldPosition - Elbow.WorldPosition
	local UpperAngle = math.atan2(Upper:Dot(Rig.Root.CFrame.LookVector), -Upper:Dot(Rig.Root.CFrame.UpVector))
	local LowerAngle = math.atan2(Lower:Dot(Rig.Root.CFrame.LookVector), -Lower:Dot(Rig.Root.CFrame.UpVector))
	local Rest = Rig.Root.CFrame:ToObjectSpace(Hoof.WorldCFrame)
	local Target = Instance.new("Attachment")
	Target.Name = Definition.Prefix .. "Target"
	Target.Parent = Rig.Targets
	Target.WorldCFrame = Hoof.WorldCFrame

	local Limits = if Definition.Front then Settings.FrontJointLimits else Settings.BackJointLimits
	local Joints: { Joint } = {}
	local Length = 0
	for Index = 1, Definition.Hoof do
		local Bone = Bones[Definition.Prefix .. Index]
		if Index > SolveRoot then
			Length += (Bone.WorldPosition - Bones[Definition.Prefix .. (Index - 1)].WorldPosition).Magnitude
		end
		table.insert(Joints, {
			Bone = Bone, Rest = Rig.Original[Bone],
			-- Mirrored legs have different bind axes; derive each hinge from the bind pose.
			Axis = Bone.TransformedWorldCFrame:VectorToObjectSpace(Rig.Root.CFrame.RightVector).Unit,
			Angle = 0, FrameAngle = 0, AngleStep = math.huge,
			Minimum = math.rad(Limits[Index][1]), Maximum = math.rad(Limits[Index][2]),
			Point = Vector2.zero,
		})
	end

	return {
		Prefix = Definition.Prefix, Target = Target, Hoof = Hoof, Joints = Joints, Rest = Rest, SolveRoot = SolveRoot, ShoulderAngle = 0,
		Sound = HorseHoofSoundController.Create(Rig.Root, Definition.Prefix),
		ShoeEffect = HorseMovementEffectsController.CreateShoe(Rig.Targets, Definition.Prefix),
		MaximumReach = Length * Settings.MaximumLegExtension,
		UpperLength = Upper.Magnitude, LowerLength = Lower.Magnitude,
		UpperRestAngle = UpperAngle, ElbowRestAngle = (LowerAngle - UpperAngle + math.pi) % (math.pi * 2) - math.pi,
		DownAxis = RootBone.TransformedWorldCFrame:VectorToObjectSpace(-Rig.Root.CFrame.UpVector).Unit,
		ParentAxis = Parent.TransformedWorldCFrame:VectorToObjectSpace(Rig.Root.CFrame.RightVector).Unit,
		Phase = Definition.Phase, GallopPhase = Definition.GallopPhase, RunPhase = Definition.RunPhase, Cycle = Definition.Phase,
		Front = Definition.Front, Normal = Vector3.yAxis,
		Grounded = false, InSwing = false, ForcedSwing = false, SwingAlpha = 0,
		SwingDuration = Settings.SettleDuration, SwingReady = true,
		SwingGoal = Hoof.WorldPosition, LastTarget = Hoof.WorldPosition,
		SwingLocalStart = Rest.Position, SwingStartVelocity = Vector3.zero, JustStarted = false,
		SolverEnabled = false, Seeded = false, StartStep = false,
		Prediction = HorseTerrainPredictionController.CreateContact(Definition.Front),
	}
end

function HorseRigController.Create(Model: Model, TargetFolder: Folder): Rig?
	local Root = Model.PrimaryPart
	if not Root then
		return nil
	end

	local Bones: { [string]: Bone } = {}
	local Poses = {}
	local Original: { [Bone]: CFrame } = {}
	for _, Bone in Model:QueryDescendants("Bone") :: { Bone } do
		Bones[Bone.Name] = Bone
		Original[Bone] = Bone.Transform
		if Settings.Tail.Enabled or not Bone.Name:match("^SK_tail") then
			table.insert(Poses, { Bone = Bone, Transform = Bone.Transform })
		end
	end
	if not Bones.SK_root then
		return nil
	end
	for _, Definition in Settings.Legs do
		for Index = 1, Definition.Hoof do
			if not Bones[Definition.Prefix .. Index] then
				return nil
			end
		end
	end

	local Targets = Instance.new("Part")
	Targets.Name = Model.Name .. "_HoofTargets"
	Targets.Anchored = true
	Targets.Size = Vector3.one
	Targets.Transparency = 1
	Targets.CanCollide = false
	Targets.CanQuery = false
	Targets.CanTouch = false
	Targets.CastShadow = false
	Targets.CFrame = Root.CFrame
	Targets.Parent = TargetFolder

	local Filter: { Instance } = { Model, TargetFolder }
	for _, Name in { "Horses", "Entity" } do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Filter, Folder)
		end
	end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Filter
	Params.RespectCanCollide = true

	-- Imported Model.Scale is not the horse's world size.
	local Scale = (Bones.SK_L_F_leg_2.WorldPosition - Bones.SK_L_F_leg_7.WorldPosition).Magnitude / 5.65
	local Rig: Rig = {
		Model = Model, Root = Root, Body = Bones.SK_root, Neck = Bones.SK_neck,
		BodyRest = Root.CFrame:ToObjectSpace(Bones.SK_root.TransformedWorldCFrame),
		BodyTransform = Original[Bones.SK_root],
		BodyMotion = CFrame.identity, Rider = HorseRiderController.Create(), Passenger = HorseRiderController.Create(true),
		SaddleBone = Bones.SK_spine_2 or Bones.SK_root,
		SaddleRest = Root.CFrame:ToObjectSpace((Bones.SK_spine_2 or Bones.SK_root).TransformedWorldCFrame),
		SaddleMotion = CFrame.identity,
		NeckAxis = if Bones.SK_neck then Bones.SK_neck.TransformedWorldCFrame:VectorToObjectSpace(Root.CFrame.RightVector).Unit else Vector3.xAxis,
		NeckYawAxis = if Bones.SK_neck then Bones.SK_neck.TransformedWorldCFrame:VectorToObjectSpace(Root.CFrame.UpVector).Unit else Vector3.yAxis,
		NeckYaw = 0, LookPitch = 0, NeckPitch = 0, NeckPitchVelocity = 0,
		BodyPitch = 0, BodyPitchVelocity = 0,
		TailMotion = HorseTailController.Create(Root, Bones, Original),
		Expression = HorseExpressionController.Create(Root, Bones, Original),
		Clips = HorseClipController.Create(Model), UsingClip = false,
		Motion = HorseMotionController.Create(), MotionTime = 0,
		Poses = Poses, Original = Original, Feet = {}, Targets = Targets, Params = Params, Scale = Scale,
		SpeedEffect = HorseMovementEffectsController.CreateSpeed(Targets, Scale),
		Phase = 0, Speed = 0, Direction = 1, Gallop = 0, Sprint = 0, Frequency = Settings.MinimumFrequency,
		Velocity = Vector3.zero, Quality = -1, Elapsed = 0, ProbeElapsed = 0,
		LastFrame = Root.CFrame, Normal = Vector3.yAxis, BodyOffset = 0, GaitBounce = 0, BalanceOffset = 0,
		Balance = HorseBalanceController.Create(),
		Epoch = Model:GetAttribute("GaitEpoch") or workspace:GetServerTimeNow(),
		Smooth = false,
		Prediction = HorseTerrainPredictionController.Create(), PredictionContacts = {}, PredictionElapsed = 0,
		IdleWeight = 1, Resting = true,
		Jump = HorseJumpPoseController.Create(), JumpClips = HorseJumpClipController.Create(Model, Original), Airborne = false,
	}
	for _, Definition in Settings.Legs do
		local Foot = CreateFoot(Rig, Bones, Definition)
		table.insert(Rig.Feet, Foot)
		for _, Joint in Foot.Joints do
			Rig.JumpClips.LegBones[Joint.Bone] = true
		end
	end

	HorseRigController.SetQuality(Rig, 0)
	return Rig
end

local function GetRiderLook(Rig: Rig, Now: number, Direction: Vector3?): Vector3?
	if typeof(Rig.Model:GetAttribute("RiderUserId")) ~= "number" then
		return nil
	end
	if Direction then
		return Direction
	end
	local Time = Rig.Model:GetAttribute("RiderLookTime")
	local RemoteDirection = Rig.Model:GetAttribute("RiderLookDirection")
	if typeof(Time) == "number" and typeof(RemoteDirection) == "Vector3"
		and Now - Time >= -1 and Now - Time <= Settings.RiderLook.Timeout then
		return RemoteDirection
	end

	return nil
end

local function GetBalanceOffset(Rig: Rig, DeltaTime: number): number
	local Samples: { HorseBalanceController.Sample } = {}
	for Index, Foot in Rig.Feet do
		Samples[Index] = {
			Rest = Foot.Rest.Position, Hit = Foot.GroundHit, Frame = Foot.GroundFrame,
			Clearance = Settings.HoofClearance * Rig.Scale,
		}
	end

	return HorseBalanceController.Update(Rig.Balance, Rig.Root.CFrame, Rig.Scale, DeltaTime, Samples)
end

local function GetBalanceWeight(Rig: Rig): number
	return math.clamp(-Rig.BalanceOffset / (Settings.Balance.HeightTolerance * Rig.Scale), 0, 1)
end

local function PoseBody(Rig: Rig, DeltaTime: number, Now: number, LookDirection: Vector3?)
	local Weight = math.clamp(Rig.Speed / 12, 0, 1) * (1 - Rig.Jump.Weight)
	local TrotPulse = math.sin(Rig.Phase * math.pi * 4)
	local RunPulse = math.sin(Rig.Phase * math.pi * 2 - 0.3)
	-- Anticipate the body filter so the visual rise peaks during gathered suspension.
	local BodyLag = math.atan(Rig.Frequency * math.pi * 2 / 12) / (math.pi * 2)
	local SuspensionPulse = math.cos((Rig.Phase - Running.SuspensionPhase + BodyLag) * math.pi * 2)
	RunPulse = Blend(RunPulse, SuspensionPulse, Rig.Sprint)
	local Pulse = Blend(TrotPulse, RunPulse, Rig.Gallop)
	local HeadPulse = Blend(math.sin(Rig.Phase * math.pi * 4 + 0.5), math.sin(Rig.Phase * math.pi * 2 + 0.5), Rig.Gallop)
	HeadPulse = Blend(HeadPulse, math.cos((Rig.Phase - Running.SuspensionPhase) * math.pi * 2), Rig.Gallop * Rig.Sprint)
	local Time = if Now > 0 then Now - Rig.Epoch else Rig.MotionTime
	local Breath = math.sin(Time * math.pi * 2 / Settings.Idle.BreathingPeriod)
	local Normal = Rig.Normal
	local Pitch = math.clamp(-math.atan2(Normal:Dot(Rig.Root.CFrame.LookVector), Normal.Y), -Settings.MaximumTilt, Settings.MaximumTilt)
	local Roll = math.clamp(-math.atan2(Normal:Dot(Rig.Root.CFrame.RightVector), Normal.Y), -Settings.MaximumTilt, Settings.MaximumTilt)
	if Rig.Model:GetAttribute("GroundClearance") then
		-- The physical root tilts the complete mount and its rider together.
		Pitch = 0
		Roll = 0
	end
	Pitch += Rig.Prediction.BodyPitch
	local Grounded = Rig.Quality == 1
	for _, Foot in Rig.Feet do
		Grounded = Grounded or Foot.Grounded
	end
	local Drop = if Grounded then -Rig.Motion.BodyDrop * (1 - Rig.IdleWeight) else 0
	local Breathing = (Breath - 0.5) * Settings.Idle.BreathingLift * Rig.IdleWeight
	local RunningLift = Running.BodyLift * Rig.Gallop * Rig.Sprint * Weight
	Rig.BalanceOffset = GetBalanceOffset(Rig, DeltaTime)
	local GaitOffset = Pulse * Rig.Motion.Bounce * Weight * Rig.Scale
	local TargetOffset = (Drop + Breathing + RunningLift) * Rig.Scale + GaitOffset + Rig.Prediction.BodyLift + Rig.BalanceOffset
	local BodyAlpha = 1 - math.exp(-12 * DeltaTime)
	-- The camera uses the same filtered gait motion without the terrain and breathing offsets.
	Rig.GaitBounce += (GaitOffset - Rig.GaitBounce) * BodyAlpha
	Rig.BodyOffset += (TargetOffset - Rig.BodyOffset) * BodyAlpha

	local Rest = Rig.Root.CFrame * Rig.BodyRest
	local BodyPitch = math.cos(Rig.Phase * math.pi * 2) * Rig.Motion.BodyPitch * Weight
	Rig.BodyPitch, Rig.BodyPitchVelocity = HorseSpringController.Step(Rig.BodyPitch, Rig.BodyPitchVelocity,
		BodyPitch, DeltaTime, Settings.Spine.Frequency, Settings.Spine.Damping)
	Rig.BodyMotion = CFrame.new(0, Rig.BodyOffset + Rig.Jump.Offset, 0)
		* CFrame.Angles(Pitch + Rig.BodyPitch + Rig.Jump.Pitch, 0,
			Roll + math.sin(Time * 0.7) * Settings.Idle.WeightShift * Rig.IdleWeight)
	local Desired = Rig.Root.CFrame * Rig.BodyMotion * Rig.BodyRest
	Rig.Body.Transform = Rig.BodyTransform * Rest:ToObjectSpace(Desired)

	local Idle = Breath * Settings.Idle.NeckPitch * Rig.IdleWeight
	if Rig.Neck then
		local Turn = Settings.NeckTurn
		local TargetYaw = math.clamp(Rig.Prediction.YawRate * Turn.LookAhead, -Turn.MaximumAngle, Turn.MaximumAngle)
		local TargetPitch = 0
		local Direction = GetRiderLook(Rig, Now, LookDirection)
		if Direction and Direction.Magnitude > 0.001 then
			local Look = Settings.RiderLook
			local Local = Rig.Root.CFrame:VectorToObjectSpace(Direction.Unit)
			local LookWeight = math.clamp(1 - Rig.Speed / Look.MaximumSpeed, 0, 1)
			local Yaw = math.clamp(math.atan2(-Local.X, -Local.Z), -Look.MaximumYaw, Look.MaximumYaw)
			TargetYaw = Blend(TargetYaw, Yaw, LookWeight)
			TargetPitch = math.clamp(math.asin(math.clamp(Local.Y, -1, 1)), -Look.MaximumPitch, Look.MaximumPitch) * LookWeight
		end
		Rig.NeckYaw += (TargetYaw - Rig.NeckYaw) * (1 - math.exp(-Turn.Response * DeltaTime))
		Rig.LookPitch += (TargetPitch - Rig.LookPitch) * (1 - math.exp(-Settings.RiderLook.Response * DeltaTime))
		Rig.NeckPitch, Rig.NeckPitchVelocity = HorseSpringController.Step(Rig.NeckPitch, Rig.NeckPitchVelocity,
			Idle + HeadPulse * Rig.Motion.NeckPitch * Weight, DeltaTime, Settings.HeadMotion.Frequency + 1.5, Settings.HeadMotion.Damping)
		Rig.Neck.Transform = Rig.Original[Rig.Neck] * CFrame.fromAxisAngle(Rig.NeckYawAxis, Rig.NeckYaw)
			* CFrame.fromAxisAngle(Rig.NeckAxis,
			Rig.NeckPitch
				+ Rig.Prediction.BodyPitch * 0.4 + Rig.LookPitch + Rig.Jump.NeckPitch)
	end
	HorseExpressionController.Update(Rig.Expression, Time, Rig.Phase, Weight, Rig.Gallop, Rig.Sprint, DeltaTime)
	HorseTailController.Update(Rig.TailMotion, Rig.Root.CFrame, Rig.Velocity, Rig.Prediction.YawRate,
		Rig.Phase, Time, DeltaTime)
end

local function ProbeGround(Rig: Rig, Rest: Vector3, Point: Vector3): RaycastResult?
	local Origin = Vector3.new(Point.X, math.max(Rest.Y, Point.Y) + Settings.ProbeHeight * Rig.Scale, Point.Z)
	local Bottom = math.min(Rest.Y, Point.Y) - Settings.ProbeDepth * Rig.Scale
	local Hit = workspace:Raycast(Origin, Vector3.new(0, Bottom - Origin.Y, 0), Rig.Params)
	if Hit and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y >= MinimumSupportNormal then
		return Hit
	end

	return nil
end

local function GetFootVelocity(Rig: Rig, Position: Vector3): Vector3
	local AngularVelocity = Vector3.yAxis * Rig.Prediction.YawRate

	return Rig.Velocity + AngularVelocity:Cross(Position - Rig.Root.Position)
end

local function BeginSwing(Rig: Rig, Foot: Foot, Goal: Vector3, Forced: boolean, Duration: number)
	if Foot.StartStep and not Forced then
		Duration = math.min(Duration, Settings.StartStepDuration)
		Foot.StartStep = false
	end
	Foot.SwingLocalStart = Rig.Root.CFrame:PointToObjectSpace(Foot.LastTarget)
	Foot.SwingStartVelocity = -Rig.Root.CFrame:VectorToObjectSpace(GetFootVelocity(Rig, Foot.LastTarget))
	Foot.SwingGoal = Goal
	Foot.SwingAlpha = 0
	Foot.SwingDuration = math.max(Duration, Settings.MinimumSwingDuration)
	Foot.JustStarted = true
	Foot.SwingReady = false
	Foot.InSwing = true
	Foot.ForcedSwing = Forced
	Foot.Support = nil
	Foot.SupportPoint = nil
end

local function GetSwingPosition(Rig: Rig, Foot: Foot): Vector3
	local Alpha = Foot.SwingAlpha
	local Square, Cube = Alpha * Alpha, Alpha * Alpha * Alpha
	local Goal = Rig.Root.CFrame:PointToObjectSpace(Foot.SwingGoal)
	local EndVelocity = -Rig.Root.CFrame:VectorToObjectSpace(GetFootVelocity(Rig, Foot.SwingGoal))
	local StartTangent = Foot.SwingStartVelocity * Foot.SwingDuration
	local EndTangent = EndVelocity * Foot.SwingDuration
	if Foot.Front then
		-- High travel speeds must not pull the recovering leg beyond its shoulder's safe range.
		local Limit = math.max(math.abs(Goal.Z - Foot.SwingLocalStart.Z), Rig.Scale) * Settings.FrontLeg.SwingTangentRatio
		StartTangent = Vector3.new(StartTangent.X, StartTangent.Y, math.clamp(StartTangent.Z, -Limit, Limit))
		EndTangent = Vector3.new(EndTangent.X, EndTangent.Y, math.clamp(EndTangent.Z, -Limit, Limit))
	end
	-- Interpolate the recovery arc with bounded tangents in the moving body's frame.
	local Position = Foot.SwingLocalStart * (2 * Cube - 3 * Square + 1)
		+ StartTangent * (Cube - 2 * Square + Alpha)
		+ Goal * (-2 * Cube + 3 * Square)
		+ EndTangent * (Cube - Square)
	if not Rig.Resting then
		-- Extend the airborne stride independently of cadence, returning to the support target at touchdown.
		local Reach = if Alpha < 0.65 then Ease(Alpha / 0.65) else Ease((1 - Alpha) / 0.35)
		if Foot.Front then
			-- Gather under the chest first, then reach forward with the carpus opening.
			local Extension = if Alpha < Running.FrontExtensionPeak
				then Ease((Alpha - Running.FrontExtensionStart) / (Running.FrontExtensionPeak - Running.FrontExtensionStart))
				else Ease((1 - Alpha) / (1 - Running.FrontExtensionPeak))
			Reach = Blend(Reach, Extension, Rig.Sprint)
			-- Carry the foreleg farther behind the chest after push-off, then release into forward recovery.
			local Retraction = if Alpha < Running.FrontRetractionPeak
				then Ease(Alpha / Running.FrontRetractionPeak)
				else Ease((Running.FrontRetractionEnd - Alpha) / (Running.FrontRetractionEnd - Running.FrontRetractionPeak))
			Position += Vector3.zAxis * Retraction * Running.FrontRetractionReach * Rig.Sprint * Rig.Scale
		end
		local Distance = if Foot.Front then Blend(Settings.FrontLeg.SwingReach, Running.FrontSwingReach, Rig.Sprint)
			else Running.BackSwingReach * Rig.Sprint
		-- The stride reaches toward the direction of travel, behind the body while backing up.
		Position -= Vector3.zAxis * Reach * Distance * Rig.Scale * Rig.Direction
	end
	-- Preserve the contact endpoints on slopes; only constrain overshoot between them.
	local ForwardLimit = if Foot.Front then Settings.FrontLeg.MaximumForwardReach else Settings.MaximumForwardReach
	local Forward = math.max(Blend(ForwardLimit, Running.MaximumForwardReach, Rig.Sprint) * Rig.Scale,
		Foot.Rest.Position.Z - Foot.SwingLocalStart.Z, Foot.Rest.Position.Z - Goal.Z)
	local Backward = math.max(Blend(Settings.MaximumBackwardReach, Running.MaximumBackwardReach, Rig.Sprint) * Rig.Scale,
		Foot.SwingLocalStart.Z - Foot.Rest.Position.Z, Goal.Z - Foot.Rest.Position.Z)
	local Side = 0.35 * Rig.Scale
	Position = Vector3.new(math.clamp(Position.X,
		math.min(Foot.Rest.Position.X - Side, Foot.SwingLocalStart.X, Goal.X),
		math.max(Foot.Rest.Position.X + Side, Foot.SwingLocalStart.X, Goal.X)), Position.Y,
		math.clamp(Position.Z, Foot.Rest.Position.Z - Forward, Foot.Rest.Position.Z + Backward))
	local Canter = if Foot.Front and not Rig.Resting then Rig.Gallop * (1 - Rig.Sprint) else 0
	local Peak = Blend(if Rig.Resting then 0.5 else Rig.Motion.SwingPeak, Settings.Gallop.FrontSwingPeak, Canter)
	-- Lift early for clearance, then extend and settle with zero endpoint acceleration.
	local Lift = if Alpha < Peak then Ease(Alpha / Peak) else Ease((1 - Alpha) / (1 - Peak))
	if Foot.Front and not Rig.Resting then
		local ExtensionLift = Ease(Alpha / Peak) * (if Alpha < Running.FrontExtensionPeak then 1
			else Ease((1 - Alpha) / (1 - Running.FrontExtensionPeak))) * Running.FrontExtensionLift
		Lift = Blend(Lift, math.max(Lift, ExtensionLift), Rig.Sprint)
	end
	local Height = if Rig.Resting and Foot.ForcedSwing then Settings.Idle.StepHeight
		else Rig.Motion.StepHeight
	-- Keep the forehoof raised while it passes forward in the collected gallop.
	Height = Blend(Height, Settings.Gallop.FrontStepHeight, Canter)
	local LiftMultiplier = if Foot.Front and not Rig.Resting then Blend(1, Settings.FrontLeg.RunningLiftMultiplier, Rig.Sprint) else 1

	return Rig.Root.CFrame:PointToWorldSpace(Position)
		+ Rig.Root.CFrame.UpVector * Lift * math.min(Height * LiftMultiplier * Rig.Scale
			+ Foot.Prediction.ExtraLift, Settings.Prediction.MaximumLift * Rig.Scale)
end

local function CanSettleFoot(Rig: Rig, Foot: Foot): boolean
	for _, Other in Rig.Feet do
		if Other ~= Foot and Other.InSwing and Other.Phase ~= Foot.Phase then
			return false
		end
	end

	return true
end

local function AdvanceSwing(Foot: Foot, DeltaTime: number)
	if Foot.JustStarted then
		Foot.JustStarted = false
	else
		Foot.SwingAlpha = math.min(1, Foot.SwingAlpha + DeltaTime / Foot.SwingDuration)
	end
end

local function GetUnsupportedPosition(Rig: Rig, Foot: Foot, Rest: Vector3, Landing: Vector3,
	DeltaTime: number, Frequency: number, Stance: number, Reach: number, WantsSwing: boolean): Vector3
	local RaisedLanding = Landing + Rig.Root.CFrame.UpVector * Rig.Scale * 0.6
	if WantsSwing and Foot.SwingReady and not Foot.InSwing then
		BeginSwing(Rig, Foot, RaisedLanding, false, (1 - Foot.Cycle) / Frequency)
	end

	if Foot.InSwing then
		Foot.SwingGoal = RaisedLanding
		AdvanceSwing(Foot, DeltaTime)
		local Position = GetSwingPosition(Rig, Foot)
		if Foot.SwingAlpha >= 1 then
			Foot.InSwing = false
			Foot.ForcedSwing = false
		end

		return Position
	end

	local Travel = if Rig.Resting then 0 else Reach * (1 - 2 * math.clamp(Foot.Cycle / Stance, 0, 1))

	return Rest + Rig.Root.CFrame.LookVector * Travel + Rig.Root.CFrame.UpVector * Rig.Scale * 0.6
end

local function UpdateFoot(Rig: Rig, Foot: Foot, DeltaTime: number, Frequency: number, Stance: number, Probe: boolean, Predict: boolean)
	local Rest = Rig.Root.CFrame:PointToWorldSpace(Foot.Rest.Position)
	local Moving = Rig.Speed > Settings.MoveThreshold and not Rig.Resting
	local Phase = Foot.Cycle
	local WantsSwing = Moving and Phase >= Stance
	if not WantsSwing and not Foot.InSwing then
		Foot.SwingReady = true
	end
	local Plant = GetPlant(Foot)
	-- The outside legs travel farther around a turn than the inside legs.
	local ForwardSpeed = GetFootVelocity(Rig, Rest):Dot(Rig.Root.CFrame.LookVector)
	local PlantReach = if Foot.Front then Blend(Settings.MaximumForwardReach, Settings.FrontLeg.PlantReach, Rig.Gallop)
		else Settings.MaximumForwardReach
	local Reach = math.clamp(ForwardSpeed * Stance * 0.5 / Frequency,
		-Settings.MaximumBackwardReach * Rig.Scale, PlantReach * Rig.Scale)
	local Landing = Rest + Rig.Root.CFrame.LookVector * (if Moving then Reach else 0)
	if Foot.InSwing then
		Foot.SwingGoal = Landing
	end
	local Point = if Foot.InSwing then Foot.SwingGoal else Plant or Rest
	if Probe then
		Foot.GroundHit = ProbeGround(Rig, Rest, Point)
		local Hit = Foot.GroundHit
		Foot.GroundFrame = if Hit and Hit.Instance:IsA("BasePart") and not Hit.Instance:IsA("Terrain") then Hit.Instance.CFrame else nil
	end
	local Hit = Foot.GroundHit
	if Hit and not Hit.Instance:IsDescendantOf(workspace) then
		Hit = nil
		Foot.GroundHit = nil
	end
	Foot.Grounded = Hit ~= nil
	local Position: Vector3
	if not Hit then
		Foot.Prediction.Hit = nil
		Foot.Prediction.HeightOffset = 0
		Foot.Plant = nil
		Foot.Support = nil
		Foot.SupportPoint = nil
		Foot.Normal = Rig.Root.CFrame.UpVector
		-- Missing a ground sample releases contact, but never cancels the leg's recovery arc.
		Position = GetUnsupportedPosition(Rig, Foot, Rest, Landing, DeltaTime, Frequency, Stance, Reach, WantsSwing)
	else
		local Normal = Hit.Normal
		local GroundPoint = Hit.Position
		if Rig.Smooth then
			if Foot.GroundFrame and Hit.Instance:IsA("BasePart") then
				local Change = Hit.Instance.CFrame * Foot.GroundFrame:Inverse()
				GroundPoint = Change:PointToWorldSpace(GroundPoint)
				Normal = Change:VectorToWorldSpace(Normal)
			end
			-- Reuse the sampled plane between probes; do not hold the animated foot at 30 Hz.
			local Offset = Point - GroundPoint
			local Height = GroundPoint.Y - (Offset.X * Normal.X + Offset.Z * Normal.Z) / math.max(Normal.Y, MinimumSupportNormal)
			GroundPoint = Vector3.new(Point.X, Height, Point.Z)
		end
		Foot.Normal = Normal
		local Ground = GroundPoint + Normal * Settings.HoofClearance * Rig.Scale
		if Predict and Moving then
			local Horizon = if Foot.InSwing then (1 - Foot.SwingAlpha) * Foot.SwingDuration
				else math.max(Settings.MinimumSwingDuration, (1 - Phase) / Frequency)
			HorseTerrainPredictionController.Sample(Rig.Prediction, Foot.Prediction, Rig.Root.CFrame,
				Rig.Root.CFrame:PointToObjectSpace(Landing), Horizon, GroundPoint.Y, Rig.Scale, Rig.Params)
		elseif not Moving or not Settings.Prediction.Enabled then
			Foot.Prediction.Hit = nil
		end
		if not Plant and not Foot.InSwing then
			PlantFoot(Foot, Ground, Hit.Instance)
			Plant = Ground
		end

		if Moving and Foot.Front and Plant and not Foot.InSwing then
			-- Release contact before the fixed shoulder would pull the planted hoof beyond reach.
			local Shoulder = Foot.Joints[Foot.SolveRoot].Bone.TransformedWorldCFrame.Position
			local NextShoulder = Shoulder + GetFootVelocity(Rig, Shoulder) * DeltaTime
			WantsSwing = WantsSwing or ((Plant - Shoulder):Dot(Rig.Root.CFrame.LookVector) < 0
				and (Plant - NextShoulder).Magnitude > Foot.MaximumReach)
		end

		if WantsSwing and Foot.SwingReady and not Foot.InSwing then
			BeginSwing(Rig, Foot, Landing, false, (1 - Phase) / Frequency)
		elseif (not Moving and Foot.InSwing and not Foot.ForcedSwing) or (Rig.Resting and Plant and not Foot.InSwing
			and ((Plant - Rest) * Vector3.new(1, 0, 1)).Magnitude > Settings.Idle.FootTolerance * Rig.Scale
			and CanSettleFoot(Rig, Foot)) then
			-- Recenter the diagonal pairs with small steps, instead of freezing the last stride.
			BeginSwing(Rig, Foot, Rest, true, Settings.Idle.FootDuration)
		-- Moving feet recover on the gait's timing; lateral drift in a turn must not insert extra steps.
		elseif not Moving and Plant and not Foot.InSwing and (
			((Plant - Rest) * Vector3.new(1, 0, 1)).Magnitude > math.min(
				Blend(Settings.PlantDistance, Running.PlantDistance, Rig.Gallop) * 1.15, Settings.MaximumBackwardReach) * Rig.Scale
			or math.abs((Plant - Rest):Dot(Rig.Root.CFrame.RightVector)) > 0.35 * Rig.Scale
		) then
			BeginSwing(Rig, Foot, Landing, true, Settings.SettleDuration)
		end

		if Foot.InSwing then
			-- Finish the current arc even while the gait's contact timing is blending.
			AdvanceSwing(Foot, DeltaTime)
			local LandingY = Ground.Y
			if Rig.Smooth then
				local Offset = Foot.SwingGoal - GroundPoint
				local NormalY = math.max(Normal.Y, MinimumSupportNormal)
				LandingY = GroundPoint.Y - (Offset.X * Normal.X + Offset.Z * Normal.Z) / NormalY
					+ Settings.HoofClearance * Rig.Scale / NormalY
			end
			LandingY = HorseTerrainPredictionController.Adapt(Rig.Prediction, Foot.Prediction, LandingY,
				(1 - Foot.SwingAlpha) * Foot.SwingDuration, Rig.Scale, DeltaTime)
			local _, FutureNormal = HorseTerrainPredictionController.Resolve(Rig.Prediction, Foot.Prediction)
			if FutureNormal then
				local Weight = math.sin(Foot.SwingAlpha * math.pi) ^ 2 * 0.5
				Foot.Normal = Normal:Lerp(FutureNormal, Weight).Unit
			end
			Foot.SwingGoal = Vector3.new(Foot.SwingGoal.X, LandingY, Foot.SwingGoal.Z)
			Position = GetSwingPosition(Rig, Foot)
			if Foot.SwingAlpha >= 1 then
				PlantFoot(Foot, Foot.SwingGoal, Hit.Instance)
			end
		else
			Position = Plant or Ground
		end
	end

	Foot.LastTarget = Position
	Foot.Target.WorldCFrame = CFrame.new(Position) * Rig.Root.CFrame.Rotation * Foot.Rest.Rotation
end

local function PoseJumpFoot(Rig: Rig, Foot: Foot, Displacement: Vector3, DeltaTime: number)
	local Previous = Rig.Root.CFrame:PointToObjectSpace(Foot.LastTarget + Displacement)
	local Goal = HorseJumpPoseController.GetFootPosition(Rig.Jump, Foot.Rest.Position, Foot.Front, Rig.Scale)
	local Position = Rig.Root.CFrame * Previous:Lerp(Goal, 1 - math.exp(-Settings.Jump.FootResponse * DeltaTime))

	Foot.Plant = nil
	Foot.Support = nil
	Foot.SupportPoint = nil
	Foot.GroundHit = nil
	Foot.Grounded = false
	Foot.InSwing = false
	Foot.ForcedSwing = false
	Foot.Normal = Rig.Root.CFrame.UpVector
	Foot.LastTarget = Position
	Foot.Target.WorldCFrame = CFrame.new(Position) * Rig.Root.CFrame.Rotation * Foot.Rest.Rotation
end

-- Each hoof steps down from its place in the air: the forelegs touch first, then the hind legs.
local function LandFeet(Rig: Rig, Displacement: Vector3)
	for _, Foot in Rig.Feet do
		Foot.LastTarget += Displacement
		BeginSwing(Rig, Foot, Rig.Root.CFrame:PointToWorldSpace(Foot.Rest.Position), true,
			if Foot.Front then Settings.Jump.FrontStepDuration else Settings.Jump.BackStepDuration)
	end
end

-- Lays the jump clips over the body. The legs are solved from the resulting pose.
local function BlendJumpBody(Rig: Rig)
	if HorseJumpClipController.BlendBody(Rig.JumpClips) then
		Rig.BodyMotion = Rig.Root.CFrame:ToObjectSpace(GetBoneFrame(Rig.Body, {})) * Rig.BodyRest:Inverse()
	end
end

local function BlendJumpLegs(Rig: Rig)
	if not HorseJumpClipController.BlendLegs(Rig.JumpClips) or not Rig.Airborne then
		return
	end

	-- The landing steps start from where the clip left the hooves.
	for _, Foot in Rig.Feet do
		Foot.LastTarget = Foot.Hoof.TransformedWorldCFrame.Position
	end
end

local function GetContactStance(Rig: Rig, Frequency: number): number
	local Travel = math.min(Rig.Motion.PlantDistance * 2, Settings.MaximumForwardReach + Settings.MaximumBackwardReach)

	return math.min(Rig.Motion.Stance, Travel * Rig.Scale * Frequency / math.max(Rig.Speed, 1))
end

local function GetFrontFlexion(Rig: Rig, Foot: Foot): number
	if Rig.Airborne then
		return HorseJumpPoseController.GetFrontFold(Rig.Jump)
	end
	if Rig.Resting then
		return 0
	end
	local Alpha = Foot.SwingAlpha
	if not Foot.SolverEnabled then
		local Stance = GetContactStance(Rig, Rig.Frequency)
		Alpha = math.clamp((Foot.Cycle - Stance) / (1 - Stance), 0, 1)
	elseif not Foot.InSwing then
		return if Foot.Grounded then 0 else 0.5
	end
	local FoldEnd = Blend(Settings.FrontLeg.FoldEnd, Settings.FrontLeg.RunningFoldEnd, Rig.Sprint)
	local ExtendStart = Blend(Settings.FrontLeg.ExtendStart, Settings.FrontLeg.RunningExtendStart, Rig.Sprint)
	local ExtendEnd = Blend(Settings.FrontLeg.ExtendEnd, Settings.FrontLeg.RunningExtendEnd, Rig.Sprint)
	local Fold = math.clamp(Alpha / FoldEnd, 0, 1)
	local Extend = math.clamp((Alpha - ExtendStart) / (ExtendEnd - ExtendStart), 0, 1)
	Fold = Fold * Fold * (3 - 2 * Fold)
	Extend = Extend * Extend * (3 - 2 * Extend)

	return Fold * (1 - Extend)
end

local function GetFrontSwingBend(Rig: Rig): number
	local Bend = Blend(Settings.FrontLeg.SwingBend, Settings.FrontLeg.RunningSwingBend, Rig.Sprint)

	return Blend(Bend, Settings.Gallop.FrontSwingBend, Rig.Gallop * (1 - Rig.Sprint))
end

local function GetShoulderSeeds(Rig: Rig, Foot: Foot, DeltaTime: number): (number, number)
	local RootJoint = Foot.Joints[Foot.SolveRoot]
	local Parent = RootJoint.Bone.Parent :: Bone
	local Frame = Parent.TransformedWorldCFrame * RootJoint.Bone.CFrame * RootJoint.Rest
	local Down = Frame:VectorToWorldSpace(Foot.DownAxis).Unit
	local Hinge = Frame:VectorToWorldSpace(RootJoint.Axis).Unit
	local Forward = Hinge:Cross(Down).Unit
	local NextTravel = if Foot.InSwing then Vector3.zero else GetFootVelocity(Rig, Foot.LastTarget) * DeltaTime
	local Offset = Foot.LastTarget - Frame.Position - NextTravel
	local Y, Z = Offset:Dot(Down), Offset:Dot(Forward)
	local Upper, Lower = Foot.UpperLength, Foot.LowerLength
	local Distance = math.clamp(math.sqrt(Y * Y + Z * Z), math.abs(Upper - Lower) + 0.001, Upper + Lower - 0.001)
	local Fold = math.acos(math.clamp((Distance * Distance - Upper * Upper - Lower * Lower) / (2 * Upper * Lower), -1, 1))
	local Shoulder = math.atan2(Z, Y) + math.atan2(Lower * math.sin(Fold), Upper + Lower * math.cos(Fold))
	local Angle = math.clamp(Shoulder - Foot.UpperRestAngle, RootJoint.Minimum, RootJoint.Maximum)
	local UpperAngle = Foot.UpperRestAngle + Angle
	-- Aim the lower chain from the constrained upper arm, rather than seeding an unreachable chest pose.
	local LowerAngle = math.atan2(Z - Upper * math.sin(UpperAngle), Y - Upper * math.cos(UpperAngle))

	return Angle, (LowerAngle - UpperAngle - Foot.ElbowRestAngle + math.pi) % (math.pi * 2) - math.pi
end

local function GetTerrainBend(Rig: Rig, Foot: Foot): number
	if not Foot.Grounded or Rig.BalanceOffset >= 0 then
		return 0
	end

	local Rest = (Rig.Root.CFrame * Rig.BodyMotion):PointToWorldSpace(Foot.Rest.Position)
	local Contact = if Foot.InSwing then Foot.SwingGoal else Foot.LastTarget
	local Raised = (Contact - Rest):Dot(Rig.Root.CFrame.UpVector) - Settings.Balance.HeightTolerance * Rig.Scale
	local Compression = math.clamp(Raised / Foot.MaximumReach, 0, 1)

	return math.min(Settings.Balance.MaximumLegBend, 2 * math.acos(1 - Compression)) * GetBalanceWeight(Rig)
end

local function SeedLeg(Rig: Rig, Foot: Foot, DeltaTime: number)
	local Phase = Foot.Cycle
	local Weight = math.clamp(Rig.Speed / 10, 0, 1)
	local Swing = if Foot.InSwing then math.sin(Foot.SwingAlpha * math.pi) else 0
	local Hip = math.cos(Phase * math.pi * 2) * Blend(0.36, 0.52, Rig.Gallop) * Weight
	if Foot.SolverEnabled then
		local Rest = Rig.Root.CFrame:PointToWorldSpace(Foot.Rest.Position)
		local Forward = (Foot.LastTarget - Rest):Dot(Rig.Root.CFrame.LookVector)
		Hip = math.atan2(Forward, 6 * Rig.Scale)
	else
		Swing = math.max(0, -math.sin(Phase * math.pi * 2)) * Weight
	end
	Swing *= Blend(1, 1.2, Rig.Gallop)
	local FrontFlexion = if Foot.Front then GetFrontFlexion(Rig, Foot) else 0
	local TerrainBend = if Foot.Front then GetTerrainBend(Rig, Foot) * (1 - FrontFlexion) else 0
	local SupportWeight, ShoulderSeed, ElbowSeed = 0, Hip, FrontFlexion * 0.12
	if Foot.Front and Foot.Grounded then
		SupportWeight = (1 - FrontFlexion) * (1 - Rig.IdleWeight)
		local Shoulder, Elbow = GetShoulderSeeds(Rig, Foot, DeltaTime)
		ShoulderSeed = Blend(Hip, Shoulder, SupportWeight)
		ElbowSeed = Blend(ElbowSeed, Elbow, SupportWeight)
	end

	for Index, Joint in Foot.Joints do
		if Index < Foot.SolveRoot then
			-- Solve from a stable chest frame; apply the shoulder's skin motion after the leg is solved.
			Joint.Angle = 0
			Joint.Bone.Transform = Joint.Rest
			continue
		end
		local Seed = 0
		if Index == Foot.SolveRoot then
			Seed = if Foot.Front then ShoulderSeed else Hip
		elseif Foot.Front and Index == 3 then
			Seed = ElbowSeed
		elseif Foot.Front and Index == 4 then
			Seed = -GetFrontSwingBend(Rig) * FrontFlexion
		elseif not Foot.Front and Index == 2 then
			Seed = -0.08 - Swing * 0.6
		elseif not Foot.Front and Index == 3 then
			Seed = 0.1 + Swing * 0.8
		end

		-- Keep the last solved bend instead of choosing a new knee pose every frame.
		Seed *= 1 - Rig.IdleWeight
		if Foot.Front and Index == 4 then
			-- Terrain flexion also applies while standing, independently for each foreleg.
			Seed -= TerrainBend
		end
		local Response = Blend(Settings.PoseSeedResponse, Settings.Idle.PoseResponse, Rig.IdleWeight)
		if Foot.Front then
			Response = math.max(Response, Settings.FrontLeg.Response)
			if SupportWeight > 0 and (Index == 2 or Index == 3) then
				Response = math.max(Response, Settings.FrontLeg.Response * 2)
			end
		end
		local Angle = if Foot.SolverEnabled and Foot.Seeded and Index ~= 1
			then Joint.Angle + (Seed - Joint.Angle) * (1 - math.exp(-Response * DeltaTime)) else Seed
		Joint.Angle = math.clamp(Angle, Joint.Minimum, Joint.Maximum)
	end
	Foot.Seeded = true
end

local function SolveLeg(Rig: Rig, Foot: Foot, Cache: { [Instance]: CFrame }, DeltaTime: number)
	if Foot.Front then
		Foot.Joints[1].Bone.Transform = Foot.Joints[1].Rest
	end

	local FrontFlexion = if Foot.Front then GetFrontFlexion(Rig, Foot) else 0
	local SupportBend = Settings.FrontLeg.SupportBend
	local TerrainBend = if Foot.Front then GetTerrainBend(Rig, Foot) * (1 - FrontFlexion) else 0
	if Foot.Front and Foot.Grounded then
		local Frame = Rig.Root.CFrame * CFrame.new():Lerp(Rig.BodyMotion, GetBalanceWeight(Rig))
		local Rest = Frame:PointToWorldSpace(Foot.Rest.Position)
		local Contact = if Foot.InSwing then Foot.SwingGoal else Foot.LastTarget
		local Raised = (Contact - Rest):Dot(Rig.Root.CFrame.UpVector) / Rig.Scale
		SupportBend += Settings.FrontLeg.TerrainBend * math.clamp((Raised - 0.2) / Settings.Prediction.MaximumFootRaise, 0, 1)
		SupportBend = math.max(SupportBend, math.min(Settings.Balance.MaximumLegBend, GetTerrainBend(Rig, Foot) * 1.5))
	end
	for Index, Joint in Foot.Joints do
		Joint.FrameAngle = Joint.Angle
		local Speed = if Index == 1 then Settings.MaximumHipSpeed
			else Blend(Settings.MaximumJointSpeed, Running.MaximumJointSpeed, Rig.Sprint)
		Joint.AngleStep = if Foot.Seeded then Speed * DeltaTime else math.huge
	end
	SeedLeg(Rig, Foot, DeltaTime)
	for _, Joint in Foot.Joints do
		Joint.Angle = math.clamp(Joint.Angle, Joint.FrameAngle - Joint.AngleStep, Joint.FrameAngle + Joint.AngleStep)
	end
	local RootJoint = Foot.Joints[Foot.SolveRoot]
	local Parent = RootJoint.Bone.Parent :: Bone
	local ParentFrame = GetBoneFrame(Parent, Cache)
	local Hinge = ParentFrame:VectorToWorldSpace(Foot.ParentAxis).Unit
	local Up = Rig.Root.CFrame.UpVector
	Up = (Up - Hinge * Up:Dot(Hinge)).Unit
	local Back = Hinge:Cross(Up).Unit
	local Frame = ParentFrame
	local Origin = (Frame * RootJoint.Bone.CFrame).Position

	for Index = Foot.SolveRoot, #Foot.Joints do
		local Joint = Foot.Joints[Index]
		Frame *= Joint.Bone.CFrame * Joint.Rest * CFrame.fromAxisAngle(Joint.Axis, Joint.Angle)
		local Offset = Frame.Position - Origin
		Joint.Point = Vector2.new(Offset:Dot(Up), Offset:Dot(Back))
	end

	if Foot.SolverEnabled then
		local Offset = Foot.LastTarget - Origin
		local Target = Vector2.new(Offset:Dot(Up), Offset:Dot(Back))
		if Target.Magnitude > Foot.MaximumReach then
			Target = Target.Unit * Foot.MaximumReach
		end
		local Last = #Foot.Joints
		local SolveCount = if Foot.Front then 4 else 3
		local HipSeed = RootJoint.Angle
		local Iterations = if Foot.Grounded and not Foot.InSwing
			then math.round(Blend(Settings.IKIterations, Running.IKIterations, Rig.Gallop)) else Settings.IKIterations
		for _ = 1, Iterations do
			if (Foot.Joints[Last].Point - Target).Magnitude < (if Rig.IdleWeight > 0.9 then 0.008 else 0.04) then
				break
			end
			for Index = SolveCount, Foot.SolveRoot, -1 do
				local Joint = Foot.Joints[Index]
				local ToTip = Foot.Joints[Last].Point - Joint.Point
				local ToGoal = Target - Joint.Point
				local Delta = math.atan2(ToTip.X * ToGoal.Y - ToTip.Y * ToGoal.X, ToTip:Dot(ToGoal))
				local Minimum = math.max(Joint.Minimum, Joint.FrameAngle - Joint.AngleStep)
				local Maximum = math.min(Joint.Maximum, Joint.FrameAngle + Joint.AngleStep)
				if Index == Foot.SolveRoot and not Foot.Front then
					Minimum = math.max(Minimum, HipSeed - 0.2)
					Maximum = math.min(Maximum, HipSeed + 0.2)
				elseif Foot.Front and Index == 4 then
					local SwingBend = GetFrontSwingBend(Rig)
					local TerrainAllowance = math.max(0, SupportBend - Settings.FrontLeg.SupportBend)
					local Bend = Blend(SupportBend, math.min(-Joint.Minimum, SwingBend + TerrainAllowance), FrontFlexion)
					-- Release the carpus before touchdown without exceeding this frame's angular speed.
					Minimum = math.max(Minimum, math.min(-Bend, Joint.FrameAngle + Joint.AngleStep))
					Maximum = math.min(Maximum, math.max(-SwingBend * FrontFlexion
						+ SupportBend, Joint.FrameAngle - Joint.AngleStep))
					if TerrainBend > 0 then
						Maximum = math.min(Maximum, math.max(-TerrainBend, Joint.FrameAngle - Joint.AngleStep))
					end
				end
				local Angle = math.clamp(Joint.Angle + Delta, Minimum, Maximum)
				Delta = Angle - Joint.Angle
				Joint.Angle = Angle
				local Cosine, Sine = math.cos(Delta), math.sin(Delta)
				for Child = Index + 1, Last do
					local Point = Foot.Joints[Child].Point - Joint.Point
					Foot.Joints[Child].Point = Joint.Point + Vector2.new(Point.X * Cosine - Point.Y * Sine, Point.X * Sine + Point.Y * Cosine)
				end
			end
		end
	end

	-- Compensate the toe pitch at its own hinge, without twisting the leg.
	local Total = 0
	for Index = 1, #Foot.Joints - 1 do
		Total += Foot.Joints[Index].Angle
	end
	local Pitch = -math.atan2(Foot.Normal:Dot(Rig.Root.CFrame.LookVector), Foot.Normal:Dot(Rig.Root.CFrame.UpVector))
	local Toe = Foot.Joints[#Foot.Joints]
	Toe.Angle = math.clamp(Pitch - Total,
		math.max(-Settings.HoofPitchLimit, Toe.FrameAngle - Toe.AngleStep),
		math.min(Settings.HoofPitchLimit, Toe.FrameAngle + Toe.AngleStep))
	for _, Joint in Foot.Joints do
		Joint.Bone.Transform = Joint.Rest * CFrame.fromAxisAngle(Joint.Axis, Joint.Angle)
	end
end

local function PoseShoulder(Rig: Rig, Foot: Foot, DeltaTime: number)
	if not Foot.Front then
		return
	end
	local Shoulder, Upper = Foot.Joints[1], Foot.Joints[2]
	local Rest = (Rig.Root.CFrame * Rig.BodyMotion):PointToWorldSpace(Foot.Rest.Position)
	local Forward = (Foot.Hoof.TransformedWorldCFrame.Position - Rest):Dot(Rig.Root.CFrame.LookVector)
	local Target = math.clamp(math.atan2(Forward, Foot.MaximumReach) * Settings.FrontLeg.ShoulderFollow,
		-Settings.FrontLeg.ShoulderMaximumAngle, Settings.FrontLeg.ShoulderMaximumAngle) * (1 - Rig.IdleWeight)
	Foot.ShoulderAngle += (Target - Foot.ShoulderAngle) * (1 - math.exp(-Settings.FrontLeg.ShoulderResponse * DeltaTime))
	local Motion = CFrame.fromAxisAngle(Shoulder.Axis, Foot.ShoulderAngle)
	Shoulder.Bone.Transform = Shoulder.Rest * Motion

	-- Deform the shoulder muscle while preserving the solved upper-arm position and orientation.
	local Bind = Upper.Bone.CFrame
	Upper.Bone.Transform = Bind:Inverse() * Motion:Inverse() * Bind * Upper.Bone.Transform
end

local function StartWalking(Rig: Rig)
	for _, Foot in Rig.Feet do
		if Foot.InSwing then
			return
		end
	end

	-- Begin with one diagonal pair recovering, independent of the gait phase retained before stopping.
	Rig.Phase = Settings.StanceFraction
	for _, Foot in Rig.Feet do
		Foot.Cycle = (Rig.Phase + Foot.Phase) % 1
		Foot.SwingReady = true
		Foot.StartStep = true
	end
end

function HorseRigController.Update(Rig: Rig, DeltaTime: number, Now: number, Quality: number, Smooth: boolean?, LookDirection: Vector3?)
	HorseRigController.SetQuality(Rig, Quality)
	local SmoothRider = Smooth == true
	if Rig.Smooth ~= SmoothRider then
		Rig.LastFrame = Rig.Root.CFrame
		Rig.Smooth = SmoothRider
	end
	if Quality == 0 then
		return
	end
	Rig.MotionTime += DeltaTime

	local Frame = Rig.Root.CFrame
	local Displacement = Frame.Position - Rig.LastFrame.Position
	Rig.LastFrame = Frame
	if Displacement.Magnitude > 12 * Rig.Scale or DeltaTime > 0.3 then
		ClearContacts(Rig)
		Displacement = Vector3.zero
	end

	local Measured = Displacement / math.max(DeltaTime, 0.001)
	if Measured.Magnitude > 90 * Rig.Scale then
		Measured = Measured.Unit * 90 * Rig.Scale
	end
	local Response = 1 - math.exp(-10 * DeltaTime)
	Rig.Velocity = Rig.Velocity:Lerp(Measured, Response)
	local HorizontalSpeed = (Measured * Vector3.new(1, 0, 1)).Magnitude
	Rig.Speed += (HorizontalSpeed - Rig.Speed) * Response
	-- Keep the last travel direction while nearly stopped, so the stride does not flicker.
	local ForwardSpeed = Measured:Dot(Frame.LookVector)
	if math.abs(ForwardSpeed) > Settings.MoveThreshold then
		Rig.Direction = if ForwardSpeed < 0 then -1 else 1
	end
	local WasResting = Rig.Resting
	Rig.Resting = HorizontalSpeed < Settings.MoveThreshold and Rig.Speed < Settings.Idle.BlendSpeed
	if WasResting and not Rig.Resting then
		StartWalking(Rig)
	end
	local Idle = 1 - math.clamp(Rig.Speed / Settings.Idle.BlendSpeed, 0, 1)
	if Rig.Resting then
		Idle = 1
	end
	Rig.IdleWeight += (Idle - Rig.IdleWeight) * (1 - math.exp(-Settings.Idle.Response * DeltaTime))
	HorseTerrainPredictionController.UpdateMotion(Rig.Prediction, Frame, Rig.Velocity,
		if Rig.Root.Anchored then nil else Rig.Root.AssemblyAngularVelocity.Y, DeltaTime)
	local Tier = Rig.Model:GetAttribute("HorseTier")
	HorseMotionController.Update(Rig.Motion, Rig.Speed, Rig.Scale, if typeof(Tier) == "number" then Tier else nil, DeltaTime)
	Rig.Gallop, Rig.Sprint = Rig.Motion.Gallop, Rig.Motion.Sprint
	local Galloping = Rig.Gallop >= GALLOP_EFFECT_WEIGHT
	local Locomotion: HorseClipController.Locomotion? = nil
	if Quality == 1 and not Rig.Resting then
		Locomotion = if Galloping then "Run" else "Walk"
	end
	local PreviousClip = Rig.Clips.Active
	local UsingClip = HorseClipController.Update(Rig.Clips, Rig.Root, Rig.Params, Now, Locomotion, Rig.Resting,
		Rig.Speed * Rig.Direction, Rig.Scale)
	local ClipChanged = PreviousClip ~= Rig.Clips.Active
	if UsingClip ~= Rig.UsingClip then
		Rig.UsingClip = UsingClip
		Rig.GaitBounce = 0
		RestoreClipPose(Rig)
		ClearContacts(Rig)
		if not UsingClip and not Rig.Resting then
			StartWalking(Rig)
		end
	end

	local Frequency = Rig.Motion.Frequency
	Rig.Frequency = Frequency
	if Rig.Speed > Settings.MoveThreshold then
		Rig.Phase = (Rig.Phase + Frequency * DeltaTime) % 1
		if not UsingClip then
			for _, Foot in Rig.Feet do
				local Offset = HorseMotionController.Phase(Rig.Motion, Foot.Phase, Foot.GallopPhase, Foot.RunPhase)
				local Predicted = (Foot.Cycle + Frequency * DeltaTime) % 1
				local Error = (Rig.Phase + Offset - Predicted + 0.5) % 1 - 0.5
				-- Retiming never rewinds a leg or resets its planted contact.
				local Limit = Frequency * 0.45 * DeltaTime
				Foot.Cycle = (Predicted + math.clamp(Error, -Limit, Limit)) % 1
			end
		end
	end

	local WasAirborne = Rig.Airborne
	Rig.Airborne = HorseJumpPoseController.Update(Rig.Jump, Rig.Model, Rig.Root, Rig.Scale, Rig.Params, DeltaTime)
		and Quality == 2 and not UsingClip
	if WasAirborne and not Rig.Airborne and Quality == 2 and not UsingClip then
		LandFeet(Rig, Displacement)
		Rig.ProbeElapsed = Settings.FullInterval
	end

	local JumpPhase = if Quality == 2 and not UsingClip then HorseJumpPoseController.GetPhase(Rig.Jump) else nil
	HorseJumpClipController.Update(Rig.JumpClips, JumpPhase, HorseJumpPoseController.GetRiseTime(Rig.Jump), DeltaTime)

	Rig.ProbeElapsed += DeltaTime
	Rig.PredictionElapsed += DeltaTime
	local Probe = Rig.ProbeElapsed >= Settings.FullInterval
	local Predict = Settings.Prediction.Enabled and Rig.PredictionElapsed >= Settings.Prediction.Interval
	if Rig.Airborne then
		for _, Foot in Rig.Feet do
			PoseJumpFoot(Rig, Foot, Displacement, DeltaTime)
		end
		HorseTerrainPredictionController.UpdateBody(Rig.Prediction, Rig.PredictionContacts, Rig.Scale, DeltaTime, false)
		Rig.Normal = Vector3.yAxis
	elseif not UsingClip and Quality == 2 and (Rig.Smooth or Probe) then
		local Stance = GetContactStance(Rig, Frequency)
		local Normal = Vector3.zero
		local Contacts = 0
		for _, Foot in Rig.Feet do
			UpdateFoot(Rig, Foot, if Rig.Smooth then DeltaTime else Rig.ProbeElapsed, Frequency, Stance, Probe, Predict)
			if Foot.Grounded then
				Normal += Foot.Normal
				Contacts += 1
			end
		end
		if Probe then
			Rig.ProbeElapsed %= Settings.FullInterval
		end
		if Predict then
			Rig.PredictionElapsed %= Settings.Prediction.Interval
		end
		HorseTerrainPredictionController.UpdateBody(Rig.Prediction, Rig.PredictionContacts, Rig.Scale, DeltaTime, Contacts > 0)
		local TargetNormal = if Contacts > 0 then Normal.Unit else Vector3.yAxis
		Rig.Normal = if Rig.Smooth then Rig.Normal:Lerp(TargetNormal, 1 - math.exp(-Settings.LocalNormalResponse * DeltaTime)).Unit else TargetNormal
	elseif Quality == 1 then
		Rig.Normal = Vector3.yAxis
		HorseTerrainPredictionController.UpdateBody(Rig.Prediction, Rig.PredictionContacts, Rig.Scale, DeltaTime, false)
	end

	if not UsingClip then
		HorseJumpClipController.Capture(Rig.JumpClips)
		PoseBody(Rig, DeltaTime, Now, LookDirection)
		BlendJumpBody(Rig)
	end
	local Cache: { [Instance]: CFrame } = {}
	local SaddleFrame = GetBoneFrame(Rig.SaddleBone, Cache)
	Rig.SaddleMotion = Rig.Root.CFrame:ToObjectSpace(SaddleFrame) * Rig.SaddleRest:Inverse()
	HorseRiderController.Update(Rig.Rider, Rig.Model, Rig.SaddleMotion)
	HorseRiderController.Update(Rig.Passenger, Rig.Model, Rig.SaddleMotion)
	if Rig.SpeedEffect then
		local ShowSpeed = Galloping and typeof(Rig.Model:GetAttribute("RiderUserId")) == "number"
		HorseMovementEffectsController.UpdateSpeed(Rig.SpeedEffect, CFrame.new(SaddleFrame.Position) * Frame.Rotation, ShowSpeed)
	end

	for _, Foot in Rig.Feet do
		if UsingClip then
			if ClipChanged then
				HorseHoofSoundController.Reset(Foot.Sound)
			end
			Foot.Cycle = HorseClipController.GetFootCycle(Rig.Clips, Foot.Prefix) or Foot.Cycle
		else
			-- Support transforms can change between the 30 Hz ground probes.
			if Foot.Grounded and not Foot.InSwing then
				local Plant = GetPlant(Foot)
				if Plant then
					Foot.LastTarget = Plant
					Foot.Target.WorldPosition = Plant
				end
			end

			SolveLeg(Rig, Foot, Cache, DeltaTime)
			PoseShoulder(Rig, Foot, DeltaTime)
		end
		local Hit = HorseHoofSoundController.Update(Foot.Sound, Foot, Rig.Root, Rig.Params, Rig.Speed, Rig.Sprint, DeltaTime)
		if Galloping and Hit and IsLocalMount(Rig.Model) then
			Knit.GetController("HapticsController"):Play("Hoof")
		end
		if Galloping and Hit and Foot.ShoeEffect and HorseConfig.HoofSounds.SoftMaterials[Hit.Material] then
			local Position = if Foot.SolverEnabled then Foot.LastTarget else Hit.Position
			local Normal = if Foot.SolverEnabled then Foot.Normal else Hit.Normal
			HorseMovementEffectsController.EmitShoe(Foot.ShoeEffect, Position, Normal, Frame.LookVector)
		end
	end
	BlendJumpLegs(Rig)
end

function HorseRigController.Jump(Rig: Rig, Duration: number)
	HorseJumpPoseController.Start(Rig.Jump, Duration)
end

-- The part of the jump being shown, and how long its way up takes.
function HorseRigController.GetJump(Rig: Rig): (JumpPhase?, number)
	return HorseJumpPoseController.GetPhase(Rig.Jump), HorseJumpPoseController.GetRiseTime(Rig.Jump)
end

function HorseRigController.Destroy(Rig: Rig)
	HorseClipController.Destroy(Rig.Clips)
	HorseJumpClipController.Destroy(Rig.JumpClips)
	HorseRiderController.Reset(Rig.Rider)
	HorseRiderController.Reset(Rig.Passenger)
	for _, Foot in Rig.Feet do
		HorseHoofSoundController.Destroy(Foot.Sound)
	end
	if Rig.UsingClip then
		RestoreClipPose(Rig)
	else
		for _, Pose in Rig.Poses do
			if Pose.Bone.Parent then
				Pose.Bone.Transform = Pose.Transform
			end
		end
	end
	HorseMovementEffectsController.Destroy(Rig.Targets, Rig.SpeedEffect)
end

return HorseRigController
