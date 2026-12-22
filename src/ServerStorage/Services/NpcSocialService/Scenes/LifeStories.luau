-- Getting to know an NPC as a person, in chapters that open as the player gets closer to it.
--
-- "Your life story" in the Personal menu opens LS_Life, where each chapter waits for the NPC's
-- Standing and for the flag the chapter before it leaves:
--   1. Stranger      where it is from, whether it ever left, how it came to its trade (LS_Ch1Done)
--   2. Acquaintance  its dreams, its happiest day, its regrets (LS_Ch2Done); its fears, its parents
--                    and its first love come up from WorriesFollow and FamilyFollow
--   3. Friend        a confession and a big decision it asks the player's advice on (LS_Ch3Done);
--                    invitations to a meal, the Obon graves and the autumn moon
--   4. Confidant     its deepest shame, a keepsake and a sworn friendship
-- Every chapter asks the player something back, and what they answer is kept as a flag that later
-- chapters and openers bring up again (LS_HomeLost, LS_SharedLoss, LS_MightSettleHere...).
local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Known = { "Acquaintance", "Friend", "Confidant" }
local Close = { "Friend", "Confidant" }
local Calm = { "Friendly", "Neutral" }
local Villager = { "Villager" }
local Guard = { "Guard" }
local Female = { "Female" }
local Male = { "Male" }

local Nodes: { [string]: { string } } = {}
local Options: { [string]: Dialogue.Option } = {}
local Openers: { Dialogue.Opener } = {}

-- The way in, and the ways out shared by every chapter

Nodes.LS_Life = {
	"LS_From", "LS_Trade", "LS_Always",
	"LS_Dream", "LS_BestDay", "LS_Regret",
	"LS_Meal", "LS_Confess", "LS_Advice",
	"LS_Shame", "LS_Keepsake", "LS_Sworn",
	"LS_Leave",
}

Options.LS_Open = {
	Label = "Your life story",
	Show = { Standing = Civil, Attitude = Calm, NoFlag = "LS_Sworn" },
	Next = "LS_Life",
	Player = {
		"I'd like to know you better.",
		"What's your story?",
		{ Text = "Tell me about your life, {N}.", When = { Met = true } },
	},
	Replies = {
		{ Text = "M-my life? It's very small, {Sir}. But if you truly want to hear it...", When = { Nature = { "Coward" } } },
		{ Text = "Oh... nobody's asked me that before. What do you... want to know?", When = { Nature = { "Timid" } } },
		{ Text = "There's little worth telling, {Sir}. But I'll answer what I can.", When = { Nature = { "Meek" } } },
		{ Text = "Mine? Everyone else's is more interesting! ...But since you ask so nicely.", When = { Nature = { "Gossip" } } },
		{ Text = "Not much of one. Ask.", When = { Nature = { "Stoic" } } },
		{ Text = "A life worth hearing, unlike most around here. Go on.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Pull up a stone, {Sir}. Where do I even begin?", When = { Nature = { "Brave" } } },
		{ Text = "You know most of it by now, {Sir}. But there's always more.", When = { Nature = AnyNature, Standing = Close } },
		{ Text = "For you? The whole scroll, {Sir}. Ask.", When = { Nature = AnyNature, Standing = Close } },
		{ Text = "A guard's life is mostly standing about. But ask, {Sir}.", When = { Role = Guard, Nature = AnyNature, Standing = { "Stranger", "Acquaintance" } } },
	},
}

Options.LS_Leave = { Label = "Back", Menu = true, Next = "Personal", Player = {}, Replies = {} }

Options.LS_Thanks = {
	Label = "Thank you",
	Trust = 1,
	Next = "Chat",
	Player = { "Thank you for telling me.", "I'm glad you told me that." },
	Replies = {
		{ Text = "Oh, it's nothing, {Sir}. Truly nothing.", When = { Nature = { "Coward" } } },
		{ Text = "I... thank you for listening.", When = { Nature = { "Timid" } } },
		{ Text = "You were kind to sit through all that, {Sir}.", When = { Nature = { "Meek" } } },
		{ Text = "Ha! Now you owe me one of yours.", When = { Nature = { "Gossip" } } },
		{ Text = "*nods*", When = { Nature = { "Stoic" } } },
		{ Text = "Hm. Few stories are worth the telling. Mine are.", When = { Nature = { "Proud" } } },
		{ Text = "Any time, {Sir}. Bring a story of your own next time.", When = { Nature = { "Brave" } } },
	},
}

-- Chapter 1 (Stranger): where are you from?

Options.LS_From = {
	Label = "Where are you from?",
	Show = { Standing = Civil, Attitude = Calm },
	Once = "LS_From",
	Trust = 1,
	Next = "LS_FromAsk",
	Player = { "Where are you from, originally?", "Were you born around here?" },
	Replies = {
		{ Text = "H-here, {Sir}. Born behind {N.Workplace}. I've never gone past the second bridge.", When = { Role = Villager, Nature = { "Coward" } }, More = { "The world out there has bandits in it. ...Where are you from? If it's safe to ask." } },
		{ Text = "Here... I've never lived anywhere else, {Sir}.", When = { Role = Villager, Nature = { "Timid" } }, More = { "Um... may I ask where you come from?" } },
		{ Text = "Only here, {Sir}. A small life in a small place.", When = { Role = Villager, Nature = { "Meek" } }, More = { "You must come from somewhere far grander. Where, if I may ask?" } },
		{ Text = "Here! And my mother, and her mother. I know whose roof leaked forty years back.", When = { Role = Villager, Nature = { "Gossip" } }, More = { "But nobody knows where YOU come from. Tell me first, before {Woman} finds out." } },
		{ Text = "Here. The house by the old well.", When = { Role = Villager, Nature = { "Stoic" } }, More = { "You?" } },
		{ Text = "My family has worked this land for six generations, {Sir}. We are not drifters.", When = { Role = Villager, Nature = { "Proud" } }, More = { "And you? Somewhere with a name, I hope." } },
		{ Text = "The valley past the ridge. The river took our fields when I was small, so we came here.", When = { Role = Villager, Nature = { "Brave" } }, More = { "And you, {Sir}? You walk like someone a long way from home." } },
		{ Text = "From a village two days east. I came here at fourteen to work, and cried the whole road.", When = { Role = Villager, Gender = Female, Nature = AnyNature }, More = { "Now I scold the new girls for crying. And you, {Sir}? Where's home?" } },
		{ Text = "From the coast. My father boiled salt. I left the sea for reasons I'll tell you another day.", When = { Role = Villager, Gender = Male, Nature = AnyNature }, More = { "And you, {Sir}? Where were you born?" } },
		{ Text = "A farm three villages east. Third son: no land, so the Shinsengumi took me.", When = { Role = Guard, Nature = AnyNature }, More = { "And you? Where does a sword like yours come from?" } },
		{ Text = "Kyoto. I was sent out here after I talked back to a captain.", When = { Role = Guard, Nature = AnyNature }, More = { "Your turn, {Sir}. Where are you from?" } },
	},
}

Nodes.LS_FromAsk = { "LS_FromBurned", "LS_FromTown", "LS_FromRoad", "LS_FromHush" }

Options.LS_FromBurned = {
	Label = "My village burned",
	Bond = 4,
	Sets = { "LS_ToldOfHome", "LS_HomeLost" },
	Next = "LS_FromLoss",
	Player = { "A village like this one. Bandits burned it when I was young.", "Nowhere, now. My village burned years ago." },
	Replies = {
		{ Text = "Burned? Bandits? Kami protect us... they say there are bandits in the hills even now.", When = { Nature = { "Coward" } }, More = { "And your family, {Sir}? Did they... get out?" } },
		{ Text = "Oh... oh, {Sir}. I'm so sorry. I shouldn't have asked.", When = { Nature = { "Timid" } }, More = { "Your family... were they...?" } },
		{ Text = "Forgive me, {Sir}. I've opened an old wound with my clumsy question.", When = { Nature = { "Meek" } }, More = { "Did your people escape it?" } },
		{ Text = "Burned! I've heard of such things, but never met anyone who...", When = { Nature = { "Gossip" } }, More = { "I'm sorry. Truly. ...Did your family get out?" } },
		{ Text = "*is quiet a moment* ...Fire takes everything.", When = { Nature = { "Stoic" } }, More = { "Your family?" } },
		{ Text = "Bandits. Vermin who hide in the hills while lords look the other way.", When = { Nature = { "Proud" } }, More = { "And your kin, {Sir}?" } },
		{ Text = "I hope you found the men who did it, {Sir}.", When = { Nature = { "Brave" } }, More = { "And your family? Did they live?" } },
	},
}

Nodes.LS_FromLoss = { "LS_LossFamily", "LS_LossMother", "LS_LossHush" }

Options.LS_LossFamily = {
	Label = "I lost them all",
	Bond = 6,
	Mood = 4,
	Sets = { "LS_SharedLoss" },
	Next = "Chat",
	Player = { "No. I lost everyone that night.", "None of them. I was the only one." },
	Replies = {
		{ Text = "*wipes eyes* Forgive me. I cry at everything, {Sir}. But that deserves tears.", When = { Nature = { "Coward" } } },
		{ Text = "I'll... I'll light incense for them. I don't know their names, but the kami will.", When = { Nature = { "Timid" } }, Sets = { "LS_WillPray" } },
		{ Text = "I've no right to say anything, {Sir}. Only... you carry them well.", When = { Nature = { "Meek" } } },
		{ Text = "I won't tell a soul. Some things aren't for the well.", When = { Nature = { "Gossip" } } },
		{ Text = "Then you live for them now.", When = { Nature = { "Stoic" } } },
		{ Text = "Then your name is all that's left of them. Carry it high, {Sir}.", When = { Nature = { "Proud" } } },
		{ Text = "Then you've survived the worst there is. The rest is only weather.", When = { Nature = { "Brave" } } },
		{ Text = "I'll light incense for them at the temple this Obon. Someone should.", When = { Nature = AnyNature, Gender = Female }, Sets = { "LS_WillPray" } },
	},
}

