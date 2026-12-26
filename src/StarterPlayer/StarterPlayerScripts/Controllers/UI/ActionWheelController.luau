local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local ActionWheelController = Knit.CreateController({ Name = "ActionWheelController" })
local Player = Players.LocalPlayer
local DEADZONE = 0.25
local PRIORITY = Enum.ContextActionPriority.High.Value + 20
local FAN_TWEEN = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local CLOSED_ROTATION = -135
local CLOSED_BUTTON_SCALE = 0.05
local SELECTED_COLOR = Color3.fromRGB(223, 190, 119)
local ACTIVE_COLOR = Color3.fromRGB(122, 91, 43)

-- Icon is what the slice shows: a picture, or the name of an emote.
type Action = {
	Name: string,
	Enabled: boolean,
	Rotation: number,
	Slice: ImageLabel,
	Icon: ImageLabel | TextLabel,
	Color: Color3,
	IconColor: Color3,
}
-- One wheel: the actions, or the emotes the Emote action opens in its place.
type Page = {
	Frame: Frame,
	CloseScale: UIScale,
	Actions: { Action },
	-- Slices with nothing on them.
	Empty: { { Slice: ImageLabel, Rotation: number } },
	Revision: number,
}

local ActionNames = {
	Inventory = true,
	Meditate = true,
	Horse = true,
	Crafting = true,
	DeathStare = true,
	Shop = true,
	Settings = true,
	Emote = true,
}
local MenuNames = { Inventory = "MainMenu", Crafting = "Crafting", Shop = "Store", Settings = "Settings" }
local EmoteNames = { Bow = true, Laugh = true, Shy = true, Sitting = true }
local EMPTY_TRANSPARENCY = 0.45
local MainPage: Page
local EmotePage: Page? = nil
local Current: Page
local Tweens: { [Instance]: Tween } = {}
local MenuController
local HotbarController
local PlaceController
local HorseService
local DeviceController
local EmoteController
local Wheel: ScreenGui
local Selected: Action? = nil
local Gamepad: Enum.UserInputType? = nil
local PreviousGuiSelection: GuiObject? = nil
local Opened = false
local OpeningMode: Enum.PreferredInput?
local ConfirmInput: InputObject?
-- The mouse went down on the page shown: letting go of the click that opened it picks nothing.
local Pressed = false
local Ready = false

local function Animate(Object: Instance, Properties: { [string]: any }, Info: TweenInfo?)
	if Tweens[Object] then
		Tweens[Object]:Cancel()
	end

	local Tween = TweenService:Create(Object, Info or FAN_TWEEN, Properties)
	Tweens[Object] = Tween
	Tween.Completed:Once(function()
		if Tweens[Object] == Tween then
			Tweens[Object] = nil
		end
	end)
	Tween:Play()
end

local function GetIconFade(Action: Action, Transparency: number): { [string]: any }
	return if Action.Icon:IsA("TextLabel") then { TextTransparency = Transparency } else { ImageTransparency = Transparency }
end

local function SetIconColor(Action: Action, Color: Color3)
	if Action.Icon:IsA("TextLabel") then
		Action.Icon.TextColor3 = Color
	else
		Action.Icon.ImageColor3 = Color
	end
end

local function RefreshActionColors()
	local HorseSpawned = Player:GetAttribute("HorseSpawned") == true
	local Character = Player.Character
	local EgoActive = Character ~= nil and Character:GetAttribute("EgoActive") == true

	for _, Entry in Current.Actions do
		local Active = (Entry.Name == "Horse" and HorseSpawned) or (Entry.Name == "DeathStare" and EgoActive)
		local Highlighted = Entry == Selected
		Entry.Slice.ImageColor3 = if Highlighted then SELECTED_COLOR elseif Active then ACTIVE_COLOR else Entry.Color
		SetIconColor(Entry, if Active and not Highlighted then SELECTED_COLOR else Entry.IconColor)
	end
end

