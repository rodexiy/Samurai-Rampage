local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Knit = require(ReplicatedStorage.Packages.Knit)
local MobileControlLayout = require(ReplicatedStorage.Shared.MobileControlLayout)
local InputMode = require(ReplicatedStorage.Shared.InputMode)
local Validate = require(ReplicatedStorage.Shared.Validate)

local DeviceController = Knit.CreateController({
	Name = "DeviceController",
})

local DeviceChanged = Instance.new("BindableEvent")
DeviceController.DeviceChanged = DeviceChanged.Event

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local Actions = PlayerGui:WaitForChild("Actions", math.huge) :: ScreenGui
local content = Actions:WaitForChild("content") :: GuiObject
local Template = Actions:WaitForChild("Template")
local TUTORIAL_HIGHLIGHT = "TutorialHighlight"

type ActionCallback = (Enum.UserInputState, InputObject?) -> ()
type PersistentAction = {
	Callback: ActionCallback,
	Name: string,
	Position: UDim2,
}

local PersistentActions: { [string]: PersistentAction } = {}
local BoundActions: { [string]: PersistentAction } = {}
local ActionDefinitions: { [string]: { Name: string, Position: UDim2 } } = {}
local PressedActions: { [GuiButton]: { Callback: ActionCallback, Input: InputObject } } = {}
local JumpActions: { [string]: (Enum.UserInputState) -> () } = {}
local JumpButtons: { [GuiButton]: boolean } = setmetatable({}, { __mode = "k" })
local HiddenJumpButtons: { [GuiButton]: boolean } = setmetatable({}, { __mode = "k" })
local TutorialControls = false
local TutorialAction: string?
local PreviousDisplayOrder: number?

local function FinishAction(Button: GuiButton, State: Enum.UserInputState)
	local Press = PressedActions[Button]
	if Press then
		PressedActions[Button] = nil
		Press.Callback(State, Press.Input)
	end
end

local function CanBegin(ActionName: string): boolean
	local Character = Player.Character
	if not Character or not Actions.Enabled or not DeviceController:IsMobile() or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox()
		or Player:GetAttribute("EditingMobileControls") or Character:GetAttribute("RealmEditing")
		or Character:GetAttribute("Died") or Character:GetAttribute("Downed") or Character:GetAttribute("Ragdoll")
		or Character:GetAttribute("RealmTeleporting") or Character:GetAttribute("CameraCutscene")
		or workspace:GetAttribute("InMainMenu") then
		return false
	end

	if TutorialControls and TutorialAction == ActionName then
		return Validate:CanPerformIntroAction(Character, ActionName)
	end
	if Player:GetAttribute("InDialog") or Player:GetAttribute("ConsoleHotbarOpen")
		or (Player:GetAttribute("ActionWheelOpen") and ActionName ~= "ActionWheel") then
		return false
	end
	local Inventory = PlayerGui:FindFirstChild("MainMenu")
	if Inventory and Inventory:IsA("ScreenGui") and Inventory.Enabled then
		return false
	end
	local Menus = PlayerGui:FindFirstChild("Menu")
	if Menus then
		for _, Menu in Menus:GetChildren() do
			if Menu:IsA("ScreenGui") and Menu.Enabled then
				return false
			end
		end
	end

	return Validate:CanPerformIntroAction(Character, ActionName)
end

local function UpdateJumpButton(Button: GuiButton)
	if TutorialControls then
		if Button.Visible then
			HiddenJumpButtons[Button] = true
			Button.Visible = false
		end
	elseif HiddenJumpButtons[Button] then
		HiddenJumpButtons[Button] = nil
		Button.Visible = true
	end
end

local function UpdateActionButton(Button: ImageButton)
	local Highlighted = TutorialControls and Button.Name == TutorialAction
	local Visible = not TutorialControls or Highlighted
	local Highlight = Button:FindFirstChild(TUTORIAL_HIGHLIGHT) :: UIStroke?
	if Highlighted and not Highlight then
		local Outline = ReplicatedStorage.Assets.UIS.MenuTutorial.Shade.Outline
		local Stroke = Outline:FindFirstChildWhichIsA("UIStroke")
		if Stroke then
			Highlight = Stroke:Clone()
			Highlight.Name = TUTORIAL_HIGHLIGHT
			Highlight.Color = Color3.fromRGB(255, 207, 131)
			Highlight.Thickness = 0.07
			Highlight.Parent = Button
		end
	end
	if Highlight then
		Highlight.Enabled = Highlighted
	end

	Button.Visible = Visible
	if not Visible then
		FinishAction(Button, Enum.UserInputState.Cancel)
	end
end

