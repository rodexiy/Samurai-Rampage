local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local AnimalConfig = require(ReplicatedStorage.Shared.AnimalConfig)
local RangedWeaponConfig = require(ReplicatedStorage.Shared.RangedWeaponConfig)
local BowRaycast = require(ReplicatedStorage.Shared.Utils.BowRaycast)
local LayerQuery = require(ReplicatedStorage.Shared.Utils.LayerQuery)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local MountedAim = require(ReplicatedStorage.Shared.Utils.MountedAim)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

local RangedAimAssistController = Knit.CreateController({ Name = "RangedAimAssistController" })

export type Settings = {
	MaxDistance: number,
	MinimumAngle: number,
	TargetRadius: number,
	StickyMultiplier: number,
	Response: number,
	MaximumTurnRate: number,
	MaximumPitch: number,
}
type Target = { Instance: Instance, Part: BasePart }

-- How much the player's Aim Assist setting scales the pull and the target size. Off turns it off.
local STRENGTHS: { [string]: number } = { Low = 0.5, Normal = 1, High = 1.5 }

local Player = Players.LocalPlayer
local BowController
local CameraController
local CurrentTarget: Instance? = nil

local SightParams = RaycastParams.new()
SightParams.FilterType = Enum.RaycastFilterType.Exclude
SightParams.IgnoreWater = true

local function SignedYaw(From: Vector3, To: Vector3): number
	local FlatFrom = From * Vector3.new(1, 0, 1)
	local FlatTo = To * Vector3.new(1, 0, 1)
	if FlatFrom.Magnitude < 0.001 or FlatTo.Magnitude < 0.001 then
		return 0
	end

	FlatFrom, FlatTo = FlatFrom.Unit, FlatTo.Unit
	return math.atan2(FlatFrom:Cross(FlatTo).Y, math.clamp(FlatFrom:Dot(FlatTo), -1, 1))
end

local function IsAssistedInput(): boolean
	local Preferred = UserInputService.PreferredInput
	return Preferred == Enum.PreferredInput.Gamepad or Preferred == Enum.PreferredInput.Touch
end

local function GetCandidates(Character: Model): { Target }
	local Candidates: { Target } = {}

	local Entities = workspace:FindFirstChild("Entity")
	if Entities then
		for _, Entity in Entities:GetChildren() do
			local Humanoid = Entity:FindFirstChildWhichIsA("Humanoid")
			local Part = Entity:IsA("Model") and Entity.PrimaryPart
			if Entity ~= Character and Part and Humanoid and Humanoid.Health > 0
				and not Entity:GetAttribute("Died") and not Entity:GetAttribute("Downed") then
				table.insert(Candidates, { Instance = Entity, Part = Part })
			end
		end
	end

	-- Animals are a bare root part on the server; their visible model only exists on the client.
	for _, Root in CollectionService:GetTagged(AnimalConfig.RootTag) do
		if Root:IsA("BasePart") and Root:IsDescendantOf(workspace) and Root:GetAttribute("AnimalDiedAt") == nil then
			table.insert(Candidates, { Instance = Root, Part = Root })
		end
	end

	return Candidates
end

local function GetAssistAngle(Settings: Settings, Distance: number): number
	return math.max(Settings.MinimumAngle, math.atan(Settings.TargetRadius / math.max(Distance, 0.001)))
end

local function IsVisible(Character: Model, Eye: Vector3, Candidate: Target): boolean
	if not LayerUtil.CanLocalPlayerSee(Candidate.Instance) then
		return false
	end

	local Excluded = LayerQuery.AppendHidden(BowRaycast.GetExclusions(Character))
	table.insert(Excluded, Candidate.Instance)
	local AnimalVisuals = workspace:FindFirstChild("LocalAnimalVisuals")
	if AnimalVisuals then
		table.insert(Excluded, AnimalVisuals)
	end
	SightParams.FilterDescendantsInstances = Excluded

	return workspace:Raycast(Eye, Candidate.Part.Position - Eye, SightParams) == nil
end

-- Picks the visible target closest to the crosshair, keeping the current one inside a wider cone.
local function FindTarget(Settings: Settings, Character: Model, Eye: Vector3, Look: Vector3): (Target?, number)
	local Best: Target? = nil
	local BestScore = math.huge

	for _, Candidate in GetCandidates(Character) do
		local Offset = Candidate.Part.Position - Eye
		local Distance = Offset.Magnitude
		if Distance < 0.001 or Distance > Settings.MaxDistance then
			continue
		end

		local Angle = math.acos(math.clamp(Look:Dot(Offset.Unit), -1, 1))
		local Limit = GetAssistAngle(Settings, Distance)
		if Candidate.Instance == CurrentTarget then
			Limit *= Settings.StickyMultiplier
		end
		local Score = Angle / Limit
		if Score < 1 and Score < BestScore and IsVisible(Character, Eye, Candidate) then
			Best, BestScore = Candidate, Score
		end
	end

	return Best, if Best then 1 - BestScore else 0