local function SetSelected(Action: Action?)
	if Selected ~= Action then
		Selected = Action
		RefreshActionColors()
		if Action then
			Knit.GetController("HapticsController"):Play("UIHover")
		end
	end
end

local function SelectDirection(Direction: Vector2)
	if Direction.Magnitude <= DEADZONE then
		SetSelected(nil)
		return
	end

	-- Authored slices point up at Rotation = 0 and rotate clockwise.
	local Angle = math.deg(math.atan2(Direction.X, -Direction.Y))
	local Nearest: Action? = nil
	local Distance = math.huge
	for _, Action in Current.Actions do
		local Difference = math.abs((Angle - Action.Rotation + 180) % 360 - 180)
		if Difference < Distance then
			Distance, Nearest = Difference, Action
		end
	end
	SetSelected(Nearest)
end

local function SelectMouse()
	local Inset = if Wheel.IgnoreGuiInset then Vector2.zero else GuiService:GetGuiInset()
	local Background = Current.Frame
	local Offset = UserInputService:GetMouseLocation() - Inset - Background.AbsolutePosition - Background.AbsoluteSize / 2
	local Radius = math.min(Background.AbsoluteSize.X, Background.AbsoluteSize.Y) / 2
	if Radius <= 0 or Offset.Magnitude > Radius then
		SetSelected(nil)
		return
	end

	SelectDirection(Offset / Radius)
end

function ActionWheelController:IsOpen(): boolean
	return Opened
end

function ActionWheelController:GetTutorialTarget(Name: string): GuiObject?
	if Opened then
		for _, Action in Current.Actions do
			if Action.Name == Name then
				return Action.Icon
			end
		end
	end
	return nil
end

local function CanOpen(): boolean
	local Character = Player.Character
	if not Ready or not Wheel.Enabled or not Character or workspace:GetAttribute("InMainMenu")
		or Player:GetAttribute("EditingMobileControls")
		or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen
		or Player:GetAttribute("InIntroCutscene") or Player:GetAttribute("InDialog") then
		return false
	end

	for _, Attribute in { "Died", "Downed", "Ragdoll", "RealmEditing", "RealmTeleporting", "CameraCutscene", "InWater" } do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	local Menus = Wheel.Parent.Parent:FindFirstChild("Menu")
	local Dialog = Menus and Menus:FindFirstChild("Dialog") :: ScreenGui?
	return not Dialog or not Dialog.Enabled
end

local function IsEnabled(Name: string): boolean
	if Current == EmotePage then
		return true
	elseif Name == "Emote" then
		return EmotePage ~= nil and EmoteController:CanPlay()
	elseif Name == "DeathStare" then
		return Knit.GetController("EgoController"):CanUse()
	end
	return Name ~= "Shop" or not PlaceController:IsArena()
end

-- Fans the slices of the page out from the one that points down and to the left.
local function ShowPage(Page: Page)
	Current = Page
	Page.Revision += 1
	Page.Frame.Visible = true
	Selected = nil
	Pressed = false
	RefreshActionColors()

	Animate(Page.CloseScale, { Scale = 1 })
	for _, Entry in Page.Actions do
		Entry.Enabled = IsEnabled(Entry.Name)
		Entry.Slice.Rotation = CLOSED_ROTATION
		Entry.Icon.Rotation = -CLOSED_ROTATION
		Animate(Entry.Slice, { Rotation = Entry.Rotation, ImageTransparency = if Entry.Enabled then 0 else 0.45 })

		local Shown = GetIconFade(Entry, if Entry.Enabled then 0 else 0.65)
		Shown.Rotation = -Entry.Rotation
		Animate(Entry.Icon, Shown)
	end
	for _, Entry in Page.Empty do
		Entry.Slice.Rotation = CLOSED_ROTATION
		Animate(Entry.Slice, { Rotation = Entry.Rotation, ImageTransparency = EMPTY_TRANSPARENCY })
	end
end

