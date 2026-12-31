local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FirePitPlacement = require(ReplicatedStorage.Shared.FirePitPlacement)
local RainExposure = require(ReplicatedStorage.Shared.Utils.RainExposure)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local TerrainGroundPatch = require(ServerStorage.Services.Services.TerrainGroundPatch)

local FirePitService = Knit.CreateService({
	Name = "FirePitService",
	Client = {
		OpenCooking = Knit.CreateSignal(),
		Cook = Knit.CreateSignal(),
		Collect = Knit.CreateSignal(),
		Relight = Knit.CreateSignal(),
	},
})

local BURN_TIME = 5 * 60
local ASH_TIME = 5 * 60
local RAIN_TIME = 10
local CHECK_INTERVAL = 0.5
local ASH_SURFACE_OFFSET = 0.2
local MAX_COOKING_ITEMS = 3

type FirePitState = {
	Lit: boolean,
	ExpiresAt: number,
	RainSince: number?,
	CookingItems: Folder,
	PendingCooks: number,
	Prompt: ProximityPrompt,
}
type CookingRecipe = {
	Name: string,
	OutputName: string?,
	AmountPerCraft: number?,
	CookingTime: number?,
	UsesCookingPot: boolean?,
}

local FirePits: { [Model]: FirePitState } = {}
local FirePitsByOwner: { [number]: Model } = {}
local Collecting: { [Folder]: boolean } = {}
local FirePitFolder: Folder
local CheckingFirePits = false
local SkyParams = RaycastParams.new()

local InventoryService
local WeatherService
local AlertService
local LayerService
local CraftingService
local DataService
local ItemService
local QuestService

local function GetUsableCharacter(Player: Player): Model?
	local Character = Player.Character
	if
		not Character
		or not Character.PrimaryPart
		or not Character:IsDescendantOf(workspace)
		or Character:GetAttribute("Died")
		or Player:GetAttribute("InIntroCutscene")
		or Water.BlocksActions(Character)
	then
		return nil
	end

	return Character
end

local function Extinguish(FirePit: Model, State: FirePitState, Now: number)
	State.Lit = false
	State.ExpiresAt = Now + ASH_TIME
	State.RainSince = nil

	local ServerTime = workspace:GetServerTimeNow()
	for _, Item in State.CookingItems:GetChildren() do
		local ReadyAt = Item:GetAttribute("ReadyAt") :: number?
		if ReadyAt and ReadyAt > ServerTime then
			Item:SetAttribute("Remaining", ReadyAt - ServerTime)
			Item:SetAttribute("ReadyAt", nil)
		end
	end

	State.Prompt.ActionText = "Open"
	FirePit:SetAttribute("HasAsh", true)
	FirePit:SetAttribute("Lit", false)
end

local function Relight(FirePit: Model, State: FirePitState)
	State.Lit = true
	State.ExpiresAt = os.clock() + BURN_TIME
	State.RainSince = nil

	local ServerTime = workspace:GetServerTimeNow()
	for _, Item in State.CookingItems:GetChildren() do
		local Remaining = Item:GetAttribute("Remaining") :: number?
		if Remaining then
			Item:SetAttribute("ReadyAt", ServerTime + Remaining)
			Item:SetAttribute("Remaining", nil)
		end
	end

	State.Prompt.ActionText = "Cook"
	FirePit:SetAttribute("Lit", true)
end

local function CheckFirePits()
	local Now = os.clock()
	local Raining = WeatherService:IsRaining()
	if Raining then
		local Excluded: { Instance } = { FirePitFolder }
		for _, Player in Players:GetPlayers() do
			if Player.Character then
				table.insert(Excluded, Player.Character)
			end
		end
		RainExposure.ConfigureFilter(SkyParams, Excluded)
	end

	for FirePit, State in FirePits do
		if Now >= State.ExpiresAt then
			if State.Lit then
				Extinguish(FirePit, State, Now)
			else
				FirePits[FirePit] = nil
				FirePit:Destroy()
			end
		elseif State.Lit then
			if Raining and not RainExposure.FindSurface(FirePit:GetPivot().Position, 0, SkyParams) then
				State.RainSince = State.RainSince or Now
				if Now - State.RainSince >= RAIN_TIME then
					Extinguish(FirePit, State, Now)
				end
			else
				State.RainSince = nil
			end
		end
	end

	CheckingFirePits = next(FirePits) ~= nil
	if CheckingFirePits then
		task.delay(CHECK_INTERVAL, CheckFirePits)
	end
end

