local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local FirePitPlacement = require(ReplicatedStorage.Shared.FirePitPlacement)

local CraftingService = Knit.CreateService({
	Name = "CraftingService",
	Client = { ForgeOpened = Knit.CreateSignal() },
})

local DataService
local AlertService
local ItemService
local InventoryService
local InventoryGridService
local QuestService
local FirePitService
local LayerService
local RaceTraitService

local DEFAULT_RECIPE_TYPE = "Crafting"
local FORGE_RECIPE_TYPE = "Forge"
local COOKED_FISH = "Fish Cooked Meat"
local FISH_COOKING_TIME = 10
local FISH_YIELD = { Common = 1, Uncommon = 2, Rare = 3, Epic = 5 }

local function GetRecipe(ItemData: { [string]: any }?, RecipeType: string?): { [string]: any }?
	if
		not ItemData
		or (RecipeType and RecipeType ~= FirePitPlacement.RecipeType)
		or not FishingConfig.GetFish(ItemData.Name)
	then
		return ItemData
	end

	local Amount = FISH_YIELD[ItemData.Rarity]
	if not Amount then
		return nil
	end

	return {
		Name = ItemData.Name,
		DisplayName = ItemData.DisplayName,
		RecipeType = FirePitPlacement.RecipeType,
		CookingTime = FISH_COOKING_TIME,
		CraftingRequirements = { [ItemData.Name] = 1 },
		OutputName = COOKED_FISH,
		AmountPerCraft = Amount,
		CookingMethod = "Sticks",
	}
end

local function IsRecipeUnlocked(PlayerData, ItemData)
	if not PlayerData then
		return false
	end

	return not ItemData.BlueprintRequired or table.find(PlayerData.UnlockedBlueprints, ItemData.Name) ~= nil
end

local function GetRecipeType(ItemData)
	return ItemData.RecipeType or DEFAULT_RECIPE_TYPE
end

local function MatchesRecipeType(ItemData, RecipeType: string?)
	return not RecipeType or GetRecipeType(ItemData) == RecipeType
end

local function HasForgeAccess(PlayerData: { [string]: any }?): boolean
	return PlayerData ~= nil and PlayerData.NPCs.KotetsuMiningComplete == true
end

local function GetForgePrompt(): ProximityPrompt?
	local Important = workspace:FindFirstChild("Important")
	local Forge = Important and Important:FindFirstChild("GodotForge")
	local Prompt = Forge and Forge:FindFirstChild("Prompt")
	return if Prompt and Prompt:IsA("ProximityPrompt") then Prompt else nil
end

local function IsAtForge(Player: Player, Prompt: ProximityPrompt?): boolean
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Forge = Prompt and Prompt.Parent
	if not Character or not Root or Character:GetAttribute("Died") or not Prompt or not Prompt.Enabled
		or not Forge or not Forge:IsA("Model") then
		return false
	end

	return LayerService:CanInteract(Player, Prompt)
		and (Root.Position - Forge:GetPivot().Position).Magnitude <= Prompt.MaxActivationDistance
end

local function CanUseRecipe(Player: Player, PlayerData: { [string]: any }?, ItemData: { [string]: any }): boolean
	return IsRecipeUnlocked(PlayerData, ItemData)
		and RaceTraitService:CanHoldItem(Player, ItemData.Name)
		and (GetRecipeType(ItemData) ~= FORGE_RECIPE_TYPE
			or (HasForgeAccess(PlayerData) and IsAtForge(Player, GetForgePrompt())))
end

function CraftingService:OpenForge(Player: Player, Prompt: ProximityPrompt)
	if Prompt ~= GetForgePrompt() or not IsAtForge(Player, Prompt) then
		return
	end

	if not HasForgeAccess(DataService:GetData(Player)) then
		AlertService:AlertPlayer(Player, "Finish Kotetsu's quest to use his forge.", "Warn")
		return
	end
	self.Client.ForgeOpened:Fire(Player)
end

local function GetRequirementGroups(ItemData)
	local Requirements = ItemData.CraftingRequirements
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

