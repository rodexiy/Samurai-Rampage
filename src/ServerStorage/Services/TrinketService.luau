local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)

export type Offer = {
	Name: string,
	DisplayName: string,
	Amount: number,
	UnitPrice: number,
}

local TrinketService = Knit.CreateService({ Name = "TrinketService", Client = {} })
local DataService
local InventoryService
local ItemService
local TetsuService

local function GetPrice(Definition: { [string]: any }?): number?
	if not Definition or Definition.Class ~= "Resource" or Definition.Type ~= "Trinket" then
		return nil
	end

	local Price = Definition.SellPrice
	return if typeof(Price) == "number" and Price > 0 and Price % 1 == 0 then Price else nil
end

function TrinketService:GetOffers(Player: Player): { Offer }
	local Data = DataService:GetData(Player)
	local ByName: { [string]: Offer } = {}
	local Offers: { Offer } = {}
	if not Data then
		return Offers
	end

	for _, Item in Data.Inventory do
		if Item.Stack <= 0 then
			continue
		end

		local Offer = ByName[Item.Name]
		if Offer then
			Offer.Amount += Item.Stack
		else
			local Definition = ItemService:GetItemData(Item.Name)
			local UnitPrice = GetPrice(Definition)
			if UnitPrice then
				Offer = {
					Name = Item.Name,
					DisplayName = Definition.DisplayName or Item.Name,
					Amount = Item.Stack,
					UnitPrice = UnitPrice,
				}
				ByName[Item.Name] = Offer
				table.insert(Offers, Offer)
			end
		end
	end

	table.sort(Offers, function(Left: Offer, Right: Offer): boolean
		return Left.DisplayName < Right.DisplayName
	end)
	return Offers
end

function TrinketService:Sell(Player: Player, Offer: Offer): boolean
	local Data = DataService:GetData(Player)
	local UnitPrice = GetPrice(ItemService:GetItemData(Offer.Name))
	if not Data or not UnitPrice or UnitPrice ~= Offer.UnitPrice
		or InventoryStacks.Count(Data.Inventory, Offer.Name) ~= Offer.Amount then
		return false
	end

	local Removed = InventoryService:RemoveItemFromPlayer(Player, Offer.Name, Offer.Amount)
	if Removed > 0 then
		TetsuService:AddTetsu(Player, Removed * UnitPrice)
	end
	return Removed == Offer.Amount
end

function TrinketService.KnitInit()
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	TetsuService = Knit.GetService("TetsuService")
end

return TrinketService
