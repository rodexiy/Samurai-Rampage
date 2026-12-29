local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Going fishing with a villager who calls the player a friend (NpcFishingTripService): the invitation,
-- from either of them, and what they talk about on the way (FishingWalk) and at the pier (FishingPier).
-- Action "GoFishing" picks the answer: NotYet to someone it doesn't know well, Recent when they just
-- went, Busy when it can't go now, or Accepts. Busy is always an errand of its own, never the pier.

type Option = Dialogue.Option

local Villager = { "Villager" }
local Calm = { "Friendly", "Neutral" }
local Friends = { "Friend", "Confidant" }
local Known = { "Acquaintance", "Friend", "Confidant" }

local Answers: { [string]: { Dialogue.Entry } } = {
	Accepts = {
		{ Text = "Now? ...Why not. The work will still be there tomorrow. Lead the way!", Then = "GoesFishing" },
		{ Text = "Ha! I thought you'd never ask. Let me get my rod. After you, {Sir}.", Then = "GoesFishing" },
		{ Text = "With you? Gladly. I know a good spot at the pier. Let's go.", Then = "GoesFishing" },
	},
	Busy = {
		"I'd love to, {Sir}, but I have work to finish before dark. Ask me again later.",
		"Not now. I promised {Neighbor} I'd lend a hand today.",
		"Ah, I can't. {N.Spouse} is waiting for me, and you don't know {N.Spouse} when I'm late.",
		"Another time, {Sir}. The roof at home won't mend itself.",
		"Today my back says no, {Sir}. Let me rest it a little, then we'll see.",
		"I would, but I have a delivery to make first. Come and find me afterwards.",
	},
	Recent = {
		"Again? My arms still hurt from the last time! Give me a while, {Sir}.",
		"We only just went, {Sir}! Let the fish forget our faces first.",
	},
	NotYet = {
		"I only fish with friends, {Sir}. We're getting there, you and I.",
		"I have a spot I like, down at the pier. When I know you better, maybe I'll show you.",
		"Maybe one day, {Sir}. Out there it's just the two of us, and I still hardly know you.",
	},
}

local Options: { [string]: Option } = {
	FS_Invite = {
		Label = "Invite to go fishing",
		Show = { Role = Villager, Attitude = Calm, Standing = Known },
		Action = "GoFishing",
		Next = "Chat",
		Player = {
			"Do you fish? We could go down to the pier together.",
			"Come fishing with me. You look like you need a rest.",
			"The pier is quiet today. Shall we go fishing?",
		},
		Replies = {},
		Branches = Answers,
	},

	-- The NPC asked first.
	FS_Yes = {
		Label = "Let's go",
		Action = "GoFishing",
		Next = "Chat",
		Player = {
			"I'd like that. Let's go.",
			"Fishing? Say no more.",
		},
		Replies = {},
		Branches = Answers,
	},
	FS_NotNow = {
		Label = "Not now",
		Next = "Chat",
		Player = {
			"Not today. But ask me again.",
			"I can't right now. Another time.",
		},
		Replies = {
			"Of course, {Sir}. The fish will wait. They always do.",
			"No matter. You know where to find me.",
		},
	},

	-- On the way.
	FS_HowFar = {
		Label = "Is it far?",
		Next = "FishingWalk",
		Player = { "Is it far?", "How long is the walk?" },
		Replies = {
			"A good walk, down toward the water. If you have a horse, I won't complain about riding behind you.",
			"Far enough to get hungry. On horseback it's nothing.",
		},
	},
	FS_Bait = {
		Label = "What do you use for bait?",
		Next = "FishingWalk",
		Player = { "What do you use for bait?" },
		Replies = {
			"Worms. And patience. Mostly patience.",
			"A secret of my father's. ...It's rice. Don't tell anyone.",
		},
	},
	FS_CallOff = {
		Label = "Let's leave it for another day",
		Player = {
			"Something came up. Let's leave it for another day.",
			"I have to go. We'll fish another time.",
		},
		Replies = {
			{ Text = "Ah, a pity. Another day, then.", Then = "StopsFishing" },
			{ Text = "I understand, {Sir}. The pier isn't going anywhere.", Then = "StopsFishing" },
		},
	},
	FS_KeepWalking = {
		Label = "Let's keep going",
		Player = { "Come on, let's keep going." },
		Replies = { "Right behind you, {Sir}.", "Lead on." },
	},

	-- At the pier.
	FS_Biting = {
		Label = "Are they biting?",
		Next = "FishingPier",
		Player = { "Are they biting?", "Any luck?" },
		Replies = {
			"They're thinking about it. Don't rush them.",
			"One nibble. Or the wind. I count it as a nibble.",
			"Not yet. But I have a good feeling, {Sir}.",
		},
	},
	FS_Teach = {
		Label = "Any advice?",
		Next = "FishingPier",
		Player = { "Any advice for a beginner?", "What's the trick?" },
		Replies = {
			"When it bites, don't yank. Pull, let go, pull again. Like an argument with {N.Spouse}.",
			"Watch the float, not the water. The water lies.",
			"Breathe slowly. The fish feel it in the line when you're in a hurry.",
		},
	},
	FS_Often = {
		Label = "Do you come here often?",
		Next = "FishingPier",
		Player = { "Do you come here often?" },
		Replies = {
			"Less than I'd like. There's always a field, a fence, a neighbor...",
			"Since I was this tall. {N.Father} used to carry me on his shoulders.",
		},
	},
	FS_Peace = {
		Label = "It's peaceful here",
		Trust = 2,
		Next = "FishingPier",
		Player = { "It's peaceful here. I could get used to it.", "Thank you for bringing me here." },
		Replies = {
			"It is. Remember it, {Sir}, on the days that aren't.",
			"Everyone needs one place where nobody wants anything from them. This is mine.",
			"I'm glad you see it too.",
		},
	},
	FS_Go = {
		Label = "I have to go",
		Player = { "I have to go. Thank you for today.", "The road calls. It was good fishing with you." },
		Replies = {
			{ Text = "Already? ...No, you're right. It was a good day.", Then = "StopsFishing" },
			{ Text = "Go in peace, {Sir}. And thank you.", Then = "StopsFishing" },
		},
	},
	FS_Back = {
		Label = "Back to fishing",
		Player = { "Let's get back to it." },
		Replies = { "Shh. You'll scare them.", "Good. Less talk, more fish." },
	},
}

local Pack: Dialogue.Pack = {
	Nodes = {
		FishingInvite = { "FS_Yes", "FS_NotNow" },
		FishingWalk = { "FS_HowFar", "FS_Bait", "FS_CallOff", "FS_KeepWalking" },
		FishingPier = { "FS_Biting", "FS_Teach", "FS_Often", "FS_Peace", "FS_Go", "FS_Back" },
	},
	Options = Options,
	Openers = {
		{
			Id = "FishingInvite",
			When = { Role = Villager, Attitude = Calm, Standing = Friends, NoFlag = "FishedLately", Wanted = false, Favor = { "None" } },
			Lines = {
				"{Sir}! I was just thinking of going down to the pier to fish. Come with me?",
				"I have a free afternoon, for once. Would you go fishing with me, {Sir}?",
			},
			Node = "FishingInvite",
			Chance = 0.6,
		},
	},
	Inject = {
		VillagerTalk = { "FS_Invite" },
	},
}

return Pack
