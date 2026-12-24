local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Dealing with a ronin camped by the village whom the player was asked to drive off (RoninCampService). It
-- opens on CampStart instead of the usual talk. Action "CampPlea" asks RoninCampService how it takes the
-- plea, by its nature: Agrees (it leaves), Refuses (the talk goes on) or Enough (blades come out). A Stoic
-- one listens to honor, a Brave one to coin, and a Proud one to little but its pride. Each plea works or
-- not once.

type Option = Dialogue.Option

local Stoic = { "Stoic" }
local Proud = { "Proud" }
local Brave = { "Brave" }

local Options: { [string]: Option } = {
	CampReason = {
		Label = "Reason with him",
		Menu = true,
		Next = "CampReason",
		Player = {},
		Replies = {},
	},

	CampBack = {
		Label = "Back",
		Menu = true,
		Next = "CampStart",
		Player = {},
		Replies = {},
	},

	CampPay = {
		Label = "Offer 40 Tetsu",
		Action = "CampPlea",
		Plea = "Pay",
		Once = "CampPay",
		Needs = "Coin",
		Cost = 40,
		Next = "CampReason",
		Player = {
			"Forty Tetsu, and you find another village.",
			"Here is coin for the road. Take the road.",
		},
		Replies = {},
		Branches = {
			Agrees = {
				{ Text = "Forty. Enough to eat until the next mistake. ...I'll go.", When = { Nature = Stoic }, Then = "Leaves" },
				{ Text = "I'm no beggar. ...Call it a debt. I'll repay it, somewhere else.", When = { Nature = Proud }, Then = "Leaves" },
				{ Text = "Ha! You could have opened with that. This village's sake is terrible anyway.", When = { Nature = Brave }, Then = "Leaves" },
			},
			Refuses = {
				{ Text = "Coin runs out. Then I'm hungry again, one village further on.", When = { Nature = Stoic } },
				{ Text = "You would buy me like a sack of rice? Put it away.", When = { Nature = Proud } },
				{ Text = "Forty? I made more than that this morning, just standing here.", When = { Nature = Brave } },
			},
			Enough = {
				{ Text = "You talk and talk. Let steel finish it.", When = { Nature = Stoic }, Then = "Duel" },
				{ Text = "Coin, again! You take me for a dog. Draw.", When = { Nature = Proud }, Then = "Duel" },
				{ Text = "Why take forty when I can take the whole purse?", When = { Nature = Brave }, Then = "Attacks" },
			},
		},
	},

	CampHonor = {
		Label = "Appeal to his honor",
		Action = "CampPlea",
		Plea = "Honor",
		Once = "CampHonor",
		Next = "CampReason",
		Player = {
			"You carried a lord's name once. Would he know you now, taking rice from farmers?",
			"Is this what those two swords were for? Frightening old men?",
		},
		Replies = {},
		Branches = {
			Agrees = {
				{ Text = "...No. He would not. *bows* Tell them they won't see me again.", When = { Nature = Stoic }, Then = "Leaves" },
				{ Text = "...Damn you. Fine. I won't have it said I lived off farmers.", When = { Nature = Proud }, Then = "Leaves" },
				{ Text = "Tch. You sound like my old captain. ...All right, all right. I'm going.", When = { Nature = Brave }, Then = "Leaves" },
			},
			Refuses = {
				{ Text = "Honor is a full man's word. I haven't been full since autumn.", When = { Nature = Stoic } },
				{ Text = "Careful. You know nothing of what I carried.", When = { Nature = Proud } },
				{ Text = "Honor! Did honor ever pour you a drink?", When = { Nature = Brave } },
			},
			Enough = {
				{ Text = "Enough. If you must speak of honor, speak it with a blade.", When = { Nature = Stoic }, Then = "Duel" },
				{ Text = "You dare lecture ME? Draw, and I'll show you what is left of it.", When = { Nature = Proud }, Then = "Duel" },
				{ Text = "A sermon! I burned my beads over less!", When = { Nature = Brave }, Then = "Attacks" },
			},
		},
	},

	CampGuards = {
		Label = "Warn him about the guards",
		Action = "CampPlea",
		Plea = "Guards",
		Once = "CampGuards",
		Next = "CampReason",
		Player = {
			"The Shinsengumi will hear of this. They won't come to talk, and they won't come alone.",
			"Leave today and it's a quiet road. Tomorrow there will be a patrol on it.",
		},
		Replies = {},
		Branches = {
			Agrees = {
				{ Text = "Mm. I can count, and they are many. I'll be gone before dark.", When = { Nature = Stoic }, Then = "Leaves" },
				{ Text = "I don't run from guards. ...I simply never liked this place.", When = { Nature = Proud }, Then = "Leaves" },
				{ Text = "One, yes. Two, for fun. The whole barracks? ...Keep your village.", When = { Nature = Brave }, Then = "Leaves" },
			},
			Refuses = {
				{ Text = "They walk past me every day. They have seen me. They chose not to.", When = { Nature = Stoic } },
				{ Text = "Those watchdogs? Let them come. One at a time or all at once.", When = { Nature = Proud } },
				{ Text = "Good! I was starting to get bored out here.", When = { Nature = Brave } },
			},
			Enough = {
				{ Text = "Then I had better settle this before they come. Draw.", When = { Nature = Stoic }, Then = "Duel" },
				{ Text = "Hide behind the guards, will you? Draw your own sword for once.", When = { Nature = Proud }, Then = "Duel" },
				{ Text = "Then you're the first of them!", When = { Nature = Brave }, Then = "Attacks" },
			},
		},
	},

	CampThreaten = {
		Label = "Leave, or else",
		Action = "CampPlea",
		Plea = "Threaten",
		Once = "CampThreaten",
		Next = "CampStart",
		Player = {
			"Leave today on your feet, or don't leave at all.",
			"You have one chance to walk away. This is it.",
		},
		Replies = {},
		Branches = {
			Agrees = {
				{ Text = "*looks at you for a long moment* ...You mean it. Very well.", When = { Nature = Stoic }, Then = "Leaves" },
				{ Text = "...Hmph. This village isn't worth the notch in my blade.", When = { Nature = Proud }, Then = "Leaves" },
				{ Text = "Heh. I know those eyes. I've worn them. ...Another day, then.", When = { Nature = Brave }, Then = "Leaves" },
			},
			Enough = {
				{ Text = "A promise, then. I keep mine as well. Draw.", When = { Nature = Stoic }, Then = "Duel" },
				{ Text = "Nobody threatens me and stays standing. Draw!", When = { Nature = Proud }, Then = "Duel" },
				{ Text = "Ha! FINALLY!", When = { Nature = Brave }, Then = "Attacks" },
			},
		},
	},

	CampDuel = {
		Label = "Challenge to a duel",
		Next = "CampStart",
		Player = {
			"You and me. If you fall, you leave this village.",
			"A duel, then. The loser takes the road.",
		},
		Replies = {
			{ Text = "Fair terms. Draw when you're ready.", When = { Nature = Stoic }, Then = "Duel" },
			{ Text = "At last, someone with manners. Draw.", When = { Nature = Proud }, Then = "Duel" },
			{ Text = "Oh, I like you. Draw!", When = { Nature = Brave }, Then = "Duel" },
		},
	},

	CampGoodbye = {
		Label = "Walk away",
		Next = "End",
		Player = { "...I'll be back.", "Think about it." },
		Replies = {
			{ Text = "I'll be here. That is rather the trouble, isn't it.", When = { Nature = Stoic } },
			{ Text = "Tell whoever sent you to come themselves.", When = { Nature = Proud } },
			{ Text = "Bring sake next time!", When = { Nature = Brave } },
		},
	},
}

local Pack: Dialogue.Pack = {
	Nodes = {
		CampStart = { "CampReason", "CampThreaten", "CampDuel", "CampGoodbye" },
		CampReason = { "CampHonor", "CampPay", "CampGuards", "CampBack" },
	},
	Options = Options,
}

return Pack
