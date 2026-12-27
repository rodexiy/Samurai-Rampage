local ContextActionService = game:GetService("ContextActionService")
local GamepadService = game:GetService("GamepadService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- The gamepad inputs of the inventory. InventoryFocusController keeps what they act on.
local InventoryGamepadController = Knit.CreateController({ Name = "InventoryGamepadController" })
local PRIORITY = Enum.ContextActionPriority.High.Value + 30
local REPEAT_DELAY = 0.32
local REPEAT_INTERVAL = 0.09
-- Values change faster the longer the direction is held.
local FAST_REPEATS = 12
local FAST_AMOUNT = 5
local STICK_PRESS = 0.55
local STICK_RELEASE = 0.35
local STICK_REST = 0.2
local AXIS_HOLD = 1.4
local PAD_DIRECTIONS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.DPadUp] = Vector2.new(0, -1),
	[Enum.KeyCode.DPadDown] = Vector2.new(0, 1),
	[Enum.KeyCode.DPadLeft] = Vector2.new(-1, 0),
	[Enum.KeyCode.DPadRight] = Vector2.new(1, 0),
}

local CursorController
local InventoryController
local InventoryDragController
local InventoryFocusController
local InventoryModalController
local MainMenu: ScreenGui
local Connection: RBXScriptConnection? = nil
local PreviousSelection: GuiObject? = nil
local PadKey: Enum.KeyCode? = nil
local StickDirection = Vector2.zero
local Held = Vector2.zero
local NextRepeat = 0
local Repeats = 0
-- Sticks already tilted when the menu opens keep going to the character until they rest, so it can stop.
local Tilted: { [Enum.KeyCode]: boolean } = {}
-- Buttons pressed here, whose release belongs here too.
local Pressed: { [Enum.KeyCode]: boolean } = {}

local function IsActive(): boolean
	return Connection ~= nil
end

-- Something else on the screen, like the "Next" button of a tutorial, is using the gamepad.
local function IsSelectionElsewhere(): boolean
	local Selected = GuiService.SelectedObject
	return Selected ~= nil and not Selected:IsDescendantOf(MainMenu)
end

local function Step(Direction: Vector2)
	local Amount = if Repeats >= FAST_REPEATS then FAST_AMOUNT else 1
	InventoryFocusController:Move(Direction, Amount)
end

local function GetDirection(): Vector2
	return if PadKey then PAD_DIRECTIONS[PadKey] else StickDirection
end

local function UpdateDirection()
	local Direction = GetDirection()
	if Direction == Held then
		return
	end

	Held = Direction
	Repeats = 0
	NextRepeat = os.clock() + REPEAT_DELAY
	if Direction ~= Vector2.zero then
		Step(Direction)
	end
end

local function Update(DeltaTime: number)
	if Held ~= Vector2.zero and os.clock() >= NextRepeat then
		Repeats += 1
		NextRepeat = os.clock() + REPEAT_INTERVAL
		Step(Held)
	end
	InventoryFocusController:Update(DeltaTime)
end

local function ReleaseInputs()
	PadKey = nil
	StickDirection = Vector2.zero
	Held = Vector2.zero
end

local function SetActive(Active: boolean)
	if Active == IsActive() then
		return
	end

	if Active then
		PreviousSelection = GuiService.SelectedObject
		GuiService.SelectedObject = nil
		if GamepadService.GamepadCursorEnabled then
			GamepadService:DisableGamepadCursor()
		end
		InventoryFocusController:SetActive(true)
		Connection = RunService.PreRender:Connect(Update)
	else
		(Connection :: RBXScriptConnection):Disconnect()
		Connection = nil
		ReleaseInputs()
		InventoryDragController:Cancel()
		InventoryFocusController:SetActive(false)
		if PreviousSelection and PreviousSelection.Parent and not GuiService.SelectedObject then
			GuiService.SelectedObject = PreviousSelection
		end
		PreviousSelection = nil
	end
	CursorController:SetHiddenByFocus(Active)
end

local function Refresh()
	SetActive(InventoryController:IsOpen() and not GuiService.MenuIsOpen
		and not UserInputService:GetFocusedTextBox()
		and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad)
end

local function OnSelectionChanged()
	local Selected = GuiService.SelectedObject
	if not IsActive() or not Selected then
		return
	end

	if Selected:IsDescendantOf(MainMenu) then
		GuiService.SelectedObject = nil
	else
		ReleaseInputs()
	end
end

-- Runs Press when the button goes down, and keeps its release from reaching the game.
local function BindButton(Name: string, Press: (Key: Enum.KeyCode) -> boolean, ...: Enum.KeyCode)
	ContextActionService:BindActionAtPriority(Name, function(
		_: string, State: Enum.UserInputState, Input: InputObject
	): Enum.ContextActionResult
		local Key = Input.KeyCode
		if State ~= Enum.UserInputState.Begin then
			local Handled = Pressed[Key]
			if State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
				Pressed[Key] = nil
			end
			return if Handled then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
		end

		if not IsActive() or IsSelectionElsewhere() or not Press(Key) then
			return Enum.ContextActionResult.Pass
		end
		Pressed[Key] = true
		return Enum.ContextActionResult.Sink
	end, false, PRIORITY, ...)
