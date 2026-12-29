local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local NPC_NAME = "Takehime"

return {
	NPCNames = { NPC_NAME, "Taki-hime" },
	DisplayName = NPC_NAME,
	Trees = {
		Normal = {
			[1] = {
				npcName = NPC_NAME,
				npcText = "I am short on clean bandages, but the right herbs grow close by.",
				answers = {
					[1] = { text = "Where do the healing herbs grow?", nextDialog = 2 },
				},
			},
			[2] = {
				npcName = NPC_NAME,
				npcText = "The Healing Herbs grow close to my shop. You can use them to make Bandages.",
				answers = {
					[1] = { text = "Thanks for the tip." },
				},
			},

			priority = 0,
		},

		-- She is one of the few who are glad to see a kappa.
		Kappa = {
			[1] = {
				npcName = NPC_NAME,
				npcText = "Ah, a kappa! Come in, come in. You are always welcome here.",
				answers = {
					[1] = { text = "You aren't afraid of me?", nextDialog = 2 },
					[2] = { text = "Where do the healing herbs grow?", nextDialog = 4 },
				},
			},
			[2] = {
				npcName = NPC_NAME,
				npcText = "Afraid? They say it was a kappa who first taught people to set broken bones. A healer does not forget that.",
				answers = {
					[1] = { text = "The villagers see it differently.", nextDialog = 3 },
					[2] = { text = "Where do the healing herbs grow?", nextDialog = 4 },
				},
			},
			[3] = {
				npcName = NPC_NAME,
				npcText = "People fear what they do not know. Stay near the water, keep away from fire, and come to me if you are hurt.",
				answers = {
					[1] = { text = "Where do the healing herbs grow?", nextDialog = 4 },
					[2] = { text = "Thank you, Takehime." },
				},
			},
			[4] = {
				npcName = NPC_NAME,
				npcText = "The Healing Herbs grow close to my shop. You can use them to make Bandages.",
				answers = {
					[1] = { text = "Thanks for the tip." },
				},
			},

			priority = 1,
			validation = function(Player: Player): boolean
				return RaceTraits.GetApparentRace(Player.Character) == "Kappa"
			end,
		},
	},
}
