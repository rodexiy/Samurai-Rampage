local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Everyday village life that villagers start on their own as the player walks by: a stuck cart, a
-- cook pushing a taste, a lost child, a letter nobody can read, a fox on the cedar path... Each scene
-- branches on what the player does, and many leave a flag that a later opener of this pack (or an
-- option injected into the base menus) picks up, so the village remembers.

local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Coward = { "Coward" }
local Timid = { "Timid" }
local Meek = { "Meek" }
local Gossip = { "Gossip" }
local Stoic = { "Stoic" }
local Proud = { "Proud" }
local Brave = { "Brave" }
local Shy = { "Coward", "Timid", "Meek" }

local Villager = { "Villager" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Daytime = { "Morning", "Day" }
local Late = { "Evening", "Night" }
local NoFavor = { "None" }

local Nodes: { [string]: { string } } = {}
local Options: { [string]: Dialogue.Option } = {}
local Openers: { Dialogue.Opener } = {}

-- Ways out shared by every scene
Options.VL_Farewell = {
	Label = "Farewell",
	Next = "End",
	Player = { "I'll be on my way.", "Take care of yourself.", "Until next time." },
	Replies = {
		{ Text = "Go safely, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "Mind the road, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "Y-yes. Goodbye, {Sir}.", When = { Nature = Timid } },
		{ Text = "Watch for bandits! And wolves! And... just watch.", When = { Nature = Coward } },
		{ Text = "Come back with news, {Sir}!", When = { Nature = Gossip } },
		{ Text = "*nods*", When = { Nature = Stoic } },
	},
}

Options.VL_AskWork = {
	Label = "Any work for me?",
	Show = { Favor = NoFavor },
	Action = "AskFavor",
	Player = {
		"If there's more that needs doing, I'm here.",
		"Got any real work for a pair of hands?",
		"I could use the work, if you have any.",
	},
	Replies = {},
}

--------------------------------------------------------------------------------------------------
-- A heavy load or a stuck cart
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Load",
	When = { Role = Villager, Standing = Civil, Time = Daytime },
	Node = "VL_LoadStart",
	Chance = 0.8,
	Lines = {
		{ Text = "Hngh... {Sir}, this bale weighs more than my sins. Just to the post? Please?", When = { Job = { "porter" } } },
		{ Text = "{Sir}! The cart's sunk in the paddy ditch, rice sacks and all. A hand?", When = { Job = { "rice farmer" } } },
		{ Text = "This log rolled off the sledge. {Sir}, would you take the other end?", When = { Job = { "woodcutter", "carpenter" } } },
		{ Text = "Charcoal sacks, all down the hill path... {Sir}, your shoulders look idle.", When = { Job = { "charcoal burner" } } },
		{ Text = "A cask of new sake, and the cart's lost a wheel. {Sir}, would you steady it?", When = { Job = { "sake brewer", "cooper" } } },
		{ Text = "The net's full and too heavy to drag alone. Grab a corner, {Sir}?", When = { Job = { "fisherman" } } },
		{ Text = "A whole kiln-load of pots, and the handcart's tipping. {Sir}, quick!", When = { Job = { "potter" } } },
		{ Text = "{Sir}! Please, the cart's stuck in the rut. One good push is all it needs." },
		{ Text = "*straining* Ngh... {Sir}, I hate to ask... but this load..." },
		{ Text = "This mud's swallowed my cart wheel whole! {Sir}, could you push?", When = { Weather = { "Rain" } } },
		{ Text = "The wheel's frozen into the ruts. {Sir}, lend your weight to it?", When = { Weather = { "Snow" } } },
	},
})

Nodes.VL_LoadStart = { "VL_LoadHelp", "VL_LoadTrick", "VL_LoadMock", "VL_LoadLeave" }
Nodes.VL_LoadReload = { "VL_LoadReloadYes", "VL_LoadReloadNo" }
Nodes.VL_LoadAfter = { "VL_LoadAsk", "VL_LoadCoin", "VL_LoadFree", "VL_Farewell" }

Options.VL_LoadHelp = {
	Label = "Lend a hand",
	Mood = 6,
	Bond = 4,
	Sets = { "VL_HelpedLoad" },
	Next = "VL_LoadAfter",
	Player = { "Here, let me take the heavy end.", "On three. One, two...", "*sets a shoulder to it and heaves*" },
	Replies = {
		{ Text = "Th-thank you! I was sure a bandit would come by first and take it all.", When = { Nature = Coward } },
		{ Text = "Oh! You... you didn't have to... th-thank you, {Sir}.", When = { Nature = Timid } },
		{ Text = "A swordsman, carrying my load? I'm ashamed, {Sir}. And grateful.", When = { Nature = Meek } },
		{ Text = "Ha! Wait till {Woman} hears a swordsman did my hauling!", When = { Nature = Gossip } },
		{ Text = "I'd have managed. ...Eventually. Still. My thanks.", When = { Nature = Proud } },
		{ Text = "*grunts with the effort* ...Good. Thank you.", When = { Nature = Stoic } },
		{ Text = "Ha! Now that's a back! You've hauled before, {Sir}.", When = { Nature = Brave } },
		{ Text = "Lighter than air with two! I owe you, {Sir}.", When = { Job = { "porter" } } },
		{ Text = "Not one pot broken! The kami must like you, {Sir}.", When = { Job = { "potter" } } },
	},
}

Options.VL_LoadTrick = {
	Label = "Unload it first",
	Trust = 2,
	Next = "VL_LoadReload",
	Player = { "Take the sacks off first. Then it'll move.", "Lighten it, then lift. Less strain on everyone." },
	Replies = {
		"...Why didn't I think of that? *unloads* Ha! It moves! Now... help me put it all back?",
		"Clever. Look at it roll! Only now it all has to go back on, doesn't it.",
		{ Text = "I've hauled since before you held a sword, — oh. It moved. Now it goes back on.", When = { Nature = Proud } },
		{ Text = "Mm. Sensible. *unloads* ...Now load it back.", When = { Nature = Stoic } },
		{ Text = "S-so simple... I'm so foolish. Would you... help load it again?", When = { Nature = Timid } },
	},
}

Options.VL_LoadReloadYes = {
	Label = "Load it back on",
	Bond = 4,
	Sets = { "VL_HelpedLoad" },
	Next = "VL_LoadAfter",
	Player = { "*hoists the sacks back on one by one*", "Hand them up. I'll stack." },
	Replies = {
		"There! Done in half the time and none of the groaning. Thank you, {Sir}.",
		"Neatly stacked, even. You missed your calling, {Sir}.",
		{ Text = "*breathless* You're stronger than you look. Thank you.", When = { Nature = AnyNature, Standing = { "Stranger" } } },
	},
}

Options.VL_LoadReloadNo = {
	Label = "You'll manage now",
	Mood = -2,
	Next = "Chat",
	Player = { "You'll manage the rest.", "That part's up to you." },
	Replies = {
		"...Right. Of course. Thanks for the idea, at least.",
		"Hmph. Half a favor is still half a favor, I suppose.",
		{ Text = "Of course, {Sir}. You've done more than enough.", When = { Nature = Meek } },
	},
}

Options.VL_LoadMock = {
	Label = "Laugh at them",
	Trust = -3,
	Mood = -8,
	Stress = 8,
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "Ha! Beaten by a cart?", "All that grunting, for that?" },
	Replies = {
		{ Text = "Laugh, then. I'll remember your face.", When = { Nature = Proud } },
		{ Text = "Try lifting it yourself, loudmouth!", When = { Nature = Brave } },
		{ Text = "*flushes and looks away*", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Y-yes... I'm weak, {Sir}. Forgive me for troubling you.", When = { Nature = Meek } },
		{ Text = "Oh, so that's the kind you are. Everyone will know by supper.", When = { Nature = Gossip } },
		{ Text = "...Hm.", When = { Nature = Stoic } },
	},
}

Options.VL_LoadLeave = {
	Label = "Walk on",
	Mood = -3,
	Next = "End",
	Player = { "Sorry. I'm in a hurry.", "Not today." },
	Replies = {
		"...Right. Of course.",
		"Mm. Safe road, then.",
		{ Text = "Of course, {Sir}. Forgive me for asking.", When = { Nature = Meek } },
		{ Text = "Hmph. Swords don't lift sacks, I suppose.", When = { Nature = Proud } },
		{ Text = "Well! Some help you are.", When = { Nature = Gossip } },
	},
}

Options.VL_LoadAsk = {
	Label = "Where's it going?",
	Once = "VL_LoadAsk",
	Trust = 1,
	Next = "VL_LoadAfter",
	Player = { "Where are you hauling all this?", "Where's it all headed?" },
	Replies = {
		{ Text = "{Headman}'s storehouse. Tax rice. We grow it, the headman counts it, the lord eats it.", When = { Job = { "rice farmer" } } },
		{ Text = "Over the pass to the post town. Three more days of this, {Sir}.", When = { Job = { "porter" } } },
		{ Text = "The temple. A new beam, if {Priest} ever pays for it.", When = { Job = { "woodcutter", "carpenter" } } },
		{ Text = "The teahouse. {Okami} wants it before the festival, or she'll have my ears.", When = { Job = { "sake brewer", "cooper" } } },
		{ Text = "Down to the forge. The smith eats charcoal faster than I can burn it.", When = { Job = { "charcoal burner" } } },
		{ Text = "The market, before the sun spoils it. Fish wait for nobody.", When = { Job = { "fisherman" } } },
		{ Text = "The post town. City folk pay double for village pots. Don't tell them why.", When = { Job = { "potter" } } },
		"Home. Rice for the winter, if {Lender} doesn't take it first.",
		"To market. If I sell it all, {N.Son} gets new sandals.",
		"Up to {Someone}'s. He bought it, and I'm too soft to make him fetch it.",
	},
}

Options.VL_LoadCoin = {
	Label = "Ask for a few coins",
	Trust = -1,
	Pay = 6,
	Next = "Chat",
	Player = { "A few coins for the trouble?", "That's worth a few Tetsu, isn't it?" },
	Replies = {
		"Fair enough. Here, {Sir}.",
		"Six Tetsu. It's what I'd pay a porter. Fair's fair.",
		{ Text = "Hmph. Fair's fair. *counts out coins one at a time*", When = { Nature = Proud } },
		{ Text = "Of course, of course! Here... is it enough?", When = { Nature = Meek } },
		{ Text = "Charging for kindness? Well. Here. I'll remember the price.", When = { Nature = Gossip } },
		{ Text = "Here! Here, take it, please.", When = { Nature = Coward } },
	},
}

Options.VL_LoadFree = {
	Label = "Ask for nothing",
	Bond = 4,
	Sets = { "VL_LoadNoPay" },
	Give = { Item = "Apple", Count = 1 },
	Next = "Chat",
	Player = { "Keep your coin. Glad to help.", "No need. Just paying the road back." },
	Replies = {
		"Nothing? Then at least take this apple. I insist, {Sir}.",
		"Then I owe you, {Sir}. Here, an apple for now. And I pay my debts.",
		{ Text = "An honest swordsman. Take this apple, and don't argue with me.", When = { Nature = Brave } },
		{ Text = "I won't be in debt to a stranger. Take the apple. Take it.", When = { Nature = Proud } },
		{ Text = "*presses an apple into your hand without a word*", When = { Nature = Stoic } },
		{ Text = "Y-you're too good... please, at least this apple...", When = { Nature = Timid } },
	},
}

-- Later: the one the player helped remembers it.
table.insert(Openers, {
	Id = "VL_LoadThanks",
	When = { Role = Villager, Standing = Civil, Flag = "VL_HelpedLoad" },
	Node = "VL_LoadThanksNode",
	Lines = {
		{ Text = "{Sir}! My back still remembers your kindness. And so do I.", When = { Nature = AnyNature } },
		{ Text = "There's the one who hauled my load! I've told everyone, you know.", When = { Nature = Gossip } },
		{ Text = "You again. ...I haven't forgotten the cart. Thank you.", When = { Nature = Proud } },
		{ Text = "Oh! It's you. The cart... th-thank you, again.", When = { Nature = Timid } },
		{ Text = "You wouldn't take a single coin last time. It's bothered me ever since, {Sir}.", When = { Flag = "VL_LoadNoPay" } },
	},
})

Nodes.VL_LoadThanksNode = { "VL_LTGlad", "VL_LTJoke", "VL_AskWork", "VL_Farewell" }

Options.VL_LTGlad = {
	Label = "Glad to help",
	Bond = 2,
	Mood = 4,
	Next = "Chat",
	Player = { "Glad I could help.", "Any time. It was nothing." },
	Replies = {
		"Nothing to you, maybe. My back would argue.",
		"Kind people are rarer than good rice. Sit a moment, {Sir}.",
		{ Text = "Hmph. Nothing. I'll decide what it was.", When = { Nature = Proud } },
		{ Text = "*bows* It was something.", When = { Nature = Stoic } },
		{ Text = "Ha! Next time I'll leave the heavy end for you on purpose.", When = { Nature = Brave } },
	},
}

Options.VL_LTJoke = {
	Label = "Stuck in any ruts?",
	Trust = 1,
	Mood = 4,
	Next = "Chat",
	Player = { "Stuck in any more ruts lately?", "Carts behaving themselves?" },
	Replies = {
		"Ha! Only the usual rut: work, sleep, work.",
		"The cart's fine. It's my knees that are stuck.",
		{ Text = "Don't joke! The wheel cracked again yesterday. Kami help me.", When = { Nature = Coward } },
		{ Text = "{Someone} got his stuck in the same ditch. Nobody helped HIM. Ha!", When = { Nature = Gossip } },
		{ Text = "No.", When = { Nature = Stoic } },
	},
}

--------------------------------------------------------------------------------------------------
-- A cook or vendor insisting the player taste something
--------------------------------------------------------------------------------------------------

local FoodJobs = { "cook", "tofu maker", "fisherman", "peddler", "teahouse maid", "herb seller" }

table.insert(Openers, {
	Id = "VL_Taste",
	When = { Role = Villager, Standing = Civil, Job = FoodJobs, Time = { "Morning", "Day", "Evening" } },
	Node = "VL_TasteStart",
	Lines = {
		{ Text = "{Sir}! You look hungry. Taste this broth. No, I insist. Open your mouth.", When = { Job = { "cook" } } },
		{ Text = "Hot oden, {Sir}! On a day like this your belly will thank you.", When = { Job = { "cook" }, Season = { "Winter" } } },
		{ Text = "Fresh from the press, still warm! Try a piece, {Sir}, just try it.", When = { Job = { "tofu maker" } } },
		{ Text = "Grilled sweetfish, caught this morning! One bite, {Sir}. You'll weep.", When = { Job = { "fisherman" } } },
		{ Text = "Dried persimmons from the hill country! Taste, {Sir}. Tasting is free!", When = { Job = { "peddler" } } },
		{ Text = "{Sir}, would you try our new dango? {Okami} says I mustn't let anyone pass.", When = { Job = { "teahouse maid" } } },
		{ Text = "You look pale, {Sir}. Here, this ginger candy will set you right.", When = { Job = { "herb seller" } } },
		{ Text = "Cold barley tea, {Sir}? Taste it. In this heat it's a mercy.", When = { Job = { "cook", "teahouse maid" }, Season = { "Summer" } } },
	},
})

Nodes.VL_TasteStart = { "VL_TasteTry", "VL_TasteBuy", "VL_TasteHaggle", "VL_TasteNo" }
Nodes.VL_TasteVerdict = { "VL_TastePraise", "VL_TasteHonest", "VL_TasteSpit" }
Nodes.VL_TasteDeal = { "VL_TasteDealBuy", "VL_TasteDealTale", "VL_TasteNo" }

Options.VL_TasteTry = {
	Label = "Take a bite",
	Trust = 1,
	Next = "VL_TasteVerdict",
	Player = { "*takes a bite*", "Alright, just a taste.", "*chews thoughtfully*" },
	Replies = {
		{ Text = "Well? Well? {Woman} says mine's too sweet. Is it?", When = { Nature = Gossip } },
		{ Text = "Well? Speak. The whole road knows mine is the best.", When = { Nature = Proud } },
		{ Text = "Is... is it alright? You can say if it isn't...", When = { Nature = Timid } },
		{ Text = "Please say it's good. My last customer made such a face...", When = { Nature = Coward } },
		{ Text = "It's nothing special, I know. But... is it alright?", When = { Nature = Meek } },
		{ Text = "...Well?", When = { Nature = Stoic } },
		{ Text = "Ha! Look at your face! Good, isn't it? Isn't it?", When = { Nature = Brave } },
	},
}

Options.VL_TastePraise = {
	Label = "It's wonderful",
	Mood = 8,
	Bond = 3,
	Sets = { "VL_PraisedFood" },
	Next = "Chat",
	Player = { "That's wonderful. Truly.", "I'd walk a day for that.", "*eyes widen* More, please." },
	Replies = {
		{ Text = "Of course it is. But it's good to hear a traveler say so.", When = { Nature = Proud } },
		{ Text = "Oh! You're too kind... I'll tell {N.Mother}. It's her recipe.", When = { Nature = Meek } },
		{ Text = "R-really? *hides a smile* Thank you...", When = { Nature = Timid } },
		{ Text = "I knew it! Wait till I tell {Woman}. Too sweet, she says!", When = { Nature = Gossip } },
		{ Text = "Oh, thank the kami. I thought you'd draw that sword on me.", When = { Nature = Coward } },
		{ Text = "*small nod* ...Good.", When = { Nature = Stoic } },
		{ Text = "Ha! A swordsman with a tongue! Come back any time.", When = { Nature = Brave } },
	},
}

