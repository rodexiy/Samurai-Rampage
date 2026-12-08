local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)
local FirePitPlacement = require(ReplicatedStorage.Shared.FirePitPlacement)

local CraftingController = Knit.CreateController({
	Name = "CraftingController",
})

local Player = Players.LocalPlayer
local Items = require(ReplicatedStorage.Shared.Index.Items)

local CraftingService
local FirePitService
local InventoryService
local InventoryController
local HotbarController
local MenuController

local InventoryAmounts: { [string]: number } = {}
local InventoryVersion = 0

type InventoryEntry = { Name: string, Stack: number }
type IngredientSlot = { Button: ImageButton, ItemName: string, Amount: number, IsOption: boolean }

local Stations = {
	Crafting = {
		MenuName = "Crafting",
		RecipeType = "Crafting",
		EmptyText = "Choose a recipe from the list to inspect its materials.",
		SelectedColor = Color3.fromRGB(130, 82, 46),
		UnselectedColor = Color3.fromRGB(48, 38, 32),
		DisabledColor = Color3.fromRGB(61, 55, 51),
	},
	Forge = {
		MenuName = "Forge",
		RecipeType = "Forge",
		EmptyText = "Choose a forge recipe from the list to inspect its materials.",
		SelectedColor = Color3.fromRGB(151, 99, 45),
		UnselectedColor = Color3.fromRGB(28, 28, 28),
		DisabledColor = Color3.fromRGB(62, 62, 62),
	},
	FirePit = {
		MenuName = "Fire Pit",
		RecipeType = FirePitPlacement.RecipeType,
		Action = "cook",
		EmptyText = "Choose a recipe from the list to see its ingredients.",
		SelectedColor = Color3.fromRGB(130, 82, 46),
		UnselectedColor = Color3.fromRGB(48, 38, 32),
	},
}

local QuantityOptions = {
	["x1"] = 1,
	["x5"] = 5,
	["x25"] = 25,
	All = "All",
}

local RecipeCategories = {
	Cooking = {
		Name = "COOKING RECIPES",
		Order = 1,
	},
	Resource = {
		Name = "CRAFTING MATERIALS",
		Order = 1,
	},
	Usable = {
		Name = "USABLES",
		Order = 2,
	},
	Weapon = {
		Name = "WEAPONS",
		Order = 3,
	},
	Equipable = {
		Name = "EQUIPMENT",
		Order = 4,
	},
}

local function ClearGenerated(Container: Instance, Template: Instance?)
	for _, Child in Container:GetChildren() do
		if Child ~= Template and not Child:IsA("UIListLayout") and not Child:IsA("UIPadding") then
			Child:Destroy()
		end
	end
end

local function GetRecipeCategory(Recipe)
	local Category = if Recipe.RecipeType == FirePitPlacement.RecipeType then "Cooking" else Recipe.Class
	return RecipeCategories[Category] or {
		Name = "OTHER",
		Order = 5,
	}
end

local function CreateCategoryHeader(Container: Instance, Template: GuiObject, CategoryName: string, LayoutOrder: number)
	local Header = Instance.new("TextLabel")
	Header.Name = "Category_" .. CategoryName
	Header.LayoutOrder = LayoutOrder
	Header.Size = UDim2.new(Template.Size.X.Scale, Template.Size.X.Offset, 0, 28)
	Header.BackgroundTransparency = 1
	Header.Text = CategoryName
	Header.TextColor3 = Color3.fromRGB(184, 184, 184)
	Header.TextSize = 13
	Header.TextXAlignment = Enum.TextXAlignment.Left
	Header.Visible = true
	Header.Parent = Container
end

