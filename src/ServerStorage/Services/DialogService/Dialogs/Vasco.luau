local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local TetsuService = Knit.GetService("TetsuService")
local InventoryService = Knit.GetService("InventoryService")
local DialogService = Knit.GetService("DialogService")
local AlertService = Knit.GetService("AlertService")

local WOOD_ITEM_NAME = "WoodLog"
local WOOD_PER_BUNDLE = 5
local TETSU_PER_BUNDLE = 50
local function GetWoodStack(Player: Player): number
	local Item = InventoryService:GetPlayerItemByName(Player, WOOD_ITEM_NAME)
	return if Item then Item.Stack or 0 else 0
end

local function GetWoodSale(Player: Player): (number, number)
	local Stack = GetWoodStack(Player)
	local Bundles = math.floor(Stack / WOOD_PER_BUNDLE)
	local WoodToSell = Bundles * WOOD_PER_BUNDLE

	return WoodToSell, Bundles * TETSU_PER_BUNDLE
end

local function GetTetsuForWoodAmount(Amount: number): number
	return math.floor(Amount / WOOD_PER_BUNDLE) * TETSU_PER_BUNDLE
end

local function GetWoodSaleForAmount(Player: Player, Amount: number): (number, number)
	if GetWoodStack(Player) < Amount then
		return 0, 0
	end

	return Amount, GetTetsuForWoodAmount(Amount)
end

local function SellWood(Player: Player, Amount: number?)
	local WoodToSell, Tetsu
	if Amount then
		WoodToSell, Tetsu = GetWoodSaleForAmount(Player, Amount)
	else
		WoodToSell, Tetsu = GetWoodSale(Player)
	end

	if WoodToSell <= 0 then
		AlertService:AlertPlayer(Player, "You don't have enough Wood Logs to sell.", "Error")
		return
	end

	InventoryService:RemoveItemFromPlayer(Player, WOOD_ITEM_NAME, WoodToSell)
	TetsuService:AddTetsu(Player, Tetsu)
	AlertService:AlertPlayer(Player, "Vasco bought " .. WoodToSell .. " Wood Logs for " .. Tetsu .. " Tetsu.", "Success")
end

return {
	Normal = {
		[1] = {
			npcName = "Vasco",
			npcText = "Got wood to sell? I pay 50 Tetsu for every 5 Wood Logs.",
			answers = {
				[1] = {
					text = "I want to sell Wood Logs.",
					nextDialog = 2,
					validateAnswer = function(Player)
						local WoodToSell = GetWoodSale(Player)
						return WoodToSell > 0
					end,
				},
				[2] = {
					text = "Could I have an axe?",
					validateAnswer = function(Player: Player): boolean
						return DialogService:CanOfferStarterTool(Player, "Axe")
					end,
					callback = function(Player: Player)
						DialogService:GiveStarterTool(Player, "Axe")
					end,
				},
				[3] = { text = "Maybe later." },
			},
		},

		[2] = {
			npcName = "Vasco",
			npcText = "",
			customText = function(Player: Player)
				local WoodToSell, Tetsu = GetWoodSale(Player)
				return "I can buy up to " .. WoodToSell .. " Wood Logs for " .. Tetsu .. " Tetsu."
			end,
			answers = {
				[1] = {
					text = "",
					customText = function()
						return "Sell 5 Wood Logs [" .. GetTetsuForWoodAmount(5) .. " Tetsu]"
					end,
					callback = function(Player)
						SellWood(Player, 5)
					end,
				},
				[2] = {
					text = "",
					customText = function()
						return "Sell 25 Wood Logs [" .. GetTetsuForWoodAmount(25) .. " Tetsu]"
					end,
					callback = function(Player)
						SellWood(Player, 25)
					end,
				},
				[3] = {
					text = "",
					customText = function()
						return "Sell 50 Wood Logs [" .. GetTetsuForWoodAmount(50) .. " Tetsu]"
					end,
					callback = function(Player)
						SellWood(Player, 50)
					end,
				},
				[4] = {
					text = "",
					customText = function(Player: Player)
						local WoodToSell, Tetsu = GetWoodSale(Player)
						return "Sell all (" .. WoodToSell .. " Wood Logs) [" .. Tetsu .. " Tetsu]"
					end,
					callback = SellWood,
				},
				[5] = { text = "Never mind." },
			},
		},

		priority = 0,
	},
}
