local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local LightLoader = require(ReplicatedStorage.Shared.LightLoader)
local Localization = require(ReplicatedStorage.Shared.Localization)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)
local Toggle = require(ReplicatedStorage.Shared.UIComponents.Toggle)
local Slider = require(ReplicatedStorage.Shared.UIComponents.Slider)
local Carousel = require(ReplicatedStorage.Shared.UIComponents.Carousel)
local Dropdown = require(ReplicatedStorage.Shared.UIComponents.Dropdown)
local SettingsLayout = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.UI.SettingsController.SettingsLayout)
local Page = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.UI.SettingsController.Page)
local KeybindPage = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.UI.SettingsController.KeybindPage)

-- The full-screen settings menu. Tabs switch with L1/R1 or Q/E, rows move with the d-pad or
-- left stick, and every change shows at once and reaches the server shortly after.
local SettingsController = Knit.CreateController({
	Name = "SettingsController",
})

type Row = {
	Spec: Page.RowSpec,
	Control: Theme.Control,
	View: SettingsLayout.Row,
}
type Direction = "Up" | "Down" | "Left" | "Right"

local MENU_NAME = "Settings"
local INPUT_PRIORITY = Enum.ContextActionPriority.High.Value + 20
local SEND_DELAY = 0.35
local REPEAT_DELAY = 0.4
local REPEAT_INTERVAL = 0.08
local STICK_THRESHOLD = 0.55
local RESET_CONFIRM_TIME = 3

local MOVE_INPUTS: { [Enum.KeyCode]: Direction } = {
	[Enum.KeyCode.DPadUp] = "Up",
	[Enum.KeyCode.DPadDown] = "Down",
	[Enum.KeyCode.DPadLeft] = "Left",
	[Enum.KeyCode.DPadRight] = "Right",
	[Enum.KeyCode.Up] = "Up",
	[Enum.KeyCode.Down] = "Down",
	[Enum.KeyCode.Left] = "Left",
	[Enum.KeyCode.Right] = "Right",
}

local Player = Players.LocalPlayer
local SettingsService
local MenuController
local InputGlyphController
local LocalizationController

local Layout: SettingsLayout.Layout
local Pages: { Page.Page } = {}
local VisibleTabs: { Page.Page } = {}
local TabButtons: { TextButton } = {}
local TabIndex = 1
local Rows: { Row } = {}
local RowConnections: { RBXScriptConnection } = {}
local Focus = 0
local Pending: { [string]: SettingsConfig.Value } = {}
local SendScheduled = false
local HeldDirection: Direction? = nil
local RepeatToken = 0
local ResetArmedUntil = 0

local function GetDevice(): SettingsConfig.Device
	return InputGlyphController:GetDevice()
end

local function IsGamepad(): boolean
	return GetDevice() == "Gamepad"
end

local function SendPending()
	SendScheduled = false
	for Key, Value in Pending do
		SettingsService.SetSetting:Fire(Key, Value)
	end
	table.clear(Pending)
end

-- Applies a setting at once on this client and sends it to the server after a short pause,
-- so dragging a slider sends one update instead of dozens.
function SettingsController:SetSetting(Key: string, Value: SettingsConfig.Value)
	local Sanitized = SettingsConfig.Sanitize(Key, Value)
	if Sanitized == nil then
		return
	end

	Player:SetAttribute(Key, Sanitized)
	Pending[Key] = Sanitized
	if not SendScheduled then
		SendScheduled = true
		task.delay(SEND_DELAY, SendPending)
	end
end

function SettingsController:GetSetting(Key: string): SettingsConfig.Value?
	return SettingsConfig.Read(Player, Key)
end

local function CreateControl(Setting: SettingsConfig.Setting): Theme.Control
	local Value = SettingsConfig.Read(Player, Setting.Key)
	local function OnChanged(NewValue: SettingsConfig.Value)
		SettingsController:SetSetting(Setting.Key, NewValue)
	end

	if Setting.Kind == "Toggle" then
		return Toggle.new(Value == true, OnChanged)
	elseif Setting.Kind == "Slider" then
		return Slider.new({
			Value = Value :: number,
			Min = Setting.Min or 0,
			Max = Setting.Max or 100,
			Step = Setting.Step or 1,
			Suffix = string.upper(Setting.Suffix or ""),
		}, OnChanged)
	end

	local Options: { SettingsConfig.Option } = {}
	for Index, Option in Setting.Options or {} do
		Options[Index] = { Value = Option.Value, Label = Localization.Upper(Option.Label) }
	end

	local Props = { Value = Value :: string, Options = Options }
	if Setting.Kind == "Carousel" then
		return Carousel.new(Props, OnChanged)
	end

	return Dropdown.new(Props, OnChanged)
