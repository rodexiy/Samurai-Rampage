local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local DataService = Knit.GetService("DataService")
local InventoryService = Knit.GetService("InventoryService")
local ItemService = Knit.GetService("ItemService")

return {
	Normal = {
		[1] = {
			npcName = "Sakamoto",
			npcText = "Hello, do you need something?",
			answers = {
				[1] = {
					text = "Can I keep the box?",
					nextDialog = 2,
					validateAnswer = function(Player: Player): boolean
						local PlayerData = DataService:GetData(Player)
						return PlayerData.NPCs.DeliveredBoxToSakamoto == true
							and not InventoryService:GetPlayerItemByName(Player, "WoodenBox")
					end,
					callback = function(Player: Player)
						InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem("WoodenBox", 1))
					end,
				},
				[2] = { text = "..." },
			},
		},
		[2] = {
			npcName = "Sakamoto",
			npcText = "Sure, I don't have any use for it anyway.",
			answers = { { text = "..." } },
		},
	},
}
