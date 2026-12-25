local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local InventoryGrid = require(ReplicatedStorage.Shared.Utils.InventoryGrid)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)
local RealmStorageConfig = require(ReplicatedStorage.Shared.RealmStorageConfig)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)

type ItemData = { [string]: any }
type Dimensions = RealmStorageConfig.Dimensions
type Chest = {
	Inventory: { ItemData },
	Positions: { [string]: InventoryGrid.Placement },
}
type Session = { Object: Model, Id: string, Token: string, Dimensions: Dimensions, LastRequestId: number }

local RealmStorageService = Knit.CreateService({
	Name = "RealmStorageService",
	Client = {
		Opened = Knit.CreateSignal(),
		Updated = Knit.CreateSignal(),
		Closed = Knit.CreateSignal(),
		Request = Knit.CreateSignal(),
	},
})

local DataService, RealmService, ItemService, InventoryService, InventoryGridService, InventoryStackService
local QuestService
local Sessions: { [Player]: Session } = {}

local function CanAccess(Player: Player, Object: Model): boolean
	local Realm = RealmService:GetRealm(Player)
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	return Realm ~= nil and Realm:GetAttribute("OwnerId") == Player.UserId and Realm:GetAttribute("Loaded") == true
		and not Realm:GetAttribute("Unloading") and Object.Parent ~= nil and Object.Parent == Realm:FindFirstChild("PlacedObjects")
		and Object:GetAttribute("RealmId") == Player.UserId and Character ~= nil and Character:IsDescendantOf(Realm)
		and Character:GetAttribute("InRealm") == true and not Character:GetAttribute("RealmEditing")
		and not Player:GetAttribute("InCombat") and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("InWater")
		and Root ~= nil and Object.PrimaryPart ~= nil and Humanoid ~= nil and Humanoid.Health > 0
		and (Root.Position - Object.PrimaryPart.Position).Magnitude <= RealmStorageConfig.Range
end

local function ResolveChestPositions(
	Items: { ItemData },
	Saved: { [string]: InventoryGrid.Position },
	Size: Dimensions
): { [string]: InventoryGrid.Placement }
	local Entries = {}
	for _, Item in Items do
		table.insert(Entries, ItemService:ImplementData(Item))
	end

	local Positions, Overflow = InventoryGridService:ResolvePositions(Entries, Saved, Size.Columns, Size.Rows)
	local Row = Size.Rows + 1
	-- Keep items that no longer fit accessible below the chest's configured capacity.
	for _, Item in Overflow do
		local Id = InventoryStacks.Key(Item)
		local Previous = Saved[Id]
		local Rotated = Previous ~= nil and Previous.Rotated
		local Placement = InventoryGrid.Placement(Item, 1, Row, Rotated)
		if Placement.Width > Size.Columns then
			Placement = InventoryGrid.Placement(Item, 1, Row, not Rotated)
		end
		Positions[Id] = Placement
		Row += Placement.Height
	end

	return Positions
end

local function GetChest(Data: ItemData, Id: string, Size: Dimensions): Chest
	Data.Realm.Storage = Data.Realm.Storage or {}
	local Saved = Data.Realm.Storage[Id]
	if not Saved then
		return { Inventory = {}, Positions = {} }
	end

	return {
		Inventory = Saved.Inventory,
		Positions = ResolveChestPositions(Saved.Inventory, Saved.Positions or {}, Size),
	}
end

local function SaveChest(Data: ItemData, Id: string, Chest: Chest)
	Data.Realm.Storage[Id] = if #Chest.Inventory > 0 then {
		Inventory = Chest.Inventory,
		Positions = InventoryGrid.SavePositions(Chest.Positions),
	} else nil
end

local function GetSnapshot(Chest: Chest, Size: Dimensions): ItemData
	local Entries = {}
	for _, Item in Chest.Inventory do
		local Entry = ItemService:ImplementData(Item)
		Entry.StackData = InventoryStacks.Metadata(Item)
		table.insert(Entries, Entry)
	end

	local DisplayRows = Size.Rows
	for _, Position in Chest.Positions do
		DisplayRows = math.max(DisplayRows, Position.Row + Position.Height - 1)
	end

	return { Entries = Entries, Positions = Chest.Positions, DisplayRows = DisplayRows }
end