Options.VL_TasteHonest = {
	Label = "Bit too salty",
	Trust = 1,
	Mood = -3,
	Sets = { "VL_HonestFood" },
	Next = "Chat",
	Player = { "Honestly? A little salty.", "It's good... but it wants less salt." },
	Replies = {
		{ Text = "Salty?! My family's recipe? ...Hmph. I'll think on it.", When = { Nature = Proud } },
		{ Text = "Too salty... yes, you're right. I always overdo it. Thank you for saying.", When = { Nature = Meek } },
		{ Text = "Oh... oh no. I'll... I'll try again. Less salt. Yes.", When = { Nature = Timid } },
		{ Text = "Salty! That's what {Someone} said too! So it's true...", When = { Nature = Gossip } },
		{ Text = "S-sorry! I'm sorry! I'll fix it, please don't be angry!", When = { Nature = Coward } },
		{ Text = "Hm. Noted.", When = { Nature = Stoic } },
		{ Text = "Ha! An honest tongue! Most just lie and leave. Less salt, then.", When = { Nature = Brave } },
	},
}

Options.VL_TasteSpit = {
	Label = "Spit it out",
	Trust = -5,
	Mood = -10,
	Stress = 10,
	Next = "End",
	Player = { "*spits it into the dirt*", "Bleh! What is this?" },
	Replies = {
		{ Text = "Get away from my stall. Now.", When = { Nature = Proud } },
		{ Text = "Spit on my food again and you'll eat the dirt with it!", When = { Nature = Brave } },
		{ Text = "*stares at the dirt, eyes wet*", When = { Nature = Shy } },
		{ Text = "Well! Everyone will hear about your manners!", When = { Nature = Gossip } },
		{ Text = "...Leave.", When = { Nature = Stoic } },
	},
}

Options.VL_TasteBuy = {
	Label = "Buy some (8)",
	Spend = 8,
	Bond = 2,
	Mood = 5,
	Give = { Item = "Rice", Count = 2 },
	Next = "Chat",
	Player = { "I'll buy some. Wrap it up.", "Here's eight Tetsu. For the road." },
	Replies = {
		"*wraps it in a leaf, with two rice balls* For the road, {Sir}. Come back!",
		"Eight Tetsu, and I've added rice balls. Don't tell the others I'm so generous.",
		{ Text = "*wraps two rice balls in bamboo leaf* Eat them warm, {Sir}.", When = { Job = { "cook", "teahouse maid" } } },
		{ Text = "Fish over rice, wrapped tight. Eat it before noon, mind.", When = { Job = { "fisherman" } } },
		{ Text = "Rice balls with pickled plum, and the candy's free. You look like you need it.", When = { Job = { "herb seller" } } },
	},
}

Options.VL_TasteHaggle = {
	Label = "Haggle",
	Once = "VL_TasteHaggle",
	Player = { "Too dear. Half that?", "For a poor traveler, surely less?" },
	Replies = {
		{ Text = "Haggle? Over my food? Buy it or move along.", When = { Nature = Proud }, Next = "Chat" },
		{ Text = "The price is the price.", When = { Nature = Stoic }, Next = "VL_TasteStart" },
		{ Text = "Oh... well... alright. Half. Please don't tell the others.", When = { Nature = Shy }, Next = "VL_TasteDeal" },
		{ Text = "Half? Hm. Tell me where you've been and who you've met, and maybe.", When = { Nature = Gossip }, Next = "VL_TasteDeal" },
		{ Text = "Ha! You've nerve. Fine, half. For the nerve.", When = { Nature = Brave }, Next = "VL_TasteDeal" },
	},
}

Options.VL_TasteDealBuy = {
	Label = "Buy at half (4)",
	Spend = 4,
	Bond = 1,
	Give = { Item = "Rice", Count = 2 },
	Next = "Chat",
	Player = { "Half it is. Here.", "*counts out four Tetsu*" },
	Replies = {
		"*wraps it up with two rice balls* Don't spread it around, {Sir}.",
		"There. A thief's price, but an honest thief.",
		{ Text = "*sighs and wraps it* My {N.Mother} would scold me for this.", When = { Nature = Meek } },
	},
}

Options.VL_TasteDealTale = {
	Label = "Trade a tale",
	Show = { Nature = Gossip },
	Bond = 2,
	Mood = 6,
	Give = { Item = "Rice", Count = 1 },
	Next = "Chat",
	Player = { "In the last town, the magistrate's wife ran off with a monk...", "I'll tell you what I saw at the crossing..." },
	Replies = {
		"No! A monk? Here, take it, take it, and tell me the rest slowly.",
		"Oh, that's worth a rice ball at least! Go on, go on!",
	},
}

Options.VL_TasteNo = {
	Label = "No, thank you",
	Next = "End",
	Player = { "No, thank you.", "Not today." },
	Replies = {
		"Another time, then, {Sir}.",
		{ Text = "Your loss.", When = { Nature = Proud } },
		{ Text = "Suit yourself! Everyone else loves it.", When = { Nature = Gossip } },
		{ Text = "Of course. Forgive me for pushing, {Sir}.", When = { Nature = Meek } },
	},
}

-- Later: the cook told the food was too salty tries again.
table.insert(Openers, {
	Id = "VL_TasteRetry",
	When = { Role = Villager, Standing = Civil, Flag = "VL_HonestFood" },
	Node = "VL_TasteRetryNode",
	Lines = {
		{ Text = "I've been thinking about what you said. Less salt this time. Taste?", When = { Nature = AnyNature } },
		{ Text = "You. Salt-tongue. I changed the recipe. Taste it and tell me I'm wrong now.", When = { Nature = Proud } },
		{ Text = "{Sir}! I used less salt, like you said. Would you... try it again?", When = { Nature = Meek } },
		{ Text = "Ha, my honest critic! Less salt today. Judge me!", When = { Nature = Brave } },
		{ Text = "*holds out a bowl* ...Less salt.", When = { Nature = Stoic } },
	},
})

Nodes.VL_TasteRetryNode = { "VL_RetryBetter", "VL_RetryBland", "VL_TasteNo" }

Options.VL_RetryBetter = {
	Label = "Much better",
	Bond = 5,
	Mood = 8,
	Sets = { "VL_PraisedFood" },
	Clears = { "VL_HonestFood" },
	Give = { Item = "Rice", Count = 1 },
	Next = "Chat",
	Player = { "*tastes* ...That's it. Much better.", "Now that's worth a day's walk." },
	Replies = {
		"Ha! Take a rice ball, my honest friend. You've earned it.",
		"You hear that, everyone? Better! Here, have a rice ball for your trouble.",
		{ Text = "Hmph. I knew it would be. ...Thank you. Take this.", When = { Nature = Proud } },
		{ Text = "Oh! Oh, I'm so glad. Please, take one for the road.", When = { Nature = { "Meek", "Timid" } } },
	},
}

Options.VL_RetryBland = {
	Label = "Now it's bland",
	Trust = 1,
	Mood = -4,
	Next = "Chat",
	Player = { "Hm. Now it's a little bland.", "Too little salt now, I think." },
	Replies = {
		"Bland?! Salty, then bland! Is there no pleasing you?",
		"You're a demon sent to torment cooks. Next time, then. Next time.",
		{ Text = "...Hm.", When = { Nature = Stoic } },
		{ Text = "*throws up both hands* Swordsmen!", When = { Nature = { "Proud", "Brave" } } },
	},
}

-- Talk injected into Personal: someone whose food the player praised.
Options.VL_FoodTalk = {
	Label = "Your cooking",
	Show = { Flag = "VL_PraisedFood" },
	Once = "VL_FoodTalk",
	Bond = 2,
	Mood = 4,
	Next = "Personal",
	Player = { "Where did you learn to cook like that?", "Tell me about that recipe of yours." },
	Replies = {
		{
			Text = "{N.Mother} cooked for a samurai house once. She taught me to taste with my eyes first.",
			When = { Job = { "cook", "teahouse maid" } },
			More = { "The secret's patience. And never letting {Okami} near the pot." },
		},
		{
			Text = "I rise before the rooster. Tofu made at noon tastes of laziness.",
			When = { Job = { "tofu maker" } },
			More = { "Good water's the rest. Ours comes from the spring behind the shrine." },
		},
		{
			Text = "Salt, fire, and a fish that was swimming this morning. That's all, {Sir}.",
			When = { Job = { "fisherman" } },
			More = { "City cooks drown it in sauce. Shame on them." },
		},
		{
			Text = "I buy where it grows and sell where it doesn't. The taste is the road's doing.",
			When = { Job = { "peddler" } },
		},
		{
			Text = "Ginger, honey, and a prayer at the herb shrine. Grandmother's way.",
			When = { Job = { "herb seller" } },
		},
		"My family's way. Nobody writes it down; you just watch until you know.",
	},
}

--------------------------------------------------------------------------------------------------
-- A child gone missing
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Child",
	When = { Role = Villager, Standing = Civil, Time = { "Morning", "Day", "Evening" } },
	Node = "VL_ChildStart",
	Chance = 0.7,
	Lines = {
		"{Sir}! Have you seen a little one? About this high, red sash, runny nose?",
		{ Text = "Please, {Sir}... the little one ran off while I was at the well. Have you seen a small child?" },
		{ Text = "Oh kami, oh kami... {Sir}, the little one's gone. Bandits, wolves, the river...", When = { Nature = Coward } },
		{ Text = "{Sir}, did a little one run past? I was minding {Woman}'s child and now... she'll kill me.", When = { Nature = Gossip } },
		{ Text = "{Sir}. A child. Small, red sash. Seen one?", When = { Nature = Stoic } },
		{ Text = "{Sir}! The little one's run off again. Help me look, would you? I'll not panic. Yet.", When = { Nature = Brave } },
		{ Text = "Excuse me... {Sir}... the little one... I can't find... I've looked everywhere...", When = { Nature = Timid } },
	},
})

Nodes.VL_ChildStart = { "VL_ChildHelp", "VL_ChildCalm", "VL_ChildNo" }
Nodes.VL_ChildWhere = { "VL_ChildRiver", "VL_ChildShrine", "VL_ChildStore", "VL_ChildWatch" }
Nodes.VL_ChildFound = { "VL_ChildFace", "VL_ChildScold", "VL_ChildModest" }

Options.VL_ChildHelp = {
	Label = "I'll help look",
	Mood = 4,
	Next = "VL_ChildWhere",
	Player = { "I'll help you look. Where does the child like to go?", "Calm down. We'll find the little one. Where to start?" },
	Replies = {
		{ Text = "Th-the river! Or the shrine steps... or the old storehouse. Oh, hurry, please!", When = { Nature = Coward } },
		{ Text = "Y-you would? The river... or the shrine. Or the storehouse, maybe...", When = { Nature = Timid } },
		{ Text = "Bless you, {Sir}. The river, the shrine, or the old storehouse. Always one of those.", When = { Nature = Meek } },
		{ Text = "River, shrine or storehouse. Children always go where they're told not to!", When = { Nature = Gossip } },
		{ Text = "The river, the shrine steps or the storehouse. I'd go, but someone must wait here.", When = { Nature = Proud } },
		{ Text = "River. Shrine. Storehouse. Thank you.", When = { Nature = Stoic } },
		{ Text = "River, shrine, or the old storehouse! You take one, I'll shout from here. Go!", When = { Nature = Brave } },
	},
}

Options.VL_ChildCalm = {
	Label = "They'll wander back",
	Once = "VL_ChildCalm",
	Trust = 1,
	Next = "VL_ChildStart",
	Player = { "Children always wander back by supper.", "Don't fret. They come home when they're hungry." },
	Replies = {
		"And if not? If a wolf... if the river... no. I can't wait for supper.",
		{ Text = "And if not?! If something took the little one?! Oh, don't say supper!", When = { Nature = Coward } },
		{ Text = "Maybe. But I'll not wait for supper to find out.", When = { Nature = { "Proud", "Brave" } } },
		{ Text = "Supper's hours away. Hours.", When = { Nature = Stoic } },
		{ Text = "That's what {Someone} said, and his boy turned up in the next valley!", When = { Nature = Gossip } },
	},
}

Options.VL_ChildNo = {
	Label = "Not my concern",
	Mood = -6,
	Trust = -3,
	Next = "End",
	Player = { "Not my concern.", "I've no time for this." },
	Replies = {
		"*already running past you, calling out*",
		{ Text = "...No. Of course not. Forgive me.", When = { Nature = Meek } },
		{ Text = "Then get out of my way!", When = { Nature = Brave } },
		{ Text = "Well! A sword and no heart. I'll remember that.", When = { Nature = Gossip } },
	},
}

Options.VL_ChildRiver = {
	Label = "Search the river",
	Once = "VL_ChildRiver",
	Player = { "*searches the riverbank, calling out*", "*wades along the reeds, looking*" },
	Replies = {
		{ Text = "...Not at the river? Thank the kami. And curse them. Where else?", Next = "VL_ChildWhere" },
		{ Text = "Only frogs and reeds? Then the shrine? The storehouse?", Next = "VL_ChildWhere" },
		{ Text = "You found the little one skipping stones?! Oh, come here, you wretch!", Next = "VL_ChildFound" },
		{ Text = "Soaked to the knees and chasing frogs! Oh, you terrible child!", Next = "VL_ChildFound" },
	},
}

Options.VL_ChildShrine = {
	Label = "Search the shrine",
	Once = "VL_ChildShrine",
	Player = { "*climbs the shrine steps, looking around*", "*checks behind the shrine and the fox statues*" },
	Replies = {
		{ Text = "The priest hasn't seen anyone? Oh... where, then?", Next = "VL_ChildWhere" },
		{ Text = "Only pigeons at the shrine? Then... then somewhere else. Quickly!", Next = "VL_ChildWhere" },
		{ Text = "Asleep on the shrine steps, under the fox statue? Oh, little one...", Next = "VL_ChildFound" },
		{ Text = "Feeding the shrine carp crumbs, bold as a priest! Come here this instant!", Next = "VL_ChildFound" },
	},
}

Options.VL_ChildStore = {
	Label = "Try the storehouse",
	Once = "VL_ChildStore",
	Player = { "*pulls open the old storehouse door*", "*peers between the rice bales*" },
	Replies = {
		{ Text = "Hiding in the rice bales, covered in chaff! Oh, I could weep.", Next = "VL_ChildFound" },
		{ Text = "Stuck behind the old barrels and wailing! You got the little one out!", Next = "VL_ChildFound" },
		{ Text = "Asleep on the sacks with a stolen persimmon! Oh, you little thief.", Next = "VL_ChildFound" },
	},
}

Options.VL_ChildWatch = {
	Label = "Fetch the Shinsengumi",
	Mood = -2,
	Next = "End",
	Player = { "I can't find the child. I'll fetch a guard.", "This needs the Shinsengumi. I'll go." },
	Replies = {
		"Yes... yes, the Shinsengumi. Hurry, {Sir}, please.",
		{ Text = "The Shinsengumi?! Then it's serious! Oh kami, oh kami...", When = { Nature = Coward } },
		{ Text = "Go. I'll keep looking.", When = { Nature = { "Stoic", "Brave" } } },
	},
}

Options.VL_ChildFace = {
	Label = "Pull a silly face",
	Bond = 6,
	Mood = 6,
	Sets = { "VL_FoundChild" },
	Next = "Chat",
	Player = { "*crouches and pulls a silly face*", "*kneels* You gave us a fright, little warrior." },
	Replies = {
		"Look, the little one's laughing! You've a way with children, {Sir}.",
		"Ha! Tears gone already. You must have little ones of your own somewhere.",
		{ Text = "Ha! A swordsman pulling faces! I'm telling everyone.", When = { Nature = Gossip } },
		{ Text = "*the child giggles, and {N.He} almost smiles too* ...Thank you.", When = { Nature = Stoic } },
		{ Text = "Don't encourage the little beast, {Sir}. ...Thank you. Truly.", When = { Nature = Proud } },
	},
}

Options.VL_ChildScold = {
	Label = "Scold the child",
	Bond = 4,
	Sets = { "VL_FoundChild" },
	Next = "Chat",
	Player = { "Never run off like that again. Hear me?", "*sternly* Your family was frightened sick." },
	Replies = {
		{ Text = "Good. Listen to the swordsman, little one!", When = { Nature = { "Proud", "Brave" } } },
		{ Text = "Oh, don't be too hard... the little one's crying now.", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "That's told you! Now say thank you to the nice swordsman.", When = { Nature = Gossip } },
		{ Text = "Th-there, you see? Even swordsmen get angry!", When = { Nature = Coward } },
		{ Text = "*nods firmly at the child*", When = { Nature = Stoic } },
	},
}

Options.VL_ChildModest = {
	Label = "It was nothing",
	Bond = 7,
	Sets = { "VL_FoundChild" },
	Next = "Chat",
	Player = { "Glad I could help. That's all.", "Keep a closer eye. That's thanks enough." },
	Replies = {
		"Nothing? You gave me back my whole world, {Sir}.",
		"I'll keep a rope on this one from now on. Thank you, {Sir}. Thank you.",
		{ Text = "It was not nothing. My family owes you.", When = { Nature = Proud } },
		{ Text = "*bows low* I won't forget.", When = { Nature = Stoic } },
		{ Text = "*sobbing with relief* I th-thought... thank you...", When = { Nature = Shy } },
	},
}

-- Later: the child's family remembers.
table.insert(Openers, {
	Id = "VL_ChildThanks",
	When = { Role = Villager, Standing = Civil, Flag = "VL_FoundChild" },
	Node = "VL_ChildThanksNode",
	Lines = {
		{
			Text = "{Sir}! The little one drew you in the dirt. Your sword's bigger than a house.",
			When = { Nature = AnyNature },
			More = { "Now it's all 'when I'm a swordsman' this and that. I blame you entirely." },
		},
		{ Text = "There's my little one's hero. Do you know, the child asks after you every day?", When = { Nature = AnyNature } },
		{ Text = "The whole village knows how you found the little one. I may have... added a wolf.", When = { Nature = Gossip } },
		{ Text = "{Sir}. I owe you a debt. My family doesn't forget its debts.", When = { Nature = Proud } },
	},
})