Options.LS_LossMother = {
	Label = "My mother lived",
	Bond = 4,
	Sets = { "LS_MotherLives" },
	Next = "Chat",
	Player = { "My mother lived. She's far from here now.", "Only my mother. I send her coin when I can." },
	Replies = {
		{ Text = "Thank the kami. Thank them twice, {Sir}.", When = { Nature = { "Coward" } } },
		{ Text = "Oh, good... she must miss you terribly.", When = { Nature = { "Timid" } } },
		{ Text = "Then you've been a good child to her. I can tell.", When = { Nature = { "Meek" } } },
		{ Text = "Write to her! Mothers live on letters. Mine lived on gossip, but letters too.", When = { Nature = { "Gossip" } } },
		{ Text = "Visit her. While you can.", When = { Nature = { "Stoic" } } },
		{ Text = "A child who sends coin home. There's honor in that, {Sir}.", When = { Nature = { "Proud" } } },
		{ Text = "Then go see her when the roads thaw. Swords can wait. Mothers can't.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_LossHush = {
	Label = "I won't speak of it",
	Trust = 1,
	Next = "Chat",
	Player = { "I'd rather not speak of it.", "Another time, perhaps." },
	Replies = {
		"Of course. Forgive me, {Sir}.",
		"I understand. Some doors stay shut.",
		{ Text = "Of course. ...Of course. I'll stop asking.", When = { Nature = { "Gossip" } } },
		{ Text = "*nods slowly*", When = { Nature = { "Stoic" } } },
	},
}

Options.LS_FromTown = {
	Label = "A castle town",
	Bond = 3,
	Sets = { "LS_ToldOfHome", "LS_FromTown" },
	Next = "LS_FromTownAsk",
	Player = { "A castle town in the west. Walls everywhere.", "I grew up in the shadow of a castle." },
	Replies = {
		{ Text = "Another castle! I still can't look up at ours without my knees going...", When = { Nature = { "Coward" } }, More = { "Why would anyone leave a place with walls, {Sir}?" } },
		{ Text = "A castle town... like us. But an old one. Are the streets really paved there?", When = { Nature = { "Timid" } }, More = { "Wh-why did you leave?" } },
		{ Text = "Ah, then our village must seem very poor to you, {Sir}.", When = { Nature = { "Meek" } }, More = { "What brought you so far from all that?" } },
		{ Text = "A castle town! Is it true the great ladies never see the sun? And the theaters?", When = { Nature = { "Gossip" } }, More = { "No, wait. First: why on earth would you leave?" } },
		{ Text = "Walls. Hm.", When = { Nature = { "Stoic" } }, More = { "Why leave?" } },
		{ Text = "A castle town. Then you know proper manners, at least. Ours is newer. And grander.", When = { Nature = { "Proud" } }, More = { "So why did you leave it for this one?" } },
		{ Text = "Walls keep people in as much as out. I'd have left too.", When = { Nature = { "Brave" } }, More = { "What finally made you go?" } },
	},
}

Nodes.LS_FromTownAsk = { "LS_TownWorld", "LS_TownShame", "LS_Thanks" }

Options.LS_TownWorld = {
	Label = "To see the world",
	Bond = 2,
	Sets = { "LS_Wanderlust" },
	Next = "Chat",
	Player = { "I wanted to see what lay past the walls.", "A world this big, and I'd seen one street of it." },
	Replies = {
		{ Text = "And you found mud, bandits and us. Was it worth it, {Sir}?", When = { Nature = { "Coward" } } },
		{ Text = "I've wished that too. Only... I never had the courage.", When = { Nature = { "Timid" } } },
		{ Text = "And here you are. I hope we don't disappoint, {Sir}.", When = { Nature = { "Meek" } } },
		{ Text = "Oh, you must have such stories! Promise you'll tell me one.", When = { Nature = { "Gossip" } } },
		{ Text = "And? Is it big?", When = { Nature = { "Stoic" } } },
		{ Text = "Wandering is for the young. Don't forget to come back to something.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! A good reason. The best one, maybe.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_TownShame = {
	Label = "I left in disgrace",
	Bond = 4,
	Sets = { "LS_Disgraced" },
	Next = "Chat",
	Player = { "Honestly? I left in disgrace.", "I shamed my house. I wasn't welcome anymore." },
	Replies = {
		{ Text = "Oh... I won't ask what you did. I don't want to know. ...Do I?", When = { Nature = { "Coward" } } },
		{ Text = "I... I won't tell anyone, {Sir}. I promise.", When = { Nature = { "Timid" } } },
		{ Text = "We all fled something. You're welcome here all the same.", When = { Nature = { "Meek" } } },
		{ Text = "Disgrace! Oh, you can't stop there, you have to tell me...", When = { Nature = { "Gossip" } }, More = { "...No. No, I can see it hurts. I'll be quiet. For once." } },
		{ Text = "The road washes most things.", When = { Nature = { "Stoic" } } },
		{ Text = "Disgrace. Hm. A house's honor is not so easily set down, {Sir}.", When = { Nature = { "Proud" } }, More = { "Do you mean to win it back, or not?" }, Next = "LS_TownProud" },
		{ Text = "Then here's a new place to earn a better name. Start today.", When = { Nature = { "Brave" } } },
	},
}

Nodes.LS_TownProud = { "LS_HonorWin", "LS_HonorNo" }

Options.LS_HonorWin = {
	Label = "I'll win it back",
	Bond = 4,
	Sets = { "LS_SeeksHonor" },
	Next = "Chat",
	Player = { "I mean to win it back. Every step is for that.", "One day my name will be clean again." },
	Replies = { "Good. Then you have my respect, {Sir}. A little of it.", "Then walk straight, and I'll be watching." },
}

Options.LS_HonorNo = {
	Label = "Honor feeds no one",
	Bond = -2,
	Mood = -4,
	Next = "Chat",
	Player = { "Honor never filled a rice bowl.", "Let them keep it. I'm free." },
	Replies = { "Spoken like a ronin. ...I'll pretend I didn't hear it.", "Hm. Then we've nothing more to say on it." },
}

Options.LS_FromRoad = {
	Label = "The road is home",
	Bond = 2,
	Sets = { "LS_NoRoots" },
	Next = "LS_FromRoadAsk",
	Player = { "Nowhere. The road is my home.", "I've slept in a hundred villages. None was home." },
	Replies = {
		{ Text = "No home? Where do you sleep when it storms? I'd die of fright.", When = { Nature = { "Coward" } }, More = { "Don't you ever want a roof of your own, {Sir}?" } },
		{ Text = "That sounds... lonely, {Sir}.", When = { Nature = { "Timid" } }, More = { "D-do you ever want to stop somewhere?" } },
		{ Text = "Then let this village be your roof for a night or two, at least.", When = { Nature = { "Meek" } }, More = { "Would you ever settle, do you think?" } },
		{ Text = "A hundred villages! You must know a hundred scandals.", When = { Nature = { "Gossip" } }, More = { "But don't you want a house? A garden? Someone to nag you?" } },
		{ Text = "Hm. Light to carry.", When = { Nature = { "Stoic" } }, More = { "Never tired of it?" } },
		{ Text = "A person should belong somewhere, {Sir}. Even a sword needs a scabbard.", When = { Nature = { "Proud" } }, More = { "Will you never put down roots?" } },
		{ Text = "Ha! I envy you some days. Others I don't.", When = { Nature = { "Brave" } }, More = { "Will you keep walking forever, then?" } },
	},
}

Nodes.LS_FromRoadAsk = { "LS_RoadSomeday", "LS_RoadNever", "LS_Thanks" }

Options.LS_RoadSomeday = {
	Label = "Someday, perhaps",
	Bond = 3,
	Sets = { "LS_MightSettle" },
	Next = "Chat",
	Player = { "Someday. When the sword gets heavy.", "Perhaps, if I find the right place." },
	Replies = {
		{ Text = "Somewhere safe, I hope. With a strong door.", When = { Nature = { "Coward" } } },
		{ Text = "I hope you find it, {Sir}. Really.", When = { Nature = { "Timid" } } },
		{ Text = "Any village would be lucky to have you, {Sir}.", When = { Nature = { "Meek" } } },
		{ Text = "Well, our houses are cheap and our neighbours are nosy. Think on it!", When = { Nature = { "Gossip" } } },
		{ Text = "Swords get heavy. They do.", When = { Nature = { "Stoic" } } },
		{ Text = "Choose well. Not every village deserves you. Ours might.", When = { Nature = { "Proud" } } },
		{ Text = "When you do, I'll help you raise the roof beams.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_RoadNever = {
	Label = "Never",
	Sets = { "LS_Restless" },
	Next = "Chat",
	Player = { "No. A roof would only fall on me.", "Never. Stopping is how they find you." },
	Replies = {
		"Hm. Then walk carefully, {Sir}.",
		"A hard way to live. But it's yours.",
		{ Text = "Who finds you? ...No, don't tell me. Please don't.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "\"How they find you\"? Oh, now I'll wonder all night.", When = { Nature = { "Gossip" } } },
		{ Text = "Mm.", When = { Nature = { "Stoic" } } },
	},
}

Options.LS_FromHush = {
	Label = "Rather not say",
	Next = "Chat",
	Player = { "I'd rather not say.", "Here and there." },
	Replies = {
		"Fair enough, {Sir}. The road keeps its own secrets.",
		"Hm. A mystery, then.",
		{ Text = "A mystery! Now I'll think of nothing else all day.", When = { Nature = { "Gossip" } } },
		{ Text = "As you like. I only asked to be polite.", When = { Nature = { "Proud" } } },
		{ Text = "Of course! I didn't mean to pry, {Sir}!", When = { Nature = { "Coward", "Timid" } } },
	},
}

-- Chapter 1 (Stranger): did you always live here?

Options.LS_Always = {
	Label = "Always lived here?",
	Show = { Standing = Civil, Attitude = Calm, Told = "LS_From" },
	Once = "LS_Always",
	Sets = { "LS_Ch1Done" },
	Trust = 1,
	Next = "LS_AlwaysAsk",
	Player = { "Have you ever lived anywhere else?", "Did you ever think of leaving?" },
	Replies = {
		{ Text = "I went to Kyoto once, for a festival. Too loud. I came home in two days.", More = { "And you, {Sir}? Could you ever settle in a place like this?" } },
		{ Text = "Leave? And who'd mind {N.Workplace}? No. I'll be buried by the temple like everyone.", More = { "But you... could you stop wandering? Here, say?" } },
		{ Text = "In a famine year we walked to an uncle's in the hills. I was six. I remember the hunger more.", More = { "Would you ever stop somewhere like this, {Sir}?" } },
		{ Text = "I nearly went into service at a merchant house in town. My mother cried, so I stayed.", When = { Gender = Female }, More = { "Do you ever think of stopping somewhere, {Sir}?" } },
		{ Text = "I ran off to be a soldier at fifteen. Got as far as the next river and came back hungry.", When = { Gender = Male }, More = { "And you, {Sir}? Could you put down roots here?" } },
		{ Text = "I've carried loads to the capital more times than I can count. Here's just where my bed is.", When = { Job = { "porter" } }, More = { "Funny. You and I both live on the road. Would you ever stop?" } },
		{ Text = "I'm here three days a month and on the road the rest. This village is where my debts live.", When = { Job = { "peddler" } }, More = { "Do you ever think of stopping, {Sir}? I do, every time it rains." } },
		{ Text = "I've crossed this river ten thousand times and never once gone past the other bank.", When = { Job = { "ferryman" } }, More = { "Would you ever stay put, {Sir}?" } },
		{ Text = "My father fished this river, and his father. The fish don't move, so neither do we.", When = { Job = { "fisherman" } }, More = { "Would you ever settle by a river like this, {Sir}?" } },
		{ Text = "I've been posted to three villages. This is the first where the children wave.", When = { Job = { "guard" } }, More = { "Would you stay somewhere like this, {Sir}? We could use a sword." } },
	},
}

Nodes.LS_AlwaysAsk = { "LS_SettleHere", "LS_SettleMaybe", "LS_SettleNo" }

Options.LS_SettleHere = {
	Label = "Here? Perhaps.",
	Bond = 4,
	Sets = { "LS_MightSettleHere" },
	Next = "LS_SettleWhat",
	Player = { "Here? I might, you know.", "A place like this? I could see it." },
	Replies = {
		{ Text = "Here? With us? Oh, then the bandits would think twice!", When = { Nature = { "Coward" } }, More = { "But... what would a swordsman even do here?" } },
		{ Text = "R-really? Here?", When = { Nature = { "Timid" } }, More = { "What would you... do, here?" } },
		{ Text = "We'd be honored, {Sir}. Truly.", When = { Nature = { "Meek" } }, More = { "Though I wonder what you'd do all day." } },
		{ Text = "I know just the house! {Neighbor}'s old storehouse, if you don't mind mice.", When = { Nature = { "Gossip" } }, More = { "But what would you do? Everyone will ask, so tell me first." } },
		{ Text = "Hm.", When = { Nature = { "Stoic" } }, More = { "Doing what?" } },
		{ Text = "Land here isn't handed to drifters, {Sir}. But you could earn it.", When = { Nature = { "Proud" } }, More = { "What use would you make of yourself?" } },
		{ Text = "Ha! Then the hills would finally be safe.", When = { Nature = { "Brave" } }, More = { "So what would you do, plant rice or fight?" } },
	},
}

Nodes.LS_SettleWhat = { "LS_SettleFarm", "LS_SettleProtect", "LS_SettleSake" }

Options.LS_SettleFarm = {
	Label = "Grow rice",
	Bond = 3,
	Sets = { "LS_WouldFarm" },
	Next = "Chat",
	Player = { "Grow rice. Put down the sword for a hoe.", "Farm. Honest work, for once." },
	Replies = {
		"Your back would hate you, but your sleep would be sweet.",
		"A sword-hand on a hoe? I'd pay to watch that, {Sir}.",
		{ Text = "Ha! You've never been bent double at planting. Come try it one spring.", When = { Job = { "rice farmer" } } },
		{ Text = "Farming is harder than fighting, {Sir}. Remember that.", When = { Nature = { "Proud" } } },
		{ Text = "Good work. Hard work.", When = { Nature = { "Stoic" } } },
	},
}

Options.LS_SettleProtect = {
	Label = "Guard the village",
	Bond = 4,
	Sets = { "LS_WouldProtect" },
	Next = "Chat",
	Player = { "Keep the bandits off you. Someone should.", "Watch over this place. It deserves it." },
	Replies = {
		{ Text = "Oh, kami bless you, {Sir}. I'd finally sleep again.", When = { Nature = { "Coward" } } },
		{ Text = "That would be... wonderful.", When = { Nature = { "Timid" } } },
		{ Text = "We couldn't pay you much, {Sir}. But we'd feed you.", When = { Nature = { "Meek" } } },
		{ Text = "Oh, the whole village would talk! The old women loudest.", When = { Nature = { "Gossip" } } },
		{ Text = "Good.", When = { Nature = { "Stoic" } } },
		{ Text = "We have the Shinsengumi. But... a real blade wouldn't hurt.", When = { Nature = { "Proud" } } },
		{ Text = "Then I'd stand beside you when they came.", When = { Nature = { "Brave" } } },
		{ Text = "Hm. The Shinsengumi could use you. Don't tell the captain I said so.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LS_SettleSake = {
	Label = "Drink at the teahouse",
	Trust = 2,
	Mood = 6,
	Next = "Chat",
	Player = { "Drink at {Okami}'s teahouse and nap in the sun.", "Honestly? Drink sake and grow fat." },
	Replies = {
		"Ha! Then you'd fit in with half the men here.",
		"{Okami} would have all your coin in a month, {Sir}.",
		{ Text = "*almost smiles*", When = { Nature = { "Stoic" } } },
		{ Text = "Hmph. We have idlers enough.", When = { Nature = { "Proud" } } },
		{ Text = "You'd hear everything at the teahouse. You'd be my rival!", When = { Nature = { "Gossip" } } },
	},
}

Options.LS_SettleMaybe = {
	Label = "Someday, maybe",
	Bond = 2,
	Sets = { "LS_MightSettle" },
	Next = "LS_SettleStop",
	Player = { "Someday, maybe. Not yet.", "When my work is done, perhaps." },
	Replies = {
		"\"Not yet.\" Then what would make it time, {Sir}?",
		"Hm. And what would have to happen first?",
		{ Text = "What would end it?", When = { Nature = { "Stoic" } } },
		{ Text = "Not yet? So there IS something you're chasing. What?", When = { Nature = { "Gossip" } } },
		{ Text = "Your work... is it the dangerous kind? What would make it end?", When = { Nature = { "Coward" } } },
	},
}

Nodes.LS_SettleStop = { "LS_StopPeace", "LS_StopPerson", "LS_StopDead" }

Options.LS_StopPeace = {
	Label = "When there's peace",
	Bond = 2,
	Next = "Chat",
	Player = { "When the roads are safe. Then I'll rest.", "When I'm no longer needed." },
	Replies = {
		"Then you'll walk forever, {Sir}. But it's a good reason.",
		"Peace? Ha. I'll keep a mat warm for you anyway.",
		{ Text = "Then let's make the roads safe sooner.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_StopPerson = {
	Label = "If someone asked",
	Bond = 3,
	Sets = { "LS_WaitsToBeAsked" },
	Next = "Chat",
	Player = { "If someone asked me to stay. No one ever has.", "If anyone ever asked me to." },
	Replies = {
		{ Text = "Not me! I mean, not that you shouldn't... oh, forget I spoke.", When = { Nature = { "Coward" } } },
		{ Text = "*blushes* ...Someone might. One day.", When = { Nature = { "Timid" } } },
		{ Text = "Someone will, {Sir}. I'm sure of it.", When = { Nature = { "Meek" } } },
		{ Text = "Oh! I know three people who'd ask. I won't say who. Yet.", When = { Nature = { "Gossip" } } },
		{ Text = "Hm. Maybe someone will.", When = { Nature = { "Stoic" } } },
		{ Text = "Then wait to be asked by someone worth staying for.", When = { Nature = { "Proud" } } },
		{ Text = "Then stay. There. Now someone's asked.", When = { Nature = { "Brave" } }, Sets = { "LS_AskedToStay" } },
	},
}

Options.LS_StopDead = {
	Label = "When I'm dead",
	Mood = -2,
	Next = "Chat",
	Player = { "When I'm dead. That's when I'll stop.", "Swords like mine don't retire." },
	Replies = {
		"Don't say such things. The kami listen, {Sir}.",
		{ Text = "Don't! Don't tempt them, {Sir}!", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Mm. Honest.", When = { Nature = { "Stoic" } } },
		{ Text = "Then die old, at least.", When = { Nature = { "Brave", "Proud" } } },
	},
}

Options.LS_SettleNo = {
	Label = "A sword can't stay",
	Sets = { "LS_Restless" },
	Next = "Chat",
	Player = { "No. A sword can't stay in one place.", "I'd only bring trouble to your door." },
	Replies = {
		"Trouble finds us anyway, {Sir}. But I understand.",
		"Pity. You'd have been good for this place.",
		{ Text = "Bring trouble? Oh, now I'm curious.", When = { Nature = { "Gossip" } } },
		{ Text = "As you wish. We'll manage without you, as always.", When = { Nature = { "Proud" } } },
	},
}

-- Chapter 1 (Stranger): how did you come to your trade?

Options.LS_Trade = {
	Label = "How did you start?",
	Show = { Standing = Civil, Attitude = Calm },
	Once = "LS_Trade",
	Trust = 1,
	Next = "LS_TradeAsk",
	Player = { "How did you come to be a {N.Job}?", "Who taught you your trade?" },
	Replies = {
		{ Text = "My parents did it, and theirs before. That's how it goes here.", More = { "And you? Who taught you the sword?" } },
		{ Text = "Nobody chooses the paddies, {Sir}. You're born with mud between your toes.", When = { Job = { "rice farmer" } }, More = { "My grandmother taught me to read the water. Who put a sword in your hand?" } },
		{ Text = "Apprenticed at ten. I swept shavings for three years before I touched a plane.", When = { Job = { "carpenter" } }, More = { "My master rapped my knuckles for every crooked joint. Who taught you the blade?" } },
		{ Text = "My father threw me in the river at four. Said if I could float, I could fish.", When = { Job = { "fisherman" } }, More = { "Who threw you into swordwork, {Sir}?" } },
		{ Text = "My uncle's forge. I pumped the bellows till my arms were rope.", When = { Job = { "blacksmith" } }, More = { "I've made blades, you know. Never used one. Who taught you to use yours?" } },
		{ Text = "My mother's shop. Up before the temple bell every day of my life, grinding beans.", When = { Job = { "tofu maker" } }, More = { "Tofu waits for no one. And you, {Sir}? Who taught you the sword?" } },
		{ Text = "The worms chose me. My grandmother said they were calmer when I sang to them.", When = { Job = { "silk farmer" } }, More = { "Odd, isn't it? And you? Who taught you your art?" } },
		{ Text = "I swept a brewery for a master who never smiled. One winter he tasted my batch and nodded.", When = { Job = { "sake brewer" } }, More = { "One nod, in seven years. Who taught you, {Sir}?" } },
		{ Text = "My father's kilns. You learn to read smoke the way priests read sutras.", When = { Job = { "charcoal burner" } }, More = { "Up there alone, you think a lot. Who taught you the sword?" } },
		{ Text = "A debt, {Sir}. My father's. I've been walking it off since I was twelve.", When = { Job = { "peddler" } }, More = { "And you? How did you come to carry steel?" } },
		{ Text = "My master said a barrel is only a promise that holds. I liked that.", When = { Job = { "cooper" } }, More = { "Who taught you, {Sir}? Someone strict, by the look of you." } },
		{ Text = "My grandfather's hands got too stiff to braid, so mine took over at eight.", When = { Job = { "sandal maker" } }, More = { "Every traveler wears out what I make. Who taught you the sword?" } },
		{ Text = "The old ferryman had no sons. I carried his lunch, then his pole, then his job.", When = { Job = { "ferryman" } }, More = { "And who handed you a sword, {Sir}?" } },
		{ Text = "Strong back, empty head, my father said. So he sent me to the highway.", When = { Job = { "porter" } }, More = { "I've carried swords for samurai. Never swung one. Who taught you?" } },
		{ Text = "My father, and his axe. The axe is older than me, and kinder.", When = { Job = { "woodcutter" } }, More = { "Who taught you your blade, {Sir}?" } },
		{ Text = "I broke a hundred bowls before one survived the kiln. My master kept that one.", When = { Job = { "potter" } }, More = { "He still has it, the old goat. Who taught you, {Sir}?" } },
		{ Text = "I loved the sound of rain on oiled paper as a child. So I learned to make it.", When = { Job = { "umbrella maker" } }, More = { "A silly reason, I know. Who taught you the sword?" } },
		{ Text = "My father painted lanterns for the Bon dance. I wanted to be the one making the light.", When = { Job = { "lantern maker" } }, More = { "And you, {Sir}? Who taught you?" } },
		{ Text = "I was always hungry, {Sir}. Feeding others was the closest I got to a full belly.", When = { Job = { "cook" } }, More = { "Who taught you the sword? Not a cook, I hope." } },
		{ Text = "My mother sat me at the loom when I could barely reach the treadle.", When = { Job = { "weaver" } }, More = { "She said a woman's worth shows in her cloth. Who taught you, {Sir}?" } },
		{ Text = "I mended my brothers' rags so often I decided to be paid for it.", When = { Job = { "seamstress" } }, More = { "And who taught you your craft, {Sir}?" } },
		{ Text = "{Okami} took me in when I had nowhere else. Pouring tea is easy. Smiling at drunks is the art.", When = { Job = { "teahouse maid" } }, More = { "Who taught you, {Sir}? The sword, I mean. Not the smiling." } },
		{ Text = "My grandmother knew every weed on the hill. I followed her with a basket.", When = { Job = { "herb seller" } }, More = { "Half the cures in this village are hers. Who taught you the sword?" } },
		{ Text = "Third son, no land. It was the Shinsengumi or the monastery, and I like meat.", When = { Job = { "guard" } }, More = { "Who trained you, {Sir}? You stand like someone trained." } },
	},
}

Nodes.LS_TradeAsk = { "LS_SwordFather", "LS_SwordTemple", "LS_SwordSelf", "LS_SwordHush" }

Options.LS_SwordFather = {
	Label = "My father",
	Bond = 3,
	Sets = { "LS_SwordFather" },
	Next = "LS_TradeOther",
	Player = { "My father, in the yard, before dawn. Every day.", "My father. He was hard, but he was right." },
	Replies = {
		{ Text = "Like my trade, then. Our fathers' hands on ours.", More = { "Did you ever wish for another life, {Sir}?" } },
		{ Text = "A father who teaches killing... I'd have run away.", When = { Nature = { "Coward", "Timid" } }, More = { "Did you ever want to do something else?" } },
		{ Text = "A family blade. Good. That I respect.", When = { Nature = { "Proud" } }, More = { "Did you never want another path?" } },
		{ Text = "Before dawn. Good.", When = { Nature = { "Stoic" } }, More = { "Ever want something else?" } },
		{ Text = "Is he still living? Is he proud of you? Oh, sorry, I ask too much.", When = { Nature = { "Gossip" } }, More = { "But tell me, did you ever want another life?" } },
	},
}

Options.LS_SwordTemple = {
	Label = "A temple monk",
	Bond = 3,
	Sets = { "LS_SwordTemple" },
	Next = "LS_TradeOther",
	Player = { "A monk in a mountain temple. He taught me to sit before he taught me to cut.", "Monks. Odd teachers for killing, I know." },
	Replies = {
		{ Text = "A monk with a sword? The kami have a sense of humor.", More = { "Did you ever want another life? Shaving your head, maybe?" } },
		{ Text = "Monks fight? Then nowhere is safe.", When = { Nature = { "Coward" } }, More = { "Did you ever want to be something else?" } },
		{ Text = "That explains how still you stand.", When = { Nature = { "Stoic", "Brave" } }, More = { "Ever wish you'd stayed on the mountain?" } },
		{ Text = "Oh, Priest {Priest} would love you. Or faint.", When = { Nature = { "Gossip" } }, More = { "Did you ever want a different life, though?" } },
	},
}

Options.LS_SwordSelf = {
	Label = "No one. I survived",
	Bond = 2,
	Sets = { "LS_SwordSelf" },
	Next = "LS_TradeOther",
	Player = { "No one. I learned by not dying.", "The road taught me. Every scar is a lesson." },
	Replies = {
		{ Text = "That's the hardest school there is.", More = { "Did you ever want another life, {Sir}?" } },
		{ Text = "Ha! The cruelest master. And the most honest.", When = { Nature = { "Brave" } }, More = { "Ever wish you'd been something else?" } },
		{ Text = "Every scar? How many do you... no, don't show me.", When = { Nature = { "Coward" } }, More = { "Did you ever want a gentler life?" } },
		{ Text = "No lineage. Then your blade is only as good as your last fight.", When = { Nature = { "Proud" } }, More = { "Did you never want something steadier?" } },
		{ Text = "That sounds... very painful.", When = { Nature = { "Timid", "Meek" } }, More = { "Did you ever wish for another life?" } },
	},
}

Options.LS_SwordHush = {
	Label = "A long story",
	Next = "Chat",
	Player = { "That's a long story. Another day.", "Someone I'd rather not name." },
	Replies = {
		"Another day, then. I'll hold you to it.",
		"Hm. A secret teacher. Very well.",
		{ Text = "Oh, you're cruel, {Sir}! Leaving me hanging like that.", When = { Nature = { "Gossip" } } },
	},
}

Nodes.LS_TradeOther = { "LS_OtherPeace", "LS_OtherNone", "LS_OtherYours" }

Options.LS_OtherPeace = {
	Label = "A life like yours",
	Bond = 3,
	Sets = { "LS_EnviesPeace" },
	Next = "Chat",
	Player = { "Some days I want a life like yours. Simple.", "I envy you, sometimes." },
	Replies = {
		{ Text = "Mine is safer, at least. Mostly. When the tax men aren't here.", When = { Nature = { "Coward" } } },
		{ Text = "M-mine? Nobody's ever envied me.", When = { Nature = { "Timid" } } },
		{ Text = "Mine? Oh, {Sir}, you're teasing me.", When = { Nature = { "Meek" } } },
		{ Text = "Swap with me for a day! I'll wear the sword, you hear the gossip.", When = { Nature = { "Gossip" } } },
		{ Text = "It's not simple. But it's good.", When = { Nature = { "Stoic" } } },
		{ Text = "Of course you do. It's a good life, done well.", When = { Nature = { "Proud" } } },
		{ Text = "Simple? Ha! Try it in tax season, {Sir}.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_OtherNone = {
	Label = "Steel is all I know",
	Next = "Chat",
	Player = { "No. Steel is all I know.", "I was made for this." },
	Replies = {
		"Then be good at it, {Sir}. And be kind with it.",
		{ Text = "A clear path. Good.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "That's... a little frightening, {Sir}.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Ha. Then don't let anyone take it from you.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_OtherYours = {
	Label = "Did you?",
	Bond = 2,
	Next = "Chat",
	Player = { "And you? Did you ever want another life?", "Would you have chosen differently?" },
	Replies = {
		{ Text = "I wanted to be a monk. Safe walls, quiet prayers. But the dark halls scare me.", When = { Nature = { "Coward" } } },
		{ Text = "I... I wanted to dance at the shrine. I was too shy even to ask.", When = { Nature = { "Timid" } } },
		{ Text = "I never thought my wishes mattered much, {Sir}. I still don't.", When = { Nature = { "Meek" } } },
		{ Text = "A storyteller! In the city, with a fan and a crowd. I'd have been famous.", When = { Nature = { "Gossip" } } },
		{ Text = "No.", When = { Nature = { "Stoic" } }, More = { "...A boat. Once. Long ago." } },
		{ Text = "I'd have served a lord, had my grandfather not lost our stipend. Yet here I am.", When = { Nature = { "Proud" } } },
		{ Text = "I wanted your life, {Sir}. Swords and roads. I still might.", When = { Nature = { "Brave" } } },
		{ Text = "I wanted to be a carpenter. My brother got the apprenticeship. I got the spear.", When = { Role = Guard, Nature = AnyNature } },
	},
}

-- Chapter 2 (Acquaintance): dreams

Options.LS_Dream = {
	Label = "Any dreams?",
	Show = { Standing = Known, Attitude = Calm, Flag = "LS_Ch1Done" },
	Once = "LS_Dream",
	Bond = 2,
	Next = "LS_DreamAsk",
	Player = {
		"If you could do anything at all, what would it be?",
		{ Text = "Do you have a dream, {N}?", When = { Met = true } },
	},
	Replies = {
		{ Text = "To sleep one whole night without hearing bandits in every gust of wind.", When = { Nature = { "Coward" } }, More = { "Small, isn't it? ...What do you dream of, {Sir}?" } },
		{ Text = "I'd like to see the sea. Just once. I've only ever heard it in shells.", When = { Nature = { "Timid" } }, More = { "And you? Do you... have a dream?" } },
		{ Text = "To be truly useful to someone, once. Not just put up with.", When = { Nature = { "Meek" } }, More = { "Forgive me, that was gloomy. What's yours, {Sir}?" } },
		{ Text = "To see Kyoto! Eighty bridges and a scandal under every one.", When = { Nature = { "Gossip" } }, More = { "Your turn! What do you dream of? And don't say swords." } },
		{ Text = "A good roof. A quiet death. Grandchildren who sweep my grave.", When = { Nature = { "Stoic" } }, More = { "You?" } },
		{ Text = "My name carved on the temple bell, as its donor. Let them read it for a hundred years.", When = { Nature = { "Proud" } }, More = { "And what does a swordsman dream of?" } },
		{ Text = "To climb Fuji before my knees give out. I'll shout from the top so you hear it.", When = { Nature = { "Brave" } }, More = { "What about you, {Sir}?" } },
		{ Text = "My own stall, with my own name on the curtain. Not my father's. Not a husband's. Mine.", When = { Role = Villager, Gender = Female, Nature = AnyNature }, More = { "Don't laugh. What's yours, {Sir}?" } },
		{ Text = "A boat of my own, with a sail. Out past the river mouth to the sea.", When = { Role = Villager, Gender = Male, Nature = AnyNature }, More = { "My father says I'm a fool. What's your dream, {Sir}?" } },
		{ Text = "Make captain. Or quit and grow radishes. It changes with the weather.", When = { Role = Guard, Nature = AnyNature }, More = { "And you, {Sir}? What are you walking toward?" } },
	},
}

Nodes.LS_DreamAsk = { "LS_DreamPeace", "LS_DreamGlory", "LS_DreamHome", "LS_DreamNone" }

Options.LS_DreamPeace = {
	Label = "Never drawing again",
	Bond = 3,
	Sets = { "LS_DreamPeace" },
	Next = "LS_DreamPush",
	Player = { "One day when I needn't draw my sword.", "Peace. Real peace. I'd hang my blade on a wall." },
	Replies = {
		{ Text = "A wall for your sword. I like that.", More = { "Mine feels so far off, {Sir}. Coin, time, courage... Should I even try?" } },
		{ Text = "Then we dream the same thing, you and I.", When = { Nature = { "Coward" } }, More = { "But dreams cost coin and courage. I have neither. Should I give mine up?" } },
		{ Text = "A warrior who wants peace. Rare. Wise.", When = { Nature = { "Proud" } }, More = { "Mine costs coin I don't have. Should I wait, or reach for it?" } },
		{ Text = "After your village burned... of course you'd want peace.", When = { Flag = "LS_HomeLost" }, More = { "Mine feels selfish next to that. Should I even chase it?" } },
	},
}

Options.LS_DreamGlory = {
	Label = "To be the best blade",
	Bond = 1,
	Sets = { "LS_DreamGlory" },
	Next = "LS_DreamPush",
	Player = { "To be the finest sword in the land.", "To be remembered. Songs, the lot." },
	Replies = {
		{ Text = "Songs, is it? Mind they're not sung at your funeral.", More = { "Mine's humbler. Should I chase it, do you think?" } },
		{ Text = "Ambition! Finally, someone with a spine.", When = { Nature = { "Proud" } }, More = { "Mine is smaller, but it costs. Should I reach for it?" } },
		{ Text = "Th-the best? So everyone would want to fight you?", When = { Nature = { "Coward", "Timid" } }, More = { "I'd want a smaller dream. Like mine. Should I... chase it?" } },
		{ Text = "Ha! Then I'll tell people I knew you before.", When = { Nature = { "Brave", "Gossip" } }, More = { "And mine? Should I go for it, or am I a fool?" } },
		{ Text = "Hm. A heavy dream.", When = { Nature = { "Stoic" } }, More = { "Mine. Worth chasing?" } },
	},
}

Options.LS_DreamHome = {
	Label = "A home to return to",
	Bond = 3,
	Sets = { "LS_DreamHome" },
	Next = "LS_DreamPush",
	Player = { "A home to come back to. Someone at the door.", "A place where someone waits for me." },
	Replies = {
		{ Text = "That's not a small dream, {Sir}. That's the biggest one.", More = { "Mine feels foolish next to it. Should I even try for it?" } },
		{ Text = "After what happened to your village... of course.", When = { Flag = "LS_HomeLost" }, More = { "Mine seems so small beside that. Should I chase it?" } },
		{ Text = "So the road isn't home after all. I wondered.", When = { Flag = "LS_NoRoots" }, More = { "Funny. Should I chase mine, then?" } },
		{ Text = "Oh! A sweetheart somewhere? No? A cat, then?", When = { Nature = { "Gossip" } }, More = { "Fine, keep your secrets. Should I chase mine?" } },
		{ Text = "You deserve that, {Sir}. Truly.", When = { Nature = { "Meek", "Timid" } }, More = { "Should I... chase my own, do you think?" } },
	},
}

Options.LS_DreamNone = {
	Label = "I stopped dreaming",
	Mood = -2,
	Next = "Chat",
	Player = { "I stopped dreaming a long time ago.", "Dreams are for people who sleep well." },
	Replies = {
		"That's the saddest thing I've heard all week, {Sir}.",
		"Then borrow one of mine until you find your own.",
		{ Text = "Oh... I'm sorry, {Sir}.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Then start again. Today. Small ones first.", When = { Nature = { "Brave" } } },
		{ Text = "Mm. Some nights, me too.", When = { Nature = { "Stoic" } } },
	},
}

Nodes.LS_DreamPush = { "LS_PushGo", "LS_PushWait", "LS_PushFund", "LS_Thanks" }

Options.LS_PushGo = {
	Label = "Chase it",
	Bond = 4,
	Sets = { "LS_UrgedDream" },
	Next = "Chat",
	Player = { "Chase it. Life's too short to wait.", "Go for it. I'd regret it if you didn't." },
	Replies = {
		{ Text = "You think I could? ...Maybe. Maybe a little.", When = { Nature = { "Coward" } } },
		{ Text = "I... I'll try. I'll really try.", When = { Nature = { "Timid" } } },
		{ Text = "If you believe it, {Sir}, maybe I can too.", When = { Nature = { "Meek" } } },
		{ Text = "Oh, now I have to, or you'll tell everyone I lost my nerve!", When = { Nature = { "Gossip" } } },
		{ Text = "*a long breath* ...Yes.", When = { Nature = { "Stoic" } } },
		{ Text = "I hardly needed telling. But I'll remember you said it.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! That's what I wanted to hear.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_PushWait = {
	Label = "Wait a better year",
	Bond = 1,
	Sets = { "LS_UrgedWait" },
	Next = "Chat",
	Player = { "Wait for a better year. No sense starving for it.", "Be patient. The time will come." },
	Replies = {
		"Sensible. My mother would like you, {Sir}.",
		"Patience. Yes. I've had plenty of practice.",
		{ Text = "Hm. Wise, maybe. I hate it.", When = { Nature = { "Brave" } } },
		{ Text = "That's what everyone says! ...They might be right.", When = { Nature = { "Gossip" } } },
	},
}

Options.LS_PushFund = {
	Label = "Here, for your dream",
	Spend = 30,
	Bond = 8,
	Mood = 8,
	Sets = { "LS_FundedDream" },
	Next = "Chat",
	Player = { "Here. Thirty Tetsu toward it. Don't argue.", "Take this. A small start for a big dream." },
	Replies = {
		{ Text = "For me? N-no one's ever... I'll guard it with my life.", When = { Nature = { "Coward" } } },
		{ Text = "I... I can't... *clutches the coins* Thank you.", When = { Nature = { "Timid" } } },
		{ Text = "I don't deserve this, {Sir}. I'll make it worth it. I swear.", When = { Nature = { "Meek" } } },
		{ Text = "Coin for my dream! I'll tell everyone how... no. This one I keep to myself.", When = { Nature = { "Gossip" } } },
		{ Text = "*stares at the coins* ...I won't forget this.", When = { Nature = { "Stoic" } } },
		{ Text = "I can't accept char... *swallows* No. I accept. Thank you.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Then I can't back out now. Thank you, {Sir}.", When = { Nature = { "Brave" } } },
	},
}

-- Chapter 2 (Acquaintance): the happiest day

Options.LS_BestDay = {
	Label = "Your happiest day?",
	Show = { Standing = Known, Attitude = Calm, Told = "LS_Dream" },
	Once = "LS_BestDay",
	Bond = 2,
	Next = "LS_BestAsk",
	Player = { "What was the happiest day of your life?", "Tell me about a good day. The best one." },
	Replies = {
		{ Text = "The day the bandits passed us by. We hid in the rice store all night, and at dawn they'd gone.", When = { Nature = { "Coward" } }, More = { "We laughed like fools. Strange happy day, isn't it? What was yours?" } },
		{ Text = "A Tanabata night. The wind took my wish paper straight up, like the stars caught it.", When = { Nature = { "Timid" } }, More = { "Wh-what was your best day?" } },
		{ Text = "The day {N.Father} said my work was good. Once in his life, he said it.", When = { Nature = { "Meek" } }, More = { "Silly. And yours, {Sir}?" } },
		{ Text = "The New Year {Woman} fell in the pond in her best kimono! I laughed till I cried.", When = { Nature = { "Gossip" } }, More = { "No, wait, it was also the day I... never mind. Yours! Tell me yours." } },
		{ Text = "The first thing I made alone that was good. Ate supper that night like a lord.", When = { Nature = { "Stoic" } }, More = { "Yours?" } },
		{ Text = "The day the headman bowed to my father before the whole village. I was seven. I stood very straight.", When = { Nature = { "Proud" } }, More = { "What was yours, {Sir}?" } },
		{ Text = "The summer flood. I carried {Someone}'s grandmother out on my back, water to my chest.", When = { Nature = { "Brave" } }, More = { "She bit my ear the whole way. Best day of my life. And yours?" } },
		{ Text = "My first Bon dance in a new yukata. Indigo, with white cranes. I've never felt so beautiful.", When = { Role = Villager, Gender = Female, Nature = AnyNature }, More = { "Don't laugh. And yours, {Sir}?" } },
		{ Text = "The day I threw {Someone} at the shrine sumo. He was twice my size. Everyone cheered.", When = { Role = Villager, Gender = Male, Nature = AnyNature }, More = { "He still says I cheated. What was yours?" } },
		{ Text = "My first day in the Shinsengumi coat. My mother cried. I strutted like a rooster.", When = { Role = Guard, Nature = AnyNature }, More = { "What about you, {Sir}?" } },
	},
}

Nodes.LS_BestAsk = { "LS_BestDuel", "LS_BestFamily", "LS_BestToday", "LS_Thanks" }

Options.LS_BestDuel = {
	Label = "My first victory",
	Bond = 2,
	Next = "LS_BestDuelAsk",
	Player = { "The day I won my first real duel.", "When I first beat someone who meant to kill me." },
	Replies = {
		{ Text = "A duel? Of course it was.", More = { "Did the other one live?" } },
		{ Text = "A duel? To the... the death?", When = { Nature = { "Coward", "Timid" } }, More = { "Did you... kill him?" } },
		{ Text = "Ha! I knew it'd be a fight.", When = { Nature = { "Brave", "Gossip" } }, More = { "Did he live?" } },
		{ Text = "A fitting answer.", When = { Nature = { "Proud", "Stoic" } }, More = { "And your opponent? Did he survive?" } },
	},
}

Nodes.LS_BestDuelAsk = { "LS_DuelSpared", "LS_DuelKilled", "LS_DuelHush" }

Options.LS_DuelSpared = {
	Label = "I let him live",
	Bond = 3,
	Sets = { "LS_Merciful" },
	Next = "Chat",
	Player = { "He lived. I made sure of it.", "I let him walk away. He thanked me, after." },
	Replies = {
		"Then it was a good day for both of you.",
		{ Text = "Oh, good. Good. I like you better already.", When = { Nature = { "Coward", "Timid", "Meek" } } },
		{ Text = "Mercy from strength. That's the real victory.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Then he owes you a life. Useful.", When = { Nature = { "Brave", "Gossip" } } },
		{ Text = "Good.", When = { Nature = { "Stoic" } } },
	},
}

Options.LS_DuelKilled = {
	Label = "He didn't live",
	Sets = { "LS_Killer" },
	Next = "Chat",
	Player = { "He didn't. That's how duels end.", "No. I still see his face sometimes." },
	Replies = {
		{ Text = "*steps back a little* ...I see.", When = { Nature = { "Coward" } } },
		{ Text = "Oh... oh.", When = { Nature = { "Timid" } } },
		{ Text = "And still you call it your best day... I'm sorry, {Sir}.", When = { Nature = { "Meek" } } },
		{ Text = "...I won't repeat that one. Not even to {Woman}.", When = { Nature = { "Gossip" } } },
		{ Text = "Steel is steel.", When = { Nature = { "Stoic" } } },
		{ Text = "He chose to face you. He knew the price.", When = { Nature = { "Proud" } } },
		{ Text = "Then honor him by living well.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_DuelHush = {
	Label = "Doesn't matter now",
	Next = "Chat",
	Player = { "It doesn't matter now.", "Let's leave him out of it." },
	Replies = { "As you say, {Sir}.", "Hm. Some things are best left in the dirt." },
}

Options.LS_BestFamily = {
	Label = "A meal, long ago",
	Bond = 4,
	Next = "Chat",
	Player = { "A plain supper with my family. Nothing special. That's why.", "Eating with my family, long ago. I didn't know it was the best." },
	Replies = {
		"The plain days are the best ones. You only learn it later.",
		"Ah. You only know it was the best once it's gone.",
		{ Text = "With the family you lost? ...Then you remember it for them, too.", When = { Flag = "LS_SharedLoss" } },
		{ Text = "Before the fire. ...I'm glad you still have that day, {Sir}.", When = { Flag = "LS_HomeLost" } },
	},
}

Options.LS_BestToday = {
	Label = "Maybe today",
	Trust = 2,
	Mood = 6,
	Bond = 2,
	Next = "Chat",
	Player = { "Honestly? This one's not bad.", "Maybe today. Talking with you." },
	Replies = {
		{ Text = "T-today? Nothing's even happened today!", When = { Nature = { "Coward" } } },
		{ Text = "*hides face* You can't just say things like that, {Sir}...", When = { Nature = { "Timid" } } },
		{ Text = "Oh, {Sir}... you're too kind to a plain {N.Job}.", When = { Nature = { "Meek" } } },
		{ Text = "Oh! Wait until I tell... no. No, this one's mine.", When = { Nature = { "Gossip" } } },
		{ Text = "*looks away, smiling*", When = { Nature = { "Stoic" } } },
		{ Text = "Flattery. ...Well-made flattery, I'll allow.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Then the day's not over. Let's make it better.", When = { Nature = { "Brave" } } },
	},
}

-- Chapter 2 (Acquaintance): regrets

Options.LS_Regret = {
	Label = "Any regrets?",
	Show = { Standing = Known, Attitude = Calm, Told = "LS_BestDay" },
	Once = "LS_Regret",
	Sets = { "LS_Ch2Done" },
	Bond = 3,
	Next = "LS_RegretAsk",
	Player = { "Is there anything you regret?", "If you could undo one thing, what would it be?" },
	Replies = {
		{ Text = "When bandits came three summers back, I hid. {Someone} didn't. He has a scar, and I have this.", When = { Nature = { "Coward" } }, More = { "He never blamed me. That's worse. ...Can a person ever make up for that?" } },
		{ Text = "There was someone I liked. I never said a word. Now they belong to someone else.", When = { Nature = { "Timid" } }, More = { "Is it... too late, do you think? For anything?" } },
		{ Text = "I let my brother take a beating for a jar I broke. We were children. He's never mentioned it.", When = { Nature = { "Meek" } }, More = { "I should say something. Shouldn't I?" } },
		{ Text = "I once told a secret that wasn't mine. A wedding fell apart. I see her at the well every morning.", When = { Nature = { "Gossip" } }, More = { "She smiles at me. She doesn't know. Can I ever make that right?" } },
		{ Text = "I left my teacher's house in anger. He died before I went back.", When = { Nature = { "Stoic" } }, More = { "...What does one do with that?" } },
		{ Text = "I spoke cruelly to a friend who needed me. Pride, {Sir}. We haven't spoken in nine years.", When = { Nature = { "Proud" } }, More = { "Nine years. Is it too late, do you think?" } },
		{ Text = "When the tax men took {Woman}'s seed rice, I said nothing. Brave everywhere but there.", When = { Nature = { "Brave" } }, More = { "I could still make it right. Should I?" } },
		{ Text = "I let a thief go once, because he was a boy. They hanged him in the next province for the same.", When = { Role = Guard, Nature = AnyNature }, More = { "If I'd taken him in, he'd have been flogged and lived. What do you think?" } },
	},
}

Nodes.LS_RegretAsk = { "LS_RegretAmend", "LS_RegretForgive", "LS_RegretMine", "LS_RegretHard" }

Options.LS_RegretAmend = {
	Label = "Make it right",
	Bond = 5,
	Sets = { "LS_UrgedAmends" },
	Next = "Chat",
	Player = { "Make it right while you still can.", "It's not too late. Go and say it." },
	Replies = {
		{ Text = "Me? Go and... yes. Yes, I should. Kami give me legs.", When = { Nature = { "Coward" } } },
		{ Text = "S-say it? Out loud? ...Maybe I could. Maybe.", When = { Nature = { "Timid" } } },
		{ Text = "You're right. I've hidden behind silence long enough.", When = { Nature = { "Meek" } } },
		{ Text = "For once I'll use my mouth for something good. Thank you, {Sir}.", When = { Nature = { "Gossip" } } },
		{ Text = "...Yes. Tomorrow.", When = { Nature = { "Stoic" } } },
		{ Text = "Bow first. Me. ...It would kill me. But you're right.", When = { Nature = { "Proud" } } },
		{ Text = "Ha. You telling me to be brave. Fine. I will.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_RegretForgive = {
	Label = "Forgive yourself",
	Bond = 4,
	Sets = { "LS_Absolved" },
	Next = "Chat",
	Player = { "You were young, or afraid. Forgive yourself.", "Carrying it won't fix it. Set it down." },
	Replies = {
		"Easier said, {Sir}. But it helps to hear it.",
		"Set it down... I'll try. It's heavy, after so long.",
		{ Text = "Hm. Maybe.", When = { Nature = { "Stoic" } } },
		{ Text = "Forgive myself? I'm not sure I'm allowed.", When = { Nature = { "Proud" } } },
		{ Text = "No one's ever told me that before.", When = { Nature = { "Meek", "Timid" } } },
	},
}

Options.LS_RegretMine = {
	Label = "I carry one too",
	Bond = 6,
	Next = "LS_RegretMineAsk",
	Player = { "I carry one too. Heavier, maybe.", "You're not alone in that. I have one." },
	Replies = {
		"You? ...Will you tell me?",
		{ Text = "I'll keep it. I swear on my mother's grave. Well, her future grave.", When = { Nature = { "Gossip" } } },
		{ Text = "Tell me.", When = { Nature = { "Stoic" } } },
		{ Text = "Is it... something terrible?", When = { Nature = { "Coward", "Timid" } } },
	},
}

Nodes.LS_RegretMineAsk = { "LS_MineLeft", "LS_MineKilled", "LS_MinePromise" }

Options.LS_MineLeft = {
	Label = "I left someone",
	Bond = 4,
	Sets = { "LS_PlayerGuilt" },
	Next = "Chat",
	Player = { "I left someone behind to save myself. They didn't make it.", "I ran, once. Someone paid for it." },
	Replies = {
		"Then you know exactly what I mean. Thank you for telling me.",
		{ Text = "The night your village burned? ...Oh, {Sir}.", When = { Flag = "LS_HomeLost" }, More = { "Then we're the same, you and I. We ran, and we live with it." } },
		{ Text = "Then... you're like me. I didn't think a swordsman could be.", When = { Nature = { "Coward" } } },
		{ Text = "And now you walk toward trouble, to pay for it. I see that.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_MineKilled = {
	Label = "Killed one who begged",
	Bond = 3,
	Sets = { "LS_PlayerGuilt", "LS_Killer" },
	Next = "Chat",
	Player = { "I killed a man who was begging. I was angry. That's all.", "Someone begged, and I didn't stop." },
	Replies = {
		{ Text = "*goes pale* ...Thank you for being honest. I think.", When = { Nature = { "Coward" } } },
		{ Text = "Oh... I'm glad you told me. I think.", When = { Nature = { "Timid" } } },
		{ Text = "Then pray for him. And be gentler. It's all any of us can do.", When = { Nature = { "Meek" } } },
		{ Text = "I... won't tell anyone that. Not even {Woman}.", When = { Nature = { "Gossip" } } },
		{ Text = "Live with it. Do better.", When = { Nature = { "Stoic" } } },
		{ Text = "That is a stain, {Sir}. But you named it. Most never do.", When = { Nature = { "Proud" } } },
		{ Text = "Then never let it happen again. That's your penance.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_MinePromise = {
	Label = "I broke a promise",
	Bond = 4,
	Sets = { "LS_PlayerGuilt", "LS_BrokePromise" },
	Next = "Chat",
	Player = { "I promised someone I'd come back. I didn't.", "I broke a promise to someone who trusted me." },
	Replies = {
		"Then keep the next one. That's how it's paid back.",
		"Is it too late to go back? It usually isn't.",
		{ Text = "To your mother? Then go to her, {Sir}. Promises can still be kept late.", When = { Flag = "LS_MotherLives" } },
		{ Text = "A broken promise follows you. Mend it, {Sir}.", When = { Nature = { "Proud", "Stoic" } } },
	},
}

Options.LS_RegretHard = {
	Label = "Some can't be fixed",
	Bond = 1,
	Next = "Chat",
	Player = { "Some things can't be fixed. You live with them.", "There's no making up for some things." },
	Replies = {
		"...I suppose you're right. Cold comfort, though.",
		"Hm. Honest, at least.",
		{ Text = "Yes.", When = { Nature = { "Stoic" } } },
		{ Text = "Oh... I'd hoped you'd say something else.", When = { Nature = { "Timid", "Meek" } } },
	},
}

-- Chapter 2 (Acquaintance): fears, from WorriesFollow

Options.LS_Fear = {
	Label = "What do you fear?",
	Show = { Standing = Known, Attitude = Calm },
	Once = "LS_Fear",
	Bond = 2,
	Next = "LS_FearAsk",
	Player = { "What frightens you most, truly?", "What are you most afraid of?" },
	Replies = {
		{ Text = "The dark. Things move in it. The kappa in the pond, the fox women on the road...", When = { Nature = { "Coward" } }, More = { "You'll laugh. Do swordsmen fear anything at all?" } },
		{ Text = "Being alone when I'm old. A house with no voices in it.", When = { Nature = { "Timid" } }, More = { "Do you... fear anything, {Sir}?" } },
		{ Text = "Becoming a burden. Lying sick while others have to feed me.", When = { Nature = { "Meek" } }, More = { "Forgive me. What do you fear, {Sir}?" } },
		{ Text = "Being forgotten! Imagine no one ever saying your name again.", When = { Nature = { "Gossip" } }, More = { "So, what scares the great swordsman?" } },
		{ Text = "Fire.", When = { Nature = { "Stoic" } }, More = { "You?" } },
		{ Text = "Dying in debt to {Lender}. Shame outlives the body.", When = { Nature = { "Proud" } }, More = { "And you? Or are you above fear?" } },
		{ Text = "Losing my hands. A {N.Job} without hands is a ghost with a mouth.", When = { Nature = { "Brave" } }, More = { "What about you, {Sir}?" } },
		{ Text = "The river at snowmelt. It took my uncle, and it's patient.", When = { Job = { "fisherman", "ferryman" } }, More = { "And you, {Sir}? What do you fear?" } },
		{ Text = "That I'll freeze when it matters. That someone dies because I stood still.", When = { Job = { "guard" } }, More = { "Don't repeat that. What about you, {Sir}?" } },
		{ Text = "Don't ask that at night, {Sir}. ...The thing that walks the cedar grove after dark.", When = { Nature = AnyNature, Time = { "Night" } }, More = { "There. I said it. And you? What do you fear?" } },
	},
}

Nodes.LS_FearAsk = { "LS_FearAlone", "LS_FearSelf", "LS_FearNothing", "LS_Thanks" }

Options.LS_FearAlone = {
	Label = "Dying alone on a road",
	Bond = 4,
	Sets = { "LS_FearAlone" },
	Next = "LS_FearPromise",
	Player = { "Dying alone on a road somewhere. No one knowing.", "That no one would know where I fell." },
	Replies = {
		{ Text = "Then don't. Come back here, if it's near. Someone would know.", More = { "Promise me that much?" } },
		{ Text = "Don't say it! ...Then come back here, if it ever comes to that.", When = { Nature = { "Coward", "Timid" } }, More = { "Will you promise?" } },
		{ Text = "That's no death for a warrior. If it comes near, come here. We'll bury you properly.", When = { Nature = { "Proud", "Stoic" } }, More = { "Do you swear it?" } },
		{ Text = "Then come back here. I'll dig the grave myself and drink at it every Bon.", When = { Nature = { "Brave", "Gossip" } }, More = { "Deal?" } },
	},
}

Nodes.LS_FearPromise = { "LS_PromiseYes", "LS_PromiseNo" }

Options.LS_PromiseYes = {
	Label = "I promise",
	Bond = 5,
	Sets = { "LS_PromisedReturn" },
	Next = "Chat",
	Player = { "I promise. I'll come back.", "All right. You'll know where I am." },
	Replies = {
		"Good. I'll hold you to it, {Sir}.",
		"Then that's settled. Don't make me wait too long.",
		{ Text = "Th-thank you. I'll remember it.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "*nods* Good.", When = { Nature = { "Stoic" } } },
		{ Text = "I'll tell everyone you promised, so you can't wriggle out!", When = { Nature = { "Gossip" } } },
	},
}

Options.LS_PromiseNo = {
	Label = "I can't promise",
	Bond = 1,
	Next = "Chat",
	Player = { "I can't promise that. I'm sorry.", "I don't make promises I might break." },
	Replies = {
		"Hm. Honest. I'll take honest.",
		"Then I'll just hope, {Sir}.",
		{ Text = "A pity. But I respect a careful word.", When = { Nature = { "Proud" } } },
	},
}

Options.LS_FearSelf = {
	Label = "Becoming what I fight",
	Bond = 4,
	Sets = { "LS_FearSelf" },
	Next = "Chat",
	Player = { "Becoming like the bandits I hunt.", "That one day I'll enjoy the killing." },
	Replies = {
		"If you fear it, you're not there yet, {Sir}.",
		{ Text = "You told me about the one who didn't live. You still feel it. That's how I know you won't.", When = { Flag = "LS_Killer" } },
		{ Text = "*shivers* ...But you're afraid of it. That means you won't.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Watch your hands. Not your sword.", When = { Nature = { "Stoic" } } },
		{ Text = "Then keep a code. And keep it when it hurts.", When = { Nature = { "Proud" } } },
		{ Text = "Then I'll tell you if you start. That's what friends are for.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_FearNothing = {
	Label = "Nothing",
	Next = "Chat",
	Player = { "Nothing. Fear's a luxury.", "I don't fear anything." },
	Replies = {
		{ Text = "Nothing? That's the most frightening thing you've said.", When = { Nature = { "Coward" } } },
		{ Text = "R-really? Nothing at all?", When = { Nature = { "Timid" } } },
		{ Text = "You must be very strong, {Sir}.", When = { Nature = { "Meek" } } },
		{ Text = "Everyone says that until a centipede's in their sandal.", When = { Nature = { "Gossip" } } },
		{ Text = "Mm.", When = { Nature = { "Stoic" } } },
		{ Text = "Hm. Liar. But a proud one.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Me neither. We're both liars.", When = { Nature = { "Brave" } } },
	},
}

-- Chapter 2 (Acquaintance): parents, from FamilyFollow

Options.LS_Parents = {
	Label = "Your parents?",
	Show = { Standing = Known, Attitude = Calm },
	Once = "LS_Parents",
	Bond = 2,
	Next = "LS_ParentsAsk",
	Player = { "What were your parents like, when you were small?", "Tell me about {N.Father} and {N.Mother}." },
	Replies = {
		{ Text = "{N.Father} was afraid of thunder. So am I. {N.Mother} sang over it so we couldn't hear.", When = { Nature = { "Coward" } }, More = { "I still hum when it storms. And your parents, {Sir}?" } },
		{ Text = "{N.Mother} talked enough for all of us. {N.Father} only smiled. I'm my father's child.", When = { Nature = { "Timid" } }, More = { "What... what were yours like?" } },
		{ Text = "They worked till their hands bled so I could eat. I've never repaid a grain of it.", When = { Nature = { "Meek" } }, More = { "And yours, {Sir}?" } },
		{ Text = "{N.Mother} knew everything about everyone. Where do you think I got it?", When = { Nature = { "Gossip" } }, More = { "{N.Father} pretended not to listen. Now yours! Strict? Rich? Scandalous?" } },
		{ Text = "{N.Father}: hard hands. {N.Mother}: harder heart. Good people.", When = { Nature = { "Stoic" } }, More = { "Yours?" } },
		{ Text = "{N.Mother} could reckon a tax ledger faster than the magistrate's clerk.", When = { Nature = { "Proud" } }, More = { "And {N.Father} bowed to no one but the headman. And yours, {Sir}?" } },
		{ Text = "{N.Father} fought off a bear with a hoe once. Every New Year, the bear got bigger.", When = { Nature = { "Brave" } }, More = { "What were your parents like, {Sir}?" } },
	},
}

Nodes.LS_ParentsAsk = { "LS_ParStrict", "LS_ParNever", "LS_ParMother", "LS_Thanks" }

Options.LS_ParStrict = {
	Label = "My father was hard",
	Bond = 2,
	Next = "Chat",
	Player = { "My father was hard. Never a kind word.", "Strict. I learned more from his silences than his words." },
	Replies = {
		"Hard fathers make strong children. And tired ones.",
		"Did he ever say he was proud? ...Mine never did either.",
		{ Text = "The one who taught you the sword at dawn? It shows, {Sir}. In a good way.", When = { Flag = "LS_SwordFather" } },
	},
}

Options.LS_ParNever = {
	Label = "Never knew them",
	Bond = 4,
	Sets = { "LS_Orphan" },
	Next = "LS_ParOrphan",
	Player = { "I never knew them.", "I don't remember their faces." },
	Replies = {
		{ Text = "Never? Oh, {Sir}.", More = { "Then who raised you?" } },
		{ Text = "But you said you lost your family in the fire...", When = { Flag = "LS_SharedLoss" }, More = { "Ah. Perhaps they weren't your blood. Who raised you, then?" } },
		{ Text = "Not even a name? That's a story with a hole in it.", When = { Nature = { "Gossip" } }, More = { "Who raised you, then?" } },
		{ Text = "Hm.", When = { Nature = { "Stoic" } }, More = { "Who raised you?" } },
	},
}

Nodes.LS_ParOrphan = { "LS_RaisedTemple", "LS_RaisedRonin", "LS_RaisedRoad" }

Options.LS_RaisedTemple = {
	Label = "A temple",
	Bond = 2,
	Next = "Chat",
	Player = { "A temple took me in. Rice gruel and sutras.", "Monks. Cold floors, warm hearts." },
	Replies = {
		"Then you've had more prayers said over you than most lords.",
		{ Text = "The same monk who taught you the sword? Then he was your father, {Sir}.", When = { Flag = "LS_SwordTemple" } },
		{ Text = "So that's why you're so polite! Mostly.", When = { Nature = { "Gossip" } } },
	},
}

Options.LS_RaisedRonin = {
	Label = "An old ronin",
	Bond = 2,
	Next = "Chat",
	Player = { "An old ronin found me. He taught me everything.", "A masterless swordsman. He drank, but he fed me." },
	Replies = {
		"A ronin raising a child. There's a kabuki play in that.",
		"Is he still alive? You should visit him.",
		{ Text = "Masterless. Hm. But he did right by you.", When = { Nature = { "Proud" } } },
		{ Text = "A ronin? Aren't they... dangerous?", When = { Nature = { "Coward", "Timid" } } },
	},
}

Options.LS_RaisedRoad = {
	Label = "No one",
	Bond = 3,
	Next = "Chat",
	Player = { "No one. I raised myself.", "Whoever had scraps to spare." },
	Replies = {
		"Then you did well with what you had, {Sir}.",
		"No wonder you walk alone.",
		{ Text = "Then let us feed you a little, at least.", When = { Nature = { "Meek" } } },
		{ Text = "Then you're tougher than any of us.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_ParMother = {
	Label = "Only my mother",
	Bond = 3,
	Sets = { "LS_RaisedByMother" },
	Next = "Chat",
	Player = { "My mother raised me alone. She was everything.", "Just my mother. She worked herself thin for me." },
	Replies = {
		"Then you owe her a fine old age. Don't forget it.",
		"A mother alone... that's the strongest kind of person there is.",
		{ Text = "And she's the one who lived through the fire. Go see her, {Sir}. Soon.", When = { Flag = "LS_MotherLives" } },
		{ Text = "A woman raising a child alone. Bless her. I know what that costs.", When = { Gender = Female, Nature = AnyNature } },
	},
}

-- Chapter 2 (Acquaintance): first love, from FamilyFollow once its parents were told

Options.LS_Love = {
	Label = "Ever been in love?",
	Show = { Standing = Known, Attitude = Calm, Told = "LS_Parents" },
	Once = "LS_Love",
	Bond = 2,
	Next = "LS_LoveAsk",
	Player = { "Have you ever been in love?", "Who stole your heart, then?" },
	Replies = {
		{ Text = "At planting I sank to my knees in mud, and {N.Spouse} laughed until I pulled the fool in too.", When = { Role = Villager, Gender = Female, Nature = AnyNature }, More = { "Two mud dolls in a paddy, laughing. That was all. That was everything. And you?" } },
		{ Text = "{N.Spouse} sold me a pear at the autumn fair and cheated me on the change.", When = { Role = Villager, Gender = Male, Nature = AnyNature }, More = { "I went back every day to be cheated again. And you, {Sir}? Anyone?" } },
		{ Text = "{N.Spouse} chased a wild dog off me when we were twelve. I've been in love ever since.", When = { Nature = { "Coward" } }, More = { "Don't tell anyone that. And you, {Sir}?" } },
		{ Text = "*covers face* {N.Spouse}... I wrote a poem once. Never gave it. It's still in my sleeve box.", When = { Nature = { "Timid" } }, More = { "Wh-what about you? Is there someone?" } },
		{ Text = "{N.Spouse} shared an umbrella with me in the rain once. I didn't deserve the half I got.", When = { Nature = { "Meek" } }, More = { "And you, {Sir}? Is someone waiting for you?" } },
		{ Text = "Oh, a hundred times! But truly? {N.Spouse}. The whole village knew before I did.", When = { Nature = { "Gossip" } }, More = { "Now YOU. There's someone, isn't there? I can smell it." } },
		{ Text = "{N.Spouse}. One look across the well. That was enough.", When = { Nature = { "Stoic" } }, More = { "You?" } },
		{ Text = "{N.Spouse}'s family said I wasn't good enough. I made them eat those words, one by one.", When = { Nature = { "Proud" } }, More = { "And you? Anyone worthy of you?" } },
		{ Text = "I walked into {N.Spouse}'s family house and asked outright. The father threw a sandal at me.", When = { Nature = { "Brave" } }, More = { "Caught it, too. And you, {Sir}? Anyone?" } },
		{ Text = "{N.Spouse} brought tea to the guard post one winter. I pretended to be cold long after spring.", When = { Role = Guard, Nature = AnyNature }, More = { "And you, {Sir}?" } },
	},
}

Nodes.LS_LoveAsk = { "LS_LoveFar", "LS_LoveLost", "LS_LoveTease", "LS_LoveNone" }

Options.LS_LoveFar = {
	Label = "Someone, far away",
	Bond = 3,
	Sets = { "LS_HasLove" },
	Next = "LS_LoveWhy",
	Player = { "There's someone. Far from here.", "Someone, in another province. Waiting, I hope." },
	Replies = {
		{ Text = "Far away? Then why on earth are you here, {Sir}?" },
		{ Text = "I knew it! I KNEW it!", When = { Nature = { "Gossip" } }, More = { "Then what are you doing here? Why aren't you with them?" } },
		{ Text = "Oh... that's lovely, {Sir}.", When = { Nature = { "Timid", "Meek" } }, More = { "But... why are you so far from them?" } },
		{ Text = "Then go to them! What are you waiting for?", When = { Nature = { "Brave" } }, More = { "Well? What's keeping you?" } },
	},
}

Nodes.LS_LoveWhy = { "LS_WhyVow", "LS_WhyUnworthy", "LS_WhyGo" }

Options.LS_WhyVow = {
	Label = "A vow comes first",
	Bond = 2,
	Sets = { "LS_LoveVow" },
	Next = "Chat",
	Player = { "I swore a vow first. When it's done, I'll go.", "There's something I must finish first." },
	Replies = {
		"Then finish it fast, {Sir}. Love doesn't keep forever.",
		{ Text = "Duty before the heart. Painful. Correct.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "A vow! Oh, this is better than kabuki.", When = { Nature = { "Gossip" } } },
		{ Text = "I hope they wait for you. I think they will.", When = { Nature = { "Timid", "Meek" } } },
	},
}

Options.LS_WhyUnworthy = {
	Label = "Not good enough yet",
	Bond = 3,
	Next = "Chat",
	Player = { "I'm not good enough for them. Not yet.", "I've nothing to offer yet." },
	Replies = {
		"Ha. Every fool in love says that.",
		"Let them decide what you're worth, {Sir}.",
		{ Text = "...I know that feeling. Too well.", When = { Nature = { "Meek" } } },
		{ Text = "Rubbish. Go and ask. The worst they'll do is throw a sandal.", When = { Nature = { "Brave" } } },
		{ Text = "Go anyway.", When = { Nature = { "Stoic" } } },
	},
}

Options.LS_WhyGo = {
	Label = "You're right. Soon.",
	Bond = 3,
	Sets = { "LS_GoingToLove" },
	Next = "Chat",
	Player = { "You're right. After this season, I'll go.", "Maybe it's time I went back." },
	Replies = {
		"Good! But come back and tell me how it went.",
		"Then I wish you luck, and a good road.",
		{ Text = "And you'll tell me everything after. Everything.", When = { Nature = { "Gossip" } } },
		{ Text = "Be careful on the road, {Sir}. Love's no good to a corpse.", When = { Nature = { "Coward" } } },
	},
}

Options.LS_LoveLost = {
	Label = "I lost them",
	Bond = 4,
	Sets = { "LS_LoveLost" },
	Next = "Chat",
	Player = { "There was. I lost them.", "Once. Not anymore." },
	Replies = {
		"I'm sorry, {Sir}. Truly.",
		"Then I won't ask more. But I'm sorry.",
		{ Text = "In the fire too? ...Oh, {Sir}. You've lost so much.", When = { Flag = "LS_SharedLoss" } },
		{ Text = "*bows head*", When = { Nature = { "Stoic" } } },
		{ Text = "Then live loud enough for both of you.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_LoveTease = {
	Label = "Are you offering?",
	Trust = 1,
	Next = "Chat",
	Player = { "Why? Are you offering?", "Asking for yourself, are you?" },
	Replies = {
		{ Text = "Wh-what? No! I mean... no! I'm going to go stand over there now.", When = { Nature = { "Coward" } } },
		{ Text = "*turns bright red and says nothing at all*", When = { Nature = { "Timid" } } },
		{ Text = "Oh, {Sir}, don't tease a plain thing like me.", When = { Nature = { "Meek" } } },
		{ Text = "Ha! Bold! Wait till {Woman} hears you said that.", When = { Nature = { "Gossip" } } },
		{ Text = "*stares* ...No.", When = { Nature = { "Stoic" } } },
		{ Text = "Mind your tongue, {Sir}. I'm not some teahouse flirt.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Buy me sake first and we'll see.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_LoveNone = {
	Label = "No one",
	Next = "Chat",
	Player = { "No one. Swords are jealous.", "No. It's easier this way." },
	Replies = {
		"Easier, maybe. Not better.",
		"Swords don't keep you warm in winter, {Sir}.",
		{ Text = "No one? Then I'll find you someone. I'm very good at it.", When = { Nature = { "Gossip" } } },
		{ Text = "Hm.", When = { Nature = { "Stoic" } } },
	},
}

-- Chapter 3 (Friend): a meal at its home, asked for or offered when the player walks up

Options.LS_Meal = {
	Label = "Eat with you sometime?",
	Show = { Standing = Close, Attitude = Calm, Flag = "LS_Ch2Done", NoFlag = "LS_MealOffered" },
	Sets = { "LS_MealOffered" },
	Next = "LS_MealStart",
	Player = { "Would you let me share a meal with you some evening?", "I'd like to eat at your table one night." },
	Replies = {
		"Some evening? Tonight! I'll wash extra rice.",
		"You'd eat at my poor table? Then come tonight, {Sir}.",
		{ Text = "M-my house? Tonight? I'd have to sweep... yes. Yes, come.", When = { Nature = { "Timid", "Coward" } } },
		{ Text = "My table is honored. Tonight, then.", When = { Nature = { "Proud" } } },
		{ Text = "Tonight. Bring your appetite.", When = { Nature = { "Stoic" } } },
	},
}

table.insert(Openers, {
	Id = "LS_InviteMeal",
	When = { Standing = Close, Attitude = Calm, Flag = "LS_Ch2Done", NoFlag = "LS_MealOffered", Time = { "Day", "Evening" } },
	Chance = 0.8,
	Node = "LS_MealStart",
	Lines = {
		{ Text = "{Sir}! Come eat with us tonight. No arguing, the rice is already washed.", Sets = { "LS_MealOffered" } },
		{ Text = "{Sir}! It's too cold to eat alone. Come to the house tonight, there's hot pot.", When = { Nature = AnyNature, Season = { "Winter" } }, Sets = { "LS_MealOffered" } },
		{ Text = "Oh! {Sir}! You're coming to supper tonight. I insist. I've so much to tell you.", When = { Nature = { "Gossip" } }, Sets = { "LS_MealOffered" } },
		{ Text = "Um... {Sir}? I made too much rice. If you'd like to eat with us tonight...", When = { Nature = { "Timid" } }, Sets = { "LS_MealOffered" } },
		{ Text = "{Sir}. You'll dine at my house tonight. A refusal would shame me.", When = { Nature = { "Proud" } }, Sets = { "LS_MealOffered" } },
		{ Text = "Supper. My house. Tonight.", When = { Nature = { "Stoic" } }, Sets = { "LS_MealOffered" } },
		{ Text = "{Sir}, would you eat with us tonight? With a sword in the house, I'd sleep better too.", When = { Nature = { "Coward" } }, Sets = { "LS_MealOffered" } },
		{ Text = "Forgive me, {Sir}, it's only plain food... but would you eat with us tonight?", When = { Nature = { "Meek" } }, Sets = { "LS_MealOffered" } },
		{ Text = "Ha! There you are. Supper at mine tonight, {Sir}. I won't take no.", When = { Nature = { "Brave" } }, Sets = { "LS_MealOffered" } },
	},
})

Nodes.LS_MealStart = { "LS_MealAccept", "LS_MealSake", "LS_MealDecline" }

Options.LS_MealAccept = {
	Label = "I'd be honored",
	Bond = 4,
	Sets = { "LS_AteTogether" },
	Next = "LS_MealTable",
	Player = { "I'd be honored.", "Gladly. I haven't had a home meal in months." },
	Replies = {
		{ Text = "*later, at a low table* Hot pot! Radish, tofu, a little fish. Eat before it cools, {Sir}.", When = { Nature = AnyNature, Season = { "Winter" } }, More = { "Well? Say something. It's rude to eat a cook's food in silence." } },
		{ Text = "*later, at a low table* Cold noodles from the well bucket, and pickled plums. Too hot for more.", When = { Nature = AnyNature, Season = { "Summer" } }, More = { "Well? How is it?" } },
		{ Text = "*later, at a low table* Chestnut rice and grilled sanma. The best of the year, {Sir}.", When = { Nature = AnyNature, Season = { "Autumn" } }, More = { "Go on, tell me what you think." } },
		{ Text = "*later, at a low table* Bamboo shoots, fresh from the hill. And miso soup, of course.", When = { Nature = AnyNature, Season = { "Spring" } }, More = { "Well? Speak up. How is it?" } },
	},
}

Options.LS_MealSake = {
	Label = "I'll bring sake",
	Spend = 20,
	Bond = 6,
	Sets = { "LS_AteTogether", "LS_BroughtSake" },
	Next = "LS_MealTable",
	Player = { "I'll bring the sake. Good sake, not the teahouse swill.", "Then the sake's on me." },
	Replies = {
		{ Text = "*later, at a low table* Real sake! You'll spoil us, {Sir}. Here, the first cup is yours.", More = { "Now eat. How is it?" } },
		{ Text = "*later, at a low table* A guest who brings sake. That's proper. My house thanks you.", When = { Nature = { "Proud" } }, More = { "Eat. Tell me how you find it." } },
		{ Text = "*later, at a low table* Sake! Oh, I'll be singing by the second cup. Fair warning.", When = { Nature = { "Gossip", "Brave" } }, More = { "Eat, eat! Well? How is it?" } },
		{ Text = "*later, at a low table* *pours for you first, without a word*", When = { Nature = { "Stoic" } }, More = { "...Food. How is it?" } },
	},
}

Options.LS_MealDecline = {
	Label = "Another night",
	Mood = -3,
	Next = "Chat",
	Player = { "Not tonight, I'm afraid. Another time.", "I can't tonight. Forgive me." },
	Replies = {
		"Another time, then. The rice will keep. Mostly.",
		{ Text = "Hm. As you like.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "Oh... of course. Another time.", When = { Nature = { "Timid", "Meek" } } },
	},
}

Nodes.LS_MealTable = { "LS_MealPraise", "LS_MealStory", "LS_MealHonest", "LS_MealQuiet" }

Options.LS_MealPraise = {
	Label = "It's wonderful",
	Bond = 3,
	Trust = 2,
	Next = "LS_MealAfter",
	Player = { "This is wonderful. Truly.", "I'd forgotten food could taste like this." },
	Replies = {
		{ Text = "Really? You're not just saying it? ...Good. Good!", When = { Nature = { "Coward" } }, More = { "It's dark out, {Sir}. Bandits. Stay the night? The floor's warm." } },
		{ Text = "*smiles into the bowl* ...I'm glad.", When = { Nature = { "Timid" } }, More = { "It's late. W-would you stay the night? There's a spare quilt." } },
		{ Text = "It's only plain food, {Sir}. You make it sound like a feast.", When = { Nature = { "Meek" } }, More = { "Please, stay the night. It's the least I can offer." } },
		{ Text = "Ha! I'll tell the whole village a swordsman praised my rice.", When = { Nature = { "Gossip" } }, More = { "Stay the night! I've a hundred more questions." } },
		{ Text = "*refills your bowl without a word*", When = { Nature = { "Stoic" } }, More = { "Stay. It's late." } },
		{ Text = "Of course it is. My family's recipe.", When = { Nature = { "Proud" } }, More = { "You'll stay the night. I won't hear otherwise." } },
		{ Text = "Ha! Eat, eat, there's more.", When = { Nature = { "Brave" } }, More = { "Stay the night, {Sir}. The road will be there tomorrow." } },
	},
}

Options.LS_MealStory = {
	Label = "Tell a road story",
	Bond = 3,
	Mood = 6,
	Next = "LS_MealAfter",
	Player = { "Let me tell you about the fox wedding I saw in the rain.", "Have I told you about the ghost at the mountain pass?" },
	Replies = {
		{ Text = "*laughs until the lamp gutters*", More = { "It's late, {Sir}. Stay the night?" } },
		{ Text = "*grips the bowl* And then?! ...No, don't. Yes, do. Oh, kami.", When = { Nature = { "Coward", "Timid" } }, More = { "You can't leave after a story like that. Stay the night? Please?" } },
		{ Text = "Oh! More! I'm telling everyone this one.", When = { Nature = { "Gossip" } }, More = { "Stay the night, then you can tell me the rest." } },
		{ Text = "*listens, eyes bright*", When = { Nature = { "Stoic" } }, More = { "...Stay. It's late." } },
	},
}

Options.LS_MealHonest = {
	Label = "It's a bit salty",
	Mood = -4,
	Bond = 1,
	Next = "Chat",
	Player = { "It's good. A little salty, maybe.", "Honestly? You've a heavy hand with the salt." },
	Replies = {
		{ Text = "Oh no. Oh no. I'm so sorry, {Sir}.", When = { Nature = { "Coward" } } },
		{ Text = "*looks at the bowl, mortified*", When = { Nature = { "Timid" } } },
		{ Text = "Forgive me, {Sir}. I'll do better next time.", When = { Nature = { "Meek" } } },
		{ Text = "Salty! That's {Neighbor}'s miso, not mine. I'll tell {Neighbor.Him} so.", When = { Nature = { "Gossip" } } },
		{ Text = "Hm. Noted.", When = { Nature = { "Stoic" } } },
		{ Text = "Salty?! ...*tastes* ...Hm. Perhaps. Tell no one.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Honest to the last. More water, then!", When = { Nature = { "Brave" } } },
	},
}

Options.LS_MealQuiet = {
	Label = "Eat in silence",
	Bond = 2,
	Next = "Chat",
	Player = { "*eat in comfortable silence*" },
	Replies = {
		"*the lamp hisses, the rice steams, and nobody needs to speak*",
		{ Text = "*lasts a whole minute* ...So! Anyway!", When = { Nature = { "Gossip" } } },
		{ Text = "*nods. This is the best kind of meal.*", When = { Nature = { "Stoic" } } },
	},
}

Nodes.LS_MealAfter = { "LS_MealStay", "LS_MealGo" }

Options.LS_MealStay = {
	Label = "Stay the night",
	Bond = 6,
	Sets = { "LS_StayedNight" },
	Give = { Item = "Rice", Count = 2 },
	Next = "Chat",
	Player = { "I'll stay. Thank you.", "A roof and a quilt? I won't say no." },
	Replies = {
		"*at dawn* Rice balls for the road, {Sir}. Don't argue. Come back soon.",
		{ Text = "*at dawn* You slept under my roof. Take this rice; no guest of mine leaves hungry.", When = { Nature = { "Proud" } } },
		{ Text = "*at dawn* I slept so well with a sword in the house! Here, rice for the road.", When = { Nature = { "Coward" } } },
		{ Text = "*at dawn* You snore, {Sir}. I'll tell no one. Here, take rice for the road.", When = { Nature = { "Gossip" } } },
		{ Text = "*at dawn* I... I made rice balls. For you. For the road.", When = { Nature = { "Timid" } } },
	},
}

Options.LS_MealGo = {
	Label = "I should go",
	Bond = 2,
	Next = "Chat",
	Player = { "I should go. Thank you for this.", "The road's calling. But this was good." },
	Replies = {
		"Then go carefully. And come back hungry.",
		"The door's open, {Sir}. Always.",
		{ Text = "Oh... all right. Thank you for coming.", When = { Nature = { "Timid" } } },
	},
}

-- Chapter 3 (Friend): the Obon graves, offered when the player walks up in summer

table.insert(Openers, {
	Id = "LS_ObonVisit",
	When = { Standing = Close, Attitude = Calm, Flag = "LS_Ch2Done", Season = { "Summer" } },
	Chance = 0.7,
	Node = "LS_ObonStart",
	Lines = {
		{ Text = "The spirits come home for Obon, {Sir}. But the cemetery at dusk...", When = { Nature = { "Coward" } }, More = { "Would you walk with me to my family's graves? Please?" } },
		{ Text = "Um... tomorrow is the grave visit. For Obon.", When = { Nature = { "Timid" } }, More = { "W-would you come with me? You don't have to." } },
		{ Text = "Forgive me for asking, {Sir}. I sweep my family's graves tomorrow.", When = { Nature = { "Meek" } }, More = { "If you're not busy... I'd be grateful for the company." } },
		{ Text = "Obon! Everyone's at the graves, gossiping over the incense. Come with me, {Sir}!", When = { Nature = { "Gossip" } }, More = { "And I'd like you to meet my grandparents. Well. Their stones." } },
		{ Text = "Obon. I visit the graves at dusk.", When = { Nature = { "Stoic" } }, More = { "Come." } },
		{ Text = "My family's graves are the oldest in the temple yard. I tend them at Obon.", When = { Nature = { "Proud" } }, More = { "It would honor them if you came, {Sir}." } },
		{ Text = "Obon's here. I'm off to the graves with a jug for my grandfather. He'd want company.", When = { Nature = { "Brave" } }, More = { "Come along, {Sir}?" } },
	},
})

Nodes.LS_ObonStart = { "LS_ObonGo", "LS_ObonIncense", "LS_ObonNo" }

Options.LS_ObonGo = {
	Label = "I'll come",
	Bond = 5,
	Sets = { "LS_ObonTogether" },
	Next = "LS_ObonLantern",
	Player = { "Of course I'll come.", "I'd be honored to." },
	Replies = {
		{ Text = "*at the temple yard* My grandparents. And {Someone}, who taught me everything I know.", More = { "*pours water over the stone* ...Is there anyone you'd light a lantern for, {Sir}?" } },
		{ Text = "*at the temple yard* My old captain lies here. He'd have liked you.", When = { Role = Guard, Nature = AnyNature }, More = { "Is there anyone you'd want to light a lantern for, {Sir}?" } },
	},
}

Options.LS_ObonIncense = {
	Label = "I'll bring incense",
	Spend = 10,
	Bond = 7,
	Sets = { "LS_ObonTogether" },
	Next = "LS_ObonLantern",
	Player = { "I'll bring incense. Good incense.", "Let me buy the incense and the flowers." },
	Replies = {
		{ Text = "*at the temple yard* Incense for people you never met... {Sir}.", More = { "*the smoke curls up* Is there anyone you'd light a lantern for, too?" } },
		{ Text = "*at the temple yard* Incense for my ancestors, from a guest. They are honored. So am I.", When = { Nature = { "Proud" } }, More = { "Is there anyone you would light a lantern for?" } },
	},
}

Options.LS_ObonNo = {
	Label = "I'd only intrude",
	Mood = -2,
	Next = "Chat",
	Player = { "It's your family's day. I'd only intrude.", "I can't tomorrow. Forgive me." },
	Replies = {
		"I understand. ...Another year, maybe.",
		"Hm. As you like, {Sir}.",
		{ Text = "Of course. Forgive me for asking.", When = { Nature = { "Meek", "Timid" } } },
	},
}

Nodes.LS_ObonLantern = { "LS_LanternFamily", "LS_LanternFallen", "LS_LanternNone" }

Options.LS_LanternFamily = {
	Label = "For my family",
	Bond = 6,
	Next = "Chat",
	Player = { "For my family. They'd like a lantern on the river.", "For my people. It's been too long." },
	Replies = {
		"*sets two lanterns on the river, side by side* ...There. Now they're not alone.",
		{ Text = "*writes names on a lantern* For the family the fire took. They'll find their way, {Sir}.", When = { Flag = "LS_SharedLoss" } },
		{ Text = "And when you see your mother, tell her we lit one here. She'll like that.", When = { Flag = "LS_MotherLives" } },
		{ Text = "For parents whose faces you never saw. They'll know you, {Sir}, even if you don't know them.", When = { Flag = "LS_Orphan" } },
	},
}

Options.LS_LanternFallen = {
	Label = "For those I've killed",
	Bond = 5,
	Sets = { "LS_ObonEnemies" },
	Next = "Chat",
	Player = { "For the ones I've killed. Someone should.", "For my enemies. They had families too." },
	Replies = {
		{ Text = "*shivers, but lights it anyway* ...May they not follow you home.", When = { Nature = { "Coward" } } },
		{ Text = "*lights it with shaking hands*", When = { Nature = { "Timid" } } },
		{ Text = "That's the kindest thing I've ever heard a swordsman say.", When = { Nature = { "Meek" } } },
		{ Text = "*lights it, quiet for once*", When = { Nature = { "Gossip" } } },
		{ Text = "*lights it. Bows deeply.*", When = { Nature = { "Stoic" } } },
		{ Text = "To honor your enemies. That is the old way. The right way.", When = { Nature = { "Proud" } } },
		{ Text = "*sets it on the water* May they rest. And may you, someday.", When = { Nature = { "Brave" } } },
		{ Text = "The one from your first duel too? ...Good. *lights it*", When = { Flag = "LS_Killer" } },
	},
}

Options.LS_LanternNone = {
	Label = "No one",
	Bond = 2,
	Next = "Chat",
	Player = { "No one. I'll just watch.", "I'd rather help light yours." },
	Replies = {
		"*lights one more anyway* For whoever you're not saying, {Sir}.",
		"Then share mine. There's room for one more name.",
	},
}

-- Chapter 3 (Friend): the harvest moon, offered on a clear autumn evening

table.insert(Openers, {
	Id = "LS_MoonView",
	When = { Standing = Close, Attitude = Calm, Flag = "LS_Ch2Done", Season = { "Autumn" }, Time = { "Evening", "Night" }, Weather = { "Clear" } },
	Chance = 0.8,
	Node = "LS_MoonStart",
	Lines = {
		{ Text = "The moon's so bright the shadows can't hide anything. I like nights like this.", When = { Nature = { "Coward" } }, More = { "Sit with me a while, {Sir}?" } },
		{ Text = "{Sir}... the moon... um. Would you watch it with me? Just for a little?", When = { Nature = { "Timid" } } },
		{ Text = "Forgive me, {Sir}. Would you sit with me? The moon is beautiful tonight.", When = { Nature = { "Meek" } } },
		{ Text = "Have you seen the moon?! Everyone's out with dumplings. Come sit with me, {Sir}!", When = { Nature = { "Gossip" } } },
		{ Text = "Moon.", When = { Nature = { "Stoic" } }, More = { "Sit." } },
		{ Text = "A proper moon-viewing night. Join me, {Sir}. I have the best spot by the paddies.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! A moon like a rice cake. Sit with me, {Sir}, the work can wait.", When = { Nature = { "Brave" } } },
	},
})

Nodes.LS_MoonStart = { "LS_MoonSit", "LS_MoonDango", "LS_MoonNo" }

Options.LS_MoonSit = {
	Label = "Sit a while",
	Bond = 3,
	Next = "LS_MoonThink",
	Player = { "*sit down on the bank*", "I'd like that." },
	Replies = {
		{ Text = "They say a rabbit pounds mochi up there. As a child, I'd wave at it.", More = { "Do you ever wonder who else is looking at it, right now?" } },
		{ Text = "*quiet for a long while*", When = { Nature = { "Stoic" } }, More = { "...Who else looks at it now, you think?" } },
		{ Text = "My grandmother said the moon remembers every face that looks up at it.", When = { Nature = { "Gossip", "Timid" } }, More = { "I wonder who else it's seeing tonight. Do you?" } },
	},
}

Options.LS_MoonDango = {
	Label = "I brought dango",
	Spend = 8,
	Bond = 5,
	Mood = 6,
	Next = "LS_MoonThink",
	Player = { "I bought moon dumplings. Here, take some.", "Dango for the moon, and for us." },
	Replies = {
		{ Text = "Moon dumplings! You know the old ways, {Sir}.", More = { "*chewing* Do you ever wonder who else is watching this moon tonight?" } },
		{ Text = "Dango! Now this is a proper moon-viewing!", When = { Nature = { "Gossip", "Brave" } }, More = { "Who else do you think is watching it right now?" } },
	},
}

Options.LS_MoonNo = {
	Label = "Not tonight",
	Mood = -2,
	Next = "Chat",
	Player = { "Not tonight. Enjoy it for me.", "Another night, perhaps." },
	Replies = { "Another moon, then. There's always another.", "Hm. Your loss, {Sir}." },
}

Nodes.LS_MoonThink = { "LS_MoonSomeone", "LS_MoonYou", "LS_MoonPoem", "LS_MoonQuiet" }

Options.LS_MoonSomeone = {
	Label = "Someone I left",
	Bond = 3,
	Next = "Chat",
	Player = { "Someone I left behind. I hope so, anyway.", "There's someone I hope is looking." },
	Replies = {
		"Then it's a bridge, {Sir}. You on this end, them on that one.",
		{ Text = "The one waiting for you? Then they're looking too. I'm sure of it.", When = { Flag = "LS_HasLove" } },
		{ Text = "Your mother, perhaps. Mothers always look at the moon and count their children.", When = { Flag = "LS_MotherLives" } },
		{ Text = "The one you lost? ...Then they're watching from closer than the moon, {Sir}.", When = { Flag = "LS_LoveLost" } },
	},
}

Options.LS_MoonYou = {
	Label = "Only you, tonight",
	Bond = 4,
	Trust = 2,
	Next = "Chat",
	Player = { "Tonight I'm only thinking of who's beside me.", "Tonight it's just us and the moon." },
	Replies = {
		{ Text = "*laughs nervously* You'll make the moon jealous, {Sir}.", When = { Nature = { "Coward" } } },
		{ Text = "*very quietly* ...I'm glad it's you.", When = { Nature = { "Timid" } } },
		{ Text = "That's too kind, {Sir}. But... thank you.", When = { Nature = { "Meek" } } },
		{ Text = "Oh, if anyone heard you! ...I won't tell. This one's mine.", When = { Nature = { "Gossip" } } },
		{ Text = "*a small smile*", When = { Nature = { "Stoic" } } },
		{ Text = "Hm. Good company is rarer than a full moon.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! Good. Then let's drink to that.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_MoonPoem = {
	Label = "Recite a poem",
	Bond = 5,
	Next = "Chat",
	Player = {
		"\"Harvest moon / walking the silver paddies / no one is poor tonight.\"",
		"\"Over the dark hills / one lantern, lit for us all / the road home is bright.\"",
	},
	Replies = {
		{ Text = "That's beautiful. Now I'm not scared of the dark at all.", When = { Nature = { "Coward" } } },
		{ Text = "*whispers it back, softly, to keep it*", When = { Nature = { "Timid" } } },
		{ Text = "I wish I had words like that, {Sir}.", When = { Nature = { "Meek" } } },
		{ Text = "Did you just make that up?! I'm telling everyone!", When = { Nature = { "Gossip" } } },
		{ Text = "*closes eyes* ...Again.", When = { Nature = { "Stoic" } } },
		{ Text = "...You surprise me, {Sir}. That was well made.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! A swordsman and a poet. Leave some talent for the rest of us.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_MoonQuiet = {
	Label = "Say nothing",
	Bond = 3,
	Next = "Chat",
	Player = { "*say nothing, and watch the moon*" },
	Replies = {
		"*the frogs sing in the paddies; neither of you speaks for a long while*",
		{ Text = "*after a long time* ...Good. The best way to watch it.", When = { Nature = { "Stoic" } } },
		{ Text = "*manages almost a whole moment* ...Beautiful, isn't it? Sorry. Shh.", When = { Nature = { "Gossip" } } },
	},
}

-- Chapter 3 (Friend): a confession

Options.LS_Confess = {
	Label = "You seem far away",
	Show = { Standing = Close, Attitude = Calm, Flag = "LS_Ch2Done" },
	Once = "LS_Confess",
	Bond = 3,
	Next = "LS_ConfessAsk",
	Player = { "You've been somewhere else all day. What is it?", "Something's sitting on your heart. Tell me." },
	Replies = {
		{ Text = "I left the gate open the night the horses got out. {Someone} was beaten for it.", When = { Nature = { "Coward" } }, More = { "I said nothing. I still say nothing. ...What must you think of me now?" } },
		{ Text = "I've been saving coin. In secret. To leave. I haven't told anyone, not even {N.Mother}.", When = { Nature = { "Timid" } }, More = { "Is that... terrible of me?" } },
		{ Text = "I'm so tired, {Sir}. Of always being the one who says yes. Some days I want to scream.", When = { Nature = { "Meek" } }, More = { "Does that make me ungrateful?" } },
		{ Text = "Half the rumors in this village, I started. The other half I improved.", When = { Nature = { "Gossip" } }, More = { "Some of them hurt people. ...Do you think less of me now?" } },
		{ Text = "I can't read. Never could. I hold the notices and nod.", When = { Nature = { "Stoic" } }, More = { "...Well?" } },
		{ Text = "Our land is pledged to {Lender}. All of it. Our proud house is made of paper.", When = { Nature = { "Proud" } }, More = { "If it gets out, I'll never lift my head again. What do you think of me now?" } },
		{ Text = "I'm afraid all the time, {Sir}. Every day. I walk toward it only because running is worse.", When = { Nature = { "Brave" } }, More = { "Not so brave, am I?" } },
		{ Text = "I skim a little from the market fines. Not much. Enough for medicine at home.", When = { Role = Guard, Nature = AnyNature }, More = { "A guard who steals. What do you make of that?" } },
	},
}

Nodes.LS_ConfessAsk = { "LS_ConfessAccept", "LS_ConfessShare", "LS_ConfessUse", "LS_ConfessJudge" }

Options.LS_ConfessAccept = {
	Label = "You're still my friend",
	Bond = 8,
	Sets = { "LS_AcceptedConfession" },
	Next = "Chat",
	Player = { "Nothing's changed. You're still my friend.", "I think you're human. Same as before." },
	Replies = {
		{ Text = "*lets out a breath held for years* ...Thank you, {Sir}.", When = { Nature = { "Coward" } } },
		{ Text = "*eyes wet* ...Thank you.", When = { Nature = { "Timid" } } },
		{ Text = "You're too good to me. Far too good.", When = { Nature = { "Meek" } } },
		{ Text = "And you'll keep it? ...Of course you will. You're not me.", When = { Nature = { "Gossip" } } },
		{ Text = "*grips your arm, briefly*", When = { Nature = { "Stoic" } } },
		{ Text = "...I'll not forget this kindness. Not ever.", When = { Nature = { "Proud" } } },
		{ Text = "Ha. You make it sound easy. Thank you, {Sir}.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_ConfessShare = {
	Label = "I have one too",
	Bond = 5,
	Next = "LS_ConfessMine",
	Player = { "Then let me tell you mine, so we're even.", "I've got one too. Fair's fair." },
	Replies = {
		"Yours? ...Go on. I'm listening.",
		{ Text = "Oh, I've waited so long for this!", When = { Nature = { "Gossip" } } },
		{ Text = "Go on.", When = { Nature = { "Stoic" } } },
	},
}

Nodes.LS_ConfessMine = { "LS_MineName", "LS_MineHired", "LS_MineAfraid" }

Options.LS_MineName = {
	Label = "Not my real name",
	Bond = 4,
	Sets = { "LS_PlayerFalseName" },
	Next = "Chat",
	Player = { "The name I gave isn't mine. I buried the real one.", "I'm not who I say I am." },
	Replies = {
		"...Then I'll keep calling you what you chose. That one's real enough to me.",
		{ Text = "A false name! Oh, I'll die keeping that one in.", When = { Nature = { "Gossip" } } },
		{ Text = "A hidden name. There's a story in that. I'll wait for it.", When = { Nature = { "Proud", "Stoic" } } },
		{ Text = "Are you being hunted? No, don't tell me. I like you anyway.", When = { Nature = { "Coward", "Timid" } } },
	},
}

Options.LS_MineHired = {
	Label = "I've killed for pay",
	Bond = 3,
	Sets = { "LS_PlayerHired" },
	Next = "Chat",
	Player = { "I've killed for coin. More than once.", "My sword's been for hire. For ugly work." },
	Replies = {
		"Then today you're here, and not doing that. That's what I'll look at.",
		{ Text = "*goes still* ...Not anymore? Please say not anymore.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Past is past.", When = { Nature = { "Stoic" } } },
		{ Text = "Then make the next work clean.", When = { Nature = { "Brave" } } },
		{ Text = "A hard road. But you didn't lie to me about it.", When = { Nature = { "Proud" } } },
	},
}

Options.LS_MineAfraid = {
	Label = "I'm afraid, too",
	Bond = 5,
	Next = "Chat",
	Player = { "I'm afraid all the time too. Every fight.", "Everyone thinks I'm fearless. I'm not." },
	Replies = {
		"You? ...Then I feel much better about myself.",
		"Then we're two scared people pretending. Good company.",
		{ Text = "Of what you might become. I remember. You won't, {Sir}.", When = { Flag = "LS_FearSelf" } },
		{ Text = "Ha! Then we're the same. We walk toward it together.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_ConfessUse = {
	Label = "Useful to know",
	Bond = -14,
	Mood = -15,
	Stress = 10,
	Reason = "Threaten",
	Sets = { "LS_Betrayer" },
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "Interesting. That could be useful to me.", "Good to know. I'll remember that." },
	Replies = {
		{ Text = "Y-you wouldn't... {Sir}, please...", When = { Nature = { "Coward" } } },
		{ Text = "*goes white and backs away*", When = { Nature = { "Timid" } } },
		{ Text = "I... I see. I was a fool to tell you.", When = { Nature = { "Meek" } } },
		{ Text = "Oh, so that's the game? Two can play it, swordsman.", When = { Nature = { "Gossip" } } },
		{ Text = "...I see. Leave.", When = { Nature = { "Stoic" } } },
		{ Text = "So that's what you are. I mistook you for a friend.", When = { Nature = { "Proud" } } },
		{ Text = "Try it, and see what I do with what I know of you.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_ConfessJudge = {
	Label = "That was wrong",
	Bond = -3,
	Mood = -6,
	Sets = { "LS_Judged" },
	Next = "Chat",
	Player = { "That was wrong of you. You know it.", "I won't pretend that's nothing." },
	Replies = {
		{ Text = "I know. I know. *stares at the ground*", When = { Nature = { "Coward" } } },
		{ Text = "*nods, eyes wet*", When = { Nature = { "Timid" } } },
		{ Text = "Yes. Thank you for saying it honestly.", When = { Nature = { "Meek" } } },
		{ Text = "Well! You needn't be so hard about it.", When = { Nature = { "Gossip" } } },
		{ Text = "Yes.", When = { Nature = { "Stoic" } } },
		{ Text = "I didn't ask for your judgment, {Sir}.", When = { Nature = { "Proud" } } },
		{ Text = "...Fair. Hard to hear, but fair.", When = { Nature = { "Brave" } } },
	},
}

-- Chapter 3 (Friend): a big decision it asks the player about; what it chose comes back in an opener

Options.LS_Advice = {
	Label = "What's weighing on you?",
	Show = { Standing = Close, Attitude = Calm, Told = "LS_Confess" },
	Once = "LS_Advice",
	Sets = { "LS_Ch3Done" },
	Next = "LS_AdviceAsk",
	Player = {
		"You've a decision to make. I can see it.",
		{ Text = "What's weighing on you, {N}?", When = { Met = true } },
	},
	Replies = {
		{ Text = "The coin I've been saving... it's enough now. I could go to Kyoto.", When = { Nature = { "Timid" } }, More = { "I'm scared. Should I go?" }, Sets = { "LS_DilLeave" } },
		{ Text = "A merchant in Kyoto offered me work. Real coin. A new life.", When = { Nature = { "Gossip" } }, More = { "But everyone I know is here. Should I go, {Sir}?" }, Sets = { "LS_DilLeave" } },
		{ Text = "A lord's retainer offered me a place in his escort. Better pay, worse masters, far from here.", When = { Role = Guard, Nature = AnyNature }, More = { "Should I take it, {Sir}?" }, Sets = { "LS_DilLeave" } },
		{ Text = "{Neighbor}'s child wants to learn my trade. My secrets would leave my hands.", When = { Nature = { "Proud" } }, More = { "But if I don't, they die with me. Should I take the child on?" }, Sets = { "LS_DilPupil" } },
		{ Text = "{Neighbor}'s child keeps watching me work. Wants to learn.", When = { Nature = { "Stoic" } }, More = { "Teach, or not?" }, Sets = { "LS_DilPupil" } },
		{ Text = "{Neighbor} asked me to take {Neighbor.His} child as an apprentice. Me! I'm no master.", When = { Nature = { "Meek" } }, More = { "Should I say yes, {Sir}?" }, Sets = { "LS_DilPupil" } },
		{ Text = "The headman wants names on a petition against the new tax. Sign, and the magistrate may punish me.", When = { Nature = { "Brave" } }, More = { "Don't, and I'm a coward in my own eyes. Should I sign?" }, Sets = { "LS_DilStand" } },
		{ Text = "They're gathering names to petition the magistrate about the tax. They want mine.", When = { Nature = { "Coward" } }, More = { "If I sign, they might flog me. Should I?" }, Sets = { "LS_DilStand" } },
	},
}

Nodes.LS_AdviceAsk = { "LS_AdvBold", "LS_AdvSafe", "LS_AdvHeart", "LS_AdvNotMine" }

Options.LS_AdvBold = {
	Label = "Do it",
	Bond = 6,
	Sets = { "LS_AdvisedBold" },
	Next = "Chat",
	Player = { "Do it. You'll regret the safe road more.", "Take the leap. I would." },
	Replies = {
		"Then I will. Kami help me, I will.",
		{ Text = "Go... yes. Yes! I'll send word tomorrow, before I lose my nerve.", When = { Flag = "LS_DilLeave" }, Sets = { "LS_LeaveYes" } },
		{ Text = "Then the child starts at dawn. ...Kami help us both.", When = { Flag = "LS_DilPupil" }, Sets = { "LS_PupilYes" } },
		{ Text = "Then I'll sign. My name, in ink, for everyone to see.", When = { Flag = "LS_DilStand" }, Sets = { "LS_StandYes" } },
	},
}

Options.LS_AdvSafe = {
	Label = "Don't risk it",
	Bond = 3,
	Sets = { "LS_AdvisedSafe" },
	Next = "Chat",
	Player = { "Don't risk it. What you have is worth keeping.", "Stay safe. Some leaps don't land." },
	Replies = {
		"Safe, then. ...Yes. Safe is good.",
		{ Text = "Stay... yes. That's what I needed someone to say. I think.", When = { Flag = "LS_DilLeave" }, Sets = { "LS_LeaveNo" } },
		{ Text = "Not yet, then. I'll tell the child to wait a year or two.", When = { Flag = "LS_DilPupil" }, Sets = { "LS_PupilNo" } },
		{ Text = "Keep my head down. ...Yes. It's kept me alive this long.", When = { Flag = "LS_DilStand" }, Sets = { "LS_StandNo" } },
	},
}

Options.LS_AdvHeart = {
	Label = "Ask your heart",
	Bond = 4,
	Next = "LS_AdviceHeart",
	Player = { "What does your heart say?", "Forget me. What do you want?" },
	Replies = {
		{ Text = "My heart? ...It says yes. And that terrifies me.", More = { "Should I listen to it?" } },
		{ Text = "...Yes. It says yes.", When = { Nature = { "Stoic" } }, More = { "Listen?" } },
		{ Text = "My heart says what my pride won't. Yes.", When = { Nature = { "Proud" } }, More = { "Do I listen to it, {Sir}?" } },
		{ Text = "My heart says yes. My knees say no. My knees usually win.", When = { Nature = { "Coward" } }, More = { "Should the heart win, this time?" } },
	},
}

Nodes.LS_AdviceHeart = { "LS_HeartListen", "LS_HeartFool" }

Options.LS_HeartListen = {
	Label = "Then listen to it",
	Bond = 6,
	Sets = { "LS_AdvisedBold" },
	Next = "Chat",
	Player = { "Then listen to it.", "Your heart's wiser than your knees." },
	Replies = {
		"Then I'll listen. Thank you, {Sir}.",
		{ Text = "Then I'll go. When the snow melts, I'll go.", When = { Flag = "LS_DilLeave" }, Sets = { "LS_LeaveYes" } },
		{ Text = "Then I'll teach. Badly, at first. Like my master did.", When = { Flag = "LS_DilPupil" }, Sets = { "LS_PupilYes" } },
		{ Text = "Then my name goes on that paper. Today, before I lose my nerve.", When = { Flag = "LS_DilStand" }, Sets = { "LS_StandYes" } },
	},
}

Options.LS_HeartFool = {
	Label = "Hearts are fools",
	Bond = 2,
	Sets = { "LS_AdvisedSafe" },
	Next = "Chat",
	Player = { "Hearts are fools. Use your head.", "Your heart doesn't pay the rice tax." },
	Replies = {
		"Fools... yes. I suppose they are.",
		{ Text = "Then I'll stay where my feet know the ground.", When = { Flag = "LS_DilLeave" }, Sets = { "LS_LeaveNo" } },
		{ Text = "Then the child waits. My heart will sulk.", When = { Flag = "LS_DilPupil" }, Sets = { "LS_PupilNo" } },
		{ Text = "Then I'll keep quiet. My heart will hate me for it.", When = { Flag = "LS_DilStand" }, Sets = { "LS_StandNo" } },
	},
}

Options.LS_AdvNotMine = {
	Label = "Not my place",
	Bond = 1,
	Next = "Chat",
	Player = { "It's not my place to choose for you.", "Only you can answer that." },
	Replies = {
		"Hm. Wise. And useless. But wise.",
		"I know. I just needed someone to hear it.",
		{ Text = "Oh, you're no fun at all!", When = { Nature = { "Gossip" } } },
	},
}

table.insert(Openers, {
	Id = "LS_AdviceYes",
	When = { Standing = Close, Attitude = Calm, Flag = "LS_AdvisedBold" },
	Chance = 0.9,
	Node = "LS_AfterYes",
	Lines = {
		{ Text = "I did what you told me, {Sir}. I took the leap.", More = { "Whatever comes, I'm glad." } },
		{ Text = "{Sir}! I sent word. I leave after the New Year. Because of you.", When = { Flag = "LS_LeaveYes" }, More = { "I can't sleep for fright. Or joy. I can't tell which." } },
		{ Text = "The child started at dawn, {Sir}. Broke two things already. I've never laughed so much.", When = { Flag = "LS_PupilYes" }, More = { "You were right. Thank you." } },
		{ Text = "I signed it. My name, right under the headman's. My hands shook for a day.", When = { Flag = "LS_StandYes" }, More = { "The magistrate's men haven't come. Yet. ...I don't regret it." } },
	},
})

Nodes.LS_AfterYes = { "LS_AfterGlad", "LS_AfterCareful" }

Options.LS_AfterGlad = {
	Label = "I'm proud of you",
	Bond = 5,
	Next = "Chat",
	Player = { "I'm proud of you. Truly.", "You did the hard thing. Well done." },
	Replies = {
		"Proud of me... No one's said that since I was small.",
		{ Text = "*bows, hiding a grin*", When = { Nature = { "Stoic", "Timid" } } },
		{ Text = "Ha! Say it louder, so {Woman} hears.", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "As you should be. ...Thank you, {Sir}.", When = { Nature = { "Proud" } } },
	},
}

Options.LS_AfterCareful = {
	Label = "Be careful now",
	Bond = 2,
	Next = "Chat",
	Player = { "Good. Now be careful.", "Don't make me regret saying it." },
	Replies = { "I'll be careful. Mostly.", "Ha. You sound like my mother, {Sir}." },
}

table.insert(Openers, {
	Id = "LS_AdviceNo",
	When = { Standing = Close, Attitude = Calm, Flag = "LS_AdvisedSafe" },
	Chance = 0.9,
	Node = "LS_AfterNo",
	Lines = {
		{ Text = "I stayed safe, as you said, {Sir}.", More = { "I'm still not sure it was right." } },
		{ Text = "I told them no. I'm staying.", When = { Flag = "LS_LeaveNo" }, More = { "Some nights I lie awake and wonder what Kyoto smells like." } },
		{ Text = "I told the child to wait. The child went to {Neighbor} instead.", When = { Flag = "LS_PupilNo" }, More = { "Maybe that's for the best. Maybe." } },
		{ Text = "I didn't sign. The petition went without my name.", When = { Flag = "LS_StandNo" }, More = { "{Woman} won't look at me now. But I'm not flogged, so." } },
	},
})

Nodes.LS_AfterNo = { "LS_AfterRight", "LS_AfterWrong" }

Options.LS_AfterRight = {
	Label = "You chose well",
	Bond = 2,
	Next = "Chat",
	Player = { "You chose well. Safe isn't shameful.", "You're still here. That's no small thing." },
	Replies = { "...Yes. I suppose I am. Thank you, {Sir}.", "Easy to say. But I'll believe you, for today." },
}

Options.LS_AfterWrong = {
	Label = "Maybe I was wrong",
	Bond = 4,
	Sets = { "LS_AdmittedWrong" },
	Next = "Chat",
	Player = { "Maybe I gave you bad advice. I'm sorry.", "I might have been wrong. Forgive me." },
	Replies = {
		"No, {Sir}. I chose. You only spoke. ...But thank you for saying it.",
		{ Text = "A swordsman admitting a mistake? I'll remember this day.", When = { Nature = { "Gossip", "Proud" } } },
	},
}

-- Chapter 4 (Confidant): its deepest shame

Options.LS_Shame = {
	Label = "What haunts you?",
	Show = { Standing = { "Confidant" }, Attitude = Calm, Flag = "LS_Ch3Done" },
	Once = "LS_Shame",
	Bond = 4,
	Next = "LS_ShameAsk",
	Player = { "There's something you've never told anyone. I can see it.", "You don't have to carry it alone anymore." },
	Replies = {
		{ Text = "When bandits came, I hid {Woman}'s baby under our floor... and ran. I left the mother outside.", When = { Nature = { "Coward" } }, More = { "The child lives, and thanks me every New Year. The mother didn't. Now you know." } },
		{ Text = "{N.Father} isn't my real father. I found a letter. A traveling actor, long ago.", When = { Nature = { "Timid" } }, More = { "He doesn't know I know. He loves me anyway. I've never said it aloud." } },
		{ Text = "I prayed once for {Someone} to die. He was cruel to me. Three days later, he did.", When = { Nature = { "Meek" } }, More = { "I've gone to the shrine every day since. Every single day. Now you know." } },
		{ Text = "The one secret I've never told: I'm lonely. Talk is all I have. If I stopped, no one would visit.", When = { Nature = { "Gossip" } }, More = { "There. The village gossip, gossiping about my own heart. Now you know." } },
		{ Text = "I killed a man. Years ago, another province. He deserved it. I tell myself so every night.", When = { Nature = { "Stoic" } }, More = { "Now you know." } },
		{ Text = "My old family is a lie. I begged on the highway as a child, and bought this name from a ruined house.", When = { Nature = { "Proud" } }, More = { "Every bow I demand, I stole. Now you know." } },
		{ Text = "My eyes are failing, {Sir}. Slowly. By next winter I may not see your face.", When = { Nature = { "Brave" } }, More = { "I've told no one. Not even {N.Mother}. Now you know." } },
		{ Text = "I rode with bandits before I wore this coat. The captain knows. No one else.", When = { Role = Guard, Nature = AnyNature }, More = { "Some nights I still see the villages we burned. Now you know." } },
		{ Text = "I rode with bandits once. We burned villages. Since you told me about yours, I can't keep it in.", When = { Role = Guard, Flag = "LS_HomeLost" }, More = { "I don't know if it was yours. I pray it wasn't. Now you know." } },
	},
}

Nodes.LS_ShameAsk = { "LS_ShameKeep", "LS_ShameHelp", "LS_ShameMine", "LS_ShameRecoil" }

Options.LS_ShameKeep = {
	Label = "It dies with me",
	Bond = 8,
	Sets = { "LS_SwornSilence" },
	Next = "Chat",
	Player = { "It dies with me. I swear it.", "No one will ever hear it from me." },
	Replies = {
		{ Text = "*sinks down, shaking with relief* ...Thank you. Thank you.", When = { Nature = { "Coward" } } },
		{ Text = "*can only nod, and nod again*", When = { Nature = { "Timid" } } },
		{ Text = "I don't deserve a friend like you, {Sir}. But I'm grateful.", When = { Nature = { "Meek" } } },
		{ Text = "A secret kept for me, by someone else. So this is how it feels.", When = { Nature = { "Gossip" } } },
		{ Text = "*bows, lower than ever before*", When = { Nature = { "Stoic" } } },
		{ Text = "Then my honor is in your hands, {Sir}. I can think of no safer place.", When = { Nature = { "Proud" } } },
		{ Text = "I knew you'd say that. That's why it was you.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_ShameHelp = {
	Label = "Let me help carry it",
	Bond = 8,
	Next = "LS_ShameHow",
	Player = { "Then let me help you carry it.", "You don't have to fix it alone." },
	Replies = {
		"...How? How does anyone carry a thing like this?",
		{ Text = "How?", When = { Nature = { "Stoic" } } },
		{ Text = "Help me? After hearing that? ...How?", When = { Nature = { "Proud", "Meek" } } },
	},
}

Nodes.LS_ShameHow = { "LS_HowPriest", "LS_HowAmends", "LS_HowLive" }

Options.LS_HowPriest = {
	Label = "Go to the temple",
	Bond = 4,
	Sets = { "LS_ShameShrine" },
	Next = "Chat",
	Player = { "We'll go to Priest {Priest} together. Say it once, before the Buddha.", "Come to the temple with me. I'll stand beside you." },
	Replies = {
		"Say it aloud, in the temple... with you there, maybe I could.",
		"The priest has heard worse, I suppose. ...Yes. Together.",
		{ Text = "With you there? ...I'd stop shaking, maybe. Yes.", When = { Nature = { "Coward", "Timid" } } },
	},
}

Options.LS_HowAmends = {
	Label = "Make amends",
	Bond = 5,
	Sets = { "LS_ShameAmends" },
	Next = "Chat",
	Player = { "Find a way to repay it. I'll help.", "There's always some amends to make. Let's find it." },
	Replies = {
		"Amends... yes. There's always something. I'll think on what.",
		{ Text = "Amends. Yes. Quietly. Without my name on it.", When = { Nature = { "Proud" } } },
		{ Text = "Then we start tomorrow. Before I talk myself out of it.", When = { Nature = { "Brave" } } },
	},
}

Options.LS_HowLive = {
	Label = "Just live well now",
	Bond = 4,
	Sets = { "LS_Absolved" },
	Next = "Chat",
	Player = { "Live well from today. That's the only payment.", "Be kinder tomorrow than yesterday. That's all." },
	Replies = {
		"Kinder tomorrow... I can do that. Maybe that's enough.",
		{ Text = "Mm. Every day, then.", When = { Nature = { "Stoic" } } },
	},
}

Options.LS_ShameMine = {
	Label = "Then hear mine",
	Bond = 10,
	Sets = { "LS_TradedSecrets" },
	Next = "Chat",
	Player = { "Then hear mine. Now we hold each other's.", "Here's mine. Now we're bound." },
	Replies = {
		"*listens to the end without a word, then takes your hand* ...Now we're bound, {Sir}.",
		{ Text = "The one you told me before? ...No. There's more, isn't there. *listens a long while*", When = { Flag = "LS_PlayerGuilt" } },
		{ Text = "Your real name? ...*listens* I'll never say it aloud. Not even to you.", When = { Flag = "LS_PlayerFalseName" } },
		{ Text = "*for once says nothing at all, and only nods*", When = { Nature = { "Gossip" } } },
	},
}

Options.LS_ShameRecoil = {
	Label = "I need time",
	Bond = -8,
	Mood = -10,
	Sets = { "LS_Recoiled" },
	Next = "Chat",
	Player = { "I... need time with that.", "That's a lot. I don't know what to say." },
	Replies = {
		{ Text = "*crumples* I knew it. I knew I shouldn't have...", When = { Nature = { "Coward" } } },
		{ Text = "*turns away* ...I understand.", When = { Nature = { "Timid" } } },
		{ Text = "Of course. Forgive me for burdening you.", When = { Nature = { "Meek" } } },
		{ Text = "Oh. I see. Well. Forget I spoke, then.", When = { Nature = { "Gossip" } } },
		{ Text = "...Hm.", When = { Nature = { "Stoic" } } },
		{ Text = "Then go. And forget every word.", When = { Nature = { "Proud" } } },
		{ Text = "Take your time, {Sir}. I'll be here.", When = { Nature = { "Brave" } } },
	},
}

-- Chapter 4 (Confidant): a keepsake

Options.LS_Keepsake = {
	Label = "You look restless",
	Show = { Standing = { "Confidant" }, Attitude = Calm, Told = "LS_Shame" },
	Once = "LS_Keepsake",
	Next = "LS_KeepStart",
	Player = { "You keep touching your sleeve. What's in there?", "You look like you've something to say." },
	Replies = {
		{ Text = "*presses a charm into your hand* From the Inari shrine. I've worn it since I was six.", When = { Nature = { "Coward" } }, More = { "It works, I swear. Take it. You need it more than me. Mostly." } },
		{ Text = "*holds out a paper crane, worn soft* I folded it the day we met. I... kept it.", When = { Nature = { "Timid" } }, More = { "It's for you. If you want it." } },
		{ Text = "It's nothing much, {Sir}. A comb I carved. Badly. But I carved it thinking of a friend.", When = { Nature = { "Meek" } }, More = { "Would you take it?" } },
		{ Text = "My mother's hairpin. Lacquer, with a little crane. It should go somewhere with stories.", When = { Nature = { "Gossip" } }, More = { "And you've more stories than anyone. Take it." } },
		{ Text = "*holds out a small whetstone, worn hollow* My teacher's.", When = { Nature = { "Stoic" } }, More = { "Yours now." } },
		{ Text = "My family's crest, cut in wood. The real one, not the bought one. Now you know which.", When = { Nature = { "Proud" } }, More = { "Keep it, {Sir}. You're the only one who knows what it means." } },
		{ Text = "My first tool, from when I was small. The handle's worn to the shape of my hand.", When = { Nature = { "Brave" } }, More = { "Keep it. When my eyes go, I want to know it's somewhere good." } },
		{ Text = "My first watch token. I've carried it every night since.", When = { Role = Guard, Nature = AnyNature }, More = { "Take it. If anyone gives you trouble in this village, show them that." } },
	},
}

Nodes.LS_KeepStart = { "LS_KeepRefuse", "LS_KeepTrade", "LS_KeepAccept" }

Options.LS_KeepAccept = {
	Label = "Accept it",
	Bond = 6,
	Sets = { "LS_HasKeepsake" },
	Give = { Item = "Rice", Count = 3 },
	Next = "Chat",
	Player = { "I'll keep it close. Always.", "*take it with both hands and bow*" },
	Replies = {
		"And take this rice too. You never eat enough. Don't argue.",
		{ Text = "Good. And this rice, for the road. A guest of my house doesn't go hungry.", When = { Nature = { "Proud" } } },
		{ Text = "And rice! Because you're too thin and everyone says so.", When = { Nature = { "Gossip" } } },
		{ Text = "*hands you a bundle of rice too* Eat.", When = { Nature = { "Stoic" } } },
		{ Text = "*smiles* And... some rice. For the road.", When = { Nature = { "Timid" } } },
	},
}

Options.LS_KeepTrade = {
	Label = "Take something of mine",
	Bond = 8,
	Sets = { "LS_HasKeepsake", "LS_TradedTokens" },
	Next = "Chat",
	Player = { "Only if you take this cord from my sword hilt. A trade.", "Then take something of mine too." },
	Replies = {
		"*ties the cord around a wrist and holds it up* ...Now we're even, {Sir}.",
		{ Text = "Everyone will ask where I got this! I'll tell no one. Well. No one important.", When = { Nature = { "Gossip" } } },
		{ Text = "*tucks it away, close to the heart*", When = { Nature = { "Stoic", "Timid" } } },
		{ Text = "A swordsman's hilt cord. That's no small thing. I'll wear it with pride.", When = { Nature = { "Proud" } } },
		{ Text = "If anyone sees this, they'll think I'm dangerous! Good!", When = { Nature = { "Coward" } } },
	},
}

Options.LS_KeepRefuse = {
	Label = "I can't take this",
	Bond = 1,
	Next = "LS_KeepInsist",
	Player = { "I can't take something so precious.", "No. This belongs with you." },
	Replies = {
		{ Text = "You can and you will, {Sir}. Or I'll be insulted.", More = { "Please." } },
		{ Text = "Refusing a gift from my hand? Think carefully, {Sir}.", When = { Nature = { "Proud" } }, More = { "Take it." } },
		{ Text = "Oh... you don't want it?", When = { Nature = { "Timid", "Meek" } }, More = { "P-please?" } },
	},
}

Nodes.LS_KeepInsist = { "LS_KeepYield", "LS_KeepFirm" }

Options.LS_KeepYield = {
	Label = "All right. Thank you",
	Bond = 7,
	Sets = { "LS_HasKeepsake" },
	Give = { Item = "Rice", Count = 3 },
	Next = "Chat",
	Player = { "All right. I'll treasure it.", "*bow deeply and take it*" },
	Replies = { "There. Was that so hard? And rice, for the road.", "Good. Now take this rice too, before I insist on that as well." },
}

Options.LS_KeepFirm = {
	Label = "Keep it. Truly.",
	Bond = -3,
	Mood = -6,
	Next = "Chat",
	Player = { "Keep it. It means more here than with me.", "No. I'm sorry. I won't take it." },
	Replies = {
		"...As you wish. *puts it away slowly*",
		{ Text = "Hm. Then it stays with me. As do my feelings on the matter.", When = { Nature = { "Proud" } } },
	},
}

-- Chapter 4 (Confidant): sworn friendship

Options.LS_Sworn = {
	Label = "Share a sworn cup?",
	Show = { Standing = { "Confidant" }, Attitude = Calm, Told = "LS_Keepsake", NoFlag = "LS_Sworn" },
	Next = "LS_SwornStart",
	Player = { "I'd like to swear friendship with you. For life.", "Will you take a sworn cup with me?" },
	Replies = {
		{ Text = "Me? Sworn to a swordsman? I... *tears up* yes. Yes!", When = { Nature = { "Coward" } }, More = { "How do we... how is it done?" } },
		{ Text = "*can't speak for a moment* ...Yes. I'd like that very much.", When = { Nature = { "Timid" } }, More = { "How... how do we do it?" } },
		{ Text = "You'd bind yourself to someone like me? ...I'd be honored beyond words.", When = { Nature = { "Meek" } }, More = { "Tell me how, {Sir}." } },
		{ Text = "A sworn friendship! Like in the old tales! Oh, yes, yes!", When = { Nature = { "Gossip" } }, More = { "How shall we do it? Sake? Blood? Both?" } },
		{ Text = "*a long look, then a single nod*", When = { Nature = { "Stoic" } }, More = { "How?" } },
		{ Text = "I don't give my word lightly. But to you, {Sir}... I would give it.", When = { Nature = { "Proud" } }, More = { "Let it be done properly. How shall we seal it?" } },
		{ Text = "Ha! I thought you'd never ask!", When = { Nature = { "Brave" } }, More = { "Sake or blood, {Sir}? I'm ready for either." } },
	},
}

Nodes.LS_SwornStart = { "LS_SwornSake", "LS_SwornBlood", "LS_SwornWords", "LS_SwornWait" }

Options.LS_SwornSake = {
	Label = "Exchange sake cups",
	Spend = 15,
	Bond = 12,
	Sets = { "LS_Sworn" },
	Next = "LS_SwornVow",
	Player = { "The old way. Three sips each from the same cup.", "*pour sake into one cup and offer it*" },
	Replies = {
		{ Text = "*drinks three sips, passes the cup back with both hands*", More = { "Now. What do we swear?" } },
		{ Text = "*drinks with great ceremony*", When = { Nature = { "Proud", "Stoic" } }, More = { "Speak the vow, {Sir}. What do we swear to?" } },
		{ Text = "*drinks, coughs, drinks again* ...Done! Is it done?", When = { Nature = { "Coward", "Timid" } }, More = { "What do we swear?" } },
	},
}

Options.LS_SwornBlood = {
	Label = "Cut our palms",
	Bond = 12,
	Sets = { "LS_Sworn", "LS_SwornBlood" },
	Next = "LS_SwornVow",
	Player = { "A cut on each palm, and a handclasp. The oldest way.", "Blood. So it can't be undone." },
	Replies = {
		{ Text = "B-blood? *closes eyes, holds out a shaking hand* ...Quickly!", When = { Nature = { "Coward" } }, More = { "Oh, it's done. What do we swear?" } },
		{ Text = "*holds out a hand, trembling, but doesn't pull it back*", When = { Nature = { "Timid" } }, More = { "Wh-what do we swear?" } },
		{ Text = "*winces, but smiles* ...Now we share blood, {Sir}.", When = { Nature = { "Meek" } }, More = { "What shall we swear to?" } },
		{ Text = "Blood! Oh, this is a real tale now!", When = { Nature = { "Gossip" } }, More = { "What do we swear?" } },
		{ Text = "*cuts without a flinch, clasps your hand*", When = { Nature = { "Stoic" } }, More = { "The vow?" } },
		{ Text = "*cuts cleanly* As my ancestors did. ...Or as I like to think they did.", When = { Nature = { "Proud" } }, More = { "Now, the vow." } },
		{ Text = "Ha! *slices and grabs your hand* Bound in blood!", When = { Nature = { "Brave" } }, More = { "What do we swear, {Sir}?" } },
	},
}

Options.LS_SwornWords = {
	Label = "Just our word",
	Bond = 10,
	Sets = { "LS_Sworn" },
	Next = "LS_SwornVow",
	Player = { "No ritual. Just our word, here and now.", "Our word is enough." },
	Replies = {
		{ Text = "Our word. Yes. That's the strongest cup there is.", More = { "Then speak it. What do we swear?" } },
		{ Text = "Words alone? ...From you, they'll do.", When = { Nature = { "Proud" } }, More = { "Say the vow." } },
	},
}

Options.LS_SwornWait = {
	Label = "When I've earned it",
	Next = "Chat",
	Player = { "Not yet. When I've earned it.", "Let me be worthy of it first." },
	Replies = {
		"You already have, {Sir}. But I'll wait.",
		{ Text = "Earned it? Ha! Fine. Don't keep me waiting long.", When = { Nature = { "Brave", "Gossip" } } },
	},
}

Nodes.LS_SwornVow = { "LS_VowCome", "LS_VowAvenge", "LS_VowShare" }

Options.LS_VowCome = {
	Label = "Come when called",
	Bond = 2,
	Sets = { "LS_VowCome" },
	Next = "Chat",
	Player = { "Whatever happens, when one calls, the other comes.", "I'll come when you call. Always." },
	Replies = {
		"When you call, I come. Even from the bottom of a river.",
		{ Text = "When you call. I come.", When = { Nature = { "Stoic" } } },
		{ Text = "I'll come. I'll be frightened the whole way. But I'll come.", When = { Nature = { "Coward", "Timid" } } },
	},
}

Options.LS_VowAvenge = {
	Label = "Avenge each other",
	Bond = 2,
	Sets = { "LS_VowAvenge" },
	Next = "Chat",
	Player = { "If one is wronged, the other answers it.", "Harm one of us, and answer to both." },
	Replies = {
		"Then let our enemies be careful.",
		{ Text = "Ha! Woe to anyone who touches you, then.", When = { Nature = { "Brave" } } },
		{ Text = "Agreed. Our honor is one honor.", When = { Nature = { "Proud" } } },
		{ Text = "I'm not much in a fight, {Sir}. But I'll find a way.", When = { Nature = { "Meek" } } },
		{ Text = "A-avenge? ...Yes. Somehow. With a very long stick.", When = { Nature = { "Coward" } } },
	},
}

Options.LS_VowShare = {
	Label = "Share our fortune",
	Bond = 2,
	Sets = { "LS_VowShare" },
	Next = "Chat",
	Player = { "Good fortune shared, bad fortune halved.", "What's mine is yours. Rice, roof, all of it." },
	Replies = {
		"Then my roof is yours, and my rice pot. Never sleep cold in this village again.",
		{ Text = "And my gossip! The best fortune of all.", When = { Nature = { "Gossip" } } },
		{ Text = "My house is your house. I mean it as the old families meant it.", When = { Nature = { "Proud" } } },
	},
}

table.insert(Openers, {
	Id = "LS_SwornGreet",
	When = { Standing = Close, Attitude = Calm, Flag = "LS_Sworn" },
	Node = "LS_SwornHello",
	Lines = {
		{ Text = "{Sir}! Oh, I feel safer already.", When = { Nature = { "Coward" } } },
		{ Text = "*lights up* You came back.", When = { Nature = { "Timid" } } },
		{ Text = "You honor me, coming by. You always do.", When = { Nature = { "Meek" } } },
		{ Text = "Everyone keeps asking what you are to me. I tell them: family.", When = { Nature = { "Gossip" } } },
		{ Text = "*clasps your arm* Good. You're here.", When = { Nature = { "Stoic" } } },
		{ Text = "Ah, {Sir}. My sworn friend walks in, and my house stands taller.", When = { Nature = { "Proud" } } },
		{ Text = "Ha! There's my sworn friend! I was about to come looking.", When = { Nature = { "Brave" } } },
	},
})

Nodes.LS_SwornHello = { "LS_HelloHelp", "LS_HelloWell" }

Options.LS_HelloHelp = {
	Label = "Need anything?",
	Show = { Favor = { "None" } },
	Action = "AskFavor",
	Player = { "Is there anything you need? Anything at all.", "Put me to work. That's what sworn friends are for." },
	Replies = {},
}

Options.LS_HelloWell = {
	Label = "Good to see you",
	Trust = 2,
	Mood = 6,
	Next = "Chat",
	Player = { "Good to see you too. Have you eaten?", "It's good to be back." },
	Replies = {
		"Better now. Sit a while, the work can wait.",
		{ Text = "And remember, my rice pot is yours. That was the vow.", When = { Flag = "LS_VowShare" } },
		{ Text = "Anyone bothers you here, they answer to me. That was the vow.", When = { Flag = "LS_VowAvenge" } },
		{ Text = "You came without being called. That's even better than the vow.", When = { Flag = "LS_VowCome" } },
	},
}

-- Callbacks: the NPC brings back up, unasked, what the player told it about themselves

table.insert(Openers, {
	Id = "LS_RememberLoss",
	When = { Standing = Known, Attitude = Calm, Flag = "LS_SharedLoss" },
	Chance = 0.8,
	Node = "LS_RememberNode",
	Lines = {
		{ Text = "I've been thinking about what you told me, {Sir}. Your family. The fire.", More = { "I lit incense for them at the temple. I hope that wasn't too forward." } },
		{ Text = "I lit the incense I promised, {Sir}. For your family.", When = { Flag = "LS_WillPray" }, More = { "I told the Buddha they left behind someone worth being proud of." } },
	},
})

Nodes.LS_RememberNode = { "LS_RemThank", "LS_RemTell", "LS_RemQuiet" }

Options.LS_RemThank = {
	Label = "Thank you",
	Bond = 5,
	Next = "Chat",
	Player = { "Thank you. That means more than you know.", "You remembered. Thank you." },
	Replies = {
		{ Text = "Of course I remembered. How could I forget?", When = { Nature = AnyNature } },
		{ Text = "*bows* It was nothing. It was the least.", When = { Nature = { "Stoic", "Meek" } } },
		{ Text = "I didn't even tell anyone I did it. Me! Imagine.", When = { Nature = { "Gossip" } } },
	},
}

Options.LS_RemTell = {
	Label = "Let me tell you of them",
	Bond = 6,
	Sets = { "LS_ToldFamilyNames" },
	Next = "Chat",
	Player = { "My mother sang while she cooked. My father carved little birds.", "My little sister laughed like a crow. Loud and ugly. I miss it." },
	Replies = {
		"*listens, smiling and sad* ...Next time, I'll say their names when I light it.",
		"*listens to all of it* They sound like good people, {Sir}. Like you.",
	},
}

Options.LS_RemQuiet = {
	Label = "Let's not, please",
	Next = "Chat",
	Player = { "Please. Let's not speak of it.", "Thank you. But not today." },
	Replies = { "Of course. Forgive me, {Sir}.", "Not today, then. I'm here when it's another day." },
}

table.insert(Openers, {
	Id = "LS_RememberHouse",
	When = { Standing = Known, Attitude = Calm, Flag = "LS_MightSettleHere" },
	Chance = 0.7,
	Node = "LS_HouseNode",
	Lines = {
		{ Text = "You said you might settle here, {Sir}. I keep thinking about it.", More = { "The house past {Neighbor}'s has stood empty since spring. I'm only saying." } },
		{ Text = "{Sir}! {Neighbor}'s old storehouse is still empty. I asked. For someone thinking of settling...", When = { Nature = { "Gossip" } } },
		{ Text = "I spoke to the headman about land, {Sir}. For you. Supposing you meant it.", When = { Nature = { "Proud", "Brave" } } },
	},
})

Nodes.LS_HouseNode = { "LS_HouseYes", "LS_HouseNo" }

Options.LS_HouseYes = {
	Label = "Show me sometime",
	Bond = 4,
	Sets = { "LS_HouseHunting" },
	Next = "Chat",
	Player = { "Show me sometime. I'd like to see it.", "I meant it. Show me." },
	Replies = {
		"Ha! I'll sweep it out myself.",
		{ Text = "I'll tell {Neighbor}! No, I won't. Yes, I will.", When = { Nature = { "Gossip" } } },
		{ Text = "Good. A roof is a start. The rest you earn.", When = { Nature = { "Proud" } } },
	},
}

Options.LS_HouseNo = {
	Label = "Only a daydream",
	Mood = -2,
	Next = "Chat",
	Player = { "It was only a daydream.", "I spoke too soon, I think." },
	Replies = { "Daydreams come true here sometimes, {Sir}. Slowly. Like rice.", "Hm. The house will wait. Houses are patient." },
}

table.insert(Openers, {
	Id = "LS_RememberPromise",
	When = { Standing = Known, Attitude = Calm, Flag = "LS_PromisedReturn" },
	Chance = 0.6,
	Node = "LS_PromiseNode",
	Lines = {
		{ Text = "You came back. You promised you would, and you did.", More = { "Most people's promises don't survive the next bridge." } },
		{ Text = "*nods* You kept your word.", When = { Nature = { "Stoic" } } },
		{ Text = "You came back! I told everyone you would. Some of them owe me rice now.", When = { Nature = { "Gossip" } } },
	},
})

Nodes.LS_PromiseNode = { "LS_PromKept", "LS_PromJoke" }

Options.LS_PromKept = {
	Label = "I keep my word",
	Bond = 4,
	Next = "Chat",
	Player = { "I keep my word.", "I told you I would." },
	Replies = {
		"So you do. That's rarer than you'd think, {Sir}.",
		{ Text = "Good. A word kept is worth more than a sword drawn.", When = { Nature = { "Proud", "Stoic" } } },
	},
}

Options.LS_PromJoke = {
	Label = "I was hungry",
	Trust = 2,
	Mood = 4,
	Next = "Chat",
	Player = { "I was in the area. And hungry.", "Don't make a thing of it. I was passing." },
	Replies = { "Ha! Hungry. Of course. Come, there's rice.", "Passing. Naturally. Sit down before you fall down." },
}

table.insert(Openers, {
	Id = "LS_RememberDream",
	When = { Standing = Known, Attitude = Calm, Flag = "LS_FundedDream" },
	Chance = 0.8,
	Node = "LS_DreamNode",
	Lines = {
		{ Text = "{Sir}! Your coin. I've started. It's small, but it's real.", More = { "I'll pay you back. Every Tetsu, I swear it." } },
		{ Text = "I've put your coin to work, {Sir}. I'll repay it. I won't be in anyone's debt.", When = { Nature = { "Proud" } } },
		{ Text = "*bows* Your coin is working. I'll repay it.", When = { Nature = { "Stoic" } } },
	},
})

Nodes.LS_DreamNode = { "LS_DreamKeep", "LS_DreamRepay" }

Options.LS_DreamKeep = {
	Label = "It was a gift",
	Bond = 4,
	Next = "Chat",
	Player = { "It was a gift. Don't you dare repay it.", "Keep it. Just finish what you started." },
	Replies = {
		"Then I'll repay it another way. You'll see.",
		{ Text = "A gift... Then I'll carve your name somewhere on it. Somewhere small.", When = { Nature = { "Proud", "Meek" } } },
		{ Text = "*eyes wet* Stop it, people are looking.", When = { Nature = { "Gossip", "Timid" } } },
	},
}

Options.LS_DreamRepay = {
	Label = "Pay me back, then",
	Pay = 20,
	Bond = 1,
	Next = "Chat",
	Player = { "Pay me back when you can, then.", "As you like. A loan it is." },
	Replies = { "Here's twenty, the first of it. I'll find the rest.", "Twenty now. The rest by New Year, on my name." },
}

local Pack: Dialogue.Pack = {
	Nodes = Nodes,
	Options = Options,
	Openers = Openers,
	Inject = {
		Personal = { "LS_Open" },
		FamilyFollow = { "LS_Parents", "LS_Love" },
		WorriesFollow = { "LS_Fear" },
	},
}

return Pack