local function ConfigureScrollingList(Container: Instance)
	if not Container:IsA("ScrollingFrame") then
		return
	end

	for _, Child in Container:GetChildren() do
		if Child:IsA("UIPadding") then
			Child:Destroy()
		end
	end

	local OriginalParent = Container.Parent
	local ClippingFrame = Instance.new("Frame")
	ClippingFrame.Name = Container.Name .. "Clip"
	ClippingFrame.AnchorPoint = Container.AnchorPoint
	ClippingFrame.Position = Container.Position
	ClippingFrame.Size = Container.Size
	ClippingFrame.LayoutOrder = Container.LayoutOrder
	ClippingFrame.Rotation = Container.Rotation
	ClippingFrame.Visible = Container.Visible
	ClippingFrame.ZIndex = Container.ZIndex
	ClippingFrame.BackgroundTransparency = 1
	ClippingFrame.BorderSizePixel = 0
	ClippingFrame.ClipsDescendants = true
	ClippingFrame.Parent = OriginalParent

	Container.AnchorPoint = Vector2.zero
	Container.Position = UDim2.fromScale(0, 0)
	Container.Size = UDim2.fromScale(1, 1)
	Container.LayoutOrder = 0
	Container.Rotation = 0
	Container.ClipsDescendants = false
	Container.Parent = ClippingFrame
end

local function GetOwnedAmount(ItemName: string): number
	return InventoryAmounts[ItemName] or 0
end

local function GetRequirementGroups(Recipe)
	local Requirements = Recipe.CraftingRequirements
	if not Requirements then
		return {}
	end

	local FirstKey, FirstValue = next(Requirements)
	if typeof(FirstKey) == "string" then
		local Groups = {}
		for Requirement, Amount in Requirements do
			table.insert(Groups, { { [Requirement] = Amount } })
		end
		return Groups
	end

	if typeof(FirstKey) == "number" and typeof(next(FirstValue)) == "string" then
		return { Requirements }
	end

	return Requirements
end

local function GetMaxCraftableForRequirements(Requirements): number
	local MaxCraftable = math.huge
	for Requirement, Amount in Requirements do
		MaxCraftable = math.min(MaxCraftable, math.floor(GetOwnedAmount(Requirement) / Amount))
	end

	return MaxCraftable
end

local function GetCombinedSelectedRequirements(Station)
	local CombinedRequirements = {}

	for GroupIndex, Options in GetRequirementGroups(Station.SelectedRecipe) do
		local OptionIndex = if #Options == 1 then 1 else Station.SelectedRequirementOptions[GroupIndex]
		local Requirements = Options[OptionIndex]
		if not Requirements then
			return nil
		end

		for Requirement, Amount in Requirements do
			CombinedRequirements[Requirement] = (CombinedRequirements[Requirement] or 0) + Amount
		end
	end

	return CombinedRequirements
end

local function GetMaxCraftable(Station): number
	local Requirements = GetCombinedSelectedRequirements(Station)
	if not Requirements then
		return 0
	end

	local MaxCraftable = GetMaxCraftableForRequirements(Requirements)

	return math.max(0, MaxCraftable)
end

local MISSING_COLOR = Color3.fromRGB(73, 24, 24)
local AVAILABLE_OPTION_COLOR = Color3.fromRGB(31, 112, 55)
local DEFAULT_SLOT_COLOR = Color3.new(0, 0, 0)

local function PopulateSlot(Slot: ImageButton, ItemName: string)
	local ItemData = Items[ItemName]
	Slot.ItemName.Text = if ItemData then ItemData.DisplayName or ItemName else ItemName
	Slot.Amount.Visible = true
	Slot.EquipIndex.Visible = false
	Slot.Visible = true

	local Viewport = InventoryController:ConfigureViewport(Slot)
	if Viewport then
		InventoryController:AddModelToViewport(Viewport, ItemData or { Name = ItemName })
	end
end

local function SetCraftButtonState(Station: any, CanCraft: boolean)
	local Button: GuiButton = Station.CraftButton
	Button.Active = CanCraft
	Button.Interactable = CanCraft

	if Button:IsA("ImageButton") then
		Button.Image = if CanCraft then "rbxassetid://76901907637872" else "rbxassetid://126516688523227"
	else
		Button.BackgroundColor3 = if CanCraft then Station.SelectedColor else Station.DisabledColor
	end
end