function FirePitService:CanUse(Player: Player, Target: Model?): boolean
	if typeof(Target) ~= "Instance" or not Target:IsA("Model") or Target.Parent ~= FirePitFolder then
		return false
	end

	if not LayerService:CanInteract(Player, Target) then
		return false
	end

	local State = FirePits[Target]
	local Character = GetUsableCharacter(Player)
	local Root = Character and Character.PrimaryPart
	if not State or not Root or not Character or (not State.Lit and os.clock() >= State.ExpiresAt) then
		return false
	end

	local Direction = Target:GetPivot().Position - Root.Position
	if Direction.Magnitude > FirePitPlacement.UseDistance then
		return false
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, Target }
	Params.RespectCanCollide = true
	return workspace:Raycast(Root.Position, Direction, Params) == nil
end

function FirePitService:StartCooking(
	Player: Player,
	Target: Model?,
	Recipe: CookingRecipe,
	Requirements: { [string]: number }
): boolean
	local Duration = Recipe.CookingTime
	local RawItemName, RawAmount = next(Requirements)
	if not Duration or Duration <= 0 or not RawItemName or RawAmount ~= 1 or next(Requirements, RawItemName) then
		return false
	end

	if not Target or not self:CanUse(Player, Target) then
		AlertService:AlertPlayer(Player, "Get closer to a fire pit to cook.", "Warn")
		return false
	end

	local FirePit = Target :: Model
	local State = FirePits[FirePit]
	if not State.Lit or os.clock() >= State.ExpiresAt then
		AlertService:AlertPlayer(Player, "Relight the fire pit to cook.", "Warn")
		return false
	end
	if #State.CookingItems:GetChildren() + State.PendingCooks >= MAX_COOKING_ITEMS then
		AlertService:AlertPlayer(Player, "The fire pit is full. Pick up an item to make room.", "Warn")
		return false
	end

	State.PendingCooks += 1
	local Removed = InventoryService:RemoveItemFromPlayer(Player, RawItemName, 1)
	State.PendingCooks -= 1
	if Removed ~= 1 then
		return false
	end

	local Item = Instance.new("Folder")
	Item.Name = Recipe.OutputName or Recipe.Name
	Item:SetAttribute("RawItemName", RawItemName)
	Item:SetAttribute("Amount", Recipe.AmountPerCraft or 1)
	Item:SetAttribute("Duration", Duration)
	Item:SetAttribute("ReadyAt", workspace:GetServerTimeNow() + Duration)
	Item.Parent = State.CookingItems

	State.ExpiresAt = os.clock() + BURN_TIME
	if Recipe.UsesCookingPot then
		FirePit:SetAttribute("HasPot", true)
	end
	return true
end

function FirePitService:Collect(Player: Player, FirePit: Model, Item: Folder)
	if not self:CanUse(Player, FirePit) then
		return
	end

	local State = FirePits[FirePit]
	if typeof(Item) ~= "Instance" or not Item:IsA("Folder") or Item.Parent ~= State.CookingItems or Collecting[Item] then
		return
	end

	if not DataService:GetData(Player) then
		return
	end

	local ReadyAt = Item:GetAttribute("ReadyAt") :: number?
	local IsCooked = ReadyAt ~= nil and ReadyAt <= workspace:GetServerTimeNow()
	local ItemName = if IsCooked then Item.Name else Item:GetAttribute("RawItemName") :: string
	local Amount = if IsCooked then (Item:GetAttribute("Amount") :: number? or 1) else 1
	local Reward = ItemService:CreateItem(ItemName, Amount)
	if not Reward then
		return
	end

	Collecting[Item] = true
	local Added = InventoryService:GiveItemToPlayer(Player, Reward)
	if Added >= Amount then
		Item:Destroy()
	elseif Added > 0 then
		Item:SetAttribute("Amount", Amount - Added)
	end
	Collecting[Item] = nil

	if Added < Amount then
		AlertService:AlertPlayer(Player, "Not enough backpack space to collect this item.", "Warn")
	end
	if IsCooked and Added > 0 then
		QuestService:CallQuestFunction(Player, "CraftItem", ItemName, Added, FirePitPlacement.RecipeType)
	end
end

