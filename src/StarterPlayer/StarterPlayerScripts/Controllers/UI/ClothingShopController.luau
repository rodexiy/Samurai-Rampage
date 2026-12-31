local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ClothingShopConfig = require(ReplicatedStorage.Shared.ClothingShopConfig)
local Items = require(ReplicatedStorage.Shared.Index.Items)
local MenuNavigation = require(ReplicatedStorage.Shared.Utils.MenuNavigation)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

type State = ClothingShopConfig.State
type Category = ClothingShopConfig.Category
-- One place in the list. It has more than one item when they are the same clothes in other colors, and
-- Shown is the one its mannequin wears.
type SlotView = {
	Button: TextButton,
	Border: UIStroke,
	Status: TextLabel,
	Rig: Model,
	Variants: { string },
	Shown: string,
}
type Action = { Text: string, Enabled: boolean, Run: (() -> State?)? }

-- The clothing stall's menu: the clothes on the left, each on a mannequin, and the player's own character
-- on the right wearing whatever is picked. Nothing is bought or changed until the button is pressed.
-- As in the settings, tabs switch with L1/R1 or Q/E and the d-pad or left stick moves between the clothes.
-- Clothes sold in more than one color (Variant in Index/Items) take one place, and L2/R2 or Z/C change it.
local ClothingShopController = Knit.CreateController({ Name = "ClothingShopController" })

local MENU_NAME = "ClothingShop"
local INPUT_PRIORITY = Enum.ContextActionPriority.High.Value + 20
local SCROLL_MARGIN = 6
local AVAILABLE_IMAGE = "rbxassetid://78984466585333"
local UNAVAILABLE_IMAGE = "rbxassetid://126516688523227"
local SELECTED_COLOR = Color3.fromRGB(255, 214, 130)
local BORDER_COLOR = Color3.fromRGB(70, 60, 45)
local ACTIVE_TAB_COLOR = Color3.fromRGB(241, 241, 241)
local TAB_COLOR = Color3.fromRGB(170, 170, 170)
local PRICE_COLOR = Color3.fromRGB(255, 236, 166)
local MISSING_COLOR = Color3.fromRGB(226, 156, 137)
local OWNED_COLOR = Color3.fromRGB(190, 190, 190)
local WORN_COLOR = Color3.fromRGB(129, 226, 112)

local FIELD_OF_VIEW = 68
local CAMERA_TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local MANNEQUIN_FIELD_OF_VIEW = 30
-- Where the mannequin's camera looks, and from how far, for what goes on the head and for the rest.
local HEAD_VIEW = { Focus = Vector3.new(0, 1.5, 0), Distance = 6.5 }
local BODY_VIEW = { Focus = Vector3.new(0, -0.45, 0), Distance = 10.4 }
local HEAD_SLOTS = { Head = true, Face = true, Eyes = true }
local VIEW_DIRECTION = Vector3.new(-0.4, 0.12, -1).Unit

local Player = Players.LocalPlayer

local CameraController
local ClothingShopService
local EquipmentController
local InputGlyphController
local MenuController

local Gui: ScreenGui
local Panel: Frame
local ItemList: ScrollingFrame
local Grid: UIGridLayout
local SlotTemplate: TextButton
local MoneyLabel: TextLabel
local EmptyLabel: TextLabel
local SelectedName: TextLabel
local SelectedStatus: TextLabel
local ActionButton: ImageButton
local ActionLabel: TextLabel
local Alerts: ScreenGui
local PreviousTabIcon: ImageLabel
local NextTabIcon: ImageLabel
local ActionIcon: ImageLabel
local CloseIcon: ImageLabel
local VariantRow: Frame
local SwatchTemplate: TextButton
local PreviousVariantIcon: ImageLabel
local NextVariantIcon: ImageLabel
local ListSize: UDim2

local CurrentState: State? = nil
local CurrentCategory: Category = ClothingShopConfig.Categories[1]
local Selected: string? = nil
local PreviewSlot: string? = nil
local Requesting = false
-- The place of each item on the open tab; variants share theirs.
local Slots: { [string]: SlotView } = {}
local SlotOrder: { SlotView } = {}
-- The color buttons of the picked clothes.
local Swatches: { [string]: TextButton } = {}
local CameraTween: Tween? = nil

local function GetPrice(State: State, ItemName: string): number?
	for _, Offer in State.Offers do
		if Offer.Name == ItemName then
			return Offer.Price
		end
	end

	return nil