function CraftingController:ReceiveInventory(Entries: { InventoryEntry })
	InventoryVersion += 1
	table.clear(InventoryAmounts)
	for _, Item in Entries do
		InventoryAmounts[Item.Name] = (InventoryAmounts[Item.Name] or 0) + Item.Stack
	end

	for _, Station in Stations do
		if Station.Gui and Station.Gui.Enabled then
			self:RefreshRecipeDetails(Station)
		end
	end
end

function CraftingController:RefreshInventory()
	local Version = InventoryVersion
	local Entries = InventoryService:GetInventory()
	if InventoryVersion == Version then
		self:ReceiveInventory(Entries)
	end
end

function CraftingController:RebuildIngredients(Station: any)
	ClearGenerated(Station.Requirements, Station.IngredientTemplate)
	table.clear(Station.IngredientSlots)
	if not Station.SelectedRecipe then
		self:RefreshRecipeDetails(Station)
		return
	end

	for GroupIndex, Options in GetRequirementGroups(Station.SelectedRecipe) do
		local IsOption = #Options > 1
		local SelectedOption = Station.SelectedRequirementOptions[GroupIndex]
		local IsExpanded = Station.ExpandedRequirementGroup == GroupIndex

		if IsOption and not IsExpanded and not SelectedOption then
			local SelectButton = Station.IngredientTemplate:Clone() :: ImageButton
			SelectButton.ItemName.Text = "SELECT"
			SelectButton.Amount.Visible = false
			SelectButton.EquipIndex.Visible = false
			SelectButton.BackgroundColor3 = DEFAULT_SLOT_COLOR
			SelectButton.Visible = true
			local Viewport = SelectButton:FindFirstChildWhichIsA("ViewportFrame", true)
			if Viewport then
				Viewport.Visible = false
			end
			SelectButton.Activated:Connect(function()
				Station.ExpandedRequirementGroup = GroupIndex
				self:RebuildIngredients(Station)
			end)
			SelectButton.Parent = Station.Requirements
			continue
		end

		for OptionIndex, Requirements in Options do
			if IsOption and not IsExpanded and OptionIndex ~= SelectedOption then
				continue
			end
			for ItemName, Amount in Requirements do
				local Slot = Station.IngredientTemplate:Clone() :: ImageButton
				PopulateSlot(Slot, ItemName)

				if IsOption then
					Slot.Activated:Connect(function()
						if IsExpanded then
							Station.SelectedRequirementOptions[GroupIndex] = OptionIndex
							Station.ExpandedRequirementGroup = nil
						else
							Station.ExpandedRequirementGroup = GroupIndex
						end
						self:RebuildIngredients(Station)
					end)
				elseif Station == Stations.Crafting then
					for _, Recipe in Station.Recipes do
						if Recipe.Name == ItemName then
							Slot.Activated:Connect(function()
								self:SelectRecipe(Station, Recipe)
							end)
							break
						end
					end
				end

				local Entry: IngredientSlot = { Button = Slot, ItemName = ItemName, Amount = Amount, IsOption = IsOption }
				table.insert(Station.IngredientSlots, Entry)
				Slot.Parent = Station.Requirements
			end
		end
	end

	self:RefreshRecipeDetails(Station)
end

