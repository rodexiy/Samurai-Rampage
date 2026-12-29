local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Talking to a villager away from home (NpcRideService): while the player takes it somewhere (RideWalk);
-- there, during its visit (VisitBusy) and once it is done (VisitDone); on its way home by itself, after a
-- visit (HomewardVisit) or anything else (Homeward); and while the player takes it back (RideBack). What it
-- tells of each visit is in NpcRideService/Rides.
local Homeward: { Dialogue.Entry } = {
	"Ah, {Sir}! I am on my way home.",
	"{Sir}! The road back always looks longer, does it not?",
}

local Pack: Dialogue.Pack = {
	Nodes = {
		RideWalk = { "RD_Holding", "RD_Why", "RD_GiveUp", "RD_Go" },
		VisitBusy = { "VS_RideHome", "VS_Going", "VS_Place", "VS_Wait" },
		VisitDone = { "VS_RideHome", "VS_Went", "VS_About", "RD_Farewell" },
		HomewardVisit = { "VS_RideHome", "VS_Went", "VS_About", "RD_Farewell" },
		Homeward = { "VS_RideHome", "VS_HowFar", "RD_Farewell" },
		RideBack = { "VB_Worth", "VB_Rest", "VB_Leave", "RD_Go" },
	},
	Options = {
		RD_Holding = {
			Label = "How are you holding up?",
			Next = "RideWalk",
			Player = {
				"Are you holding up all right?",
				"Tell me if you need to rest.",
			},
			Replies = {
				"Better than if I were alone, {Sir}.",
				"Do not worry about me. Only watch the road.",
				"I have not been this far from home in years. Everything looks bigger.",
			},
		},
		RD_Why = {
			Label = "Where are we going again?",
			Action = "FavorRecall",
			Next = "RideWalk",
			Player = {
				"Remind me, where are we going?",
			},
			Replies = {
				"You are the one leading, {Sir}!",
			},
		},
		RD_GiveUp = {
			Label = "I can't take you any further",
			Gesture = "Bow",
			Action = "FavorFailed",
			Trust = -3,
			Player = {
				"Forgive me. This is as far as I can take you.",
			},
			Replies = {
				"...It can't be helped, {Sir}.",
			},
		},
		RD_Go = {
			Label = "Let's keep going",
			Player = {
				"Come on, let's keep going.",
			},
			Replies = {
				"Lead on.",
			},
		},
		RD_Farewell = {
			Label = "Take care of yourself",
			Gesture = "Bow",
			Player = {
				"Take care of yourself.",
			},
			Replies = {
				"And you, {Sir}. When you pass through the village, come and say hello.",
			},
		},

		VS_RideHome = {
			Label = "Want a ride home?",
			Action = "OfferRideHome",
			Player = {
				"Shall I take you back home?",
				"I am heading back. Come with me.",
			},
			Replies = {},
			Branches = {
				NotYet = {
					"Not yet, {Sir}. Give me a little longer, and ask me again.",
					"I still have things to settle here. If you can wait a while, I will go with you.",
					"Soon, {Sir}. I came all this way, and I want to do it properly.",
				},
				NoRoom = {
					"You already have company, {Sir}. See them off first, and then come back for me.",
				},
				Accepts = {
					{ Text = "I was hoping you would ask, {Sir}! Let me say goodbye, and we can go.", Then = "GoesHome" },
					{ Text = "Bless you, {Sir}. My feet were already complaining. One word to my host, and I am with you.", Then = "GoesHome" },
				},
				OnTheWay = {
					{ Text = "You are going my way? Then yes, {Sir}, gladly.", Then = "GoesHome" },
					{ Text = "Yes! I have been counting stones since I left, {Sir}. Lead the way.", Then = "GoesHome" },
				},
			},
		},
		VS_Going = {
			Label = "How is it going?",
			Action = "VisitTalk",
			Topic = "News",
			Player = {
				"How is it going here?",
				"Is it settled yet?",
			},
			Replies = {
				"Slowly, {Sir}. But it is going.",
			},
		},
		VS_Went = {
			Label = "How did it go?",
			Action = "VisitTalk",
			Topic = "News",
			Player = {
				"So, how did it go?",
				"Did you get what you came for?",
			},
			Replies = {
				"Not the way I hoped, {Sir}. I will have to come back another day.",
			},
		},
		VS_Place = {
			Label = "What do you think of this place?",
			Action = "VisitTalk",
			Topic = "Place",
			Player = {
				"What do you think of this place?",
			},
			Replies = {
				"It is not my village, {Sir}. But it has its charm.",
			},
		},
		VS_About = {
			Label = "What did you make of your host?",
			Action = "VisitTalk",
			Topic = "About",
			Player = {
				"What did you make of your host?",
			},
			Replies = {
				"We hardly had time to talk, {Sir}.",
			},
		},
		VS_Wait = {
			Label = "I'll wait for you",
			Player = {
				"Take your time. I'll be around.",
			},
			Replies = {
				"You would? Then I will call out when I am done, {Sir}.",
				"Thank you, {Sir}. It will not be long now.",
			},
		},
		VS_HowFar = {
			Label = "Is it a long walk home?",
			Action = "VisitTalk",
			Topic = "Road",
			Player = {
				"Do you have a long walk home?",
			},
			Replies = {
				"Long enough, {Sir}. But the road is the same one that brought me here.",
				"It gets shorter if I do not think about it.",
			},
		},
		VB_Worth = {
			Label = "Was it worth the trip?",
			Next = "RideBack",
			Player = {
				"Was it worth coming all this way?",
			},
			Replies = {
				"It was, {Sir}. I would have thought about it all year if I had stayed home.",
				"Ask me again when I am sitting at home, {Sir}. But yes.",
			},
		},
		VB_Rest = {
			Label = "Do you want to rest?",
			Next = "RideBack",
			Player = {
				"Tell me if you want to stop for a while.",
			},
			Replies = {
				"And let my supper get cold? No, {Sir}. Onward.",
				"I will rest at home, {Sir}. It is closer with every step.",
			},
		},
		VB_Leave = {
			Label = "I can't take you any further",
			Action = "LeaveCompanion",
			Gesture = "Bow",
			Trust = -1,
			Player = {
				"Forgive me. This is as far as I can take you.",
			},
			Replies = {
				"Then I will walk from here, {Sir}. You already saved me half the road.",
			},
		},
	},
	Greetings = {
		VisitBusy = {
			"Ah, {Sir}! We are still talking here. What is it?",
			"{Sir}! I am not done here yet, but I can spare a moment.",
		},
		VisitDone = {
			"{Sir}! I am done here. I was just thinking about the road home.",
			"There you are, {Sir}. I was resting my legs before the way back.",
		},
		Homeward = Homeward,
		HomewardVisit = Homeward,
	},
}

return Pack