local function BindJumpButton(Object: Instance)
	if not Object:IsA("GuiButton") or Object.Name ~= "JumpButton"
		or not Object:FindFirstAncestor("TouchGui") or JumpButtons[Object] then
		return
	end

	JumpButtons[Object] = true
	Object:GetPropertyChangedSignal("Visible"):Connect(function()
		UpdateJumpButton(Object)
	end)
	UpdateJumpButton(Object)

	Object.InputBegan:Connect(function(Input: InputObject)
		if not DeviceController:IsMobile() then
			return
		end
		if Input.UserInputType ~= Enum.UserInputType.Touch and Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if Player:GetAttribute("EditingMobileControls") then
			return
		end

		local Character = Player.Character
		if not Character or Character:GetAttribute("RealmEditing") then
			return
		end

		for ActionName, Callback in JumpActions do
			if CanBegin(ActionName) then
				Callback(Enum.UserInputState.Begin)
			end
		end
	end)
end

local function CreateButton(ActionName: string, Name: string, Position: UDim2): ImageButton
	local Action = Template:Clone() :: ImageButton
	Action.Name = ActionName
	local Label = Action:WaitForChild("ActionName") :: TextLabel
	Label.Text = Name
	local Size = content.AbsoluteSize
	local SafeArea = MobileControlLayout.GetSafeArea(Size)
	Action.Position = MobileControlLayout.GetDefaultPosition(ActionName, Size, SafeArea) or Position
	Action:SetAttribute("DefaultControlPosition", Position)
	return Action
end

local function ShowPreview(ActionName: string)
	local Definition = ActionDefinitions[ActionName]
	if not Definition or content:FindFirstChild(ActionName) then
		return
	end

	local Action = CreateButton(ActionName, Definition.Name, Definition.Position)
	Action:SetAttribute("ControlPreview", true)
	UpdateActionButton(Action)
	Action.Parent = content
end

local function ReleaseActions()
	local Presses = table.clone(PressedActions)
	table.clear(PressedActions)
	for _, Press in Presses do
		Press.Callback(Enum.UserInputState.Cancel, Press.Input)
	end
end

function DeviceController:ApplyStrokeValue()
	if UserInputService.TouchEnabled then
		task.spawn(function()
			repeat
				task.wait()
			until #PlayerGui:GetDescendants() >= #StarterGui:GetDescendants()

			for _, Stroke: UIStroke in PlayerGui:GetDescendants() do
				if Stroke:IsA("UIStroke") and Stroke.Name ~= TUTORIAL_HIGHLIGHT then
					Stroke.Thickness = Stroke.Thickness / 2
				end
			end
		end)
	end
end

function DeviceController:GetDevice()
	return if self:IsMobile() then "Mobile" else "Desktop"
end

function DeviceController:IsDevice(DeviceName: string)
	return self:GetDevice() == DeviceName
end

function DeviceController:UnbindAction(ActionName: string)
	PersistentActions[ActionName] = nil
	BoundActions[ActionName] = nil

	local Action = content:FindFirstChild(ActionName)
	if Action and not Action:GetAttribute("ControlPreview") then
		FinishAction(Action :: GuiButton, Enum.UserInputState.Cancel)

		Action:Destroy()
	end

	if self:IsMobile() and Player:GetAttribute("EditingMobileControls") then
		ShowPreview(ActionName)
	end
end

function DeviceController:RegisterAction(ActionName: string, Name: string, Position: UDim2)
	ActionDefinitions[ActionName] = { Name = Name, Position = Position }
	if self:IsMobile() and Player:GetAttribute("EditingMobileControls") then
		ShowPreview(ActionName)
	end
end

function DeviceController:GetActionButton(ActionName: string): GuiButton?
	local Button = content:FindFirstChild(ActionName)
	if Button and Button:IsA("GuiButton") and Button.Visible and not Button:GetAttribute("ControlPreview") then
		return Button
	end
	return nil
end

function DeviceController:SetTutorialAction(Active: boolean, ActionName: string?)
	if TutorialControls == Active and TutorialAction == ActionName then
		return
	end

	TutorialControls, TutorialAction = Active, ActionName
	if Active then
		local BaseOrder = PreviousDisplayOrder or Actions.DisplayOrder
		PreviousDisplayOrder = BaseOrder
		local Cutscene = PlayerGui:FindFirstChild("Cutscene")
		if Cutscene and Cutscene:IsA("ScreenGui") then
			Actions.DisplayOrder = math.max(BaseOrder, Cutscene.DisplayOrder + 1)
		end
	elseif PreviousDisplayOrder then
		Actions.DisplayOrder = PreviousDisplayOrder
		PreviousDisplayOrder = nil
	end

	for _, Button in content:GetChildren() do
		if Button:IsA("ImageButton") then
			UpdateActionButton(Button)
		end
	end
	for Button in JumpButtons do
		if Button.Parent then
			UpdateJumpButton(Button)
		end
	end
end

function DeviceController:SetActionLabel(ActionName: string, Name: string)
	local Binding = BoundActions[ActionName]
	if not Binding then
		return
	end

	Binding.Name = Name
	local Action = content:FindFirstChild(ActionName)
	local Label = Action and Action:FindFirstChild("ActionName") :: TextLabel?
	if Label then
		Label.Text = Name
	end
end

function DeviceController:BindJumpAction(ActionName: string, Callback: (Enum.UserInputState) -> ())
	JumpActions[ActionName] = Callback
