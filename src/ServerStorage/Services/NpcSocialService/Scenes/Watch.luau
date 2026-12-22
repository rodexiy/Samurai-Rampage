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

		-- A drunk to carry home
		WT_Drunk = { "WT_DrunkHelp", "WT_DrunkWhy", "WT_DrunkDitch", "WT_DrunkLeave" },
		WT_DrunkCarry = { "WT_DrunkHome", "WT_DrunkSong", "WT_DrunkTrough", "WT_DrunkCell" },
		WT_DrunkDoor = { "WT_DoorExplain", "WT_DoorRun", "WT_DoorBlame" },
		WT_DrunkGift = { "WT_DrunkGiftTake", "WT_DrunkGiftRefuse" },

		-- Minding the gate while the guard chases a thief
		WT_Thief = { "WT_ThiefGate", "WT_ThiefWith", "WT_ThiefWhy", "WT_ThiefNo" },
		WT_ThiefSaw = { "WT_SawChild", "WT_SawNone", "WT_SawRonin", "WT_SawNothing" },
		WT_ThiefMercy = { "WT_MercyLet", "WT_MercyPay", "WT_MercyLaw" },
		WT_ThiefBoy = { "WT_BoyTake", "WT_BoyKeep" },

		-- Sparring
		WT_Spar = { "WT_SparStaves", "WT_SparSteel", "WT_SparBrag", "WT_SparNo" },
		WT_SparBout = { "WT_BoutStrike", "WT_BoutWait", "WT_BoutFeint", "WT_BoutYield" },
		WT_SparAfter = { "WT_AfterBow", "WT_AfterAgain", "WT_AfterTaunt" },
		WT_Rematch = { "WT_RematchYes", "WT_RematchNo" },

		-- A young guard who heard something
		WT_Noises = { "WT_NoisesLook", "WT_NoisesCat", "WT_NoisesGhost", "WT_NoisesNo" },
		WT_NoisesWhere = { "WT_LookGranary", "WT_LookWell", "WT_LookCall", "WT_LookBack" },
		WT_FoundTanuki = { "WT_TanukiShoo", "WT_TanukiFeed" },
		WT_FoundGoat = { "WT_GoatReturn", "WT_GoatLaugh" },
		WT_FoundLovers = { "WT_LoversHush", "WT_LoversScold", "WT_LoversTease" },

		-- Curfew
		WT_Curfew = { "WT_CurfewSleep", "WT_CurfewWhy", "WT_CurfewSoon", "WT_CurfewDefy" },
		WT_CurfewStory = { "WT_StoryCaught", "WT_StoryLanterns", "WT_StoryShrug" },

		-- News from the road
		WT_Road = { "WT_RoadSmoke", "WT_RoadQuiet", "WT_RoadTall", "WT_RoadNothing" },
		WT_RoadTrade = { "WT_TradeRumor", "WT_TradeWork", "WT_TradeBye" },
		WT_TallTale = { "WT_TallSorry", "WT_TallInsist", "WT_TallLaugh" },

		-- The captain's lost seal box
		WT_Lost = { "WT_LostHelp", "WT_LostWhat", "WT_LostTell", "WT_LostNo" },
		WT_LostSearch = { "WT_SearchWell", "WT_SearchTeahouse", "WT_SearchBench", "WT_SearchGiveUp" },
		WT_LostFound = { "WT_SecretKeep", "WT_SecretPrice", "WT_SecretConfess" },
		WT_SecretGift = { "WT_SecretGiftTake", "WT_SecretGiftRefuse" },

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
		WT_Captain = { "WT_CapStory", "WT_CapMagistrate", "WT_CapBox", "Back" },
		WT_Justice = { "WT_JusticeFair", "WT_JusticeRotten", "WT_JusticeCase", "Back" },
		WT_Roads = { "WT_RoadsRonin", "WT_RoadsCamps", "WT_RoadsSpar", "Back" },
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
		-- A drunk to carry home
		---------------------------------------------------------------------------------------------
		WT_DrunkHelp = {
			Label = "Grab his arm",
			Bond = 4,
			Next = "WT_DrunkCarry",
			Player = { "*takes the drunk's other arm* On three.", "I've got him. Lift." },
			Replies = {
				{ Text = "Good. Ugh. He smells like a brewery floor. Now where do we put him?", When = { Nature = AnyNature } },
				{ Text = "Heavier than he looks. Where to with him?", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "He's singing again. Kami help us. What do we do with him?", When = { Nature = { "Gossip", "Brave" } } },
				{ Text = "Thank you! He bit me earlier. Gently. But still. Where should we take him?", When = { Nature = Shy } },
			},
		},

		WT_DrunkWhy = {
			Label = "Why should I?",
			Once = "WT_DrunkWhy",
			Next = "WT_Drunk",
			Player = { "Why is this my problem?", "Why should I help?" },
			Replies = {
				{ Text = "Because he'll freeze in the ditch otherwise, and he has three children.", When = { Nature = AnyNature } },
				{ Text = "Because I wear the Shinsengumi's sash and I said so.", When = { Nature = { "Proud" } } },
				{ Text = "Because you'll get a fine story out of it! And so will I.", When = { Nature = { "Gossip" } } },
				{ Text = "Because I asked nicely. Please?", When = { Nature = Shy } },
			},
		},

		WT_DrunkDitch = {
			Label = "Leave him in the ditch",
			Once = "WT_DrunkDitch",
			Trust = -1,
			Next = "WT_Drunk",
			Player = { "Let him sleep it off in the ditch.", "The ditch looks comfortable enough." },
			Replies = {
				{ Text = "Not tonight. Frost. He'd be dead by dawn.", When = { Nature = { "Stoic", "Brave" } } },
				{ Text = "Ha. Tempting. ...No. The captain would have my head.", When = { Nature = { "Proud", "Gossip" } } },
				{ Text = "{Sir}! He's a person. A very smelly person, but...", When = { Nature = Shy } },
			},
		},

		WT_DrunkLeave = {
			Label = "Not my trouble",
			Mood = -3,
			Next = "End",
			Player = { "Not my trouble. Good night.", "Carry him yourself." },
			Replies = {
				{ Text = "Thanks for nothing, then.", When = { Nature = AnyNature } },
				{ Text = "Fine. I've carried heavier.", When = { Nature = Bold } },
				{ Text = "Oh... all right. *staggers off under the weight*", When = { Nature = Shy } },
			},
		},

		WT_DrunkHome = {
			Label = "Take him home",
			Bond = 2,
			Next = "WT_DrunkDoor",
			Player = { "Let's get him home.", "His house. Which way?" },
			Replies = {
				{ Text = "This way. ...Ah. His wife {Woman} is at the door. With a broom.", When = { Nature = AnyNature }, More = { "She's seen us. She's seen me. What do we tell her?" } },
				{ Text = "Past the well. Quietly— too late. {Woman}'s on the step. Holding the broom like a spear.", When = { Nature = { "Gossip", "Coward" } } },
			},
		},

		WT_DoorExplain = {
			Label = "Explain gently",
			Bond = 3,
			Pay = 8,
			Sets = { "WT_HelpedDrunk" },
			Next = "Chat",
			Player = { "He's had too much, but he's safe now.", "Go easy on him. He's sorry. Or will be." },
			Replies = {
				{ Text = "She thanked you and hit him once with the broom. Fair trade. Here, for your trouble.", When = { Nature = AnyNature } },
				{ Text = "She bowed to you and shouted at him. Here. A few Tetsu for your back.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "She invited you for tea. Then threw his sandals in the well. Take this, you earned it.", When = { Nature = { "Gossip", "Brave" } } },
			},
		},

		WT_DoorRun = {
			Label = "Run for it",
			Bond = 3,
			Sets = { "WT_HelpedDrunk", "WT_RanFromWife" },
			Next = "Chat",
			Player = { "*leans him against the door* Run!", "Prop him up and run!" },
			Replies = {
				{ Text = "*panting* A guard of the Shinsengumi. Fleeing a farmer's wife. Tell no one. Ever.", When = { Nature = AnyNature } },
				{ Text = "Ha! Ha! Did you see her face?! Best night of the month!", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "*wheezing* I've faced bandits. That was worse.", When = { Nature = { "Proud", "Stoic" } } },
			},
		},

		WT_DoorBlame = {
			Label = "Blame the guard",
			Trust = -1,
			Sets = { "WT_HelpedDrunk" },
			Next = "Chat",
			Player = { "*points at the guard* This one got him drunk.", "Ask the Shinsengumi where he got the sake." },
			Replies = {
				{ Text = "You told her I— she'll be at the post every morning now! You snake. ...Ha.", When = { Nature = AnyNature } },
				{ Text = "Ha! You devil. She hit ME with the broom. I'll remember that.", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "...That was not amusing. *rubs head* The broom was hard.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "W-why would you say that?! She'll tell the captain!", When = { Nature = Shy } },
			},
		},

		WT_DrunkSong = {
			Label = "What's he singing?",
			Once = "WT_DrunkSong",
			Next = "WT_DrunkCarry",
			Player = { "What's that he's singing?", "That song. What is it?" },
			Replies = {
				{
					Text = "The rice planting song. He lost his paddy to {Lender} last autumn.",
					When = { Nature = AnyNature },
					More = { "Now he plants for someone else, and drinks to forget whose it was." },
				},
				{ Text = "Planting song. Lost his land. Drinks.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_DrunkTrough = {
			Label = "Dunk him in water",
			Bond = 2,
			Sets = { "WT_HelpedDrunk" },
			Next = "Chat",
			Player = { "One dunk in the horse trough.", "Cold water. Best cure there is." },
			Replies = {
				{ Text = "*splash* He woke swinging. Then apologized. Then sang again. Progress.", When = { Nature = AnyNature } },
				{ Text = "Ha! Look at him! Sober as a monk and twice as angry!", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "Oh no, he's crying now. Is that better or worse?", When = { Nature = Shy } },
			},
		},

		WT_DrunkCell = {
			Label = "Lock him up",
			Bond = 2,
			Sets = { "WT_HelpedDrunk" },
			Next = "Chat",
			Player = { "Put him in the cell till morning.", "The cell. Let him wake up ashamed." },
			Replies = {
				{ Text = "The cell it is. Thank you, {Sir}.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "The cell? His snoring will keep the whole post awake. ...Fine.", When = { Nature = { "Gossip", "Brave" } } },
				{ Text = "I'll put a blanket on him. It's cold in there.", When = { Nature = Shy } },
			},
		},

		WT_DrunkGiftTake = {
			Label = "Accept the rice",
			Bond = 2,
			Give = { Item = "Rice", Count = 2 },
			Next = "Chat",
			Player = { "Tell him thank you.", "That's kind of him. I'll take it." },
			Replies = {
				{ Text = "I'll tell him. He'll go red to the ears. Good.", When = { Nature = AnyNature } },
				{ Text = "Take it. He insisted. Loudly. Sober, at least.", When = { Nature = { "Gossip", "Brave" } } },
			},
		},

		WT_DrunkGiftRefuse = {
			Label = "Give it to his kids",
			Bond = 4,
			Next = "Chat",
			Player = { "Give it to his children instead.", "He needs it more than I do." },
			Replies = {
				{ Text = "...You're a strange one, {Sir}. A good strange. I'll see it gets there.", When = { Nature = AnyNature } },
				{ Text = "Hm. Right. I'll take it to them myself.", When = { Nature = { "Stoic" } } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- Minding the gate while the guard chases a thief
		---------------------------------------------------------------------------------------------
		WT_ThiefGate = {
			Label = "I'll mind the gate",
			Bond = 3,
			Sets = { "WT_HeldPost" },
			Next = "WT_ThiefSaw",
			Player = { "Go. I'll mind the gate.", "I'll stand here. Go check." },
			Replies = {
				{ Text = "*hurries off, and comes back a good while later, breathless*", When = { Nature = AnyNature }, More = { "Lock's forced. Rice gone. Did anyone come past you?" } },
				{ Text = "*returns, scowling* Someone pried the bar. Did anyone pass? Think.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "*comes back pale* A whole sack gone! Did you see anyone? Anyone at all?", When = { Nature = Shy } },
			},
		},

		WT_SawChild = {
			Label = "A child, running",
			Bond = 2,
			Sets = { "WT_ThiefChild" },
			Next = "WT_ThiefMercy",
			Player = { "A child ran past with a sack. Toward the river.", "Only a child, with a sack on his back." },
			Replies = {
				{ Text = "A child... *sighs* Come on. Under the bridge, likely.", When = { Nature = AnyNature }, More = { "*there he is, hugging the sack* ...So. What do we do with him?" } },
				{ Text = "A child. Of course. Hungry ones always run to the river. Come.", When = { Nature = { "Brave", "Gossip" } }, More = { "*a boy of eight, shaking under the bridge* Well? What now?" } },
			},
		},

		WT_SawNone = {
			Label = "No one passed",
			Pay = 5,
			Next = "Chat",
			Player = { "No one came past me.", "Nobody. Not a soul." },
			Replies = {
				{ Text = "Then they went over the back fence. Thank you anyway. Here.", When = { Nature = AnyNature } },
				{ Text = "Hm. Clever thief, then. Here, for your time.", When = { Nature = { "Stoic", "Proud" } } },
			},
		},

		WT_SawRonin = {
			Label = "A ronin, I think",
			Next = "Chat",
			Player = { "A ronin in a straw hat. Headed for the pass.", "Some masterless sort. Big. Straw hat." },
			Replies = {
				{ Text = "Funny. The prints by the lock are small as a child's. Why lie, {Sir}?", When = { Nature = Doubters }, Sets = { "WT_Lied" } },
				{ Text = "A ronin! I knew it! I'll tell the captain at once. Thank you!", When = { Nature = Shy }, Sets = { "WT_FalseLead" } },
			},
		},

		WT_SawNothing = {
			Label = "I wasn't looking",
			Trust = -1,
			Next = "Chat",
			Player = { "I wasn't really looking.", "I... may have dozed." },
			Replies = {
				{ Text = "Useless. ...Honest, at least.", When = { Nature = AnyNature } },
				{ Text = "You dozed. At a gate. That's my job!", When = { Nature = { "Gossip", "Brave" } } },
			},
		},

		WT_ThiefWith = {
			Label = "I'll come with you",
			Bond = 4,
			Sets = { "WT_HeldPost", "WT_ThiefChild" },
			Next = "WT_ThiefMercy",
			Player = { "I'll come with you.", "Two pairs of eyes are better. Lead on." },
			Replies = {
				{
					Text = "Small footprints. Spilled rice leading to the bridge. ...A child.",
					When = { Nature = AnyNature },
					More = { "There. Under the bridge. A boy, hugging the sack. What do we do with him?" },
				},
				{ Text = "Footprints. Small. *follows them* ...A boy. Under the bridge. Well?", When = { Nature = { "Stoic" } } },
			},
		},

		WT_MercyLet = {
			Label = "Let him go",
			Bond = 3,
			Sets = { "WT_ThiefSpared" },
			Next = "Chat",
			Player = { "Let him go with a warning.", "He's hungry, not wicked. Let him go." },
			Replies = {
				{ Text = "...Warning given. Run, boy. *he runs* The rice goes back. Nobody else knows.", When = { Nature = { "Stoic" } } },
				{ Text = "Soft. ...But fine. This once. Don't make me regret it, child.", When = { Nature = { "Proud" } } },
				{ Text = "I was hoping you'd say that. Go on, little one. Go home.", When = { Nature = { "Brave", "Meek", "Timid" } } },
				{ Text = "Oh, good. I'd have cried, taking him in. Truly.", When = { Nature = { "Coward", "Gossip" } } },
			},
		},

		WT_MercyPay = {
			Label = "I'll pay for it",
			Spend = 10,
			Bond = 6,
			Sets = { "WT_ThiefSpared" },
			Next = "Chat",
			Player = { "I'll pay {Neighbor} for the rice. He keeps it.", "Here. For the rice. Let the boy eat." },
			Replies = {
				{ Text = "You'd pay for a stranger's child? ...The Shinsengumi won't forget that, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "...*long look* Few would. I'll tell {Neighbor} it was paid for.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "Oh, {Sir}... *wipes eyes* It's the dust. It's very dusty here.", When = { Nature = Shy } },
			},
		},

		WT_MercyLaw = {
			Label = "Take him in",
			Sets = { "WT_ThiefTaken" },
			Next = "Chat",
			Player = { "The law is the law. Take him in.", "Theft is theft. Take him to the magistrate." },
			Replies = {
				{ Text = "The law is the law. Come, boy.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "I'll take him. But I'll speak for him before {Magistrate}.", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "...Yes. I suppose. He's so small, though.", When = { Nature = Shy } },
			},
		},

		WT_ThiefWhy = {
			Label = "Why me?",
			Once = "WT_ThiefWhy",
			Next = "WT_Thief",
			Player = { "Why not ask another guard?", "Where's the rest of the Shinsengumi?" },
			Replies = {
				{ Text = "The other guard's asleep on the bench. Has been since noon.", When = { Nature = AnyNature } },
				{ Text = "The captain took them all to bow to the magistrate. I'm the whole watch today.", When = { Nature = { "Gossip", "Proud" } } },
				{ Text = "Because you're here and they're not. Well?", When = { Nature = { "Stoic", "Brave" } } },
			},
		},

		WT_ThiefNo = {
			Label = "Find someone else",
			Mood = -2,
			Next = "End",
			Player = { "Find someone else.", "I've my own business." },
			Replies = {
				{ Text = "Then step aside. A thief won't wait on your business.", When = { Nature = AnyNature } },
				{ Text = "Oh... right. Sorry. *runs off, spear wobbling*", When = { Nature = Shy } },
			},
		},

		WT_BoyTake = {
			Label = "Take the firewood",
			Bond = 2,
			Give = { Item = "WoodLog", Count = 2 },
			Next = "Chat",
			Player = { "Tell him thank you.", "I'll take it. Tell him he did well." },
			Replies = {
				{ Text = "I'll tell him. He'll puff up like a sparrow.", When = { Nature = AnyNature } },
				{ Text = "Mm. He'll be glad.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_BoyKeep = {
			Label = "He should keep it",
			Bond = 3,
			Next = "Chat",
			Player = { "His family needs it more. Give it back.", "Let him keep it for his mother." },
			Replies = {
				{ Text = "...I'll give it back. He'll argue. He's stubborn. Like you.", When = { Nature = AnyNature } },
				{ Text = "Ha! You two deserve each other. Fine.", When = { Nature = { "Brave", "Gossip" } } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- Sparring
		---------------------------------------------------------------------------------------------
		WT_SparStaves = {
			Label = "Staves, then",
			Bond = 2,
			Sets = { "WT_Sparred", "WT_SparRest@600" },
			-- Only the last bout is remembered.
			Clears = { "WT_SparWon", "WT_SparLost" },
			Next = "WT_SparBout",
			Player = { "Staves, then. First clean touch wins.", "Fetch the staves." },
			Replies = {
				{ Text = "Ha! Behind the post. *tosses you a staff* Ready? Here I come!", When = { Nature = { "Brave" } } },
				{ Text = "Behind the post. Try not to embarrass yourself. *settles into stance*", When = { Nature = { "Proud" } } },
				{ Text = "Staves. *takes stance* Begin.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh, this'll be talked about for weeks! *hands you a staff* Ready?", When = { Nature = { "Gossip" } } },
				{ Text = "J-just staves. Right. Gently, please? *grips staff very tightly*", When = { Nature = Shy } },
			},
		},

		WT_SparSteel = {
			Label = "Real steel",
			Mood = -1,
			Next = "WT_Spar",
			Player = { "If we fight, we fight with steel.", "Staves are for children. Steel." },
			Replies = {
				{ Text = "...So be it. Draw when you're ready. I won't hold back.", When = { Nature = { "Proud" } }, Then = "Dare", Next = "End", Sets = { "WT_SteelDare" } },
				{ Text = "Steel? Ha! Draw, then, and don't you dare go easy.", When = { Nature = { "Brave" } }, Then = "Dare", Next = "End", Sets = { "WT_SteelDare" } },
				{ Text = "Steel means one of us bleeds. Staves or nothing.", When = { Nature = { "Stoic", "Gossip" } } },
				{ Text = "S-steel?! No. No no. Staves. Or nothing. Preferably nothing.", When = { Nature = Shy } },
			},
		},

		WT_SparBrag = {
			Label = "I've beaten better",
			Trust = -1,
			Next = "WT_Spar",
			Player = { "I've beaten better than you.", "You wouldn't last three breaths." },
			Replies = {
				{ Text = "Words. Pick up a staff and show me.", When = { Nature = Bold }, Next = "WT_SparBout", Sets = { "WT_Sparred", "WT_SparRest@600" } },
				{ Text = "Then you've nothing to prove to me.", When = { Nature = { "Stoic" } }, Next = "Chat" },
				{ Text = "Oh, a boaster! Prove it, then. Staff or steel?", When = { Nature = { "Gossip" } } },
				{ Text = "I... believe you. Completely. No need to show me.", When = { Nature = Shy }, Next = "Chat" },
			},
		},

		WT_SparNo = {
			Label = "Not today",
			Next = "Chat",
			Player = { "Not today.", "I'd rather not." },
			Replies = {
				{ Text = "As I thought. All scabbard.", When = { Nature = { "Proud" } } },
				{ Text = "Another day, then. I'll hold you to it.", When = { Nature = { "Brave" } } },
				{ Text = "Mm.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh, thank the kami.", When = { Nature = Shy } },
				{ Text = "Shame! I'd already decided who to tell.", When = { Nature = { "Gossip" } } },
			},
		},

		WT_BoutStrike = {
			Label = "Strike first",
			Next = "WT_SparAfter",
			Player = { "*lunges in with an overhead strike*", "*attacks before the guard is set*" },
			Replies = {
				{ Text = "*blocks and raps your knuckles* Too eager. A bull, not a swordsman.", When = { Nature = { "Proud" } }, Sets = { "WT_SparLost" } },
				{ Text = "*your staff cracks the guard's ribs* ...Oof. Lucky. Very lucky.", When = { Nature = { "Proud" } }, Sets = { "WT_SparWon" } },
				{ Text = "*meets you head on, staves crack, and the guard's catches your shoulder* Ha!", When = { Nature = { "Brave" } }, Sets = { "WT_SparLost" } },
				{ Text = "*you slip inside the guard's rush and tap the throat* ...Well struck!", When = { Nature = { "Brave" } }, Sets = { "WT_SparWon" } },
				{ Text = "*a clean touch to the shoulder before the guard can move* ...Hm.", When = { Nature = { "Stoic", "Gossip" } }, Sets = { "WT_SparWon" } },
				{ Text = "*sidestep, a tap behind the knee, and you're in the dirt*", When = { Nature = { "Stoic" } }, Sets = { "WT_SparLost" } },
				{ Text = "*the guard yelps and drops the staff before you even touch* I-I yield!", When = { Nature = Shy }, Sets = { "WT_SparWon" } },
			},
		},

		WT_BoutWait = {
			Label = "Wait for an opening",
			Next = "WT_SparAfter",
			Player = { "*holds guard and waits*", "*circles slowly, watching the guard's feet*" },
			Replies = {
				{ Text = "*the guard swings big, overreaches, and you tap the ribs* ...That was a test.", When = { Nature = { "Proud" } }, Sets = { "WT_SparWon" } },
				{ Text = "*the guard's grand opening leaves the wrist bare; you take it* Hmph!", When = { Nature = { "Proud" } }, Sets = { "WT_SparWon" } },
				{ Text = "*the guard never stops coming, and a blow slips through* Waiting? I don't wait!", When = { Nature = { "Brave" } }, Sets = { "WT_SparLost" } },
				{ Text = "*you catch the guard's third rush on the wrist* Ha! Patient one, are you?", When = { Nature = { "Brave" } }, Sets = { "WT_SparWon" } },
				{ Text = "*you both wait. And wait. Then the guard's staff is at your chest.*", When = { Nature = { "Stoic" } }, Sets = { "WT_SparLost" } },
				{ Text = "*the guard talks the whole time; mid-sentence, you strike* That's cheating!", When = { Nature = { "Gossip" } }, Sets = { "WT_SparWon" } },
				{ Text = "*the guard flails, eyes shut, and somehow cracks your shin* Oh! Sorry! Sorry!", When = { Nature = Shy }, Sets = { "WT_SparLost" } },
			},
		},

		WT_BoutFeint = {
			Label = "Feint high, cut low",
			Next = "WT_SparAfter",
			Player = { "*feints at the head, sweeps low*", "*a false strike high, then the legs*" },
			Replies = {
				{ Text = "*the guard ignores the feint and raps your head* I've known that trick since I was twelve.", When = { Nature = { "Proud" } }, Sets = { "WT_SparLost" } },
				{ Text = "*the guard bites on the feint and goes down hard* ...The ground was uneven.", When = { Nature = { "Proud" } }, Sets = { "WT_SparWon" } },
				{ Text = "*the guard leaps at the feint and your staff sweeps the legs* Ha! Again!", When = { Nature = { "Brave" } }, Sets = { "WT_SparWon" } },
				{ Text = "*the guard doesn't flinch; your sweep meets a planted staff* Hm. Again.", When = { Nature = { "Stoic" } }, Sets = { "WT_SparLost" } },
				{ Text = "*a yelp, a thud, a guard in the dirt* Ow! You tricked me!", When = { Nature = { "Gossip", "Coward", "Timid", "Meek" } }, Sets = { "WT_SparWon" } },
			},
		},

		WT_BoutYield = {
			Label = "Yield",
			Trust = 1,
			Next = "Chat",
			Player = { "I yield. You're the better fighter.", "*lowers the staff* Enough. I yield." },
			Replies = {
				{ Text = "Yielding before a blow lands? ...Wise, or soft. I'll decide later.", When = { Nature = Bold }, Sets = { "WT_SparLost" } },
				{ Text = "Mm. Another day.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh, thank goodness. I was about to yield too.", When = { Nature = Shy } },
				{ Text = "Yield?! Before anything happened? Now what will I tell people?", When = { Nature = { "Gossip" } } },
			},
		},

		WT_AfterBow = {
			Label = "Bow: good bout",
			Bond = 4,
			Next = "Chat",
			Player = { "*bows* A good bout.", "Thank you for the lesson." },
			Replies = {
				{ Text = "...You won. Say it quietly, at least.", When = { Flag = "WT_SparWon", Nature = { "Proud" } } },
				{ Text = "Ha! Well fought! Drinks are on me at the next festival.", When = { Flag = "WT_SparWon", Nature = { "Brave", "Gossip" } } },
				{ Text = "*bows back* You fight well.", When = { Flag = "WT_SparWon", Nature = { "Stoic" } } },
				{ Text = "You won. I-I'm still alive. Today is a good day.", When = { Flag = "WT_SparWon", Nature = Shy } },
				{ Text = "Don't sulk. You lasted longer than most.", When = { Flag = "WT_SparLost", Nature = { "Proud" } } },
				{ Text = "Good bout! Keep your guard up next time and you'll have me.", When = { Flag = "WT_SparLost", Nature = { "Brave", "Gossip" } } },
				{ Text = "*bows* Guard low. Fix it.", When = { Flag = "WT_SparLost", Nature = { "Stoic" } } },
				{ Text = "I... won? I won! Oh, I'm sorry. Thank you!", When = { Flag = "WT_SparLost", Nature = Shy } },
			},
		},

		WT_AfterAgain = {
			Label = "Again!",
			Once = "WT_SparAgain",
			Clears = { "WT_SparWon", "WT_SparLost" },
			Next = "WT_SparBout",
			Player = { "Again!", "One more. Guard up." },
			Replies = {
				{ Text = "Ha! Guard up!", When = { Nature = AnyNature } },
				{ Text = "Again? ...Oh, all right. *raises staff, trembling*", When = { Nature = Shy } },
			},
		},

		WT_AfterTaunt = {
			Label = "Is that all?",
			Trust = -2,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Is that all the Shinsengumi has?", "I've fought scarecrows with more fight." },
			Replies = {
				{ Text = "Enjoy it. It won't happen twice.", When = { Flag = "WT_SparWon", Nature = AnyNature } },
				{ Text = "Says the one picking dirt out of their teeth.", When = { Flag = "WT_SparLost", Nature = AnyNature } },
				{ Text = "Gracious in victory, I see. The village will hear of it.", When = { Flag = "WT_SparWon", Nature = { "Gossip" } } },
				"Hmph. Mind your mouth, swordsman.",
			},
		},

		WT_RematchYes = {
			Label = "A rematch, then",
			Bond = 2,
			Clears = { "WT_SparWon", "WT_SparLost" },
			Sets = { "WT_SparRest@600" },
			Next = "WT_SparBout",
			Player = { "A rematch, then.", "Get the staves." },
			Replies = {
				{ Text = "Ha! I've been waiting for this. Guard up!", When = { Nature = AnyNature } },
				{ Text = "Staves. *stance* Begin.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_RematchNo = {
			Label = "Another time",
			Next = "Chat",
			Player = { "Another time.", "Not today." },
			Replies = {
				{ Text = "Running from me? I'll take that as a win.", When = { Flag = "WT_SparLost", Nature = AnyNature } },
				{ Text = "Afraid I've learned your tricks? Wise.", When = { Flag = "WT_SparWon", Nature = AnyNature } },
				{ Text = "Another time, then.", When = { Nature = AnyNature } },
			},
		},

		---------------------------------------------------------------------------------------------
		-- A young guard who heard something
		---------------------------------------------------------------------------------------------
		WT_NoisesLook = {
			Label = "I'll look with you",
			Bond = 3,
			Next = "WT_NoisesWhere",
			Player = { "I'll look with you.", "Show me. I'll go first." },
			Replies = {
				{ Text = "Y-you go first. I'll guard the rear. Closely. Very closely. Where first?", When = { Nature = { "Coward" } } },
				{ Text = "Thank you... it came from over there. Or there. Where should we look?", When = { Nature = AnyNature } },
			},
		},

		WT_NoisesCat = {
			Label = "Probably a cat",
			Once = "WT_NoisesCat",
			Mood = 3,
			Next = "WT_Noises",
			Player = { "Probably a cat.", "Just a stray, I'd wager." },
			Replies = {
				{ Text = "A cat. Yes. A very large cat. With... dragging feet.", When = { Nature = { "Coward" } } },
				{ Text = "You think so? ...You're probably right. Probably.", When = { Nature = AnyNature } },
			},
		},

		WT_NoisesGhost = {
			Label = "A ghost, surely",
			Once = "WT_NoisesGhost",
			Mood = -4,
			Next = "WT_Noises",
			Player = { "A ghost, surely. Hungry for a guard.", "Sounds like a yurei to me." },
			Replies = {
				{ Text = "Don't SAY that! They hear you when you say it!", When = { Nature = { "Coward" } } },
				{ Text = "P-please don't joke. Not tonight.", When = { Nature = AnyNature } },
			},
		},

		WT_NoisesNo = {
			Label = "Not my concern",
			Mood = -2,
			Next = "End",
			Player = { "Not my concern.", "Ask another guard." },
			Replies = {
				{ Text = "Right. Of course. I'll just... stand here. Alone. In the dark.", When = { Nature = AnyNature } },
			},
		},

		WT_LookGranary = {
			Label = "Behind the granary",
			Sets = { "WT_NoisesHelped" },
			Next = "WT_NoisesWhere",
			Player = { "*creeps around the granary*", "Behind the granary. Quietly." },
			Replies = {
				{ Text = "*a fat tanuki sits in a torn millet sack, chewing, unbothered*", Next = "WT_FoundTanuki" },
				{ Text = "*a goat stares back, wearing half a straw raincoat* ...That's {Neighbor}'s goat.", Next = "WT_FoundGoat" },
				{ Text = "*two shadows spring apart* ...That's {Neighbor}. And that's NOT {Neighbor.His} betrothed.", Next = "WT_FoundLovers" },
			},
		},

		WT_LookWell = {
			Label = "By the old well",
			Sets = { "WT_NoisesHelped" },
			Next = "WT_NoisesWhere",
			Player = { "The old well.", "*walks toward the old well*" },
			Replies = {
				{ Text = "*wet pawprints lead from the well to a tanuki licking a fish*", Next = "WT_FoundTanuki" },
				{ Text = "*whispering by the well... two figures* {Neighbor}?! With— oh my.", Next = "WT_FoundLovers" },
				{ Text = "*something white rises over the rim... it's a goat, standing on the bucket*", Next = "WT_FoundGoat" },
			},
		},

		WT_LookCall = {
			Label = "Call out first",
			Sets = { "WT_NoisesHelped" },
			Next = "WT_NoisesWhere",
			Player = { "Who's there? Show yourself!", "*calls out* Come out, whoever you are!" },
			Replies = {
				{ Text = "*silence. Then a tanuki waddles out, offended at the noise*", Next = "WT_FoundTanuki" },
				{ Text = "*a frantic 'baa!' and a goat bolts past the guard's legs*", Next = "WT_FoundGoat" },
				{ Text = "*a squeak, and {Neighbor} steps out, hair a mess, someone hiding behind*", Next = "WT_FoundLovers" },
			},
		},

		WT_LookBack = {
			Label = "Let's go back",
			Next = "End",
			Player = { "It's gone quiet. Let's go back.", "Whatever it was, it's gone." },
			Replies = {
				{ Text = "Gone. Yes. Good. Gone is good. Thank you for... coming, {Sir}.", When = { Nature = AnyNature } },
			},
		},

		WT_TanukiShoo = {
			Label = "Shoo it off",
			Bond = 2,
			Next = "Chat",
			Player = { "*claps* Off with you!", "Go on, shoo!" },
			Replies = {
				{ Text = "*it waddles off with the sack* ...They can shapeshift, you know. That might have been the captain.", When = { Nature = AnyNature } },
				{ Text = "A tanuki. I was frightened of a tanuki. Please tell no one.", When = { Nature = { "Coward" } } },
			},
		},

		WT_TanukiFeed = {
			Label = "Let it eat",
			Bond = 3,
			Next = "Chat",
			Player = { "Let it eat. It's hungry too.", "Leave it. It's done no harm." },
			Replies = {
				{ Text = "Feed a tanuki and it brings luck. Or it steals your sandals. We'll see which.", When = { Nature = AnyNature } },
				{ Text = "Hello, little one. Sorry I nearly speared you. *giggles nervously*", When = { Nature = { "Timid" } } },
			},
		},

		WT_GoatReturn = {
			Label = "Take it back home",
			Bond = 3,
			Next = "Chat",
			Player = { "Let's take it back to {Neighbor}.", "*takes the goat by the rope* Home with you." },
			Replies = {
				{ Text = "{Neighbor} will be glad. That goat's eaten two fences and a sandal this month.", When = { Nature = AnyNature } },
				{ Text = "You're good with goats. I'm not. It bit me last spring. Thank you.", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		WT_GoatLaugh = {
			Label = "Laugh at the goat",
			Trust = 1,
			Next = "Chat",
			Player = { "*laughs* Your ghost has horns.", "Fearsome beast. Shall I draw my sword?" },
			Replies = {
				{ Text = "Laugh. Go on. ...All right, it is funny. *laughs too*", When = { Nature = AnyNature } },
				{ Text = "D-don't tell anyone! Please! They already call me Rabbit at the post.", When = { Nature = { "Coward" } } },
			},
		},

		WT_LoversHush = {
			Label = "Say nothing of it",
			Bond = 4,
			Sets = { "WT_LoversSecret" },
			Next = "Chat",
			Player = { "We saw nothing. Did we?", "Leave them be. It's their business." },
			Replies = {
				{ Text = "Nothing. A tanuki. Big one. *walks you away quickly* Thank you, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Y-yes. Nothing. My heart, though... I thought they were ghosts!", When = { Nature = { "Coward" } } },
			},
		},

		WT_LoversScold = {
			Label = "Scold them",
			Mood = -1,
			Next = "Chat",
			Player = { "Curfew's rung! Home, both of you.", "Shameful. Go home." },
			Replies = {
				{ Text = "*they flee* ...Was that necessary? They were only holding hands. Mostly.", When = { Nature = AnyNature } },
				{ Text = "*they bolt* Oh dear. Everyone will know by morning. Not from me!", When = { Nature = { "Timid" } } },
			},
		},

		WT_LoversTease = {
			Label = "Tease them",
			Trust = 1,
			Sets = { "WT_LoversSecret" },
			Next = "Chat",
			Player = { "Mind the tanuki. They gossip.", "*grins* Lovely night for a ghost hunt." },
			Replies = {
				{ Text = "*they go red as lanterns and scatter* Ha... you're wicked, {Sir}.", When = { Nature = AnyNature } },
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
		-- The captain's lost seal box
		---------------------------------------------------------------------------------------------
		WT_LostHelp = {
			Label = "I'll help you look",
			Bond = 2,
			Next = "WT_LostSearch",
			Player = { "I'll help you look.", "Calm down. Where did you last have it?" },
			Replies = {
				{ Text = "Thank the kami. I was at the well, then the teahouse, then the bench. Where first?", When = { Nature = AnyNature } },
				{ Text = "Well. Teahouse. Bench. Somewhere. Pick.", When = { Nature = { "Stoic" } } },
			},
		},

		WT_LostWhat = {
			Label = "What's in it?",
			Once = "WT_LostWhat",
			Next = "WT_Lost",
			Player = { "What's in it?", "Why does it matter so much?" },
			Replies = {
				{ Text = "The captain's seal. Without it, no passes get stamped. And I get flogged.", When = { Nature = AnyNature } },
				{ Text = "The seal of the Shinsengumi! If a bandit finds it, he can stamp his own passes!", When = { Nature = { "Coward", "Gossip" } } },
			},
		},

		WT_LostTell = {
			Label = "Tell your captain",
			Once = "WT_LostTell",
			Next = "WT_Lost",
			Player = { "Just tell your captain.", "Confess and be done with it." },
			Replies = {
				{ Text = "Are you mad? He'd have me scrubbing the cells till New Year!", When = { Nature = AnyNature } },
				{ Text = "Confess? I'd rather fall on my spear. ...Help me look. Please.", When = { Nature = { "Proud" } } },
			},
		},

		WT_LostNo = {
			Label = "Not my problem",
			Mood = -2,
			Next = "End",
			Player = { "Not my problem.", "Good luck with that." },
			Replies = {
				{ Text = "...Thanks. Very helpful.", When = { Nature = AnyNature } },
				{ Text = "Oh... right. Of course. *keeps searching, near tears*", When = { Nature = Shy } },
			},
		},

		WT_SearchWell = {
			Label = "By the well",
			Next = "WT_LostFound",
			Player = { "Let's check the well.", "The well first." },
			Replies = {
				{ Text = "There! On the rope hook. I set it down to drink. Oh, thank the kami.", When = { Nature = AnyNature }, More = { "Please... say nothing to the captain. I'll owe you." } },
				{ Text = "*fishes it out of the bucket* Wet. But whole. Please don't tell the captain.", When = { Nature = { "Gossip", "Coward" } } },
			},
		},

		WT_SearchTeahouse = {
			Label = "At the teahouse",
			Next = "WT_LostFound",
			Player = { "The teahouse.", "Let's ask at the teahouse." },
			Replies = {
				{ Text = "{Okami} had it. Said she'd keep it till I paid my tab. ...I'll pay. Somehow.", When = { Nature = AnyNature }, More = { "Please. Don't breathe a word of this to the captain." } },
				{ Text = "Under my cushion. Where I sat. For an hour. Please don't tell anyone.", When = { Nature = { "Proud", "Stoic" } } },
			},
		},

		WT_SearchBench = {
			Label = "Under the bench",
			Next = "WT_LostFound",
			Player = { "Under the bench at the post.", "Check under the bench." },
			Replies = {
				{ Text = "Under the bench. Under. The bench. Where I sat. All morning.", When = { Nature = AnyNature }, More = { "...You'll keep this between us? The captain can't know." } },
				{ Text = "...There. Oh. I'm a fool. Promise you won't tell the captain?", When = { Nature = Shy } },
			},
		},

		WT_SearchGiveUp = {
			Label = "We'll never find it",
			Mood = -2,
			Next = "End",
			Player = { "It's gone. I'm sorry.", "We won't find it." },
			Replies = {
				{ Text = "Then leave me to my doom. Tell my mother I was brave.", When = { Nature = AnyNature } },
			},
		},

		WT_SecretKeep = {
			Label = "Your secret's safe",
			Bond = 10,
			Sets = { "WT_KeptSecret" },
			Next = "Chat",
			Player = { "Your secret's safe with me.", "What box? I saw no box." },
			Replies = {
				{ Text = "...I owe you, {Sir}. I don't forget debts.", When = { Nature = { "Stoic", "Proud" } } },
				{ Text = "You're a true friend of the Shinsengumi. I'll make it up to you. Somehow!", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "Oh, thank you, thank you. I'll never forget this.", When = { Nature = Shy } },
			},
		},

		WT_SecretPrice = {
			Label = "Silence costs coin",
			Bond = -12,
			Pay = 15,
			Sets = { "WT_Blackmail" },
			Next = "End",
			Player = { "Silence has a price.", "I could forget... for a few coins." },
			Replies = {
				{ Text = "...Take it. And know I'll remember your face.", When = { Nature = { "Proud", "Stoic", "Brave" } } },
				{ Text = "H-here. It's all I have. Please, just... go.", When = { Nature = Shy } },
				{ Text = "A snake with a sword. Fine. Take it. Everyone will hear what you are.", When = { Nature = { "Gossip" } } },
			},
		},

		WT_SecretConfess = {
			Label = "Confess it yourself",
			Bond = 2,
			Sets = { "WT_UrgedConfess" },
			Next = "Chat",
			Player = { "Tell him yourself. Better from you.", "Own it. He'll respect that more." },
			Replies = {
				{ Text = "Confess? ...You sound like my mother. ...She was usually right.", When = { Nature = { "Proud", "Gossip" } } },
				{ Text = "...Right. I will.", When = { Nature = { "Stoic" } } },
				{ Text = "You're right. Better from me than from rumor. I'll tell him tonight.", When = { Nature = { "Brave" } } },
				{ Text = "M-myself? Oh... you're right. I'll try. If my legs work.", When = { Nature = Shy } },
			},
		},

		WT_SecretGiftTake = {
			Label = "Accept the bandages",
			Give = { Item = "Bandage", Count = 2 },
			Next = "Chat",
			Player = { "Thank you. I'll put them to use.", "Kind of you." },
			Replies = {
				{ Text = "From the Shinsengumi's own stores. The captain won't miss them. He never misses anything... except boxes.", When = { Nature = AnyNature } },
			},
		},

		WT_SecretGiftRefuse = {
			Label = "Keep them",
			Bond = 3,
			Next = "Chat",
			Player = { "Keep them. You owe me nothing.", "Friends don't keep accounts." },
			Replies = {
				{ Text = "Friends. ...Yes. All right. But I'll find some way to repay you.", When = { Nature = AnyNature } },
				{ Text = "*bows deeply* Then I owe you twice.", When = { Nature = { "Stoic", "Proud" } } },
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
				{ Text = "Ask me anything, {Sir}. Someone who keeps a secret gets straight answers.", When = { Flag = "WT_KeptSecret", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "*coldly* Come to squeeze me for more coin? ...Ask your questions.", When = { Flag = "WT_Blackmail", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "I told the captain about the box. A week scrubbing cells. ...You were right.", When = { Flag = "WT_UrgedConfess", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Still sore where your staff caught me. Ask, before I demand a rematch.", When = { Flag = "WT_SparWon", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Ha! My sparring partner. Your guard's still low, you know. What is it?", When = { Flag = "WT_SparLost", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "{Someone} hasn't touched sake since the night we carried him. Seven days. A record.", When = { Flag = "WT_HelpedDrunk", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "That boy from the storehouse sweeps the post now, for a bowl of rice. Your doing.", When = { Flag = "WT_ThiefSpared", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "{Magistrate} gave that boy ten strokes. He's healing. ...What do you want?", When = { Flag = "WT_ThiefTaken", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "I chased your straw-hat ronin for three days. Never found him. Odd, that.", When = { Flag = "WT_FalseLead", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "I carry two lanterns at night now. One for the dark, one for courage.", When = { Flag = "WT_NoisesHelped", NoFlag = "WT_Recalled" }, Sets = Recalled },
				{ Text = "Those two from that night are to marry after harvest. We saw nothing, eh?", When = { Flag = "WT_LoversSecret", NoFlag = "WT_Recalled" }, Sets = Recalled },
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
				{ Text = "Strict. Blind too, luckily for me. ...Thanks to you.", When = { Flag = "WT_KeptSecret" } },
				{ Text = "You want to know so you can sell him my secret?", When = { Flag = "WT_Blackmail" } },
				{ Text = "Strict but fair. Made me scrub the cells, then bought me a cup after.", When = { Flag = "WT_UrgedConfess" } },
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

		WT_CapBox = {
			Label = "About that box...",
			Show = { Flag = "WT_Blackmail" },
			Spend = 15,
			Bond = 10,
			Sets = { "WT_KeptSecret" },
			Clears = { "WT_Blackmail" },
			Next = "WT_Captain",
			Player = { "Take your coin back. I shouldn't have asked for it.", "*returns the coins* That was low of me. I'm sorry." },
			Replies = {
				{ Text = "...You came back to return it. Huh. Maybe I misjudged you.", When = { Nature = { "Proud", "Stoic", "Brave" } } },
				{ Text = "Oh! Oh, thank you. I had to skip meals for that.", When = { Nature = Shy } },
				{ Text = "Well! THAT I'll tell everyone. The good version.", When = { Nature = { "Gossip" } } },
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

		WT_RoadsSpar = {
			Label = "Care to spar?",
			Show = { NoFlag = "WT_SparRest" },
			Clears = { "WT_SparWon", "WT_SparLost" },
			Next = "WT_Roads",
			Player = { "Care to cross staves with me?", "Want to spar a round?" },
			Replies = {
				{ Text = "Ha! Behind the post. First clean touch wins.", When = { Nature = Bold }, Next = "WT_SparBout", Sets = { "WT_Sparred", "WT_SparRest@600" } },
				{ Text = "One bout. *takes stance*", When = { Nature = { "Stoic" } }, Next = "WT_SparBout", Sets = { "WT_Sparred", "WT_SparRest@600" } },
				{ Text = "Oh, why not! Everyone at the teahouse will want to know who won.", When = { Nature = { "Gossip" } }, Next = "WT_SparBout", Sets = { "WT_Sparred", "WT_SparRest@600" } },
				{ Text = "M-me? No. No, thank you. I bruise like a peach.", When = { Nature = Shy } },
			},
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

		-- A drunk to carry home
		{
			Id = "WT_Drunk",
			When = GuardWhen({ Standing = Civil, Time = Late }),
			Node = "WT_Drunk",
			Lines = {
				{ Text = "You. Take his other arm.", When = { Nature = { "Stoic" } } },
				{ Text = "You. Make yourself useful and hold this sot up. A guard shouldn't carry drunks alone.", When = { Nature = { "Proud" } } },
				{ Text = "Help me with {Someone}, would you? Third time this month! His wife will skin him.", When = { Nature = { "Gossip" } } },
				{ Text = "Please, {Sir}, help? He keeps swinging at me and he's bigger than he looks.", When = { Nature = { "Coward" } } },
				{ Text = "Um, {Sir}? Could you... he's very heavy, and he won't stop singing...", When = { Nature = { "Timid" } } },
				{ Text = "I hate to ask a stranger, {Sir}, but I can't hold {Someone} up alone.", When = { Nature = { "Meek" } } },
				{ Text = "Ha! Grab his arm, friend, before {Someone} tries to fight the well again.", When = { Nature = { "Brave" } } },
			},
		},

		{
			Id = "WT_DrunkSober",
			When = GuardWhen({ Flag = "WT_HelpedDrunk" }),
			Node = "WT_DrunkGift",
			Lines = {
				{
					Text = "{Sir}! {Someone}, that drunk we hauled home? He came by sober. Ashamed.",
					When = { Flag = "WT_RanFromWife" },
					More = { "His wife sent rice for you. And a message for me that I won't repeat." },
				},
				{
					Text = "That drunk we carried, {Someone}? He came by this morning, sober and red-faced.",
					More = { "He left this rice for you. Wouldn't leave till I promised to give it." },
				},
			},
		},

		-- Minding the gate
		{
			Id = "WT_Thief",
			When = GuardWhen({ Standing = Civil, Time = { "Morning", "Day", "Evening" } }),
			Node = "WT_Thief",
			Lines = {
				{ Text = "You'll do. Watch this gate while I check {Neighbor}'s storehouse. Touch nothing.", When = { Nature = { "Proud" } } },
				{ Text = "Watch the gate. Back soon. Thief at {Neighbor}'s.", When = { Nature = { "Stoic" } } },
				{ Text = "Mind the gate a moment? {Neighbor} says someone's at the storehouse again. I have suspicions!", When = { Nature = { "Gossip" } } },
				{ Text = "{Sir}, could you stand here? Someone's been at {Neighbor}'s storehouse. I-I must look.", When = { Nature = { "Coward" } } },
				{ Text = "Um... {Sir}? Would you watch the gate? Just a moment? There's a thief at {Neighbor}'s...", When = { Nature = { "Timid" } } },
				{ Text = "Forgive me, {Sir}. Could you mind the gate? {Neighbor}'s storehouse lock is broken.", When = { Nature = { "Meek" } } },
				{ Text = "You! Stand here and shout if anyone runs. Someone's robbing {Neighbor}!", When = { Nature = { "Brave" } } },
			},
		},

		{
			Id = "WT_ThiefBoy",
			When = GuardWhen({ Flag = "WT_ThiefSpared" }),
			Node = "WT_ThiefBoy",
			Lines = {
				{
					Text = "{Sir}! That boy from under the bridge brought firewood to the post this morning.",
					More = { "Said it was 'for the sword person.' I'm guessing that's you." },
				},
			},
		},

		-- Sparring
		{
			Id = "WT_Boast",
			When = GuardWhen({ Standing = Civil, Nature = Bold }),
			Node = "WT_Spar",
			Lines = {
				{ Text = "That sword's for show, I'd wager. Fine scabbard. Soft hands.", When = { Nature = { "Proud" } } },
				{ Text = "You walk like you know a blade. Most who walk like that don't. Care to prove it?", When = { Nature = { "Proud" } } },
				{ Text = "You've the look of a fighter. Care to trade a few blows? Staves, nothing fatal.", When = { Nature = { "Brave" } } },
				{ Text = "My arms are stiff from standing all day. You look like you could loosen them. A bout?", When = { Nature = { "Brave" } } },
			},
		},

		{
			Id = "WT_SparWon",
			When = GuardWhen({ Flag = "WT_SparWon", NoFlag = "WT_SparRest" }),
			Node = "WT_Rematch",
			Lines = {
				{ Text = "You. I've been practicing since you put me in the dirt. Rematch?", When = { Nature = Bold } },
				{ Text = "I dreamed about your staff. Not fondly. Rematch?", When = { Nature = AnyNature } },
			},
		},

		{
			Id = "WT_SparLost",
			When = GuardWhen({ Flag = "WT_SparLost", NoFlag = "WT_SparRest" }),
			Node = "WT_Rematch",
			Lines = {
				{ Text = "Back for another lesson? Your guard was low last time. Want to fix it?", When = { Nature = Bold } },
				{ Text = "Ha, my old sparring partner. Feeling luckier today?", When = { Nature = AnyNature } },
			},
		},

		-- A young guard who heard something
		{
			Id = "WT_Noises",
			When = GuardWhen({ Standing = Civil, Nature = { "Coward", "Timid" }, Time = Late }),
			Node = "WT_Noises",
			Lines = {
				{ Text = "{Sir}! Did you hear that? Behind the granary. Something... dragging.", When = { Nature = { "Coward" } } },
				{ Text = "There's a noise by the old well. I'm not afraid. I just... want a witness.", When = { Nature = { "Coward" } } },
				{ Text = "Um... {Sir}? Something's moving behind the granary. Would you... maybe...", When = { Nature = { "Timid" } } },
				{ Text = "I heard scratching. Twice. The captain says I imagine things...", When = { Nature = { "Timid" } } },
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

		-- The captain's lost seal box
		{
			Id = "WT_Lost",
			When = GuardWhen({ Standing = Civil, Time = Daytime }),
			Node = "WT_Lost",
			Lines = {
				{ Text = "Oh no, oh no... {Sir}, a black lacquer box, crane on the lid? If the captain finds out...", When = { Nature = { "Coward" } } },
				{ Text = "You. You haven't seen a lacquered box? Black. Crane. Not lost. Misplaced.", When = { Nature = { "Proud" } } },
				{ Text = "Black lacquer box. Crane on it. Seen it?", When = { Nature = { "Stoic" } } },
				{ Text = "Don't tell a soul, but I've lost the captain's seal box. Black, crane on the lid. Seen it?", When = { Nature = { "Gossip" } } },
				{ Text = "I'd rather face ten bandits than the captain right now. Seen a black lacquer box?", When = { Nature = { "Brave" } } },
				{ Text = "Um... {Sir}... have you seen a little black box? With a crane? It's... important.", When = { Nature = { "Timid", "Meek" } } },
			},
		},

		{
			Id = "WT_SecretThanks",
			When = GuardWhen({ Flag = "WT_KeptSecret" }),
			Node = "WT_SecretGift",
			Lines = {
				{
					Text = "{Sir}. The captain used the seal this morning and never knew a thing.",
					More = { "I owe you. Here, from the Shinsengumi's stores. Bandages. Don't ask how I got them." },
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
