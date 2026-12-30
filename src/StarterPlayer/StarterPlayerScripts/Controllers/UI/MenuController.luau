local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Knit = require(ReplicatedStorage.Packages.Knit)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local MenuController = Knit.CreateController({
	Name = "MenuController",
})
-- Fires while any menu is open, each time one opens or closes.
local MenuOpened = Instance.new("BindableEvent")
MenuController.MenuOpened = MenuOpened.Event

local Player = Players.LocalPlayer
local PlayerGui: PlayerGui
local Menus: ScreenGui
local Hud: ScreenGui
local Temporary: ScreenGui?
local EnabledTable = {}
local CursorController
local HotbarController
local InventoryModalController
type CloseBinding = { Callback: () -> (), Order: number }
local CloseBindings: { [GuiButton]: CloseBinding } = setmetatable({}, { __mode = "k" })
local CloseOrder = 0
local CloseInputHandled = false
local HudFocused = false
local FocusedHud: ScreenGui? = nil
local DialogHudFocused = false
local ReadingHudFocused = false
local BuildingMode = false
local BuildHud: ScreenGui?
local SavedHudStates: { [ScreenGui]: boolean } = {}
local HudConnections: { [ScreenGui]: RBXScriptConnection } = {}
local SavedPromptEnabled: boolean?
local CursorMenuOpen = false
local BoundMenus: { [ScreenGui]: RBXScriptConnection } = {}

local StandaloneMenuNames = {
	MainMenu = true,
	BackpackUpgrade = true,
	ClothingShop = true,
}

local TemporaryMenuNames = {
	PrivateServer = true,
	TradingSign = true,
}

local StandaloneHudNames = {
	Compass = true,
	StoryCompass = true,
	Actions = true,
	QuestTargetsGui = true,
}

local function IsStandaloneHud(Gui: Instance): boolean
	return Gui:IsA("ScreenGui") and (StandaloneHudNames[Gui.Name] == true or Gui.Name:sub(1, 6) == "Topbar")
end

local function IsFocusedHud(Gui: ScreenGui): boolean
	if ReadingHudFocused then
		return false
	end
	if DialogHudFocused then
		return Gui.Name == "Tetsu" and Gui.Parent == Hud
	end

	return Gui == FocusedHud or (BuildingMode and Gui.Name == "Alerts" and Gui.Parent == Hud)
end

local function HasHudFocus(): boolean
	return HudFocused or DialogHudFocused or ReadingHudFocused
end

local function FocusHudGui(Gui: ScreenGui)
	if not HasHudFocus() or (Gui.Name == "Reputation" and Gui.Parent == Hud and not ReadingHudFocused) then
		return
	end

	if SavedHudStates[Gui] == nil then
		SavedHudStates[Gui] = Gui.Enabled
		HudConnections[Gui] = Gui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if HasHudFocus() and not IsFocusedHud(Gui) and Gui.Enabled then
				Gui.Enabled = false
			end
		end)
	end

	Gui.Enabled = IsFocusedHud(Gui)
end

local function RefreshHudFocus()
	if not HasHudFocus() then
		for Gui, Connection in HudConnections do
			Connection:Disconnect()
			if Gui.Parent then
				Gui.Enabled = SavedHudStates[Gui]
			end
		end

		table.clear(HudConnections)
		table.clear(SavedHudStates)
		return
	end

	if not Hud or not PlayerGui then
		return
	end

	for _, Gui in Hud:QueryDescendants("ScreenGui") do
		FocusHudGui(Gui)
	end

	for _, Gui in PlayerGui:GetChildren() do
		if IsStandaloneHud(Gui) then
			FocusHudGui(Gui :: ScreenGui)
		end
	end
end

function MenuController:SetHudFocus(Active: boolean, VisibleHud: ScreenGui?)
	HudFocused = Active or BuildingMode
	FocusedHud = if BuildingMode then BuildHud else VisibleHud
	RefreshHudFocus()
end

function MenuController:SetDialogHudFocus(Active: boolean)
	DialogHudFocused = Active
	RefreshHudFocus()
end