Nodes.VL_ChildThanksNode = { "VL_CTTrain", "VL_CTWolf", "VL_AskWork", "VL_Farewell" }

Options.VL_CTTrain = {
	Label = "Teach the child",
	Bond = 2,
	Mood = 6,
	Next = "Chat",
	Player = { "Tell the little one: sweep the yard daily. That's sword practice.", "Tell the child a swordsman starts by fetching water." },
	Replies = {
		"Ha! The yard will shine for a month. You're a cunning one, {Sir}.",
		"Fetching water as training! I'll have the cleanest house in the valley.",
		{ Text = "Oh, that's clever... the child will believe anything you say.", When = { Nature = Meek } },
	},
}

Options.VL_CTWolf = {
	Label = "A wolf, was it?",
	Show = { Nature = Gossip },
	Trust = 1,
	Mood = 4,
	Next = "Chat",
	Player = { "A wolf? There was no wolf.", "I don't remember any wolf." },
	Replies = { "There's always a wolf, {Sir}, if the story's told right.", "Two wolves, by now. {Woman} told it last." },
}

--------------------------------------------------------------------------------------------------
-- A grandfather's war story
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_War",
	When = { Role = Villager, Gender = { "Male" }, Standing = Civil, Time = { "Day", "Evening" } },
	Node = "VL_WarStart",
	Chance = 0.7,
	Lines = {
		"You carry a sword like my grandfather did. Did I ever tell you about Kurosaka Pass?",
		"Sit, {Sir}, sit. That sword reminds me of a story. Kurosaka Pass. Heard of it?",
		{ Text = "My grandfather held a spear at Kurosaka Pass. You've heard of it, surely? No? Sit.", When = { Nature = Proud } },
		{ Text = "*eyes your sword* ...My grandfather had one like it. Kurosaka Pass.", When = { Nature = Stoic } },
		{ Text = "A swordsman! You'll want to hear about Kurosaka Pass. Nobody here listens anymore.", When = { Nature = Gossip } },
		{ Text = "Um... {Sir}... my grandfather fought, you know. Would you... want to hear?", When = { Nature = Timid } },
	},
})

Nodes.VL_WarStart = { "VL_WarSit", "VL_WarHeard", "VL_WarNo" }
Nodes.VL_WarMid = { "VL_WarHeld", "VL_WarRan", "VL_WarDoubt", "VL_WarLeave" }
Nodes.VL_WarEnd = { "VL_WarPraise", "VL_WarTaught", "VL_WarGrave", "VL_Farewell" }

Options.VL_WarSit = {
	Label = "Sit and listen",
	Mood = 6,
	Trust = 2,
	Next = "VL_WarMid",
	Player = { "*sits down beside {N.Him}* Tell me.", "I've time. Go on." },
	Replies = {
		{
			Text = "Thirty men held the pass against three hundred. Snow to the knees, rice gone two days.",
			More = {
				"My grandfather was the youngest. Sixteen, with a spear taller than he was.",
				"On the third dawn, horsemen came over the ridge. Guess what he did.",
			},
		},
		{
			Text = "It was the year of the long rain. The lord's banners were mud. The men were mud.",
			More = {
				"Grandfather stood at the narrowest point, where the cliff meets the river.",
				"Then the enemy charged. Can you guess what a boy of sixteen did?",
			},
		},
		{
			Text = "Thirty men. Three hundred enemies. One pass.",
			When = { Nature = Stoic },
			More = { "Grandfather. Sixteen. A spear. Snow.", "Horsemen came. Guess what he did." },
		},
	},
}

Options.VL_WarHeard = {
	Label = "Heard such tales",
	Mood = -5,
	Trust = -1,
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "Every village has a grandfather at some pass.", "I've heard a hundred such tales." },
	Replies = {
		{ Text = "Not this one, you haven't. Hmph. Your loss.", When = { Nature = Proud } },
		{ Text = "Ah... yes, of course. Old stories. Forgive me.", When = { Nature = { "Meek", "Timid", "Coward" } } },
		{ Text = "A hundred? Then you've heard none worth hearing.", When = { Nature = Brave } },
		{ Text = "...Hm.", When = { Nature = Stoic } },
		{ Text = "Well! I'll save it for someone with ears.", When = { Nature = Gossip } },
	},
}

Options.VL_WarNo = {
	Label = "Another time",
	Mood = -2,
	Next = "End",
	Player = { "Another time, perhaps.", "I can't stop now. Sorry." },
	Replies = { "Another time. That's what everyone says.", "Mm. The pass has waited sixty years. It'll wait." },
}

Options.VL_WarHeld = {
	Label = "He held the line",
	Next = "VL_WarEnd",
	Player = { "He held the line, of course.", "He stood his ground." },
	Replies = {
		{
			Text = "Ha! No! He dropped his spear and ran down the cliff path!",
			More = { "And that's why I'm alive to tell it. The brave ones stayed. The brave ones stayed forever." },
		},
		{
			Text = "He held. To the end. They found him with the banner still in his fist.",
			More = { "He lived, barely. Missing two fingers. Used to wave the stumps at us children." },
		},
		{
			Text = "Held? He was so scared he couldn't move. So he held. Same thing, in the songs.",
			When = { Nature = { "Coward", "Timid" } },
		},
	},
}

Options.VL_WarRan = {
	Label = "He ran",
	Next = "VL_WarEnd",
	Player = { "He ran. Any sane boy would.", "Let me guess. He ran." },
	Replies = {
		"Exactly! Ran like a hare, and lived to father my father. Wisdom, {Sir}, not cowardice.",
		"No! He hid in a snowdrift a day and a night. Came out with frostbite and a story.",
		{
			Text = "Ran?! My grandfather?! ...Well. He did run. But toward the enemy.",
			When = { Nature = Proud },
			More = { "Knocked a horseman off his saddle with the spear butt. The lord gave him a rice field for it." },
		},
	},
}

Options.VL_WarDoubt = {
	Label = "Is any of it true?",
	Mood = -8,
	Trust = -3,
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "Is any of this true?", "Did that even happen?" },
	Replies = {
		{ Text = "You'd call a dead man a liar? Get up. Go.", When = { Nature = Proud } },
		{ Text = "Ask the stones at Kurosaka. They remember.", When = { Nature = Brave } },
		{ Text = "...Maybe not all of it. But it's all I have of him.", When = { Nature = Meek } },
		{ Text = "True enough to tell! That's all a story needs.", When = { Nature = Gossip } },
		{ Text = "...It's true.", When = { Nature = Stoic } },
		{ Text = "W-well... most of it. The snow part, certainly.", When = { Nature = { "Coward", "Timid" } } },
	},
}

Options.VL_WarLeave = {
	Label = "I must go",
	Mood = -3,
	Next = "End",
	Player = { "Forgive me, I must go.", "I have to be somewhere." },
	Replies = { "Now? But the best part... ah. Go, then.", "Always at the best part. Go on, go." },
}

Options.VL_WarPraise = {
	Label = "A fine tale",
	Bond = 4,
	Mood = 6,
	Sets = { "VL_HeardWar" },
	Next = "Chat",
	Player = { "A fine tale. Thank you for telling it.", "He'd be glad someone still tells it." },
	Replies = {
		"Nobody's listened to the whole thing in years, {Sir}. Come back. I've others.",
		{ Text = "It's not a tale. It's my blood. ...But thank you.", When = { Nature = Proud } },
		{ Text = "*nods slowly* Good.", When = { Nature = Stoic } },
		{ Text = "You're kind to sit so long for an old story.", When = { Nature = Meek } },
		{ Text = "Others? Oh, I've dozens! Next time!", When = { Nature = Gossip } },
	},
}

Options.VL_WarTaught = {
	Label = "What did he teach?",
	Trust = 2,
	Sets = { "VL_HeardWar" },
	Next = "Chat",
	Player = { "Did he teach you anything? Of the spear?", "What did he say about fighting?" },
	Replies = {
		"'Keep your feet under your shoulders and your fear in your belly.' I never learned the spear, though.",
		"'The one who runs first lives longest.' He said it laughing. I never knew if it was a joke.",
		"'Never fight on an empty stomach.' I've lived by that one, at least.",
	},
}

Options.VL_WarGrave = {
	Label = "Where is he buried?",
	Bond = 6,
	Sets = { "VL_HeardWar", "VL_WarGrave" },
	Next = "Chat",
	Player = { "Where does he rest? I'd pay my respects.", "I'd like to burn incense for him." },
	Replies = {
		{
			Text = "Behind the temple, under the crooked pine. Nobody visits but me.",
			More = { "...You would? *wipes eyes* Burn a stick for him. He'd like a swordsman's incense." },
		},
		{
			Text = "*stares* You'd do that? For a stranger's grandfather?",
			More = { "Behind the temple. The crooked pine. Tell him the story's still told." },
		},
	},
}

-- Later: the grave the player said they'd visit.
table.insert(Openers, {
	Id = "VL_WarGraveBack",
	When = { Role = Villager, Standing = Civil, Flag = "VL_WarGrave" },
	Node = "VL_WarGraveNode",
	Lines = {
		{ Text = "{Sir}. {Priest} says someone burned incense at the crooked pine. Was that you?", When = { Nature = AnyNature } },
		{ Text = "I went to grandfather's grave. Fresh incense ash. ...Were you there, {Sir}?", When = { Nature = AnyNature } },
	},
})

Nodes.VL_WarGraveNode = { "VL_GraveYes", "VL_GraveNotYet", "VL_Farewell" }

Options.VL_GraveYes = {
	Label = "It was me",
	Bond = 5,
	Mood = 8,
	Next = "Chat",
	Player = { "It was. I told him the story's still told.", "*nods* I went at dawn." },
	Replies = {
		"*bows deeply* Then he's not forgotten. Nor will you be, in this house.",
		{ Text = "*grips your arm, says nothing for a long moment* ...Thank you.", When = { Nature = Stoic } },
		{ Text = "A swordsman at grandfather's grave! He'd have puffed up like a rooster.", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "Hmph. Good. ...Very good.", When = { Nature = Proud } },
	},
}

Options.VL_GraveNotYet = {
	Label = "Not yet",
	Trust = 1,
	Next = "Chat",
	Player = { "Not yet. But I will.", "No... I haven't found the time." },
	Replies = {
		"Ah. Someone else, then. Well. The pine's not going anywhere.",
		"Then I've a mystery. Grandfather has a secret admirer, ha.",
		{ Text = "...Mm. When you can.", When = { Nature = Stoic } },
	},
}

-- Talk injected into Personal: one who told the player a war story has another.
Options.VL_WarTwo = {
	Label = "Another war story?",
	Show = { Flag = "VL_HeardWar" },
	Once = "VL_WarTwo",
	Bond = 2,
	Mood = 6,
	Next = "Personal",
	Player = { "You said you had other stories.", "Tell me another of your grandfather's." },
	Replies = {
		{
			Text = "Ha! Did I tell you about the rice field? The one the lord gave him?",
			More = {
				"Best field in the valley. He lost it in one night of dice to a monk.",
				"Grandmother didn't speak to him for a year. The monk built a bell with it.",
			},
		},
		{
			Text = "There's a ghost at Kurosaka, you know. Grandfather swore he saw it.",
			More = {
				"A horseman without a face, riding down the pass on snowy nights.",
				"He'd tip his helmet to it. 'We both made it home,' he'd say. 'In a way.'",
			},
		},
	},
}

--------------------------------------------------------------------------------------------------
-- A letter nobody can read
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Letter",
	When = { Role = Villager, Standing = Civil },
	Node = "VL_LetterStart",
	Chance = 0.8,
	Lines = {
		"{Sir}... you can read, can't you? A letter came, and I never learned my characters.",
		{ Text = "You there. You're educated, surely. Read this for me. My eyes are... tired today.", When = { Nature = Proud } },
		{ Text = "Um... {Sir}? If it's no trouble... could you read this? I can't... I never...", When = { Nature = Timid } },
		{ Text = "A letter! For me! And the priest's away. {Sir}, you'll read it, won't you? Quickly!", When = { Nature = Gossip } },
		{ Text = "A letter came... {Sir}, please, read it. Tell me it's not from the magistrate.", When = { Nature = Coward } },
		{ Text = "*holds out a folded letter* ...Read it. Please.", When = { Nature = Stoic } },
		{ Text = "{Sir}! Sharp eyes and a sword. Read this for me? Brushwork beats me.", When = { Nature = Brave } },
	},
})

Nodes.VL_LetterStart = { "VL_LetterRead", "VL_LetterWho", "VL_LetterRefuse" }
Nodes.VL_LetterDeath = { "VL_DeathPlain", "VL_DeathGentle", "VL_DeathLie" }
Nodes.VL_LetterGrief = { "VL_GriefStay", "VL_GriefIncense", "VL_GriefLeave" }
Nodes.VL_LetterDebt = { "VL_DebtPlain", "VL_DebtPayAll", "VL_DebtLie" }
Nodes.VL_DebtAfter = { "VL_DebtPayPart", "VL_DebtHeadman", "VL_Farewell" }
Nodes.VL_LetterLove = { "VL_LovePlain", "VL_LoveLoud", "VL_LoveLie" }
Nodes.VL_LoveAfter = { "VL_LoveGo", "VL_LoveWait", "VL_Farewell" }

Options.VL_LetterRead = {
	Label = "Read it",
	Trust = 1,
	Player = { "*unfolds the letter* Let me see...", "Give it here. *squints at the brushstrokes*" },
	Replies = {
		{ Text = "Well? What does it say? Don't keep me waiting!", Next = "VL_LetterDeath" },
		{ Text = "...Well? Your face... is it bad?", Next = "VL_LetterDeath" },
		{ Text = "Well? Read it out! All of it!", Next = "VL_LetterDebt" },
		{ Text = "What is it? Is it trouble? It's trouble, isn't it.", Next = "VL_LetterDebt" },
		{ Text = "Who's it from? Go on, go on!", Next = "VL_LetterLove" },
		{ Text = "Why are you smiling like that? What does it say?", Next = "VL_LetterLove" },
	},
}

Options.VL_LetterWho = {
	Label = "Who sent it?",
	Once = "VL_LetterWho",
	Next = "VL_LetterStart",
	Player = { "Who brought it?", "Do you know who sent it?" },
	Replies = {
		"A pilgrim handed it over at the crossing. Didn't say from whom.",
		"The post runner. He was gone before I could ask anything.",
		{ Text = "That's what I need you for! Read it!", When = { Nature = { "Gossip", "Brave" } } },
	},
}

Options.VL_LetterRefuse = {
	Label = "I can't help",
	Next = "End",
	Player = { "Sorry. Ask the priest.", "I'm no scholar. Find someone else." },
	Replies = {
		"...Of course. The priest, then. Whenever he's back.",
		{ Text = "Hmph. Then why carry yourself like a samurai?", When = { Nature = Proud } },
		{ Text = "*folds the letter away again, quietly*", When = { Nature = Shy } },
	},
}

Options.VL_DeathPlain = {
	Label = "Read it plainly",
	Bond = 5,
	Sets = { "VL_LetterTruth", "VL_LetterDeath" },
	Next = "VL_LetterGrief",
	Player = {
		"It's from your cousin. Your uncle passed in the spring. I'm sorry.",
		"It says your uncle has died. In his sleep, it says.",
	},
	Replies = {
		{ Text = "...Oh. Oh, uncle.", When = { Nature = Shy }, More = { "*long silence* He taught me to tie sandals. I never went to see him." } },
		{ Text = "...I see. *jaw tight* Thank you for reading it straight.", When = { Nature = Proud } },
		{ Text = "*closes eyes* ...Thank you.", When = { Nature = Stoic } },
		{ Text = "*breathes out* Stubborn old ox. In his sleep, to spite the doctors.", When = { Nature = Brave } },
		{ Text = "Dead? And nobody told me? Me, of all people?", When = { Nature = Gossip }, More = { "*voice cracks* ...Uncle." } },
	},
}

Options.VL_DeathGentle = {
	Label = "Break it gently",
	Bond = 7,
	Sets = { "VL_LetterTruth", "VL_LetterDeath" },
	Next = "VL_LetterGrief",
	Player = {
		"*softly* Sit first. It's sad news. Your uncle... he's gone. Peacefully.",
		"I'm sorry. Your uncle passed. It says he didn't suffer.",
	},
	Replies = {
		"*sits heavily* ...Thank you for saying it kindly.",
		"Peacefully. Good. That's... good. *stares at the ground*",
		{ Text = "*nods, and says nothing for a long while*", When = { Nature = { "Stoic", "Proud" } } },
		{ Text = "*bursts into tears* I'm sorry... I'm sorry, {Sir}...", When = { Nature = { "Timid", "Meek" } } },
	},
}

Options.VL_DeathLie = {
	Label = "Lie: all is well",
	Mood = 6,
	Sets = { "VL_LetterLie" },
	Next = "Chat",
	Player = { "Your uncle sends greetings. All is well with him.", "Just news from home. Everyone's healthy." },
	Replies = {
		"Oh good! Good! I worried, with the winter he had.",
		{ Text = "Healthy! Then {Someone}'s rumor was nonsense. Ha!", When = { Nature = Gossip } },
		{ Text = "Of course. Our family is strong stock.", When = { Nature = Proud } },
		{ Text = "Oh, thank the kami! I had such a dream about him...", When = { Nature = Coward } },
	},
}

