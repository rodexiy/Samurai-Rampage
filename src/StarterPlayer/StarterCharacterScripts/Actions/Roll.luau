local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)
local DashSlashConfig = require(ReplicatedStorage.Shared.DashSlashConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)
local PlaceCharacter = require(ReplicatedStorage.Shared.Utils.PlaceCharacter)
local GetModelMass = require(ReplicatedStorage.Shared.Utils.GetModelMass)
local RollDirection = require(ReplicatedStorage.Shared.Utils.RollDirection)
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local LayerQuery = require(ReplicatedStorage.Shared.Utils.LayerQuery)

local ROLL_MOVEMENT_DURATION = 0.15
local DASH_SLASH_BUTTON_POSITION = UDim2.fromScale(0.63, 0.55)
local DASH_SLASH_SPEED_MULTIPLIER = 1.35
local DASH_SLASH_MAX_ACCELERATION = 2000
local DASH_SLASH_TURN_SPEED = math.rad(720)

local MovementService, DashSlashService, CameraController, DeviceController, SkillTreeController
local Player = Players.LocalPlayer
local Character = Player.Character :: Model
local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
local RootPart = Character.PrimaryPart
assert(RootPart, "Character must have a PrimaryPart")

local Animator = Humanoid:WaitForChild("Animator") :: Animator
local RollDirectionsAnimations = {
	Forward = Animator:LoadAnimation(ReplicatedStorage.Assets.Animations.Combat.Roll.Forward),
	Backward = Animator:LoadAnimation(ReplicatedStorage.Assets.Animations.Combat.Roll.Backward),
	Left = Animator:LoadAnimation(ReplicatedStorage.Assets.Animations.Combat.Roll.Left),
	Right = Animator:LoadAnimation(ReplicatedStorage.Assets.Animations.Combat.Roll.Right),
}
type RollState = {
	Id: number,
	Direction: Vector3,
	CanConvert: boolean,
	RollRejected: boolean?,
	DashSlashRequested: boolean?,
	Animation: AnimationTrack?,
	StopRollMovement: ((boolean?) -> ())?,
	StopDashMovement: (() -> ())?,
}

local ActiveRoll: RollState?

local function GetMovement(): Vector3
	if Humanoid.MoveDirection.Magnitude > 0.001 then
		return Humanoid.MoveDirection
	end

	local Camera = workspace.CurrentCamera
	local X = (if UserInputService:IsKeyDown(Enum.KeyCode.D) then 1 else 0)
		- (if UserInputService:IsKeyDown(Enum.KeyCode.A) then 1 else 0)
	local Z = (if UserInputService:IsKeyDown(Enum.KeyCode.S) then 1 else 0)
		- (if UserInputService:IsKeyDown(Enum.KeyCode.W) then 1 else 0)
	if Camera and (X ~= 0 or Z ~= 0) then
		local Forward = Camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if Forward.Magnitude > 0.001 then
			return CFrame.lookAt(Vector3.zero, Forward):VectorToWorldSpace(Vector3.new(X, 0, Z))
		end
	end

	return Vector3.zero
end

local function GetWallParams(): RaycastParams
	local Params = RaycastParams.new()
	Params.RespectCanCollide = true
	Params.FilterDescendantsInstances = LayerQuery.AppendHidden(CollectionService:GetTagged("Entity"))
	Params:AddToFilter(Character)
	Params.FilterType = Enum.RaycastFilterType.Exclude
	return Params
end

local function CreateMovementForce(Attachment: Attachment, Target: Vector3, MaxForce: number): LinearVelocity
	local Force = Instance.new("LinearVelocity")
	Force.Attachment0 = Attachment
	Force.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	Force.MaxAxesForce = Vector3.new(1, 0, 1) * MaxForce
	Force.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	Force.VectorVelocity = Target
	return Force
end

local function SetHorizontalVelocity(Velocity: Vector3)
	RootPart.AssemblyLinearVelocity = Vector3.new(Velocity.X, RootPart.AssemblyLinearVelocity.Y, Velocity.Z)
end