function MenuController:SetHudGuiEnabled(Gui: ScreenGui, Enabled: boolean)
	if HasHudFocus() and SavedHudStates[Gui] ~= nil then
		SavedHudStates[Gui] = Enabled
		Gui.Enabled = IsFocusedHud(Gui)
	else
		Gui.Enabled = Enabled
	end
end

function MenuController:GetMenu(MenuName: string): ScreenGui?
	if not Menus then
		return nil
	end

	if MenuName == "Inventory" then
		MenuName = "MainMenu"
	end

	if StandaloneMenuNames[MenuName] then
		return (PlayerGui:FindFirstChild(MenuName) or Menus:FindFirstChild(MenuName)) :: ScreenGui?
	end

	return Menus:FindFirstChild(MenuName) :: ScreenGui?
end

function MenuController:IsCursorMenuOpen(): boolean
	return CursorMenuOpen
end

-- Includes the skill tree, which handles the mouse by itself.
function MenuController:IsAnyMenuOpen(): boolean
	for Menu in BoundMenus do
		if Menu.Enabled then
			return true
		end
	end

	return false
end

local function UpdateMenuState()
	local MenuOpen = false
	CursorMenuOpen = false
	for Menu in BoundMenus do
		if Menu.Enabled then
			MenuOpen = MenuOpen or Menu.Parent ~= Temporary
			-- The skill tree scene releases the cursor and handles its own drag gestures.
			CursorMenuOpen = CursorMenuOpen or Menu.Name ~= "SkillTree"
		end
	end

	if MenuOpen then
		MenuOpened:Fire()
	end

	if BuildingMode or ReadingHudFocused or MenuOpen or Water.BlocksActions(Player.Character) then
		if SavedPromptEnabled == nil then
			SavedPromptEnabled = ProximityPromptService.Enabled
		end

		ProximityPromptService.Enabled = false
	elseif SavedPromptEnabled ~= nil then
		ProximityPromptService.Enabled = SavedPromptEnabled
		SavedPromptEnabled = nil
	end

	CursorController:Refresh()
end

-- Leaves nothing of the HUD on screen, nor any prompt, while the player reads something.
function MenuController:SetReadingHudFocus(Active: boolean)
	ReadingHudFocused = Active
	RefreshHudFocus()
	if Menus then
		UpdateMenuState()
	end
end

function MenuController:SetBuildMode(Active: boolean, VisibleHud: ScreenGui?)
	BuildingMode = Active
	BuildHud = if Active then VisibleHud else nil
	self:SetHudFocus(Active)
	if Menus then
		UpdateMenuState()
	end
end

local function BindMenu(Menu: Instance)
	if not Menu:IsA("ScreenGui") or BoundMenus[Menu] then
		return
	end

	BoundMenus[Menu] = Menu:GetPropertyChangedSignal("Enabled"):Connect(UpdateMenuState)
	UpdateMenuState()
end

local function UnbindMenu(Menu: Instance)
	local Connection = BoundMenus[Menu]
	if Connection then
		Connection:Disconnect()
		BoundMenus[Menu] = nil
		UpdateMenuState()
	end
end

function MenuController:CloseMenu(MenuName: string)
	local Menu = self:GetMenu(MenuName)
	if not Menu then
		return
	end

	if MenuName == "Meditate" then
		local Character = Player.Character
		if Character and Character:GetAttribute("Meditating") then
			local MeditateAction = require(Players.LocalPlayer.Character.Client.Actions.Meditate)
			MeditateAction.Stop()
		end
	end

	HotbarController:CancelSlotSelection()
	Menu.Enabled = false
end

function MenuController:BindCloseButton(Button: GuiButton, Callback: () -> ())
	local Existing = CloseBindings[Button]
	if Existing then
		Existing.Callback = Callback
		return
	end

	CloseOrder += 1
	local Binding: CloseBinding = { Callback = Callback, Order = CloseOrder }
	CloseBindings[Button] = Binding
	Button.Activated:Connect(function()
		Binding.Callback()
	end)
end