Options.VL_GriefStay = {
	Label = "Stay a while",
	Bond = 4,
	Next = "Chat",
	Player = { "*sits in silence beside {N.Him}*", "I'll stay a moment, if you'd like." },
	Replies = {
		"...Thank you. It's easier, not alone.",
		"He'd have liked you. He liked anyone who sat still long enough to listen.",
		{ Text = "*leans against the wall beside you* ...Mm.", When = { Nature = Stoic } },
	},
}

Options.VL_GriefIncense = {
	Label = "Light incense",
	Bond = 3,
	Mood = 4,
	Next = "Chat",
	Player = { "Light incense for him at the temple tonight.", "Burn incense for him. He'll know." },
	Replies = {
		"Yes. Yes, I'll go to {Priest} tonight. Thank you, {Sir}.",
		"Incense... and his favourite pickles on the altar. He'd want the pickles more.",
	},
}

Options.VL_GriefLeave = {
	Label = "Leave them be",
	Next = "End",
	Player = { "I'll leave you be.", "*bows quietly and steps away*" },
	Replies = { "...Thank you. I'd like to be alone.", "*nods without looking up*" },
}

Options.VL_DebtPlain = {
	Label = "Read it plainly",
	Trust = 2,
	Sets = { "VL_LetterTruth", "VL_LetterDebt" },
	Next = "VL_DebtAfter",
	Player = {
		"A lender in the post town. You owe forty Tetsu by the new moon.",
		"A debt notice. Forty Tetsu by the new moon, or they take the field.",
	},
	Replies = {
		{ Text = "Forty?! I borrowed ten! Ten! The interest... oh, kami.", When = { Nature = Coward } },
		{ Text = "Forty. ...{N.Father}'s old debt, then. I'll pay it. Somehow.", When = { Nature = Proud } },
		{ Text = "That snake! Wait. Don't tell anyone. Please. Not anyone.", When = { Nature = Gossip } },
		{ Text = "Let them come. I'll show them the field, all right. With a hoe.", When = { Nature = Brave } },
		{ Text = "Forty... we'll eat less. We always manage.", When = { Nature = Meek } },
		{ Text = "...So.", When = { Nature = Stoic } },
		{ Text = "Th-the field? But that's all we have...", When = { Nature = Timid } },
	},
}

Options.VL_DebtPayAll = {
	Label = "Pay the debt (30)",
	Spend = 30,
	Bond = 12,
	Mood = 8,
	Sets = { "VL_LetterTruth", "VL_LetterDebt", "VL_PaidDebt" },
	Next = "Chat",
	Player = {
		"*reads it, then presses coin into {N.His} hand* For this debt. Don't argue.",
		"A debt notice. Here, thirty Tetsu. Pay the snake and keep your field.",
	},
	Replies = {
		"A debt? And you're paying it? {Sir}, I can't... I...",
		{ Text = "I don't take charity. ...I'll take a loan. And repay it. I swear it.", When = { Nature = Proud } },
		{ Text = "*bows to the ground* ...I won't forget.", When = { Nature = Stoic } },
		{ Text = "A stranger paying my debts! Nobody will believe me! Thank you, thank you!", When = { Nature = Gossip } },
		{ Text = "*clutches the coins, shaking* Why would you... thank you...", When = { Nature = Shy } },
	},
}

Options.VL_DebtLie = {
	Label = "Lie: a greeting",
	Mood = 4,
	Sets = { "VL_LetterLie" },
	Next = "Chat",
	Player = { "Just greetings from a merchant you once sold to.", "Nothing much. Someone in town wishes you well." },
	Replies = {
		"Oh! How nice. People are kind, sometimes.",
		{ Text = "A merchant? Which one? What did he look like?", When = { Nature = Gossip } },
		{ Text = "Hm. Good. I'd feared worse.", When = { Nature = { "Proud", "Stoic" } } },
	},
}

Options.VL_DebtPayPart = {
	Label = "Help pay (20)",
	Spend = 20,
	Bond = 9,
	Sets = { "VL_PaidDebt" },
	Next = "Chat",
	Player = { "Here's twenty. It's half the way there.", "*hands over twenty Tetsu* Start with this." },
	Replies = {
		"Twenty... with the rice money, that's enough! {Sir}, I...",
		{ Text = "I'll repay every Tetsu. You have my word, and my family's.", When = { Nature = Proud } },
		{ Text = "*just stares at the coins, then at you*", When = { Nature = { "Stoic", "Timid" } } },
	},
}

Options.VL_DebtHeadman = {
	Label = "See the headman",
	Trust = 2,
	Next = "Chat",
	Player = { "Take this to {Headman}. A debt like this needs witnesses.", "Show the headman. Forty from ten is robbery." },
	Replies = {
		"{Headman}... yes. If anyone can shame a lender, it's that one.",
		{ Text = "Beg the headman? ...Maybe. Maybe it's time.", When = { Nature = Proud } },
		{ Text = "M-me? Go to the headman? ...Would you come with me? No, no, I'll go.", When = { Nature = Shy } },
	},
}

Options.VL_LovePlain = {
	Label = "Read it as written",
	Trust = 2,
	Sets = { "VL_LetterTruth", "VL_LoveLetter" },
	Next = "VL_LoveAfter",
	Player = {
		{ Text = "'Meet me by the shrine gate at dusk. I've waited three summers.' Signed, {Someone}.", When = { Gender = { "Female" } } },
		{ Text = "'Meet me by the shrine gate at dusk. I've waited three summers.' Signed, {Woman}.", When = { Gender = { "Male" } } },
	},
	Replies = {
		{ Text = "*turns crimson* Th-them? Really? Read it again. No! Don't!", When = { Nature = Timid } },
		{ Text = "Dusk? At the shrine? What if it's a trick? What if it's bandits?", When = { Nature = Coward } },
		{ Text = "No! Oh, no, no. Best day of my life, and I can't tell anyone!", When = { Nature = Gossip } },
		{ Text = "Hmph. Three summers? They took their time.", When = { Nature = Proud } },
		{ Text = "*long pause* ...Hm. *a small smile*", When = { Nature = Stoic } },
		{ Text = "Me? Someone wrote... to me? There must be a mistake.", When = { Nature = Meek } },
		{ Text = "Ha! Finally! I thought I'd have to write one myself!", When = { Nature = Brave } },
	},
}

Options.VL_LoveLoud = {
	Label = "Read it out loud",
	Trust = -2,
	Mood = -8,
	Stress = 5,
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "*loudly, for the whole street* 'MY DEAREST, MEET ME AT DUSK...'", "*clears throat, booming* 'I'VE WAITED THREE SUMMERS!'" },
	Replies = {
		{ Text = "Ha! Louder! Let {Woman} hear it. She said nobody would ever want me!", When = { Nature = Gossip } },
		{ Text = "Stop that! STOP! Give it here!", When = { Nature = Proud } },
		{ Text = "*snatches the letter and runs*", When = { Nature = Timid }, Next = "End" },
		{ Text = "Shh! Shhh! Kami, the whole village heard!", When = { Nature = Coward } },
		{ Text = "*laughing and swatting you* Give it back, you menace!", When = { Nature = Brave } },
		{ Text = "...Enough.", When = { Nature = Stoic } },
		{ Text = "Please... please don't...", When = { Nature = Meek } },
	},
}

Options.VL_LoveLie = {
	Label = "Lie: a tax notice",
	Mood = -4,
	Sets = { "VL_LetterLie" },
	Next = "Chat",
	Player = { "It's... a tax notice. From the magistrate's office.", "Just a notice about rice levies. Nothing personal." },
	Replies = {
		"Hmph. And I'd hoped it was something nice.",
		{ Text = "Taxes?! More?! Oh, we'll starve.", When = { Nature = Coward } },
		{ Text = "Taxes again. Of course. Thank you.", When = { Nature = { "Proud", "Stoic" } } },
	},
}

Options.VL_LoveGo = {
	Label = "Go to the shrine",
	Bond = 4,
	Mood = 6,
	Sets = { "VL_LoveGo" },
	Next = "Chat",
	Player = { "Go. Dusk isn't far. Wear your good sash.", "Three summers is long enough. Go tonight." },
	Replies = {
		"Tonight... yes. Yes! Oh, what do I wear? Never mind. Thank you, {Sir}!",
		{ Text = "I... I'll go. If my legs let me.", When = { Nature = Shy } },
		{ Text = "I was going anyway. ...But thank you.", When = { Nature = Proud } },
		{ Text = "*folds the letter carefully into {N.His} sleeve* ...Yes.", When = { Nature = Stoic } },
	},
}

Options.VL_LoveWait = {
	Label = "Make them wait",
	Trust = 1,
	Mood = 3,
	Next = "Chat",
	Player = { "Make them wait a day. Let them sweat.", "Don't rush. Three summers can be four days." },
	Replies = {
		"Ha! You're wicked. ...One day, then.",
		{ Text = "Ha! Yes. One day. Maybe two.", When = { Nature = Proud } },
		{ Text = "W-wait? But what if they give up?", When = { Nature = Timid } },
		{ Text = "Wait? I'll burst! I'll tell everyone before dusk!", When = { Nature = Gossip } },
	},
}

-- Later: a lie about the letter came out.
table.insert(Openers, {
	Id = "VL_LetterLieFound",
	When = { Role = Villager, Flag = "VL_LetterLie" },
	Node = "VL_LetterLieNode",
	Lines = {
		{ Text = "{Sir}. {Priest} read me that letter again. It didn't say what you told me.", When = { Nature = AnyNature }, More = { "Why? Why would you lie to me?" } },
		{ Text = "You lied to me about that letter. The priest read me the truth. Explain yourself.", When = { Nature = Proud } },
		{ Text = "The letter... it wasn't what you said. Was it a joke? Are you angry with me?", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "You lied about my letter. I'd like to know why, before I decide what to think of you.", When = { Nature = Brave } },
	},
})

Nodes.VL_LetterLieNode = { "VL_LieSpare", "VL_LieSorry", "VL_LieJoke", "VL_LieSilent" }

Options.VL_LieSpare = {
	Label = "To spare you",
	Bond = -2,
	Clears = { "VL_LetterLie" },
	Next = "Chat",
	Player = { "The truth seemed cruel. I wanted to spare you.", "I couldn't bring myself to say it." },
	Replies = {
		{ Text = "...I suppose you meant it kindly. But it was mine to know.", When = { Nature = Meek } },
		{ Text = "Spare me? I'm no child. Don't do it again.", When = { Nature = Proud } },
		{ Text = "Kind, and wrong. The truth is a kindness too.", When = { Nature = Brave } },
		{ Text = "...Understood. Don't.", When = { Nature = Stoic } },
		{ Text = "Spare me! I found out last of anyone! Do you know how that felt?", When = { Nature = Gossip } },
		{ Text = "I... I see. Thank you, I think.", When = { Nature = { "Coward", "Timid" } } },
	},
}

Options.VL_LieSorry = {
	Label = "I'm sorry",
	Bond = 2,
	Mood = 4,
	Clears = { "VL_LetterLie" },
	Next = "Chat",
	Player = { "I'm sorry. I shouldn't have lied.", "*bows* That was wrong of me. Forgive me." },
	Replies = {
		"...Alright. Thank you for saying it.",
		"Mm. We'll say no more of it.",
		{ Text = "Hmph. An apology. Rarer than an honest lender. Accepted.", When = { Nature = Proud } },
	},
}

Options.VL_LieJoke = {
	Label = "It was a joke",
	Bond = -8,
	Mood = -10,
	Stress = 8,
	Clears = { "VL_LetterLie" },
	Next = "End",
	Player = { "Only a joke. Lighten up.", "Ha. You should've seen your face." },
	Replies = {
		"A joke. My letter. My family. A joke. Get away from me.",
		{ Text = "Laugh again and see what happens, swordsman.", When = { Nature = Brave } },
		{ Text = "*turns away, shaking*", When = { Nature = Shy } },
	},
}

Options.VL_LieSilent = {
	Label = "Say nothing",
	Bond = -3,
	Next = "End",
	Player = { "*says nothing*", "..." },
	Replies = { "...I see. Nothing to say. Then I've nothing more for you either.", "Hmph. Silence. That's an answer too." },
}

-- Later: the one told the truth comes back to say what happened next.
table.insert(Openers, {
	Id = "VL_LetterBack",
	When = { Role = Villager, Standing = Civil, Flag = "VL_LetterTruth" },
	Node = "VL_LetterBackNode",
	Lines = {
		{ Text = "I burned incense for my uncle, {Sir}. I told him a stranger read me the news kindly.", When = { Flag = "VL_LetterDeath" } },
		{ Text = "The lender's man came about that letter. Thanks to you, I wasn't caught unready.", When = { Flag = "VL_LetterDebt" } },
		{ Text = "The debt's paid, {Sir}. The field is ours. My family says your name at supper.", When = { Flag = "VL_PaidDebt" } },
		{ Text = "I went to the shrine at dusk. ...We're to marry after the harvest, {Sir}!", When = { Flag = "VL_LoveGo" } },
		{ Text = "I went. We talked until the temple bell. I haven't slept since, {Sir}.", When = { Flag = "VL_LoveGo" } },
		{ Text = "That letter, {Sir}... I've read it a hundred times. Well. Looked at it.", When = { Flag = "VL_LoveLetter" } },
	},
})

Nodes.VL_LetterBackNode = { "VL_LetterGlad", "VL_AskWork", "VL_Farewell" }

Options.VL_LetterGlad = {
	Label = "I'm glad",
	Bond = 3,
	Mood = 5,
	Next = "Chat",
	Player = {
		{ Text = "Congratulations! Truly.", When = { Flag = "VL_LoveGo" } },
		{ Text = "Good. Keep that field.", When = { Flag = "VL_PaidDebt" } },
		{ Text = "He'd be glad you remembered him.", When = { Flag = "VL_LetterDeath" } },
		{ Text = "Glad I could read it for you." },
	},
	Replies = {
		"You're a good soul, {Sir}. Most would've just walked by.",
		{ Text = "Come to the wedding! I mean it. Bring nothing but yourself.", When = { Flag = "VL_LoveGo" } },
		"*smiles* 'Learn your characters,' {N.Father} always said. I think I'll learn them now.",
	},
}

--------------------------------------------------------------------------------------------------
-- A woman at the well, fed up with her mother-in-law or her husband
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Well",
	When = { Role = Villager, Gender = { "Female" }, Standing = Civil, Time = Daytime },
	Node = "VL_WellStart",
	Lines = {
		{ Text = "You there. Hold this bucket. No, just stand there. Do you know what my mother-in-law said?", Sets = { "VL_WellMIL@900" } },
		{ Text = "That woman! My mother-in-law! About my rice! *slams the bucket down* Sorry. {Sir}.", Sets = { "VL_WellMIL@900" } },
		{ Text = "Husbands, {Sir}. Tell me why the kami made them. Mine sold our good pot for sake.", Sets = { "VL_WellHusband@900" } },
		{ Text = "{N.Spouse} snored so loud last night the dog left home. The dog, {Sir}!", Sets = { "VL_WellHusband@900" } },
		{ Text = "Oh... sorry, {Sir}. It's my mother-in-law again. Never mind me.", When = { Nature = Timid }, Sets = { "VL_WellMIL@900" } },
		{ Text = "{Sir}, a word of advice: never marry. Or if you must, marry an orphan.", When = { Nature = { "Gossip", "Brave" } }, Sets = { "VL_WellMIL@900" } },
		{ Text = "*hauls the bucket up, muttering* ...{N.Spouse}. Useless. Utterly.", When = { Nature = Stoic }, Sets = { "VL_WellHusband@900" } },
	},
})

Nodes.VL_WellStart = { "VL_WellListen", "VL_WellJoke", "VL_WellAvoid" }
Nodes.VL_WellRant = { "VL_WellSide", "VL_WellDefend", "VL_WellStand", "VL_Farewell" }

Options.VL_WellListen = {
	Label = "What happened?",
	Trust = 2,
	Next = "VL_WellRant",
	Player = {
		{ Text = "What did she say?", When = { Flag = "VL_WellMIL" } },
		{ Text = "What's he done now?", When = { Flag = "VL_WellHusband" } },
		"Tell me what happened.",
	},
	Replies = {
		{ Text = "That my rice is gluey, my sewing crooked, and {N.Son} has her nose. Her nose!", When = { Flag = "VL_WellMIL" } },
		{ Text = "She rearranged my kitchen. Again. Then told {Woman} I keep a filthy house!", When = { Flag = "VL_WellMIL" } },
		{ Text = "She says I walk too loud. Too loud! I walk like a ghost in that house!", When = { Flag = "VL_WellMIL" } },
		{ Text = "He sold the good iron pot. For sake. Then came home and asked what's for supper!", When = { Flag = "VL_WellHusband" } },
		{ Text = "He promised to fix the roof before the rains. That was two rains ago, {Sir}.", When = { Flag = "VL_WellHusband" } },
		{ Text = "He told the whole teahouse my cooking gives him dreams. Bad dreams.", When = { Flag = "VL_WellHusband" } },
		"Family, {Sir}. That's what happened. Family.",
	},
}

Options.VL_WellJoke = {
	Label = "Sounds like love",
	Trust = 1,
	Mood = 3,
	Next = "VL_WellRant",
	Player = { "Sounds like a happy family to me.", "Ah, family. The sweetest war." },
	Replies = {
		{ Text = "Love! Ha! She told {Someone} I trapped her son with a love charm.", When = { Flag = "VL_WellMIL" } },
		{ Text = "Love. He loves sake, his pipe and his naps. I come fourth. On good days.", When = { Flag = "VL_WellHusband" } },
		"War, yes. Sweet, no. Sit, and hear what love sounds like.",
	},
}

Options.VL_WellAvoid = {
	Label = "I should go",
	Next = "End",
	Player = { "I should be going.", "Ah... I've an errand." },
	Replies = {
		"Go, then. Nobody listens to me in this village.",
		{ Text = "Run! Everyone runs from a woman with a full bucket.", When = { Nature = { "Brave", "Gossip" } } },
		{ Text = "Of course. Forgive me for grumbling.", When = { Nature = Meek } },
	},
}

