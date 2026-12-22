local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SharedConstants = require(ReplicatedStorage.Shared.Constants)
if not SharedConstants.PRISON_ENABLED then
	return {
		Normal = {
			[1] = {
				npcName = "Police Chief",
				npcText = "Move along, traveler.",
				answers = { { text = "..." } },
			},
		},
	}
end

local Knit = require(ReplicatedStorage.Packages.Knit)
local InventoryService = Knit.GetService("InventoryService")
local ItemService = Knit.GetService("ItemService")

local BOUNTY_INSTRUCTIONS = "Use your handcuffs on wanted players after you knock them down. You'll collect their bounty in Tetsu."

local PoliceChief = {
	NoCuffs = {
		[1] = {
			npcName = "Police Chief",
			npcText = "...",
			answers = {
				[1] = {
					text = "I want to bounty hunt!",
					callback = function(Player: Player)
						if not InventoryService:GetPlayerItemByName(Player, "Handcuffs") then
							InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem("Handcuffs", 1))
						end
					end,
					nextDialog = 2,
				},
				[2] = { text = "..." },
			},
		},

		[2] = {
			npcName = "Police Chief",
			npcText = BOUNTY_INSTRUCTIONS,
			answers = {
				[1] = { text = "..." },
			},
		},

		priority = 0,
		validation = function(Player: Player): boolean
			return not InventoryService:GetPlayerItemByName(Player, "Handcuffs")
		end,
	},

	Cuffs = {
		[1] = {
			npcName = "Police Chief",
			npcText = BOUNTY_INSTRUCTIONS,
			answers = {
				[1] = { text = "..." },
			},
		},

		priority = 1,
		validation = function(Player: Player): boolean
			return InventoryService:GetPlayerItemByName(Player, "Handcuffs") ~= nil
		end,
	},
}

return PoliceChief
