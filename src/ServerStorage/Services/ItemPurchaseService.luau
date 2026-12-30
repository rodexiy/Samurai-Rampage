local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

-- Sells items for Tetsu, at the price the player's race pays, and tells the player how it went.
local ItemPurchaseService = Knit.CreateService({ Name = "ItemPurchaseService" })

local AlertService
local InventoryService
local ItemService
local RaceTraitService
local TetsuService

function ItemPurchaseService:Purchase(Player: Player, ItemName: string, BasePrice: number): boolean
	local ItemData = ItemService:GetItemData(ItemName)
	if not ItemData or RaceTraitService:RefusesItem(Player, ItemName) then
		return false
	end
	if not InventoryService:CanReceiveItem(Player, { Name = ItemName, Stack = 1 }) then
		AlertService:AlertPlayer(Player, "Not enough backpack space.", "Error")
		return false
	end

	local Price = RaceTraits.GetPrice(Player.Character, BasePrice)
	if not TetsuService:RemoveTetsu(Player, Price) then
		AlertService:AlertPlayer(Player, "You don't have enough Tetsu.", "Error")
		return false
	end

	InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(ItemName, 1))
	AlertService:AlertPlayer(Player, "You bought " .. ItemData.DisplayName .. " for " .. Price .. " Tetsu.", "Success")
	return true
end

function ItemPurchaseService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	RaceTraitService = Knit.GetService("RaceTraitService")
	TetsuService = Knit.GetService("TetsuService")
end

return ItemPurchaseService