end

-- A tab of SettingsConfig as a menu page.
local function CreateSettingsPage(Tab: SettingsConfig.Tab): Page.Page
	local function Shows(Device: SettingsConfig.Device): boolean
		for _, Setting in Tab.Settings do
			if SettingsConfig.IsShownOn(Setting, Device) then
				return true
			end
		end

		return false
	end

	local function Build(Device: SettingsConfig.Device): { Page.RowSpec }
		local Specs: { Page.RowSpec } = {}
		for _, Setting in Tab.Settings do
			if not SettingsConfig.IsShownOn(Setting, Device) then
				continue
			end

			table.insert(Specs, {
				Label = Setting.Label,
				Description = Setting.Description,
				Control = CreateControl(Setting),
				Watch = Setting.Key,
				Read = function(): SettingsConfig.Value?
					return SettingsConfig.Read(Player, Setting.Key)
				end,
				Reset = function()
					SettingsController:SetSetting(Setting.Key, Setting.Default)
				end,
			})
		end

		return Specs
	end

	return { Label = Tab.Label, Shows = Shows, Build = Build }
end

local function GetFocusedRow(): Row?
	return Rows[Focus]
end

local function ScrollIntoView(View: SettingsLayout.Row)
	local List = Layout.List
	local Top = View.Button.AbsolutePosition.Y - List.AbsolutePosition.Y + List.CanvasPosition.Y
	local Bottom = Top + View.Button.AbsoluteSize.Y
	local Height = List.AbsoluteSize.Y
	local Margin = 12

	if Top - Margin < List.CanvasPosition.Y then
		List.CanvasPosition = Vector2.new(0, math.max(Top - Margin, 0))
	elseif Bottom + Margin > List.CanvasPosition.Y + Height then
		List.CanvasPosition = Vector2.new(0, Bottom + Margin - Height)
	end
end

local function SetFocus(Index: number)
	local Previous = GetFocusedRow()
	Focus = if #Rows == 0 then 0 else math.clamp(Index, 0, #Rows)

	local Current = GetFocusedRow()
	if Previous == Current then
		return
	end

	if Previous then
		if Previous.Control.Cancel then
			Previous.Control:Cancel()
		end
		if Previous.Control.SetFocused then
			Previous.Control:SetFocused(false)
		end
		SettingsLayout.SetRowFocused(Previous.View, false)
	end
	if Current then
		if Current.Control.SetFocused then
			Current.Control:SetFocused(true)
		end
		SettingsLayout.SetRowFocused(Current.View, true)
		ScrollIntoView(Current.View)
	end
end

local function ClearRows()
	KeybindPage.StopCapture()
	for _, Connection in RowConnections do
		Connection:Disconnect()
	end
	table.clear(RowConnections)

	for _, Row in Rows do
		Row.View.Button:Destroy()
	end
	table.clear(Rows)
	Focus = 0
end

local function AddRow(Spec: Page.RowSpec, Direction: number)
	local Index = #Rows + 1
	local View = SettingsLayout.CreateRow(Layout, Spec.Label, Spec.Description, Index)
	SettingsLayout.PlayRowIn(View, Index, Direction)
	local Control = Spec.Control
	SettingsLayout.AttachControl(View, Control.Instance)

	local Row: Row = { Spec = Spec, Control = Control, View = View }
	table.insert(Rows, Row)

	View.Button.MouseEnter:Connect(function()
		if not IsGamepad() then
			SetFocus(Index)
		end
	end)
	View.Button.Activated:Connect(function()
		SetFocus(Index)
		if Control.Activate then
			Control:Activate()
		end
	end)
	if Spec.Watch then
		table.insert(RowConnections, Player:GetAttributeChangedSignal(Spec.Watch):Connect(function()
			Control:Set(Spec.Read())
		end))
	end
end

