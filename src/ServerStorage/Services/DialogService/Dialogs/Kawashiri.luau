local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local QuestService = Knit.GetService("QuestService")
local Mission = QuestService:GetQuestData("ShrineOffering")
local ShipwreckCleanup = QuestService:GetQuestData("ShipwreckCleanup")

local NPC = "Kawashiri"

return {
	NPCNames = { NPC },
	DisplayName = NPC,
	KeepRoutineActivity = "Fishing",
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
				npcText = "You made the delivery! Thank you. Here's some Tetsu for the road ahead.",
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
		Fishing = {
			priority = 1,
			validation = function(Player: Player, Model: Model?): boolean
				return ShipwreckCleanup:CanTalkAboutFishing(Player, Model)
			end,
			[1] = {
				npcName = NPC,
				npcText = "A quiet moment by the water always helps me clear my head.",
				answers = {
					{ text = "How long have you been fishing?", nextDialog = 2 },
					{ text = "Do you need a hand with anything?", nextDialog = 4, validateAnswer = function(Player: Player): boolean
						return ShipwreckCleanup:CanAskForWork(Player)
					end },
					{ text = "See you around." },
				},
			},
			[2] = {
				npcName = NPC,
				npcText = "Over forty years now. It's a quiet life here along the coast. Out at sea, the currents around Ganryujima make it dangerous.",
				answers = {
					{ text = "Do you live alone?", nextDialog = 3 },
					{ text = "Can I ask you something else?", nextDialog = 1 },
					{ text = "See you around." },
				},
			},
			[3] = {
				npcName = NPC,
				npcText = "No. I have a son named Kaigan. He spends most of his time in Mibu Village selling the fish we catch.",
				answers = {
					{ text = "Can I ask you something else?", nextDialog = 1 },
					{ text = "See you around." },
				},
			},
			[4] = {
				npcName = NPC,
				npcText = "I do, actually. The wreck of your boat is fouling the water and spoiling the view. Clear it away and I'll make it worth your while.",
				answers = {
					{ text = "I'll clear the wreckage.", callback = function(Player: Player)
						ShipwreckCleanup:Accept(Player)
					end },
					{ text = "Can I ask you something else?", nextDialog = 1 },
					{ text = "See you around." },
				},
			},
		},
		ShipwreckReturn = {
			priority = 2,
			validation = function(Player: Player, Model: Model?): boolean
				return ShipwreckCleanup:CanTurnIn(Player, Model)
			end,
			[1] = {
				npcName = NPC,
				npcText = "The shore looks better already. Thank you. Here are my plans for making a fishing rod. You'll need two wood logs and five strong rope.",
				answers = {
					{ text = "Thank you, Kawashiri.", callback = function(Player: Player)
						ShipwreckCleanup:Finish(Player)
					end },
				},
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