end

local function IsWorn(State: State, ItemName: string): boolean
	return State.Worn[Items[ItemName].Type] == ItemName
end

-- The default clothes, then what the shop sells, then the rest of what the player has.
local function GetCategoryItems(State: State, Category: Category): { string }
	local Names: { string } = {}
	local function Add(ItemName: string)
		local Item = Items[ItemName]
		if Item and table.find(Category.Slots, Item.Type) and not table.find(Names, ItemName) then
			table.insert(Names, ItemName)
		end
	end

	for _, Slot in Category.Slots do
		local Default = State.Defaults[Slot]
		if Default then
			Add(Default)
		end
	end
	for _, Offer in State.Offers do
		Add(Offer.Name)
	end

	local Owned: { string } = {}
	for ItemName in State.Owned do
		table.insert(Owned, ItemName)
	end
	table.sort(Owned)
	for _, ItemName in Owned do
		Add(ItemName)
	end

	return Names
end

-- Puts the clothes that only differ in color together, where the first of them was.
local function GroupVariants(Names: { string }): { { string } }
	local Groups: { { string } } = {}
	local ByName: { [string]: { string } } = {}
	for _, ItemName in Names do
		local Variant = Items[ItemName].Variant
		local Group = if Variant then ByName[Variant.Group] else nil
		if Group then
			table.insert(Group, ItemName)
			continue
		end

		local NewGroup = { ItemName }
		table.insert(Groups, NewGroup)
		if Variant then
			ByName[Variant.Group] = NewGroup
		end
	end

	return Groups
end

local function ClearPreview()
	local Character = Player.Character
	if PreviewSlot and Character then
		EquipmentController:SetPreview(Character, PreviewSlot, nil)
	end
	PreviewSlot = nil
end

local function ShowPreview(ItemName: string)
	ClearPreview()

	local Character = Player.Character
	local State = CurrentState
	if Character and State and not IsWorn(State, ItemName) and RaceTraits.CanWear(Character, ItemName) then
		local Slot = Items[ItemName].Type
		PreviewSlot = Slot
		EquipmentController:SetPreview(Character, Slot, ItemName)
	end
end

local function GetAction(State: State, ItemName: string): Action
	local Slot = Items[ItemName].Type
	local Fits = RaceTraits.CanWear(Player.Character, ItemName)
	if IsWorn(State, ItemName) then
		return {
			Text = if Slot == "Torso" then "TAKE OFF"
				elseif ClothingShopConfig.CanTakeOff(State.Defaults, Slot, ItemName) then "UNEQUIP" else "EQUIPPED",
			Enabled = ClothingShopConfig.CanTakeOff(State.Defaults, Slot, ItemName),
			Run = function(): State?
				return ClothingShopService:TakeOff(Slot)
			end,
		}
	elseif State.Owned[ItemName] then
		return {
			Text = "EQUIP",
			Enabled = Fits,
			Run = function(): State?
				return ClothingShopService:Wear(ItemName)
			end,
		}
	end

	return {
		Text = "BUY",
		Enabled = Fits and State.Tetsu >= (GetPrice(State, ItemName) or math.huge),
		Run = function(): State?
			return ClothingShopService:Buy(ItemName)
		end,
	}
end

local function RenderStatus(Label: TextLabel, State: State, ItemName: string)
	if IsWorn(State, ItemName) then
		Label.Text = "Equipped"
		Label.TextColor3 = WORN_COLOR
	elseif not RaceTraits.CanWear(Player.Character, ItemName) then
		Label.Text = "Doesn't fit"
		Label.TextColor3 = MISSING_COLOR
	elseif State.Owned[ItemName] then
		Label.Text = "Owned"
		Label.TextColor3 = OWNED_COLOR
	else
		local Price = GetPrice(State, ItemName) or 0
		Label.Text = `{Price} Tetsu`
		Label.TextColor3 = if State.Tetsu >= Price then PRICE_COLOR else MISSING_COLOR
	end
end