-- Direction is the way the player moved between tabs, so the new rows slide in from that side.
local function BuildRows(Direction: number)
	ClearRows()
	Layout.List.CanvasPosition = Vector2.zero

	local Tab = VisibleTabs[TabIndex]
	if not Tab then
		return
	end

	for _, Spec in Tab.Build(GetDevice()) do
		AddRow(Spec, Direction)
	end

	if IsGamepad() then
		SetFocus(1)
	end
end

local function SetIcon(Slot: GuiObject, Input: Enum.KeyCode?)
	for _, Child in Slot:GetChildren() do
		Child:Destroy()
	end

	if Input and GetDevice() ~= "Touch" then
		InputGlyphController:CreateIcon(Input, SettingsLayout.IconSize).Parent = Slot
	end
end

local function AddHint(Text: string, Inputs: { ControlBindings.Input }, Order: number)
	local Hint = SettingsLayout.CreateHint(Layout, Text, Order)
	for Index, Input in Inputs do
		local Icon = InputGlyphController:CreateIcon(Input, SettingsLayout.IconSize)
		Icon.LayoutOrder = Index
		Icon.Parent = Hint
	end
end

local function BuildIcons()
	local Gamepad = IsGamepad()
	local Keyboard = GetDevice() == "Keyboard"
	SetIcon(Layout.PreviousTabIcon, if Gamepad then Enum.KeyCode.ButtonL1 elseif Keyboard then Enum.KeyCode.Q else nil)
	SetIcon(Layout.NextTabIcon, if Gamepad then Enum.KeyCode.ButtonR1 elseif Keyboard then Enum.KeyCode.E else nil)
	SetIcon(Layout.CloseIcon, if Gamepad then Enum.KeyCode.ButtonB else nil)
	SetIcon(Layout.ResetIcon, if Gamepad then Enum.KeyCode.ButtonY else nil)
end

-- The footer hints of the open tab: its own when it has them, otherwise the usual gamepad ones.
local function BuildHints()
	for _, Child in Layout.Hints:GetChildren() do
		if Child:IsA("GuiObject") then
			Child:Destroy()
		end
	end

	local Tab = VisibleTabs[TabIndex]
	if Tab and Tab.Hints then
		for Order, Hint in Tab.Hints(GetDevice()) do
			AddHint(Hint.Text, Hint.Inputs, Order)
		end
	elseif IsGamepad() then
		AddHint("Move", { "DPadVertical" }, 1)
		AddHint("Change", { "DPadHorizontal" }, 2)
		AddHint("Select", { Enum.KeyCode.ButtonA }, 3)
	end
end

