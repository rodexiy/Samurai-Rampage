local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local TetsuService = Knit.GetService("TetsuService")
local InventoryService = Knit.GetService("InventoryService")
local Quest = Knit.GetService("QuestService"):GetQuestData("GettingWood")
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
	AlertService:AlertPlayer(Player, "Minokichi bought " .. WoodToSell .. " Wood Logs for " .. Tetsu .. " Tetsu.", "Success")
end

local Trees = {
	Normal = {
		[1] = {
			npcName = "Minokichi",
			npcText = "What brings you this way?",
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
					text = "Do you need any help?",
					nextDialog = 3,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Offer"
					end,
				},
				[4] = {
					text = "How much wood do you need?",
					nextDialog = 4,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Collect"
					end,
				},
				[5] = {
					text = "Here are your 20 Wood Logs.",
					nextDialog = function(Player: Player): number
						return if Quest.Deliver(Player) then 5 else 1
					end,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Deliver"
					end,
				},
				[3] = { text = "Maybe later." },
			},
		},

		[2] = {
			npcName = "Minokichi",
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

		[3] = {
			npcName = "Minokichi",
			customText = function(Player: Player): string
				return if Quest.HasAxe(Player)
					then "I need 20 Wood Logs. Bring them to me and I'll give you the blueprint to make your own axe."
					else "I need 20 Wood Logs. I'll lend you an axe to cut them. Bring me the logs and you can keep the axe. I'll teach you how to make one, too."
			end,
			answers = {
				[6] = {
					text = "I'll gather the wood.",
					nextDialog = function(Player: Player): number
						local Accepted, Failure = Quest.Accept(Player)
						return if Accepted then 4 elseif Failure == "NoRoomForAxe" then 6 else 1
					end,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Offer"
					end,
				},
				[7] = { text = "Maybe later.", nextDialog = 1 },
			},
		},

		[4] = {
			npcName = "Minokichi",
			npcText = "Use your axe to cut trees. Bring me 20 Wood Logs.",
			answers = { [8] = { text = "I'll be back." } },
		},

		[5] = {
			npcName = "Minokichi",
			npcText = "Thanks for the wood. Here's the blueprint so you can make another axe.",
			answers = { [9] = { text = "Thanks." } },
		},

		[6] = {
			npcName = "Minokichi",
			npcText = "That axe won't fit in your pack. Make some room for it and come back.",
			answers = { [10] = { text = "I'll be back." } },
		},

		priority = 0,
	},
}

return {
	NPCNames = { "Minokichi" },
	DisplayName = "Minokichi",
	SetHumanoidDisplayName = true,
	Trees = Trees,
}