local function TurnToward(Direction: Vector3, DesiredDirection: Vector3, MaxTurn: number): Vector3
	local Angle = math.atan2(Direction:Cross(DesiredDirection).Y, Direction:Dot(DesiredDirection))
	if math.abs(Angle) <= MaxTurn then
		return DesiredDirection
	end

	return CFrame.fromAxisAngle(Vector3.yAxis, math.clamp(Angle, -MaxTurn, MaxTurn)):VectorToWorldSpace(Direction)
end

local function MoveDashSlash(State: RollState, EndsAt: number)
	if State.StopRollMovement then
		State.StopRollMovement(true)
	end
	if not RootPart.Parent or RootPart.Anchored then
		return
	end

	local Movement = GetMovement() * Vector3.new(1, 0, 1)
	local Direction = if Movement.Magnitude >= 0.1 then Movement.Unit else State.Direction
	local Params = GetWallParams()
	local Speed = CharacterShared:GetRunSpeed(Character) * DASH_SLASH_SPEED_MULTIPLIER
	local WasAutoRotate = Humanoid.AutoRotate
	Humanoid.AutoRotate = false

	local Attachment = Instance.new("Attachment")
	Attachment.Name = "DashSlashApproach"
	local Force = CreateMovementForce(Attachment, Direction * Speed, RootPart.AssemblyMass * DASH_SLASH_MAX_ACCELERATION)
	Force.Parent = Attachment
	local Orientation = Instance.new("AlignOrientation")
	Orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	Orientation.Attachment0 = Attachment
	Orientation.RigidityEnabled = true
	Orientation.CFrame = CFrame.lookAlong(Vector3.zero, Direction)
	Orientation.Parent = Attachment
	Attachment.Parent = RootPart
	SetHorizontalVelocity(Direction * Speed)

	local Connection: RBXScriptConnection
	local function Stop()
		State.StopDashMovement = nil
		Connection:Disconnect()
		Attachment:Destroy()
		if RootPart.Parent then
			SetHorizontalVelocity(Vector3.zero)
			if WasAutoRotate then
				SetAutoRotate(Character, true)
			end
		end
	end

	State.StopDashMovement = Stop
	Connection = RunService.PreSimulation:Connect(function(DeltaTime: number)
		if workspace:GetServerTimeNow() >= EndsAt or ActiveRoll ~= State or Player.Character ~= Character
			or not RootPart.Parent or RootPart.Anchored or Humanoid.Health <= 0 or Character:GetAttribute("Ragdoll") then
			Stop()
			return
		end

		local Input = GetMovement() * Vector3.new(1, 0, 1)
		if Input.Magnitude >= 0.1 then
			Direction = TurnToward(Direction, Input.Unit, DASH_SLASH_TURN_SPEED * DeltaTime)
		end
		if workspace:Raycast(RootPart.Position, Direction * DashSlashConfig.WallStopDistance, Params) then
			Stop()
			return
		end

		Force.VectorVelocity = Direction * Speed
		Orientation.CFrame = CFrame.lookAlong(Vector3.zero, Direction)
	end)
end

local function AnimateCamera()
	local Elapsed = 0
	local Connection: RBXScriptConnection
	Connection = RunService.PreRender:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Player.Character ~= Character or not RootPart.Parent or Elapsed >= 0.65 then
			Connection:Disconnect()
			CameraController:SetCustomCameraSubjectCFrameOffset(nil)
			return
		end

		local Depth = if Elapsed < 0.1 then Elapsed / 0.1
			elseif Elapsed < 0.35 then 1 else 1 - (Elapsed - 0.35) / 0.3
		CameraController:SetCustomCameraSubjectCFrameOffset(
			CameraController:GetDefaultCameraSubjectCFrameOffset() * CFrame.new(0, -Depth, 0)
		)
	end)
end

