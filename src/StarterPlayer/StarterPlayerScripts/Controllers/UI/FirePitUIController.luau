local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FirePitPlacement = require(ReplicatedStorage.Shared.FirePitPlacement)
local Items = require(ReplicatedStorage.Shared.Index.Items)

local FirePitUIController = Knit.CreateController({ Name = "FirePitUIController" })

local Player = Players.LocalPlayer
local MENU_NAME = "FirePit"
local RAW_COLOR = Color3.fromRGB(255, 0, 0)
local READY_COLOR = Color3.fromRGB(60, 220, 70)

type CookingRecipe = {
	Name: string,
	CookingTime: number?,
	AmountPerCraft: number?,
	CraftingRequirements: { [string]: number },
}
type InventoryEntry = { Name: string, Stack: number }
type CookRow = { Frame: Frame, Info: TextLabel, Duration: number, Amount: number, Yield: number }
type BillboardBinding = { Gui: BillboardGui, Added: RBXScriptConnection, Removed: RBXScriptConnection }

local FirePitService
local CraftingService
local InventoryService
local InventoryController
local HotbarController
local MenuController

local PlayerGui: PlayerGui
local Menu: ScreenGui
local Cook: Frame
local RelightButton: ImageButton
local Scroll: ScrollingFrame
local CookTemplate: Frame
local ActiveFirePit: Model?
local RangeConnection: RBXScriptConnection?
local FireConnection: RBXScriptConnection?
local InventoryVersion = 0
local InventoryAmounts: { [string]: number } = {}
local CookRows: { [string]: CookRow } = {}
local Billboards: { [Model]: BillboardBinding } = {}

local function RefreshCookRows()
	for Ingredient, Row in CookRows do
		local Count = InventoryAmounts[Ingredient] or 0
		Row.Frame.Visible = Count >= Row.Amount
		local Info = string.format("%ds to cook  ·  x%d", Row.Duration, Count)
		Row.Info.Text = if Row.Yield > 1 then Info .. string.format("  ·  yields x%d", Row.Yield) else Info
	end
end

local function ReceiveInventory(Entries: { InventoryEntry })
	InventoryVersion += 1
	table.clear(InventoryAmounts)
	for _, Entry in Entries do
		InventoryAmounts[Entry.Name] = (InventoryAmounts[Entry.Name] or 0) + Entry.Stack
	end
	RefreshCookRows()
end

local function AddCookRow(FirePit: Model, Recipe: CookingRecipe, LayoutOrder: number)
	local Ingredient = next(Recipe.CraftingRequirements)
	local Duration = Recipe.CookingTime
	local Item = typeof(Ingredient) == "string" and Items[Ingredient]
	if not Duration or not Item then
		return
	end

	local Row = CookTemplate:Clone()
	Row.Name = Recipe.Name
	Row.LayoutOrder = LayoutOrder
	local Icon = Row.Icon :: ImageLabel
	local ItemName = Row.MeatName :: TextLabel
	local Info = Row.Info :: TextLabel
	local Pick = Row.Pick :: ImageButton

	local Viewport = Instance.new("ViewportFrame")
	Viewport.BackgroundTransparency = 1
	Viewport.AnchorPoint = Icon.AnchorPoint
	Viewport.Position = Icon.Position
	Viewport.Size = Icon.Size
	Viewport.ZIndex = Icon.ZIndex
	local Aspect = Icon:FindFirstChildWhichIsA("UIAspectRatioConstraint")
	if Aspect then
		Aspect:Clone().Parent = Viewport
	end
	Viewport.Parent = Row

	ItemName.Text = Item.DisplayName or Ingredient
	Row.Parent = Scroll
	InventoryController:RenderItemVisual(Row, Item)
	Pick.Activated:Connect(function()
		FirePitService.Cook:Fire(FirePit, Recipe.Name)
	end)
	CookRows[Ingredient] = {
		Frame = Row,
		Info = Info,
		Duration = Duration,
		Amount = Recipe.CraftingRequirements[Ingredient],
		Yield = Recipe.AmountPerCraft or 1,
	}
end

local function CloseCooking()
	ActiveFirePit = nil
	if RangeConnection then
		RangeConnection:Disconnect()
		RangeConnection = nil
	end
	if FireConnection then
		FireConnection:Disconnect()
		FireConnection = nil
	end
	for _, Row in CookRows do
		Row.Frame:Destroy()
	end
	table.clear(CookRows)
end

local function UpdateCookingPanel(FirePit: Model)
	local Lit = FirePit:GetAttribute("Lit") == true
	Cook.Visible = Lit
	RelightButton.Visible = not Lit
