local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Player = Players.LocalPlayer
local Character = Player.Character :: Model
local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
local RootPart = Character.PrimaryPart
assert(RootPart, "Character must have a PrimaryPart")

local Collector = require(ReplicatedStorage.Shared.Collector)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local Connections = Collector.new()

local Knit = require(ReplicatedStorage.Packages.Knit)
local DeviceController = Knit.GetController("DeviceController")
local CameraController = Knit.GetController("CameraController")
local CursorController = Knit.GetController("CursorController")
local GuardFacingController = Knit.GetController("GuardFacingController")
local IntroCutsceneController = Knit.GetController("IntroCutsceneController")

local function getClosestEnemy(): (Model?, { Model })
	local dist = math.huge
	local closestEnemy
	local EnemiesInArea = {}

	for _, enemy in workspace.Entity:GetChildren() do
		if
			enemy:IsA("Model")
			and enemy ~= Character
			and not enemy:GetAttribute("Died")
			and not enemy:GetAttribute("Downed")
		then
			local Primary = enemy.PrimaryPart
			if not Primary then
				continue
			end
			local diff = (Primary.CFrame.Position - RootPart.CFrame.Position).Magnitude
			if diff < 50 and LayerUtil.CanLocalPlayerSee(enemy) then
				table.insert(EnemiesInArea, enemy)
				if diff <= dist then
					dist = diff
					closestEnemy = enemy
				end
			end
		end
	end

	if closestEnemy == nil then
		return nil, EnemiesInArea
	end
	return closestEnemy, EnemiesInArea
end
local Camera = workspace.CurrentCamera
local LockOn = {}
local enemyLocked: Model? = nil
local PreviousMouseIconEnabled = true
local PreviousMouseLocked: boolean? = nil
local PreviousAutoRotate: boolean? = nil
local SmoothedCameraPosition = Vector3.zero
local SmoothedFocus = Vector3.zero
local CombatZoomDistance = 8
local SmoothedZoomDistance = 8
local Unlock: () -> ()

-- Target switching: while locked on, a mouse flick or a right-stick push to one side
-- locks the closest enemy on that side. The settings decide how strong the push must be.
local SWITCH_COOLDOWN = 0.25
local MOUSE_SWIPE_DECAY = 8
local STICK_REARM = 0.3

local MouseSwipe = 0
local StickArmed = true
local LastSwitch = 0

-- The enemy the guard last sent the lock to. It goes to each one only once, so the player can still
-- switch away by hand with the guard up.
local GuardTarget: Model? = nil

local function GetSensitivity(Key: string): number
	local Value = SettingsConfig.Read(Player, Key)

	return if typeof(Value) == "number" then Value else 5
end

-- Sensitivity 1 needs a big flick (88 px), 10 a small one (16 px).
local function GetMouseThreshold(): number
	return 96 - GetSensitivity("LockSwitchMouse") * 8
end

-- Sensitivity 1 needs the stick almost fully pushed (0.9), 10 about a third of the way (0.36).
local function GetStickThreshold(): number
	return 0.96 - GetSensitivity("LockSwitchGamepad") * 0.06
end

local InputMode = require(ReplicatedStorage.Shared.InputMode)
local StickGamepad: Enum.UserInputType?

local function ReadStickX(Gamepad: Enum.UserInputType): number
	for _, State in UserInputService:GetGamepadState(Gamepad) do
		if State.KeyCode == Enum.KeyCode.Thumbstick2 then
			return State.Position.X
		end
	end

	return 0
end

local function IsSwitchBlocked(): boolean
	return CameraController:IsMouseUnlocked()
		or Player:GetAttribute("ActionWheelOpen") == true
		or Player:GetAttribute("ConsoleHotbarOpen") == true
end

-- Returns the enemy closest in angle to the current target on the given side (1 = right, -1 = left).
local function FindTargetToward(Direction: number): Model?
	if not enemyLocked or not enemyLocked.PrimaryPart then
		return nil
	end

	local _, Enemies = getClosestEnemy()
	local CameraPosition = Camera.CFrame.Position
	local CurrentDirection = Camera.CFrame:VectorToObjectSpace(enemyLocked.PrimaryPart.Position - CameraPosition)
	local CurrentAngle = math.atan2(CurrentDirection.X, -CurrentDirection.Z)
	local ClosestToAngle = math.huge
	local ClosestEnemy: Model? = nil

	for _, Enemy in Enemies do
		if Enemy == enemyLocked then
			continue
		end

		local EnemyDirection = Camera.CFrame:VectorToObjectSpace(Enemy:GetPivot().Position - CameraPosition)
		local Angle = math.atan2(EnemyDirection.X, -EnemyDirection.Z) - CurrentAngle
		Angle = math.atan2(math.sin(Angle), math.cos(Angle))

		if Angle * Direction > 0 and math.abs(Angle) < ClosestToAngle then
			ClosestToAngle = math.abs(Angle)
			ClosestEnemy = Enemy
		end
	end

	return ClosestEnemy