local function MoveRoll(State: RollState, Movement: Vector3, DistanceMultiplier: number, Params: RaycastParams)
	local RootAttachment = RootPart:WaitForChild("RootAttachment") :: Attachment
	if State.RollRejected or State.DashSlashRequested then
		return
	end

	local TargetVelocity = Movement * GetModelMass(Character) * 0.35 * DistanceMultiplier
	local MovementStarted = os.clock()
	local WasAutoRotate = Humanoid.AutoRotate
	Humanoid.AutoRotate = false

	local Velocity = CreateMovementForce(RootAttachment, TargetVelocity, 25000)
	SetHorizontalVelocity(TargetVelocity)
	Velocity.Parent = RootPart

	local Connection: RBXScriptConnection
	local function Stop(PreserveVelocity: boolean?)
		State.StopRollMovement = nil
		Connection:Disconnect()
		Velocity:Destroy()
		if RootPart.Parent then
			if not PreserveVelocity then
				SetHorizontalVelocity(Vector3.zero)
			end
			if WasAutoRotate then
				SetAutoRotate(Character, true)
			end
		end
	end

	State.StopRollMovement = Stop
	Connection = RunService.PreSimulation:Connect(function()
		if State.RollRejected or Player.Character ~= Character or not RootPart.Parent
			or not Character:GetAttribute("Rolling") or os.clock() - MovementStarted >= ROLL_MOVEMENT_DURATION
			or workspace:Raycast(RootPart.Position, Movement * 3, Params) then
			Stop()
		end
	end)
end

local Roll = {
	keys = { Enum.KeyCode.Q },
}

function Roll.TryDashSlash(): boolean
	local State = ActiveRoll
	if not State or not State.CanConvert or Player.Character ~= Character or not Character:GetAttribute("Rolling")
		or workspace:GetServerTimeNow() - State.Id > DashSlashConfig.InputWindow
		or not Validate:CanPerformIntroAction(Character, "Attack") then
		return false
	end

	State.CanConvert = false
	State.DashSlashRequested = true
	local StartedAt = workspace:GetServerTimeNow()
	MovementService.RollInput:Fire("DashSlash", Character, State.Id, StartedAt)
	MoveDashSlash(State, StartedAt + DashSlashConfig.ApproachDuration)
	return true
end

local function StartRoll(WithDashSlash: boolean?)
	if not Validate:CanRoll(Character) then
		return
	end

	local FacingLocked = CameraController:IsFacingCamera()
	local WasRunning = Character:GetAttribute("Running") == true
	local Camera = workspace.CurrentCamera
	local Facing = RootPart.CFrame
	if FacingLocked and Camera then
		local Flat = Camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if Flat.Magnitude > 0.001 then
			Facing = CFrame.lookAt(RootPart.Position, RootPart.Position + Flat)
		end
	end
	local RequestedMovement = if WithDashSlash and FacingLocked then Facing.LookVector else GetMovement()
	local Direction, Movement = RollDirection.Resolve(Facing, RequestedMovement, FacingLocked, WasRunning)
	local CanConvert = Direction == "Forward" and Character:GetAttribute("WeaponType") == "Katana"
		and not Character:GetAttribute("DashSlashDebounce") and Validate:CanAttack(Character) == true
	if WithDashSlash and not CanConvert then
		return
	end

	local State: RollState = {
		Id = workspace:GetServerTimeNow(),
		Direction = Movement,
		CanConvert = CanConvert,
	}
	ActiveRoll = State

	local FirstPerson = Camera ~= nil and (Camera.CFrame.Position - Camera.Focus.Position).Magnitude <= 1
	CameraController:ReleaseRotation()
	if not FacingLocked and not FirstPerson then
		RootPart.CFrame = CFrame.lookAt(RootPart.Position, RootPart.Position + Movement)
	end
	Character:SetAttribute("RollClientDebounce", true)
	Character:SetAttribute("Rolling", true)
	local RollDuration, DistanceMultiplier = TalentConfig.GetRollProfile(
		SkillTreeController:IsSkillUnlocked("Long Roll"), SkillTreeController:IsSkillUnlocked("Short Roll")
	)
	task.delay(RollDuration, function()
		Character:SetAttribute("RollClientDebounce", false)
	end)
	local StartFrame = Character:GetPivot()
	local HasLightningDash = RaceTraits.Get(Character).LightningDash
	MovementService.RollInput:Fire("Roll", Character, State.Id, Direction, StartFrame)
	if WithDashSlash then
		Roll.TryDashSlash()
	end

	if not HasLightningDash then
		local Animation = RollDirectionsAnimations[Direction] :: AnimationTrack
		State.Animation = Animation
		Animation.Priority = Enum.AnimationPriority.Action
		Animation:Play()
		Animation:AdjustSpeed(0.5 / RollDuration)
	end

	if HasLightningDash then
		local Hit = workspace:Raycast(RootPart.Position, Movement * 8, GetWallParams())
		local Distance = if Hit then math.max(0, Hit.Distance - 0.5) else 8
		PlaceCharacter(Character, Character:GetPivot() + Movement * Distance)
		return
	end

	AnimateCamera()
	MoveRoll(State, Movement, DistanceMultiplier, GetWallParams())