function CraftingController:RefreshRecipeDetails(Station: any)
	local Recipe = Station.SelectedRecipe
	if not Recipe then
		Station.Status.Text = ""
		SetCraftButtonState(Station, false)
		return
	end

	local MaxCraftable = GetMaxCraftable(Station)
	local CraftAmount = if Station.SelectedAmount == "All" then MaxCraftable else Station.SelectedAmount :: number
	local CanCraft = CraftAmount > 0 and MaxCraftable >= CraftAmount
	SetCraftButtonState(Station, CanCraft)

	for _, Entry: IngredientSlot in Station.IngredientSlots do
		local Owned = GetOwnedAmount(Entry.ItemName)
		local Needed = Entry.Amount * math.max(CraftAmount, 1)
		local Slot = Entry.Button
		Slot.Amount.Text = tostring(Owned) .. "/" .. tostring(Needed)
		Slot.BackgroundColor3 = if Owned < Needed then MISSING_COLOR
			elseif Entry.IsOption then AVAILABLE_OPTION_COLOR
			else DEFAULT_SLOT_COLOR
	end

	local OutputAmount = (Recipe.AmountPerCraft or 1) * CraftAmount
	Station.ResultSlot.Amount.Text = "x" .. tostring(OutputAmount)
	Station.ResultSlot.BackgroundColor3 = if CanCraft then DEFAULT_SLOT_COLOR else MISSING_COLOR

	if Station.QuantityButtons then
		for ButtonName, Amount in QuantityOptions do
			local Button = Station.QuantityButtons:FindFirstChild(ButtonName) :: GuiButton?
			if Button then
				Button.BackgroundColor3 = if Station.SelectedAmount == Amount
					then Station.SelectedColor
					else Station.UnselectedColor
			end
		end
	end

	Station.Status.Text = if CanCraft
		then "You can " .. (Station.Action or "craft") .. " " .. tostring(MaxCraftable) .. " batch(es)."
		elseif MaxCraftable > 0 then "Not enough materials for this quantity."
		else "Missing materials or no inventory space."
end

function CraftingController:SelectRecipe(Station: any, Recipe: any)
	Station.SelectedRecipe = Recipe
	Station.SelectedAmount = 1
	Station.SelectedRequirementOptions = {}
	Station.ExpandedRequirementGroup = nil

	Station.RecipeName.Text = if Recipe then Recipe.DisplayName else "SELECT A RECIPE"
	if Station.RecipeDescription then
		Station.RecipeDescription.Text = if Recipe then Recipe.Description or "" else Station.EmptyText
	end
	if Recipe then
		PopulateSlot(Station.ResultSlot, Recipe.Name)
	else
		Station.ResultSlot.Visible = false
	end

	self:RebuildIngredients(Station)
end

function CraftingController:RefreshRecipes(Station)
	Station.Recipes = CraftingService:GetAvailableRecipes(Station.RecipeType)
	ClearGenerated(Station.RecipeList, Station.RecipeTemplate)

	table.sort(Station.Recipes, function(A, B)
		local CategoryA = GetRecipeCategory(A)
		local CategoryB = GetRecipeCategory(B)
		if CategoryA.Order ~= CategoryB.Order then
			return CategoryA.Order < CategoryB.Order
		end

		return A.DisplayName < B.DisplayName
	end)

	local CurrentCategory
	for RecipeIndex, Recipe in Station.Recipes do
		local Category = GetRecipeCategory(Recipe)
		if CurrentCategory ~= Category.Name then
			CurrentCategory = Category.Name
			CreateCategoryHeader(Station.RecipeList, Station.RecipeTemplate, Category.Name, Category.Order * 1000)
		end

		local Button = Station.RecipeTemplate:Clone()
		Button.Name = Recipe.Name
		Button.LayoutOrder = Category.Order * 1000 + RecipeIndex
		Button.RecipeName.Text = Recipe.DisplayName
		Button.RecipeType.Text = string.upper(Recipe.Type or Recipe.Class or "ITEM")
		Button.Visible = true
		Button.Size = UDim2.fromScale(0.95, 0.14)
		Button.Parent = Station.RecipeList
		Button.Activated:Connect(function()
			self:SelectRecipe(Station, Recipe)
		end)
	end

	self:SelectRecipe(Station, Station.Recipes[1])
end