end

local function LockTo(Target: Model)
	LastSwitch = os.clock()
	local PreviousZoom = CombatZoomDistance
	Unlock()
	LockOn.callback(Enum.UserInputState.Begin, nil, Target, PreviousZoom)
end

local function SwitchTarget(Direction: number)
	if os.clock() - LastSwitch < SWITCH_COOLDOWN then
		return
	end

	local Target = FindTargetToward(Direction)
	if Target then
		LockTo(Target)
	end
end

-- With the guard up, the lock follows the fight: it goes to whoever is about to strike the player.
local function UpdateGuardSwitch()
	local Striker = GuardFacingController:GetTarget(Character)
	if Striker == GuardTarget then
		return
	end

	GuardTarget = Striker
	if Striker and Striker ~= enemyLocked and Striker.PrimaryPart then
		MouseSwipe = 0
		LockTo(Striker)
	end
end

-- Moves the camera around the player instead of straight through them when the target is behind.
local function OrbitToward(Center: Vector3, From: Vector3, To: Vector3, Alpha: number): Vector3
	local Start, Goal = From - Center, To - Center
	local StartAngle, GoalAngle = math.atan2(Start.X, Start.Z), math.atan2(Goal.X, Goal.Z)
	local Turn = math.atan2(math.sin(GoalAngle - StartAngle), math.cos(GoalAngle - StartAngle))
	local StartRadius, GoalRadius = Vector2.new(Start.X, Start.Z).Magnitude, Vector2.new(Goal.X, Goal.Z).Magnitude

	local Angle = StartAngle + Turn * Alpha
	local Radius = StartRadius + (GoalRadius - StartRadius) * Alpha
	local Height = Start.Y + (Goal.Y - Start.Y) * Alpha
	return Center + Vector3.new(math.sin(Angle) * Radius, Height, math.cos(Angle) * Radius)
end

-- Mouse movement adds up and fades quickly, so only a flick switches, not a slow look around.
local function UpdateMouseSwitch(DeltaTime: number)
	MouseSwipe = MouseSwipe * math.exp(-MOUSE_SWIPE_DECAY * DeltaTime) + UserInputService:GetMouseDelta().X
	if math.abs(MouseSwipe) < GetMouseThreshold() then
		return
	end

	local Direction = math.sign(MouseSwipe)
	MouseSwipe = 0
	SwitchTarget(Direction)
end

-- One push switches once; the stick must come back near the center before the next switch.
local function UpdateStickSwitch(X: number)
	if math.abs(X) < STICK_REARM then
		StickArmed = true
		return
	end

	if StickArmed and math.abs(X) >= GetStickThreshold() then
		StickArmed = false
		SwitchTarget(math.sign(X))
	end
end

Unlock = function()
	RunService:UnbindFromRenderStep("LockCameraRenderStep")
	Character:SetAttribute("LockedOnEnemy", false)

	Connections:DisconnectAll()

	if not enemyLocked then
		return
	end
	Player:SetAttribute("MouseLocked", PreviousMouseLocked)
	UserInputService.MouseBehavior = if PreviousMouseLocked
		then Enum.MouseBehavior.LockCenter
		else Enum.MouseBehavior.Default
	CursorController:SetEnabled(PreviousMouseIconEnabled)
	if PreviousAutoRotate ~= nil then
		if not HorseConfig.IsMounted(Character) then
			Humanoid.AutoRotate = PreviousAutoRotate
		end
		PreviousAutoRotate = nil
	end
	if not Character:GetAttribute("CameraCutscene") then
		CameraController:SetCombatZoomDistance(CombatZoomDistance)
		Camera.CameraType = Enum.CameraType.Custom
		CameraController:BlendFromCurrentCamera()
	end

	local highlight = enemyLocked:FindFirstChild("LockHighlight")

	if highlight then
		highlight:Destroy()
	end

	local PrimaryPart = enemyLocked.PrimaryPart
	local billboard = PrimaryPart and PrimaryPart:FindFirstChild("LockBillboard")

	if billboard then
		billboard:Destroy()
	end

	enemyLocked = nil
end