local function RemoveAmount(Items: { ItemData }, Positions: ItemData, Item: ItemData, Amount: number)
	Item.Stack -= Amount
	if Item.Stack > 0 then
		return
	end

	table.remove(Items, table.find(Items, Item))
	Positions[InventoryStacks.Key(Item)] = nil
end

local function Deposit(Player: Player, Data: ItemData, Chest: Chest, Size: Dimensions, Request: ItemData): string?
	local Source = InventoryStacks.Find(Data.Inventory, Request.Id)
	if not Source or Source.Stack ~= Request.Stack then
		return "The item quantity changed. Try again."
	end

	local Definition = ItemService:GetItemData(Source.Name)
	if not Definition or Definition.Hidden or Definition.Class == "Skill" or Definition.Class == "Stance" or Source.QuestLoan then
		return "This item cannot be stored."
	end
	for _, Kind in { "Equipped", "Hotbar" } do
		for _, Id in InventoryStacks.Assignments(Data, Kind) do
			if Id == Request.Id then
				return "Unequip this item and remove it from the hotbar before storing it."
			end
		end
	end

	local Amount, Updates, NewItems, Positions = InventoryStackService:PlanGridTransfer(Chest, Source, {
		Columns = Size.Columns, Rows = Size.Rows, Positions = Chest.Positions,
	}, Request)
	if Amount <= 0 then
		return "The item doesn't fit here or the stack has changed."
	end

	InventoryGridService:GetLayout(Player)
	RemoveAmount(Data.Inventory, Data.Backpack.Positions, Source, Amount)
	Data.Backpack.Revision += 1
	for _, Item in Chest.Inventory do
		Item.Stack = Updates[InventoryStacks.Key(Item)] or Item.Stack
	end
	for _, Item in NewItems do
		table.insert(Chest.Inventory, Item)
	end
	Chest.Positions = Positions
	return nil
end

local function Withdraw(Player: Player, Data: ItemData, Chest: Chest, Request: ItemData): (string?, boolean)
	local Source = InventoryStacks.Find(Chest.Inventory, Request.Id)
	if not Source or Source.Stack ~= Request.Stack then
		return "The item quantity changed. Try again.", false
	end

	local Layout = InventoryGridService:GetLayout(Player)
	local Amount, Updates, NewItems, Positions = InventoryStackService:PlanGridTransfer(Data, Source, Layout, Request)
	if Amount <= 0 then
		return "The item doesn't fit here or the stack has changed.", false
	end

	RemoveAmount(Chest.Inventory, Chest.Positions, Source, Amount)
	if #NewItems == 0 then
		Data.Backpack.Revision += 1
	end
	return nil, InventoryService:ApplyPlannedAddition(Player, Data, Updates, NewItems, Positions)
end

local function UpdateChest(Chest: Chest, Size: Dimensions, Request: ItemData): string?
	if Request.Kind == "Merge" then
		local Source, Target, Amount, Reason = InventoryStackService:PlanMerge(
			Chest, Request.Id, Request.Target, Request.Stack, Request.TargetStack
		)
		if not Source or not Target then
			return Reason
		end
		Target.Stack += Amount
		RemoveAmount(Chest.Inventory, Chest.Positions, Source, Amount)
		return nil
	end

	local Raw = InventoryStacks.Find(Chest.Inventory, Request.Id)
	if not Raw or Raw.Stack ~= Request.Stack then
		return "The item quantity changed. Try again."
	end
	local Candidate = InventoryGrid.Placement(ItemService:ImplementData(Raw), Request.Column, Request.Row, Request.Rotated)
	if not InventoryGrid.Fits(Chest.Positions, Candidate, Size.Columns, Size.Rows, Request.Id) then
		return "That space is blocked."
	end
	Chest.Positions[Request.Id] = Candidate
	return nil
end

local function IsGridRequest(Request: ItemData): boolean
	if Request.Target ~= nil or Request.Kind == "Merge" then
		return Request.Kind ~= "Move" and typeof(Request.Target) == "string" and #Request.Target <= 160
			and InventoryGrid.IsInteger(Request.TargetStack) and Request.TargetStack > 0
	end
	if Request.Column ~= nil or Request.Kind == "Move" then
		return InventoryGrid.IsInteger(Request.Column) and InventoryGrid.IsInteger(Request.Row)
			and typeof(Request.Rotated) == "boolean"
	end
	return true
end

function RealmStorageService:Close(Player: Player)
	local Session = Sessions[Player]
	if Session then
		Sessions[Player] = nil
		self.Client.Closed:Fire(Player, Session.Token)
	end