end

local function OpenCooking(FirePit: Model)
	if not FirePit or not FirePit:IsDescendantOf(workspace) or Menu.Enabled then
		return
	end

	MenuController:OpenMenu(MENU_NAME)
	if not Menu.Enabled then
		return
	end

	ActiveFirePit = FirePit
	UpdateCookingPanel(FirePit)
	Scroll.CanvasPosition = Vector2.zero
	local Connection = RunService.Heartbeat:Connect(function()
		local Root = Player.Character and Player.Character.PrimaryPart
		if not Root or (Root.Position - FirePit:GetPivot().Position).Magnitude > FirePitPlacement.UseDistance then
			MenuController:CloseMenu(MENU_NAME)
		end
	end)
	RangeConnection = Connection
	FireConnection = FirePit:GetAttributeChangedSignal("Lit"):Connect(function()
		UpdateCookingPanel(FirePit)
	end)

	local Recipes = CraftingService:GetAvailableRecipes(FirePitPlacement.RecipeType)
	local Version = InventoryVersion
	local Entries = InventoryService:GetInventory()
	if RangeConnection ~= Connection or not Menu.Enabled then
		return
	end

	for Index, Recipe in Recipes do
		AddCookRow(FirePit, Recipe, Index)
	end
	if Version == InventoryVersion then
		ReceiveInventory(Entries)
	else
		RefreshCookRows()
	end
end

local function BindProgress(Row: Frame, Item: Folder)
	local Bar = Row.Bar :: Frame
	local ItemName = Row.ItemName :: TextLabel
	local RawItemName = Item:GetAttribute("RawItemName") :: string
	local Duration = Item:GetAttribute("Duration") :: number
	local FullSize = Bar.Size
	local ActiveTween: Tween?
	local DisplayedName: string?

	local function ShowMeat(IsCooked: boolean)
		local Name = if IsCooked then Item.Name else RawItemName
		local ItemData = Items[Name]
		local DisplayName = ItemData and ItemData.DisplayName or Name
		local Amount = if IsCooked then (Item:GetAttribute("Amount") :: number? or 1) else 1
		ItemName.Text = if Amount > 1 then `{DisplayName} x{Amount}` else DisplayName
		if not ItemData or DisplayedName == Name then
			return
		end

		DisplayedName = Name
		InventoryController:RenderItemVisual(Row, ItemData)
	end

	local function UpdateProgress()
		if ActiveTween then
			ActiveTween:Cancel()
			ActiveTween = nil
		end

		local ReadyAt = Item:GetAttribute("ReadyAt") :: number?
		local PausedTime = Item:GetAttribute("Remaining") :: number?
		local Remaining = if ReadyAt then math.max(0, ReadyAt - workspace:GetServerTimeNow()) else PausedTime or Duration
		local Progress = math.clamp(1 - Remaining / Duration, 0, 1)
		Bar.Size = UDim2.new(
			FullSize.X.Scale * Progress,
			FullSize.X.Offset * Progress,
			FullSize.Y.Scale,
			FullSize.Y.Offset
		)
		Bar.BackgroundColor3 = RAW_COLOR:Lerp(READY_COLOR, Progress)
		ShowMeat(ReadyAt ~= nil and Remaining == 0)
		if not ReadyAt or Remaining == 0 then
			return
		end

		local ProgressTween = TweenService:Create(Bar, TweenInfo.new(Remaining, Enum.EasingStyle.Linear), {
			Size = FullSize,
			BackgroundColor3 = READY_COLOR,
		})
		ActiveTween = ProgressTween
		ProgressTween.Completed:Once(function(PlaybackState: Enum.PlaybackState)
			if PlaybackState ~= Enum.PlaybackState.Completed or ActiveTween ~= ProgressTween then
				return
			end

			ShowMeat(true)
			local FlashInfo = TweenInfo.new(0.12, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 1, true)
			local Flash = TweenService:Create(Bar, FlashInfo, {
				BackgroundColor3 = Color3.new(1, 1, 1),
			})
			ActiveTween = Flash
			Flash:Play()
		end)
		ProgressTween:Play()
	end

	local TimingChanged = Item:GetAttributeChangedSignal("ReadyAt"):Connect(UpdateProgress)
	local PauseChanged = Item:GetAttributeChangedSignal("Remaining"):Connect(UpdateProgress)
	local AmountChanged = Item:GetAttributeChangedSignal("Amount"):Connect(UpdateProgress)
	Row.Destroying:Once(function()
		TimingChanged:Disconnect()
		PauseChanged:Disconnect()
		AmountChanged:Disconnect()
		if ActiveTween then
			ActiveTween:Cancel()
		end
	end)
	UpdateProgress()