LockOn.callback = function(
	inputState: Enum.UserInputState,
	_Source: (InputObject | Enum.UserInputType)?,
	TargetOverride: Model?,
	ZoomOverride: number?
)
	if inputState ~= Enum.UserInputState.Begin or Player:GetAttribute("InDialog")
		or Character:GetAttribute("BowEquipped") or Water.BlocksActions(Character)
	then
		return
	end

	local LockStatus = {
		[true] = function()
			Camera = workspace.CurrentCamera
			if
				not Camera
				or Camera.CameraType ~= Enum.CameraType.Custom
				or Character:GetAttribute("RealmTeleporting")
				or Character:GetAttribute("CameraCutscene")
			then
				return
			end

			local ClosestEnemy = TargetOverride or getClosestEnemy()

			if not ClosestEnemy or not ClosestEnemy.PrimaryPart or not ClosestEnemy.Parent then
				return
			end

			if Character:GetAttribute("Died") then
				return
			end

			if Character:GetAttribute("Meditating") then
				return
			end

			if ClosestEnemy:GetAttribute("Downed") then
				return
			end

			if not ClosestEnemy then
				return
			end

			enemyLocked = ClosestEnemy
			CameraController:ReleaseRotation()
			if not HorseConfig.IsMounted(Character) then
				PreviousAutoRotate = Humanoid.AutoRotate
				Humanoid.AutoRotate = false
			end
			PreviousMouseIconEnabled = CursorController:IsEnabled()
			PreviousMouseLocked = Player:GetAttribute("MouseLocked")
			SmoothedCameraPosition = Camera.CFrame.Position
			SmoothedFocus = Camera.Focus.Position
			CombatZoomDistance = ZoomOverride or CameraController:GetCombatZoomDistance()
			SmoothedZoomDistance = CombatZoomDistance
			if not TargetOverride then
				MouseSwipe = 0
				local InputType = if typeof(_Source) == "Instance" then _Source.UserInputType
					else UserInputService:GetLastInputType()
				StickGamepad = if InputMode.IsGamepad(InputType) then InputType else nil
				StickArmed = StickGamepad ~= nil and math.abs(ReadStickX(StickGamepad)) < STICK_REARM
			end

			Connections:Add(UserInputService.InputChanged:Connect(function(Input: InputObject)
				if Input.KeyCode ~= Enum.KeyCode.Thumbstick2 or IsSwitchBlocked() then
					return
				end
				if not StickGamepad and InputMode.IsGamepad(Input.UserInputType) then
					StickGamepad = Input.UserInputType
					StickArmed = false
				end
				if Input.UserInputType == StickGamepad then
					UpdateStickSwitch(Input.Position.X)
				end
			end))
			Connections:Add(UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
				if StickGamepad == Gamepad then
					StickGamepad = nil
					StickArmed = false
				end
			end))
			Connections:Add(UserInputService.InputChanged:Connect(function(Input: InputObject, GameProcessed: boolean)
				if GameProcessed or Input.UserInputType ~= Enum.UserInputType.MouseWheel then
					return
				end

				local Minimum, Maximum = CameraController:GetCombatZoomLimits()
				CombatZoomDistance = math.clamp(CombatZoomDistance - Input.Position.Z * 1.25, Minimum, Maximum)
			end))
			Connections:Add(enemyLocked:GetAttributeChangedSignal("Died"):Connect(function()
				Unlock()
			end))

			Connections:Add(enemyLocked:GetAttributeChangedSignal("Downed"):Connect(function()
				Unlock()
			end))

			local highlight = Instance.new("Highlight")
			highlight.Name = "LockHighlight"
			highlight.FillTransparency = 1
			highlight.OutlineColor = Color3.fromRGB(244, 0, 0)
			highlight.OutlineTransparency = 0.25
			highlight.Parent = enemyLocked

			Character:SetAttribute("LockedOnEnemy", true)
			Player:SetAttribute("MouseLocked", false)

			Camera.CameraType = Enum.CameraType.Scriptable
			CursorController:SetEnabled(false)

			RunService:BindToRenderStep(
				"LockCameraRenderStep",
				Enum.RenderPriority.Camera.Value + 1,
				function(dt: number)
					if
						not Character.Parent
						or Player:GetAttribute("InDialog")
						or not enemyLocked
						or not enemyLocked.Parent
						or not enemyLocked.PrimaryPart
						or Character:GetAttribute("Died")
						or Character:GetAttribute("Meditating")
						or Character:GetAttribute("RealmTeleporting")
						or Character:GetAttribute("CameraCutscene")
						or Water.BlocksActions(Character)
						or enemyLocked:GetAttribute("Died")
						or enemyLocked:GetAttribute("Downed")
						or not LayerUtil.CanLocalPlayerSee(enemyLocked)
						or workspace.CurrentCamera ~= Camera
					then
						Unlock()
						return
					end

					local MouseUnlocked = CameraController:IsMouseUnlocked()
					if not IsSwitchBlocked() then
						UpdateMouseSwitch(dt)
					else
						MouseSwipe = 0
					end
					UpdateGuardSwitch()
					if not enemyLocked or not enemyLocked.PrimaryPart then
						return
					end

					UserInputService.MouseBehavior = if MouseUnlocked
						then Enum.MouseBehavior.Default
						else Enum.MouseBehavior.LockCenter
					CursorController:SetEnabled(MouseUnlocked)

					local PlayerFocus = RootPart.Position + Vector3.new(0, 1.2, 0)
					local EnemyFocus = enemyLocked.PrimaryPart.Position + Vector3.new(0, 1, 0)
					local Difference = EnemyFocus - PlayerFocus
					if Difference.Magnitude > 65 then
						Unlock()
						return
					end

					local FlatDirection = Difference * Vector3.new(1, 0, 1)
					if FlatDirection.Magnitude < 0.001 then
						return
					end

					local Facing = CFrame.lookAt(PlayerFocus, PlayerFocus + FlatDirection)
					local Alpha = 1 - math.exp(-10 * math.max(dt, 0))
					SmoothedZoomDistance += (CombatZoomDistance - SmoothedZoomDistance) * Alpha
					local DesiredPosition = (Facing * CFrame.new(
						2.15 * CameraController:GetShoulderSide(),
						1.8,
						SmoothedZoomDistance
					)).Position
					DesiredPosition = CameraController:GetCollisionSafePosition(PlayerFocus, DesiredPosition)
					SmoothedCameraPosition = CameraController:GetCollisionSafePosition(
						PlayerFocus,
						OrbitToward(PlayerFocus, SmoothedCameraPosition, DesiredPosition, Alpha)
					)
					SmoothedFocus = SmoothedFocus:Lerp(PlayerFocus:Lerp(EnemyFocus, 0.45), Alpha)
					if (SmoothedFocus - SmoothedCameraPosition).Magnitude > 0.001 then
						Camera.CFrame = IntroCutsceneController:ApplyCameraSway(
							CFrame.lookAt(SmoothedCameraPosition, SmoothedFocus),
							dt
						)
						Camera.Focus = CFrame.new(SmoothedFocus)
					end

					if HorseConfig.IsMounted(Character) then
						return
					end
					if PreviousAutoRotate == nil then
						PreviousAutoRotate = Humanoid.AutoRotate
					end

					if PreviousAutoRotate
						and not Character:GetAttribute("Ragdoll")
						and not Character:GetAttribute("PostureBreak")
						and not Character:GetAttribute("HeavyDeflect")
						and not RootPart:FindFirstChild("HeavyDeflectRotation")
						and not Character:GetAttribute("Climbing")
					then
						local GuardDirection = GuardFacingController:GetDirection(Character)
						Humanoid.AutoRotate = false
						RootPart.CFrame = RootPart.CFrame:Lerp(
							CFrame.lookAt(RootPart.Position, RootPart.Position + (GuardDirection or FlatDirection)),
							1 - math.exp(-(if GuardDirection then 32 else 15) * math.max(dt, 0))
						)
					end
				end
			)
		end,

		[false] = function()
			Unlock()
		end,
	}

	if LockStatus[not Character:GetAttribute("LockedOnEnemy")] then
		LockStatus[not Character:GetAttribute("LockedOnEnemy")]()
	end
end

LockOn.keys = { Enum.KeyCode.T }

DeviceController:BindAction("LockOn", LockOn.callback, "LockOn", UDim2.fromScale(0.175, 0.2))

function LockOn.Start()
	Character:GetAttributeChangedSignal("BowEquipped"):Connect(function()
		if Character:GetAttribute("BowEquipped") then
			Unlock()
		end
	end)

	Character:GetAttributeChangedSignal("CameraCutscene"):Connect(function()
		if Character:GetAttribute("CameraCutscene") then
			Unlock()
		end
	end)

	local RemovingConnection: RBXScriptConnection? = nil
	RemovingConnection = Player.CharacterRemoving:Connect(function(RemovingCharacter: Model)
		if RemovingCharacter == Character then
			Unlock()
			if RemovingConnection then
				RemovingConnection:Disconnect()
			end
		end
	end)
end

return LockOn