Options.VL_WellSide = {
	Label = "That's unbearable",
	Bond = 4,
	Mood = 8,
	Next = "Chat",
	Player = {
		{ Text = "That's unbearable. I'd have thrown the bucket at her.", When = { Flag = "VL_WellMIL" } },
		{ Text = "That's unbearable. I'd have thrown the bucket at him.", When = { Flag = "VL_WellHusband" } },
		"That's unbearable. You deserve better.",
	},
	Replies = {
		{ Text = "Doesn't it sound awful! I knew you'd understand. Nobody else does!", When = { Nature = Gossip } },
		{ Text = "Ha! I nearly did, once. The bucket's still dented.", When = { Nature = Brave } },
		{ Text = "You think so? ...Maybe I'm not so terrible after all.", When = { Nature = Meek } },
		{ Text = "Finally, someone with sense.", When = { Nature = Proud } },
		{ Text = "*nods grimly*", When = { Nature = Stoic } },
		{ Text = "R-really? You think...? Thank you.", When = { Nature = Timid } },
		{ Text = "Shh! Not so loud! If they hear... but yes. Yes.", When = { Nature = Coward } },
	},
}

Options.VL_WellDefend = {
	Label = "They may mean well",
	Trust = 1,
	Mood = -4,
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = {
		{ Text = "Maybe she means well, in her way.", When = { Flag = "VL_WellMIL" } },
		{ Text = "Maybe he means well, in his way.", When = { Flag = "VL_WellHusband" } },
		"Perhaps they mean well.",
	},
	Replies = {
		{ Text = "Means well! Whose side are you on?", When = { Nature = Proud } },
		{ Text = "...Maybe. Maybe it's me.", When = { Nature = Meek } },
		{ Text = "Ha! You haven't lived with it.", When = { Nature = Brave } },
		{ Text = "Oh, you sound just like {Woman}. Traitor.", When = { Nature = Gossip } },
		{ Text = "...Hm. Perhaps.", When = { Nature = Stoic } },
		{ Text = "I... yes... maybe...", When = { Nature = { "Timid", "Coward" } } },
	},
}

Options.VL_WellStand = {
	Label = "Stand up to it",
	Trust = 2,
	Sets = { "VL_WellStood" },
	Next = "Chat",
	Player = {
		{ Text = "Tell her plainly. Today. Before you lose your nerve.", When = { Flag = "VL_WellMIL" } },
		{ Text = "Tell him plainly. Today. Before you lose your nerve.", When = { Flag = "VL_WellHusband" } },
		"Say it plainly. Today. Before you lose your nerve.",
	},
	Replies = {
		{ Text = "You're right. Today. Hold my bucket, I'm going now!", When = { Nature = Brave } },
		{ Text = "I will. And they'll listen.", When = { Nature = Proud } },
		{ Text = "M-me? I couldn't... could I? ...Maybe I could.", When = { Nature = Timid } },
		{ Text = "Kami, no! It would be... well... maybe a little. Just a little.", When = { Nature = Coward } },
		{ Text = "I've never once... but perhaps it's time.", When = { Nature = Meek } },
		{ Text = "Oh, I'll do it in front of everyone. That'll teach them.", When = { Nature = Gossip } },
		{ Text = "...Yes.", When = { Nature = Stoic } },
	},
}

-- Later: she did stand up for herself.
table.insert(Openers, {
	Id = "VL_WellAfter",
	When = { Role = Villager, Gender = { "Female" }, Flag = "VL_WellStood" },
	Node = "VL_WellAfterNode",
	Lines = {
		{ Text = "I did it, {Sir}! I said it all. They went pale and then... made me tea. Tea!", When = { Flag = "VL_WellStood" } },
		{ Text = "I told them what you said. Not a word to me in three days since. It's wonderful.", When = { Flag = "VL_WellStood" } },
		{ Text = "I stood up for myself. Now the house is as cold as a winter shrine. Thank you SO much.", When = { Flag = "VL_WellStood" } },
	},
})

Nodes.VL_WellAfterNode = { "VL_WellProud", "VL_WellWrong", "VL_Farewell" }

Options.VL_WellProud = {
	Label = "Well done",
	Bond = 3,
	Mood = 6,
	Clears = { "VL_WellStood" },
	Next = "Chat",
	Player = { "Well done. That took courage.", "Good. About time." },
	Replies = {
		"It felt like setting down a rice sack I'd carried for years.",
		"Hmph. If the house burns down, I'm blaming you. ...Thank you.",
		{ Text = "I-I still can't believe I did it.", When = { Nature = Shy } },
	},
}

Options.VL_WellWrong = {
	Label = "Bad advice?",
	Trust = 2,
	Clears = { "VL_WellStood" },
	Next = "Chat",
	Player = { "Did I give you bad advice?", "Should I have kept quiet?" },
	Replies = {
		"Ha! No. It needed saying. Even if supper's been cold since.",
		"Bad? No. Loud, maybe. But not bad.",
		{ Text = "Maybe. But it's the first good sleep I've had in years.", When = { Nature = { "Stoic", "Proud" } } },
	},
}

--------------------------------------------------------------------------------------------------
-- Mistaken for a famous swordsman
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Famous",
	When = { Role = Villager, Standing = { "Stranger" }, Met = false },
	Node = "VL_FamousStart",
	Chance = 0.7,
	Lines = {
		"Wait... that walk, that sword... you're the Crane of the Western Road! Aren't you?",
		{ Text = "Kami above! The Crane of the Western Road, here! Everyone said you'd died!", When = { Nature = Gossip } },
		{ Text = "Y-you're... the Crane? Who cut down eight bandits at Hiyoshi bridge? Please don't...", When = { Nature = Coward } },
		{ Text = "I know that stance. The Crane of the Western Road! I've waited years for this!", When = { Nature = Brave } },
		{ Text = "Hm. You're the one they call the Crane, aren't you? I'm not impressed. ...Are you?", When = { Nature = Proud } },
		{ Text = "Excuse me... um... are you... the Crane? From the songs?", When = { Nature = Timid } },
	},
})

Nodes.VL_FamousStart = { "VL_FameDeny", "VL_FameClaim", "VL_FameWho", "VL_FameLeave" }
Nodes.VL_FameInsist = { "VL_FameReally", "VL_FameGiveIn" }
Nodes.VL_FameLie = { "VL_FameSign", "VL_FameMeal", "VL_FameConfess", "VL_FameFly" }

Options.VL_FameDeny = {
	Label = "That's not me",
	Trust = 2,
	Next = "Chat",
	Player = { "I'm no one famous. Just a traveler.", "You have the wrong person." },
	Replies = {
		{ Text = "Oh. Oh, of course. The Crane's taller, I think. Forgive me, {Sir}.", Next = "Chat" },
		{ Text = "Ha! So humble! Just like the songs. 'The Crane denies the Crane.'", Next = "VL_FameInsist" },
		{ Text = "Oh thank the kami. I mean... forgive me. I mean... {GoodDay}!", When = { Nature = Coward } },
		{ Text = "Modest! That's exactly what the Crane would say! I must tell everyone!", When = { Nature = Gossip }, Next = "VL_FameInsist" },
		{ Text = "Hmph. I thought not. The Crane wouldn't wear such worn sandals.", When = { Nature = Proud } },
		{ Text = "You can't fool me. That's a sword hand if ever I saw one.", When = { Nature = Brave }, Next = "VL_FameInsist" },
		{ Text = "Oh... sorry... *hides behind the nearest post*", When = { Nature = Timid } },
	},
}

Options.VL_FameClaim = {
	Label = "Indeed, I am",
	Trust = 3,
	Sets = { "VL_FakeCrane" },
	Next = "VL_FameLie",
	Player = { "*straightens* You've a good eye. I am.", "Shh. Not so loud. Yes, it's me." },
	Replies = {
		{ Text = "I knew it! I knew it! Oh, {Woman} will die of envy!", When = { Nature = Gossip } },
		{ Text = "Th-then please, spare our village! We've no bandits, I swear!", When = { Nature = Coward } },
		{ Text = "Ha! Then show me the Falling Crane cut! Just once!", When = { Nature = Brave } },
		{ Text = "...Well. You're shorter than I imagined.", When = { Nature = Proud } },
		{ Text = "*bows so low {N.His} forehead nearly touches the dirt*", When = { Nature = Timid } },
		{ Text = "An honor! I'm not worthy to stand in your shadow!", When = { Nature = Meek } },
		{ Text = "*eyes widen slightly* ...Hm.", When = { Nature = Stoic } },
	},
}

Options.VL_FameWho = {
	Label = "Who's the Crane?",
	Once = "VL_FameWho",
	Next = "VL_FamousStart",
	Player = { "And who is this Crane?", "Who's that, exactly?" },
	Replies = {
		{
			Text = "Who?! The swordsman who held Hiyoshi bridge alone! Eight bandits, one cut each!",
			More = { "They say the Crane never draws twice, and never takes coin from the poor." },
		},
		{
			Text = "The wandering sword of the songs! Saved a whole village from fire, then vanished at dawn.",
			More = { "Some say the Crane's a ghost. Some say a fox. I say you look just like the woodblocks." },
		},
	},
}

Options.VL_FameLeave = {
	Label = "Walk away",
	Next = "End",
	Player = { "*smiles and walks on*", "*says nothing and keeps walking*" },
	Replies = { "Wait! Was that a yes? ...Crane!", "A mysterious silence. Just like the songs!" },
}

Options.VL_FameReally = {
	Label = "I'm truly not",
	Trust = 2,
	Next = "Chat",
	Player = { "Truly. I've never seen Hiyoshi bridge.", "I swear on my sword, I'm not." },
	Replies = {
		"...On the sword. Then it's true. A pity, {Sir}. You'd make a fine Crane.",
		{ Text = "Ah. Well. Don't tell anyone I asked. I already told {Woman}.", When = { Nature = Gossip } },
	},
}

Options.VL_FameGiveIn = {
	Label = "...Fine. I am.",
	Sets = { "VL_FakeCrane" },
	Next = "VL_FameLie",
	Player = { "*sighs* Fine. You've caught me.", "Alright. Keep it quiet." },
	Replies = { "I knew it! Your secret's safe with me! Mostly!", "Ha! I can always tell. Always!" },
}

Options.VL_FameSign = {
	Label = "Draw them a crane",
	Trust = 2,
	Mood = 8,
	Next = "Chat",
	Player = { "*scratches a little crane onto {N.His} sandal strap*", "*draws a crane in the dirt with a stick*" },
	Replies = {
		{ Text = "I'll never wash it! Never!", When = { Nature = Gossip } },
		{ Text = "I'll hang it over the door. Bandits will flee!", When = { Nature = Coward } },
		{ Text = "Hmph. I'll keep it. For my children. Not for me.", When = { Nature = Proud } },
		{ Text = "*stares at it, speechless*", When = { Nature = { "Timid", "Stoic" } } },
		{ Text = "A real Crane crane! Ha! {Someone} will choke on his tea!", When = { Nature = Brave } },
		{ Text = "For me? Truly? I... thank you.", When = { Nature = Meek } },
	},
}

Options.VL_FameMeal = {
	Label = "Hungry, actually",
	Give = { Item = "Medium Cooked Meat", Count = 1 },
	Next = "Chat",
	Player = { "Fighting bandits is hungry work, you know.", "The Crane hasn't eaten since the bridge." },
	Replies = {
		"Of course! Here, take this. The Crane eats at my table! Ha!",
		{ Text = "Hmph. Take it. Don't go singing that I'm stingy.", When = { Nature = Proud } },
		{ Text = "*hands over food without a word, then bows*", When = { Nature = Stoic } },
		{ Text = "Take it, take it! Remember my name when they write the next song!", When = { Nature = Gossip } },
	},
}

Options.VL_FameConfess = {
	Label = "Actually, I lied",
	Trust = 1,
	Mood = -6,
	Clears = { "VL_FakeCrane" },
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "I'm sorry. I lied. I'm not the Crane.", "...I'm not, actually. I couldn't resist." },
	Replies = {
		{ Text = "Ha! You had me! Well played, liar.", When = { Nature = Brave } },
		{ Text = "I knew it. I knew it all along.", When = { Nature = Proud } },
		{ Text = "WHAT? But I already told {Woman}! Oh, no...", When = { Nature = Gossip } },
		{ Text = "...So I bowed to nobody? ...Good. Less frightening.", When = { Nature = Coward } },
		{ Text = "Oh... it's alright. I'm used to being fooled.", When = { Nature = Meek } },
		{ Text = "*quietly* ...oh.", When = { Nature = Timid } },
		{ Text = "...Hm.", When = { Nature = Stoic } },
	},
}

Options.VL_FameFly = {
	Label = "The Crane must fly",
	Next = "End",
	Player = { "The road calls. The Crane must fly.", "*turns with a flourish* Farewell." },
	Replies = { "Fly well, Crane! I'll tell no one! ...Almost no one!", "*watches you go, hands clasped*" },
}

-- Later: the lie about being the Crane catches up.
table.insert(Openers, {
	Id = "VL_FameBack",
	When = { Role = Villager, Flag = "VL_FakeCrane" },
	Node = "VL_FameBackNode",
	Lines = {
		{ Text = "{Sir}! A pilgrim says the Crane is in the capital this very week. So who are you?", When = { Flag = "VL_FakeCrane" } },
		{ Text = "Crane! I told {Someone} you were here. He's been sharpening a hoe to challenge you!", When = { Flag = "VL_FakeCrane" } },
		{ Text = "The songs say the Crane has a scar over one eye. You don't. Explain, please.", When = { Flag = "VL_FakeCrane" } },
	},
})

Nodes.VL_FameBackNode = { "VL_FameTruth", "VL_FameDouble", "VL_Farewell" }

Options.VL_FameTruth = {
	Label = "I'm not the Crane",
	Bond = -3,
	Mood = -4,
	Clears = { "VL_FakeCrane" },
	Next = "Chat",
	Player = { "Alright. I'm not the Crane. Never was.", "I lied. I'm sorry." },
	Replies = {
		{ Text = "Ha! I knew something was off. You owe me a meal, liar.", When = { Nature = Brave } },
		{ Text = "Liar. Next time, I'll not believe a word you say.", When = { Nature = Proud } },
		{ Text = "Oh, this is a better story anyway! 'The False Crane!'", When = { Nature = Gossip } },
		{ Text = "It's alright... I wanted it to be true, that's all.", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "Then nobody will protect us from bandits? ...Oh dear.", When = { Nature = Coward } },
		{ Text = "...Hm. Noted.", When = { Nature = Stoic } },
	},
}

Options.VL_FameDouble = {
	Label = "Songs exaggerate",
	Trust = -1,
	Mood = 4,
	Next = "Chat",
	Player = { "The songs exaggerate. The scar healed.", "There's more than one Crane. Ask no more." },
	Replies = {
		"Healed! Of course! Forgive me for doubting, great Crane!",
		"...Mm. Healed. Right. And the one in the capital?",
		{ Text = "*narrows eyes* Hm. Hmmm.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "More than one?! A whole flock of Cranes! Oh, I must tell everyone!", When = { Nature = Gossip } },
	},
}

--------------------------------------------------------------------------------------------------
-- A warning about the fox spirit on the cedar path
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Fox",
	When = { Role = Villager, Standing = Civil, Time = Late },
	Node = "VL_FoxStart",
	Lines = {
		"Careful on the cedar path tonight, {Sir}. A fox-woman walks there after dark.",
		{ Text = "D-don't go past the old cedars after dark, {Sir}! The fox is out there. I've heard her laugh.", When = { Nature = Coward } },
		{ Text = "Not going up the cedar path tonight, are you? {Someone} did. Came back married to a fox!", When = { Nature = Gossip } },
		{ Text = "Cedar path. Night. Don't.", When = { Nature = Stoic } },
		{ Text = "I don't believe in yokai, mind you. But I'd not take the cedar path tonight.", When = { Nature = Proud } },
		{ Text = "A fox spirit walks the cedar path at night, they say. I'd go look myself, but my knee...", When = { Nature = Brave } },
		{ Text = "Um... {Sir}... the cedar path... at night... there's a... a fox. A spirit fox.", When = { Nature = Timid } },
	},
})

Nodes.VL_FoxStart = { "VL_FoxTell", "VL_FoxScoff", "VL_FoxThanks" }
Nodes.VL_FoxLore = { "VL_FoxWard", "VL_FoxCharm", "VL_FoxHunt", "VL_Farewell" }
Nodes.VL_FoxDared = { "VL_FoxHunt", "VL_FoxBackDown", "VL_Farewell" }

Options.VL_FoxTell = {
	Label = "Tell me more",
	Trust = 1,
	Next = "VL_FoxLore",
	Player = { "A fox-woman? Tell me.", "What does she do?" },
	Replies = {
		{
			Text = "She looks like a lovely woman with a lantern. Asks travelers the way to the shrine.",
			More = { "Follow her and you walk till dawn, and wake in a rice paddy with your coin gone." },
		},
		{
			Text = "Three winters back, a peddler followed a lantern into the cedars.",
			More = { "They found his sandals by the shrine. Neatly paired. Facing the wrong way." },
		},
		{
			Text = "She laughs like a bell. Then you hear your own name. Then... nobody knows.",
			When = { Nature = Coward },
			More = { "*shudders* {N.Father} heard his name once. Never walked that path again." },
		},
	},
}