local function GetVisibleGui(Object: GuiObject | ScreenGui): ScreenGui?
	if not Object.Parent then
		return nil
	end

	local Gui: ScreenGui? = nil
	local Current: Instance? = Object
	while Current do
		if Current:IsA("GuiObject") and not Current.Visible then
			return nil
		end
		if Current:IsA("ScreenGui") then
			if not Current.Enabled then
				return nil
			end
			Gui = Gui or Current
		end

		Current = Current.Parent
	end
	return Gui
end

function MenuController:CloseActiveInterface(IgnoredGui: ScreenGui?): boolean
	if InventoryModalController and InventoryModalController:IsOpen() then
		InventoryModalController:Cancel()
		return true
	end

	local Selected: CloseBinding? = nil
	local SelectedGui: ScreenGui? = nil
	local DisplayOrder = -math.huge
	for Gui in BoundMenus do
		if Gui ~= IgnoredGui and Gui.Name ~= "Dialog" and Gui.DisplayOrder > DisplayOrder and GetVisibleGui(Gui) then
			SelectedGui = Gui
			DisplayOrder = Gui.DisplayOrder
		end
	end

	for Button, Binding in CloseBindings do
		local Gui = GetVisibleGui(Button)
		if Gui and Gui ~= IgnoredGui and (Gui.DisplayOrder > DisplayOrder
			or (Gui.DisplayOrder == DisplayOrder and (not Selected or Binding.Order > Selected.Order))) then
			Selected = Binding
			SelectedGui = Gui
			DisplayOrder = Gui.DisplayOrder
		end
	end

	local Character = Player.Character
	if (SelectedGui and SelectedGui.Name == "Meditate")
		or (not SelectedGui and Character and Character:GetAttribute("Meditating"))
	then
		self:CloseMenu("Meditate")
	elseif Selected then
		Selected.Callback()
	elseif SelectedGui then
		HotbarController:CancelSlotSelection()
		SelectedGui.Enabled = false
	else
		return false
	end

	return true
end