local function SelectTab(Index: number, Animate: boolean)
	local Previous = TabIndex
	TabIndex = math.clamp(Index, 1, math.max(#VisibleTabs, 1))
	for ButtonIndex, Button in TabButtons do
		SettingsLayout.SetTabSelected(Button, ButtonIndex == TabIndex)
	end

	local Direction = if not Animate or TabIndex == Previous then 0 else math.sign(TabIndex - Previous)
	ResetArmedUntil = 0
	BuildRows(Direction)
	BuildHints()
	if Animate then
		SettingsLayout.PlayPageTransition(Layout, Direction)
	end
	task.defer(SettingsLayout.MoveIndicator, Layout, TabButtons[TabIndex], Animate)
end

local function SwitchTab(Direction: number)
	local Count = #VisibleTabs
	if Count > 0 then
		SelectTab((TabIndex - 1 + Direction) % Count + 1, true)
	end
end

-- Rebuilds the tabs that have settings for the current device, keeping the open tab when it still shows.
local function BuildTabs()
	local Current = VisibleTabs[TabIndex]
	for _, Button in TabButtons do
		Button:Destroy()
	end
	table.clear(TabButtons)
	table.clear(VisibleTabs)

	local Device = GetDevice()
	for _, Tab in Pages do
		if not Tab.Shows(Device) then
			continue
		end

		table.insert(VisibleTabs, Tab)
		local Index = #VisibleTabs
		local Button = SettingsLayout.CreateTab(Layout, Tab.Label, Index)
		Button.Activated:Connect(function()
			SelectTab(Index, true)
		end)
		table.insert(TabButtons, Button)
	end

	SelectTab(Current and table.find(VisibleTabs, Current) or 1, false)
end

local function Refresh()
	local PreviousFocus = Focus
	BuildIcons()
	BuildTabs()

	-- Keep the focused row when the device or a setting like Button Prompts rebuilds the menu.
	if PreviousFocus > 0 and IsGamepad() then
		SetFocus(PreviousFocus)
	end
end

local function ResetTab()
	if os.clock() > ResetArmedUntil then
		ResetArmedUntil = os.clock() + RESET_CONFIRM_TIME
		Layout.ResetLabel.Text = "PRESS AGAIN TO RESET"
		Layout.ResetLabel.TextColor3 = Theme.Accent
		task.delay(RESET_CONFIRM_TIME, function()
			if os.clock() >= ResetArmedUntil then
				Layout.ResetLabel.Text = "RESET TAB"
				Layout.ResetLabel.TextColor3 = Theme.Text
			end
		end)
		return
	end

	ResetArmedUntil = 0
	Layout.ResetLabel.Text = "RESET TAB"
	Layout.ResetLabel.TextColor3 = Theme.Text
	local Tab = VisibleTabs[TabIndex]
	if Tab and Tab.Reset then
		Tab.Reset(GetDevice())
	end
	for _, Row in Rows do
		if Row.Spec.Reset then
			Row.Spec.Reset()
		end
		Row.Control:Set(Row.Spec.Read())
	end
end

local function Move(Direction: Direction)
	local Row = GetFocusedRow()
	if Direction == "Up" or Direction == "Down" then
		local Sign = if Direction == "Down" then 1 else -1
		if Row and Row.Control.Navigate and Row.Control:Navigate(Sign) then
			return
		end
		SetFocus(if Focus == 0 then 1 else math.clamp(Focus + Sign, 1, #Rows))
	elseif Row then
		Row.Control:Step(if Direction == "Right" then 1 else -1)
	end
end

-- Repeats a held direction until it is released or another one is pressed.
local function ScheduleRepeat(Token: number, Delay: number)
	task.delay(Delay, function()
		if Token == RepeatToken and HeldDirection and Layout.Gui.Enabled then
			Move(HeldDirection)
			ScheduleRepeat(Token, REPEAT_INTERVAL)
		end
	end)
end

local function Hold(Direction: Direction?)
	if Direction == HeldDirection then
		return
	end

	HeldDirection = Direction
	RepeatToken += 1
	if Direction then
		Move(Direction)
		ScheduleRepeat(RepeatToken, REPEAT_DELAY)
	end
end

local function GetStickDirection(Position: Vector3): Direction?
	if math.abs(Position.Y) >= math.abs(Position.X) and math.abs(Position.Y) > STICK_THRESHOLD then
		return if Position.Y > 0 then "Up" else "Down"
	elseif math.abs(Position.X) > STICK_THRESHOLD then
		return if Position.X > 0 then "Right" else "Left"
	end

	return nil
end

local function MoveInput(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	-- While a keybind waits for an input, every press belongs to it.
	if KeybindPage.IsCapturing() then
		return Enum.ContextActionResult.Sink
	end

	if Input.KeyCode == Enum.KeyCode.Thumbstick1 then
		Hold(if State == Enum.UserInputState.Change then GetStickDirection(Input.Position) else nil)
	elseif State == Enum.UserInputState.Begin then
		Hold(MOVE_INPUTS[Input.KeyCode])
	elseif MOVE_INPUTS[Input.KeyCode] == HeldDirection then
		Hold(nil)
	end

	return Enum.ContextActionResult.Sink
end

local function TabInput(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	-- While a keybind waits for an input, every press belongs to it.
	if KeybindPage.IsCapturing() then
		return Enum.ContextActionResult.Sink
	end

	if State == Enum.UserInputState.Begin then
		local Previous = Input.KeyCode == Enum.KeyCode.ButtonL1 or Input.KeyCode == Enum.KeyCode.Q
		SwitchTab(if Previous then -1 else 1)
	end

	return Enum.ContextActionResult.Sink
end

local function ConfirmInput(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	-- While a keybind waits for an input, every press belongs to it.
	if KeybindPage.IsCapturing() then
		return Enum.ContextActionResult.Sink
	end

	local Row = GetFocusedRow()
	if State == Enum.UserInputState.Begin and Row and Row.Control.Activate then
		Row.Control:Activate()
	end

	return Enum.ContextActionResult.Sink
end

local function ResetInput(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	-- While a keybind waits for an input, every press belongs to it.
	if KeybindPage.IsCapturing() then
		return Enum.ContextActionResult.Sink
	end

	if State == Enum.UserInputState.Begin then
		ResetTab()
	end

	return Enum.ContextActionResult.Sink
end

-- The back button first closes an open dropdown; otherwise the menu controller closes the menu.
local function BackInput(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	-- While a keybind waits for an input, every press belongs to it.
	if KeybindPage.IsCapturing() then
		return Enum.ContextActionResult.Sink
	end

	local Row = GetFocusedRow()
	if State == Enum.UserInputState.Begin and Row and Row.Control.Cancel and Row.Control:Cancel() then
		return Enum.ContextActionResult.Sink
	end

	return Enum.ContextActionResult.Pass
end

local function BindInputs()
	local Moves = { Enum.KeyCode.Thumbstick1 }
	for KeyCode in MOVE_INPUTS do
		table.insert(Moves, KeyCode)
	end

	ContextActionService:BindActionAtPriority("SettingsMove", MoveInput, false, INPUT_PRIORITY, table.unpack(Moves))
	ContextActionService:BindActionAtPriority(
		"SettingsTab", TabInput, false, INPUT_PRIORITY,
		Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.Q, Enum.KeyCode.E
	)
	ContextActionService:BindActionAtPriority(
		"SettingsConfirm", ConfirmInput, false, INPUT_PRIORITY, Enum.KeyCode.ButtonA, Enum.KeyCode.Return
	)
	ContextActionService:BindActionAtPriority("SettingsReset", ResetInput, false, INPUT_PRIORITY, Enum.KeyCode.ButtonY)
	ContextActionService:BindActionAtPriority("SettingsBack", BackInput, false, INPUT_PRIORITY, Enum.KeyCode.ButtonB)
end

local function UnbindInputs()
	for _, Name in { "SettingsMove", "SettingsTab", "SettingsConfirm", "SettingsReset", "SettingsBack" } do
		ContextActionService:UnbindAction(Name)
	end
	Hold(nil)
end

local function OnEnabledChanged()
	local Open = Layout.Gui.Enabled
	MenuController:SetHudFocus(Open)

	if Open then
		Refresh()
		SettingsLayout.PlayOpen(Layout)
		BindInputs()
		return
	end

	UnbindInputs()
	KeybindPage.StopCapture()
	SetFocus(0)
	if SendScheduled then
		SendPending()
	end
end

local function BindShadows()
	Player:GetAttributeChangedSignal("Shadows"):Connect(LightLoader.ApplyShadows)
	LightLoader.ApplyShadows()
end

function SettingsController.KnitInit()
	SettingsService = Knit.GetService("SettingsService")
	MenuController = Knit.GetController("MenuController")
	InputGlyphController = Knit.GetController("InputGlyphController")
	LocalizationController = Knit.GetController("LocalizationController")
end

function SettingsController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	local Menu = PlayerGui:WaitForChild("Menu") :: ScreenGui

	for _, Tab in SettingsConfig.Tabs do
		table.insert(Pages, CreateSettingsPage(Tab))
	end
	table.insert(Pages, KeybindPage.Create())

	Layout = SettingsLayout.Bind(Menu:WaitForChild(MENU_NAME) :: ScreenGui)
	MenuController:BindCloseButton(Layout.Close, function()
		MenuController:CloseMenu(MENU_NAME)
	end)
	Layout.Reset.Activated:Connect(ResetTab)
	Layout.Gui:GetPropertyChangedSignal("Enabled"):Connect(OnEnabledChanged)
	Layout.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		SettingsLayout.MoveIndicator(Layout, TabButtons[TabIndex], false)
	end)
	LocalizationController.Changed:Connect(function()
		task.defer(SettingsLayout.MoveIndicator, Layout, TabButtons[TabIndex], true)
	end)
	KeybindPage.CaptureChanged:Connect(BuildHints)
	InputGlyphController.Changed:Connect(function()
		if Layout.Gui.Enabled then
			Refresh()
		end
	end)

	BindShadows()
end

return SettingsController
