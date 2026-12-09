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
	},
}