Options.VL_FoxScoff = {
	Label = "A fox is a fox",
	Mood = -2,
	Next = "VL_FoxDared",
	Player = { "A fox is just a fox.", "Superstition. Nothing more." },
	Replies = {
		{ Text = "Don't say that! Not after dark! She'll hear you!", When = { Nature = Coward } },
		{ Text = "Hm. I said the same. Once.", When = { Nature = Proud } },
		{ Text = "That's exactly what {Someone} said! The very night before!", When = { Nature = Gossip } },
		{ Text = "Is it? Then you won't mind walking it tonight, will you?", When = { Nature = Brave } },
		{ Text = "...Then walk it.", When = { Nature = Stoic } },
		{ Text = "P-please don't mock her... not where she can hear...", When = { Nature = { "Timid", "Meek" } } },
	},
}

Options.VL_FoxThanks = {
	Label = "I'll be careful",
	Trust = 2,
	Bond = 1,
	Next = "End",
	Player = { "Thank you. I'll keep to the road.", "I'll be careful." },
	Replies = {
		"Good. Keep to the lit road, and don't answer if someone calls your name.",
		{ Text = "Good. Good! And walk fast. And don't look back.", When = { Nature = Coward } },
		{ Text = "Mm.", When = { Nature = Stoic } },
	},
}

Options.VL_FoxWard = {
	Label = "How to ward her?",
	Once = "VL_FoxWard",
	Trust = 1,
	Next = "VL_FoxLore",
	Player = { "How do I keep her away?", "Is there a way to ward her off?" },
	Replies = {
		"Fried tofu at the fox shrine. Inari's foxes can't resist it, and she might be one of them.",
		"Wet your eyebrows with spit. A fox can't count wet eyebrows, so she can't bewitch you.",
		"Never answer your name after dark. Not once. Not even if it's my voice.",
		{ Text = "A charm from the shrine. I have one. Well. I have two. I could part with one.", When = { Nature = { "Gossip", "Coward" } } },
	},
}

Options.VL_FoxCharm = {
	Label = "Buy a charm (5)",
	Spend = 5,
	Bond = 2,
	Sets = { "VL_FoxCharm" },
	Next = "Chat",
	Player = { "Do you have a charm I could buy?", "I'll take a charm, if you have one." },
	Replies = {
		"*presses a paper charm into your hand* Blessed at the shrine. Keep it against your skin.",
		{ Text = "My last one! Well. My last one today.", When = { Nature = Gossip } },
		{ Text = "Take it! Take two! No, wait, I need the other one...", When = { Nature = Coward } },
		{ Text = "*hands it over* Close to the skin.", When = { Nature = Stoic } },
	},
}

Options.VL_FoxHunt = {
	Label = "I'll go find her",
	Sets = { "VL_FoxDare" },
	Next = "Chat",
	Player = { "Then I'll walk the cedar path tonight and meet her.", "Let me see this fox for myself." },
	Replies = {
		{ Text = "No! No, no... *clutches your sleeve* ...Fine! Don't say I didn't warn you!", When = { Nature = Coward } },
		{ Text = "Ha! Now that's a sword! Come back and tell me everything!", When = { Nature = Brave } },
		{ Text = "Your funeral, {Sir}.", When = { Nature = Proud } },
		{ Text = "Oh! Come back and tell me, I'll want every word!", When = { Nature = Gossip } },
		{ Text = "...Come back.", When = { Nature = Stoic } },
		{ Text = "Please... be careful. Please.", When = { Nature = { "Meek", "Timid" } } },
	},
}

Options.VL_FoxBackDown = {
	Label = "Perhaps not tonight",
	Trust = 1,
	Mood = 3,
	Next = "Chat",
	Player = { "...Perhaps I'll take the main road tonight.", "On second thought, the long way round." },
	Replies = {
		"Mm. Smart.",
		{ Text = "Ha! Wise. Even swords fear foxes.", When = { Nature = Brave } },
		{ Text = "Ha! Not so sure now, are you?", When = { Nature = Gossip } },
		{ Text = "Thank the kami. One less ghost on the path.", When = { Nature = Coward } },
	},
}

-- Later: the player said they'd walk the cedar path.
table.insert(Openers, {
	Id = "VL_FoxBack",
	When = { Role = Villager, Standing = Civil, Flag = "VL_FoxDare" },
	Node = "VL_FoxBackNode",
	Lines = {
		{ Text = "You! You walked the cedar path? And came back? Did you see her? Did she speak?", When = { Nature = AnyNature } },
		{ Text = "You're alive! Or... are you? Show me your shadow. *peers* ...Oh, thank the kami.", When = { Nature = Coward } },
		{ Text = "So. You walked the path. And? Don't tell me you saw nothing.", When = { Nature = Proud } },
		{ Text = "And you kept my charm on you? Good. That's why you came back. So? Did you see her?", When = { Flag = "VL_FoxCharm" } },
	},
})

Nodes.VL_FoxBackNode = { "VL_FoxSaw", "VL_FoxNothing", "VL_FoxRegards", "VL_Farewell" }

Options.VL_FoxSaw = {
	Label = "I saw her",
	Trust = 2,
	Mood = 4,
	Clears = { "VL_FoxDare" },
	Next = "Chat",
	Player = { "A lantern between the cedars. And laughter.", "She asked me the way to the shrine." },
	Replies = {
		{ Text = "*goes white* I told you! I told you!", When = { Nature = Coward } },
		{ Text = "I KNEW it! Oh, everyone must hear this!", When = { Nature = Gossip } },
		{ Text = "...Hm. Well. I never said she wasn't real.", When = { Nature = Proud } },
		{ Text = "And you didn't follow? Ha! Wiser than you look.", When = { Nature = Brave } },
		{ Text = "*long silence* ...Stay off that path.", When = { Nature = Stoic } },
		{ Text = "*hides behind a post*", When = { Nature = Timid } },
		{ Text = "Then you'll need a charm. Please, take care...", When = { Nature = Meek } },
	},
}

Options.VL_FoxNothing = {
	Label = "Just an old fox",
	Trust = 1,
	Clears = { "VL_FoxDare" },
	Next = "Chat",
	Player = { "Nothing but an old fox chewing a fish head.", "Cedars, owls, and one mangy fox." },
	Replies = {
		{ Text = "That's what she wants you to think!", When = { Nature = Coward } },
		{ Text = "There. I said it was nonsense. ...Mostly.", When = { Nature = Proud } },
		{ Text = "An old fox with a fish head? That's her. That's exactly her.", When = { Nature = Gossip } },
		{ Text = "Ha! A disappointment. Still, you went.", When = { Nature = Brave } },
		{ Text = "Mm.", When = { Nature = Stoic } },
		{ Text = "Oh... good. Good. That's... good.", When = { Nature = { "Timid", "Meek" } } },
	},
}

Options.VL_FoxRegards = {
	Label = "She knows your name",
	Trust = -1,
	Mood = -6,
	Clears = { "VL_FoxDare" },
	Next = "Chat",
	Player = { "*leans close* She knows your name, you know.", "She asked after you. By name." },
	Replies = {
		{ Text = "Don't! Don't say that! *flees indoors*", When = { Nature = { "Coward", "Timid" } }, Next = "End" },
		{ Text = "Ha! You devil! ...You're joking. You are joking?", When = { Nature = Brave } },
		{ Text = "Hmph. Childish.", When = { Nature = Proud } },
		{ Text = "She WHAT? ...You're teasing me. Aren't you? Aren't you?", When = { Nature = Gossip } },
		{ Text = "...Not funny.", When = { Nature = Stoic } },
		{ Text = "M-me? Why me? I've always left tofu at the shrine...", When = { Nature = Meek } },
	},
}

--------------------------------------------------------------------------------------------------
-- Rain: shelter under the eaves. Snow: a shared fire. Both can lead to a later visit.
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Shelter",
	When = { Role = Villager, Standing = Civil, Weather = { "Rain" } },
	Node = "VL_ShelterStart",
	Lines = {
		"{Sir}! You're soaked through. Come stand under the eaves till it eases.",
		"Don't stand out there like a scarecrow, {Sir}. There's room under the eaves.",
		{ Text = "The plum rains, {Sir}. They'll go on for days. Come under, at least.", When = { Season = { "Summer" } } },
		{ Text = "Ha! Rain! An umbrella maker's best friend. Come under, {Sir}, before you drown.", When = { Job = { "umbrella maker" } } },
		{ Text = "Good rain for the paddies, bad rain for travelers. Come under the eaves, {Sir}.", When = { Job = { "rice farmer" } } },
		{ Text = "Um... {Sir}? There's... room under the eaves. If you want. You don't have to.", When = { Nature = Timid } },
		{ Text = "Standing in the rain like a heron? Come under. No guest drowns at my door.", When = { Nature = Proud } },
		{ Text = "Come in out of the wet, {Sir}! And tell me everything while we wait.", When = { Nature = Gossip } },
	},
})

Nodes.VL_ShelterStart = { "VL_ShelterYes", "VL_ShelterNo" }
Nodes.VL_ShelterTalk = { "VL_ShelterQuiet", "VL_ShelterTale", "VL_ShelterAsk", "VL_ShelterGo" }
Nodes.VL_ShelterTea = { "VL_TeaYes", "VL_TeaNo" }

Options.VL_ShelterYes = {
	Label = "Gladly",
	Trust = 2,
	Mood = 4,
	Next = "VL_ShelterTalk",
	Player = { "*steps under the eaves, shaking off water*", "Thank you. Gladly." },
	Replies = {
		"There. Listen to it drum on the roof. I could sleep to that.",
		"{N.Mother} says rain on a traveler means good luck coming. We'll see.",
		{ Text = "Every drop is a coin, {Sir}! Listen to them fall!", When = { Job = { "umbrella maker" } } },
		{ Text = "*makes room silently*", When = { Nature = Stoic } },
		{ Text = "Mind the drip there— no, there. Sorry. The roof leaks.", When = { Nature = Coward } },
	},
}

Options.VL_ShelterNo = {
	Label = "Rain won't hurt me",
	Next = "Chat",
	Player = { "Rain never killed a swordsman.", "I'm already wet. No matter." },
	Replies = {
		"Suit yourself. You'll catch your death, mind.",
		{ Text = "Ha! A true road-dog.", When = { Nature = Brave } },
		{ Text = "Suit yourself, heron.", When = { Nature = Proud } },
		{ Text = "Of course. Forgive me.", When = { Nature = Meek } },
		{ Text = "Stubborn! I like stubborn.", When = { Nature = Gossip } },
	},
}

Options.VL_ShelterQuiet = {
	Label = "Listen to the rain",
	Once = "VL_ShelterQuiet",
	Trust = 2,
	Next = "VL_ShelterTea",
	Player = { "*listens to the rain in silence*", "*says nothing, watching the water fall*" },
	Replies = {
		{ Text = "*after a long while* ...Good rain.", When = { Nature = Stoic }, More = { "Wait here. Tea." } },
		{ Text = "...So! Silence. Hm. Did you hear about {Someone}'s goat?", When = { Nature = Gossip }, Next = "VL_ShelterTalk" },
		{ Text = "*relaxes a little* ...I like this. Most people talk too much.", When = { Nature = Timid }, More = { "I'll... I'll bring tea." } },
		{
			Text = "*the two of you watch the rain a while* ...It's nice. Not having to talk.",
			More = { "Wait here. I'll bring barley tea." },
		},
	},
}

Options.VL_ShelterTale = {
	Label = "Tell a road tale",
	Once = "VL_ShelterTale",
	Trust = 2,
	Mood = 6,
	Next = "VL_ShelterTea",
	Player = { "Once I sheltered in a temple full of bats...", "Let me tell you about a ferryman in the north..." },
	Replies = {
		{ Text = "And then? And then?! Oh, I'll be telling this one for a month. Wait, tea first!", When = { Nature = Gossip } },
		{ Text = "Bats?! In a temple? I'd have died on the spot. Here, tea, for my nerves.", When = { Nature = Coward } },
		{ Text = "Ha! I'd give a year's rice to see the road like you. Tea? I'll fetch it.", When = { Nature = Brave } },
		{ Text = "Hm. Our valley has better stories. ...But go on. I'll fetch tea.", When = { Nature = Proud } },
		{ Text = "You've seen so much. I've never been past the crossing. Let me bring tea.", When = { Nature = Meek } },
		{ Text = "*listens, nods once, then goes to fetch tea*", When = { Nature = Stoic } },
		{ Text = "*listens wide-eyed* ...I'll get tea. Don't finish without me.", When = { Nature = Timid } },
	},
}

Options.VL_ShelterAsk = {
	Label = "Often rains here?",
	Once = "VL_ShelterAsk",
	Trust = 1,
	Next = "VL_ShelterTalk",
	Player = { "Does it rain like this often?", "Is this a wet valley?" },
	Replies = {
		{ Text = "Plum rains. Then the heat. Then the 210th-day storms. Then we pray.", When = { Season = { "Summer" } } },
		{ Text = "Autumn rain's the worst. Rice half-dry and the roof half-patched.", When = { Season = { "Autumn" } } },
		{ Text = "Spring rain's a blessing. The paddies drink and the frogs sing all night.", When = { Season = { "Spring" } } },
		{ Text = "Cold rain. Worse than snow. It finds every bone you have.", When = { Season = { "Winter" } } },
		{ Text = "Not enough some years, too much others. Never the right amount.", When = { Job = { "rice farmer" } } },
	},
}

Options.VL_ShelterGo = {
	Label = "I'll go now",
	Next = "End",
	Player = { "I'd best go on.", "Thank you. I'll brave it." },
	Replies = { "Already? It's still pouring! ...Go safely, then.", "Take the high path. The low one floods." },
}

Options.VL_TeaYes = {
	Label = "Accept the tea",
	Bond = 4,
	Mood = 6,
	Sets = { "VL_Hearth", "VL_ShelterTea" },
	Next = "Chat",
	Player = { "*takes the cup in both hands* Thank you.", "*sips* That's good. Warm." },
	Replies = {
		"Warms you right through, doesn't it?",
		"Barley from our own field. Roasted it myself.",
		{ Text = "*sips beside you without a word*", When = { Nature = Stoic } },
		{ Text = "It's not much... but it's hot.", When = { Nature = { "Meek", "Timid" } } },
	},
}

Options.VL_TeaNo = {
	Label = "No need",
	Next = "Chat",
	Player = { "No need, truly.", "Don't trouble yourself." },
	Replies = { "Suit yourself. More for me.", "*shrugs and drinks it*" },
}

table.insert(Openers, {
	Id = "VL_Fire",
	When = { Role = Villager, Standing = Civil, Weather = { "Snow" } },
	Node = "VL_FireStart",
	Lines = {
		"Come, {Sir}, warm your hands. The fire's big enough for two.",
		{ Text = "My own charcoal, burning for once instead of sold. Sit, {Sir}, get warm.", When = { Job = { "charcoal burner" } } },
		{ Text = "Cold? Stand by the forge mouth, {Sir}. Best fire in the village.", When = { Job = { "blacksmith" } } },
		{ Text = "*shifts aside to make room by the fire* ...Sit.", When = { Nature = Stoic } },
		{ Text = "Oh! {Sir}, you startled me. Come... come warm yourself. Wolves come out in snow.", When = { Nature = Coward } },
		{ Text = "{Sir}! Come warm up and tell me where you've been. Nobody's been anywhere all week.", When = { Nature = Gossip } },
	},
})

Nodes.VL_FireStart = { "VL_FireWarm", "VL_FireWood", "VL_FireNo" }
Nodes.VL_FireTalk = { "VL_FireSake", "VL_FireSong", "VL_FireWinter", "VL_FireLeave" }
Nodes.VL_FireDeep = { "VL_DeepAsk", "VL_DeepShare", "VL_DeepWatch" }

Options.VL_FireWarm = {
	Label = "Warm my hands",
	Trust = 2,
	Next = "VL_FireTalk",
	Player = { "*holds frozen hands out to the flames*", "Thank you. My fingers have gone numb." },
	Replies = {
		"There. Turn them, front and back, like grilling mochi.",
		"Winters here bite. You learn to love a fire like family.",
		{ Text = "Ha! Look at you shiver! The road is cruel in snow.", When = { Nature = Brave } },
		{ Text = "Sit closer, {Sir}. I don't need much.", When = { Nature = Meek } },
		{ Text = "My fire, my wood. But you're welcome to it.", When = { Nature = Proud } },
	},
}

