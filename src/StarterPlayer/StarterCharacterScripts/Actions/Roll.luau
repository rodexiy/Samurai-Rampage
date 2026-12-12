local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local DashSlashConfig = require(ReplicatedStorage.Shared.DashSlashConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)
local TeleportCharacter = require(ReplicatedStorage.Shared.Utils.TeleportCharacter)
local GetModelMass = require(ReplicatedStorage.Shared.Utils.GetModelMass)
local RollDirection = require(ReplicatedStorage.Shared.Utils.RollDirection)
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)

local ROLL_MOVEMENT_DURATION = 0.15
local DASH_SLASH_MOVEMENT_DURATION = 0.3
local DASH_SLASH_BUTTON_POSITION = UDim2.fromScale(0.63, 0.55)

local MovementService, CameraController, DeviceController, SkillTreeController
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
local DashSlashAnimation = Animator:LoadAnimation(ReplicatedStorage.Assets.Animations.Combat.DashSlash)
DashSlashAnimation.Priority = Enum.AnimationPriority.Action2
DashSlashAnimation.Looped = false

type RollState = {
	Id: number,
	CanConvert: boolean,
	MovementDuration: number,
	Animation: AnimationTrack?,
	ResumeMovement: (() -> ())?,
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
	local TargetVelocity = Movement * GetModelMass(Character) * 0.35 * DistanceMultiplier
	local MovementStarted = os.clock()

	local function HitWall(): boolean
		return workspace:Raycast(RootPart.Position, Movement * 3, Params) ~= nil
	end

	local function StartMovement()
		local WasAutoRotate = Humanoid.AutoRotate
		Humanoid.AutoRotate = false
		local Velocity = Instance.new("LinearVelocity")
		Velocity.Attachment0 = RootAttachment
		Velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		Velocity.MaxAxesForce = Vector3.new(1, 0, 1) * 25000
		Velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		Velocity.VectorVelocity = TargetVelocity
		RootPart.AssemblyLinearVelocity = Vector3.new(TargetVelocity.X, RootPart.AssemblyLinearVelocity.Y, TargetVelocity.Z)
		Velocity.Parent = RootPart

		local Connection: RBXScriptConnection
		local function Stop()
			Connection:Disconnect()
			Velocity:Destroy()
			if RootPart.Parent then
				RootPart.AssemblyLinearVelocity = Vector3.new(0, RootPart.AssemblyLinearVelocity.Y, 0)
				if WasAutoRotate then
					SetAutoRotate(Character, true)
				end
			end
		end

		Connection = RunService.PreSimulation:Connect(function()
			if Player.Character ~= Character or not RootPart.Parent or not Character:GetAttribute("Rolling") or HitWall() then
				Stop()
			elseif os.clock() - MovementStarted >= State.MovementDuration then
				Stop()
				if State.CanConvert then
					State.ResumeMovement = function()
						if RootPart.Parent and not HitWall() then
							StartMovement()
						end
					end
				end
			end
		end)
	end

	StartMovement()
end

local Roll = {
	callback = function(InputState: Enum.UserInputState, _InputObject: InputObject?)
		if InputState ~= Enum.UserInputState.Begin or not Validate:CanRoll(Character) then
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
		local Direction, Movement = RollDirection.Resolve(Facing, GetMovement(), FacingLocked, WasRunning)
		local State: RollState = {
			Id = workspace:GetServerTimeNow(),
			CanConvert = Direction == "Forward" and Character:GetAttribute("WeaponType") == "Katana"
				and not Character:GetAttribute("DashSlashDebounce") and Validate:CanAttack(Character) == true,
			MovementDuration = ROLL_MOVEMENT_DURATION,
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
		local HasLightningDash = Character:GetAttribute("Race") == "Raijin"
			and SkillTreeController:IsSkillUnlocked("Lightning Dash")
		MovementService.RollInput:Fire("Roll", Character, State.Id, Direction, StartFrame)

		if not HasLightningDash then
			local Animation = RollDirectionsAnimations[Direction] :: AnimationTrack
			State.Animation = Animation
			Animation.Priority = Enum.AnimationPriority.Action
			Animation:Play()
			Animation:AdjustSpeed(0.5 / RollDuration)
		end

		local Params = RaycastParams.new()
		Params.RespectCanCollide = true
		Params.FilterDescendantsInstances = CollectionService:GetTagged("Entity")
		Params:AddToFilter(Character)
		Params.FilterType = Enum.RaycastFilterType.Exclude

		if HasLightningDash then
			local Hit = workspace:Raycast(RootPart.Position, Movement * 8, Params)
			local Distance = if Hit then math.max(0, Hit.Distance - 0.5) else 8
			TeleportCharacter(Character, Character:GetPivot() + Movement * Distance)
			return
		end

		AnimateCamera()
		MoveRoll(State, Movement, DistanceMultiplier, Params)
	end,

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
	State.MovementDuration = DASH_SLASH_MOVEMENT_DURATION
	MovementService.RollInput:Fire("DashSlash", Character, State.Id)
	if State.ResumeMovement then
		State.ResumeMovement()
		State.ResumeMovement = nil
	end
	return true
end

local function BindDashSlashButton()
	local function DashSlashInput(InputState: Enum.UserInputState)
		if InputState == Enum.UserInputState.Begin then
			Roll.TryDashSlash()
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
	CameraController = Knit.GetController("CameraController")
	DeviceController = Knit.GetController("DeviceController")
	SkillTreeController = Knit.GetController("SkillTreeController")
	local DashSlashService = Knit.GetService("DashSlashService")

	local RollRejection = MovementService.RollInput:Connect(function(Action: string, Attacker: Model, Id: number)
		local State = ActiveRoll
		if not State or Attacker ~= Character or State.Id ~= Id then
			return
		end

		if Action == "Roll" then
			State.CanConvert = false
			State.MovementDuration = 0
			Character:SetAttribute("Rolling", false)
			if State.Animation then
				State.Animation:Stop(0.05)
			end
		elseif Action == "DashSlash" then
			State.MovementDuration = ROLL_MOVEMENT_DURATION
		end
	end)
	local DashSlashConnection = DashSlashService.Started:Connect(function(Attacker: Model, Started: number, Id: number)
		local State = ActiveRoll
		if not State or Attacker ~= Character or Player.Character ~= Character or State.Id ~= Id then
			return
		end

		local Elapsed = math.max(0, workspace:GetServerTimeNow() - Started)
		local Length = DashSlashAnimation.Length
		if Length > 0 and Elapsed >= Length then
			return
		end

		RollDirectionsAnimations.Forward:Stop(0.05)
		DashSlashAnimation:Play(0.05)
		if Length > 0 then
			DashSlashAnimation.TimePosition = Elapsed
		end
	end)
	Character:GetAttributeChangedSignal("DashSlashing"):Connect(function()
		if not Character:GetAttribute("DashSlashing") and DashSlashAnimation.IsPlaying then
			DashSlashAnimation:Stop(0.05)
		end
	end)
	Character.Destroying:Once(function()
		RollRejection:Disconnect()
		DashSlashConnection:Disconnect()
	end)

	DeviceController:BindAction("Roll", Roll.callback, "Roll", UDim2.fromScale(0.925, 0.65))
	BindDashSlashButton()
end

return Roll
