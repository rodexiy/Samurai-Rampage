local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ClothingShopConfig = require(ReplicatedStorage.Shared.ClothingShopConfig)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local PlaceCharacter = require(ReplicatedStorage.Shared.Utils.PlaceCharacter)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

type State = ClothingShopConfig.State
type Session = {
	Character: Model,
	Layer: number,
	Offers: { ClothingShopConfig.Offer },
	Return: CFrame,
	Connections: { RBXScriptConnection },
}

-- Lets players try on, buy and change clothes at a stall. Each customer stands in front of the stall's
-- camera in a Layer of their own, so nobody can get in the way, and goes back to where they were after.
local ClothingShopService = Knit.CreateService({
	Name = "ClothingShopService",
	Client = {
		Opened = Knit.CreateSignal(),
		Closed = Knit.CreateSignal(),
	},
})

local GROUND_SEARCH_DISTANCE = 12
local Sessions: { [Player]: Session } = {}

local AlertService
local BowService
local CharacterService
local DataService
local EquipmentService
local InventoryService
local InventoryStackService
local ItemPurchaseService
local ItemService
local LayerService
local RaceTraitService
local TetsuService
local WeaponService

local function CanBrowse(Player: Player, Character: Model): boolean
	local Root = Character.PrimaryPart
	return Root ~= nil
		and not Root.Anchored
		and LayerService:GetLayer(Player) == LayerUtil.PublicLayerId
		and not Player:GetAttribute("InCombat")
		and not Player:GetAttribute("InDialog")
		and not Character:GetAttribute("InDialog")
		and not Character:GetAttribute("Died")
		and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Ragdoll")
		and not Character:GetAttribute("Mounted")
		and not Character:GetAttribute("Meditating")
end

local function FindOwned(Player: Player, ItemName: string): { [string]: any }?
	for _, Item in InventoryStackService:GetData(Player).Inventory do
		if Item.Name == ItemName then
			return Item
		end
	end

	return nil
end

local function GetOwned(Player: Player): { [string]: boolean }
	local Owned = {}
	for _, Default in EquipmentService:GetDefaults(Player) do
		Owned[Default] = true
	end
	for _, Item in InventoryStackService:GetData(Player).Inventory do
		local ItemData = ItemService:GetItemData(Item.Name)
		if ItemData and ItemData.Class == "Equipable" and ClothingShopConfig.IsClothing(ItemData.Type) then
			Owned[Item.Name] = true
		end
	end

	return Owned
end

local function GetWorn(Player: Player): { [string]: string }
	local Equipped = DataService:GetData(Player).Equipped
	local Worn = {}
	for _, Category in ClothingShopConfig.Categories do
		for _, Slot in Category.Slots do
			Worn[Slot] = Equipped[Slot] or EquipmentService:GetDefault(Player, Slot)
		end
	end

	return Worn
end

local function GetState(Player: Player, Session: Session): State
	local Offers = {}
	for _, Offer in Session.Offers do
		table.insert(Offers, { Name = Offer.Name, Price = RaceTraits.GetPrice(Session.Character, Offer.Price) })
	end

	return {
		Tetsu = TetsuService:GetTetsu(Player),
		Offers = Offers,
		Owned = GetOwned(Player),
		Worn = GetWorn(Player),
		Defaults = EquipmentService:GetDefaults(Player),
	}
end

local function PutAwayItems(Player: Player, Character: Model)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Humanoid:UnequipTools()
	end
	if Character:GetAttribute("BowEquipped") then
		BowService:SetInHand(Player, false)
	end
	-- Yields until the blade is in the sheath.
	task.spawn(WeaponService.Equip, WeaponService, Character, false)
end

function ClothingShopService:Close(Player: Player)
	local Session = Sessions[Player]
	if not Session then
		return
	end

	Sessions[Player] = nil
	for _, Connection in Session.Connections do
		Connection:Disconnect()
	end

	local Character = Session.Character
	local Root = Character.PrimaryPart
	if Root and Character:IsDescendantOf(workspace) then
		Character:SetAttribute("InDialog", nil)
		PlaceCharacter(Character, Session.Return)
		Root.Anchored = false
	end
	if Player.Parent == Players then
		Player:SetAttribute("InDialog", nil)
		self.Client.Closed:Fire(Player)
	end

	LayerService:DestroyLayer(Session.Layer)
end

local function BindSession(Player: Player, Session: Session)
	local function Close()
		if Sessions[Player] == Session then
			ClothingShopService:Close(Player)
		end
	end

	for _, Attribute in { "Died", "Downed" } do
		table.insert(Session.Connections, Session.Character:GetAttributeChangedSignal(Attribute):Connect(Close))
	end
	table.insert(Session.Connections, Player.CharacterRemoving:Connect(Close))
end

