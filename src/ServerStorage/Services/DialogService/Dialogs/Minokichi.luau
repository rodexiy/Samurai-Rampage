local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local Quest = Knit.GetService("QuestService"):GetQuestData("GettingWood")

local Trees = {
	Normal = {
		[1] = {
			npcName = "Minokichi",
			npcText = "What brings you this way?",
			answers = {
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
