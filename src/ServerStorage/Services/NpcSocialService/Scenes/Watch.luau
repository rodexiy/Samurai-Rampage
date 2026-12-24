-- The village watch: guards as people, with duties, boredom, pride, fear and opinions.
-- Openers are scenes a guard starts when the player walks up; "Life on the watch" (GuardTalk) opens a
-- menu of deeper topics. Flags (WT_*) remember what the player chose, and later lines react to them.
local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

local Guard = { "Guard" }
local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Shy = { "Coward", "Timid", "Meek" }
local Bold = { "Proud", "Brave" }
local Doubters = { "Stoic", "Gossip", "Proud", "Brave" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Known = { "Acquaintance", "Friend", "Confidant" }
local Late = { "Evening", "Night" }
local Daytime = { "Morning", "Day" }
local Mistrusted = { "Distrusted", "Infamous" }
local Wet = { "Rain", "Snow" }
-- A guard brings up an old moment at most once in a while.
local Recalled = { "WT_Recalled@900" }

-- A guard calm with the player, who is neither wanted nor ever struck it, plus Extra.
local function GuardWhen(Extra: Dialogue.Condition?): Dialogue.Condition
	local When: Dialogue.Condition = { Role = Guard, Hurt = false, Wanted = false }
	for Key, Value in (Extra or {}) :: any do
		(When :: any)[Key] = Value
	end
	return When
end

local Pack: Dialogue.Pack = {
	Nodes = {
		-- Checking a stranger at the post
		WT_Check = { "WT_CheckPassing", "WT_CheckWork", "WT_CheckSword", "WT_CheckRude" },
		WT_CheckWhere = { "WT_WhereTown", "WT_WhereShrine", "WT_WhereRoad", "WT_WhereVague" },
		WT_CheckBlade = { "WT_BladeHonest", "WT_BladeNever", "WT_BladeBandits", "WT_BladeRefuse" },
		WT_CheckPass = { "WT_PassShow", "WT_PassLost", "WT_PassBribe", "WT_PassNone" },
		WT_CheckJob = { "WT_JobWatch", "WT_JobBounty", "WT_JobAsk", "WT_JobThanks" },

		-- A long night
		WT_Night = { "WT_NightStay", "WT_NightGo", "WT_NightYokai", "WT_NightLeave" },
		WT_NightTalk = { "WT_NightWatchFor", "WT_NightSake", "WT_NightBye" },
		WT_GoOpen = { "WT_GoCorner", "WT_GoCenter", "WT_GoYield", "WT_GoNo" },
		WT_GoMid = { "WT_GoKill", "WT_GoMercy", "WT_GoResign" },
		WT_GoRematch = { "WT_GoAgain", "WT_GoNotTonight" },

		-- Curfew
		WT_Curfew = { "WT_CurfewSleep", "WT_CurfewWhy", "WT_CurfewSoon", "WT_CurfewDefy" },
		WT_CurfewStory = { "WT_StoryCaught", "WT_StoryLanterns", "WT_StoryShrug" },

		-- News from the road
		WT_Road = { "WT_RoadSmoke", "WT_RoadQuiet", "WT_RoadTall", "WT_RoadNothing" },
		WT_RoadTrade = { "WT_TradeRumor", "WT_TradeWork", "WT_TradeBye" },
		WT_TallTale = { "WT_TallSorry", "WT_TallInsist", "WT_TallLaugh" },

		-- Bad weather duty
		WT_Weather = { "WT_WeatherTea", "WT_WeatherEaves", "WT_WeatherDuty", "WT_WeatherBye" },
		WT_WeatherTalk = { "WT_WeatherWorst", "WT_WeatherWarm" },
		WT_TeaAgain = { "WT_TeaMore", "WT_TeaJoke" },

		-- A guard who has heard bad things, or recognizes a wanted face
		WT_Susp = { "WT_SuspExaggerate", "WT_SuspChanged", "WT_SuspBribe", "WT_SuspDefy" },
		WT_SuspDeal = { "WT_DealAccept", "WT_DealWhy", "WT_DealRefuse" },
		WT_Probation = { "WT_ProbThanks", "WT_ProbJoke" },
		WT_Wanted = { "WT_WantedDeny", "WT_WantedBribe", "WT_WantedPlead", "WT_WantedSurrender" },

		-- Life on the watch (from GuardTalk)
		WT_Topics = { "WT_TDuty", "WT_TCaptain", "WT_TRoads", "Back" },
		WT_Duty = { "WT_DutyStrange", "WT_DutyWhy", "WT_DutyFamily", "Back" },
		WT_Why = { "WT_WhyRegret", "WT_WhyHonest", "Back" },
		WT_Family = { "WT_FamilyObon", "WT_FamilyPray", "Back" },
		WT_Captain = { "WT_CapStory", "WT_CapMagistrate", "Back" },
		WT_Justice = { "WT_JusticeFair", "WT_JusticeRotten", "WT_JusticeCase", "Back" },
		WT_Roads = { "WT_RoadsRonin", "WT_RoadsCamps", "Back" },
		WT_Camps = { "WT_CampsWork", "WT_CampsWhy", "Back" },
	},

	Options = {
		---------------------------------------------------------------------------------------------
		-- Checking a stranger at the post
		---------------------------------------------------------------------------------------------
		WT_CheckPassing = {
			Label = "Just passing",
			Trust = 1,
			Next = "WT_CheckWhere",
			Player = { "Only passing through.", "I'm on my way elsewhere.", "Just a traveler, nothing more." },
			Replies = {
				{ Text = "Passing through to where?", When = { Nature = { "Stoic" } } },
				{ Text = "Passing! To where? The hot springs? A sweetheart? Debts to flee?", When = { Nature = { "Gossip" } } },
				{ Text = "Everyone says that. Where, exactly?", When = { Nature = { "Proud" } } },
				{ Text = "Fair enough. Which way are you headed?", When = { Nature = { "Brave" } } },
				{ Text = "O-oh. Good. Passing is good. Um... passing where?", When = { Nature = Shy } },
			},
		},

		WT_WhereTown = {
			Label = "The next post town",
			Next = "WT_CheckBlade",
			Player = { "The post town past the pass.", "On to the next post town." },
			Replies = {
				{
					Text = "Then mind the pass. Bandits took a rice cart there last week.",
					When = { Nature = AnyNature },
					More = { "Now. That blade on your hip. Ever drawn it on a man?" },
				},
				{
					Text = "The pass? Rather you than me. The cedars up there have eyes.",
					When = { Nature = { "Coward", "Timid" } },
					More = { "Um. And the sword. Have you... used it? On people?" },
				},
				{
					Text = "The post town. The inns there charge double for half the rice.",
					When = { Nature = { "Gossip" } },
					More = { "Now, that sword. Ever drawn it on a man? You can tell me." },
				},
			},
		},

		WT_WhereShrine = {
			Label = "On pilgrimage",
			Trust = 1,
			Next = "WT_CheckBlade",
			Player = { "I'm on pilgrimage to the mountain shrine.", "A pilgrimage. The shrine up the mountain." },
			Replies = {
				{
					Text = "A pilgrim with a sword. What sin are you walking off?",
					When = { Nature = { "Gossip", "Proud" } },
					More = { "Ever drawn that blade on a man? Speak plainly." },
				},
				{
					Text = "The mountain shrine. My mother walked it once, barefoot. Good.",
					When = { Nature = { "Brave", "Meek", "Timid" } },
					More = { "Still, a pilgrim's sword is a sword. Ever drawn it on anyone?" },
				},
				{
					Text = "Pilgrims don't usually carry steel.",
					When = { Nature = { "Stoic", "Coward" } },
					More = { "Have you drawn it on a man?" },
				},
			},
		},

		WT_WhereRoad = {
			Label = "Where the road goes",
			Next = "WT_CheckBlade",
			Player = { "Wherever the road takes me.", "Nowhere in particular." },
			Replies = {
				{ Text = "A drifter. Drifters end up in my cell, mostly.", When = { Nature = { "Proud" } }, More = { "That blade. Ever drawn it on a man?" } },
				{ Text = "Ha. I envied that once, before the spear.", When = { Nature = { "Brave", "Gossip" } }, More = { "Now. That sword. Ever used it on a man?" } },
				{ Text = "Mm. A wanderer.", When = { Nature = { "Stoic" } }, More = { "The sword. Drawn on a man?" } },
				{ Text = "Oh... that sounds lonely, {Sir}.", When = { Nature = Shy }, More = { "And, um... the sword. Have you ever...?" } },
			},
		},

		WT_WhereVague = {
			Label = "That's my affair",
			Trust = -2,
			Next = "Chat",
			Player = { "Where I go is my own affair.", "I'd rather not say." },
			Replies = {
				{ Text = "Hmph. Keep your affairs out of trouble, then.", When = { Nature = AnyNature } },
				{ Text = "Secrets! The village will love guessing at yours.", When = { Nature = { "Gossip" } } },
				{ Text = "Then I'll make it my affair if you cause trouble.", When = { Nature = { "Proud", "Brave" } } },
				{ Text = "O-of course. Sorry for asking.", When = { Nature = Shy } },
			},
		},

		WT_CheckSword = {
			Label = "It's the sword?",
			Next = "WT_CheckBlade",
			Player = { "You're staring at my sword.", "It's the blade that worries you." },
			Replies = {
				{ Text = "I'm paid to stare at swords. Ever drawn that one on a man?", When = { Nature = AnyNature } },
				{ Text = "It's a fine one. Fine ones get used. Have you used it on a man?", When = { Nature = { "Proud", "Brave" } } },
				{ Text = "It's... very sharp-looking. Have you... cut anyone with it?", When = { Nature = Shy } },
			},
		},

		WT_BladeHonest = {
			Label = "More than I'd like",
			Bond = 4,
			Sets = { "WT_Honest" },
			Next = "WT_CheckPass",
			Player = { "Yes. More often than I'd like.", "I have. I don't boast of it." },
			Replies = {
				{ Text = "An honest answer. Rarer than you'd think at this post.", When = { Nature = { "Stoic", "Proud" } }, More = { "Last thing. Your travel pass?" } },
				{ Text = "Ha. You didn't even blink. I like that. Now, your travel pass?", When = { Nature = { "Brave" } } },
				{ Text = "Oh! I didn't expect the truth. Most say never. Um, your pass?", When = { Nature = { "Gossip", "Meek" } } },
				{ Text = "You... have. Oh. Right. Thank you for saying. Your pass, please?", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		WT_BladeNever = {
			Label = "Never",
			Next = "WT_CheckPass",
			Player = { "Never. It's for show.", "Not once. I'm a peaceful sort." },
			Replies = {
				{
					Text = "There's a nick on your guard says otherwise. Hm.",
					When = { Nature = Doubters },
					Sets = { "WT_Lied" },
					More = { "I'll remember that answer. Your travel pass?" },
				},
				{
					Text = "Never? With those calluses? Liar. ...Charming, but a liar.",
					When = { Nature = { "Gossip", "Brave" } },
					Sets = { "WT_Lied" },
					More = { "Your travel pass, then." },
				},
				{ Text = "Good. Keep it that way. May I see your pass?", When = { Nature = Shy } },
				{ Text = "Oh, good. Good! I hate the other kind. Your pass, please?", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		WT_BladeBandits = {
			Label = "Only on bandits",
			Trust = 1,
			Next = "WT_CheckPass",
			Player = { "Only on bandits who asked for it.", "On bandits. Never on honest folk." },
			Replies = {
				{ Text = "Bandits. Good. The pass could use fewer of them. Your pass?", When = { Nature = { "Brave", "Stoic" } } },
				{ Text = "Everyone says bandits. Nobody says 'the farmer who looked at me wrong.' Pass?", When = { Nature = { "Proud", "Gossip" } } },
				{ Text = "R-real bandits? You fought them? Oh. Your... your pass, please.", When = { Nature = Shy } },
			},
		},

		WT_BladeRefuse = {
			Label = "I won't answer that",
			Trust = -2,
			Mood = -2,
			Next = "Chat",
			Player = { "That's not a question I answer.", "Ask me something else." },
			Replies = {
				{ Text = "Then I'll assume the worst and watch you closely.", When = { Nature = AnyNature } },
				{ Text = "Silence is an answer too, swordsman.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "Um. Fine. I'll just... watch you. From over here.", When = { Nature = Shy } },
			},
		},

		WT_PassShow = {
			Label = "Show my pass",
			Bond = 2,
			Sets = { "WT_Cleared" },
			Next = "Chat",
			Player = { "Here. Stamped at the last barrier.", "*hands over a folded pass* All in order." },
			Replies = {
				{ Text = "Papers in order. Your tongue, less so. Go on.", When = { Flag = "WT_Lied" } },
				{ Text = "In order. Welcome, then. Keep the peace and we'll get on.", When = { Nature = { "Stoic", "Proud", "Brave" } } },
				{ Text = "Ooh, the Ōtsu barrier seal. They're terribly strict there. Welcome!", When = { Nature = { "Gossip" } } },
				{ Text = "The seal looks... proper. I think. Yes. Welcome, {Sir}.", When = { Nature = { "Timid", "Coward" } } },
				{ Text = "Thank you, {Sir}. Sorry to trouble you. Welcome.", When = { Nature = { "Meek" } } },
			},
		},

		WT_PassLost = {
			Label = "I lost it",
			Next = "Chat",
			Player = { "I lost it on the road.", "It blew into a river. Truly." },
			Replies = {
				{ Text = "Then if there's trouble, you'll explain it to the captain. Noted.", When = { Nature = { "Stoic", "Proud" } }, Sets = { "WT_NoPass" } },
				{ Text = "A river! Ha. Fine. I've lost worse. Don't make me regret it.", When = { Nature = { "Brave", "Gossip" } }, Sets = { "WT_NoPass" } },
				{ Text = "Oh... well... just don't tell the captain I let you by. Please.", When = { Nature = Shy }, Sets = { "WT_NoPass" } },
			},
		},

		WT_PassBribe = {
			Label = "Offer some coin",
			Spend = 10,
			Next = "Chat",
			Player = { "Perhaps this will do instead of a pass.", "*presses a few coins forward* For your trouble." },
			Replies = {
				{ Text = "...I saw a pass. Clearly. Move along.", When = { Nature = { "Coward", "Gossip", "Timid" } }, Sets = { "WT_BribeTaken" } },
				{ Text = "Oh... I shouldn't. But my mother's sick, so... go. Quickly.", When = { Nature = { "Meek" } }, Sets = { "WT_BribeTaken" } },
				{ Text = "This goes in the shrine box. And you go nowhere near trouble.", When = { Nature = { "Stoic", "Proud", "Brave" } }, Sets = { "WT_BribeRefused" } },
				{ Text = "You'd buy the Shinsengumi for ten Tetsu? Insulting. I'm keeping it for the insult.", When = { Nature = { "Proud" } }, Sets = { "WT_BribeRefused" } },
			},
		},

		WT_PassNone = {
			Label = "What pass?",
			Next = "Chat",
			Player = { "What pass?", "I didn't know I needed one." },
			Replies = {
				{ Text = "Every traveler carries a tegata. Where have you been, the moon?", When = { Nature = AnyNature } },
				{ Text = "No pass, no idea what one is... I almost believe you. Go. Get one.", When = { Nature = { "Brave", "Gossip", "Stoic" } } },
				{ Text = "You... you need a pass. Everyone does. Oh, this is above me. Just go.", When = { Nature = Shy } },
			},
		},

		WT_CheckWork = {
			Label = "Looking for work",
			Trust = 1,
			Sets = { "WT_SeeksWork" },
			Next = "WT_CheckJob",
			Player = { "I'm looking for work.", "Honest work, if there's any to be had." },
			Replies = {
				{ Text = "Work. The farmers need hands, {Lender} needs debts collected. Pick your shame.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Bandits at the pass, a magistrate who pays for heads. That's work.", When = { Nature = { "Brave" } } },
				{ Text = "Work! Everyone wants something. I know who needs what. Ask me.", When = { Nature = { "Gossip" } } },
				{ Text = "Oh, there's always something. Folk here are short of hands.", When = { Nature = Shy } },
			},
		},

		WT_JobWatch = {
			Label = "Join the Shinsengumi?",
			Once = "WT_AskedJoin",
			Next = "WT_CheckJob",
			Player = { "Could the Shinsengumi use another blade?", "Does the Shinsengumi hire?" },
			Replies = {
				{ Text = "The Shinsengumi is sworn village folk, not hired swords. Prove yourself first.", When = { Nature = { "Proud", "Stoic" } }, Sets = { "WT_ProveSelf" } },
				{ Text = "The captain says we need hands. He'll never hire a stranger, though. Earn a name.", When = { Nature = { "Gossip", "Brave" } }, Sets = { "WT_ProveSelf" } },
				{ Text = "Oh, you'd have to ask the captain. He... doesn't like strangers. Or me.", When = { Nature = Shy }, Sets = { "WT_ProveSelf" } },
			},
		},

		WT_JobBounty = {
			Label = "Bandit bounties?",
			Next = "WT_CheckJob",
			Player = { "Does the magistrate pay for bandits?", "Any bounty on the bandits?" },
			Replies = {
				{ Text = "Pays when he remembers. The camps are past the cedar ridge, by the old kilns.", When = { Nature = AnyNature } },
				{ Text = "He pays. Slowly. In rice that's half husk. Still, it's pay.", When = { Nature = { "Gossip", "Proud" } } },
				{ Text = "Bring proof and come back alive. In that order, ideally.", When = { Nature = { "Stoic", "Brave" } } },
			},
		},

		WT_JobAsk = {
			Label = "Anything I can do?",
			Show = { Favor = { "None" } },
			Action = "AskFavor",
			Player = { "Is there anything I can do for you?", "Any task you need done?" },
			Replies = { "Nothing just now, {Sir}. Ask me again another day." },
		},

		WT_JobThanks = {
			Label = "I'll ask around",
			Trust = 1,
			Next = "Chat",
			Player = { "I'll ask around. Thank you.", "Good to know. Thanks." },
			Replies = {
				{ Text = "Do. And keep that blade sheathed while you ask.", When = { Nature = AnyNature } },
				{ Text = "Good luck, {Sir}.", When = { Nature = Shy } },
			},
		},

		WT_CheckRude = {
			Label = "None of your business",
			Trust = -3,
			Mood = -5,
			Sets = { "WT_Rude" },
			Next = "End",
			NextWhenUpset = "Tense",
			Player = { "None of your business.", "I don't answer to gatekeepers." },
			Replies = {
				{ Text = "Everything at this post is my business. Remember that.", When = { Nature = { "Proud" } } },
				{ Text = "Bold. I like bold. I also watch bold, closely.", When = { Nature = { "Brave" } } },
				{ Text = "Then I'll watch you instead.", When = { Nature = { "Stoic" } } },
				{ Text = "Rude! Oh, the whole village will hear how rude you were.", When = { Nature = { "Gossip" } } },
				{ Text = "F-fine! Fine. Just... keep walking. Please.", When = { Nature = Shy } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- A long night
		---------------------------------------------------------------------------------------------
		WT_NightStay = {
			Label = "Keep you company",
			Trust = 1,
			Bond = 3,
			Sets = { "WT_KeptCompany" },
			Next = "WT_NightTalk",
			Player = { "I'll keep you company a while.", "Mind if I stand watch with you?" },
			Replies = {
				{ Text = "...Mm. Stay, then.", When = { Nature = { "Stoic" } }, More = { "*the temple bell tolls once, far off* That's the fourth hour. Six to go." } },
				{ Text = "Truly? Oh, wonderful. You've no idea. The lantern's a poor listener.", When = { Nature = { "Gossip" } } },
				{ Text = "Company is permitted. Chatter is... tolerated. Briefly.", When = { Nature = { "Proud" } } },
				{ Text = "Thank you! Every shadow looks like a man with a knife after midnight.", When = { Nature = { "Coward" } } },
				{ Text = "Oh... thank you, {Sir}. I won't talk too much. Probably.", When = { Nature = { "Timid", "Meek" } } },
				{ Text = "Ha! Good. Pull up that crate. I'll tell you which stars are lying.", When = { Nature = { "Brave" } } },
			},
		},

		WT_NightWatchFor = {
			Label = "Watching for what?",
			Once = "WT_StoryWell",
			Next = "WT_NightTalk",
			Player = { "What is it you watch for, out here all night?", "What do you watch for, at this hour?" },
			Replies = {
				{
					Text = "Fires, mostly. Thieves. And the third thing nobody says out loud.",
					When = { Nature = AnyNature },
					More = { "The old well by the cedar. Some nights there's wet footprints leading OUT of it." },
				},
				{
					Text = "Don't ask that at night! ...The well. The old one. Something climbs out.",
					When = { Nature = { "Coward", "Timid" } },
					More = { "{Priest} put a paper charm on the lid. It keeps getting torn. From inside." },
				},
				{ Text = "Fire. A village burns in an hour. Takes a lifetime to build.", When = { Nature = { "Stoic" } } },
				{
					Text = "Fires. Thieves. Lovers sneaking home. Mostly lovers, honestly.",
					When = { Nature = { "Gossip" } },
					More = { "I know every secret path behind every house in this village. Every one." },
				},
			},
		},

		WT_NightSake = {
			Label = "A sip of sake?",
			Spend = 5,
			Bond = 3,
			Sets = { "WT_NightSake" },
			Next = "WT_NightTalk",
			Player = { "I brought a little sake. For the cold.", "*holds out a small gourd* Warms the bones." },
			Replies = {
				{ Text = "Not on watch. ...Pour it, though. I'll have it at dawn.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "Ha! A friend of the Shinsengumi. *drinks* Ah. That reached my toes.", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "Just a sip... if the captain smells it, I'll say it was you.", When = { Nature = Shy } },
			},
		},

		WT_NightBye = {
			Label = "I'll leave you to it",
			Next = "End",
			Player = { "I'll leave you to your watch.", "Stay awake. I'm off to sleep." },
			Replies = {
				{ Text = "Go well. The night's shorter for your company, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Mm. Thank you.", When = { Nature = { "Stoic" } } },
				{ Text = "Already? Oh. Well. I'll just... talk to the lantern again.", When = { Nature = { "Gossip", "Timid" } } },
			},
		},

		WT_NightGo = {
			Label = "A game of go?",
			Next = "WT_GoOpen",
			Player = { "Play a game of go to pass the time?", "Do you play go?" },
			Replies = {
				{ Text = "No board here. We play it in our heads on night watch. You place first. Where?", When = { Nature = AnyNature } },
				{ Text = "Go! Finally, a civilized question. In our heads, the old way. Your first stone?", When = { Nature = { "Proud", "Gossip" } } },
				{ Text = "I'm... not very good. But all right. In our heads. Where's your first stone?", When = { Nature = Shy } },
			},
		},

		WT_GoCorner = {
			Label = "The corner",
			Sets = { "WT_GoPartner" },
			Next = "WT_GoMid",
			Player = { "Corner star point. Like the old masters.", "The corner. Safe and sound." },
			Replies = {
				{ Text = "Safe. Dull. Like my captain. I answer on the far side...", When = { Nature = { "Proud", "Brave" } }, More = { "*a long silence* My group in the lower corner. You've nearly closed it. Do I live?" } },
				{ Text = "Sound.", When = { Nature = { "Stoic" } }, More = { "...Later. My lower group. You've almost enclosed it. Well?" } },
				{ Text = "Proper! I'll take the other corner...", When = { Nature = { "Gossip", "Coward", "Timid", "Meek" } }, More = { "*counting on fingers* Oh no. My lower corner's surrounded, isn't it?" } },
			},
		},

		WT_GoCenter = {
			Label = "Tengen, the center",
			Sets = { "WT_GoPartner" },
			Next = "WT_GoMid",
			Player = { "Tengen. The very center.", "Dead center of the board." },
			Replies = {
				{ Text = "Ha! Reckless! I love it.", When = { Nature = { "Brave", "Gossip" } }, More = { "...Many stones later. My lower group's caught in your net. Do I live?" } },
				{ Text = "Arrogant. ...Fine. I'll punish it from the corners.", When = { Nature = { "Proud", "Stoic" } }, More = { "*much later* Hm. My lower corner group. You've hemmed it in. Well?" } },
				{ Text = "The center? Is that allowed? Oh, it is? ...Oh dear.", When = { Nature = Shy }, More = { "My stones in the corner are all squashed. Are they dead?" } },
			},
		},

		WT_GoYield = {
			Label = "You place first",
			Sets = { "WT_GoPartner" },
			Next = "WT_GoMid",
			Player = { "You place the first stone.", "After you." },
			Replies = {
				{ Text = "Polite. Corner, then. *a long game in murmurs*", When = { Nature = AnyNature }, More = { "There. My lower group's in trouble. Do you close it?" } },
				{ Text = "Then I take tengen. Watch and learn.", When = { Nature = Bold }, More = { "*much later* ...Curse it. My lower group's nearly dead. Well?" } },
			},
		},

		WT_GoNo = {
			Label = "I can't play",
			Next = "End",
			Player = { "I've never learned it.", "I don't know how to play." },
			Replies = {
				{ Text = "Black stones, white stones, surround more ground than the other. That's all. And everything.", When = { Nature = AnyNature } },
				{ Text = "A swordsman who can't play go? How do you plan anything?", When = { Nature = { "Proud" } } },
				{ Text = "Oh! I could teach you. Another night. When it's less... dark.", When = { Nature = Shy } },
			},
		},

		WT_GoKill = {
			Label = "Close the last eye",
			Bond = 2,
			Next = "Chat",
			Player = { "I close the last eye.", "No mercy. I take the group." },
			Replies = {
				{ Text = "...Dead. All of it. You play like a tax collector.", Sets = { "WT_GoWon" } },
				{ Text = "Dead. Hm. I resign. Well played, {Sir}.", Sets = { "WT_GoWon" } },
				{ Text = "Ah, but you forgot my cutting point. Your wall collapses. I win by three!", Sets = { "WT_GoLost" } },
				{ Text = "Close it? Then I cut here, and here... and your whole side is mine.", Sets = { "WT_GoLost" } },
			},
		},

		WT_GoMercy = {
			Label = "Leave it a way out",
			Bond = 3,
			Next = "Chat",
			Player = { "I leave it a way out.", "Let it live. I'll win elsewhere." },
			Replies = {
				{ Text = "Mercy on the board. Rare. ...And you still win by two.", When = { Nature = { "Stoic", "Meek", "Timid", "Brave" } }, Sets = { "WT_GoWon" } },
				{ Text = "Pity? I'll make you regret that. *rescues group* ...I win by one!", When = { Nature = { "Proud", "Gossip" } }, Sets = { "WT_GoLost" } },
				{ Text = "You let it live? Oh, thank you! ...Wait, I still lose. By a lot.", When = { Nature = { "Coward" } }, Sets = { "WT_GoWon" } },
			},
		},

		WT_GoResign = {
			Label = "Let them win",
			Trust = 1,
			Next = "Chat",
			Player = { "I resign. You've beaten me.", "It's your game." },
			Replies = {
				{ Text = "You let me win?! ...I'll take it. I'll also know.", When = { Nature = { "Proud" } }, Sets = { "WT_GoLost" } },
				{ Text = "Ha! Victory! The first all month. Don't tell the others it was against a stranger.", When = { Nature = AnyNature }, Sets = { "WT_GoLost" } },
				{ Text = "...You weren't losing. I saw it. Thank you anyway.", When = { Nature = { "Stoic", "Meek" } }, Sets = { "WT_GoLost" } },
			},
		},

		WT_GoAgain = {
			Label = "Another game",
			Bond = 2,
			Next = "WT_GoOpen",
			Player = { "Another game, then.", "Set up the board in your head." },
			Replies = {
				{ Text = "Ha! Good. I've been planning my opening all week. You first.", When = { Nature = AnyNature } },
				{ Text = "Revenge. Sweet. Your first stone?", When = { Flag = "WT_GoWon" } },
				{ Text = "Don't go easy on me this time. ...Your first stone?", When = { Flag = "WT_GoLost" } },
			},
		},

		WT_GoNotTonight = {
			Label = "Not tonight",
			Next = "Chat",
			Player = { "Not tonight. I'm tired.", "Another night." },
			Replies = {
				{ Text = "Coward. ...I jest. Another night.", When = { Nature = AnyNature } },
				{ Text = "Oh. Another night, then. I'll practice.", When = { Nature = Shy } },
			},
		},

		WT_NightYokai = {
			Label = "Ever seen yokai?",
			Once = "WT_StoryYokai",
			Next = "WT_NightTalk",
			Player = { "Seen any yokai on your watch?", "Any ghosts walk at this hour?" },
			Replies = {
				{
					Text = "Don't— not at night. ...Fine. Once. A woman at the crossroads, face like an egg.",
					When = { Nature = { "Coward" } },
					More = { "No eyes. No mouth. Smooth. I dropped my spear. I still haven't found it." },
				},
				{
					Text = "Ha! I chased a will-o'-wisp into the paddies once. Lost a sandal. Won nothing.",
					When = { Nature = { "Brave" } },
				},
				{
					Text = "The maid at the teahouse? Her neck stretches at night. {Woman} swears it.",
					When = { Nature = { "Gossip" } },
					More = { "I've watched the window three nights. Nothing yet. But her lamp burns late." },
				},
				{ Text = "Foxes. Lights in the hills. I don't follow them.", When = { Nature = { "Stoic" } } },
				{ Text = "Yokai are peasant stories. ...But I don't walk past the old well alone.", When = { Nature = { "Proud" } } },
				{
					Text = "There's an umbrella in the temple storehouse. One eye. It hops.",
					When = { Nature = { "Timid", "Meek" } },
					More = { "{Priest} says it's a hundred years old and lonely. I bow to it. Just in case." },
				},
			},
		},

		WT_NightLeave = {
			Label = "Stay alert",
			Next = "End",
			Player = { "Stay alert, then.", "Keep your eyes open." },
			Replies = {
				{ Text = "Always. ...Mostly.", When = { Nature = AnyNature } },
				{ Text = "Alert. Yes. *yawns*", When = { Nature = { "Timid", "Gossip" } } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- Curfew
		---------------------------------------------------------------------------------------------
		WT_CurfewSleep = {
			Label = "Where can I sleep?",
			Trust = 1,
			Next = "Chat",
			Player = { "Where can a traveler sleep?", "Is there anywhere to stay the night?" },
			Replies = {
				{ Text = "The teahouse has a back room. {Okami} charges too much, but the futons are clean.", When = { Nature = AnyNature } },
				{ Text = "The temple lets pilgrims sleep in the hall. {Priest} snores, mind.", When = { Nature = AnyNature } },
				{ Text = "Teahouse. Back room.", When = { Nature = { "Stoic" } } },
				{ Text = "Teahouse! And {Okami} will want your whole life story for the discount.", When = { Nature = { "Gossip" } } },
			},
		},

		WT_CurfewWhy = {
			Label = "Why a curfew?",
			Once = "WT_StoryCurfew",
			Next = "WT_CurfewStory",
			Player = { "Why the curfew?", "Since when does the village lock up at night?" },
			Replies = {
				{
					Text = "Two winters ago, ronin came in the night. Five of them.",
					When = { Nature = AnyNature },
					More = { "They burned {Lender}'s storehouse and cut down the old night watchman.", "His name was Genta. He taught me to hold a spear." },
				},
				{
					Text = "Ronin. Two winters back. Fire. One dead.",
					When = { Nature = { "Stoic" } },
					More = { "We ring the bell now." },
				},
				{
					Text = "Oh, you haven't heard? Two winters ago! Ronin, fire, screaming!",
					When = { Nature = { "Gossip" } },
					More = { "{Lender}'s storehouse burned. Half the village cheered quietly. Don't repeat that." },
				},
			},
		},

		WT_StoryCaught = {
			Label = "Were they caught?",
			Once = "WT_StoryCaught",
			Next = "WT_CurfewStory",
			Player = { "Were they caught?", "What became of them?" },
			Replies = {
				{ Text = "Two hanged at the crossroads. One died of his wounds. Two got away.", When = { Nature = AnyNature }, More = { "Some say one still walks the roads with a burned hand." } },
				{ Text = "Two hanged. Two fled.", When = { Nature = { "Stoic" } } },
				{ Text = "The ones who got away... I see them in every straw hat. Every one.", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		WT_StoryLanterns = {
			Label = "I'll be careful",
			Bond = 2,
			Sets = { "WT_CurfewHeeded" },
			Next = "End",
			Player = { "I'll keep to the lantern-lit streets.", "I'll be careful. Thank you for telling me." },
			Replies = {
				{ Text = "Good. Genta would have liked you. Go safely, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Do. Good night.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_StoryShrug = {
			Label = "Long time ago",
			Trust = -1,
			Next = "Chat",
			Player = { "That was a long time ago.", "Ronin come and go." },
			Replies = {
				{ Text = "Not to us. The curfew stands.", When = { Nature = AnyNature } },
				{ Text = "Easy to say when it wasn't your village.", When = { Nature = Bold } },
			},
		},

		WT_CurfewSoon = {
			Label = "I'll be off soon",
			Trust = 1,
			Next = "End",
			Player = { "I'll be off the street soon.", "Just heading in." },
			Replies = {
				{ Text = "See that you are.", When = { Nature = AnyNature } },
				{ Text = "Thank you! It's one less thing to worry about.", When = { Nature = Shy } },
			},
		},

		WT_CurfewDefy = {
			Label = "I go where I please",
			Trust = -2,
			Mood = -5,
			Next = "End",
			NextWhenUpset = "Tense",
			Player = { "I go where I please.", "Your bell doesn't rule me." },
			Replies = {
				{ Text = "Then you'll please yourself into my cell.", When = { Nature = { "Proud" } } },
				{ Text = "Bold talk. The ronin said the same. Walk carefully.", When = { Nature = { "Brave", "Stoic" } } },
				{ Text = "Ooh. The village will hear about THAT.", When = { Nature = { "Gossip" } } },
				{ Text = "...I-I'll pretend I didn't hear that.", When = { Nature = Shy } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- News from the road
		---------------------------------------------------------------------------------------------
		WT_RoadSmoke = {
			Label = "Smoke near the ford",
			Bond = 3,
			Sets = { "WT_GaveNews" },
			Next = "WT_RoadTrade",
			Player = { "Smoke near the ford. Too much for a farmhouse.", "I saw campfire smoke past the ford." },
			Replies = {
				{ Text = "Smoke... the old charcoal kilns. That's where they'd camp. Thank you.", When = { Nature = { "Brave", "Stoic" } } },
				{ Text = "I'll tell the captain. He won't listen. He never listens. Thank you anyway.", When = { Nature = { "Proud", "Gossip" } } },
				{ Text = "Smoke?! Near the ford? That's an hour's walk! Oh, kami...", When = { Nature = Shy } },
			},
		},

		WT_RoadQuiet = {
			Label = "Quiet, mostly",
			Trust = 1,
			Next = "WT_RoadTrade",
			Player = { "Quiet, mostly. Pilgrims, an ox cart.", "Nothing much. Rain and mud." },
			Replies = {
				{ Text = "Quiet's good. Quiet means I eat dinner.", When = { Nature = AnyNature } },
				{ Text = "Quiet. Boring. I'd hoped for a procession at least.", When = { Nature = { "Gossip", "Brave" } } },
			},
		},

		WT_RoadTall = {
			Label = "Forty bandits!",
			Next = "WT_RoadTrade",
			Player = { "Forty bandits at the pass! I barely escaped!", "A whole army of bandits, coming this way!" },
			Replies = {
				{ Text = "F-forty?! I must tell the captain! Thank you, {Sir}!", When = { Nature = Shy }, Sets = { "WT_ToldTall" } },
				{ Text = "Forty. And they all hid behind one rock, did they?", When = { Nature = Doubters }, Sets = { "WT_Lied" } },
				{ Text = "Forty! Oh, wait until {Woman} hears— hold on. Forty? Really?", When = { Nature = { "Gossip" } }, Sets = { "WT_Lied" } },
			},
		},

		WT_RoadNothing = {
			Label = "I saw nothing",
			Next = "Chat",
			Player = { "I saw nothing worth telling.", "I wasn't paying attention." },
			Replies = {
				{ Text = "Nothing. Of course. Nobody sees anything.", When = { Nature = AnyNature } },
				{ Text = "Oh. Well. Next time, look. For me?", When = { Nature = Shy } },
			},
		},

		WT_TradeRumor = {
			Label = "And news here?",
			Action = "Rumor",
			Next = "Talk",
			Player = { "Your turn. What's the news here?", "And what goes on in the village?" },
			Replies = {},
			Branches = {
				Enough = {
					"That's all I know, {Sir}. The Shinsengumi sees more than it hears.",
					"Nothing more worth telling. Ask {Okami}. She hears everything.",
				},
			},
		},

		WT_TradeWork = {
			Label = "Any work for me?",
			Show = { Favor = { "None" } },
			Action = "AskFavor",
			Player = { "Is there work for a sword?", "Could you use a hand?" },
			Replies = { "Nothing just now, {Sir}. Come back another day." },
		},

		WT_TradeBye = {
			Label = "Safe watch",
			Next = "Chat",
			Player = { "Safe watch.", "I'll let you get back to it." },
			Replies = {
				{ Text = "And safe roads, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Mm.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_TallSorry = {
			Label = "I exaggerated",
			Bond = 3,
			Clears = { "WT_ToldTall" },
			Next = "Chat",
			Player = { "I exaggerated. I'm sorry.", "There may have been... fewer than forty." },
			Replies = {
				{ Text = "Fewer. Like three. And a dog. ...Fine. Next time just say three.", When = { Nature = AnyNature } },
				{ Text = "Oh. Well. At least you said so. I'll... tell the captain. Eventually.", When = { Nature = Shy } },
			},
		},

		WT_TallInsist = {
			Label = "They must have left",
			Trust = -2,
			Mood = -3,
			Next = "Chat",
			Player = { "They must have moved on.", "Forty. I counted. They left." },
			Replies = {
				{ Text = "Forty bandits who left no footprints. Remarkable bandits.", When = { Nature = AnyNature } },
				{ Text = "R-really? Then they're out there somewhere! Oh no. Oh no.", When = { Nature = { "Coward" } } },
			},
		},

		WT_TallLaugh = {
			Label = "Laugh it off",
			Trust = 1,
			Next = "Chat",
			Player = { "*laughs* Did you really go out there?", "At least you got some air." },
			Replies = {
				{ Text = "All night. In the cold. With a spear and a very small lantern. Ha. Ha.", When = { Nature = AnyNature } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- Bad weather duty
		---------------------------------------------------------------------------------------------
		WT_WeatherTea = {
			Label = "Fetch you hot tea",
			Spend = 5,
			Bond = 5,
			Sets = { "WT_BroughtTea" },
			Next = "Chat",
			Player = { "Let me fetch you hot tea from the teahouse.", "*returns with a steaming cup* Here." },
			Replies = {
				{ Text = "*cradles the cup* ...You're a good soul, {Sir}. Don't tell the captain I sat down.", When = { Nature = AnyNature } },
				{ Text = "*sips* ...Thank you.", When = { Nature = { "Stoic" } } },
				{ Text = "For me? I... a guard shouldn't. *drinks it all* Thank you.", When = { Nature = { "Proud" } } },
				{ Text = "Oh, it's hot! My fingers! I can feel them again!", When = { Nature = Shy } },
			},
		},

		WT_WeatherEaves = {
			Label = "Come under the eaves",
			Trust = 1,
			Next = "WT_WeatherTalk",
			Player = { "Step under the eaves a moment.", "Come out of the weather. Just a moment." },
			Replies = {
				{ Text = "And leave my post? ...One moment. Only one.", When = { Nature = { "Proud", "Brave" } } },
				{ Text = "No. ...Fine.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh, yes please. *ducks under at once*", When = { Nature = { "Coward", "Timid", "Meek", "Gossip" } } },
			},
		},

		WT_WeatherWorst = {
			Label = "Worst you've seen?",
			Once = "WT_StoryWinter",
			Next = "WT_WeatherTalk",
			Player = { "What's the worst weather you've stood in?", "Seen worse than this?" },
			Replies = {
				{ Text = "The winter of the long snow. The pass closed forty days.", When = { Nature = AnyNature }, More = { "We ate the seed rice. Then the horse. The headman wept at planting." } },
				{ Text = "The 210th day storm. Took the shrine roof clean off.", When = { Nature = { "Gossip", "Brave" } }, More = { "{Priest} chased the roof down the road in his sleeping robe. Best day of my life." } },
				{ Text = "Long snow. Forty days. Don't ask more.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_WeatherWarm = {
			Label = "Stay warm",
			Next = "Chat",
			Player = { "Stay warm.", "Back to it, then." },
			Replies = {
				{ Text = "Warm. Ha. I'll try. Thank you, {Sir}.", When = { Nature = AnyNature } },
			},
		},

		WT_WeatherDuty = {
			Label = "Part of the job",
			Trust = 1,
			Next = "Chat",
			Player = { "It comes with the spear, I suppose.", "Duty doesn't wait for sun." },
			Replies = {
				{ Text = "It does. A guard who fears weather should be a weaver.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Easy for you to say, under that hat.", When = { Nature = { "Gossip", "Brave" } } },
				{ Text = "I know... I know. I just wish it came with a warmer coat.", When = { Nature = Shy } },
			},
		},

		WT_WeatherBye = {
			Label = "Good luck out here",
			Next = "End",
			Player = { "Good luck out here.", "I'll leave you to it." },
			Replies = {
				{ Text = "Mm. Go dry yourself.", When = { Nature = AnyNature } },
				{ Text = "Lucky. Some of us can't leave.", When = { Nature = { "Gossip", "Proud" } } },
			},
		},

		WT_TeaMore = {
			Label = "More tea?",
			Spend = 5,
			Bond = 3,
			Next = "Chat",
			Player = { "I happen to have brought tea again.", "*holds out a warm cup* Same as last time." },
			Replies = {
				{ Text = "You're spoiling me. ...Don't stop.", When = { Nature = AnyNature } },
				{ Text = "*drinks* ...I'll speak for you to the captain. Any time.", When = { Nature = { "Stoic", "Proud" } } },
			},
		},

		WT_TeaJoke = {
			Label = "Not this time",
			Trust = 1,
			Next = "Chat",
			Player = { "No tea today. Just sympathy.", "Sympathy is free. Tea isn't." },
			Replies = {
				{ Text = "Sympathy doesn't warm the fingers. ...But thank you.", When = { Nature = AnyNature } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- A guard who has heard bad things
		---------------------------------------------------------------------------------------------
		WT_SuspExaggerate = {
			Label = "People exaggerate",
			Next = "WT_SuspDeal",
			Player = { "People exaggerate.", "Village talk grows in the telling." },
			Replies = {
				{ Text = "Some. Not all.", When = { Nature = { "Stoic" } }, More = { "Here's my offer. No trouble till the new moon, and I'll speak for you." } },
				{ Text = "Oh, they do! I do! But not THAT much.", When = { Nature = { "Gossip" } }, More = { "Tell you what. Keep clean a while, and I'll spread better stories." } },
				{ Text = "Maybe. Prove it. No trouble till the new moon, and I'll speak for you.", When = { Nature = { "Brave", "Proud" } } },
				{ Text = "M-maybe... if you stay out of trouble a while, I could... say so. To the others.", When = { Nature = Shy } },
			},
		},

		WT_SuspChanged = {
			Label = "I'm changing",
			Bond = 3,
			Next = "WT_SuspDeal",
			Player = { "I'm trying to change.", "Whatever I was, I'm trying to be better." },
			Replies = {
				{ Text = "Then show me. Words are cheap. Keep the peace till the new moon.", When = { Nature = { "Brave" } } },
				{ Text = "Everyone's changed, once caught. ...Prove it, and I'll speak for you.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "...I'd like to believe that. Keep out of trouble, and I will.", When = { Nature = { "Meek", "Timid", "Gossip", "Coward" } } },
			},
		},

		WT_SuspBribe = {
			Label = "Coin for some peace",
			Spend = 20,
			Next = "Chat",
			Player = { "Perhaps this buys a little peace.", "*slides coins over* For your trouble." },
			Replies = {
				{ Text = "...I didn't see you. I never see you. Go.", When = { Nature = { "Coward", "Gossip", "Timid", "Meek" } }, Sets = { "WT_BribeTaken" } },
				{ Text = "That's for the shrine box. And now I watch you twice as hard.", When = { Nature = { "Stoic", "Proud", "Brave" } }, Sets = { "WT_BribeRefused" }, Next = "End" },
			},
		},

		WT_SuspDefy = {
			Label = "Watch all you like",
			Mood = -4,
			Trust = -2,
			Next = "End",
			NextWhenUpset = "Tense",
			Player = { "Watch all you like.", "Follow me, then. You'll be bored." },
			Replies = {
				{ Text = "Oh, I will.", When = { Nature = AnyNature } },
				{ Text = "Bored is better than buried. Off with you.", When = { Nature = Bold } },
				{ Text = "I... will. From a distance. A good distance.", When = { Nature = Shy } },
			},
		},

		WT_DealAccept = {
			Label = "Agreed",
			Bond = 4,
			Sets = { "WT_OnProbation" },
			Next = "Chat",
			Player = { "Agreed. No trouble.", "You have my word." },
			Replies = {
				{ Text = "Your word. I'll hold it like a coin and bite it later.", When = { Nature = AnyNature } },
				{ Text = "Good. Don't make me a fool.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Oh good. Good! I'll tell the others you're... trying.", When = { Nature = Shy } },
			},
		},

		WT_DealWhy = {
			Label = "Why help me?",
			Once = "WT_DealWhy",
			Next = "WT_SuspDeal",
			Player = { "Why would you speak for me?", "What's in it for you?" },
			Replies = {
				{ Text = "A cornered dog bites. A trusted one guards. I'd rather you guard.", When = { Nature = { "Brave", "Stoic" } } },
				{ Text = "Someone gave me a second chance once. I'm still paying it forward.", When = { Nature = { "Meek", "Timid" } } },
				{ Text = "A reformed scoundrel is the best story there is. I want to tell it.", When = { Nature = { "Gossip" } } },
				{ Text = "Because if you behave, I sleep. And I like sleep.", When = { Nature = { "Proud", "Coward" } } },
			},
		},

		WT_DealRefuse = {
			Label = "I owe you nothing",
			Trust = -3,
			Next = "End",
			Player = { "I owe you nothing.", "Keep your deal." },
			Replies = {
				{ Text = "Then we understand each other. Badly.", When = { Nature = AnyNature } },
			},
		},

		WT_ProbThanks = {
			Label = "Thank you",
			Bond = 3,
			Next = "Chat",
			Player = { "Thank you for speaking for me.", "I meant it. Thank you." },
			Replies = {
				{ Text = "Don't thank me. Keep doing it.", When = { Nature = AnyNature } },
				{ Text = "Hmph. I've a reputation for good judgment now. Don't ruin it.", When = { Nature = { "Proud" } } },
			},
		},

		WT_ProbJoke = {
			Label = "Bored yet?",
			Trust = 1,
			Next = "Chat",
			Player = { "Bored of watching me yet?", "Told you I'd be dull." },
			Replies = {
				{ Text = "Dreadfully. It's wonderful.", When = { Nature = AnyNature } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- A guard who recognizes a wanted face
		---------------------------------------------------------------------------------------------
		WT_WantedDeny = {
			Label = "You're mistaken",
			Next = "End",
			Player = { "You're mistaken.", "I just have one of those faces." },
			Replies = {
				{ Text = "Y-yes. Mistaken. The drawing's very poor. Go. Quickly.", When = { Nature = { "Coward", "Timid", "Meek" } }, Sets = { "WT_LetSlip" } },
				{ Text = "Mm. The ears are different, I suppose. Off you go. ...Probably.", When = { Nature = { "Gossip" } }, Sets = { "WT_LetSlip" } },
				{ Text = "The scar says otherwise. You'll come with me.", When = { Nature = { "Stoic", "Proud", "Brave" } }, Opens = "Wanted" },
			},
		},

		WT_WantedBribe = {
			Label = "Look the other way",
			Spend = 30,
			Next = "End",
			Player = { "*presses coins into the guard's hand* You never saw me.", "Look the other way. Here." },
			Replies = {
				{ Text = "...I never saw you. Go before I see you.", When = { Nature = { "Coward", "Gossip", "Timid" } }, Sets = { "WT_BribeTaken" } },
				{ Text = "A bribe. Another charge for the list. Hands where I can see them.", When = { Nature = { "Stoic", "Proud", "Brave", "Meek" } }, Opens = "Wanted" },
			},
		},

		WT_WantedPlead = {
			Label = "I had my reasons",
			Next = "End",
			Player = { "I had my reasons. Hear me out.", "It's not what the notice says." },
			Replies = {
				{ Text = "...Go. Before I change my mind. I never saw you.", When = { Nature = { "Meek", "Brave" } }, Sets = { "WT_LetSlip" } },
				{ Text = "Tell your reasons to {Magistrate}. I'll say you came quietly.", When = { Nature = { "Stoic", "Proud", "Gossip", "Coward", "Timid" } }, Opens = "Wanted" },
			},
		},

		WT_WantedSurrender = {
			Label = "I'll come quietly",
			Next = "End",
			Player = { "I'll come quietly.", "*holds out both hands* Lead on." },
			Replies = {
				{ Text = "Wise. It goes easier for those who come quietly.", When = { Nature = AnyNature }, Opens = "Wanted" },
				{ Text = "Oh! Oh, thank goodness. I didn't know what I'd do if you ran.", When = { Nature = Shy }, Opens = "Wanted" },
			},
		},

		---------------------------------------------------------------------------------------------
		-- Life on the watch (from GuardTalk)
		---------------------------------------------------------------------------------------------
		WT_TalkWatch = {
			Label = "Life in the Shinsengumi",
			Show = { Standing = Civil },
			Trust = 1,
			Next = "WT_Topics",
			Player = { "How goes the Shinsengumi?", "Tell me about the Shinsengumi.", "Long day at the post?" },
			Replies = {
				-- What the guard remembers of the player, now and then
				{ Text = "Hm. Will I get the truth out of you this time?", When = { Flag = "WT_Lied", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "You gave me straight answers at the post. I'll do the same. Ask.", When = { Flag = "WT_Honest", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Oh, it's the one with no business. Found some manners since?", When = { Flag = "WT_Rude", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "*glances around* We don't speak of the coin. What do you want to know?", When = { Flag = "WT_BribeTaken", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Here to buy the Shinsengumi again? No? Then ask.", When = { Flag = "WT_BribeRefused", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "My go partner! I've replayed that game in my head all week.", When = { Flag = "WT_GoPartner", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "The tea-bringer! Ask whatever you like.", When = { Flag = "WT_BroughtTea", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Seen any more armies of forty lately? Ha. Go on, ask.", When = { Flag = "WT_ToldTall", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Keeping to the lanterns at night, I see. Good. What is it?", When = { Flag = "WT_CurfewHeeded", NoFlag = "WT_Recalled", Time = { "Night" } }, Sets = Recalled },
				{ Text = "Still behaving? Then you can ask me anything.", When = { Flag = "WT_OnProbation", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Still think the magistrate's rotten? So do I. Quietly. What is it?", When = { Flag = "WT_Doubter", NoFlag = "WT_Recalled" }, Sets = Recalled },

				-- Anyone else
				{ Text = "The Shinsengumi? Long hours, short pay, and travelers asking that. What would you know?", When = { Standing = { "Stranger" } } },
				{ Text = "A stranger curious about guard duty. That's new. ...Ask, then.", When = { Standing = { "Stranger" } } },
				{ Text = "Same as ever, {Sir}. Sit on the bench a while. Ask away.", When = { Standing = Known } },
				{ Text = "Nights are the worst. Ask me something to keep me awake.", When = { Time = { "Night" } } },
				{ Text = "Wet. Ask your questions before I drown.", When = { Weather = { "Rain" } } },
				{ Text = "Cold enough to freeze spit. Ask, quickly.", When = { Weather = { "Snow" } } },
				"The Shinsengumi? Ask what you like. I'll answer what I can.",
			},
		},

		WT_ComeClean = {
			Label = "About my lie...",
			Show = { Flag = "WT_Lied" },
			Bond = 5,
			Sets = { "WT_Honest" },
			Clears = { "WT_Lied" },
			Next = "Talk",
			Player = { "I lied to you before. I'm sorry.", "What I told you earlier wasn't true. Forgive me." },
			Replies = {
				{ Text = "I knew. ...But you said it. That counts for something.", When = { Nature = { "Proud" } } },
				{ Text = "*nods* Noted. Forgotten.", When = { Nature = { "Stoic" } } },
				{ Text = "I KNEW it! ...Thank you for saying so. Truly.", When = { Nature = { "Gossip" } } },
				{ Text = "Takes spine to admit a lie to the Shinsengumi. Clean slate, {Sir}.", When = { Nature = { "Brave" } } },
				{ Text = "You... lied? Oh. Well... thank you for telling me now.", When = { Nature = Shy } },
			},
		},

		WT_TDuty = {
			Label = "The work itself?",
			Next = "WT_Duty",
			Player = { "What does a day in the Shinsengumi look like?", "What do you actually do all day?" },
			Replies = {
				{ Text = "Stand. Watch. Eat. Stand. Sleep.", When = { Nature = { "Stoic" } } },
				{ Text = "Gate at dawn. Rounds at noon. Lanterns at dusk. Again tomorrow.", When = { Nature = { "Stoic" } } },
				{ Text = "I keep three hundred souls safe while they snore. Nobody thanks me.", When = { Nature = { "Proud" } } },
				{ Text = "Watching! Who visits whom, who comes home late. I know everything.", When = { Nature = { "Gossip" } } },
				{ Text = "Mostly I pray nothing happens. It mostly works.", When = { Nature = { "Coward" } } },
				{ Text = "Um... rounds, the gate, the lanterns... and fetching the captain's tea.", When = { Nature = { "Timid" } } },
				{ Text = "Whatever's needed, {Sir}. Sweeping the post, mostly. Someone has to.", When = { Nature = { "Meek" } } },
				{ Text = "Rounds at dawn, the pass at noon, drunks at night. I'd trade it all for one honest fight.", When = { Nature = { "Brave" } } },
				{ Text = "Same as any watch, but colder. My spear hand's been numb since dawn.", When = { Nature = AnyNature, Weather = { "Snow" } } },
				{ Text = "In harvest? Guarding rice carts from everyone, including the farmers.", When = { Nature = AnyNature, Season = { "Autumn" } } },
			},
		},

		WT_DutyStrange = {
			Label = "Strangest night?",
			Once = "WT_StoryStrange",
			Next = "WT_Duty",
			Player = { "What's the strangest thing you've seen on watch?", "Any odd nights on duty?" },
			Replies = {
				{
					Text = "A heron on the shrine roof, in fog. Half the Shinsengumi swore it was a tengu.",
					When = { Nature = { "Stoic", "Proud" } },
					More = { "The captain loosed an arrow. Missed. The heron looked offended and flew off." },
				},
				{ Text = "The lantern by the well went out by itself. I ran. It was a moth. A large moth.", When = { Nature = { "Coward" } } },
				{
					Text = "The headman's son climbing out of the teahouse window at dawn!",
					When = { Nature = { "Gossip" } },
					More = { "In someone else's sandals. Women's sandals. I've been dining on that for a year." },
				},
				{ Text = "An ox broke loose at the autumn festival. I stopped it with my bare hands. Mostly bare.", When = { Nature = { "Proud" } } },
				{
					Text = "Three ronin, drunk, wanting the toll box. I sent two into the paddy.",
					When = { Nature = { "Brave" } },
					More = { "The third ran. I still have his sandal. Nailed above the door." },
				},
				{
					Text = "Someone left a basket at the post one night. A baby inside.",
					When = { Nature = { "Timid", "Meek" } },
					More = { "{Doctor}'s household took her in. She waves at me every morning. I wave back." },
				},
			},
		},

		WT_DutyWhy = {
			Label = "Why the spear?",
			Once = "WT_StoryWhy",
			Next = "WT_Why",
			Player = { "Why did you take up the spear?", "How did you end up in the Shinsengumi?" },
			Replies = {
				{ Text = "My father held this post. And his father. Who else would they trust?", When = { Nature = { "Proud" } } },
				{
					Text = "Bandits burned my village when I was small.",
					When = { Nature = { "Brave" } },
					More = { "I hid in the rice bin and listened. I swore no one would ever hide like that again." },
				},
				{ Text = "My mother said a guard gets rice even in famine years. She wasn't wrong.", When = { Nature = { "Coward" } } },
				{ Text = "The captain needed someone, and I... didn't know how to say no.", When = { Nature = { "Timid" } } },
				{ Text = "Third son. No land for me. The spear was all that was left to inherit.", When = { Nature = { "Meek" } } },
				{ Text = "Because a guard hears everything first! Also, the rice stipend.", When = { Nature = { "Gossip" } } },
				{ Text = "Debt. Paid now. Stayed anyway.", When = { Nature = { "Stoic" } } },
				{
					Text = "They said a woman couldn't hold the gate.",
					When = { Gender = { "Female" }, Nature = AnyNature },
					More = { "I held it through two bandit raids. They stopped saying it." },
				},
			},
		},

		WT_WhyRegret = {
			Label = "Any regrets?",
			Bond = 2,
			Next = "WT_Duty",
			Player = { "Any regrets?", "Would you choose it again?" },
			Replies = {
				{ Text = "Some nights. Never the mornings, when the village wakes up whole.", When = { Nature = AnyNature } },
				{ Text = "None.", When = { Nature = { "Stoic" } } },
				{ Text = "Every day! ...And I'd still do it. Don't tell anyone that part.", When = { Nature = { "Gossip", "Coward" } } },
			},
		},

		WT_WhyHonest = {
			Label = "An honest choice",
			Trust = 2,
			Next = "WT_Duty",
			Player = { "An honest reason. More than most have.", "That's a good reason." },
			Replies = {
				{ Text = "...Thank you, {Sir}. Not many ask, and fewer listen.", When = { Nature = AnyNature } },
				{ Text = "Of course it is.", When = { Nature = { "Proud" } } },
			},
		},

		WT_DutyFamily = {
			Label = "Family back home?",
			Once = "WT_StoryFamily",
			Next = "WT_Family",
			Player = { "Do you have family?", "Anyone waiting for you at home?" },
			Replies = {
				{ Text = "My mother, {N.Mother}. She thinks I'm a clerk. Safer that way.", When = { Nature = { "Meek" } } },
				{ Text = "{N.Father} was captain before this captain. I'll be captain after.", When = { Nature = { "Proud" } } },
				{ Text = "{N.Spouse} keeps our house. I keep the village. Fair trade, I tell them.", When = { Nature = { "Brave" } } },
				{ Text = "{N.Son} wants to be a guard like me. I keep hoping he'll grow out of it.", When = { Nature = { "Coward" } } },
				{ Text = "{N.Sister} married a sake brewer two valleys over. I get the gossip AND the sake.", When = { Nature = { "Gossip" } } },
				{ Text = "{N.Daughter}. Seven years old. ...That's enough about that.", When = { Nature = { "Stoic" } } },
				{ Text = "Only {N.Brother}. He went to the capital. He doesn't write.", When = { Nature = { "Timid" } } },
			},
		},

		WT_FamilyObon = {
			Label = "See them at Obon?",
			Next = "WT_Duty",
			Player = { "Will you see them at Obon?", "Do you get leave for the festivals?" },
			Replies = {
				{ Text = "If the captain gives leave. He never gives leave.", When = { Nature = AnyNature } },
				{ Text = "Maybe.", When = { Nature = { "Stoic" } } },
				{ Text = "I'll walk all night if I must.", When = { Nature = { "Brave" } } },
				{ Text = "The festival's the busiest night for the Shinsengumi. So, no. Never.", When = { Nature = { "Gossip", "Proud" } } },
			},
		},

		WT_FamilyPray = {
			Label = "I'll pray for them",
			Trust = 1,
			Bond = 3,
			Next = "WT_Duty",
			Player = { "I'll say a prayer for them at the shrine.", "May the kami keep them well." },
			Replies = {
				{ Text = "...That's kind, from a stranger. Thank you, {Sir}.", When = { Standing = { "Stranger" } } },
				{ Text = "Thank you, {Sir}. You're a good friend to have.", When = { Standing = Known } },
				"...Thank you.",
			},
		},

		WT_TCaptain = {
			Label = "Your captain?",
			Next = "WT_Captain",
			Player = { "What's your captain like?", "Who commands the Shinsengumi here?" },
			Replies = {
				{ Text = "A fine soldier, once. Now he counts rice for the magistrate.", When = { Nature = { "Proud" } } },
				{ Text = "Fair. Hard. Fair.", When = { Nature = { "Stoic" } } },
				{ Text = "He's sweet on {Okami}. Everyone knows. He thinks no one knows.", When = { Nature = { "Gossip" } } },
				{ Text = "He shouts. A great deal. I try to be elsewhere.", When = { Nature = { "Coward" } } },
				{ Text = "He fought at a river crossing in his youth. Won't talk of it. I respect that.", When = { Nature = { "Brave" } } },
				{ Text = "He frightens me. But he remembers all our names. Even mine.", When = { Nature = { "Timid" } } },
				{ Text = "He's patient with me. More than I deserve.", When = { Nature = { "Meek" } } },
			},
		},

		WT_CapStory = {
			Label = "Strict, is he?",
			Once = "WT_StoryCaptain",
			Next = "WT_Captain",
			Player = { "Strict, is he?", "What does he do when you slip?" },
			Replies = {
				{ Text = "Last spring, one of us yawned. He had the whole watch run the paddies in armor.", When = { Nature = AnyNature } },
				{ Text = "He fined a guard for snoring on duty. The guard was me. I still say it was the wind.", When = { Nature = { "Gossip", "Timid" } } },
				{ Text = "Strict. He once made me stand at the gate for two days. I didn't complain. Much.", When = { Nature = { "Proud", "Brave" } } },
				{ Text = "He's strict. But he sat by Genta's bed all night when the ronin came. I saw.", When = { Nature = { "Stoic", "Meek", "Coward" } } },
			},
		},

		WT_CapMagistrate = {
			Label = "And the magistrate?",
			Next = "WT_Justice",
			Player = { "And the magistrate's justice?", "What's {Magistrate} like as a judge?" },
			Replies = {
				{ Text = "{Magistrate} hangs who he must and taxes who he can.", When = { Nature = { "Proud" } } },
				{ Text = "The law. Hard as winter.", When = { Nature = { "Stoic" } } },
				{ Text = "{Magistrate}? He dines with {Lender} every month. Draw your own conclusions.", When = { Nature = { "Gossip" } } },
				{ Text = "Shh! Not so loud. He has ears in every teahouse.", When = { Nature = { "Coward" } } },
				{ Text = "Fair to those who can pay for fairness. I don't like it. I enforce it.", When = { Nature = { "Brave" } } },
				{ Text = "He sentenced a man for a stolen radish once. I... think about that.", When = { Nature = { "Timid" } } },
				{ Text = "It's not for me to judge {Magistrate}, {Sir}. I only carry the spear.", When = { Nature = { "Meek" } } },
			},
		},

		WT_JusticeFair = {
			Label = "Seems fair enough",
			Trust = 1,
			Next = "WT_Captain",
			Player = { "Sounds fair enough to me.", "The law has to be hard." },
			Replies = {
				{ Text = "It has to be. Otherwise it's just a suggestion.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Fair for whom, though?", When = { Nature = { "Brave", "Timid", "Gossip" } } },
				{ Text = "I-I suppose. Yes.", When = { Nature = { "Coward", "Meek" } } },
			},
		},

		WT_JusticeRotten = {
			Label = "Sounds rotten",
			Mood = -1,
			Next = "WT_Captain",
			Player = { "Sounds rotten to me.", "That's not justice. That's a market." },
			Replies = {
				{ Text = "Mind your tongue. I serve that law.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "*whispers* Rotten as a sunk barrel. You didn't hear it from me.", When = { Nature = { "Gossip" } }, Sets = { "WT_Doubter" } },
				{ Text = "...You're not wrong. Don't say it near the post.", When = { Nature = { "Brave", "Timid" } }, Sets = { "WT_Doubter" } },
				{ Text = "I-I didn't hear that. I'm deaf. Since birth.", When = { Nature = { "Coward", "Meek" } } },
			},
		},

		WT_JusticeCase = {
			Label = "Worst case you saw?",
			Once = "WT_StoryJustice",
			Next = "WT_Justice",
			Player = { "What's the worst judgment you've seen?", "Ever disagreed with a sentence?" },
			Replies = {
				{
					Text = "A widow behind on her rice tax. They took her loom.",
					When = { Nature = AnyNature },
					More = { "She weaves for {Lender} now, for nothing. I carried the loom out myself." },
				},
				{ Text = "A boy. Stole a charm from the shrine for his sick sister. Twenty strokes.", When = { Nature = { "Brave", "Meek" } }, More = { "His sister lived. He limps. He still says it was worth it." } },
				{ Text = "None. The law is the law.", When = { Nature = { "Proud" } }, More = { "...The loom. Maybe the loom." } },
			},
		},

		WT_TRoads = {
			Label = "Ronin and bandits?",
			Next = "WT_Roads",
			Player = { "What's out on the roads?", "Tell me about the bandits and ronin around here." },
			Replies = {
				{ Text = "Bandits in the hills, ronin on the roads. One wants your purse, the other your pride.", When = { Nature = AnyNature } },
				{ Text = "Trouble. Mostly hungry. Sometimes desperate. Desperate is worse.", When = { Nature = { "Stoic", "Brave" } } },
				{ Text = "Don't get me started. I can't sleep as it is.", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		WT_RoadsRonin = {
			Label = "And the ronin?",
			Next = "WT_Roads",
			Player = { "What of the ronin?", "Masterless samurai. Trouble?" },
			Replies = {
				{ Text = "Masterless dogs. Some still bite like samurai.", When = { Nature = { "Proud" } } },
				{ Text = "Some are bandits with better swords. Some are better men than lords.", When = { Nature = { "Brave" } } },
				{ Text = "Hungry men with swords. A bad mix.", When = { Nature = { "Stoic" } } },
				{ Text = "There's one sleeping in the temple. {Priest} feeds him. Mysterious, no?", When = { Nature = { "Gossip" } } },
				{ Text = "I keep their faces in my head. I see them when I sleep.", When = { Nature = { "Coward" } } },
				{ Text = "One helped me carry a cart out of the mud once. Then took a rice ball. Fair.", When = { Nature = { "Timid", "Meek" } } },
			},
		},

		WT_RoadsCamps = {
			Label = "Where do they camp?",
			Next = "WT_Camps",
			Player = { "Where do the bandits camp?", "Where would I find them?" },
			Replies = {
				{ Text = "The old charcoal kilns past the cedar ridge. Smoke there isn't charcoal anymore.", When = { Nature = AnyNature } },
				{ Text = "Kilns. Cedar ridge.", When = { Nature = { "Stoic" } } },
				{ Text = "Why? You're not going, are you? ...The kilns. Past the ridge. Don't go.", When = { Nature = Shy } },
			},
		},

		WT_CampsWhy = {
			Label = "Why not clear them?",
			Once = "WT_CampsWhy",
			Next = "WT_Camps",
			Player = { "Why doesn't the Shinsengumi clear them out?", "Why are they still there?" },
			Replies = {
				{ Text = "Twelve guards. Forty miles of road. The magistrate sends promises, not men.", When = { Nature = AnyNature } },
				{ Text = "We tried, in spring. Three came back with arrows in them. The captain won't try again.", When = { Nature = { "Brave", "Stoic" } } },
			},
		},

		WT_CampsWork = {
			Label = "Any work in it?",
			Show = { Favor = { "None" } },
			Action = "AskFavor",
			Player = { "I could help. Is there work for me?", "Give me something to do." },
			Replies = { "Not today, {Sir}. Come back when the captain's in a better mood." },
		},
	},

	Openers = {
		-- A new face at the post
		{
			Id = "WT_Check",
			When = GuardWhen({ Recall = { "None" }, Standing = { "Stranger" }, Repute = { "Unknown", "Respected" } }),
			Node = "WT_Check",
			Lines = {
				{ Text = "Hold, traveler. A new face with a sword gets a few questions. Your business?", When = { Nature = { "Brave", "Proud" } } },
				{ Text = "You. Stop. Nobody walks past my post armed without a word to me.", When = { Nature = { "Proud" } } },
				{ Text = "Halt. Name your business.", When = { Nature = { "Stoic" } } },
				{ Text = "A stranger! Where from, where to, and what's that sword for? I'm listening.", When = { Nature = { "Gossip" } } },
				{ Text = "H-hold there! ...Please. The Shinsengumi must ask your business. It's the rule.", When = { Nature = { "Coward" } } },
				{ Text = "Um. Halt, please? I'm to ask everyone... your business here, {Sir}?", When = { Nature = { "Timid" } } },
				{ Text = "Forgive the trouble, {Sir}. I'm obliged to ask your business in the village.", When = { Nature = { "Meek" } } },
				{ Text = "Armed and walking after dark. You'll answer a few questions, stranger.", When = { Nature = AnyNature, Time = Late } },
			},
		},

		-- A long night
		{
			Id = "WT_Night",
			When = GuardWhen({ Standing = Civil, Time = { "Night" } }),
			Node = "WT_Night",
			Lines = {
				{ Text = "*stifles a yawn* ...Long night.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh thank the kami, a person! I've been talking to the lantern for an hour.", When = { Nature = { "Gossip" } } },
				{ Text = "Don't mistake this for idleness. I am watching. Intensely. ...It's very dull.", When = { Nature = { "Proud" } } },
				{ Text = "Who's— oh. A person. A real person. Good. Stay a moment?", When = { Nature = { "Coward" } } },
				{ Text = "Oh... it's very quiet tonight, {Sir}. I don't mind company... if you don't.", When = { Nature = { "Timid" } } },
				{ Text = "Forgive me, {Sir}. I shouldn't chat on watch... but the night is very long.", When = { Nature = { "Meek" } } },
				{ Text = "Come warm your hands at the brazier. Nothing's moved but moths since dusk.", When = { Nature = { "Brave" } } },
			},
		},

		{
			Id = "WT_GoRematch",
			When = GuardWhen({ Flag = "WT_GoPartner", Time = Late }),
			Node = "WT_GoRematch",
			Lines = {
				{ Text = "You! I've been replaying our game for days. You cheated. I don't know how. Again?", When = { Flag = "WT_GoWon" } },
				{ Text = "My go partner! Back for another beating? I've been practicing on the cat.", When = { Flag = "WT_GoLost" } },
				"Ah, my go partner. Another game in our heads? The night's young.",
			},
		},

		-- Curfew
		{
			Id = "WT_Curfew",
			When = GuardWhen({ Standing = { "Stranger", "Acquaintance" }, Time = { "Night" } }),
			Node = "WT_Curfew",
			Lines = {
				{ Text = "Curfew. Off the street.", When = { Nature = { "Stoic" } } },
				{ Text = "You're out past the bell. Strangers who wander at night end up in my cell.", When = { Nature = { "Proud" } } },
				{ Text = "Out after the bell! Meeting someone? I won't tell. Well, I might.", When = { Nature = { "Gossip" } } },
				{ Text = "{Sir}, the bell's rung! I'd rather not be the one to find you in a ditch.", When = { Nature = { "Coward" } } },
				{ Text = "Curfew, {Sir}. Not for my sake. For the ronin who think the dark is theirs.", When = { Nature = { "Brave" } } },
				{ Text = "Um, {Sir}... the curfew bell rang a while ago. You should be inside.", When = { Nature = { "Timid", "Meek" } } },
			},
		},

		-- News from the road
		{
			Id = "WT_Road",
			When = GuardWhen({ Standing = Civil, Time = Daytime }),
			Node = "WT_Road",
			Lines = {
				{ Text = "You came by the road? Tell me everything. Bandits? Pilgrims? A lord's procession?", When = { Nature = { "Gossip" } } },
				{ Text = "The road. Trouble on it?", When = { Nature = { "Stoic" } } },
				{ Text = "You. Report. What did you see on the road?", When = { Nature = { "Proud" } } },
				{ Text = "D-did you pass the ford? Were there... you know. Bandits?", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "You've road dust on you, {Sir}. Would you tell me what's past the pass?", When = { Nature = { "Meek" } } },
				{ Text = "A traveler! Tell me there's something worth fighting out there. I'm going soft.", When = { Nature = { "Brave" } } },
			},
		},

		{
			Id = "WT_TallTale",
			When = GuardWhen({ Flag = "WT_ToldTall" }),
			Node = "WT_TallTale",
			Lines = {
				{
					Text = "You! Your forty bandits. The captain had me out all night at the pass.",
					More = { "Three charcoal burners and a dog. The dog was friendly." },
				},
			},
		},

		-- Bad weather duty
		{
			Id = "WT_Weather",
			When = GuardWhen({ Standing = Civil, Weather = Wet }),
			Node = "WT_Weather",
			Lines = {
				{ Text = "Rain down my collar since dawn. These straw capes drink water like sponges.", When = { Nature = AnyNature, Weather = { "Rain" } } },
				{ Text = "Can't feel my toes. Can't feel my spear hand. Can still feel my opinion of the captain.", When = { Nature = AnyNature, Weather = { "Snow" } } },
				{ Text = "*water drips from the brim of a straw hat* ...Wet.", When = { Nature = { "Stoic" }, Weather = { "Rain" } } },
				{ Text = "A guard of the Shinsengumi does not shiver. This is... vigorous vigilance.", When = { Nature = { "Proud" }, Weather = { "Snow" } } },
				{ Text = "The others are dry in the guardhouse playing dice while I stand here. Remember that.", When = { Nature = { "Gossip" } } },
				{ Text = "Snow hides footprints. Bandits love snow. I hate snow.", When = { Nature = { "Coward" }, Weather = { "Snow" } } },
				{ Text = "Ha! Rain's good. Washes the road and keeps the thieves home.", When = { Nature = { "Brave" }, Weather = { "Rain" } } },
			},
		},

		{
			Id = "WT_TeaAgain",
			When = GuardWhen({ Flag = "WT_BroughtTea", Weather = Wet }),
			Node = "WT_TeaAgain",
			Lines = {
				"{Sir}! Come to save me with tea again? ...I jest. Mostly.",
				"The tea-bringer returns! Tell me you're carrying something hot.",
			},
		},

		-- A guard who has heard bad things, or knows a wanted face
		{
			Id = "WT_Suspicious",
			When = GuardWhen({ Repute = Mistrusted, Standing = { "Stranger", "Acquaintance" } }),
			Node = "WT_Susp",
			Lines = {
				{ Text = "So. The one the village whispers about. Don't expect a welcome at my post.", When = { Nature = { "Proud" } } },
				{ Text = "Y-you... I know who you are. Keep your hands where I can see them. Please.", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "I know your face. I'm watching.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh, it's you! Everyone's talking. Is any of it true? Be honest, I'll know.", When = { Nature = { "Gossip" } } },
				{ Text = "I've heard about you. I don't scare. Tell me why I shouldn't run you out.", When = { Nature = { "Brave" } } },
				{ Text = "Forgive me, {Sir}, but people say things about you. Are they... true?", When = { Nature = { "Meek" } } },
			},
		},

		{
			Id = "WT_Probation",
			When = GuardWhen({ Flag = "WT_OnProbation" }),
			Node = "WT_Probation",
			Lines = {
				{ Text = "Still keeping the peace? Good. I've told the others you're not so bad.", When = { Nature = AnyNature } },
				{ Text = "You've kept your word. I'm surprised. Pleasantly.", When = { Nature = { "Proud", "Stoic" } } },
			},
		},

		{
			Id = "WT_Wanted",
			When = { Role = Guard, Hurt = false, Wanted = true },
			Node = "WT_Wanted",
			Lines = {
				{ Text = "Th-that face... the notice on the board... are you...?", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Your face is on the board.", When = { Nature = { "Stoic" } } },
				{ Text = "Well, well. The notice board walks on two legs. Hold still.", When = { Nature = { "Proud" } } },
				{ Text = "Oh! You look just like the drawing on the notice board! Funny, isn't it? ...Isn't it?", When = { Nature = { "Gossip" } } },
				{ Text = "Wait. Your face... there's a notice at the post that looks a great deal like you.", When = { Nature = { "Brave", "Meek" } } },
			},
		},
	},

	Inject = {
		GuardTalk = { "WT_TalkWatch", "WT_ComeClean" },
	},
}

return Pack