local function Render()
	local State = CurrentState
	if not State then
		return
	end

	MoneyLabel.Text = tostring(State.Tetsu)
	for _, Slot in SlotOrder do
		RenderStatus(Slot.Status, State, Slot.Shown)
		Slot.Border.Color = if Slot.Shown == Selected then SELECTED_COLOR else BORDER_COLOR
	end
	for ItemName, Swatch in Swatches do
		local Border = Swatch:FindFirstChildWhichIsA("UIStroke") :: UIStroke
		Border.Color = if ItemName == Selected then SELECTED_COLOR else BORDER_COLOR
	end

	local ItemName = Selected
	SelectedName.Visible = ItemName ~= nil
	SelectedStatus.Visible = ItemName ~= nil
	ActionButton.Visible = ItemName ~= nil
	if not ItemName then
		return
	end

	local Action = GetAction(State, ItemName)
	local Enabled = Action.Enabled and not Requesting
	SelectedName.Text = Items[ItemName].DisplayName
	RenderStatus(SelectedStatus, State, ItemName)
	ActionLabel.Text = Action.Text
	ActionButton.Image = if Enabled then AVAILABLE_IMAGE else UNAVAILABLE_IMAGE
	ActionButton.Interactable = Enabled
end

local function ScrollIntoView(Button: TextButton)
	local Top = Button.AbsolutePosition.Y - ItemList.AbsolutePosition.Y + ItemList.CanvasPosition.Y
	local Bottom = Top + Button.AbsoluteSize.Y
	local Height = ItemList.AbsoluteWindowSize.Y

	if Top - SCROLL_MARGIN < ItemList.CanvasPosition.Y then
		ItemList.CanvasPosition = Vector2.new(0, math.max(Top - SCROLL_MARGIN, 0))
	elseif Bottom + SCROLL_MARGIN > ItemList.CanvasPosition.Y + Height then
		ItemList.CanvasPosition = Vector2.new(0, Bottom + SCROLL_MARGIN - Height)
	end
end

local function DressMannequin(Rig: Model, ItemName: string)
	EquipmentController:SetPreview(Rig, Items[ItemName].Type, ItemName)

	-- Tagged clothes move with the wind, which is wasted on a mannequin.
	for _, Object in Rig:GetDescendants() do
		for _, Tag in Object:GetTags() do
			Object:RemoveTag(Tag)
		end
	end
end

local function ClearSwatches()
	for _, Swatch in Swatches do
		Swatch:Destroy()
	end
	table.clear(Swatches)
end

-- The row of colors takes its room from the list, and only while the picked clothes have others.
local function ShowVariants(Slot: SlotView?)
	local HasVariants = Slot ~= nil and #Slot.Variants > 1
	VariantRow.Visible = HasVariants
	ItemList.Size = if HasVariants
		then ListSize - UDim2.fromScale(0, ListSize.Y.Scale + ItemList.Position.Y.Scale - VariantRow.Position.Y.Scale)
		else ListSize
	if Slot and Swatches[Slot.Shown] then
		return
	end

	ClearSwatches()
	for Order, ItemName in if Slot and HasVariants then Slot.Variants else {} do
		local Swatch = SwatchTemplate:Clone()
		Swatch.Name = ItemName
		Swatch.LayoutOrder = Order
		Swatch.BackgroundColor3 = Items[ItemName].Variant.Color
		Swatch.Visible = true
		Swatch.Parent = VariantRow
		Swatches[ItemName] = Swatch
		Swatch.Activated:Connect(function()
			ClothingShopController:Select(ItemName)
		end)
	end
end

function ClothingShopController:Select(ItemName: string)
	local Slot = Slots[ItemName]
	if Slot.Shown ~= ItemName then
		Slot.Shown = ItemName
		DressMannequin(Slot.Rig, ItemName)
	end

	Selected = ItemName
	ShowPreview(ItemName)
	ShowVariants(Slot)
	Render()
	ScrollIntoView(Slot.Button)
end

-- With a gamepad there is always something picked, for the d-pad to move from.
local function EnsureSelection()
	if not Selected and SlotOrder[1] and InputGlyphController:GetDevice() == "Gamepad" then
		ClothingShopController:Select(SlotOrder[1].Shown)
	end
end

local function PlayIdle(Rig: Model)
	local Humanoid = Rig:FindFirstChildWhichIsA("Humanoid") :: Humanoid
	local Animator = Humanoid:FindFirstChildWhichIsA("Animator") :: Animator
	local Idle = ReplicatedStorage.Assets.Presets.NoWeapon.idle:FindFirstChildWhichIsA("Animation") :: Animation
	local Track = Animator:LoadAnimation(Idle)
	Track.Looped = true
	Track:Play(0)
end

local function GetShownVariant(State: State, Variants: { string }): string
	for _, ItemName in Variants do
		if IsWorn(State, ItemName) then
			return ItemName
		end
	end

	return Variants[1]