local function CreateFirePit(Pivot: CFrame, OwnerUserId: number): (Model, FirePitState)
	local FirePit = FirePitPlacement.GetTemplate():Clone()
	FirePit.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	FirePit:PivotTo(Pivot)
	FirePit:SetAttribute("OwnerUserId", OwnerUserId)
	FirePit:SetAttribute("Lit", true)
	FirePit:SetAttribute("HasAsh", false)
	FirePit:SetAttribute("HasPot", false)

	-- The ash decal's top face is the placement reference plane.
	local AshOffset = Pivot.UpVector * ASH_SURFACE_OFFSET
	for _, Part in FirePit.Ash:QueryDescendants("BasePart") :: { BasePart } do
		Part.CFrame += AshOffset
	end

	for _, Part in FirePit:QueryDescendants("BasePart") do
		Part.Anchored = true
		if not Part:IsDescendantOf(FirePit.Rocks) then
			Part.CanCollide = false
			Part.CanTouch = false
			Part.CanQuery = false
		end
	end

	local PromptPart = Instance.new("Part")
	PromptPart.Name = "CookingPrompt"
	PromptPart.Size = Vector3.one
	PromptPart.CFrame = Pivot
	PromptPart.Anchored = true
	PromptPart.Transparency = 1
	PromptPart.CanCollide = false
	PromptPart.CanTouch = false
	PromptPart.CanQuery = false
	PromptPart.Parent = FirePit
	FirePit.PrimaryPart = PromptPart

	local CookingItems = Instance.new("Folder")
	CookingItems.Name = "CookingItems"
	CookingItems.Parent = FirePit

	local Prompt = Instance.new("ProximityPrompt")
	Prompt.ObjectText = "Fire Pit"
	Prompt.ActionText = "Cook"
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.MaxActivationDistance = FirePitPlacement.UseDistance
	Prompt.Triggered:Connect(function(Player: Player)
		if not FirePitService:CanUse(Player, FirePit) then
			return
		end

		FirePitService.Client.OpenCooking:Fire(Player, FirePit)
	end)
	Prompt.Parent = FirePit

	FirePit.Destroying:Connect(function()
		FirePits[FirePit] = nil
		if FirePitsByOwner[OwnerUserId] == FirePit then
			FirePitsByOwner[OwnerUserId] = nil
		end
	end)
	CollectionService:AddTag(FirePit, FirePitPlacement.Tag)
	return FirePit, {
		Lit = true,
		ExpiresAt = os.clock() + BURN_TIME,
		CookingItems = CookingItems,
		PendingCooks = 0,
		Prompt = Prompt,
	}
end

function FirePitService:Place(Player: Player)
	local Character = GetUsableCharacter(Player)
	local Root = Character and Character.PrimaryPart
	local Tool = Character and Character:FindFirstChildWhichIsA("Tool")
	if not Character or not Root or not Tool or Tool.Name ~= FirePitPlacement.ItemName then
		return
	end

	local StackId = Tool:GetAttribute("Id")
	local Stack = if typeof(StackId) == "string" then InventoryService:GetPlayerStack(Player, StackId) else nil
	if not Stack or Stack.Name ~= FirePitPlacement.ItemName or Stack.Stack < 1 then
		return
	end

	local OwnerUserId = Player.UserId
	local PreviousFirePit = FirePitsByOwner[OwnerUserId]
	local Query = FirePitPlacement.CreateQuery(Character, PreviousFirePit)
	local Pivot, CanPlace = FirePitPlacement.Resolve(Root.CFrame, Query)
	if not CanPlace then
		AlertService:AlertPlayer(Player, "Find clear, solid ground for the fire pit.", "Warn")
		return
	end

	local FirePit, State = CreateFirePit(Pivot, OwnerUserId)
	if InventoryService:RemoveItemFromPlayer(Player, Stack.Name, 1, false, StackId) ~= 1 then
		FirePit:Destroy()
		return
	end

	local Ash = FirePit.Ash:FindFirstChildWhichIsA("BasePart")
	if Ash then
		FirePit.Destroying:Once(TerrainGroundPatch.Apply(Ash, Query.Ray))
	end

	PreviousFirePit = FirePitsByOwner[OwnerUserId]
	FirePitsByOwner[OwnerUserId] = FirePit
	FirePits[FirePit] = State
	FirePit.Parent = FirePitFolder
	if PreviousFirePit then
		FirePits[PreviousFirePit] = nil
		PreviousFirePit:Destroy()
	end

	if not CheckingFirePits then
		CheckFirePits()
	end
end

function FirePitService.KnitInit()
	InventoryService = Knit.GetService("InventoryService")
	WeatherService = Knit.GetService("WeatherService")
	AlertService = Knit.GetService("AlertService")
	LayerService = Knit.GetService("LayerService")
	CraftingService = Knit.GetService("CraftingService")
	DataService = Knit.GetService("DataService")
	ItemService = Knit.GetService("ItemService")
	QuestService = Knit.GetService("QuestService")

	FirePitFolder = Instance.new("Folder")
	FirePitFolder.Name = "FirePits"
	FirePitFolder.Parent = workspace
end

function FirePitService.KnitStart()
	FirePitService.Client.Cook:Connect(function(Player: Player, FirePit: Model, Recipe: string)
		if typeof(Recipe) == "string" then
			CraftingService:Craft(Player, Recipe, 1, FirePitPlacement.RecipeType, nil, FirePit)
		end
	end)

	FirePitService.Client.Collect:Connect(function(Player: Player, FirePit: Model, Item: Folder)
		FirePitService:Collect(Player, FirePit, Item)
	end)

	FirePitService.Client.Relight:Connect(function(Player: Player, FirePit: Model)
		if not FirePitService:CanUse(Player, FirePit) then
			return
		end

		local State = FirePits[FirePit]
		if not State.Lit then
			Relight(FirePit, State)
		end
	end)
end

return FirePitService