local function GetMaxCraftableForRequirements(Player: Player, Requirements): number
	local MaxCraftable = math.huge
	for Requirement, Amount in Requirements do
		local ItemInInventory = InventoryService:GetPlayerItemByName(Player, Requirement)
		local Stack = if ItemInInventory then ItemInInventory.Stack else 0
		MaxCraftable = math.min(MaxCraftable, math.floor(Stack / Amount))
	end

	return MaxCraftable
end

local function ResolveRequirements(Player: Player, ItemData, SelectedOptions, RequireSelections: boolean?)
	local CombinedRequirements = {}

	for GroupIndex, Options in GetRequirementGroups(ItemData) do
		local OptionIndex
		if #Options == 1 then
			OptionIndex = 1
		elseif typeof(SelectedOptions) == "table" then
			OptionIndex = math.floor(tonumber(SelectedOptions[GroupIndex]) or 0)
		end

		if not OptionIndex or not Options[OptionIndex] then
			if RequireSelections then
				return nil, 0
			end

			local BestMaxCraftable = -1
			for Index, Requirements in Options do
				local MaxCraftable = GetMaxCraftableForRequirements(Player, Requirements)
				if MaxCraftable > BestMaxCraftable then
					OptionIndex = Index
					BestMaxCraftable = MaxCraftable
				end
			end
		end

		for Requirement, Amount in Options[OptionIndex] do
			CombinedRequirements[Requirement] = (CombinedRequirements[Requirement] or 0) + Amount
		end
	end

	return CombinedRequirements, GetMaxCraftableForRequirements(Player, CombinedRequirements)
end

function CraftingService:UnlockBlueprint(Player: Player, BlueprintName: string)
	local PlayerData = DataService:GetData(Player)
	if table.find(PlayerData.UnlockedBlueprints, BlueprintName) then
		AlertService:AlertPlayer(Player, "Blueprint already unlocked.", "Error")
		return
	end

	table.insert(PlayerData.UnlockedBlueprints, BlueprintName)
	AlertService:AlertPlayer(Player, "Blueprint unlocked.", "Success")
end

function CraftingService:UnlockAllBlueprints() end

function CraftingService:GetMaxCraftable(
	Player: Player,
	ItemToCraft: string,
	RecipeType: string?,
	SelectedOptions: { [number]: number }?
): number
	local ItemData = GetRecipe(ItemService:GetItemData(ItemToCraft), RecipeType)
	local PlayerData = DataService:GetData(Player)
	if
		not ItemData
		or #GetRequirementGroups(ItemData) == 0
		or not MatchesRecipeType(ItemData, RecipeType)
		or not CanUseRecipe(Player, PlayerData, ItemData)
	then
		return 0
	end

	local _, MaxCraftable = ResolveRequirements(Player, ItemData, SelectedOptions)

	return math.max(0, MaxCraftable)
end