end

local function CreateSlot(State: State, Variants: { string }, Order: number)
	local ItemName = GetShownVariant(State, Variants)
	local Variant = Items[ItemName].Variant
	local Button = SlotTemplate:Clone()
	local Viewport = Button:FindFirstChild("Viewport") :: ViewportFrame
	local World = Viewport:FindFirstChildWhichIsA("WorldModel") :: WorldModel
	local Rig = World:FindFirstChild("Rig") :: Model
	local NameLabel = Button:FindFirstChild("ItemName") :: TextLabel
	Button.Name = if Variant then Variant.Group else ItemName
	Button.LayoutOrder = Order
	Button.Visible = true
	NameLabel.Text = if Variant then Variant.Group else Items[ItemName].DisplayName

	local View = if HEAD_SLOTS[Items[ItemName].Type] then HEAD_VIEW else BODY_VIEW
	local Camera = Instance.new("Camera")
	Camera.FieldOfView = MANNEQUIN_FIELD_OF_VIEW
	Camera.CFrame = CFrame.lookAt(View.Focus + VIEW_DIRECTION * View.Distance, View.Focus)
	Camera.Parent = Viewport
	Viewport.CurrentCamera = Camera

	EquipmentController:BindCharacter(Rig)
	DressMannequin(Rig, ItemName)
	Button.Parent = ItemList
	PlayIdle(Rig)

	local Slot: SlotView = {
		Button = Button,
		Border = Button:FindFirstChild("Border") :: UIStroke,
		Status = Button:FindFirstChild("Status") :: TextLabel,
		Rig = Rig,
		Variants = Variants,
		Shown = ItemName,
	}
	SlotOrder[Order] = Slot
	for _, Name in Variants do
		Slots[Name] = Slot
	end
	Button.Activated:Connect(function()
		ClothingShopController:Select(Slot.Shown)
	end)
end

local function ClearSlots()
	for _, Slot in SlotOrder do
		EquipmentController:UnbindCharacter(Slot.Rig)
		Slot.Button:Destroy()
	end
	table.clear(Slots)
	table.clear(SlotOrder)
end

local function GetWornItem(State: State, Category: Category): string?
	for _, Slot in Category.Slots do
		if State.Worn[Slot] then
			return State.Worn[Slot]
		end
	end

	return nil
end

local function RenderTabs()
	for _, Tab in Panel:FindFirstChild("Tabs"):QueryDescendants("TextButton") do
		local Active = Tab.Name == CurrentCategory.Name
		local Title = Tab:FindFirstChild("Title") :: TextLabel
		local Line = Tab:FindFirstChild("Line") :: Frame
		Title.TextColor3 = if Active then ACTIVE_TAB_COLOR else TAB_COLOR
		Line.Visible = Active
	end
end

local function OpenCategory(Category: Category)
	local State = CurrentState
	if not State then
		return
	end

	CurrentCategory = Category
	ClearPreview()
	ClearSlots()
	RenderTabs()

	for Order, Variants in GroupVariants(GetCategoryItems(State, Category)) do
		CreateSlot(State, Variants, Order)
	end
	ItemList.CanvasPosition = Vector2.zero
	EmptyLabel.Visible = #SlotOrder == 0
	Selected = GetWornItem(State, Category)
	ShowVariants(if Selected then Slots[Selected] else nil)
	Render()
	EnsureSelection()
end

local function RunAction()
	local State = CurrentState
	local ItemName = Selected
	if Requesting or not State or not ItemName then
		return
	end

	local Action = GetAction(State, ItemName)
	if not Action.Enabled or not Action.Run then
		return
	end

	Requesting = true
	Render()
	local Success, NewState = pcall(Action.Run)
	Requesting = false
	if not Success then
		warn("Clothing shop request failed", NewState)
	elseif NewState and Gui.Enabled then
		CurrentState = NewState
		-- A purchase stays only as a preview; anything else is now what the character really wears.
		if Selected == ItemName and State.Owned[ItemName] then
			ClearPreview()
		end
	end
	Render()
end

