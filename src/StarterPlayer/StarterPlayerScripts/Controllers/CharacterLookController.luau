local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AimPoseController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AimPoseController)

local CharacterLookController = {}

export type State = {
	Character: Model,
	Root: BasePart,
	Head: BasePart,
	Torso: BasePart,
	Aim: AimPoseController.State,
}

type NpcGlance = {
	Neck: Motor6D,
	Torso: BasePart,
	Head: BasePart,
	Rest: CFrame,
	Target: BasePart,
	EndsAt: number,
}

local NPC_GLANCE_DISTANCE = 18
local NPC_GLANCE_MIN_DOT = math.cos(math.rad(105))
local NPC_GLANCE_MAX_YAW = math.rad(65)
local NPC_GLANCE_MAX_PITCH = math.rad(25)
local GlanceRandom = Random.new()
local NextNpcGlance: { [Model]: number } = {}
local ActiveNpcGlances: { [Model]: NpcGlance } = {}

local function FindJoint(Parent: Instance, Name: string): Motor6D?
	local Joint = Parent:FindFirstChild(Name)

	return if Joint and Joint:IsA("Motor6D") then Joint else nil
end

function CharacterLookController.Create(Character: Model): State?
	local Root = Character.PrimaryPart
	local Head = Character:FindFirstChild("Head") :: BasePart?
	local Torso = Character:FindFirstChild("Torso") :: BasePart?
	if not Root or not Head or not Head:IsA("BasePart") or not Torso or not Torso:IsA("BasePart") then
		return nil
	end

	local Waist = FindJoint(Root, "RootJoint")
	local Neck = FindJoint(Torso, "Neck")
	local RightHip, LeftHip = FindJoint(Torso, "Right Hip"), FindJoint(Torso, "Left Hip")
	local RightShoulder, LeftShoulder = FindJoint(Torso, "Right Shoulder"), FindJoint(Torso, "Left Shoulder")
	if not Waist or not Neck or not RightHip or not LeftHip or not RightShoulder or not LeftShoulder then
		return nil
	end

	Neck.MaxVelocity = 1 / 3
	return {
		Character = Character, Root = Root, Head = Head, Torso = Torso,
		Aim = AimPoseController.Create(Waist, RightHip, LeftHip, Neck, RightShoulder, LeftShoulder),
	}
end

function CharacterLookController.Reset(State: State)
	local Aim = State.Aim
	AimPoseController.Reset(Aim)
	Aim.Waist.C0 = Aim.WaistRest
	Aim.RightHip.C0 = Aim.RightHipRest
	Aim.LeftHip.C0 = Aim.LeftHipRest
	if Aim.Neck then
		Aim.Neck.Joint.C0 = Aim.Neck.Rest
	end
end

local function FollowCamera(State: State, CameraFrame: CFrame, DeltaTime: number)
	local Aim = State.Aim
	local Neck = Aim.Neck
	if not Neck then
		return
	end

	local Point = CameraFrame.Position + CameraFrame.LookVector * 1000
	local Offset = Point - State.Head.Position
	if Offset.Magnitude < 0.001 then
		return
	end

	local Alpha = 1 - math.exp(-30 * math.max(DeltaTime, 0))
	local Pitch = math.atan2(Offset.Y, Offset.Magnitude) * 0.5
	local Yaw = (-Offset.Unit):Cross(State.Root.CFrame.LookVector).Y
	local Mounted = State.Character:GetAttribute("InHorse") == true or State.Character:GetAttribute("Mounted") == true
	local NeckTarget = if AimPoseController.CanTurnHead(State.Character)
		then CFrame.new(Neck.Rest.Position) * CFrame.Angles(Pitch, Yaw, 0) * Neck.Rest.Rotation else Neck.Rest
	Neck.Joint.C0 = Neck.Joint.C0:Lerp(NeckTarget, Alpha)
	local WaistTarget = if Mounted then Aim.WaistRest else CFrame.new(Aim.WaistRest.Position)
		* CFrame.Angles(Pitch, Yaw * 0.5, 0) * Aim.WaistRest.Rotation
	Aim.Waist.C0 = Aim.Waist.C0:Lerp(WaistTarget, Alpha)

	local Rest = Aim.WaistRest * Aim.Waist.Transform * Aim.Waist.C1:Inverse()
	local Turned = Aim.Waist.C0 * Aim.Waist.Transform * Aim.Waist.C1:Inverse()
	local Counter = Turned:Inverse() * Rest
	Aim.RightHip.C0 = Counter * Aim.RightHipRest
	Aim.LeftHip.C0 = Counter * Aim.LeftHipRest
end

