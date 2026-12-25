local ContextActionService = game:GetService("ContextActionService")
local GamepadService = game:GetService("GamepadService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local InputMode = require(ReplicatedStorage.Shared.InputMode)

local RealmFreecamController = Knit.CreateController({ Name = "RealmFreecamController" })
local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()
local Stopped = Instance.new("BindableEvent")
RealmFreecamController.Stopped = Stopped.Event

local ACTION = "MentalRealmFreecam"
local RENDER = "MentalRealmFreecam"
local NORMAL_SPEED = 64
local SHIFT_BOOST = 3
-- Two fingers move the camera as if they held the ground, at the distance of what is in the middle of the screen.
-- That distance is kept in this range, so the camera neither crawls next to a wall nor flies off facing the sky
local PAN_DISTANCE = NumberRange.new(16, 160)
local PINCH_SPEED = 1.5
local Keys: { [Enum.KeyCode]: boolean } = {}
local LookTouch: InputObject? = nil
-- Fingers on the world, not on the UI: one looks around, two move the camera
local Touches: { InputObject } = {}
local TouchMiddle, TouchSpread = Vector2.zero, 0
local PanDelta, PinchDelta = Vector2.zero, 0
local StudsPerPixel = 0
local MouseDelta = Vector2.zero
local MoveStick, LookStick = Vector2.zero, Vector2.zero
local TriggerUp, TriggerDown = 0, 0
local AxisSources: { [Enum.KeyCode]: Enum.UserInputType } = {}
local Gizmo
local Looking = false
local CursorController, Pointer

type CameraState = {
	Realm: Model,
	Character: Model,
	Camera: Camera,
	CameraType: Enum.CameraType,
	Subject: Instance?,
	Frame: CFrame,
	Focus: CFrame,
	FieldOfView: number,
	MouseBehavior: Enum.MouseBehavior,
	MouseIconEnabled: boolean,
	MouseIcon: string,
	Cutscene: any,
	Controls: any,
	ControlsEnabled: boolean,
	Position: Vector3,
	Pitch: number,
	Yaw: number,
}

local State: CameraState? = nil

function RealmFreecamController.ClampPosition(Realm: Model, Position: Vector3): Vector3
	local Center = Realm:GetAttribute("TerrainCenter")
	local Size = Realm:GetAttribute("TerrainSize")
	if typeof(Center) ~= "Vector3" or typeof(Size) ~= "Vector3" then
		return Position
	end

	local Half = Size / 2 + Vector3.new(128, 256, 128)
	return Position:Max(Center - Half):Min(Center + Half)
end

function RealmFreecamController:IsActive(): boolean
	return State ~= nil
end

local function SetGamepadAxis(Key: Enum.KeyCode, Position: Vector3)
	if Key == Enum.KeyCode.Thumbstick1 then
		MoveStick = if Position.Magnitude > 0.15 then Vector2.new(Position.X, Position.Y) else Vector2.zero
	elseif Key == Enum.KeyCode.Thumbstick2 then
		LookStick = if Position.Magnitude > 0.15 then Vector2.new(Position.X, Position.Y) else Vector2.zero
	elseif Key == Enum.KeyCode.ButtonR2 then
		TriggerUp = if Position.Z > 0.15 then Position.Z else 0
	elseif Key == Enum.KeyCode.ButtonL2 then
		TriggerDown = if Position.Z > 0.15 then Position.Z else 0
	end
end

local function ClearGamepadAxes(Gamepad: Enum.UserInputType?)
	for Key, Owner in AxisSources do
		if not Gamepad or Owner == Gamepad then
			AxisSources[Key] = nil
			SetGamepadAxis(Key, Vector3.zero)
		end
	end
end

local function ResetInput()
	table.clear(Keys)
	MouseDelta = Vector2.zero
	ClearGamepadAxes()
	Looking = false
	LookTouch = nil
	table.clear(Touches)
	PanDelta, PinchDelta = Vector2.zero, 0
end

function RealmFreecamController:Stop()
	local Previous = State
	if not Previous then
		return
	end

	State = nil
	RunService:UnbindFromRenderStep(RENDER)
	ContextActionService:UnbindAction(ACTION)
	ResetInput()

	Previous.Character:SetAttribute("RealmEditing", false)
	Previous.Character:SetAttribute("CameraCutscene", Previous.Cutscene)
	if Previous.ControlsEnabled then
		Previous.Controls:Enable()
	end
	if workspace.CurrentCamera == Previous.Camera then
		Previous.Camera.CFrame = Previous.Frame
		Previous.Camera.Focus = Previous.Focus
		Previous.Camera.FieldOfView = Previous.FieldOfView
		Previous.Camera.CameraSubject = Previous.Subject
		Previous.Camera.CameraType = Previous.CameraType
	end
	UserInputService.MouseBehavior = Previous.MouseBehavior
	CursorController:SetEnabled(Previous.MouseIconEnabled)
	Mouse.Icon = Previous.MouseIcon
	Stopped:Fire()
end

local function SetFrame(Frame: CFrame)
	if not State then
		return
	end

	State.Position = RealmFreecamController.ClampPosition(State.Realm, Frame.Position)
	State.Pitch, State.Yaw = Frame:ToOrientation()
end

function RealmFreecamController:FocusPlayer()
	if not State or not State.Character.PrimaryPart then
		return
	end

	local Position = State.Character.PrimaryPart.Position
	SetFrame(CFrame.lookAt(Position + Vector3.new(0, 18, 28), Position))
end

local function Axis(Positive: Enum.KeyCode, Negative: Enum.KeyCode): number
	return (if Keys[Positive] then 1 else 0) - (if Keys[Negative] then 1 else 0)
end

local function GetTouchGesture(): (Vector2, number)
	local First = Vector2.new(Touches[1].Position.X, Touches[1].Position.Y)
	local Second = Vector2.new(Touches[2].Position.X, Touches[2].Position.Y)

	return (First + Second) / 2, (First - Second).Magnitude
end

-- How far the world in the middle of the screen moves per pixel
local function GetStudsPerPixel(Current: CameraState): number
	local Params = RaycastParams.new()
	Params.FilterDescendantsInstances = { Current.Character }
	local View = Current.Camera.CFrame
	local Hit = workspace:Raycast(View.Position, View.LookVector * PAN_DISTANCE.Max, Params)
	local Distance = math.max(if Hit then Hit.Distance else PAN_DISTANCE.Max, PAN_DISTANCE.Min)

	return 2 * Distance * math.tan(math.rad(Current.Camera.FieldOfView) / 2) / Current.Camera.ViewportSize.Y
end

local function TouchBegan(Current: CameraState, Input: InputObject)
	if #Touches >= 2 then
		return
	end

	table.insert(Touches, Input)
	if #Touches == 2 then
		LookTouch = nil
		TouchMiddle, TouchSpread = GetTouchGesture()
		StudsPerPixel = GetStudsPerPixel(Current)
	elseif Input.Position.X > Current.Camera.ViewportSize.X * 0.4 then
		LookTouch = Input
	end
end

local function TouchMoved(Input: InputObject)
	if #Touches < 2 or not table.find(Touches, Input) then
		return
	end

	local Middle, Spread = GetTouchGesture()
	PanDelta += Middle - TouchMiddle
	PinchDelta += Spread - TouchSpread
	TouchMiddle, TouchSpread = Middle, Spread
end

-- Dragging slides the camera over the ground at the same height, pinching moves it along its view
local function TakeTouchMovement(Yaw: number, Frame: CFrame): Vector3
	local Pan = CFrame.fromOrientation(0, Yaw, 0):VectorToWorldSpace(Vector3.new(-PanDelta.X, 0, -PanDelta.Y))
	local Movement = (Pan + Frame.LookVector * PinchDelta * PINCH_SPEED) * StudsPerPixel
	PanDelta, PinchDelta = Vector2.zero, 0

	return Movement
end

local function Step(DeltaTime: number)
	local Current = State
	if not Current then
		return
	end
	if Player.Character ~= Current.Character or not Current.Realm.Parent or workspace.CurrentCamera ~= Current.Camera then
		RealmFreecamController:Stop()
		return
	end

	local Focused = GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() ~= nil
	-- While the gamepad drives a menu (virtual cursor or UI selection), its sticks and triggers leave the camera alone.
	local NavigatingUi = Pointer:IsNavigatingUi()
	if NavigatingUi or Focused then
		ClearGamepadAxes()
	end
	if Gizmo:IsDragging() then
		MouseDelta = Vector2.zero
		PanDelta, PinchDelta = Vector2.zero, 0
	end
	local Look = if NavigatingUi then Vector2.zero else LookStick
	local Delta = MouseDelta * 0.003 + Look * math.min(DeltaTime, 0.1) * Vector2.new(2, -2)
	MouseDelta = Vector2.zero
	if not Focused then
		Current.Pitch = math.clamp(Current.Pitch - Delta.Y, math.rad(-85), math.rad(85))
		Current.Yaw -= Delta.X
	end

	local Frame = CFrame.fromOrientation(Current.Pitch, Current.Yaw, 0)
	local Movement = Vector3.zero
	local Stick = if NavigatingUi then Vector2.zero else MoveStick
	local Triggers = if NavigatingUi then 0 else TriggerUp - TriggerDown
	if not Focused then
		Movement = Vector3.new(Axis(Enum.KeyCode.D, Enum.KeyCode.A) + Stick.X,
			Axis(Enum.KeyCode.E, Enum.KeyCode.Q) + Triggers,
			Axis(Enum.KeyCode.S, Enum.KeyCode.W) - Stick.Y)
	end
	if Movement.Magnitude > 1 then
		Movement = Movement.Unit
	end
	local Boost = if Keys[Enum.KeyCode.LeftShift] or Keys[Enum.KeyCode.RightShift] then SHIFT_BOOST else 1
	local WorldMovement = Frame:VectorToWorldSpace(Vector3.new(Movement.X, 0, Movement.Z)) + Vector3.yAxis * Movement.Y
	Current.Position = RealmFreecamController.ClampPosition(Current.Realm, Current.Position
		+ WorldMovement * NORMAL_SPEED * Boost * math.min(DeltaTime, 0.1) + TakeTouchMovement(Current.Yaw, Frame))
	Current.Camera.CameraType = Enum.CameraType.Scriptable
	Current.Camera.CFrame = CFrame.new(Current.Position) * Frame
	Current.Camera.Focus = Current.Camera.CFrame * CFrame.new(0, 0, -32)
	UserInputService.MouseBehavior = if Looking then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default
	CursorController:SetEnabled(true)
	Mouse.Icon = ""
end

local function InputAction(_Name: string, InputState: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if not State then
		return Enum.ContextActionResult.Pass
	end
	local Pressed = InputState == Enum.UserInputState.Begin
	local Released = InputState == Enum.UserInputState.End or InputState == Enum.UserInputState.Cancel
	if Released then
		Keys[Input.KeyCode] = nil
	elseif Pressed and not UserInputService:GetFocusedTextBox() then
		Keys[Input.KeyCode] = true
	end
	if Input.UserInputType == Enum.UserInputType.MouseButton2 then
		Looking = Pressed or (Looking and not Released)
	end

	return if UserInputService:GetFocusedTextBox() then Enum.ContextActionResult.Pass else Enum.ContextActionResult.Sink
end

function RealmFreecamController:Start(Realm: Model): boolean
	if State then
		return true
	end

	local Character = Player.Character
	local Camera = workspace.CurrentCamera
	if not Character or not Character.PrimaryPart or not Camera or Character:GetAttribute("CameraCutscene") then
		return false
	end
	local PlayerModule = require(Players.LocalPlayer.PlayerScripts:WaitForChild("PlayerModule") :: ModuleScript)
	local Controls = PlayerModule:GetControls()
	local Pitch, Yaw = Camera.CFrame:ToOrientation()
	local CameraController = Knit.GetController("CameraController")
	State = {
		Realm = Realm, Character = Character, Camera = Camera,
		CameraType = Camera.CameraType, Subject = Camera.CameraSubject,
		Frame = Camera.CFrame, Focus = Camera.Focus, FieldOfView = CameraController:GetBaseFieldOfView(Camera),
		MouseBehavior = UserInputService.MouseBehavior, MouseIconEnabled = CursorController:IsEnabled(),
		MouseIcon = Mouse.Icon,
		Cutscene = Character:GetAttribute("CameraCutscene"), Controls = Controls,
		ControlsEnabled = Controls.controlsEnabled ~= false,
		Position = Camera.CFrame.Position, Pitch = Pitch, Yaw = Yaw,
	}
	ResetInput()
	Controls:Disable()
	Character:SetAttribute("RealmEditing", true)
	Character:SetAttribute("CameraCutscene", true)
	Camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	CursorController:SetEnabled(true)
	Mouse.Icon = ""
	self:FocusPlayer()

	ContextActionService:BindActionAtPriority(ACTION, InputAction, false, Enum.ContextActionPriority.High.Value + 100,
		Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Q, Enum.KeyCode.E,
		Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift,
		Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl,
		Enum.UserInputType.MouseButton2)
	RunService:BindToRenderStep(RENDER, Enum.RenderPriority.Last.Value + 1, Step)

	return true
end

function RealmFreecamController.KnitInit()
	CursorController = Knit.GetController("CursorController")
	Pointer = Knit.GetController("RealmPointerController")
	Gizmo = Knit.GetController("RealmGizmoController")
end

function RealmFreecamController.KnitStart()
	UserInputService.InputBegan:Connect(function(Input: InputObject, Processed: boolean)
		if State and not Processed and not Gizmo:IsDragging() and not GuiService.MenuIsOpen
			and Input.UserInputType == Enum.UserInputType.Touch then
			TouchBegan(State, Input)
		end
	end)
	UserInputService.InputChanged:Connect(function(Input: InputObject)
		if not State then
			return
		end
		if (Input.UserInputType == Enum.UserInputType.MouseMovement and Looking) or Input == LookTouch then
			MouseDelta += Vector2.new(Input.Delta.X, Input.Delta.Y)
		elseif Input.UserInputType == Enum.UserInputType.Touch then
			TouchMoved(Input)
		elseif InputMode.IsGamepad(Input.UserInputType) and Pointer:IsGamepad()
			and not Pointer:IsNavigatingUi() and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox() then
			local Key = Input.KeyCode
			if Key == Enum.KeyCode.Thumbstick1 or Key == Enum.KeyCode.Thumbstick2
				or Key == Enum.KeyCode.ButtonL2 or Key == Enum.KeyCode.ButtonR2 then
				if Input.Position.Magnitude > 0.15 or AxisSources[Key] == Input.UserInputType then
					AxisSources[Key] = Input.UserInputType
					SetGamepadAxis(Key, Input.Position)
				end
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(Input: InputObject)
		if AxisSources[Input.KeyCode] == Input.UserInputType then
			AxisSources[Input.KeyCode] = nil
			SetGamepadAxis(Input.KeyCode, Vector3.zero)
		end
		if Input == LookTouch then
			LookTouch = nil
		end

		local Index = table.find(Touches, Input)
		if Index then
			table.remove(Touches, Index)
		end
	end)
	Gizmo.Began:Connect(function()
		LookTouch = nil
		table.clear(Touches)
		PanDelta, PinchDelta = Vector2.zero, 0
	end)
	UserInputService.WindowFocusReleased:Connect(ResetInput)
	GuiService.MenuOpened:Connect(ResetInput)
	UserInputService.TextBoxFocused:Connect(ResetInput)
	UserInputService.GamepadDisconnected:Connect(ClearGamepadAxes)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if not Pointer:IsGamepad() then
			ClearGamepadAxes()
		elseif #Touches > 0 then
			LookTouch = nil
			table.clear(Touches)
			PanDelta, PinchDelta = Vector2.zero, 0
		end
	end)
	local function ClearOnNavigation()
		if Pointer:IsNavigatingUi() then
			ClearGamepadAxes()
		end
	end
	GamepadService:GetPropertyChangedSignal("GamepadCursorEnabled"):Connect(ClearOnNavigation)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(ClearOnNavigation)
end

return RealmFreecamController