local function SwitchTab(Offset: number)
	local Categories = ClothingShopConfig.Categories
	local Index = table.find(Categories, CurrentCategory) or 1
	OpenCategory(Categories[(Index - 1 + Offset) % #Categories + 1])
end

local function Move(Direction: MenuNavigation.Direction)
	local Count = #SlotOrder
	if Count == 0 then
		return
	end

	local Index = Selected and table.find(SlotOrder, Slots[Selected])
	if not Index then
		ClothingShopController:Select(SlotOrder[1].Shown)
		return
	end

	local Columns = math.max(Grid.AbsoluteCellCount.X, 1)
	local Next = Index
	if Direction == "Left" then
		Next = Index - 1
	elseif Direction == "Right" then
		Next = Index + 1
	elseif Direction == "Up" then
		Next = Index - Columns
	elseif math.ceil(Index / Columns) < math.ceil(Count / Columns) then
		-- The last row may be shorter than the one above.
		Next = math.min(Index + Columns, Count)
	end

	if Next ~= Index and SlotOrder[Next] then
		ClothingShopController:Select(SlotOrder[Next].Shown)
	end
end

local function SwitchVariant(Offset: number)
	local Slot = if Selected then Slots[Selected] else nil
	if Slot and #Slot.Variants > 1 then
		local Index = table.find(Slot.Variants, Slot.Shown) or 1
		ClothingShopController:Select(Slot.Variants[(Index - 1 + Offset) % #Slot.Variants + 1])
	end
end

local Navigation = MenuNavigation.new("ClothingShopMove", INPUT_PRIORITY, Move)

local function TabInput(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		local Previous = Input.KeyCode == Enum.KeyCode.ButtonL1 or Input.KeyCode == Enum.KeyCode.Q
		SwitchTab(if Previous then -1 else 1)
	end

	return Enum.ContextActionResult.Sink
end

local function VariantInput(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		local Previous = Input.KeyCode == Enum.KeyCode.ButtonL2 or Input.KeyCode == Enum.KeyCode.Z
		SwitchVariant(if Previous then -1 else 1)
	end

	return Enum.ContextActionResult.Sink
end

local function ConfirmInput(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		task.spawn(RunAction)
	end

	return Enum.ContextActionResult.Sink
end

local function BindInputs()
	Navigation:Bind()
	ContextActionService:BindActionAtPriority(
		"ClothingShopTab", TabInput, false, INPUT_PRIORITY,
		Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.Q, Enum.KeyCode.E
	)
	ContextActionService:BindActionAtPriority(
		"ClothingShopVariant", VariantInput, false, INPUT_PRIORITY,
		Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2, Enum.KeyCode.Z, Enum.KeyCode.C
	)
	ContextActionService:BindActionAtPriority(
		"ClothingShopConfirm", ConfirmInput, false, INPUT_PRIORITY, Enum.KeyCode.ButtonA, Enum.KeyCode.Return
	)
end

local function UnbindInputs()
	Navigation:Unbind()
	ContextActionService:UnbindAction("ClothingShopTab")
	ContextActionService:UnbindAction("ClothingShopVariant")
	ContextActionService:UnbindAction("ClothingShopConfirm")
end

local function SetIcon(Icon: ImageLabel, Input: Enum.KeyCode?)
	Icon.Visible = Input ~= nil and InputGlyphController:Apply(Icon, Input)
end

local function RenderIcons()
	local Device = InputGlyphController:GetDevice()
	local Gamepad = Device == "Gamepad"
	local Keyboard = Device == "Keyboard"
	SetIcon(PreviousTabIcon, if Gamepad then Enum.KeyCode.ButtonL1 elseif Keyboard then Enum.KeyCode.Q else nil)
	SetIcon(NextTabIcon, if Gamepad then Enum.KeyCode.ButtonR1 elseif Keyboard then Enum.KeyCode.E else nil)
	SetIcon(PreviousVariantIcon, if Gamepad then Enum.KeyCode.ButtonL2 elseif Keyboard then Enum.KeyCode.Z else nil)
	SetIcon(NextVariantIcon, if Gamepad then Enum.KeyCode.ButtonR2 elseif Keyboard then Enum.KeyCode.C else nil)
	SetIcon(ActionIcon, if Gamepad then Enum.KeyCode.ButtonA else nil)
	SetIcon(CloseIcon, if Gamepad then Enum.KeyCode.ButtonB else nil)
end

local function MoveCamera(View: CFrame)
	local Camera = workspace.CurrentCamera
	Camera.CameraType = Enum.CameraType.Scriptable
	Camera.Focus = View * CFrame.new(0, 0, -10)
	CameraTween = TweenService:Create(Camera, CAMERA_TWEEN, { CFrame = View, FieldOfView = FIELD_OF_VIEW })
	CameraTween:Play()
end

local function RestoreCamera()
	if CameraTween then
		CameraTween:Cancel()
		CameraTween = nil
	end

	local Camera = workspace.CurrentCamera
	CameraController:BlendFromCurrentCamera()
	Camera.FieldOfView = CameraController:GetDefaultFieldOfView()
	Camera.CameraType = Enum.CameraType.Custom
end

local function Open(State: State, View: CFrame)
	CurrentState = State
	MenuController:OpenMenu(MENU_NAME)
	if not Gui.Enabled then
		CurrentState = nil
		ClothingShopService:Close()
		return
	end

	MenuController:SetHudFocus(true, Alerts)
	MoveCamera(View)
	RenderIcons()
	BindInputs()
	OpenCategory(ClothingShopConfig.Categories[1])
end

local function Finish()
	if not CurrentState then
		return
	end

	UnbindInputs()
	ClearPreview()
	ClearSlots()
	ShowVariants(nil)
	CurrentState = nil
	Selected = nil
	RestoreCamera()
	MenuController:SetHudFocus(false)
	ClothingShopService:Close()
end

function ClothingShopController.KnitInit()
	CameraController = Knit.GetController("CameraController")
	ClothingShopService = Knit.GetService("ClothingShopService")
	EquipmentController = Knit.GetController("EquipmentController")
	InputGlyphController = Knit.GetController("InputGlyphController")
	MenuController = Knit.GetController("MenuController")
end

function ClothingShopController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	Gui = PlayerGui:WaitForChild(MENU_NAME) :: ScreenGui
	Alerts = PlayerGui:WaitForChild("Hud"):WaitForChild("Alerts") :: ScreenGui
	Panel = Gui:WaitForChild("Panel") :: Frame
	ItemList = Panel:WaitForChild("Items") :: ScrollingFrame
	Grid = ItemList:FindFirstChildWhichIsA("UIGridLayout") :: UIGridLayout
	MoneyLabel = Panel:WaitForChild("Money"):WaitForChild("Amount") :: TextLabel
	EmptyLabel = Panel:WaitForChild("Empty") :: TextLabel
	SelectedName = Panel:WaitForChild("SelectedName") :: TextLabel
	SelectedStatus = Panel:WaitForChild("SelectedStatus") :: TextLabel
	ActionButton = Panel:WaitForChild("Action") :: ImageButton
	ActionLabel = ActionButton:WaitForChild("Label") :: TextLabel
	ActionIcon = ActionButton:WaitForChild("InputIcon") :: ImageLabel
	PreviousTabIcon = Panel:WaitForChild("PreviousTabIcon") :: ImageLabel
	NextTabIcon = Panel:WaitForChild("NextTabIcon") :: ImageLabel
	CloseIcon = Panel:WaitForChild("CloseIcon") :: ImageLabel
	ListSize = ItemList.Size
	VariantRow = Panel:WaitForChild("Variants") :: Frame
	PreviousVariantIcon = VariantRow:WaitForChild("PreviousIcon") :: ImageLabel
	NextVariantIcon = VariantRow:WaitForChild("NextIcon") :: ImageLabel
	SwatchTemplate = VariantRow:WaitForChild("SwatchTemplate") :: TextButton
	SwatchTemplate.Parent = nil
	SlotTemplate = Gui:WaitForChild("SlotTemplate") :: TextButton
	SlotTemplate.Parent = nil

	local Tabs = Panel:WaitForChild("Tabs")
	for _, Category in ClothingShopConfig.Categories do
		local Tab = Tabs:WaitForChild(Category.Name) :: TextButton
		Tab.Activated:Connect(function()
			if Category ~= CurrentCategory then
				OpenCategory(Category)
			end
		end)
	end

	MenuController:BindCloseButton(Panel:WaitForChild("Close") :: ImageButton, function()
		MenuController:CloseMenu(MENU_NAME)
	end)
	ActionButton.Activated:Connect(RunAction)
	Gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Gui.Enabled then
			Finish()
		end
	end)
	InputGlyphController.Changed:Connect(function()
		if CurrentState then
			RenderIcons()
			EnsureSelection()
		end
	end)
	ClothingShopService.Opened:Connect(Open)
	ClothingShopService.Closed:Connect(function()
		MenuController:CloseMenu(MENU_NAME)
	end)
end

return ClothingShopController
