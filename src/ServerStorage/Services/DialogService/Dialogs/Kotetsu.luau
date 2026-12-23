local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local TetsuService = Knit.GetService("TetsuService")
local InventoryService = Knit.GetService("InventoryService")
local Quest = Knit.GetService("QuestService"):GetQuestData("GettingStone")

local ores = {
	["Coal"] = 5,
	["IronOre"] = 10,
	["GoldOre"] = 25,
}

local function GetOres(Player: Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Item = Character:FindFirstChildWhichIsA("Tool")
	if not Item then
		return
	end
	if ores[Item.Name] == nil then
		return
	end

	return ores[Item.Name] * Item:GetAttribute("Stack"), Item
end

local Kotetsu = {
	Normal = {
		[1] = {
			npcName = "Kotetsu",
			npcText = "Hello, how can i help you?",
			answers = {
				[1] = {
					text = "I want to sell some ores..",
					nextDialog = 2,
					validateAnswer = function(Player: Player): boolean
						return GetOres(Player) ~= nil
					end,
				},
				[2] = {
					text = "Do you need any help?",
					nextDialog = 3,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Offer"
					end,
				},
				[3] = {
					text = "How much Stone do you need?",
					nextDialog = function(Player: Player): number
						return if Quest.BorrowPickaxe(Player) then 4 else 6
					end,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Mine"
					end,
				},
				[4] = {
					text = "I've collected 25 Stone.",
					nextDialog = function(Player: Player): number
						local Finished, Failure = Quest.Finish(Player)
						return if Finished then 5 elseif Failure == "NoRoomForPickaxe" then 6 else 1
					end,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Return"
					end,
				},
				[5] = { text = "..." },
			},
		},

		[2] = {
			npcName = "Kotetsu",
			npcText = "",
			customText = function(Player: Player): string
				local Total = GetOres(Player)
				return "I can buy what you have for " .. (Total or 0) .. " Tetsu"
			end,
			answers = {
				[1] = {
					text = "ok",
					callback = function(Player: Player)
						local Total, Item = GetOres(Player)
						if not Total or not Item then
							return
						end

						InventoryService:RemoveItemFromPlayer(Player, Item.Name, Item:GetAttribute("Stack"))
						TetsuService:AddTetsu(Player, Total)
					end,
				},
				[2] = { text = "..." },
			},
		},

		[3] = {
			npcName = "Kotetsu",
			npcText = "I need 25 Stone. If you need a pickaxe, I'll lend you one. Come back when you're done.",
			answers = {
				[1] = {
					text = "I'll collect the Stone.",
					nextDialog = function(Player: Player): number
						local Accepted, Failure = Quest.Accept(Player)
						return if Accepted then 4 elseif Failure == "NoRoomForPickaxe" then 6 else 1
					end,
					validateAnswer = function(Player: Player): boolean
						return Quest.GetDialogStep(Player) == "Offer"
					end,
				},
				[2] = { text = "Maybe later.", nextDialog = 1 },
			},
		},

		[4] = {
			npcName = "Kotetsu",
			npcText = "Use your pickaxe to collect 25 Stone from rocks, then come back and see me.",
			answers = { { text = "I'll be back." } },
		},

		[5] = {
			npcName = "Kotetsu",
			npcText = "Good work. The pickaxe is yours. Here's the blueprint to make another, and you can use my forge anytime.",
			answers = { { text = "Thanks." } },
		},

		[6] = {
			npcName = "Kotetsu",
			npcText = "The pickaxe won't fit in your pack. Make some room and come back.",
			answers = { { text = "I'll be back." } },
		},

		priority = 0,
	},
}

return Kotetsu
