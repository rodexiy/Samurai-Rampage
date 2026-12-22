-- First meetings: what a villager or guard does when a stranger with swords walks up, and how the
-- road from stranger to acquaintance goes. Each first-meeting scene leaves SG_FirstGood or
-- SG_FirstBad and a flag for what happened (SG_HelpedCart, SG_Snubbed...); SG_Mem / SG_BadMem tell a
-- specific memory exists. The next meeting the NPC brings it up (SG_BackGood / SG_BackBad openers, or
-- "Remember me?" / "About last time..." in Talk). "About me" in Personal lets the player tell where
-- they come from, who taught them and why they travel, and then ask the NPC to open up in return.
local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Calm = { "Friendly", "Neutral" }
local Stranger = { "Stranger" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Villager = { "Villager" }
local Guard = { "Guard" }

-- A first meeting: a stranger the NPC is calm with, not hurt by them and not wanted.
local function Fresh(When: Dialogue.Condition): Dialogue.Condition
	When.Standing = When.Standing or Stranger
	When.Attitude = When.Attitude or Calm
	When.Hurt = false
	When.Wanted = false
	return When
end

-- What the NPC says when it remembers a good first meeting.
local GoodMemories: { Dialogue.Entry } = {
	{ Text = "You! You're the one who pushed my cart out of the mud!", When = { Flag = "SG_HelpedCart" } },
	{ Text = "The cart-pusher! My back still thanks you, {Sir}. So does the ox, in his way.", When = { Flag = "SG_HelpedCart" } },
	{ Text = "The one who lifted my cart alone! {Someone} still calls me a liar.", When = { Flag = "SG_CartStrong" } },
	{ Text = "Ah, my good stranger! You held it for me, bites and all. Thank you again.", When = { Flag = "SG_HeldIt" } },
	{ Text = "The hen-catcher! She laid the next morning. I think you frightened an egg out of her.", When = { Flag = "SG_HenCatcher" } },
	{ Text = "The tengu-slayer returns! Half the village has heard. I may have added a third tengu.", When = { Flag = "SG_TallTale" } },
	{ Text = "*whispers* Any word from Lord Oda? I told no one. Well. Two people. Three.", When = { Flag = "SG_SpyJoke" } },
	{ Text = "My secret-trading friend! I've saved one for you. A good one.", When = { Flag = "SG_GossipPact" } },
	{ Text = "Ah. The one whose master was no fool. Sit, if you like.", When = { Flag = "SG_WiseAnswer" } },
	{ Text = "Still learning, are you? Good. Keep at it.", When = { Flag = "SG_HumbleAnswer" } },
	{ Text = "Did you remember what I told you? A sword is a debt. Paid any yet?", When = { Flag = "SG_HeardLesson" } },
	{ Text = "The one who offered me a sword hilt first. I still think about that, {Sir}.", When = { Flag = "SG_HiltFirst" } },
	{ Text = "{Sir}... I told my {N.Father} about you. He only nodded. That's a lot, for him.", When = { Flag = "SG_StareStory" } },
	{ Text = "Ha! My strangest robber is back! Come to rob me with more coin?", When = { Flag = "SG_BanditGift" } },
	{ Text = "The Shinsengumi found that camp, {Sir}. Because of you. {Someone}'s ox thanks you.", When = { Flag = "SG_WarnedBandits" } },
	{ Text = "Well? Did you find those bandits, or only talk about them?", When = { Flag = "SG_PromisedHunt" } },
	{ Text = "The one who gave me coin instead of taking it! I still have it. Hidden.", When = { Flag = "SG_PurseGift" } },
	{ Text = "*shows off feet* New sandals! Hidden until today. You gave me courage, {Sir}.", When = { Flag = "SG_SandalStory" } },
	{ Text = "My escort! I walked all the way home alone yesterday. Well. Half the way.", When = { Flag = "SG_Escorted" } },
	{ Text = "{Sir}! Any word of my {N.Son}? ...No? It's all right. Thank you for asking around.", When = { Flag = "SG_SonPromise" } },
	{ Text = "{Sir}! You saw my {N.Son}... where was it, exactly? Was he eating enough?", When = { Flag = "SG_SonLie" } },
	{ Text = "Ah, my false guide! I still laugh about it. {Priest} laughed too.", When = { Flag = "SG_GuideJest" } },
	{ Text = "Our guide turned up drunk at the post station. You needn't have looked. But thank you.", When = { Flag = "SG_GuideLook" } },
	{ Text = "The stranger from the rain! Dry today, at least. Stay a moment.", When = { Flag = "SG_SharedRain" } },
	{ Text = "We started over, didn't we, {Sir}? I'm glad we did.", When = { Flag = "SG_MadeAmends" } },
	{ Text = "You told me the truth about my {N.Son}. It hurt. I'm grateful all the same.", When = { Flag = "SG_SonTruth" } },
	{ Text = "The one with the smudged seal. Behaving, I hope?", When = { Role = Guard, Flag = "SG_PassShown" } },
	{ Text = "Ah, the bandit hunter. Any proof for the post yet?", When = { Role = Guard, Flag = "SG_PassHunter" } },
	{ Text = "*low voice* You again. If you've another coin, I've another blind eye.", When = { Role = Guard, Flag = "SG_Bribed" } },
	{ Text = "You again! I remember you, {Sir}. You were decent, the first time.", When = { Flag = "SG_FirstGood", NoFlag = "SG_Mem" } },
	{ Text = "Ah, the swordsman from before. I've thought about what you said.", When = { Flag = "SG_FirstGood", NoFlag = "SG_Mem" } },
}

-- What the NPC says when it remembers a bad first meeting.
local BadMemories: { Dialogue.Entry } = {
	{ Text = "You. The one who told me to mind my own. I'm minding it. Go on.", When = { Flag = "SG_Snubbed" } },
	{ Text = "*steps back* The one who counts corpses. What do you want?", When = { Flag = "SG_Boasted" } },
	{ Text = "Oh, it's Too-Many-Questions. Come to be rude again?", When = { Flag = "SG_Brushed" } },
	{ Text = "The insolent one. I told my whole family about you.", When = { Flag = "SG_Insolent" } },
	{ Text = "Strike first, you said. Struck anyone here yet?", When = { Flag = "SG_ButcherAnswer" } },
	{ Text = "*bows quickly* I-I'm not staring, {Sir}. See? Not staring.", When = { Flag = "SG_Scolded" } },
	{ Text = "You again. I've kept my hoe sharp since we last spoke.", When = { Flag = "SG_Menaced" } },
	{ Text = "...You. You said my son was my concern. He still is.", When = { Flag = "SG_SnubbedSon" } },
	{ Text = "Not my cart, you said. I pushed it alone, {Sir}. In the mud.", When = { Flag = "SG_CartRefused" } },
	{ Text = "Find someone else, you said. I did. They were kinder.", When = { Flag = "SG_WouldntHold" } },
	{ Text = "My hen never came back. A fox, I think. Thanks for that.", When = { Flag = "SG_HenLost" } },
	{ Text = "YOU. I waited at the torii from dawn till noon. With rice balls. For you.", When = { Flag = "SG_FakeGuide" } },
	{ Text = "My sword is my pass, you said. Still think so, swordsman?", When = { Role = Guard, Flag = "SG_PassRefused" } },
	{ Text = "Hm. I remember you, {Sir}. Not fondly.", When = { Flag = "SG_FirstBad", NoFlag = "SG_BadMem" } },
	{ Text = "Back again? You weren't so pleasant the last time.", When = { Flag = "SG_FirstBad", NoFlag = "SG_BadMem" } },
}

local Pack: Dialogue.Pack = {
	Nodes = {
		SG_SwordStart = { "SG_SwordSheath", "SG_SwordHilt", "SG_SwordBandits", "SG_SwordCold" },
		SG_SwordKilled = { "SG_KilledTruth", "SG_KilledNever", "SG_KilledBoast", "SG_KilledDodge" },

		SG_QuizStart = { "SG_QuizTengu", "SG_QuizOne", "SG_QuizSpy", "SG_QuizBrush" },
		SG_QuizTrade = { "SG_TradeFear", "SG_TradeHome", "SG_TradeRumor", "SG_TradeNo" },

		SG_MasterStart = { "SG_MasterDead", "SG_MasterSelf", "SG_MasterBow", "SG_MasterRude" },
		SG_MasterTest = { "SG_LessonSheath", "SG_LessonStrike", "SG_LessonLearning", "SG_LessonTell" },

		SG_StareStart = { "SG_StareFine", "SG_StareTease", "SG_StareStern" },
		SG_StareWhy = { "SG_StareAsk", "SG_StareGuess", "SG_StareLeave" },

		SG_BanditStart = { "SG_BanditBow", "SG_BanditLook", "SG_BanditGift", "SG_BanditMock" },
		SG_BanditProof = { "SG_ProofWarn", "SG_ProofHunt", "SG_ProofNone" },

		SG_PurseStart = { "SG_PurseCalm", "SG_PurseGive", "SG_PurseLaugh", "SG_PurseScare" },
		SG_PurseAfter = { "SG_PurseSandals", "SG_PurseEscort", "SG_PurseBye" },

		SG_SonStart = { "SG_SonSaw", "SG_SonNo", "SG_SonAsk", "SG_SonBrush" },
		SG_SonCarry = { "SG_SonPromise", "SG_SonComfort", "SG_SonLeave" },

		SG_GuideStart = { "SG_GuidePlay", "SG_GuideCorrect", "SG_GuidePay", "SG_GuideWalk" },
		SG_GuideLie = { "SG_GuideConfess", "SG_GuideKeep", "SG_GuideRun" },
		SG_GuideReal = { "SG_GuideLook", "SG_GuideRoad", "SG_GuideNo" },

		SG_CartStart = { "SG_CartPush", "SG_CartLift", "SG_CartPlank", "SG_CartNo" },
		SG_CartAfter = { "SG_CartRice", "SG_CartName", "SG_CartKeep" },

		SG_HoldStart = { "SG_HoldYes", "SG_HoldWhy", "SG_HoldNo" },
		SG_HoldBack = { "SG_HoldBit", "SG_HoldAsk", "SG_HoldGlad" },

		SG_HenStart = { "SG_HenDive", "SG_HenSlow", "SG_HenSword", "SG_HenNo" },
		SG_HenAfter = { "SG_HenApples", "SG_HenName", "SG_HenNothing" },

		SG_ShelterStart = { "SG_ShelterThank", "SG_ShelterRefuse" },
		SG_ShelterTalk = { "SG_ShelterStory", "SG_ShelterQuiet", "SG_ShelterGo" },

		SG_PassStart = { "SG_PassShow", "SG_PassLost", "SG_PassBribe", "SG_PassRefuse" },
		SG_PassAsk = { "SG_PassWork", "SG_PassBandits", "SG_PassPeace" },

		-- The next meeting
		SG_Recall = { "SG_SonHonest", "SG_SonConfess", "SG_RecallGossip", "SG_RecallWarm" },
		SG_Amends = { "SG_AmendsSorry", "SG_AmendsGift", "SG_AmendsShrug", "SG_AmendsLeave" },

		-- Telling about oneself
		SG_Self = { "SG_SelfHome", "SG_SelfSchool", "SG_SelfWhy", "Back" },
		SG_SelfHomeQ = { "SG_HomeSea", "SG_HomeCastle", "SG_HomeAshes", "Back" },
		SG_SelfSchoolQ = { "SG_SchoolFather", "SG_SchoolDojo", "SG_SchoolRoadBold", "SG_SchoolRoadMild" },
		SG_SelfWhyQ = { "SG_WhyHuntBold", "SG_WhyHuntMild", "SG_WhyAtone", "SG_WhySee" },
	},

	Options = {
		-- A villager eyeing the player's swords
		SG_SwordSheath = {
			Label = "It stays sheathed",
			Trust = 2,
			Next = "SG_SwordKilled",
			Player = { "It stays in its sheath here. You have my word.", "I'm not here to draw it." },
			Replies = {
				{ Text = "Words are cheap on the road, {Sir}. But I'll take them, for now.", When = { Nature = AnyNature }, More = { "Tell me true, then. Has it ever killed anyone?" } },
				{ Text = "Your word. Hm. I've heard words before.", When = { Nature = { "Proud" } }, More = { "So. Has that blade taken a life?" } },
				{ Text = "Mm. We'll see.", When = { Nature = { "Stoic" } }, More = { "...Killed with it?" } },
				{ Text = "Your word! I'll tell everyone you gave it, so you'd better keep it.", When = { Nature = { "Gossip" } }, More = { "Now. Has it killed anyone? You can tell me. Everyone does." } },
				{ Text = "Good. I'd hate to have to take it off you.", When = { Nature = { "Brave" } }, More = { "Honest question, then. Have you killed with it?" } },
			},
		},

		SG_SwordHilt = {
			Label = "Offer it, hilt first",
			Bond = 5,
			Mood = 4,
			Sets = { "SG_FirstGood", "SG_HiltFirst", "SG_Mem" },
			Next = "SG_SwordKilled",
			Player = { "*holds the sheathed sword out, hilt first* Look for yourself.", "*offers the blade, hilt toward you* Here. Judge it." },
			Replies = {
				{ Text = "*blinks* Hilt first, to a stranger? ...Put it away, {Sir}. That's answer enough.", When = { Nature = AnyNature }, More = { "One more thing, and I'll stop prying. Has it killed?" } },
				{ Text = "*touches the hilt, pushes it back* A fool or an honest one. I'll guess honest.", When = { Nature = { "Proud" } }, More = { "But tell me. Has it drunk blood?" } },
				{ Text = "*a long look* ...Keep it. I've seen enough.", When = { Nature = { "Stoic" } }, More = { "Only one question. Killed?" } },
				{ Text = "Oh! Oh, it's heavy! No, take it back, I'd only drop it.", When = { Nature = { "Gossip" } }, More = { "Has it killed anyone, though? Truly?" } },
				{ Text = "*grips it, weighs it, hands it back* Well kept. Robbers don't oil their blades.", When = { Nature = { "Brave" } }, More = { "Still. Ever used it on a man?" } },
			},
		},

		SG_SwordBandits = {
			Label = "Bandits' blood only",
			Trust = 1,
			Next = "SG_SwordKilled",
			Player = { "Only bandits' blood. They had it coming.", "Bandits on the north road. Nobody else." },
			Replies = {
				{ Text = "Bandits, you say. The last one with a sword said so too.", When = { Nature = AnyNature }, More = { "So you have killed, then. How many?" } },
				{ Text = "So every swordsman says.", When = { Nature = { "Proud" } }, More = { "Then you've killed. Say it plainly." } },
				{ Text = "Mm. Good.", When = { Nature = { "Stoic" } }, More = { "Killed them?" } },
				{ Text = "Bandits! Real ones? How many? Did they beg?", When = { Nature = { "Gossip" } }, More = { "Did you kill them? You did. Didn't you?" } },
				{ Text = "Then we'll get along. They burned {Someone}'s storehouse last year.", When = { Nature = { "Brave" } }, More = { "Did you kill them, or only chase them?" } },
			},
		},

		SG_SwordCold = {
			Label = "Mind your own",
			Trust = -3,
			Mood = -6,
			Stress = 8,
			Sets = { "SG_FirstBad", "SG_Snubbed", "SG_BadMem" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "That's none of your affair.", "Look elsewhere, villager." },
			Replies = {
				{ Text = "...I see. I'll remember that face, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Rude as you are armed. I'll tell the Shinsengumi you're about.", When = { Nature = { "Proud" } } },
				{ Text = "*turns away without a word*", When = { Nature = { "Stoic" } } },
				{ Text = "Well! Everyone will hear how charming you are.", When = { Nature = { "Gossip" } } },
				{ Text = "Hm. Then I'll keep my eye on you, and my hoe close.", When = { Nature = { "Brave" } } },
			},
		},

		SG_KilledTruth = {
			Label = "When I had to",
			Bond = 4,
			Sets = { "SG_FirstGood" },
			Next = "Chat",
			Player = { "When there was no other way. I don't boast of it.", "Yes. Each one stays with me." },
			Replies = {
				{ Text = "An honest answer. Rarer than an honest sword, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Hm. At least you don't strut about it.", When = { Nature = { "Proud" } } },
				{ Text = "*nods slowly* Good answer.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh... I thought you'd lie. Now I don't know what to say. That never happens.", When = { Nature = { "Gossip" } } },
				{ Text = "That's how it should be. The ones who enjoy it are the ones to fear.", When = { Nature = { "Brave" } } },
			},
		},

		SG_KilledNever = {
			Label = "Never",
			Trust = 1,
			Next = "Chat",
			Player = { "Never. Not yet.", "No. And I'd like to keep it so." },
			Replies = {
				{ Text = "Never? With a scabbard that worn? ...Keep your secrets, then.", When = { Nature = AnyNature } },
				{ Text = "Never? Then why's the scabbard so scratched? Falling over, I suppose!", When = { Nature = { "Gossip" } } },
				{ Text = "Then pray you never must.", When = { Nature = { "Brave", "Stoic" } } },
			},
		},

		SG_KilledBoast = {
			Label = "More than I can count",
			Bond = -4,
			Mood = -5,
			Stress = 6,
			Reason = "Threaten",
			Sets = { "SG_FirstBad", "SG_Boasted", "SG_BadMem" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "More than I can count.", "*smiles* I stopped counting at twenty." },
			Replies = {
				{ Text = "*steps back* Then count them somewhere else, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Boasting of corpses. How very low.", When = { Nature = { "Proud" } } },
				{ Text = "...Then you'll want to move on.", When = { Nature = { "Stoic" } } },
				{ Text = "*goes pale* I'll... I'll just be over there.", When = { Nature = { "Gossip" } } },
				{ Text = "Then don't add anyone from here to the tally, {Sir}.", When = { Nature = { "Brave" } } },
			},
		},

		SG_KilledDodge = {
			Label = "Why do you ask?",
			Next = "Chat",
			Player = { "Why do you want to know?", "Why does it matter to you?" },
			Replies = {
				"Because I'd like to sleep tonight, {Sir}.",
				"Bandits took {Someone}'s ox last spring. Forgive me for asking.",
				"Because swords bring trouble, and trouble stays after the swords leave.",
			},
		},

		-- A gossip firing questions at a new face
		SG_QuizTengu = {
			Label = "I slew two tengu",
			Trust = 2,
			Mood = 6,
			Sets = { "SG_FirstGood", "SG_TallTale", "SG_Mem" },
			Next = "SG_QuizTrade",
			Player = { "Real enough to have slain two tengu on the mountain pass.", "I once cut a kappa's dish clean in half." },
			Replies = {
				{ Text = "Two tengu! Liar! ...Were they big? No, don't tell me, I'll tell it better.", More = { "Here's a bargain: tell me one true thing, and I'll tell you something nobody knows." } },
				{ Text = "A kappa?! I knew they lived in the river! Wait till {Woman} hears.", More = { "Now tell me something TRUE, and I'll trade you a secret for it." } },
			},
		},

		SG_QuizOne = {
			Label = "One at a time",
			Trust = 2,
			Next = "SG_QuizTrade",
			Player = { "Slowly. One question at a time.", "Breathe first. Then ask." },
			Replies = {
				{ Text = "*deep breath* ...Where are you from? No, boring. Have you got a sweetheart?", More = { "Fine, fine. A trade, then: one true thing from you, one secret from me." } },
				{ Text = "One at a time. Yes. *counts on fingers* ...I have eleven. Let's trade instead.", More = { "You tell me something true, I tell you something nobody else knows." } },
			},
		},

		SG_QuizSpy = {
			Label = "I'm a spy",
			Mood = 5,
			Sets = { "SG_FirstGood", "SG_SpyJoke", "SG_Mem" },
			Next = "SG_QuizTrade",
			Player = { "*whispers* A spy. For Lord Oda. Tell no one.", "*leans in* I'm hunting a fox spirit in disguise. Maybe you." },
			Replies = {
				{ Text = "*gasps* I won't breathe a word! ...To more than two people.", More = { "And since we're sharing secrets, I'll trade you one of mine for something true." } },
				{ Text = "A fox?! *checks behind for a tail* ...Ha! You're wicked. I like you.", More = { "Here, a trade: something true from you, and a secret from me." } },
			},
		},

		SG_QuizBrush = {
			Label = "Too many questions",
			Trust = -2,
			Mood = -6,
			Sets = { "SG_FirstBad", "SG_Brushed", "SG_BadMem" },
			Next = "Chat",
			Player = { "Too many questions. Leave me be.", "I didn't come here to be questioned." },
			Replies = {
				"Hmph! Fine. I'll just make something up about you, then.",
				"Rude! That's what I'll tell everyone. Rude, and smells of the road.",
			},
		},

		SG_TradeFear = {
			Label = "I fear geese",
			Bond = 5,
			Sets = { "SG_FirstGood", "SG_GossipPact", "SG_Mem" },
			Next = "Chat",
			Player = { "The truth? I'm terrified of geese.", "I can't swim. Not a single stroke." },
			Replies = {
				{ Text = "Geese! *laughs* Oh, that's precious. My turn: {Someone} owes the lender more than his roof.", More = { "There. Now we're friends. That's how it works here." } },
				{ Text = "A swordsman who can't swim! Mine: {Woman} waters her sake. Everyone pretends not to know.", More = { "Now you know a secret. That makes you one of us. A little." } },
			},
		},

		SG_TradeHome = {
			Label = "Where I'm from",
			Bond = 4,
			Sets = { "SG_FirstGood", "SG_GossipPact", "SG_Mem" },
			Next = "Chat",
			Player = { "I grew up where the sea eats the rice fields every autumn.", "Three mountains west. I haven't been back in years." },
			Replies = {
				{ Text = "Three mountains! That's the end of the world. Here's mine: {Someone} talks in his sleep.", More = { "Loudly. About {Woman}. His wife does not find it funny." } },
				{ Text = "The sea eats fields? How awful. How exciting! My secret: {Lender} cries at weddings.", More = { "Every wedding. Into his sleeve. Don't you dare tell anyone I told you." } },
			},
		},

		SG_TradeRumor = {
			Label = "You first",
			Action = "Rumor",
			Trust = 1,
			Next = "NewsFollow",
			Branches = {
				Enough = { "Hmph. You first, next time. Fair's fair." },
			},
			Player = { "You first. What's the talk of the village?", "Secrets first, then mine." },
			Replies = { "Oh, you're clever. Fine, but you owe me." },
		},

		SG_TradeNo = {
			Label = "Some other time",
			Next = "Chat",
			Player = { "Some other time.", "I keep my secrets, I'm afraid." },
			Replies = { "You'll be back. Everyone comes back to me eventually.", "Hmph. I'll find out anyway. I always do." },
		},

		-- A proud villager demanding the player's master
		SG_MasterDead = {
			Label = "My master is dead",
			Trust = 1,
			Bond = 3,
			Next = "SG_MasterTest",
			Player = { "My master is dead. I carry what he taught me.", "Dead three winters now. I keep the school alive." },
			Replies = {
				{ Text = "*straightens* ...Then you carry a debt, not a title. Carry it well.", More = { "Tell me, then. What is the first lesson of the sword?" } },
				{ Text = "Dead. Hm. Then the school lives or dies with you. Let's see which.", More = { "Answer me: what is the first lesson of the sword?" } },
			},
		},

		SG_MasterSelf = {
			Label = "Self-taught",
			Mood = -2,
			Next = "SG_MasterTest",
			Player = { "No master. I taught myself.", "I learned alone, on the road." },
			Replies = {
				{ Text = "Self-taught! A dog teaches itself to bark, too.", More = { "Fine. Answer me this, then: the first lesson of the sword?" } },
				{ Text = "Hm. Then nobody corrected you. It shows.", More = { "Let's see if you learned anything. The first lesson of the sword?" } },
			},
		},

		SG_MasterBow = {
			Label = "Bow and answer",
			Trust = 2,
			Bond = 2,
			Next = "SG_MasterTest",
			Player = { "*bows* A quiet teacher in the hills. You'd not know the name.", "*bows* A small dojo in Kyoto. Nothing grand." },
			Replies = {
				{ Text = "Manners! So someone taught you something.", More = { "Then a test. What is the first lesson of the sword?" } },
				{ Text = "*returns the barest nod* Better. Most swords here just grunt.", More = { "Tell me, then: the first lesson of the sword. What is it?" } },
			},
		},

		SG_MasterRude = {
			Label = "And who are you?",
			Trust = -3,
			Mood = -7,
			Stress = 10,
			Sets = { "SG_FirstBad", "SG_Insolent", "SG_BadMem" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "And who are you to ask?", "Name yours first." },
			Replies = {
				"My family was here when yours was mud. {GoodDay}.",
				"Insolent. Exactly what I'd expect of a nobody with a borrowed sword.",
			},
		},

		SG_LessonSheath = {
			Label = "Keep it sheathed",
			Bond = 6,
			Sets = { "SG_FirstGood", "SG_WiseAnswer", "SG_Mem" },
			Next = "Chat",
			Player = { "That the best cut is the one never made.", "To know when it stays in the scabbard." },
			Replies = {
				{ Text = "*a long pause* ...Your master was no fool, then. Nor are you, perhaps.", More = { "Come by again. I've things to say about swords. Nobody here listens." } },
				{ Text = "Hm! The very answer my grandfather gave. You're no common ruffian.", More = { "I'm {N}. Remember it. I'll remember you." } },
			},
		},

		SG_LessonStrike = {
			Label = "Strike first",
			Bond = -3,
			Sets = { "SG_FirstBad", "SG_ButcherAnswer", "SG_BadMem" },
			Next = "Chat",
			Player = { "Strike first. The dead don't strike back.", "Strike before they do." },
			Replies = {
				"A butcher's answer. Go and find a butcher's shop, then.",
				"Strike first. So says every corpse by the roadside.",
			},
		},

		SG_LessonLearning = {
			Label = "I'm still learning",
			Bond = 3,
			Sets = { "SG_FirstGood", "SG_HumbleAnswer", "SG_Mem" },
			Next = "Chat",
			Player = { "I'm still learning that one.", "If I knew, I'd have no reason to keep walking." },
			Replies = {
				"Hm. Humility. Rarer than skill. Good.",
				"At least you know you don't know. Most swords on the road don't.",
			},
		},

		SG_LessonTell = {
			Label = "Tell me yours",
			Trust = 2,
			Bond = 2,
			Sets = { "SG_FirstGood", "SG_HeardLesson", "SG_Mem" },
			Next = "Chat",
			Player = { "You seem to know. Tell me.", "I'd rather hear yours." },
			Replies = {
				{ Text = "Ha! Clever. *sits up* My grandfather said: a sword is a debt you owe the dead.", More = { "Every cut, you'll pay for later. In dreams, in sake, in sons lost.", "He paid all his life. So. Remember that, before you draw." } },
			},
		},

		-- A meek or timid villager caught staring
		SG_StareFine = {
			Label = "No harm done",
			Trust = 2,
			Mood = 5,
			Next = "SG_StareWhy",
			Player = { "No harm done. Look all you like.", "It's nothing. I stare at things too." },
			Replies = {
				{ Text = "You're kind, {Sir}. It's only... you carry it the way my {N.Father} did.", When = { Nature = { "Meek" } }, More = { "He gave up the sword for a hoe when I was small. He never said why." } },
				{ Text = "Th-thank you. My {N.Father}... had one. Before. He never let me touch it.", When = { Nature = { "Timid" } }, More = { "He keeps it wrapped in the rafters. He thinks I don't know." } },
				{ Text = "Thank you, {Sir}. My {N.Father} carried one, once. Long ago." },
			},
		},

		SG_StareTease = {
			Label = "Admiring the sword?",
			Mood = 2,
			Next = "SG_StareWhy",
			Player = { "Admiring the sword, or the one carrying it?", "Like what you see?" },
			Replies = {
				{ Text = "*flushes* The sword! Only the sword, {Sir}! ...It's like my {N.Father}'s.", When = { Nature = { "Meek" } }, More = { "He put his away when I was small. Never said why." } },
				{ Text = "*goes red to the ears* I... the s-sword! My {N.Father} had one like it.", When = { Nature = { "Timid" } }, More = { "He wrapped it in cloth and never took it out again." } },
				{ Text = "The sword, {Sir}! My {N.Father} had one like it, long ago." },
			},
		},

		SG_StareStern = {
			Label = "Staring is rude",
			Bond = -3,
			Mood = -8,
			Sets = { "SG_FirstBad", "SG_Scolded", "SG_BadMem" },
			Next = "Chat",
			Player = { "Staring is rude.", "Find something else to look at." },
			Replies = {
				{ Text = "*bows low* Yes, {Sir}. Forgive me. It won't happen again.", When = { Nature = { "Meek" } } },
				{ Text = "*flinches* S-sorry... sorry...", When = { Nature = { "Timid" } } },
				{ Text = "*looks at the ground* Of course. Forgive me." },
			},
		},

		SG_StareAsk = {
			Label = "Why'd he give it up?",
			Bond = 5,
			Sets = { "SG_FirstGood", "SG_StareStory", "SG_Mem" },
			Next = "Chat",
			Player = { "Do you know why he gave it up?", "Did you never ask him?" },
			Replies = {
				{ Text = "Once. He said a sword wants to be used, and he was tired of feeding it.", When = { Nature = { "Meek" } }, More = { "Then he went back to the paddies and never spoke of it again.", "I've never told anyone that. You have a face that makes people talk, {Sir}." } },
				{ Text = "I asked once. He just... looked at his hands for a long time.", When = { Nature = { "Timid" } }, More = { "Then he said, 'Rice is better.' That's all.", "S-sorry. I don't know why I told you that." } },
				{ Text = "He said rice is easier to live with than blood. That's all he ever said." },
			},
		},

		SG_StareGuess = {
			Label = "Some burdens grow heavy",
			Bond = 4,
			Sets = { "SG_FirstGood", "SG_StareStory", "SG_Mem" },
			Next = "Chat",
			Player = { "Some put down a sword because it grew too heavy to carry.", "Maybe he'd seen enough." },
			Replies = {
				{ Text = "*quietly* Yes... I think he had. I never thought of it as a kindness, {Sir}.", When = { Nature = { "Meek" } } },
				{ Text = "...M-maybe. That's... a kind way to think of it. Thank you.", When = { Nature = { "Timid" } } },
				{ Text = "Maybe so. Thank you, {Sir}. I'll think of him more gently." },
			},
		},

		SG_StareLeave = {
			Label = "I should go",
			Next = "Chat",
			Player = { "I should be going.", "Another time." },
			Replies = { "Of course! I've kept you, {Sir}. Forgive me.", "Y-yes. Safe road, {Sir}." },
		},

		-- A brave villager demanding proof the player is no bandit
		SG_BanditBow = {
			Label = "Do bandits bow?",
			Trust = 2,
			Next = "SG_BanditProof",
			Player = { "*bows deeply* Do bandits bow to farmers?", "*bows* I've come in peace." },
			Replies = {
				{ Text = "Some do, right before they rob you. ...But not that low.", More = { "Then answer me this: you came by the road. Did you see them?" } },
				{ Text = "Hm. That's a real bow, not a mocking one. All right.", More = { "You came by the road. Any sign of bandits on it?" } },
			},
		},

		SG_BanditLook = {
			Label = "Look at my face",
			Trust = 1,
			Next = "SG_BanditProof",
			Player = { "Look at me. Do I look like a thief?", "Judge me by my eyes, not my sword." },
			Replies = {
				{ Text = "*stares hard* ...Tired. Dusty. Not cruel. Fine.", More = { "Then help me. Did you see any bandits on the road?" } },
				{ Text = "Bandits have faces too. But yours doesn't look away. Good.", More = { "You came in by the road. Did you cross them?" } },
			},
		},

		SG_BanditGift = {
			Label = "I give, not take",
			Spend = 10,
			Bond = 6,
			Mood = 6,
			Sets = { "SG_FirstGood", "SG_BanditGift", "SG_Mem" },
			Next = "Chat",
			Player = { "*presses coins into your hand* A bandit takes. I give.", "*offers coin* For whatever the last ones took." },
			Replies = {
				{ Text = "*stares at the coins* ...Well. Strangest robbery I've ever seen.", More = { "Walk on, {Sir}. Welcome to the village. I'm {N}." } },
				{ Text = "Ha! You could have just said so. Fine, fine, I believe you.", More = { "Next time we drink, it's my coin. I'm {N}, by the way." } },
			},
		},

		SG_BanditMock = {
			Label = "And if I were?",
			Bond = -5,
			Mood = -6,
			Stress = 15,
			Reason = "Threaten",
			Sets = { "SG_FirstBad", "SG_Menaced", "SG_BadMem" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "And if I were a bandit?", "*smiles* What would you do about it?" },
			Replies = {
				{ Text = "Then you'd find me harder to rob than most. Try it.", Then = "Dare" },
				{ Text = "*grips the hoe* Then the whole village comes running. Walk on, {Sir}." },
			},
		},

		SG_ProofWarn = {
			Label = "A camp near the pass",
			Bond = 4,
			Sets = { "SG_FirstGood", "SG_WarnedBandits", "SG_Mem" },
			Next = "Chat",
			Player = { "A cold campfire by the north pass. Three men, I'd say.", "Fresh tracks at the river ford. Several of them." },
			Replies = {
				{ Text = "Three... Thank you. I'll tell the Shinsengumi. {Someone} will keep his ox in tonight.", More = { "You've done us a good turn, stranger. I'm {N}. Remember it." } },
				{ Text = "The ford! Then they're closer than we thought. I owe you, {Sir}.", More = { "I'm {N}. Anyone who warns us is welcome at my fire." } },
			},
		},

		SG_ProofHunt = {
			Label = "I'll find them",
			Bond = 3,
			Sets = { "SG_FirstGood", "SG_PromisedHunt", "SG_Mem" },
			Next = "Chat",
			Player = { "I saw nothing. But point me at them and I'll look.", "Leave them to me." },
			Replies = {
				"Words are cheap. Come back with their blades and I'll pour the sake myself.",
				"Ha! I like you. Don't die doing it, it would spoil the story.",
			},
		},

		SG_ProofNone = {
			Label = "Saw nothing",
			Trust = 1,
			Next = "Chat",
			Player = { "I saw nothing on the road.", "No sign of them." },
			Replies = {
				"Then you were lucky. Or you're lying. I'll guess lucky.",
				"Hm. Keep your eyes open, then. We all do, now.",
			},
		},

		-- A coward hiding a purse
		SG_PurseCalm = {
			Label = "Keep your coin",
			Trust = 2,
			Mood = 6,
			Next = "SG_PurseAfter",
			Player = { "Keep your coin. I'm no thief.", "Easy. I only meant to say good day." },
			Replies = {
				{ Text = "*peeks* ...Truly? You're not going to... oh, thank the kami.", More = { "The last swordsman through here took my sandals. My sandals, {Sir}!" } },
			},
		},

		SG_PurseGive = {
			Label = "Here, take this",
			Spend = 5,
			Bond = 6,
			Mood = 8,
			Sets = { "SG_FirstGood", "SG_PurseGift", "SG_Mem" },
			Next = "SG_PurseAfter",
			Player = { "*drops a coin in your purse* There. Now you've more to hide.", "*hands over a coin* For the fright." },
			Replies = {
				{ Text = "*stares* You... gave me money? Is this a trick? Are there more of you?", More = { "...It isn't a trick. Oh. Forgive me, {Sir}. The last one took my sandals." } },
			},
		},

		SG_PurseLaugh = {
			Label = "Do I look a thief?",
			Trust = 1,
			Next = "SG_PurseAfter",
			Player = { "Do I look like a thief?", "*laughs* Who would rob you?" },
			Replies = {
				{ Text = "Y-you look like someone with a sword, {Sir}. That's worse!", More = { "The last one with a sword took my sandals. Right off my feet." } },
			},
		},

		SG_PurseScare = {
			Label = "Hand it over",
			Trust = -8,
			Mood = -10,
			Stress = 20,
			Reason = "Threaten",
			Next = "Chat",
			Player = { "*holds out a hand* Hand it over.", "*grins* Your purse. Now." },
			Replies = {
				{ Text = "*throws the purse and runs* GUARDS! GUAAARDS!", Then = "Threatened" },
				{ Text = "*shrieks* Help! Robbery! Somebody, help!", Then = "Threatened" },
			},
		},

		SG_PurseSandals = {
			Label = "Your sandals?",
			Trust = 2,
			Bond = 2,
			Sets = { "SG_FirstGood", "SG_SandalStory", "SG_Mem" },
			Next = "Chat",
			Player = { "He took your sandals?", "Why your sandals?" },
			Replies = {
				{ Text = "Straight off my feet! Said his were worn through. I walked home barefoot in the frost.", More = { "I bought new ones from {Woman}. Then I hid them. I hide everything now.", "*small laugh* You're easy to talk to, for someone with a sword." } },
			},
		},

		SG_PurseEscort = {
			Label = "I'll walk with you",
			Bond = 5,
			Sets = { "SG_FirstGood", "SG_Escorted", "SG_Mem" },
			Next = "Chat",
			Player = { "Shall I walk with you? Nobody will touch your sandals.", "I'll walk with you a while." },
			Replies = {
				{ Text = "You'd... do that? *looks around* To the corner, then. Where people can see.", More = { "...Thank you, {Sir}. I'm {N}. I'll tell the others you're a decent sort." } },
			},
		},

		SG_PurseBye = {
			Label = "Be well",
			Next = "Chat",
			Player = { "Be well.", "Mind your sandals." },
			Replies = { "Y-yes! You too! Please keep walking that way, {Sir}!", "*nods very fast* {GoodDay}! {GoodDay}!" },
		},

		-- A mother asking after her son
		SG_SonSaw = {
			Label = "I may have seen him",
			Bond = 4,
			Mood = 8,
			Sets = { "SG_FirstGood", "SG_SonLie", "SG_Mem" },
			Next = "Chat",
			Player = { "A boy like that? Yes, I think I passed him. He looked well.", "*hesitates* ...I think so. Laughing, with a porter's load." },
			Replies = {
				{ Text = "He's alive? He's well? Oh... thank the kami. *wipes eyes*", More = { "I'll light a candle at the shrine tonight. Thank you, {Sir}. Thank you." } },
			},
		},

		SG_SonNo = {
			Label = "I saw no one",
			Trust = 2,
			Next = "SG_SonCarry",
			Player = { "I'm sorry. I saw no boy like that.", "No. Forgive me." },
			Replies = {
				{ Text = "*nods too quickly* No. Of course. The road is long, many boys on it.", More = { "If you go that way again... would you ask after him? Tell him his mother waits." } },
			},
		},

		SG_SonAsk = {
			Label = "Tell me about him",
			Trust = 2,
			Bond = 2,
			Next = "SG_SonCarry",
			Player = { "Tell me about him. I'll know him if I see him.", "What does he look like?" },
			Replies = {
				{ Text = "A scar on his chin from falling off {Someone}'s roof. He whistles badly.", More = { "He wanted to be a porter, then a samurai, then a porter again. *smiles*", "If you meet him... would you tell him to write? One letter." } },
			},
		},

		SG_SonBrush = {
			Label = "Not my concern",
			Bond = -4,
			Mood = -8,
			Sets = { "SG_FirstBad", "SG_SnubbedSon", "SG_BadMem" },
			Next = "Chat",
			Player = { "Your son is your concern, not mine.", "I don't keep track of boys." },
			Replies = {
				"*flinches* ...No. Forgive me for troubling you, {Sir}.",
				"Of course. Why would a stranger care. *turns away*",
			},
		},

		SG_SonPromise = {
			Label = "I'll tell him",
			Bond = 6,
			Sets = { "SG_FirstGood", "SG_SonPromise", "SG_Mem" },
			Next = "Chat",
			Player = { "If I meet him, he'll hear it from me. I promise.", "I'll ask at every post station." },
			Replies = {
				{ Text = "*grips your sleeve* Bless you. Tell him... tell him there's rice waiting.", More = { "I'm {N}. Ask for me, if you ever bring news. Any news." } },
			},
		},

		SG_SonComfort = {
			Label = "Letters are slow",
			Trust = 2,
			Mood = 6,
			Sets = { "SG_FirstGood" },
			Next = "Chat",
			Player = { "Letters are slow, and boys are worse at writing them.", "No news is often good news on the road." },
			Replies = {
				"*a small laugh* That's true. He never could hold a brush. ...Thank you, {Sir}.",
				"Maybe so. Maybe he's only busy. Busy is good.",
			},
		},

		SG_SonLeave = {
			Label = "I must go",
			Next = "Chat",
			Player = { "I must go. I'm sorry.", "I'll keep my eyes open." },
			Replies = { "Of course. Safe road, {Sir}. Watch for him, if you can." },
		},

		-- A villager taking the player for the pilgrims' guide
		SG_GuidePlay = {
			Label = "Yes, at dawn",
			Mood = 4,
			Next = "SG_GuideLie",
			Player = { "*nods gravely* At dawn. Don't be late.", "That's me. Pack light." },
			Replies = {
				"Wonderful! Is the old path still blocked by the landslide? {Someone} said it was.",
				"At last! Is it true the bridge at the gorge is out? Do we go round?",
			},
		},

		SG_GuideCorrect = {
			Label = "I'm no guide",
			Trust = 2,
			Next = "SG_GuideReal",
			Player = { "I'm afraid I'm no guide. Only a traveler.", "Wrong person. I don't know your mountain." },
			Replies = {
				{ Text = "Oh! Oh no, forgive me! The guide's a wiry fellow with a staff, I was told.", More = { "He was meant to be here yesterday. Have you seen anyone like that?" } },
			},
		},

		SG_GuidePay = {
			Label = "What's it pay?",
			Trust = 1,
			Next = "SG_GuideReal",
			Player = { "What does the guide earn, out of interest?", "And the pay?" },
			Replies = {
				{ Text = "Earn? Ah... you're not the guide, are you. *sighs* A rice ball and the kami's favor.", More = { "The real one's two days late. A wiry fellow with a staff. Seen him?" } },
			},
		},

		SG_GuideWalk = {
			Label = "Walk on",
			Next = "Chat",
			Player = { "*shakes head and walks on*", "You have the wrong one." },
			Replies = { "Oh! Forgive me... *mutters* Then where IS that guide?", "Not the guide? Then who... never mind. Pardon me, {Sir}." },
		},

		SG_GuideConfess = {
			Label = "Confess the jest",
			Trust = 2,
			Bond = 2,
			Sets = { "SG_FirstGood", "SG_GuideJest", "SG_Mem" },
			Next = "Chat",
			Player = { "Forgive me. I'm no guide. I couldn't resist.", "...I lied. I've never seen your mountain." },
			Replies = {
				{ Text = "*laughs despite everything* You! I'd nearly packed my good sandals!", When = { Nature = AnyNature } },
				{ Text = "A jest at a pilgrim's expense. ...At least you confessed it.", When = { Nature = { "Proud" } } },
				{ Text = "Oh, that's wicked! I'm telling everyone. And laughing, mostly.", When = { Nature = { "Gossip" } } },
				{ Text = "Oh, thank the kami. I was dreading that path.", When = { Nature = { "Coward" } } },
			},
		},

		SG_GuideKeep = {
			Label = "The path is clear",
			Mood = 4,
			Sets = { "SG_FirstBad", "SG_FakeGuide", "SG_BadMem" },
			Next = "Chat",
			Player = { "Clear as a temple floor. See you at dawn.", "No landslide. Trust me." },
			Replies = {
				"Wonderful! I'll bring rice balls for us both. Dawn, at the torii!",
				"Then it's settled! Oh, I'll hardly sleep tonight.",
			},
		},

		SG_GuideRun = {
			Label = "I must prepare",
			Sets = { "SG_FirstBad", "SG_FakeGuide", "SG_BadMem" },
			Next = "Chat",
			Player = { "We'll talk on the road. I must prepare.", "Ask me at dawn." },
			Replies = { "Of course, of course! Until dawn, guide!" },
		},

		SG_GuideLook = {
			Label = "I'll look for him",
			Bond = 4,
			Sets = { "SG_FirstGood", "SG_GuideLook", "SG_Mem" },
			Next = "Chat",
			Player = { "I'll keep an eye out for him.", "A wiry one with a staff. I'll ask about." },
			Replies = {
				"Would you? Bless you. If he's drunk at the post station again, drag him by the ear.",
				"Thank you, {Sir}. Tell him the pilgrims are waiting, and getting cross.",
			},
		},

		SG_GuideRoad = {
			Label = "Go with the porters",
			Trust = 2,
			Sets = { "SG_FirstGood" },
			Next = "Chat",
			Player = { "Travel with the porters. They know the road and they're cheap.", "Wait for the next group of pilgrims. Safer." },
			Replies = {
				"With porters? They sing terribly. But it's sensible. Thank you, {Sir}.",
				"Hm. That's wiser than waiting for a drunk. Thank you.",
			},
		},

		SG_GuideNo = {
			Label = "Haven't seen him",
			Next = "Chat",
			Player = { "I haven't seen him. Sorry.", "No one like that." },
			Replies = { "Ah well. The mountain's waited a thousand years. It can wait a day more." },
		},

		-- A cart stuck in the mud
		SG_CartPush = {
			Label = "Push together",
			Bond = 6,
			Mood = 6,
			Next = "SG_CartAfter",
			Player = { "On three. Push!", "*sets a shoulder to the cart* Together, then." },
			Replies = {
				{ Text = "*heave* ...*heave* ...It's moving! It's moving!", More = { "*panting* Kami bless your back, {Sir}. I'd have been here till nightfall." } },
				{ Text = "*the wheel lurches free with a wet sound* Ha! There!", More = { "You're covered in mud now. I'm sorry. And grateful. Mostly grateful." } },
			},
		},

		SG_CartLift = {
			Label = "Lift it alone",
			Bond = 6,
			Mood = 8,
			Sets = { "SG_CartStrong" },
			Next = "SG_CartAfter",
			Player = { "Stand back. *lifts the cart by the axle*", "*squats, grips the wheel and heaves*" },
			Replies = {
				{ Text = "*stares* You... lifted it. Alone. Who ARE you?", More = { "Wait till I tell {Someone}. He won't believe me. I barely believe me." } },
			},
		},

		SG_CartPlank = {
			Label = "Use a plank",
			Trust = 2,
			Bond = 4,
			Next = "SG_CartAfter",
			Player = { "Put a plank under the wheel. Then we rock it.", "Stones under the wheel first. Then pull." },
			Replies = {
				{ Text = "A plank... *rocks the cart* ...Oh! Why didn't I think of that?", More = { "Because I was too busy cursing the ox, that's why. Thank you, {Sir}." } },
			},
		},

		SG_CartNo = {
			Label = "Not my cart",
			Bond = -3,
			Mood = -5,
			Sets = { "SG_FirstBad", "SG_CartRefused", "SG_BadMem" },
			Next = "Chat",
			Player = { "Not my cart, not my problem.", "I'm not your ox." },
			Replies = {
				"...No. Of course not. *goes back to pushing alone*",
				"Hmph. Two swords and no back. Fine.",
			},
		},

		SG_CartRice = {
			Label = "A little rice?",
			Bond = 1,
			Give = { Item = "Rice", Count = 1 },
			Sets = { "SG_FirstGood", "SG_HelpedCart", "SG_Mem" },
			Next = "Chat",
			Player = { "A handful of rice wouldn't go amiss.", "Pushing carts makes one hungry." },
			Replies = {
				"Rice you'll have! *presses a bundle into your hands* Fresh from the paddies.",
				"Ha! Fair pay for a strong back. Here, take it, before the tax men do.",
			},
		},

		SG_CartName = {
			Label = "Just your name",
			Bond = 3,
			Sets = { "SG_FirstGood", "SG_HelpedCart", "SG_Mem" },
			Next = "Chat",
			Player = { "Only your name. So I know whose cart I pushed.", "Tell me who I helped, that's enough." },
			Replies = { "{N}. The {N.Job}. And now I owe you, so don't go far." },
		},

		SG_CartKeep = {
			Label = "It was nothing",
			Bond = 4,
			Mood = 5,
			Sets = { "SG_FirstGood", "SG_HelpedCart", "SG_Mem" },
			Next = "Chat",
			Player = { "It was nothing. {GoodDay}.", "Pay me in good words to the neighbours." },
			Replies = {
				"Nothing! It was everything, {Sir}. I'm {N}. You'll be welcome at my door.",
				"Then good words you'll get. The whole village will hear of the stranger who pushed my cart.",
			},
		},

		-- "Hold this!"
		SG_HoldYes = {
			Label = "Take it",
			Trust = 1,
			Next = "SG_HoldBack",
			Player = { "*takes it* ...Go on, then.", "*holds it out at arm's length*" },
			Replies = {
				"*dashes off* ...*returns, panting* Thank you! Thank you. It didn't give you trouble?",
				"*runs, shouts at someone, runs back* There! Done. Oh, you held it so carefully!",
			},
		},

		SG_HoldWhy = {
			Label = "Wait, why?",
			Once = "SG_HoldWhy",
			Next = "SG_HoldStart",
			Player = { "Wait, why? Where are you going?", "What's the hurry?" },
			Replies = {
				"{Someone}'s goat is in my garden again! Please!",
				"The pot's boiling over! Please, {Sir}, quickly!",
			},
		},

		SG_HoldNo = {
			Label = "Find someone else",
			Bond = -2,
			Mood = -4,
			Sets = { "SG_FirstBad", "SG_WouldntHold", "SG_BadMem" },
			Next = "Chat",
			Player = { "Find someone else.", "I'm not a shelf." },
			Replies = {
				"*looks around frantically* Fine! Fine! *runs off still holding it*",
				"Hmph! I'll remember that, {Sir}!",
			},
		},

		SG_HoldBit = {
			Label = "It bit me",
			Bond = 5,
			Sets = { "SG_FirstGood", "SG_HeldIt", "SG_Mem" },
			Next = "Chat",
			Player = { "It bit me. Twice.", "*hands it back* It has opinions." },
			Replies = {
				"*laughs* It bites everyone! Means it likes you. Sort of. Thank you, {Sir}.",
				"Oh no, I'm sorry! Let me see. ...You'll live. Thank you, truly.",
			},
		},

		SG_HoldAsk = {
			Label = "What was the rush?",
			Bond = 4,
			Sets = { "SG_FirstGood", "SG_HeldIt", "SG_Mem" },
			Next = "Chat",
			Player = { "What was the rush?", "Everything all right?" },
			Replies = {
				{ Text = "{Someone}'s goat. In my garden. Again. Third time this month!", More = { "One day I'll cook that goat. Don't tell {Someone}. Thank you, {Sir}." } },
			},
		},

		SG_HoldGlad = {
			Label = "Glad to help",
			Bond = 5,
			Sets = { "SG_FirstGood", "SG_HeldIt", "SG_Mem" },
			Next = "Chat",
			Player = { "Glad to help.", "Any time." },
			Replies = {
				"Strangers don't usually help. You've a good heart, {Sir}. I'm {N}.",
				"I'll remember this. Come by {N.Workplace} if you ever need anything.",
			},
		},

		-- A runaway hen
		SG_HenDive = {
			Label = "Dive for her",
			Bond = 6,
			Mood = 8,
			Sets = { "SG_FirstGood", "SG_HenCatcher", "SG_Mem" },
			Next = "SG_HenAfter",
			Player = { "*dives* Got... no... GOT her!", "*lunges, slips, grabs a leg*" },
			Replies = {
				"*claps* You got her! You've feathers in your hair, but you got her!",
				"*bursts out laughing* Oh, your face! You're in the mud! But she's caught!",
			},
		},

		SG_HenSlow = {
			Label = "Corner her slowly",
			Bond = 6,
			Mood = 5,
			Sets = { "SG_FirstGood", "SG_HenCatcher", "SG_Mem" },
			Next = "SG_HenAfter",
			Player = { "*crouches, arms wide, edges closer*", "Easy, bird... easy..." },
			Replies = {
				{ Text = "*the hen stops, tilts her head, walks into your hands* ...How?!", More = { "She has never once let ME catch her like that." } },
			},
		},

		SG_HenSword = {
			Label = "Draw on her",
			Once = "SG_HenSword",
			Mood = -3,
			Next = "SG_HenStart",
			Player = { "*reaches for the hilt*", "Stand back. I'll handle this." },
			Replies = {
				"Don't you DARE cut my hen! Catch her, don't kill her!",
				"No! No swords! She's family! Well... she's eggs!",
			},
		},

		SG_HenNo = {
			Label = "Not my hen",
			Bond = -2,
			Mood = -4,
			Sets = { "SG_FirstBad", "SG_HenLost", "SG_BadMem" },
			Next = "Chat",
			Player = { "Not my hen.", "I don't chase chickens." },
			Replies = {
				"*runs past you after the hen* Thanks for nothing!",
				"*watches the hen vanish into the reeds* ...She's gone. Lovely.",
			},
		},

		SG_HenApples = {
			Label = "Anything to eat?",
			Bond = 1,
			Give = { Item = "Apple", Count = 2 },
			Next = "Chat",
			Player = { "Chasing hens makes one hungry.", "I'd not say no to a bite." },
			Replies = { "Ha! No eggs, she won't lay today. Take these apples instead!" },
		},

		SG_HenName = {
			Label = "What's her name?",
			Trust = 2,
			Bond = 2,
			Next = "Chat",
			Player = { "Does she have a name?", "What do you call her?" },
			Replies = {
				"Lady Okiku. She rules the yard. And I'm {N}, her servant, it seems.",
				"Ume. Older than half the village children, and twice as stubborn. I'm {N}.",
			},
		},

		SG_HenNothing = {
			Label = "Glad to help",
			Bond = 3,
			Next = "Chat",
			Player = { "Glad I could help.", "Keep a better eye on her." },
			Replies = { "You're a strange one, {Sir}. Swords and hens. I like you." },
		},

		-- Shelter from the rain or snow
		SG_ShelterThank = {
			Label = "Thank you",
			Trust = 2,
			Mood = 4,
			Next = "SG_ShelterTalk",
			Player = { "*steps under the eaves* Thank you.", "Kind of you. I'm soaked through." },
			Replies = {
				{ Text = "*shuffles over* There. They say weather finds swordsmen first.", When = { Nature = AnyNature } },
				{ Text = "*nods, makes room*", When = { Nature = { "Stoic" } } },
				{ Text = "Stand close, it's warmer. Now: where were you headed? Who are you? Everything.", When = { Nature = { "Gossip" } } },
				{ Text = "I-it's nothing. There's room. Plenty of room...", When = { Nature = { "Timid", "Coward" } } },
			},
		},

		SG_ShelterRefuse = {
			Label = "I don't mind it",
			Next = "Chat",
			Player = { "I don't mind a little weather.", "I'm wet already. Thank you, though." },
			Replies = { "Suit yourself. Swordsmen and their pride.", "As you like. The offer stands." },
		},

		SG_ShelterStory = {
			Label = "Tell a road story",
			Bond = 4,
			Sets = { "SG_FirstGood", "SG_SharedRain", "SG_Mem" },
			Next = "Chat",
			Player = { "Let me tell you about a ferryman who wouldn't take my coin...", "Once, up north, the snow was so deep I slept in a temple bell." },
			Replies = {
				{ Text = "*laughs* Go on! ...Ha! You tell it well, {Sir}. Better than the weather, at least.", More = { "Come back on a dry day. I'll have tea, and you'll have another story." } },
			},
		},

		SG_ShelterQuiet = {
			Label = "Listen to it fall",
			Bond = 3,
			Sets = { "SG_FirstGood", "SG_SharedRain", "SG_Mem" },
			Next = "Chat",
			Player = { "*stands quietly, watching it fall*", "*says nothing, and listens*" },
			Replies = {
				{ Text = "*after a while* ...It's nice, isn't it. Nobody stands quiet with me anymore.", More = { "Thank you, {Sir}. Strange thing to thank someone for." } },
			},
		},

		SG_ShelterGo = {
			Label = "I'll go on",
			Next = "Chat",
			Player = { "It's easing. I'll go on.", "I should keep moving." },
			Replies = { "Mind the puddles, {Sir}.", "Go well. Come back when it's dry." },
		},

		-- A guard asking for the travel pass
		SG_PassShow = {
			Label = "Show your pass",
			Trust = 2,
			Bond = 3,
			Sets = { "SG_FirstGood", "SG_PassShown", "SG_Mem" },
			Next = "SG_PassAsk",
			Player = { "*hands over a creased pass*", "*unfolds the pass* Stamped at the last barrier." },
			Replies = {
				{ Text = "*reads it slowly* Hm. In order. Barely. The seal's smudged.", More = { "And where are you headed, then?" } },
				{ Text = "*holds it to the light* ...Fine. Who travels with a pass these days? Honest folk, I suppose.", More = { "Your business in the village?" } },
			},
		},

		SG_PassLost = {
			Label = "I lost it",
			Trust = -1,
			Next = "SG_PassAsk",
			Player = { "Lost it at the river crossing.", "Stolen, with my bundle." },
			Replies = {
				{ Text = "Lost. Of course. Everyone loses theirs right before they reach me.", More = { "I'll let it go. This once. What's your business here?" } },
			},
		},

		SG_PassBribe = {
			Label = "Slip a coin",
			Spend = 15,
			Mood = 4,
			Sets = { "SG_FirstGood", "SG_Bribed", "SG_Mem" },
			Next = "Chat",
			Player = { "*presses a coin into the guard's palm* Perhaps this will do.", "*a coin changes hands* My pass is in here somewhere." },
			Replies = {
				{ Text = "*the coin vanishes* Papers look fine to me. Move along.", When = { Nature = AnyNature } },
				{ Text = "*stares at the coin, then pockets it* You were never here. And you didn't do that.", When = { Nature = { "Proud" } } },
				{ Text = "*pockets it without a word, and looks away*", When = { Nature = { "Stoic" } } },
				{ Text = "Bribing the Shinsengumi? *pockets it* ...Bold. Go, before I change my mind.", When = { Nature = { "Brave" } } },
				{ Text = "*glances around, takes it quickly* G-go on. Quickly.", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		SG_PassRefuse = {
			Label = "I need no pass",
			Trust = -3,
			Mood = -6,
			Stress = 10,
			Sets = { "SG_FirstBad", "SG_PassRefused", "SG_BadMem" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "My sword is my pass.", "I don't carry papers for village guards." },
			Replies = {
				"Your sword is a reason to throw you in the cells. I'll be watching you.",
				"Brave words. Say them to {Magistrate}, if you like.",
			},
		},

		SG_PassWork = {
			Label = "Looking for work",
			Bond = 2,
			Sets = { "SG_FirstGood" },
			Next = "Chat",
			Player = { "Looking for honest work.", "Work, if there's any." },
			Replies = {
				{ Text = "Then help folk here, and they'll help you back. That's how it goes.", More = { "{Headman} hires hands at harvest. Stay out of trouble till then." } },
			},
		},

		SG_PassBandits = {
			Label = "Hunting bandits",
			Bond = 3,
			Sets = { "SG_FirstGood", "SG_PassHunter", "SG_Mem" },
			Next = "Chat",
			Player = { "Bandits. I heard there's a price on them.", "Hunting the ones on the north road." },
			Replies = {
				"Bandits? Then you'll find us grateful. Bring proof to the post, not heads in the street.",
				"Good. We're too few to chase them. Don't make me regret letting you in.",
			},
		},

		SG_PassPeace = {
			Label = "Passing in peace",
			Trust = 1,
			Next = "Chat",
			Player = { "Passing through. In peace.", "Rest, then the road." },
			Replies = { "Keep it peaceful, and we'll get along.", "Good. Then don't stay long." },
		},

		-- The next meeting: remembering the first
		SG_Remember = {
			Label = "Remember me?",
			Show = { Flag = "SG_FirstGood", Untold = "OpenerSG_BackGood" },
			Once = "SG_Remember",
			Trust = 1,
			Next = "SG_Recall",
			Player = { "Do you remember me?", "We met before, didn't we?" },
			Replies = GoodMemories,
		},

		SG_MakeAmends = {
			Label = "About last time...",
			Show = { Flag = "SG_FirstBad" },
			Next = "SG_Amends",
			Player = { "About the last time we spoke...", "I haven't forgotten how we met." },
			Replies = BadMemories,
		},

		SG_SonHonest = {
			Label = "No word yet",
			Show = { Flag = "SG_SonPromise" },
			Once = "SG_SonHonest",
			Bond = 3,
			Next = "Chat",
			Player = { "No word of your son yet. I'm still asking.", "I've asked at two post stations. Nothing yet." },
			Replies = {
				"*nods* Thank you for asking at all. Most forget by the next village.",
				"Still asking... *smiles* Then he's not forgotten. That's something.",
			},
		},

		SG_SonConfess = {
			Label = "I never saw him",
			Show = { Flag = "SG_SonLie" },
			Bond = -2,
			Mood = -8,
			Clears = { "SG_SonLie" },
			Sets = { "SG_SonTruth" },
			Next = "Chat",
			Player = { "Forgive me. I never saw your son. I said it to ease you.", "I lied about your son. I'm sorry." },
			Replies = {
				{ Text = "*goes very still* ...You lied to me.", More = { "...But you came back to say so. That's more than most would. Thank you. I think." } },
			},
		},

		SG_RecallGossip = {
			Label = "Got a secret for me?",
			Show = { Flag = "SG_GossipPact" },
			Action = "Rumor",
			Next = "NewsFollow",
			Branches = {
				Enough = { "That's all I've got today. Come back tomorrow, I'll have more." },
			},
			Player = { "You said you'd saved one for me.", "Well? What's the secret?" },
			Replies = { "Nothing new, sadly. A dull week." },
		},

		SG_RecallWarm = {
			Label = "Good to see you",
			Trust = 2,
			Mood = 4,
			Bond = 2,
			Next = "Chat",
			Player = { "I remember. Good to see you again.", "Of course I remember. How have you been?" },
			Replies = {
				{ Text = "You remembered me? Oh... that's... thank you, {Sir}.", When = { Nature = { "Meek" } } },
				{ Text = "Naturally you'd remember. I'm memorable.", When = { Nature = { "Proud" } } },
				{ Text = "Of course you do! Now stand still, I've news.", When = { Nature = { "Gossip" } } },
				{ Text = "*nods* Good.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Good. Then we're friends now, like it or not.", When = { Nature = { "Brave" } } },
				{ Text = "You... remember me? I hope that's a good thing.", When = { Nature = { "Coward" } } },
				{ Text = "Y-you remembered... *smiles at the ground*", When = { Nature = { "Timid" } } },
				{ Text = "I said a prayer for your burned village, {Sir}. I hope that's all right.", When = { Flag = "SG_HomeAshes" } },
				{ Text = "Have you found him yet? The one you hunt?", When = { Flag = "SG_WhyHunt" } },
				{ Text = "I asked {Someone} about the sea after you left. He'd never seen it either.", When = { Flag = "SG_HomeSea" } },
				{ Text = "Six years sweeping floors! I told the children. Now they sweep. You're a hero.", When = { Flag = "SG_SchoolDojo" } },
			},
		},

		SG_AmendsSorry = {
			Label = "I was wrong",
			Bond = 5,
			Mood = 6,
			Clears = { "SG_FirstBad" },
			Sets = { "SG_FirstGood", "SG_MadeAmends", "SG_Mem" },
			Next = "Chat",
			Player = { "I was rude the last time. I'm sorry for it.", "I've thought about how I spoke to you. Forgive me." },
			Replies = {
				{ Text = "An apology. Hm. Late, but properly made. Accepted.", When = { Nature = { "Proud" } } },
				{ Text = "...Accepted.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh! Well! Now I have to tell everyone you apologized. Twice the talk.", When = { Nature = { "Gossip" } } },
				{ Text = "Ha! Takes a spine to say that. Fine. We start over.", When = { Nature = { "Brave" } } },
				{ Text = "Oh, please, {Sir}, there's no need! ...But thank you.", When = { Nature = { "Meek" } } },
				{ Text = "Y-you don't have to... but... thank you.", When = { Nature = { "Timid" } } },
				{ Text = "You're... not angry? Oh, thank the kami. Yes, yes, forgiven!", When = { Nature = { "Coward" } } },
				{ Text = "...Fine. But next pilgrimage, you're carrying the rice balls.", When = { Flag = "SG_FakeGuide" } },
				{ Text = "*softens* ...He's still my concern. But thank you for coming back to say it.", When = { Flag = "SG_SnubbedSon" } },
			},
		},

		SG_AmendsGift = {
			Label = "Let me make it right",
			Spend = 10,
			Bond = 7,
			Mood = 8,
			Clears = { "SG_FirstBad" },
			Sets = { "SG_FirstGood", "SG_MadeAmends", "SG_Mem" },
			Next = "Chat",
			Player = { "*offers coin* Let me make it right, at least a little.", "*holds out a few coins* For the trouble I caused." },
			Replies = {
				"*hesitates, then takes it* ...It doesn't buy the words back. But it helps. Thank you.",
				"*looks at the coins, then at you* ...All right. We'll call it settled.",
			},
		},

		SG_AmendsShrug = {
			Label = "I meant it",
			Bond = -4,
			Mood = -6,
			Stress = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I meant every word.", "Still sulking over that?" },
			Replies = { "Then we've nothing more to say.", "Hmph. Then I meant mine, too." },
		},

		SG_AmendsLeave = {
			Label = "Say nothing",
			Next = "Chat",
			Player = { "*says nothing*", "...Hm." },
			Replies = { "Nothing to say? Fine.", "*looks away*" },
		},

		-- Telling the NPC about oneself
		SG_AboutMe = {
			Label = "About me",
			Show = { Standing = { "Stranger", "Acquaintance", "Friend" } },
			Next = "SG_Self",
			Player = { "Fair's fair. You don't know me. Let me fix that.", "I've asked about you. Let me tell you of me.", "You've no reason to trust a stranger. Ask me something." },
			Replies = {
				{ Text = "Hm. All right, {Sir}. Who are you, under the road dust?", When = { Role = Villager, Nature = AnyNature } },
				{ Text = "Finally, some manners. Go on, then.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Oh, yes! Everything. Start at the beginning.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Mm. Speak.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "O-oh. You want to tell me things? All right...", When = { Role = Villager, Nature = { "Coward" } } },
				{ Text = "Oh... um... yes, please, {Sir}.", When = { Role = Villager, Nature = { "Timid" } } },
				{ Text = "I'd be honored to listen, {Sir}.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "Good! A stranger who talks is half a friend.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Talk, then. I'll decide what I believe.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "The Shinsengumi likes to know who walks its streets. Go on.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		SG_SelfHome = {
			Label = "Where I come from",
			Show = { NoFlag = "SG_ToldHome" },
			Menu = true,
			Next = "SG_SelfHomeQ",
			Player = {},
			Replies = {},
		},

		SG_SelfSchool = {
			Label = "Who taught me",
			Show = { NoFlag = "SG_ToldSchool" },
			Menu = true,
			Next = "SG_SelfSchoolQ",
			Player = {},
			Replies = {},
		},

		SG_SelfWhy = {
			Label = "Why I travel",
			Show = { NoFlag = "SG_ToldWhy" },
			Menu = true,
			Next = "SG_SelfWhyQ",
			Player = {},
			Replies = {},
		},

		SG_HomeSea = {
			Label = "A fishing village",
			Bond = 2,
			Sets = { "SG_ToldHome", "SG_SharedSelf", "SG_HomeSea" },
			Next = "Personal",
			Player = { "A fishing village on the coast. I grew up gutting mackerel.", "By the sea. I still wake up missing the gulls." },
			Replies = {
				{ Text = "A fisher's child! Then the river's nothing to you. Still, you're welcome at my nets.", When = { Job = { "fisherman" } } },
				{ Text = "The sea! I've only seen it once. Is it true it never stops moving?", When = { Job = { "ferryman", "porter" } } },
				{ Text = "The sea... I've never seen it. Is it as big as they say?", When = { Nature = AnyNature } },
				{ Text = "That explains the way you squint at the horizon, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "The sea! Ever see a ningyo? {Woman} swears she ate one once.", When = { Nature = { "Gossip" } } },
				{ Text = "Salt and wind. A good place to grow up hard.", When = { Nature = { "Stoic" } } },
				{ Text = "Fisher folk. Hm. Honest work, at least.", When = { Nature = { "Proud" } } },
			},
		},

		SG_HomeCastle = {
			Label = "A castle town",
			Bond = 1,
			Sets = { "SG_ToldHome", "SG_SharedSelf", "SG_HomeCastle" },
			Next = "Personal",
			Player = { "A castle town. Too many people, too few manners.", "I grew up under a castle's walls, in the merchants' quarter." },
			Replies = {
				{ Text = "A town child! You must find us very slow, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Castle folk always think they're better. Do you?", When = { Nature = { "Proud" } } },
				{ Text = "Did you ever see the lord? What does he eat? Do the ladies really blacken their teeth?", When = { Nature = { "Gossip" } } },
				{ Text = "Oh, a town... we must seem so plain to you.", When = { Nature = { "Meek" } } },
				{ Text = "Town-bred, but you've road on your sandals. Good.", When = { Nature = { "Brave" } } },
				{ Text = "Towns have more thieves, they say. Were you... no. Never mind.", When = { Nature = { "Coward" } } },
			},
		},

		SG_HomeAshes = {
			Label = "A village that burned",
			Bond = 4,
			Mood = -2,
			Sets = { "SG_ToldHome", "SG_SharedSelf", "SG_HomeAshes" },
			Next = "Personal",
			Player = { "A village much like this one. Bandits burned it when I was small.", "Nowhere, now. It burned." },
			Replies = {
				{ Text = "*quiet* ...I'm sorry, {Sir}. Then every village must look a little like home.", When = { Nature = AnyNature } },
				{ Text = "Burned... May the kami keep your people. I'll say a prayer for them.", When = { Nature = AnyNature } },
				{ Text = "*lowers eyes* ...Then I spoke too sharply before. Forgive me.", When = { Nature = { "Proud" } } },
				{ Text = "...Then you know what a place like this is worth.", When = { Nature = { "Stoic" } } },
				{ Text = "Then I understand the sword. If they ever come here, I'll stand beside you.", When = { Nature = { "Brave" } } },
				{ Text = "*for once, says nothing for a long moment* ...I'm sorry.", When = { Nature = { "Gossip" } } },
				{ Text = "B-bandits... *glances toward the road* ...I'm so sorry, {Sir}.", When = { Nature = { "Coward" } } },
			},
		},

		SG_SchoolFather = {
			Label = "My family taught me",
			Bond = 2,
			Sets = { "SG_ToldSchool", "SG_SharedSelf", "SG_SchoolFather" },
			Next = "Personal",
			Player = { "My father, in the yard behind our house. With a stick, mostly.", "My grandfather. He beat the stance into me." },
			Replies = {
				{ Text = "A family style. Good. Lineage matters, whatever the young say.", When = { Nature = { "Proud" } } },
				{ Text = "Taught by blood! Then you fight for more than coin.", When = { Nature = { "Brave" } } },
				{ Text = "Your family must be proud of you, {Sir}.", When = { Nature = { "Meek" } } },
				{ Text = "Family teaches best.", When = { Nature = { "Stoic" } } },
				{ Text = "With a stick! Mine used a ladle. Same idea.", When = { Nature = { "Gossip" } } },
				{ Text = "Th-that sounds... painful. And... nice?", When = { Nature = { "Timid" } } },
				{ Text = "He must have been very fierce... he's not coming here too, is he?", When = { Nature = { "Coward" } } },
			},
		},

		SG_SchoolDojo = {
			Label = "A dojo in town",
			Bond = 1,
			Sets = { "SG_ToldSchool", "SG_SharedSelf", "SG_SchoolDojo" },
			Next = "Personal",
			Player = { "A dojo in Kyoto. Six years of sweeping floors before I held steel.", "A proper school. They made me carry water for two winters first." },
			Replies = {
				{ Text = "A real school! No wonder you stand like that, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "Proper training. Not like those ronin who learn from fistfights.", When = { Nature = { "Proud" } } },
				{ Text = "Sweeping floors! That's where the real lesson is, I've heard.", When = { Nature = { "Brave" } } },
				{ Text = "All that sweeping? I'd have run off in a week. Probably with the broom.", When = { Nature = { "Gossip" } } },
				{ Text = "Patience first. Good.", When = { Nature = { "Stoic" } } },
			},
		},

		SG_SchoolRoadBold = {
			Label = "The road taught me",
			Show = { Nature = { "Brave", "Stoic" } },
			Bond = 3,
			Sets = { "SG_ToldSchool", "SG_SharedSelf", "SG_SchoolRoad" },
			Next = "Personal",
			Player = { "No school. The road taught me. Every scar is a lesson.", "Bandits taught me. The ones who lived taught me most." },
			Replies = {
				{ Text = "The road! The hardest master there is. I respect that.", When = { Nature = { "Brave" } } },
				{ Text = "The road doesn't lie. A good teacher.", When = { Nature = { "Stoic" } } },
			},
		},

		SG_SchoolRoadMild = {
			Label = "The road taught me",
			Show = { Nature = { "Coward", "Timid", "Meek", "Gossip", "Proud" } },
			Bond = -1,
			Sets = { "SG_ToldSchool", "SG_SharedSelf", "SG_SchoolRoad" },
			Next = "Personal",
			Player = { "No school. The road taught me. Every scar is a lesson.", "Bandits taught me. The ones who lived taught me most." },
			Replies = {
				{ Text = "No school at all? A brawler with a good sword, then.", When = { Nature = { "Proud" } } },
				{ Text = "B-bandits taught you? ...I'll just stand over here.", When = { Nature = { "Coward" } } },
				{ Text = "Oh... that sounds... frightening, {Sir}.", When = { Nature = { "Timid" } } },
				{ Text = "You've suffered much, then. I'm sorry.", When = { Nature = { "Meek" } } },
				{ Text = "Bandits! Did you learn their secret signs? They must have secret signs.", When = { Nature = { "Gossip" } } },
			},
		},

		SG_WhyHuntBold = {
			Label = "Hunting someone",
			Show = { Nature = { "Brave", "Proud", "Stoic", "Gossip" } },
			Bond = 3,
			Sets = { "SG_ToldWhy", "SG_SharedSelf", "SG_WhyHunt" },
			Next = "Personal",
			Player = { "I hunt the one who killed my teacher. I'll know that face.", "There's a debt of blood. I mean to collect it." },
			Replies = {
				{ Text = "A debt of blood. Then may your blade be quick and your road short.", When = { Nature = { "Brave" } } },
				{ Text = "Vengeance is a proper thing, done properly. Don't shame your teacher.", When = { Nature = { "Proud" } } },
				{ Text = "*nods* Go carefully. Hate makes the hand shake.", When = { Nature = { "Stoic" } } },
				{ Text = "A vendetta! What do they look like? I know everyone who passes through!", When = { Nature = { "Gossip" } } },
			},
		},

		SG_WhyHuntMild = {
			Label = "Hunting someone",
			Show = { Nature = { "Coward", "Timid", "Meek" } },
			Bond = -2,
			Sets = { "SG_ToldWhy", "SG_SharedSelf", "SG_WhyHunt" },
			Next = "Personal",
			Player = { "I hunt the one who killed my teacher. I'll know that face.", "There's a debt of blood. I mean to collect it." },
			Replies = {
				{ Text = "V-vengeance? Here? Please don't let them be here...", When = { Nature = { "Coward" } } },
				{ Text = "Oh... I... I hope you find peace, {Sir}. Somehow.", When = { Nature = { "Timid" } } },
				{ Text = "Hatred is heavy to carry so far, {Sir}. I'll pray it grows lighter.", When = { Nature = { "Meek" } } },
			},
		},

		SG_WhyAtone = {
			Label = "To atone",
			Bond = 3,
			Sets = { "SG_ToldWhy", "SG_SharedSelf", "SG_WhyAtone" },
			Next = "Personal",
			Player = { "I did something I can't undo. I'm walking until it feels smaller.", "To atone. Don't ask for what." },
			Replies = {
				{ Text = "*quiet* Then I won't ask. The road is a good place for that, they say.", When = { Nature = AnyNature } },
				{ Text = "We all carry something, {Sir}. I hope yours grows light.", When = { Nature = { "Meek" } } },
				{ Text = "Atonement. Hm. At least you know you owe it. Many don't.", When = { Nature = { "Proud" } } },
				{ Text = "Oh, I'm dying to ask. ...But I won't. See? I can be good.", When = { Nature = { "Gossip" } } },
				{ Text = "S-something you can't undo... I won't ask. I truly won't.", When = { Nature = { "Coward" } } },
				{ Text = "Then do good here, and it'll count for something.", When = { Nature = { "Brave" } } },
				{ Text = "Walk, then. It helps.", When = { Nature = { "Stoic" } } },
			},
		},

		SG_WhySee = {
			Label = "To see the land",
			Trust = 2,
			Bond = 1,
			Sets = { "SG_ToldWhy", "SG_SharedSelf", "SG_WhySee" },
			Next = "Personal",
			Player = { "To see the land before I'm too old to walk it.", "Every village has one good thing in it. I go looking." },
			Replies = {
				{ Text = "Then look well, {Sir}. Ours is the persimmons in autumn.", When = { Nature = AnyNature } },
				{ Text = "One good thing! Ours is me, obviously.", When = { Nature = { "Gossip" } } },
				{ Text = "Then you've found the best village in the province. Look your fill.", When = { Nature = { "Proud" } } },
				{ Text = "Mm. The river at dawn. That's ours.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Then stay a while, there's more than one here.", When = { Nature = { "Brave" } } },
				{ Text = "Oh, I hope you find something here worth the walk, {Sir}.", When = { Nature = { "Meek" } } },
				{ Text = "Only looking? No trouble? Oh, good. Look all you like!", When = { Nature = { "Coward" } } },
				{ Text = "The... the cherry trees by the shrine. In spring. If you like.", When = { Nature = { "Timid" } } },
			},
		},

		SG_YourTurn = {
			Label = "Your turn now",
			Show = { Flag = "SG_SharedSelf" },
			Once = "SG_YourTurn",
			Trust = 2,
			Bond = 4,
			Next = "Personal",
			Player = { "I've told you of me. Your turn.", "Now you know me a little. Tell me of you." },
			Replies = {
				{ Text = "All right... I've never left the village. Not once. The road frightens me.", When = { Role = Villager, Nature = { "Coward" } }, More = { "But I listen to travelers. You've just given me something to dream about." } },
				{ Text = "I... I write poems. Bad ones. I bury them under the persimmon tree.", When = { Role = Villager, Nature = { "Timid" } }, More = { "Nobody knows that. Please don't laugh." } },
				{ Text = "My {N.Mother} wanted me to marry into the town. I stayed for the paddies.", When = { Role = Villager, Nature = { "Meek" } }, More = { "Some nights I wonder. Most nights I don't. That's enough, I think." } },
				{ Text = "Me? An open book! ...Except I once said {Headman}'s dog could talk.", When = { Role = Villager, Nature = { "Gossip" } }, More = { "Half the village still believes it. Nobody knows it was me. Until now." } },
				{ Text = "...My {N.Brother} went to war for our lord. He came back quiet.", When = { Role = Villager, Nature = { "Stoic" } }, More = { "I learned it from him. Quiet. That's all there is." } },
				{ Text = "My family carved the shrine's guardian lions. We don't forget names.", When = { Role = Villager, Nature = { "Proud" } }, More = { "Now yours is one we won't forget. Count that an honor." } },
				{ Text = "I wanted swords like yours. My {N.Father} broke my wooden one over his knee.", When = { Role = Villager, Nature = { "Brave" } }, More = { "Said one fool with a blade per family was enough. *grins* I think he meant himself." } },
				{ Text = "I joined the Shinsengumi because my {N.Father} did. I stay because someone has to.", When = { Role = Guard, Nature = AnyNature }, More = { "Don't tell the others I said that. I've a reputation for not caring." } },
			},
		},
	},

	Openers = {
		{
			Id = "SG_Sword",
			When = Fresh({ Recall = { "None" }, Role = Villager, Nature = { "Stoic", "Proud", "Gossip", "Brave" }, Met = false }),
			Lines = {
				{ Text = "*eyes your swords* That steel has seen use, {Sir}. Whose blood is on it?", When = { Nature = AnyNature } },
				{ Text = "Two swords and road dust. One like you came last spring. Left with our rice.", When = { Nature = AnyNature } },
				{ Text = "Is that a real sword? Has it cut anyone? It has. I can tell by the scabbard.", When = { Nature = { "Gossip" } } },
				{ Text = "*stares at your hilt* ...That blade. Used?", When = { Nature = { "Stoic" } } },
			},
			Node = "SG_SwordStart",
		},
		{
			Id = "SG_Quiz",
			When = Fresh({ Recall = { "None" }, Role = Villager, Nature = { "Gossip" }, Met = false }),
			Lines = {
				{ Text = "A swordsman! Where from? Is it far? Seen the capital? Is that blade real?", More = { "Sorry. Sorry! I always do this. One at a time. ...Is it real, though?" } },
				"Wait, don't go! Are you a ronin? A spy? A lord in disguise? I won't tell. Much.",
				"You're new! I know every face here and yours isn't one. So: who, why, how long?",
			},
			Node = "SG_QuizStart",
		},
		{
			Id = "SG_Master",
			When = Fresh({ Recall = { "None" }, Role = Villager, Nature = { "Proud" }, Met = false }),
			Lines = {
				"You. Who taught you to wear your swords like that? Name your master.",
				"Hm. Your stance is sloppy. What school taught you to stand like a scarecrow?",
				"My grandfather fought at a castle siege. He'd have asked who your teacher was. So: who?",
			},
			Node = "SG_MasterStart",
		},
		{
			Id = "SG_Stare",
			When = Fresh({ Recall = { "None" }, Role = Villager, Nature = { "Meek", "Timid" } }),
			Lines = {
				{ Text = "Oh! Forgive me, {Sir}, I was staring. We don't see swords like yours here.", When = { Nature = { "Meek" } } },
				{ Text = "*bows* Forgive my rudeness, {Sir}. My eyes went to your sword on their own.", When = { Nature = { "Meek" } } },
				{ Text = "I-I wasn't staring! ...I was. Forgive me, {Sir}.", When = { Nature = { "Timid" } } },
				{ Text = "*quickly looks away, then back* S-sorry. It's just... your sword.", When = { Nature = { "Timid" } } },
			},
			Node = "SG_StareStart",
		},
		{
			Id = "SG_Bandit",
			When = Fresh({ Recall = { "None" }, Role = Villager, Nature = { "Brave" } }),
			Lines = {
				"Stop there, {Sir}. Bandits came through last month with swords like yours. Prove you're not one.",
				"Hold. Before you walk any deeper into our village, tell me why I shouldn't call the Shinsengumi.",
				"*plants a hoe in the dirt* Robbed twice this year. You'll pardon me if I ask what you are.",
			},
			Node = "SG_BanditStart",
		},
		{
			Id = "SG_Purse",
			When = Fresh({ Recall = { "None" }, Role = Villager, Nature = { "Coward" } }),
			Lines = {
				"*clutches purse to chest* I-I've nothing! A few Tetsu, that's all, {Sir}!",
				"*hides something behind back* {GoodDay}! Nothing here! Just... my hands!",
				"P-please, I've children! ...Well, I will have. Someday. Please!",
			},
			Node = "SG_PurseStart",
		},
		{
			Id = "SG_Son",
			When = Fresh({ Role = Villager, Gender = { "Female" } }),
			Lines = {
				{ Text = "{Sir}! You came by the highway? Did you pass a boy of fifteen, hat too big for him?", More = { "My {N.Son}. He went to Kyoto at New Year to find work. No letter since." } },
				{ Text = "Forgive me, {Sir}, you've come from the road. Did you meet a boy called {N.Son}?", More = { "Thin. Laughs too loud. He left before the planting and promised to write." } },
			},
			Node = "SG_SonStart",
			Chance = 0.7,
		},
		{
			Id = "SG_Guide",
			When = Fresh({ Recall = { "None" }, Role = Villager, Met = false }),
			Lines = {
				"At last! You're the guide {Priest} promised? We leave for the mountain shrine at dawn, yes?",
				"Oh! You must be the guide for the pilgrimage. You're late. And... more armed than I expected.",
			},
			Node = "SG_GuideStart",
			Chance = 0.6,
		},
		{
			Id = "SG_Cart",
			When = Fresh({ Role = Villager, Time = { "Morning", "Day", "Evening" } }),
			Lines = {
				"{Sir}! Could you lend a back? My cart's sunk to the axle and the ox won't pull.",
				{ Text = "This mud! {Sir}, please, the wheel's stuck and the rice will spoil in the wet!", When = { Weather = { "Rain" } } },
				{ Text = "I don't ask strangers for help. But this wheel won't move and you look strong. Well?", When = { Nature = { "Proud" } } },
				{ Text = "*grunting at a stuck wheel* ...Hands. Need two more.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh! Er... {Sir}, if it's no trouble, if you're not busy, if... the wheel...", When = { Nature = { "Coward", "Timid" } } },
			},
			Node = "SG_CartStart",
		},
		{
			Id = "SG_Hold",
			When = Fresh({ Role = Villager, Time = { "Morning", "Day" } }),
			Lines = {
				"Quick, {Sir}, hold this hen! Don't let go, she bites! I'll be right back!",
				"Hold this basket, {Sir}! Just a moment, the pot's boiling over!",
				{ Text = "Hold this tray, {Sir}! Carefully! Those silkworms are worth more than me!", When = { Job = { "silk farmer" } } },
				{ Text = "{Sir}! Hold this eel, quick! Don't squeeze!", When = { Job = { "fisherman" } } },
				{ Text = "Hold this tray? Please! Don't spill, {Okami} counts every cup!", When = { Job = { "teahouse maid", "cook" } } },
				{ Text = "Hold this pot, {Sir}! It's still wet, mind your thumbs!", When = { Job = { "potter" } } },
				{ Text = "Hold this lantern frame, {Sir}! Gently, the paper's still drying!", When = { Job = { "lantern maker", "umbrella maker" } } },
			},
			Node = "SG_HoldStart",
		},
		{
			Id = "SG_Hen",
			When = Fresh({ Role = Villager, Time = { "Morning", "Day" } }),
			Lines = {
				"My hen! Catch her, {Sir}! She's heading for the road!",
				"{Sir}! Don't move! There's a hen behind you, and she's the only one that lays!",
				{ Text = "Stop that hen! {Sir}, please! The fox will have her by nightfall!", When = { Time = { "Day" } } },
			},
			Node = "SG_HenStart",
		},
		{
			Id = "SG_Shelter",
			When = Fresh({ Role = Villager, Weather = { "Rain", "Snow" } }),
			Lines = {
				{ Text = "{Sir}! You're soaked. Come under the eaves, there's room for two.", When = { Weather = { "Rain" } } },
				{ Text = "Out of the rain, {Sir}, quickly! It's no weather for walking.", When = { Weather = { "Rain" } } },
				{ Text = "Come in from the snow, {Sir}, before your fingers fall off. Stand by the brazier.", When = { Weather = { "Snow" } } },
			},
			Node = "SG_ShelterStart",
		},
		{
			Id = "SG_Pass",
			When = Fresh({ Recall = { "None" }, Role = Guard, Met = false }),
			Lines = {
				"Halt. Travel pass, swordsman. No one walks these roads without papers.",
				"You. New face, two swords. Let me see your pass.",
				{ Text = "After dark and armed. Your pass, now, or you sleep in the cells.", When = { Time = { "Evening", "Night" } } },
			},
			Node = "SG_PassStart",
		},

		-- The next meeting
		{
			Id = "SG_BackGood",
			When = { Flag = "SG_FirstGood", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false },
			Lines = GoodMemories,
			Node = "SG_Recall",
		},
		{
			Id = "SG_BackBad",
			When = { Flag = "SG_FirstBad", Standing = { "Stranger", "Disliked", "Acquaintance" }, Wanted = false },
			Lines = BadMemories,
			Node = "SG_Amends",
		},
	},

	Inject = {
		VillagerTalk = { "SG_Remember", "SG_MakeAmends" },
		GuardTalk = { "SG_Remember", "SG_MakeAmends" },
		Personal = { "SG_AboutMe", "SG_YourTurn" },
	},
}

return Pack