end

function DeviceController:IsDown(ActionName: string)
	if Player:GetAttribute("EditingMobileControls") then
		return false
	end

	local Button = content:FindFirstChild(ActionName)
	return Button ~= nil and PressedActions[Button :: GuiButton] ~= nil
end

function DeviceController:BindAction(
	ActionName: string,
	callback: ActionCallback,
	Name: string,
	Position: UDim2,
	PersistAcrossCharacters: boolean?
)
	self:RegisterAction(ActionName, Name, Position)
	local Binding: PersistentAction = { Callback = callback, Name = Name, Position = Position }
	BoundActions[ActionName] = Binding
	if PersistAcrossCharacters then
		PersistentActions[ActionName] = Binding
	end

	local Existing = content:FindFirstChild(ActionName)
	if Existing then
		if Existing:GetAttribute("ControlPreview") then
			Existing:Destroy()
		else
			return
		end
	end
	if self:IsMobile() then
		local Action = CreateButton(ActionName, Name, Position)

		Action.InputBegan:Connect(function(Input: InputObject)
			if Input.UserInputType ~= Enum.UserInputType.Touch and Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local Current = BoundActions[ActionName]
			if not Current or PressedActions[Action] or not Action.Visible or not CanBegin(ActionName) then
				return
			end

			PressedActions[Action] = { Callback = Current.Callback, Input = Input }
			Current.Callback(Enum.UserInputState.Begin, Input)
		end)
		Action:GetPropertyChangedSignal("Visible"):Connect(function()
			if not Action.Visible then
				FinishAction(Action, Enum.UserInputState.Cancel)
			end
		end)
		Action.Destroying:Connect(function()
			FinishAction(Action, Enum.UserInputState.Cancel)
		end)

		UpdateActionButton(Action)
		Action.Parent = content
	end
end

function DeviceController:GetInputMode(): InputMode.Mode
	return InputMode.FromPreference(UserInputService.PreferredInput)
end

function DeviceController:IsMobile(): boolean
	return self:GetInputMode() == "Touch"
end

local function ClearButtons()
	ReleaseActions()

	for _, Action in content:GetChildren() do
		if Action:IsA("ImageButton") then
			Action:Destroy()
		end
	end
end

local function RefreshDevice()
	local UsingTouch = DeviceController:IsMobile()
	if UserInputService.TouchEnabled then
		GuiService.TouchControlsEnabled = UsingTouch
	end

	if UsingTouch then
		for ActionName, Binding in table.clone(BoundActions) do
			DeviceController:BindAction(ActionName, Binding.Callback, Binding.Name, Binding.Position)
		end
	else
		ClearButtons()
	end

	DeviceChanged:Fire(DeviceController:GetDevice())
end

function DeviceController.KnitInit()
	DeviceController:ApplyStrokeValue()
end

function DeviceController.KnitStart()
	UserInputService.InputEnded:Connect(function(Input: InputObject)
		for Button, Press in PressedActions do
			if Press.Input == Input then
				local State = if Input.UserInputState == Enum.UserInputState.End and CanBegin(Button.Name)
					then Enum.UserInputState.End else Enum.UserInputState.Cancel
				FinishAction(Button, State)
			end
		end
	end)
	Actions:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Actions.Enabled then
			ReleaseActions()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(ReleaseActions)
	UserInputService.TextBoxFocused:Connect(ReleaseActions)
	GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(function()
		if GuiService.MenuIsOpen then
			ReleaseActions()
		end
	end)
	for _, Attribute in { "ActionWheelOpen", "ConsoleHotbarOpen", "InDialog" } do
		Player:GetAttributeChangedSignal(Attribute):Connect(function()
			for Button in PressedActions do
				if not CanBegin(Button.Name) then
					FinishAction(Button, Enum.UserInputState.Cancel)
				end
			end
		end)
	end

	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(RefreshDevice)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(RefreshDevice)
	PlayerGui.DescendantAdded:Connect(BindJumpButton)
	for _, Button in PlayerGui:QueryDescendants("GuiButton") do
		BindJumpButton(Button)
	end

	Player:GetAttributeChangedSignal("EditingMobileControls"):Connect(function()
		if Player:GetAttribute("EditingMobileControls") and DeviceController:IsMobile() then
			ReleaseActions()
			for ActionName in ActionDefinitions do
				ShowPreview(ActionName)
			end
		else
			for _, Action in content:GetChildren() do
				if Action:GetAttribute("ControlPreview") then
					Action:Destroy()
				end
			end
		end
	end)

	Player.CharacterRemoving:Connect(function()
		table.clear(JumpActions)
		ClearButtons()
		BoundActions = table.clone(PersistentActions)
	end)

	Player.CharacterAdded:Connect(function()
		for ActionName, Binding in PersistentActions do
			DeviceController:BindAction(ActionName, Binding.Callback, Binding.Name, Binding.Position)
		end
	end)

	RefreshDevice()
end

return DeviceController
