local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local TrinketService = Knit.CreateService({ Name = "TrinketService", Client = {} })
local DataService
local InventoryService
local ItemService
local TetsuService

type Offer = {
	Total: number,
	Items: { [string]: { Amount: number, UnitPrice: number } },
}

local function GetPrice(Definition: { [string]: any }?): number?
	if not Definition or Definition.Class ~= "Resource" or Definition.Type ~= "Trinket" then
		return nil
	end

	local Price = Definition.SellPrice
	return if typeof(Price) == "number" and Price > 0 and Price % 1 == 0 then Price else nil
end

function TrinketService:GetOffer(Player: Player): Offer?
	local Data = DataService:GetData(Player)
	if not Data then
		return nil
	end

	local Offer: Offer = { Total = 0, Items = {} }
	for _, Item in Data.Inventory do
		if Item.Stack <= 0 then
			continue
		end

		local Entry = Offer.Items[Item.Name]
		if not Entry then
			local UnitPrice = GetPrice(ItemService:GetItemData(Item.Name))
			if not UnitPrice then
				continue
			end

			Entry = { Amount = 0, UnitPrice = UnitPrice }
			Offer.Items[Item.Name] = Entry
		end

		Entry.Amount += Item.Stack
		Offer.Total += Item.Stack * Entry.UnitPrice
	end

	return if Offer.Total > 0 then Offer else nil
end

function TrinketService:SellAll(Player: Player, Offer: Offer): boolean
	local Current = self:GetOffer(Player)
	if not Current or Current.Total ~= Offer.Total then
		return false
	end

	-- Different trinkets can have the same total value.
	for Name, Entry in Current.Items do
		local Quoted = Offer.Items[Name]
		if not Quoted or Quoted.Amount ~= Entry.Amount or Quoted.UnitPrice ~= Entry.UnitPrice then
			return false
		end
	end

	local Total = 0
	for Name, Entry in Current.Items do
		local Removed = InventoryService:RemoveItemFromPlayer(Player, Name, Entry.Amount)
		Total += Removed * Entry.UnitPrice
	end

	if Total > 0 then
		TetsuService:AddTetsu(Player, Total)
	end
	return Total == Offer.Total
end

function TrinketService.KnitInit()
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	TetsuService = Knit.GetService("TetsuService")
end

return TrinketService