Options.VL_FireWood = {
	Label = "Fetch more wood",
	Bond = 4,
	Mood = 6,
	Sets = { "VL_Hearth", "VL_FireWood" },
	Next = "VL_FireTalk",
	Player = { "Let me fetch more wood first.", "*comes back with an armful of dry branches*" },
	Replies = {
		"Oh, bless you! Dry ones too. Where'd you find dry wood in this?",
		{ Text = "Hm. Useful. Sit.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "You went out there? Alone? In the snow?", When = { Nature = Coward } },
		{ Text = "A swordsman gathering firewood! Now I've seen everything.", When = { Nature = Gossip } },
	},
}

Options.VL_FireNo = {
	Label = "I'm fine",
	Next = "End",
	Player = { "I'm fine. Thank you.", "I'll keep moving. Keeps me warm." },
	Replies = { "Keep moving, then. Don't sit down in the snow, whatever you do.", "*shrugs and feeds the fire*" },
}

Options.VL_FireSake = {
	Label = "Share sake (8)",
	Spend = 8,
	Bond = 3,
	Mood = 8,
	Sets = { "VL_Hearth" },
	Next = "VL_FireDeep",
	Player = { "*produces a flask* Warm sake, for us both.", "I bought sake in the last town. Share it?" },
	Replies = {
		"Ahh. Now that's the way to watch snow fall.",
		"*warms the flask at the edge of the fire* You're a civilized sort, {Sir}.",
		{ Text = "*drinks* ...Mm. Good.", When = { Nature = Stoic } },
		{ Text = "Just a little... the wolves... oh, alright.", When = { Nature = Coward } },
	},
}

Options.VL_FireSong = {
	Label = "Hum a road song",
	Trust = 2,
	Mood = 6,
	Next = "VL_FireDeep",
	Player = { "*hums an old song from the road*", "*sings softly, watching the flames*" },
	Replies = {
		"{N.Mother} used to sing that one. I'd forgotten it.",
		{ Text = "Sing it properly! I want the words!", When = { Nature = Gossip } },
		{ Text = "*closes eyes, listening*", When = { Nature = { "Stoic", "Timid" } } },
	},
}

Options.VL_FireWinter = {
	Label = "Hard winter?",
	Trust = 1,
	Next = "VL_FireDeep",
	Player = { "Is this winter a hard one?", "How do you get through winters here?" },
	Replies = {
		"Hard enough. The rice store's half what it should be. The tax men didn't care.",
		"We'll get through. We always do. Mostly.",
		{ Text = "Good for me, bad for everyone else. Everyone needs charcoal in snow.", When = { Job = { "charcoal burner" } } },
		{ Text = "The river's frozen at the edges. No fish till the thaw. We eat pickles and pride.", When = { Job = { "fisherman" } } },
	},
}

Options.VL_FireLeave = {
	Label = "I should move on",
	Next = "End",
	Player = { "I should move on before dark.", "Thank you for the fire." },
	Replies = { "Go safely. Keep to the road; the drifts hide ditches.", "Come back if the cold gets you." },
}

Options.VL_DeepAsk = {
	Label = "Your thoughts?",
	Trust = 2,
	Bond = 2,
	Next = "Chat",
	Player = { "You look far away. What are you thinking?", "What do you see in the fire?" },
	Replies = {
		{ Text = "Snow like this, the winter {N.Father} died. He went out for wood and the snow kept him.", More = { "Every snowfall I think: if I'd gone instead..." } },
		{ Text = "{N.Daughter}. Married off to the next valley. Snow blocks the pass. I can't visit." },
		{ Text = "Spring. Always spring. Snow is just spring waiting, {N.Mother} says." },
		{ Text = "Wolves. And bandits. And the roof. Sorry. I always think of what might go wrong.", When = { Nature = Coward } },
		{ Text = "That {Someone} and {Woman} share a fire more than neighbours should. Ha!", When = { Nature = Gossip } },
		{ Text = "That my family has kept this hearth lit eighty winters. I'll not be the one to fail.", When = { Nature = Proud } },
		{ Text = "That I'd like to see the sea once. Before my legs give out.", When = { Nature = Brave } },
	},
}

Options.VL_DeepShare = {
	Label = "Share your winters",
	Bond = 3,
	Mood = 4,
	Next = "Chat",
	Player = { "Where I'm from, the snow comes up to the eaves.", "I once spent a whole winter alone in a mountain hut." },
	Replies = {
		"Alone? All winter? No wonder you've the look of someone who thinks a lot.",
		"Up to the eaves! And here we complain about this. Ha!",
		{ Text = "Where? Tell me the name, I'll tell everyone.", When = { Nature = Gossip } },
		{ Text = "*listens, feeding the fire* ...Hard.", When = { Nature = Stoic } },
	},
}

Options.VL_DeepWatch = {
	Label = "Watch the fire",
	Trust = 2,
	Next = "End",
	Player = { "*watches the sparks rise into the snow*", "*sits quietly by the fire*" },
	Replies = { "*the fire crackles* ...Stay as long as you like, {Sir}.", "*hums quietly, the snow hissing in the flames*" },
}

-- Later, in fair weather: someone the player shared a roof or a fire with.
table.insert(Openers, {
	Id = "VL_HearthBack",
	When = { Role = Villager, Standing = Civil, Flag = "VL_Hearth", Weather = { "Clear" } },
	Node = "VL_HearthBackNode",
	Lines = {
		{ Text = "Dry today, {Sir}! Shame. I liked having company under the eaves.", When = { Flag = "VL_ShelterTea" } },
		{ Text = "{Sir}! Come by when it rains again. I've saved the good barley for it.", When = { Flag = "VL_ShelterTea" } },
		{ Text = "The snow's gone, and I still owe you for that firewood, {Sir}.", When = { Flag = "VL_FireWood" } },
		{ Text = "{Sir}! I still think of us sitting out the weather together. Strange, what that does.", When = { Flag = "VL_Hearth" } },
	},
})

Nodes.VL_HearthBackNode = { "VL_HearthOwe", "VL_AskWork", "VL_Farewell" }

Options.VL_HearthOwe = {
	Label = "I owe you a cup",
	Bond = 2,
	Mood = 5,
	Clears = { "VL_Hearth" },
	Next = "Chat",
	Player = { "If anything, I owe you a cup.", "You kept me warm. I haven't forgotten." },
	Replies = {
		"Then next time, you bring the tea. Ha!",
		"Neither have I. Not many strangers would sit with me so long.",
		{ Text = "*nods* Come by again.", When = { Nature = Stoic } },
		{ Text = "I told everyone about you, you know. All good things!", When = { Nature = Gossip } },
	},
}

--------------------------------------------------------------------------------------------------
-- Autumn: the harvest needs hands
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Harvest",
	When = { Role = Villager, Standing = Civil, Season = { "Autumn" }, Time = Daytime },
	Node = "VL_HarvestStart",
	Lines = {
		"Harvest, {Sir}. My cousin's field needs hands, and yours look idle. Interested?",
		"Every hand counts at harvest, {Sir}. Even a swordsman's. Will you cut an hour?",
		{ Text = "{Sir}! Two strong arms doing nothing! Lend them an hour? Rain's coming and the rice isn't in.", When = { Job = { "rice farmer" } } },
		{ Text = "Here, take a sickle. No, I'm not asking. The clouds are asking.", When = { Job = { "rice farmer" } } },
		{ Text = "I'd not ask a stranger... but the field won't wait. Will you cut rice an hour?", When = { Nature = Proud } },
		{ Text = "{Sir}, please, those storm clouds... if the rice gets wet it rots. Could you help?", When = { Nature = Coward } },
	},
})

Nodes.VL_HarvestStart = { "VL_HarvestYes", "VL_HarvestPay", "VL_HarvestNo" }
Nodes.VL_HarvestDeal = { "VL_HarvestYes", "VL_HarvestNo" }
Nodes.VL_HarvestWork = { "VL_HarvestFast", "VL_HarvestLearn", "VL_HarvestSing", "VL_HarvestQuit" }
Nodes.VL_HarvestDone = { "VL_HarvestRice", "VL_HarvestKeep", "VL_HarvestBye" }

Options.VL_HarvestYes = {
	Label = "I'll cut rice",
	Mood = 6,
	Next = "VL_HarvestWork",
	Player = { "Show me where. I'll cut.", "Give me a sickle." },
	Replies = {
		"*hands you a sickle* Grip low, cut toward you, and mind your toes.",
		"Good! Start at the far end. We'll meet in the middle by noon.",
		{ Text = "Ha! Let's see if that sword arm knows a sickle.", When = { Nature = Brave } },
		{ Text = "A swordsman in the paddy! Everyone's going to stop and stare.", When = { Nature = Gossip } },
		{ Text = "*hands you a sickle* Low. Fast.", When = { Nature = Stoic } },
	},
}

Options.VL_HarvestPay = {
	Label = "What's the pay?",
	Next = "VL_HarvestDeal",
	Player = { "What's the pay?", "And what's in it for me?" },
	Replies = {
		"Rice and supper. Same as anyone who helps.",
		{ Text = "Pay? For helping with the harvest? ...Rice. A little. Fine.", When = { Nature = Proud } },
		{ Text = "Oh! Of course... a little rice? It's all we have.", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "Rice, supper, and the best stories in the valley!", When = { Nature = Gossip } },
		{ Text = "Rice. Whatever you can carry. Now cut, before the rain!", When = { Nature = { "Coward", "Brave" } } },
	},
}

Options.VL_HarvestNo = {
	Label = "Not my work",
	Mood = -3,
	Next = "End",
	Player = { "That's not my work.", "Find someone else." },
	Replies = {
		"...Right. Swords don't cut rice, I suppose.",
		{ Text = "Then don't come asking for rice cakes at New Year.", When = { Nature = { "Proud", "Gossip" } } },
		{ Text = "Of course. Sorry to bother you.", When = { Nature = Meek } },
	},
}

Options.VL_HarvestFast = {
	Label = "Cut like a blade",
	Mood = 2,
	Next = "VL_HarvestDone",
	Player = { "*slices through the stalks in one fast sweep*", "*cuts like drawing a blade, quick and clean*" },
	Replies = {
		{ Text = "Ha! Look at that! Faster than three of us!", More = { "...And that's the last sheaf! Done before the rain!" } },
		{ Text = "Too short! You're cutting the stalks too short! We need the straw for sandals!", More = { "...Well. Still. It's all in. Done before the rain." } },
		{ Text = "*stares* The whole row in one breath. Remind me never to argue with you.", More = { "That's the last of it, {Sir}. Done!" } },
	},
}

Options.VL_HarvestLearn = {
	Label = "Show me how",
	Bond = 3,
	Trust = 2,
	Next = "VL_HarvestDone",
	Player = { "Show me how you do it. Properly.", "Teach me. I'll follow your hands." },
	Replies = {
		{ Text = "Like this. Grip, cut, tie. Grip, cut, tie. You'll dream it tonight.", More = { "...There! Last sheaf, and you're nearly good at it." } },
		{ Text = "Watch closely. {N.Father} taught me, and his father before him.", When = { Nature = Proud }, More = { "...Hm. Not bad. And that's the last sheaf." } },
		{ Text = "*demonstrates without a word, then hands back the sickle*", When = { Nature = Stoic }, More = { "...Done. Good." } },
		{ Text = "L-like this... no, I'm bad at showing... like this?", When = { Nature = Timid }, More = { "Oh! We're done! We finished!" } },
	},
}

Options.VL_HarvestSing = {
	Label = "Sing while cutting",
	Trust = 2,
	Mood = 8,
	Next = "VL_HarvestDone",
	Player = { "*starts a harvest song, badly*", "*sings to keep the rhythm*" },
	Replies = {
		{ Text = "Ha! Wrong words, right spirit! Everyone, sing!", More = { "...And that's the last sheaf! Never went so fast." } },
		{ Text = "Oh, the whole field's joining in! Look at them!", When = { Nature = Gossip }, More = { "...Done already? Sing it again tomorrow!" } },
		{ Text = "Those aren't the words. ...Here, like this.", When = { Nature = Proud }, More = { "...There. All in. You sing like a crow, {Sir}." } },
		{ Text = "*hums along, cutting in time*", When = { Nature = Stoic }, More = { "...Done." } },
	},
}

Options.VL_HarvestQuit = {
	Label = "My back...",
	Mood = -2,
	Next = "End",
	Player = { "Ugh. My back. I'm done.", "*straightens with a groan* That's all I've got." },
	Replies = { "Ha! Swordsmen. Soft as tofu.", "An hour's an hour. Well, half an hour. Thank you anyway." },
}

Options.VL_HarvestRice = {
	Label = "Take the rice",
	Bond = 4,
	Sets = { "VL_Harvested" },
	Give = { Item = "Rice", Count = 3 },
	Next = "Chat",
	Player = { "I'll take that rice, then.", "Rice and supper, you said?" },
	Replies = {
		"Take it, and welcome. You earned every grain.",
		"Three bundles. New rice, too. Nothing sweeter.",
		{ Text = "Hmph. A deal's a deal. Here. And... thank you.", When = { Nature = Proud } },
	},
}

Options.VL_HarvestKeep = {
	Label = "Keep your rice",
	Bond = 8,
	Mood = 8,
	Sets = { "VL_Harvested" },
	Next = "Chat",
	Player = { "Keep the rice. Your family needs it more.", "The tax men will take enough. Keep it." },
	Replies = {
		"You... the tax men... {Sir}, I don't know what to say.",
		{ Text = "I won't forget this. Not when the tax men come, not ever.", When = { Nature = { "Stoic", "Proud" } } },
		{ Text = "A swordsman who cuts rice for nothing! I'll tell the whole valley!", When = { Nature = Gossip } },
		{ Text = "Oh, {Sir}... *bows again and again*", When = { Nature = Shy } },
		{ Text = "Ha! Then you'll eat at my table at New Year. No arguing.", When = { Nature = Brave } },
	},
}

Options.VL_HarvestBye = {
	Label = "I'm off",
	Bond = 2,
	Next = "End",
	Player = { "Good harvest to you.", "*wipes the sickle and hands it back*" },
	Replies = { "And to you, {Sir}! Come back for the festival!", "Mind the stubble on the way out!" },
}

-- Later: what came of the harvest.
table.insert(Openers, {
	Id = "VL_HarvestBack",
	When = { Role = Villager, Standing = Civil, Flag = "VL_Harvested" },
	Node = "VL_HarvestBackNode",
	Lines = {
		{ Text = "{Sir}! The tax men came. Thanks to you, the rice was dry and counted in time.", When = { Flag = "VL_Harvested" } },
		{ Text = "My harvest hand! The rice is in the store, and I sleep at night again.", When = { Flag = "VL_Harvested" } },
		{ Text = "We're pounding mochi for New Year, {Sir}. You helped grow it. Take some.", When = { Flag = "VL_Harvested", Season = { "Winter" } } },
	},
})

Nodes.VL_HarvestBackNode = { "VL_HarvestMochi", "VL_HarvestGlad", "VL_AskWork", "VL_Farewell" }

Options.VL_HarvestMochi = {
	Label = "Accept the mochi",
	Show = { Season = { "Winter" } },
	Bond = 2,
	Mood = 6,
	Give = { Item = "Rice", Count = 2 },
	Next = "Chat",
	Player = { "*accepts the rice cakes with a bow*", "Thank you. Good fortune for the new year." },
	Replies = {
		"Chew slowly! {Someone} choked on one last year. He lived. Mostly.",
		"Eat them before the new moon, for luck. That's the rule.",
	},
}

Options.VL_HarvestGlad = {
	Label = "Good to hear",
	Bond = 2,
	Mood = 4,
	Next = "Chat",
	Player = { "Good to hear. I'm glad it worked out.", "Then my back's pain was worth it." },
	Replies = {
		"More than worth it. Come next year, too. Bring your back.",
		{ Text = "Hmph. Your crooked stalks were the talk of the field. But thank you.", When = { Nature = { "Proud", "Gossip" } } },
	},
}

--------------------------------------------------------------------------------------------------
-- Spring: planting the paddies
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Plant",
	When = { Role = Villager, Standing = Civil, Season = { "Spring" }, Time = Daytime },
	Node = "VL_PlantStart",
	Lines = {
		"Planting day! The whole village is in the paddies. Will you lend a hand, {Sir}?",
		{ Text = "Mind the mud, {Sir}! Unless you want to try? Planting's all knees and back.", When = { Job = { "rice farmer" } } },
		{ Text = "The water's in, the seedlings are ready, and my back is not. Plant a row, {Sir}?", When = { Job = { "rice farmer" } } },
		{ Text = "Come plant a row, {Sir}! The girls are singing and the old men complain. It's wonderful.", When = { Nature = Gossip } },
	},
})

Nodes.VL_PlantStart = { "VL_PlantWade", "VL_PlantSong", "VL_PlantNo" }
Nodes.VL_PlantWork = { "VL_PlantNeat", "VL_PlantFast", "VL_PlantKami", "VL_PlantOut" }

Options.VL_PlantWade = {
	Label = "Wade in",
	Trust = 2,
	Mood = 6,
	Next = "VL_PlantWork",
	Player = { "*kicks off sandals and wades into the paddy*", "Show me. *rolls up sleeves*" },
	Replies = {
		"Ha! Cold, isn't it? Bundle in the left hand, three stalks, push in to the knuckle.",
		{ Text = "Three stalks. Knuckle deep. Straight rows.", When = { Nature = Stoic } },
		{ Text = "Ha! Leeches love swordsmen, they say.", When = { Nature = Brave } },
		{ Text = "Watch for leeches! And snakes! And... just watch.", When = { Nature = Coward } },
	},
}

Options.VL_PlantSong = {
	Label = "What's that song?",
	Once = "VL_PlantSong",
	Trust = 2,
	Next = "VL_PlantStart",
	Player = { "What's that song everyone's singing?", "Teach me the song." },
	Replies = {
		"The planting song. For the field kami. Sing it wrong and the rice grows crooked.",
		{ Text = "It's about a girl who married a frog. Truly! It's lovely.", When = { Nature = Gossip } },
		{ Text = "As old as this valley. Older than your sword's family, I'd wager.", When = { Nature = Proud } },
	},
}

Options.VL_PlantNo = {
	Label = "I'll keep dry",
	Next = "End",
	Player = { "I'll keep my feet dry, thanks.", "Not today." },
	Replies = { "Dry feet, empty bowl, {Sir}. As they say.", "Suit yourself. More mud for us." },
}

Options.VL_PlantNeat = {
	Label = "Plant slow and neat",
	Bond = 4,
	Sets = { "VL_Planted" },
	Next = "Chat",
	Player = { "*plants each bundle slowly, carefully in line*", "*measures each step, planting straight*" },
	Replies = {
		"Straight as a ruler! Come autumn, that row will be the proudest in the field.",
		{ Text = "Hm. Acceptable. More than acceptable.", When = { Nature = Proud } },
		{ Text = "*nods at the row* Good.", When = { Nature = Stoic } },
		{ Text = "Look! The swordsman's row is the straightest! {Someone}, look!", When = { Nature = Gossip } },
	},
}