end

local function BindBillboard(Instance: Instance)
	if not Instance:IsA("Model") or Billboards[Instance] then
		return
	end

	local FirePit = Instance
	local CookingItems = FirePit.CookingItems :: Folder
	local Source = FirePit.Billboards.CookingMeat :: BillboardGui
	local Billboard = Source:Clone()
	Billboard.ResetOnSpawn = false
	Billboard.Adornee = Source.Parent :: BasePart
	local Background = Billboard.Background :: Frame
	local Template = Background.Template :: Frame
	Template.Visible = false
	Billboard.Parent = PlayerGui

	local Rows: { [Instance]: Frame } = {}
	local Order = 0
	local function AddItem(Item: Instance)
		if not Item:IsA("Folder") or Rows[Item] then
			return
		end

		local Row = Template:Clone()
		local Button = Row.ImageButton :: ImageButton
		local Aspect = Row.UIAspectRatioConstraint :: UIAspectRatioConstraint
		Aspect.DominantAxis = Enum.DominantAxis.Height
		Order += 1
		Row.LayoutOrder = Order
		Rows[Item] = Row

		Row.Visible = true
		Row.Parent = Background
		BindProgress(Row, Item)
		Button.Activated:Connect(function()
			FirePitService.Collect:Fire(FirePit, Item)
		end)
		Billboard.Enabled = true
	end

	local function RemoveItem(Item: Instance)
		local Row = Rows[Item]
		if Row then
			Rows[Item] = nil
			Row:Destroy()
			Billboard.Enabled = next(Rows) ~= nil
		end
	end

	Billboards[FirePit] = {
		Gui = Billboard,
		Added = CookingItems.ChildAdded:Connect(AddItem),
		Removed = CookingItems.ChildRemoved:Connect(RemoveItem),
	}
	for _, Item in CookingItems:GetChildren() do
		AddItem(Item)
	end
end

local function UnbindBillboard(Instance: Instance)
	if not Instance:IsA("Model") then
		return
	end

	if ActiveFirePit == Instance then
		MenuController:CloseMenu(MENU_NAME)
	end
	local Binding = Billboards[Instance]
	if Binding then
		Binding.Added:Disconnect()
		Binding.Removed:Disconnect()
		Binding.Gui:Destroy()
		Billboards[Instance] = nil
	end
end

function FirePitUIController.KnitInit()
	FirePitService = Knit.GetService("FirePitService")
	CraftingService = Knit.GetService("CraftingService")
	InventoryService = Knit.GetService("InventoryService")
	InventoryController = Knit.GetController("InventoryController")
	HotbarController = Knit.GetController("HotbarController")
	MenuController = Knit.GetController("MenuController")
end

function FirePitUIController.KnitStart()
	PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	local Menus = PlayerGui:WaitForChild("Menu")
	Menu = Menus:WaitForChild(MENU_NAME) :: ScreenGui
	Cook = Menu:WaitForChild("Cook") :: Frame
	RelightButton = Menu:WaitForChild("Relight") :: ImageButton
	local CloseButton = Menu:WaitForChild("Close") :: ImageButton
	Scroll = Cook.ScrollWrapper.Scroll :: ScrollingFrame
	CookTemplate = Scroll.Tempalte :: Frame
	CookTemplate.Visible = false
	Menu.Enabled = false
	HotbarController:HideWhileMenuOpen(Menu)

	MenuController:BindCloseButton(CloseButton, function()
		MenuController:CloseMenu(MENU_NAME)
	end)

	RelightButton.Activated:Connect(function()
		local FirePit = ActiveFirePit
		if FirePit and Menu.Enabled and RelightButton.Visible then
			FirePitService.Relight:Fire(FirePit)
		end
	end)

	Menu:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Menu.Enabled then
			CloseCooking()
		end
	end)
	Player.CharacterRemoving:Connect(function()
		if Menu.Enabled then
			MenuController:CloseMenu(MENU_NAME)
		end
	end)

	FirePitService.OpenCooking:Connect(OpenCooking)
	InventoryService.InventoryUpdated:Connect(ReceiveInventory)
	CollectionService:GetInstanceAddedSignal(FirePitPlacement.Tag):Connect(BindBillboard)
	CollectionService:GetInstanceRemovedSignal(FirePitPlacement.Tag):Connect(UnbindBillboard)
	for _, FirePit in CollectionService:GetTagged(FirePitPlacement.Tag) do
		BindBillboard(FirePit)
	end
end

return FirePitUIController