function CraftingController:BindStation(Menus: Instance, Station: any)
	Station.Gui = Menus:WaitForChild(Station.MenuName) :: ScreenGui
	HotbarController:HideWhileMenuOpen(Station.Gui)
	local Shade = Station.Gui:WaitForChild("Shade")
	Station.Window = Shade:WaitForChild("Window") :: Frame

	local CloseButton = Station.Window:FindFirstChild("Close") :: GuiButton?
	if not CloseButton then
		local Header = Station.Window:WaitForChild("Header")
		CloseButton = Header:WaitForChild("Close") :: GuiButton
	end

	local Body = Station.Window:WaitForChild("Body")
	local Details = Body:WaitForChild("Details")
	local Flow = Details:WaitForChild("Flow")
	local Bottom = Details:WaitForChild("Bottom")

	Station.RecipeList = Body.Recipes.Content
	Station.RecipeTemplate = Station.RecipeList:WaitForChild("Template")
	ConfigureScrollingList(Station.RecipeList)
	Station.IngredientTemplate = Flow.Requirements:WaitForChild("Template")
	Station.IngredientSlots = {}
	Station.Requirements = Flow.Requirements
	Station.ResultSlot = Flow:WaitForChild("Result")
	Station.RecipeName = Details:WaitForChild("RecipeName")
	Station.RecipeDescription = Details:FindFirstChild("Description") :: TextLabel?
	Station.QuantityButtons = Bottom:FindFirstChild("Quantities") :: Frame?
	Station.CraftButton = Bottom:WaitForChild("Craft") :: GuiButton
	Station.Status = Bottom:WaitForChild("Status")
	Station.Recipes = {}
	Station.SelectedAmount = 1
	SetCraftButtonState(Station, false)

	MenuController:BindCloseButton(CloseButton, function()
		MenuController:CloseAllMenus()
	end)

	if Station.QuantityButtons then
		for ButtonName, Amount in QuantityOptions do
			local Button = Station.QuantityButtons:FindFirstChild(ButtonName) :: GuiButton?
			if Button then
				Button.Activated:Connect(function()
					Station.SelectedAmount = Amount
					self:RefreshRecipeDetails(Station)
				end)
			end
		end
	end

	Station.CraftButton.Activated:Connect(function()
		if not Station.SelectedRecipe or not Station.CraftButton.Interactable then
			return
		end

		CraftingService:Craft(
			Station.SelectedRecipe.Name,
			Station.SelectedAmount,
			Station.RecipeType,
			Station.SelectedRequirementOptions,
			Station.Target
		)
	end)

	Station.Gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if Station.Gui.Enabled then
			self:RefreshInventory()
			self:RefreshRecipes(Station)
		else
			if Station.TargetConnection then
				Station.TargetConnection:Disconnect()
				Station.TargetConnection = nil
			end
			Station.Target = nil
		end
	end)
end

function CraftingController:BindUI()
	local PlayerGui = Player:WaitForChild("PlayerGui")
	local Menus = PlayerGui:WaitForChild("Menu")

	for _, Station in Stations do
		self:BindStation(Menus, Station)
	end
end

function CraftingController:OpenFirePit(Target: Model)
	local Station = Stations.FirePit
	if not Target or not Target:IsDescendantOf(workspace) or Station.Gui.Enabled then
		return
	end

	Station.Target = Target
	MenuController:OpenMenu(Station.MenuName)
	if not Station.Gui.Enabled then
		Station.Target = nil
		return
	end

	Station.TargetConnection = Target.AncestryChanged:Connect(function()
		if not Target:IsDescendantOf(workspace) then
			MenuController:CloseMenu(Station.MenuName)
		end
	end)
end

function CraftingController.KnitInit()
	CraftingService = Knit.GetService("CraftingService")
	FirePitService = Knit.GetService("FirePitService")
	InventoryService = Knit.GetService("InventoryService")
	InventoryController = Knit.GetController("InventoryController")
	HotbarController = Knit.GetController("HotbarController")
	MenuController = Knit.GetController("MenuController")
end

function CraftingController.KnitStart()
	CraftingController:BindUI()

	FirePitService.OpenCooking:Connect(function(Target: Model)
		CraftingController:OpenFirePit(Target)
	end)
	Player.CharacterRemoving:Connect(function()
		local Station = Stations.FirePit
		if Station.Gui.Enabled then
			MenuController:CloseMenu(Station.MenuName)
		end
	end)

	InventoryService.InventoryUpdated:Connect(function(Entries: { InventoryEntry })
		CraftingController:ReceiveInventory(Entries)
	end)
end

return CraftingController