local function HidePage(Page: Page)
	Page.Revision += 1
	local Revision = Page.Revision

	Animate(Page.CloseScale, { Scale = CLOSED_BUTTON_SCALE })
	for _, Entry in Page.Actions do
		Animate(Entry.Slice, { Rotation = CLOSED_ROTATION, ImageTransparency = 1 })

		local Hidden = GetIconFade(Entry, 1)
		Hidden.Rotation = -CLOSED_ROTATION
		Animate(Entry.Icon, Hidden)
	end
	for _, Entry in Page.Empty do
		Animate(Entry.Slice, { Rotation = CLOSED_ROTATION, ImageTransparency = 1 })
	end
	task.delay(FAN_TWEEN.Time, function()
		if Page.Revision == Revision then
			Page.Frame.Visible = false
		end
	end)
end

local function ConfirmAction(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		ActionWheelController:Close(true)
	end

	return Enum.ContextActionResult.Sink
end

-- The wheel stays open on the emotes. On a gamepad nothing is held anymore: A, or L1 again, picks one.
local function ShowEmotes(Page: Page)
	SetSelected(nil)
	HidePage(Current)
	ShowPage(Page)
	if Gamepad then
		ContextActionService:BindActionAtPriority("ActionWheelConfirm", ConfirmAction, false, PRIORITY, Enum.KeyCode.ButtonA)
	end
end

function ActionWheelController:Close(Confirm: boolean?)
	if not Opened then
		return
	end

	local Action = if Confirm and CanOpen() then Selected else nil
	if Action then
		Knit.GetController("HapticsController"):Play("UIClick")
	end
	if Action and Action.Name == "Emote" and Action.Enabled and EmotePage then
		ShowEmotes(EmotePage)
		return
	end

	local Page = Current
	Opened = false
	OpeningMode = nil
	Gamepad = nil
	ConfirmInput = nil
	Player:SetAttribute("ActionWheelOpen", false)
	ContextActionService:UnbindAction("ActionWheelStick")
	ContextActionService:UnbindAction("ActionWheelCancel")
	ContextActionService:UnbindAction("ActionWheelConfirm")
	if PreviousGuiSelection and PreviousGuiSelection.Parent then
		GuiService.SelectedObject = PreviousGuiSelection
	end
	PreviousGuiSelection = nil
	SetSelected(nil)
	HidePage(Page)

	if Action and Action.Enabled and CanOpen() then
		local MenuName = MenuNames[Action.Name]
		if Page == EmotePage then
			EmoteController:Play(Action.Name)
		elseif MenuName then
			MenuController:OpenMenu(MenuName)
		elseif Action.Name == "Horse" then
			HorseService.Request:Fire("Toggle")
		elseif Action.Name == "DeathStare" then
			Knit.GetController("EgoController"):Toggle()
		elseif Action.Name == "Meditate" then
			local Character = Player.Character
			local Client = Character and Character:FindFirstChild("Client")
			if Client and Client:FindFirstChild("InputController") then
				local InputController = require(Players.LocalPlayer.Character.Client.InputController)
				InputController.Caller("Meditate", Enum.UserInputState.Begin)
			end
		end
	end
end

local function StickAction(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	-- Letting the stick go back to the center keeps the last choice, so releasing L1 afterwards still confirms it.
	local Direction = Vector2.new(Input.Position.X, -Input.Position.Y)
	if Input.UserInputType == Gamepad and State ~= Enum.UserInputState.End and State ~= Enum.UserInputState.Cancel
		and Direction.Magnitude > DEADZONE then
		SelectDirection(Direction)
	end

	return Enum.ContextActionResult.Sink
end

local function CancelAction(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		ActionWheelController:Close()
	end

	return Enum.ContextActionResult.Sink
end

function ActionWheelController:Open(InputGamepad: Enum.UserInputType?)
	if Opened or not CanOpen() then
		return
	end

	HotbarController:CancelSlotSelection()
	Knit.GetController("ConsoleHotbarController"):Close()
	Opened = true
	OpeningMode = if InputGamepad then Enum.PreferredInput.Gamepad else UserInputService.PreferredInput
	Gamepad = InputGamepad
	Player:SetAttribute("ActionWheelOpen", true)
	PreviousGuiSelection = GuiService.SelectedObject
	GuiService.SelectedObject = nil
	ShowPage(MainPage)

	ContextActionService:BindActionAtPriority("ActionWheelCancel", CancelAction, false, PRIORITY, Enum.KeyCode.ButtonB)
	if Gamepad then
		ContextActionService:BindActionAtPriority("ActionWheelStick", StickAction, false, PRIORITY, Enum.KeyCode.Thumbstick2)
		for _, Input in UserInputService:GetGamepadState(Gamepad) do
			if Input.KeyCode == Enum.KeyCode.Thumbstick2 then
				StickAction("ActionWheelStick", Enum.UserInputState.Change, Input)
			end
		end
	end
end

local function ToggleAction(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		if Input.KeyCode == Enum.KeyCode.Tab then
			if UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen then
				return Enum.ContextActionResult.Pass
			end
			if not Opened and MenuController:CloseActiveInterface(Wheel) then
				return Enum.ContextActionResult.Sink
			end
		end

		if Opened and Gamepad == Input.UserInputType and Input.KeyCode == Enum.KeyCode.ButtonL1 then
			ConfirmInput = Input
			-- On the emotes, letting go of this press picks one.
			return Enum.ContextActionResult.Sink
		elseif Opened then
			ActionWheelController:Close()
		else
			ActionWheelController:Open(if Input.KeyCode == Enum.KeyCode.ButtonL1 then Input.UserInputType else nil)
			if Opened and Gamepad then
				ConfirmInput = Input
			end
		end
	elseif Input.KeyCode == Enum.KeyCode.ButtonL1 and Gamepad == Input.UserInputType then
		if State == Enum.UserInputState.End and ConfirmInput == Input then
			ConfirmInput = nil
			ActionWheelController:Close(table.find(UserInputService:GetConnectedGamepads(), Input.UserInputType) ~= nil)
		elseif State == Enum.UserInputState.Cancel then
			ActionWheelController:Close()
		end
	end

	return Enum.ContextActionResult.Sink
end

local function BindSlice(Page: Page, Slice: ImageLabel)
	local Icon = (Slice:FindFirstChild("Icon") or Slice:FindFirstChild("Label")) :: ImageLabel | TextLabel
	local Button = Slice:FindFirstChildWhichIsA("GuiButton")
	local Action: Action = {
		Name = Slice.Name, Enabled = false,
		Rotation = Slice.Rotation, Slice = Slice, Icon = Icon,
		Color = Slice.ImageColor3,
		IconColor = if Icon:IsA("TextLabel") then Icon.TextColor3 else Icon.ImageColor3,
	}
	table.insert(Page.Actions, Action)
	if Button then
		Button.Selectable = false
		Button.Activated:Connect(function()
			if Opened and not Gamepad then
				SetSelected(Action)
				ActionWheelController:Close(Action.Enabled)
			end
		end)
	end
end

-- A wheel built in the Studio; Names are the slices of it that do something.
local function BindPage(Frame: Frame, Names: { [string]: boolean }): Page
	local Close = Frame:WaitForChild("Close") :: ImageButton
	local CloseScale = Close:FindFirstChildWhichIsA("UIScale") or Instance.new("UIScale")
	CloseScale.Scale = CLOSED_BUTTON_SCALE
	CloseScale.Parent = Close
	Close.Selectable = false
	MenuController:BindCloseButton(Close, function()
		ActionWheelController:Close()
	end)

	local Page: Page = { Frame = Frame, CloseScale = CloseScale, Actions = {}, Empty = {}, Revision = 0 }
	Frame.Visible = false
	for _, Slice in Frame:GetChildren() do
		if not Slice:IsA("ImageLabel") then
			continue
		elseif Names[Slice.Name] then
			BindSlice(Page, Slice)
		else
			table.insert(Page.Empty, { Slice = Slice, Rotation = Slice.Rotation })
		end
	end
	return Page
end

function ActionWheelController.KnitInit()
	MenuController = Knit.GetController("MenuController")
	HotbarController = Knit.GetController("HotbarController")
	PlaceController = Knit.GetController("PlaceController")
	HorseService = Knit.GetService("HorseService")
	DeviceController = Knit.GetController("DeviceController")
	EmoteController = Knit.GetController("EmoteController")
end

function ActionWheelController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	local Hud = PlayerGui:WaitForChild("Hud") :: ScreenGui
	Wheel = Hud:WaitForChild("ActionUI") :: ScreenGui
	Wheel.DisplayOrder = 30
	Wheel.Enabled = true
	if not Wheel:FindFirstChild("Enabler") then
		local Enabler = Instance.new("BoolValue")
		Enabler.Name = "Enabler"
		Enabler.Parent = Wheel
	end

	MainPage = BindPage(Wheel:WaitForChild("Background") :: Frame, ActionNames)
	local EmoteFrame = Wheel:FindFirstChild("Emotes") :: Frame?
	EmotePage = if EmoteFrame then BindPage(EmoteFrame, EmoteNames) else nil
	Current = MainPage
	Player:GetAttributeChangedSignal("HorseSpawned"):Connect(RefreshActionColors)
	RefreshActionColors()

	DeviceController:BindAction("ActionWheel", function(State: Enum.UserInputState)
		if State ~= Enum.UserInputState.Begin then
			return
		end

		if Opened then
			ActionWheelController:Close()
		else
			ActionWheelController:Open()
		end
	end, "Actions", UDim2.fromScale(0.1, 0.475), true)

	UserInputService.InputChanged:Connect(function(Input: InputObject)
		if Opened and not Gamepad and Input.UserInputType == Enum.UserInputType.MouseMovement
			and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			SelectMouse()
		end
	end)
	UserInputService.InputBegan:Connect(function(Input: InputObject)
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then
			Pressed = Opened
		end
	end)
	UserInputService.InputEnded:Connect(function(Input: InputObject, Processed: boolean)
		if Opened and Pressed and not Gamepad and not Processed and Input.UserInputType == Enum.UserInputType.MouseButton1 then
			SelectMouse()
			ActionWheelController:Close(true)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if Opened and UserInputService.PreferredInput ~= OpeningMode then
			ActionWheelController:Close()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		ActionWheelController:Close()
	end)
	UserInputService.GamepadDisconnected:Connect(function(InputType: Enum.UserInputType)
		if Gamepad == InputType then
			ActionWheelController:Close()
		end
	end)
	GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(function()
		if GuiService.MenuIsOpen then
			ActionWheelController:Close()
		end
	end)
	Wheel:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Wheel.Enabled then
			ActionWheelController:Close()
		end
	end)
	Player.CharacterRemoving:Connect(function()
		ActionWheelController:Close()
	end)
	for _, Attribute in { "InDialog", "InIntroCutscene" } do
		Player:GetAttributeChangedSignal(Attribute):Connect(function()
			if Player:GetAttribute(Attribute) then
				ActionWheelController:Close()
			end
		end)
	end
	local function BindCharacter(Character: Model)
		Character:GetAttributeChangedSignal("EgoActive"):Connect(RefreshActionColors)

		for _, Attribute in { "Died", "Downed", "Ragdoll", "RealmEditing", "RealmTeleporting", "CameraCutscene", "InWater" } do
			Character:GetAttributeChangedSignal(Attribute):Connect(function()
				if Character:GetAttribute(Attribute) then
					ActionWheelController:Close()
				end
			end)
		end
	end
	Player.CharacterAdded:Connect(BindCharacter)
	if Player.Character then
		BindCharacter(Player.Character)
	end

	Ready = true
	ContextActionService:BindActionAtPriority("ActionWheelToggle", ToggleAction, false, PRIORITY, Enum.KeyCode.Tab, Enum.KeyCode.ButtonL1)
end

return ActionWheelController
