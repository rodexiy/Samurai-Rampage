local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local Mission = Knit.GetService("QuestService"):GetQuestData("ShrineOffering")

local NPC = "Kawashiri"

return {
	NPCNames = { NPC },
	DisplayName = NPC,
	Trees = {
		Offering = {
			priority = 2,
			validation = function(Player: Player): boolean
				return Mission:GetStage(Player) == "Talk"
			end,
			[1] = {
				npcName = NPC,
				npcText = "I promised the shrine keeper the first catch of the day. Would you take this basket to Kawasaki Shrine? It's just up the hill.",
				answers = {
					{ text = "Where should I leave it?", nextDialog = 2 },
				},
			},
			[2] = {
				npcName = NPC,
				npcText = "Leave it by the prayer rug. While you're there, take a moment to meditate. I'll show you what to look for.",
				answers = {
					{ text = "I'll take it.", callback = function(Player: Player)
						Mission:GiveBasket(Player)
					end },
				},
			},
		},
		Thanks = {
			priority = 2,
			validation = function(Player: Player): boolean
				return Mission:GetStage(Player) == "Return"
			end,
			[1] = {
				npcName = NPC,
				npcText = "You made the delivery! Thank you. Here, take these 50 Tetsu. It's not much, but you'll need it on the road ahead.",
				answers = {
					{ text = "Thank you, Kawashiri.", callback = function(Player: Player)
						Mission:Finish(Player)
					end },
				},
			},
		},
		Reminder = {
			priority = 1,
			validation = function(Player: Player): boolean
				return Mission:GetStage(Player) ~= nil
			end,
			[1] = {
				npcName = NPC,
				customText = function(Player: Player): string
					local Stage = Mission:GetStage(Player)
					if Stage == "Deliver" then
						return "Take the basket to the prayer rug at Kawasaki Shrine."
					elseif Stage == "Meditate" then
						return "Stand on the rug at Kawasaki Shrine and choose Meditate from the action wheel."
					end
					return "Meditate and open your Mental Realm. Build a chest there, then come back and see me."
				end,
				answers = { { text = "I'll be back." } },
			},
		},
		Normal = {
			{
				npcName = NPC,
				npcText = "A quiet moment by the water always helps me clear my head.",
				answers = { { text = "See you around." } },
			},
		},
	},
}