function CharacterLookController.Update(State: State, Owner: Player, CameraFrame: CFrame?, Active: boolean, DeltaTime: number)
	local Character = State.Character
	if not Active or not CameraFrame then
		CharacterLookController.Reset(State)
		return
	end

	if AimPoseController.UpdateFromCFrame(State.Aim, Character, CameraFrame, DeltaTime) then
		return
	end

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Owner:GetAttribute("FollowCamera") ~= true or Character:GetAttribute("Climbing") or Character:GetAttribute("Meditating")
		or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Died") or Character:GetAttribute("Downed")
		or (Humanoid and Humanoid.Health <= 0) then
		CharacterLookController.Reset(State)
		return
	end

	FollowCamera(State, CameraFrame, DeltaTime)
end

local function StartNpcGlance(Character: Model, Target: BasePart, Now: number): boolean
	local Torso = Character:FindFirstChild("Torso")
	local Neck = Torso and FindJoint(Torso, "Neck")
	local Head = Neck and Neck.Part1
	local TargetCharacter = Target:FindFirstAncestorOfClass("Model")
	if not Torso or not Torso:IsA("BasePart") or not Neck or not Neck.Enabled or not Head or not TargetCharacter then
		return false
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, TargetCharacter }
	Params.RespectCanCollide = true
	if workspace:Raycast(Head.Position, Target.Position - Head.Position, Params) then
		return false
	end

	ActiveNpcGlances[Character] = {
		Neck = Neck, Torso = Torso, Head = Head, Rest = Neck.C0, Target = Target,
		EndsAt = Now + GlanceRandom:NextNumber(0.9, 1.4),
	}
	return true
end

local function CanNpcGlance(Character: Model, Walking: boolean, Target: BasePart?): boolean
	local Root = Character.PrimaryPart
	if not Walking or not Root or not Target or Character:GetAttribute("Running") or Character:GetAttribute("InCombat")
		or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Died") or Character:GetAttribute("Downed") then
		return false
	end

	local Offset = Target.Position - Root.Position
	local Distance = Offset.Magnitude
	return Distance > 0.01 and Distance <= NPC_GLANCE_DISTANCE
		and Root.CFrame.LookVector:Dot(Offset.Unit) >= NPC_GLANCE_MIN_DOT
end

function CharacterLookController.UpdateNpcGlance(Character: Model, Walking: boolean, Target: BasePart?)
	local CanGlance = CanNpcGlance(Character, Walking, Target)
	local Now = os.clock()
	local Glance = ActiveNpcGlances[Character]
	if Glance then
		if not CanGlance or Glance.Target ~= Target then
			Glance.EndsAt = math.min(Glance.EndsAt, Now)
		end
		return
	end

	if not CanGlance or not Target then
		return
	end

	local NextGlance = NextNpcGlance[Character]
	if not NextGlance then
		NextNpcGlance[Character] = Now + GlanceRandom:NextNumber(0.4, 1.3)
	elseif Now >= NextGlance then
		NextNpcGlance[Character] = Now + (if StartNpcGlance(Character, Target, Now)
			then GlanceRandom:NextNumber(4, 8) else GlanceRandom:NextNumber(0.6, 1.2))
	end
end

local function RestoreNpcNeck(Character: Model, Glance: NpcGlance)
	if Glance.Neck.Parent then
		Glance.Neck.C0 = Glance.Rest
	end
	ActiveNpcGlances[Character] = nil
end

function CharacterLookController.StopNpcGlance(Character: Model)
	local Glance = ActiveNpcGlances[Character]
	if Glance then
		RestoreNpcNeck(Character, Glance)
	end
	NextNpcGlance[Character] = nil
end

RunService.PreRender:Connect(function(DeltaTime: number)
	if next(ActiveNpcGlances) == nil then
		return
	end

	local Now = os.clock()
	local Alpha = 1 - math.exp(-12 * DeltaTime)
	for Character, Glance in ActiveNpcGlances do
		if Glance.Neck.Parent ~= Glance.Torso or not Glance.Neck.Enabled or Now >= Glance.EndsAt + 0.4 then
			RestoreNpcNeck(Character, Glance)
			continue
		end

		local Pose = Glance.Rest
		if Now < Glance.EndsAt and Glance.Target:IsDescendantOf(workspace) then
			local Direction = Glance.Torso.CFrame:VectorToObjectSpace(Glance.Target.Position - Glance.Head.Position)
			local Yaw = math.clamp(math.atan2(-Direction.X, -Direction.Z), -NPC_GLANCE_MAX_YAW, NPC_GLANCE_MAX_YAW)
			local Pitch = math.clamp(math.atan2(Direction.Y, Vector2.new(Direction.X, Direction.Z).Magnitude),
				-NPC_GLANCE_MAX_PITCH, NPC_GLANCE_MAX_PITCH)
			Pose = CFrame.new(Glance.Rest.Position) * CFrame.Angles(0, Yaw, 0) * CFrame.Angles(Pitch, 0, 0)
				* Glance.Rest.Rotation
		end
		Glance.Neck.C0 = Glance.Neck.C0:Lerp(Pose, Alpha)
	end
end)

return CharacterLookController