Options.VL_PlantFast = {
	Label = "Plant fast",
	Mood = 4,
	Sets = { "VL_Planted" },
	Next = "Chat",
	Player = { "*races down the row, splashing mud everywhere*", "*plants as fast as hands can move*" },
	Replies = {
		"Ha! Crooked as a drunk's walk! But fast!",
		"Fast and... actually not bad! Who taught you?",
		{ Text = "Crooked. The whole village will see it all summer.", When = { Nature = Proud } },
	},
}

Options.VL_PlantKami = {
	Label = "The field kami?",
	Once = "VL_PlantKami",
	Trust = 2,
	Next = "VL_PlantWork",
	Player = { "Who's this field kami you sing to?", "Who are the songs for?" },
	Replies = {
		{
			Text = "The ta-no-kami. Comes down from the mountain in spring, goes back after harvest.",
			More = { "We plant for the kami, feast for the kami, and pray the kami likes us this year." },
		},
		{ Text = "Hush, don't point! The kami's watching from the levee.", When = { Nature = Coward } },
	},
}

Options.VL_PlantOut = {
	Label = "Climb out",
	Next = "End",
	Player = { "*climbs out, mud to the waist*", "That's enough mud for one life." },
	Replies = { "Ha! Leech on your leg, {Sir}. No, the other one.", "Wash at the stream, not the well, or {Woman} will kill you." },
}

-- Later, as the rice grows: the row the player planted.
table.insert(Openers, {
	Id = "VL_PlantBack",
	When = { Role = Villager, Standing = Civil, Flag = "VL_Planted", Season = { "Summer", "Autumn" } },
	Node = "VL_PlantBackNode",
	Lines = {
		{ Text = "Your row came up, {Sir}! Greener than mine, the cheek of it.", When = { Flag = "VL_Planted" } },
		{ Text = "{Sir}! The rice you planted is up to my knees. The kami must like you.", When = { Flag = "VL_Planted" } },
		{ Text = "Everyone calls it 'the swordsman's row' now. Crooked or not, it grew.", When = { Flag = "VL_Planted" } },
	},
})

Nodes.VL_PlantBackNode = { "VL_PlantProud", "VL_AskWork", "VL_Farewell" }

Options.VL_PlantProud = {
	Label = "Good rice, that",
	Bond = 2,
	Mood = 5,
	Clears = { "VL_Planted" },
	Next = "Chat",
	Player = { "I'll want a bowl of it, come autumn.", "Ha! Good. Tell it I said grow." },
	Replies = {
		"A bowl? You'll have a sack. Well. A small sack.",
		"I talk to it every morning. It listens better than my family.",
		{ Text = "*almost smiles* Mm. Good rice.", When = { Nature = Stoic } },
	},
}

--------------------------------------------------------------------------------------------------
-- Settling a bet about the player's sword
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Bet",
	When = { Role = Villager, Standing = { "Stranger", "Acquaintance" }, Time = { "Day", "Evening" } },
	Node = "VL_BetStart",
	Chance = 0.8,
	Lines = {
		"{Sir}! Settle a bet. {Someone} says that sword's for show and never drawn blood. I say it has.",
		{ Text = "Oh, {Sir}, settle something. Half the teahouse bets your sword's just for show. Is it?", When = { Nature = Gossip } },
		{ Text = "{Someone} bet me a cup of sake you've never killed anyone. I bet you have. Who wins?", When = { Nature = Brave } },
		{ Text = "I've wagered ten Tetsu you're a real swordsman, not a merchant's child in costume. Prove me right.", When = { Nature = Proud } },
		{ Text = "Um... sorry... {Someone} made a bet... about your sword... could you... um...", When = { Nature = Timid } },
		{ Text = "*glances at your sword* {Someone} bet me it's never been drawn. Has it?", When = { Nature = Stoic } },
	},
})

Nodes.VL_BetStart = { "VL_BetBlood", "VL_BetClean", "VL_BetHilt", "VL_BetLeave" }
Nodes.VL_BetAfter = { "VL_BetCut", "VL_BetStory", "VL_Farewell" }

Options.VL_BetBlood = {
	Label = "It has",
	Trust = 1,
	Sets = { "VL_BetBlood" },
	Next = "VL_BetAfter",
	Player = { "It has. More than once.", "*quietly* It has." },
	Replies = {
		"Ha! Hear that, {Someone}? Pay up!",
		{ Text = "*steps back* M-more than once? Ah. Good. I win. Good.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Ha! I knew it! Pay up, {Someone}! ...And who was it? Bandits? Ronin?", When = { Nature = Gossip } },
		{ Text = "Ha! A cup of sake for me!", When = { Nature = Brave } },
		{ Text = "As I said. Ten Tetsu, {Someone}. Thank you, {Sir}.", When = { Nature = Proud } },
		{ Text = "Oh. Oh my. I... I win, then. Thank you.", When = { Nature = Meek } },
		{ Text = "*nods* ...I win.", When = { Nature = Stoic } },
	},
}

Options.VL_BetClean = {
	Label = "It hasn't",
	Trust = 2,
	Sets = { "VL_BetLost@600" },
	Next = "VL_BetAfter",
	Player = { "Never. I've never needed to.", "Not once. I'd like to keep it that way." },
	Replies = {
		"Bah! There goes my sake money.",
		{ Text = "...Never? Then I've lost ten Tetsu on you. Disappointing.", When = { Nature = Proud } },
		{ Text = "Never! A peaceful swordsman! That's a better story than blood!", When = { Nature = Gossip } },
		{ Text = "Never? Hm. Lucky, or good at running?", When = { Nature = Brave } },
		{ Text = "Oh, thank the kami. I mean... I lost. But thank the kami.", When = { Nature = Coward } },
	},
}

Options.VL_BetHilt = {
	Label = "Show the worn hilt",
	Mood = -2,
	Next = "VL_BetAfter",
	Player = { "*taps the hilt, its wrap worn dark with use* Judge for yourself.", "*shows the nicks on the scabbard's mouth*" },
	Replies = {
		"Worn black. That's no ornament. I win!",
		{ Text = "Th-that's... plenty, {Sir}. I believe you. I win, I think.", When = { Nature = { "Coward", "Timid", "Meek" } } },
		{ Text = "Ha! Worn like an old hoe handle! I win!", When = { Nature = Brave } },
		{ Text = "...That's an answer.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "Ooh! Look at it! Everyone come look!", When = { Nature = Gossip } },
	},
}

Options.VL_BetLeave = {
	Label = "Not your business",
	Mood = -3,
	Next = "End",
	Player = { "That's none of your business.", "Bet on something else." },
	Replies = {
		"Hmph. Then nobody wins. Thanks for nothing.",
		{ Text = "Mysterious! That's almost better. I'll say you glared.", When = { Nature = Gossip } },
	},
}

Options.VL_BetCut = {
	Label = "I want my cut",
	Trust = -1,
	Pay = 5,
	Next = "Chat",
	Player = { "I settled it. I want a cut.", "Half the winnings seems fair." },
	Replies = {
		"Ha! Fair! Here. Five Tetsu, don't spend it all on sake.",
		{ Text = "Hmph. Mercenary. Here.", When = { Nature = Proud } },
		{ Text = "Of course! Take it! Take all of it!", When = { Nature = Coward } },
		{ Text = "I lost, but... fine. For your honesty. Here.", When = { Flag = "VL_BetLost" } },
	},
}

Options.VL_BetStory = {
	Label = "Want the story?",
	Show = { Flag = "VL_BetBlood" },
	Once = "VL_BetStory",
	Bond = 3,
	Mood = 4,
	Next = "Chat",
	Player = { "Want to hear how it happened?", "There's a story to it, if you want it." },
	Replies = {
		"Tell it! I'll retell it at the teahouse tonight.",
		{ Text = "Do I! Wait, let me fetch {Woman}!", When = { Nature = Gossip } },
		{ Text = "N-no! ...Yes. No. ...Is it very bloody?", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Tell it slow. Spare nothing.", When = { Nature = Brave } },
		{ Text = "*sits down to listen*", When = { Nature = Stoic } },
	},
}

--------------------------------------------------------------------------------------------------
-- A drunk villager in the evening
--------------------------------------------------------------------------------------------------

table.insert(Openers, {
	Id = "VL_Drunk",
	When = { Role = Villager, Standing = Civil, Time = Late },
	Node = "VL_DrunkStart",
	Chance = 0.7,
	Lines = {
		"*hic* You! Swordsman! You look... thirsty. Drink with me. I insist. *hic*",
		"{Sir}! My best friend! We've never met! *hic* Have a cup!",
		{ Text = "Testing the new batch, {Sir}! *hic* Quality... quality control. Join me!", When = { Job = { "sake brewer" } } },
		{ Text = "*sways* I can drink anyone in this village under the table. Anyone. *hic*", When = { Nature = Proud } },
		{ Text = "*hic* Oh... {Sir}... I'm not... I don't usually... *hic* ...hello.", When = { Nature = Timid } },
		{ Text = "*hic* ...*hic*. Drink.", When = { Nature = Stoic } },
		{ Text = "*hic* {Sir}! Come here, come here. I know a secret. Everybody's secret. *hic*", When = { Nature = Gossip } },
	},
})

Nodes.VL_DrunkStart = { "VL_DrunkCup", "VL_DrunkHome", "VL_DrunkFlask", "VL_DrunkLeave" }
Nodes.VL_DrunkTalk = { "VL_DrunkWhy", "VL_DrunkRound", "VL_DrunkHome", "VL_DrunkLeave" }
Nodes.VL_DrunkHomeNode = { "VL_DrunkWalk", "VL_DrunkWater", "VL_DrunkLeave" }

Options.VL_DrunkCup = {
	Label = "One cup, then",
	Trust = 2,
	Mood = 8,
	Next = "VL_DrunkTalk",
	Player = { "*accepts a cup* Just one.", "Alright. One cup." },
	Replies = {
		"Ha! A swordsman who drinks! *hic* I knew I liked you.",
		"To... to... *hic* ...to cups! Kanpai!",
		{ Text = "Ha! One! Nobody stops at one. *hic*", When = { Nature = { "Brave", "Proud" } } },
		{ Text = "*clinks cups* ...*hic*", When = { Nature = Stoic } },
	},
}

Options.VL_DrunkHome = {
	Label = "Go home, friend",
	Next = "VL_DrunkHomeNode",
	Player = { "You've had enough. Go home.", "Time to sleep it off, friend." },
	Replies = {
		"Home? Home is... *points three ways* ...that way.",
		{ Text = "Home? Make me! *raises fists, wobbles, sits down hard*", When = { Nature = Brave } },
		{ Text = "*eyes fill* You're right. You're right. I'm a disgrace. *hic*", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "I'll go home when I— *hic* —decide to. Which is now. Which way is home?", When = { Nature = Proud } },
		{ Text = "Home? With the fox out? Not alone! *hic* Never alone!", When = { Nature = Coward } },
	},
}

Options.VL_DrunkFlask = {
	Label = "Take their flask",
	Trust = 1,
	Mood = -4,
	Next = "VL_DrunkHomeNode",
	Player = { "*plucks the flask away* I'll hold this for you.", "*takes the sake* That's enough of that." },
	Replies = {
		{ Text = "Hey! Thief! ...Fine. You're probably right. *hic*", When = { Nature = Brave } },
		{ Text = "How dare— *hic* —give that— oh, never mind.", When = { Nature = Proud } },
		{ Text = "Don't hurt me! Keep it! Keep it!", When = { Nature = Coward } },
		{ Text = "That's mine! I'll tell everyone! ...What was I saying?", When = { Nature = Gossip } },
		{ Text = "...*hic*", When = { Nature = Stoic } },
		{ Text = "*hic* ...oh. Yes. Better you have it.", When = { Nature = { "Timid", "Meek" } } },
	},
}

Options.VL_DrunkLeave = {
	Label = "Leave them be",
	Next = "End",
	Player = { "*steps around and walks on*", "Goodnight." },
	Replies = { "Fine! Go! More for me! *hic*", "*hic* ...Rude." },
}

Options.VL_DrunkWhy = {
	Label = "What's wrong?",
	Bond = 3,
	Trust = 1,
	Next = "VL_DrunkHomeNode",
	Player = { "What's got you drinking like this?", "Something troubling you?" },
	Replies = {
		"{N.Spouse}... *hic* ...says I snore. I don't snore. Do I snore? *hic* I'd know.",
		"I owe {Lender} thirty Tetsu. Thirty! *hic* And I spent the last five on sake. Brilliant.",
		"I love {Woman}. Nobody knows. *hic* Don't tell anyone. Tell {Woman}. No! Don't!",
		"{N.Son} wants to be a swordsman. Like you. *hic* I said over my dead body. Said fine.",
		"Ten years today since {N.Father} died. *hic* I drink one for him. One for me. And...",
		"I dropped {Headman}'s best bowl down the well. *hic* It's there forever. Like my shame.",
	},
}

Options.VL_DrunkRound = {
	Label = "Another round (6)",
	Once = "VL_DrunkRound",
	Spend = 6,
	Mood = 6,
	Bond = 1,
	Next = "VL_DrunkTalk",
	Player = { "*sets down coin* Another round. On me.", "My turn. Another flask." },
	Replies = {
		"*hic* Now THAT'S a friend! Kanpai! To... to you!",
		"You're the best person in this village. And you're not even from here! *hic*",
		{ Text = "*bows, almost falls over* ...Thank you.", When = { Nature = Stoic } },
	},
}

Options.VL_DrunkWalk = {
	Label = "Walk them home",
	Bond = 6,
	Sets = { "VL_WalkedHome" },
	Next = "End",
	Player = { "*takes an arm over the shoulder* Come on. Which house?", "Lean on me. Point the way." },
	Replies = {
		"*leans heavily* You're a good... good... *hic* ...person. Left. No, right. No...",
		{ Text = "*hic* Everyone's watching. Let them! I'm being carried by a swordsman!", When = { Nature = Gossip } },
		{ Text = "*hic* Don't let the fox get us...", When = { Nature = Coward } },
		{ Text = "I can walk. *hic* I can... alright. Just to the gate.", When = { Nature = Proud } },
		{ Text = "*sings tunelessly all the way home*", When = { Nature = Brave } },
	},
}

Options.VL_DrunkWater = {
	Label = "Splash cold water",
	Trust = 1,
	Mood = -6,
	Next = "Chat",
	Player = { "*dashes a ladle of well water in {N.His} face*", "*empties a bucket over {N.His} head*" },
	Replies = {
		"BWAH! Cold! Cold! ...I'm awake. I'm awake. Kami.",
		{ Text = "You... you... *sputters* ...thank you. Don't ever do that again.", When = { Nature = Proud } },
		{ Text = "*shrieks, then hiccups* ...I think I'm sober. I hate it.", When = { Nature = { "Coward", "Gossip" } } },
	},
}

-- The morning after: the one the player walked home.
table.insert(Openers, {
	Id = "VL_DrunkMorning",
	When = { Role = Villager, Flag = "VL_WalkedHome", Time = Daytime },
	Node = "VL_DrunkMorningNode",
	Lines = {
		{ Text = "{Sir}... *winces* Not so loud. {Someone} says you carried me home last night?", When = { Nature = AnyNature }, More = { "I don't remember a thing. Did I say anything... foolish?" } },
		{ Text = "About last night. I was not drunk. I was... tired. ...Thank you for getting me home.", When = { Nature = Proud } },
		{ Text = "Did I tell you anything last night? About anyone? Anything at all? *nervous laugh*", When = { Nature = Gossip } },
		{ Text = "*can't meet your eyes* I'm so sorry about last night. And thank you. Mostly sorry.", When = { Nature = { "Timid", "Meek" } } },
	},
})

Nodes.VL_DrunkMorningNode = { "VL_MorningNothing", "VL_MorningTease", "VL_Farewell" }

Options.VL_MorningNothing = {
	Label = "You said nothing",
	Bond = 4,
	Mood = 6,
	Clears = { "VL_WalkedHome" },
	Next = "Chat",
	Player = { "You said nothing at all. Just snored.", "Not a word worth repeating." },
	Replies = {
		"*sags with relief* Oh, thank the kami. You're a good friend, {Sir}.",
		{ Text = "Snored? I don't snore. ...Thank you, {Sir}. Truly.", When = { Nature = Proud } },
		{ Text = "Nothing? Nothing at all? ...You're lying to be kind. Thank you.", When = { Nature = Gossip } },
	},
}

Options.VL_MorningTease = {
	Label = "You sang. Loudly.",
	Trust = 1,
	Mood = -3,
	Clears = { "VL_WalkedHome" },
	Next = "Chat",
	Player = { "You sang. Loudly. The whole street heard.", "You told me your deepest secrets. All of them." },
	Replies = {
		"*groans* Not the frog song. Tell me not the frog song.",
		{ Text = "I did NOT. ...Did I?", When = { Nature = Proud } },
		{ Text = "Oh no. Oh no, no. Not the one about {Someone}?", When = { Nature = Gossip } },
		{ Text = "*goes white* ...I'm never drinking again.", When = { Nature = Shy } },
	},
}

-- Talk injected into VillagerTalk: asking after the child the player found.
Options.VL_ChildCheck = {
	Label = "How's the child?",
	Show = { Flag = "VL_FoundChild" },
	Once = "VL_ChildCheck",
	Trust = 2,
	Mood = 4,
	Next = "Talk",
	Player = { "How's the little one? Staying close to home?", "Any more running off?" },
	Replies = {
		"Tied to my sash, practically. Well. For a day. Now it's the persimmon tree.",
		"Grounded for a month! ...A week. ...Fine, a day. The child's too sweet.",
		"Asks every morning if the swordsman is coming. I said only if you behave.",
	},
}

local Pack: Dialogue.Pack = {
	Nodes = Nodes,
	Options = Options,
	Openers = Openers,
	Inject = {
		VillagerTalk = { "VL_ChildCheck" },
		Personal = { "VL_FoodTalk", "VL_WarTwo" },
	},
}

return Pack