end

local function SelectPressed(): boolean
	if InventoryFocusController:IsHolding() then
		InventoryFocusController:Place()
	else
		InventoryFocusController:Activate()
	end
	return true
end

local function BackPressed(): boolean
	if InventoryModalController:IsOpen() then
		InventoryModalController:Cancel()
	elseif InventoryFocusController:IsHolding() then
		InventoryFocusController:CancelHold()
	elseif InventoryController:GetSelected() then
		InventoryFocusController:CloseDetails()
	else
		return false
	end
	return true
end

local function DetailsPressed(): boolean
	if not InventoryModalController:IsOpen() and not InventoryFocusController:IsHolding() then
		InventoryFocusController:ShowDetails()
	end
	return true
end

-- With an item in hand the shoulder buttons rotate it; otherwise they change the tab.
local function ShoulderPressed(Key: Enum.KeyCode): boolean
	if InventoryFocusController:IsHolding() then
		InventoryFocusController:Rotate()
	elseif not InventoryModalController:IsOpen() then
		InventoryController:CycleTab(if Key == Enum.KeyCode.ButtonL1 then -1 else 1)
	end
	return true
end

local function PadInput(_: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if not IsActive() or IsSelectionElsewhere() then
		return Enum.ContextActionResult.Pass
	end

	if State == Enum.UserInputState.Begin then
		PadKey = Input.KeyCode
	elseif PadKey == Input.KeyCode then
		PadKey = nil
	end
	UpdateDirection()
	return Enum.ContextActionResult.Sink
end

local function TrackStick(Tilt: Vector2)
	local Magnitude = Tilt.Magnitude
	if Magnitude < (if StickDirection == Vector2.zero then STICK_PRESS else STICK_RELEASE) then
		StickDirection = Vector2.zero
	-- Keeps the current axis until the other one clearly wins, so diagonals don't flicker.
	elseif math.abs(Tilt.X) * (if StickDirection.X ~= 0 then AXIS_HOLD else 1)
		> math.abs(Tilt.Y) * (if StickDirection.Y ~= 0 then AXIS_HOLD else 1) then
		StickDirection = Vector2.new(math.sign(Tilt.X), 0)
	else
		StickDirection = Vector2.new(0, -math.sign(Tilt.Y))
	end
	UpdateDirection()
end

local function StickInput(_: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	local Released = State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel
	local Tilt = if Released then Vector2.zero else Vector2.new(Input.Position.X, Input.Position.Y)
	local WasTilted = Tilted[Input.KeyCode]
	if not IsActive() or IsSelectionElsewhere() or WasTilted then
		Tilted[Input.KeyCode] = (not IsActive() or WasTilted) and Tilt.Magnitude > STICK_REST
		return Enum.ContextActionResult.Pass
	end

	if Input.KeyCode == Enum.KeyCode.Thumbstick1 then
		TrackStick(Tilt)
	end
	return Enum.ContextActionResult.Sink
end

function InventoryGamepadController.KnitInit()
	CursorController = Knit.GetController("CursorController")
	InventoryController = Knit.GetController("InventoryController")
	InventoryDragController = Knit.GetController("InventoryDragController")
	InventoryFocusController = Knit.GetController("InventoryFocusController")
	InventoryModalController = Knit.GetController("InventoryModalController")
end

function InventoryGamepadController.KnitStart()
	local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local Menus = PlayerGui:WaitForChild("Menu") :: ScreenGui
	MainMenu = (
		PlayerGui:FindFirstChild("MainMenu")
		or Menus:FindFirstChild("MainMenu")
		or PlayerGui:WaitForChild("MainMenu")
	) :: ScreenGui
	InventoryFocusController:Configure(MainMenu)

	MainMenu:GetPropertyChangedSignal("Enabled"):Connect(Refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		InventoryDragController:CancelForInputMode(UserInputService.PreferredInput == Enum.PreferredInput.Gamepad)
		Refresh()
	end)
	GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(Refresh)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(OnSelectionChanged)
	UserInputService.TextBoxFocused:Connect(Refresh)
	UserInputService.TextBoxFocusReleased:Connect(Refresh)
	UserInputService.WindowFocusReleased:Connect(ReleaseInputs)
	UserInputService.GamepadDisconnected:Connect(ReleaseInputs)

	BindButton("InventorySelect", SelectPressed, Enum.KeyCode.ButtonA)
	BindButton("InventoryBack", BackPressed, Enum.KeyCode.ButtonB)
	BindButton("InventoryDetails", DetailsPressed, Enum.KeyCode.ButtonY)
	BindButton("InventoryShoulders", ShoulderPressed, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
	ContextActionService:BindActionAtPriority("InventoryPad", PadInput, false, PRIORITY,
		Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight)
	ContextActionService:BindActionAtPriority(
		"InventorySticks", StickInput, false, PRIORITY, Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2
	)
	Refresh()
end

return InventoryGamepadController