function ClothingShopService:Open(Player: Player, Prompt: ProximityPrompt)
	local Shop = Prompt:FindFirstAncestorWhichIsA("Folder")
	local Character = Player.Character
	if Sessions[Player] or not Character or not Shop or not Shop:HasTag(ClothingShopConfig.Tag) then
		return
	end

	local Offers = ClothingShopConfig.Shops[Shop:GetAttribute(ClothingShopConfig.ShopAttribute)]
	local Stand = Shop:FindFirstChild("CharacterCFrame") :: BasePart?
	local View = Shop:FindFirstChild("Camera") :: BasePart?
	if not Offers or not Stand or not View then
		return
	end

	local Layer = if CanBrowse(Player, Character) then LayerService:CreateLayer("Clothing Shop") else nil
	if not Layer or not LayerService:SetLayer(Player, Layer) then
		if Layer then
			LayerService:DestroyLayer(Layer)
		end
		AlertService:AlertPlayer(Player, "You cannot change clothes right now.", "Warn")
		return
	end

	local Session: Session = {
		Character = Character,
		Layer = Layer,
		Offers = Offers,
		Return = Character:GetPivot(),
		Connections = {},
	}
	Sessions[Player] = Session

	PutAwayItems(Player, Character)
	Player:SetAttribute("InDialog", true)
	Character:SetAttribute("InDialog", true)
	Character.PrimaryPart.Anchored = true
	-- The part gives the place and the facing; the height is the character's own, since races differ in size.
	PlaceCharacter(Character, CharacterService:GetGroundedCFrame(Character, Stand.CFrame, { Shop }, {
		Origin = Stand.Position,
		Distance = GROUND_SEARCH_DISTANCE,
	}))
	BindSession(Player, Session)

	self.Client.Opened:Fire(Player, GetState(Player, Session), View.CFrame)
end

function ClothingShopService:Buy(Player: Player, ItemName: any): State?
	local Session = Sessions[Player]
	if not Session then
		return nil
	end

	for _, Offer in Session.Offers do
		if Offer.Name == ItemName and not GetOwned(Player)[ItemName]
			and not RaceTraitService:RefusesToWear(Player, ItemName)
			and ItemPurchaseService:Purchase(Player, Offer.Name, Offer.Price) then
			DataService:Checkpoint(Player)
			break
		end
	end

	return GetState(Player, Session)
end

-- Leaves the slot with its default clothes, or bare for a shirt when Shirtless is set.
local function TakeOff(Player: Player, Slot: string, Shirtless: boolean): boolean
	local Equipped = InventoryStacks.Assignments(InventoryStackService:GetData(Player), "Equipped")[Slot]
	if Equipped and not InventoryService:UnequipEquipmentSlot(Player, Slot, Equipped) then
		return false
	end
	if Slot == "Torso" then
		EquipmentService:SetShirtless(Player, Shirtless)
	end

	return true
end

function ClothingShopService:Wear(Player: Player, ItemName: any): State?
	local Session = Sessions[Player]
	local ItemData = if typeof(ItemName) == "string" then ItemService:GetItemData(ItemName) else nil
	if not Session or not ItemData or not GetOwned(Player)[ItemName] then
		return Session and GetState(Player, Session)
	end

	local Slot = ItemData.Type
	if GetWorn(Player)[Slot] ~= ItemName then
		local Item = FindOwned(Player, ItemName)
		if EquipmentService:GetDefaults(Player)[Slot] == ItemName then
			TakeOff(Player, Slot, false)
		elseif Item then
			InventoryService:EquipEquipmentSlot(Player, Slot, InventoryStacks.Key(Item))
		end
	end

	return GetState(Player, Session)
end

function ClothingShopService:TakeOff(Player: Player, Slot: any): State?
	local Session = Sessions[Player]
	if not Session then
		return nil
	end

	local Worn = if ClothingShopConfig.IsClothing(Slot) then GetWorn(Player)[Slot] else nil
	if Worn and ClothingShopConfig.CanTakeOff(EquipmentService:GetDefaults(Player), Slot, Worn) then
		TakeOff(Player, Slot, true)
	end

	return GetState(Player, Session)
end

function ClothingShopService.Client:Buy(Player: Player, ItemName: string): State?
	return self.Server:Buy(Player, ItemName)
end

function ClothingShopService.Client:Wear(Player: Player, ItemName: string): State?
	return self.Server:Wear(Player, ItemName)
end

function ClothingShopService.Client:TakeOff(Player: Player, Slot: string): State?
	return self.Server:TakeOff(Player, Slot)
end

function ClothingShopService.Client:Close(Player: Player)
	self.Server:Close(Player)
end

function ClothingShopService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	BowService = Knit.GetService("BowService")
	CharacterService = Knit.GetService("CharacterService")
	DataService = Knit.GetService("DataService")
	EquipmentService = Knit.GetService("EquipmentService")
	InventoryService = Knit.GetService("InventoryService")
	InventoryStackService = Knit.GetService("InventoryStackService")
	ItemPurchaseService = Knit.GetService("ItemPurchaseService")
	ItemService = Knit.GetService("ItemService")
	LayerService = Knit.GetService("LayerService")
	RaceTraitService = Knit.GetService("RaceTraitService")
	TetsuService = Knit.GetService("TetsuService")
	WeaponService = Knit.GetService("WeaponService")

	Players.PlayerRemoving:Connect(function(Player: Player)
		ClothingShopService:Close(Player)
	end)
end

return ClothingShopService