function CraftingService:Craft(
	Player: Player,
	ItemToCraft: string,
	RequestedAmount: number | string?,
	RecipeType: string?,
	SelectedOptions: { [number]: number }?,
	Target: Model?
): number
	local ItemData = GetRecipe(ItemService:GetItemData(ItemToCraft), RecipeType)
	local PlayerData = DataService:GetData(Player)
	if
		not ItemData
		or #GetRequirementGroups(ItemData) == 0
		or not MatchesRecipeType(ItemData, RecipeType)
		or not CanUseRecipe(Player, PlayerData, ItemData)
	then
		return 0
	end

	local Requirements, MaxCraftable = ResolveRequirements(Player, ItemData, SelectedOptions, true)
	if not Requirements then
		AlertService:AlertPlayer(Player, "Select an option for every material group.", "Error")
		return 0
	end

	local AmountPerCraft = ItemData.AmountPerCraft or 1

	if MaxCraftable <= 0 then
		AlertService:AlertPlayer(Player, "You do not have the required items to craft this item.", "Error")
		return 0
	end

	if GetRecipeType(ItemData) == FirePitPlacement.RecipeType then
		return if FirePitService:StartCooking(Player, Target, ItemData, Requirements) then 1 else 0
	end

	local Amount = if RequestedAmount == "All"
		then MaxCraftable
		else math.clamp(math.floor(tonumber(RequestedAmount) or 1), 1, MaxCraftable)

	if Amount <= 0 then
		AlertService:AlertPlayer(Player, "You do not have the required items to craft this item.", "Error")
		return 0
	end

	if not InventoryGridService:CanCraft(Player, Requirements, Amount, ItemData) then
		AlertService:AlertPlayer(Player, "Not enough backpack space for the crafted item.", "Warn")
		return 0
	end

	for Requirement, RequirementAmount in Requirements do
		InventoryService:RemoveItemFromPlayer(Player, Requirement, RequirementAmount * Amount)
	end

	local CraftedAmount = AmountPerCraft * Amount
	InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(ItemToCraft, CraftedAmount))
	QuestService:CallQuestFunction(Player, "CraftItem", ItemToCraft, CraftedAmount, RecipeType)
	-- AlertService:AlertPlayer(
	-- 	Player,
	-- 	"Crafted " .. tostring(CraftedAmount) .. "x " .. (ItemData.DisplayName or ItemData.Name) .. ".",
	-- 	"Success"
	-- )

	return Amount
end

function CraftingService:HaveCraftingItems(Player: Player, ItemToCraft: string, Amount: number?): boolean
	return self:GetMaxCraftable(Player, ItemToCraft) >= (Amount or 1)
end

function CraftingService:GetAvailableRecipes(Player: Player, RecipeType: string?)
	local PlayerData = DataService:GetData(Player)
	local Recipes = {}
	local CanUseForge = HasForgeAccess(PlayerData) and IsAtForge(Player, GetForgePrompt())

	for _, Definition in ItemService:GetAllItems() do
		local ItemData = GetRecipe(Definition, RecipeType)
		if
			not ItemData
			or #GetRequirementGroups(ItemData) == 0
			or not MatchesRecipeType(ItemData, RecipeType)
			or not IsRecipeUnlocked(PlayerData, ItemData)
			or not RaceTraitService:CanHoldItem(Player, ItemData.Name)
			or (GetRecipeType(ItemData) == FORGE_RECIPE_TYPE and not CanUseForge)
		then
			continue
		end

		table.insert(Recipes, {
			AmountPerCraft = ItemData.AmountPerCraft or 1,
			Class = ItemData.Class,
			CookingTime = ItemData.CookingTime,
			CraftingRequirements = ItemData.CraftingRequirements,
			Description = ItemData.Description,
			DisplayName = ItemData.DisplayName or ItemData.Name,
			MaxStack = ItemData.MaxStack or 1,
			Name = ItemData.Name,
			Rarity = ItemData.Rarity,
			RecipeType = GetRecipeType(ItemData),
			Type = ItemData.Type,
		})
	end

	table.sort(Recipes, function(A, B)
		return A.DisplayName < B.DisplayName
	end)

	return Recipes
end

function CraftingService.Client:GetAvailableRecipes(Player: Player, RecipeType: string?)
	return self.Server:GetAvailableRecipes(Player, RecipeType)
end

function CraftingService.Client:Craft(
	Player: Player,
	ItemToCraft: string,
	RequestedAmount: number | string?,
	RecipeType: string?,
	SelectedOptions: { [number]: number }?,
	Target: Model?
)
	return self.Server:Craft(Player, ItemToCraft, RequestedAmount, RecipeType, SelectedOptions, Target)
end

function CraftingService.KnitInit()
	RaceTraitService = Knit.GetService("RaceTraitService")
	ItemService = Knit.GetService("ItemService")
	AlertService = Knit.GetService("AlertService")
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	InventoryGridService = Knit.GetService("InventoryGridService")
	QuestService = Knit.GetService("QuestService")
	FirePitService = Knit.GetService("FirePitService")
	LayerService = Knit.GetService("LayerService")
end

function CraftingService.KnitStart() end

return CraftingService