end

function RealmStorageService:CanRemove(Data: ItemData, Id: string): boolean
	local Chest = Data.Realm.Storage and Data.Realm.Storage[Id]
	return Chest == nil or #Chest.Inventory == 0
end

function RealmStorageService:Register(Owner: Player, Object: PVInstance, Id: string, Asset: Building.AssetKey)
	local Size = RealmStorageConfig.GetDimensions(Asset)
	if not Size or not Object:IsA("Model") or not Object.PrimaryPart then
		return
	end

	local Prompt = Instance.new("ProximityPrompt")
	Prompt.Name = "RealmStoragePrompt"
	Prompt.ActionText = "Open"
	Prompt.ObjectText = Object:GetAttribute("DisplayName") or "Simple Chest"
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt.MaxActivationDistance = RealmStorageConfig.Range
	Prompt.RequiresLineOfSight = false
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.Triggered:Connect(function(Player: Player)
		if Player ~= Owner or not CanAccess(Player, Object) then
			return
		end
		local Data = DataService:GetData(Player)
		if not Data then
			return
		end

		local Token = HttpService:GenerateGUID(false)
		Sessions[Player] = { Object = Object, Id = Id, Token = Token, Dimensions = Size, LastRequestId = 0 }
		self.Client.Opened:Fire(Player, Token, Object, Prompt.ObjectText, Size, GetSnapshot(GetChest(Data, Id, Size), Size))
		QuestService:CallQuestFunction(Player, "ChestOpened", Id)
	end)
	Prompt.Parent = Object
	Object.Destroying:Once(function()
		local Session = Sessions[Owner]
		if Session and Session.Object == Object then
			self:Close(Owner)
		end
	end)
end

function RealmStorageService.KnitInit()
	QuestService = Knit.GetService("QuestService")
	DataService = Knit.GetService("DataService")
	RealmService = Knit.GetService("RealmService")
	ItemService = Knit.GetService("ItemService")
	InventoryService = Knit.GetService("InventoryService")
	InventoryGridService = Knit.GetService("InventoryGridService")
	InventoryStackService = Knit.GetService("InventoryStackService")
end

function RealmStorageService.KnitStart()
	RealmStorageService.Client.Request:Connect(function(Player: Player, Request: any)
		local Session = Sessions[Player]
		if not Session or typeof(Request) ~= "table" or Request.Token ~= Session.Token then
			return
		end
		if Request.Kind == "Close" or not CanAccess(Player, Session.Object) then
			RealmStorageService:Close(Player)
			return
		end
		local Transfer = Request.Kind == "Deposit" or Request.Kind == "Withdraw"
		if (not Transfer and Request.Kind ~= "Move" and Request.Kind ~= "Merge") or typeof(Request.Id) ~= "string"
			or #Request.Id > 160 or not InventoryGrid.IsInteger(Request.Stack) or Request.Stack < 1
			or not InventoryGrid.IsInteger(Request.RequestId) or Request.RequestId <= Session.LastRequestId
			or not IsGridRequest(Request) then
			return
		end
		Session.LastRequestId = Request.RequestId

		local Data = InventoryStackService:GetData(Player)
		if not Data then
			RealmStorageService:Close(Player)
			return
		end
		local Size = Session.Dimensions
		local Chest = GetChest(Data, Session.Id, Size)
		local Error, HotbarChanged
		if Request.Kind == "Deposit" then
			Error = Deposit(Player, Data, Chest, Size, Request)
		elseif Request.Kind == "Withdraw" then
			Error, HotbarChanged = Withdraw(Player, Data, Chest, Request)
		else
			Error = UpdateChest(Chest, Size, Request)
		end
		local BackpackRevision: number? = nil
		if not Error then
			Chest.Positions = ResolveChestPositions(Chest.Inventory, InventoryGrid.SavePositions(Chest.Positions), Size)
			SaveChest(Data, Session.Id, Chest)
			if Transfer then
				BackpackRevision = InventoryService:UpdateUI(Player, HotbarChanged == true)
			end
		end
		RealmStorageService.Client.Updated:Fire(Player, Session.Token, Request.RequestId, GetSnapshot(Chest, Size), Error, BackpackRevision)
	end)
	Players.PlayerRemoving:Connect(function(Player: Player)
		Sessions[Player] = nil
	end)
end

return RealmStorageService