end

local function RotateAround(Pose: CFrame, Focus: Vector3, Axis: Vector3, Angle: number): CFrame
	local Rotation = CFrame.fromAxisAngle(Axis, Angle)
	return CFrame.new(Focus + Rotation:VectorToWorldSpace(Pose.Position - Focus)) * Rotation * Pose.Rotation
end

-- Turns the camera a fraction of the way to the target without rolling it, capped to a gentle turn rate.
function RangedAimAssistController.Pull(
	Settings: Settings,
	Pose: CFrame,
	Focus: Vector3,
	Eye: Vector3,
	Point: Vector3,
	Falloff: number,
	DeltaTime: number
): CFrame
	local Direction = (Point - Eye).Unit
	local Look = Pose.LookVector
	local Yaw = SignedYaw(Look, Direction)
	local CurrentPitch = math.asin(math.clamp(Look.Y, -1, 1))
	local Pitch = math.asin(math.clamp(Direction.Y, -1, 1)) - CurrentPitch

	local Fraction = 1 - math.exp(-Settings.Response * Falloff * math.max(DeltaTime, 0))
	local Step = math.sqrt(Yaw * Yaw + Pitch * Pitch) * Fraction
	local MaximumStep = Settings.MaximumTurnRate * math.max(DeltaTime, 0)
	if Step > MaximumStep then
		Fraction *= MaximumStep / Step
	end

	local PitchStep = math.clamp(CurrentPitch + Pitch * Fraction, -Settings.MaximumPitch, Settings.MaximumPitch) - CurrentPitch
	local Turned = RotateAround(Pose, Focus, Vector3.yAxis, Yaw * Fraction)
	return RotateAround(Turned, Focus, Turned.RightVector, PitchStep)
end

local function CanAssist(Camera: Camera, Character: Model): boolean
	return Character.Parent ~= nil and Camera.CameraType == Enum.CameraType.Custom
		and IsAssistedInput() and BowController:IsAiming()
		and not Character:GetAttribute("LockedOnEnemy") and not Character:GetAttribute("CameraCutscene")
		and not Character:GetAttribute("RealmTeleporting") and not Player:GetAttribute("InDialog")
end

local function ApplyStrength(Settings: Settings): Settings?
	local Strength = STRENGTHS[SettingsConfig.Read(Player, "AimAssist") :: string]
	if not Strength then
		return nil
	end
	if Strength == 1 then
		return Settings
	end

	local Scaled = table.clone(Settings)
	Scaled.Response *= Strength
	Scaled.TargetRadius *= Strength
	Scaled.MinimumAngle *= Strength

	return Scaled
end

-- Runs on the native camera result so the turn persists into the next frame's orbit.
local function Update(DeltaTime: number)
	local Camera = workspace.CurrentCamera
	local Character = Player.Character
	local BaseSettings = Character and RangedWeaponConfig.GetForCharacter(Character).AimAssist :: Settings?
	local Settings = BaseSettings and ApplyStrength(BaseSettings)
	if not Camera or not Character or not Settings or not CanAssist(Camera, Character) then
		CurrentTarget = nil
		return
	end

	local Pose = Camera.CFrame
	local Eye = Pose.Position + CameraController:GetPresentationOffset()
	local Target, Falloff = FindTarget(Settings, Character, Eye, Pose.LookVector)
	CurrentTarget = Target and Target.Instance
	if not Target then
		return
	end

	Pose = RangedAimAssistController.Pull(Settings, Pose, Camera.Focus.Position, Eye, Target.Part.Position, Falloff, DeltaTime)
	if MountedAim.IsActive(Character) and Character.PrimaryPart then
		Pose = MountedAim.ClampCamera(Character.PrimaryPart.CFrame, Pose, Camera.Focus.Position)
	end
	Camera.CFrame = Pose
end

function RangedAimAssistController.KnitInit()
	BowController = Knit.GetController("BowController")
	CameraController = Knit.GetController("CameraController")
end

function RangedAimAssistController.KnitStart()
	RunService:BindToRenderStep("RangedAimAssist", Enum.RenderPriority.Camera.Value + 1, Update)
end

return RangedAimAssistController