end

function Roll.callback(InputState: Enum.UserInputState, _InputObject: InputObject?)
	if InputState == Enum.UserInputState.Begin then
		StartRoll()
	end
end

local function BindDashSlashButton()
	local function DashSlashInput(InputState: Enum.UserInputState)
		if InputState ~= Enum.UserInputState.Begin or Player.Character ~= Character then
			return
		end

		if not Roll.TryDashSlash() and not Character:GetAttribute("Rolling") then
			StartRoll(true)
		end
	end

	local function Refresh()
		if Character:GetAttribute("WeaponEquipped") and Character:GetAttribute("WeaponType") == "Katana" then
			DeviceController:BindAction("DashSlash", DashSlashInput, "Dash Slash", DASH_SLASH_BUTTON_POSITION)
		else
			DeviceController:UnbindAction("DashSlash")
		end
	end

	DeviceController:RegisterAction("DashSlash", "Dash Slash", DASH_SLASH_BUTTON_POSITION)
	Character:GetAttributeChangedSignal("WeaponEquipped"):Connect(Refresh)
	Character:GetAttributeChangedSignal("WeaponType"):Connect(Refresh)
	Refresh()
end

function Roll.Start(_Services: any)
	MovementService = Knit.GetService("MovementService")
	DashSlashService = Knit.GetService("DashSlashService")
	CameraController = Knit.GetController("CameraController")
	DeviceController = Knit.GetController("DeviceController")
	SkillTreeController = Knit.GetController("SkillTreeController")

	local RollRejection = MovementService.RollInput:Connect(function(Action: string, Attacker: Model, Id: number)
		local State = ActiveRoll
		if not State or Attacker ~= Character or State.Id ~= Id then
			return
		end

		if Action == "Roll" then
			State.CanConvert = false
			State.RollRejected = true
			Character:SetAttribute("Rolling", false)
			if State.Animation then
				State.Animation:Stop(0.05)
			end
		end
		if State.StopDashMovement then
			State.StopDashMovement()
		end
	end)
	local DashSlashConnection = DashSlashService.Started:Connect(function(Attacker: Model, Id: number)
		local State = ActiveRoll
		if not State or Attacker ~= Character or Player.Character ~= Character or State.Id ~= Id then
			return
		end

		if State.Animation then
			State.Animation:Stop(0.05)
		end
	end)
	local ApproachStopped = DashSlashService.ApproachStopped:Connect(function(Attacker: Model, Id: number)
		local State = ActiveRoll
		if State and Attacker == Character and State.Id == Id and State.StopDashMovement then
			State.StopDashMovement()
		end
	end)
	Character:GetAttributeChangedSignal("Downed"):Connect(function()
		local State = ActiveRoll
		if not State or not Character:GetAttribute("Downed") then
			return
		end

		State.CanConvert = false
		Character:SetAttribute("Rolling", false)
		if State.StopRollMovement then
			State.StopRollMovement()
		end
		if State.StopDashMovement then
			State.StopDashMovement()
		end
		if State.Animation then
			State.Animation:Stop(0.05)
		end
	end)
	Character.Destroying:Once(function()
		RollRejection:Disconnect()
		DashSlashConnection:Disconnect()
		ApproachStopped:Disconnect()
	end)

	DeviceController:BindAction("Roll", Roll.callback, "Roll", UDim2.fromScale(0.925, 0.65))
	BindDashSlashButton()
end

return Roll