local function CloseInput(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		if GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end

		CloseInputHandled = MenuController:CloseActiveInterface()
		return if CloseInputHandled then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	elseif CloseInputHandled then
		if State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
			CloseInputHandled = false
		end
		return Enum.ContextActionResult.Sink
	end

	return Enum.ContextActionResult.Pass
end

function MenuController:CloseAllMenus()
	HotbarController:CancelSlotSelection()

	for _, Menu in Menus:GetChildren() do
		if Menu:IsA("ScreenGui") then
			if Menu.Name == "Dialog" then
				continue
			end
			Menu.Enabled = false
		end
	end

	for Name in StandaloneMenuNames do
		local Menu = self:GetMenu(Name)
		if Menu then
			Menu.Enabled = false
		end
	end
end

function MenuController:OpenMenu(MenuName: string, Force: boolean?)
	local Character = Player.Character
	if not Character or Character:GetAttribute("Died") or Water.BlocksActions(Character) or Player:GetAttribute("InIntroCutscene") then
		return
	end
	if Character:GetAttribute("RealmEditing") and (MenuName == "MainMenu" or MenuName == "Inventory" or MenuName == "Meditate") then
		return
	end

	if Character:GetAttribute("Meditating") and not Force then
		return
	end

	local Dialog = Menus:FindFirstChild("Dialog") :: ScreenGui?
	if Dialog and Dialog.Enabled and not Force then
		return
	end

	local Menu = self:GetMenu(MenuName)
	if not Menu then
		return
	end

	Knit.GetController("ActionWheelController"):Close()
	Knit.GetController("ConsoleHotbarController"):Close()
	HotbarController:CancelSlotSelection()

	if Menu.Enabled and not Force then
		self:CloseAllMenus()
		return
	end

	if not Force then
		self:CloseAllMenus()
	end

	Menu.Enabled = true
end

function MenuController:SetHudDefaultEnabled()
	for MenuName, Enabled in pairs(EnabledTable) do
		local Gui = Hud:FindFirstChild(MenuName) :: ScreenGui?
		if Gui then
			Gui.Enabled = MenuName ~= "MainMenuShortcut" and (Enabled or Gui:FindFirstChild("Enabler") ~= nil)
		end
	end
end

function MenuController:DisableHud()
	for _, Menu in Hud:GetChildren() do
		Menu.Enabled = false
	end
end

function MenuController:DisableMenu()
	HotbarController:CancelSlotSelection()

	for _, Menu in Menus:GetChildren() do
		Menu.Enabled = false
	end

	local MainMenu = self:GetMenu("MainMenu")
	if MainMenu then
		MainMenu.Enabled = false
	end
end

function MenuController.KnitInit()
	CursorController = Knit.GetController("CursorController")
	HotbarController = Knit.GetController("HotbarController")
	InventoryModalController = Knit.GetController("InventoryModalController")
end

function MenuController.KnitStart()
	PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	Menus = PlayerGui:WaitForChild("Menu") :: ScreenGui
	Hud = PlayerGui:WaitForChild("Hud") :: ScreenGui
	Temporary = PlayerGui:FindFirstChild("Temporary") :: ScreenGui?

	local Meditate = Menus:WaitForChild("Meditate") :: ScreenGui
	local CloseMeditate = Meditate:WaitForChild("Close") :: GuiButton
	MenuController:BindCloseButton(CloseMeditate, function()
		MenuController:CloseMenu("Meditate")
	end)

	for _, Menu in Menus:GetChildren() do
		BindMenu(Menu)
	end
	for Name in StandaloneMenuNames do
		local Menu = MenuController:GetMenu(Name)
		if Menu then
			BindMenu(Menu)
		end
	end
	Menus.ChildAdded:Connect(BindMenu)
	Menus.ChildRemoved:Connect(UnbindMenu)
	PlayerGui.ChildAdded:Connect(function(Child: Instance)
		if IsStandaloneHud(Child) then
			FocusHudGui(Child :: ScreenGui)
		elseif StandaloneMenuNames[Child.Name] then
			BindMenu(Child)
		end
	end)
	PlayerGui.ChildRemoved:Connect(UnbindMenu)

	if Temporary then
		local function BindTemporaryMenu(Menu: Instance)
			if TemporaryMenuNames[Menu.Name] then
				BindMenu(Menu)
			end
		end
		for _, Menu in Temporary:GetChildren() do
			BindTemporaryMenu(Menu)
		end
		Temporary.ChildAdded:Connect(BindTemporaryMenu)
		Temporary.ChildRemoved:Connect(UnbindMenu)
	end
	UpdateMenuState()

	local function BindWater(Character: Model)
		local function Refresh()
			if Player.Character ~= Character then
				return
			end
			if Water.BlocksActions(Character) then
				MenuController:CloseAllMenus()
			end
			UpdateMenuState()
		end
		Character:GetAttributeChangedSignal("InWater"):Connect(Refresh)
		local Humanoid = Character:WaitForChild("Humanoid", 10) :: Humanoid?
		if Humanoid and Player.Character == Character then
			Humanoid.StateChanged:Connect(function(Previous: Enum.HumanoidStateType, Current: Enum.HumanoidStateType)
				if Previous == Enum.HumanoidStateType.Swimming or Current == Enum.HumanoidStateType.Swimming then
					Refresh()
				end
			end)
			Refresh()
		end
	end
	Player.CharacterAdded:Connect(BindWater)
	if Player.Character then
		task.spawn(BindWater, Player.Character)
	end

	local Shortcut = (Hud:FindFirstChild("MainMenuShortcut") or Hud:WaitForChild("Level")) :: ScreenGui
	Shortcut.Name = "MainMenuShortcut"
	Shortcut.Enabled = false

	-- The place keeps the alerts turned off, and nothing else turns them on
	local Alerts = Hud:WaitForChild("Alerts") :: ScreenGui
	MenuController:SetHudGuiEnabled(Alerts, true)

	for _, Menu in Hud:GetChildren() do
		if Menu:IsA("ScreenGui") then
			EnabledTable[Menu.Name] = Menu.Enabled or Menu:FindFirstChild("Enabler") ~= nil
		end
	end

	Hud.DescendantAdded:Connect(function(Child: Instance)
		if Child:IsA("ScreenGui") then
			FocusHudGui(Child)
		end
	end)
	ContextActionService:BindActionAtPriority(
		"CloseInterface", CloseInput, false, Enum.ContextActionPriority.High.Value + 19, Enum.KeyCode.ButtonB
	)
end

return MenuController
