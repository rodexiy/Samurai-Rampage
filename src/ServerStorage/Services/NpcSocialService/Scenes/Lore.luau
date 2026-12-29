local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- What the people of Mibu know, or think they know, about the times they live in. They see the signs and
-- never the cause: nobody here may say why Lord Oda hides, why yokai multiply or why people turn.
--   LR_Talk ("Strange times")     Lord Oda, the hyakki yagyo, the corrupted, the missing, Date Masamune,
--                                 the dosojin stones and Hokusai;
--                                 the guards also speak of the Shinsengumi, the Sect of Discernment
--                                 and how to tell the corrupted (the Guard... nodes);
--   LR_Places ("Any good places?") where to eat, shop, be healed, travel and read, and famous swordsmen.
-- What an NPC thinks of Oda, Masamune, the stones and yokai is fixed for life (Facts.Opinions). A promise
-- to look for the missing, a boast about the night of yokai and an insult to Oda come back later through
-- the LR_ flags.
-- The Doshin are the town's guards; the Shinsengumi, "the wolves of Mibu", are the ones Lord Oda formed
-- against the yokai, and Okita is one of them.

type Option = Dialogue.Option
type Entry = Dialogue.Entry

local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Shy = { "Coward", "Timid", "Meek" }
local Bold = { "Proud", "Brave" }
local Coward = { "Coward" }
local Timid = { "Timid" }
local Meek = { "Meek" }
local Gossip = { "Gossip" }
local Stoic = { "Stoic" }
local Proud = { "Proud" }
local Brave = { "Brave" }
local Calm = { "Friendly", "Neutral" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Known = { "Acquaintance", "Friend", "Confidant" }
local Guard = { "Guard" }
local Villager = { "Villager" }

local Options: { [string]: Option } = {}

-- A way back to a list of topics.
local function BackTo(Node: string): Option
	return {
		Label = "Something else",
		Next = Node,
		Player = { "Let's speak of something else.", "Enough of that. Another matter." },
		Replies = {
			{ Text = "Gladly, {Sir}.", When = { Nature = Shy } },
			{ Text = "Yes, yes. What else?", When = { Nature = Gossip } },
			{ Text = "Hm. Go on.", When = { Nature = Stoic } },
			{ Text = "As you like. Ask.", When = { Nature = Bold } },
		},
	}
end

Options.LR_BackTopics = BackTo("LR_Topics")
Options.LR_BackMore = BackTo("LR_Topics2")
Options.LR_BackOld = BackTo("LR_Topics3")
Options.LR_BackPlaces = BackTo("LR_Places")

Options.LR_Leave = {
	Label = "Back",
	Next = "Talk",
	Player = { "That's enough of dark talk.", "I'll think about that." },
	Replies = {
		{ Text = "Please do, {Sir}. And be careful.", When = { Nature = Shy } },
		{ Text = "Come back when you hear something new!", When = { Nature = Gossip } },
		{ Text = "Do.", When = { Nature = Stoic } },
		{ Text = "Think fast. The times don't wait.", When = { Nature = Bold } },
	},
}

Options.LR_Leave2 = {
	Label = "Back",
	Next = "Talk",
	Player = { "Thanks. I'll look around.", "Good to know. Thank you." },
	Replies = {
		{ Text = "Enjoy Mibu, {Sir}. While it's daylight.", When = { Nature = Shy } },
		{ Text = "Tell them {N} sent you!", When = { Nature = Gossip } },
		{ Text = "Mm. Good walk.", When = { Nature = Stoic } },
		{ Text = "You won't be sorry.", When = { Nature = Bold } },
	},
}

-- The way into the topics, from the Talk menu

Options.LR_Talk = {
	Label = "Strange times",
	Show = { Standing = Civil, Attitude = Calm },
	Next = "LR_Topics",
	Player = {
		"Strange times, they say. Is it so here?",
		"I hear odd things about Mibu.",
		"Have strange things happened here lately?",
	},
	Replies = {
		{ Text = "You've heard, then? Please, keep your voice down...", When = { Nature = Coward } },
		{ Text = "I... I try not to think of it. But ask, {Sir}.", When = { Nature = Timid } },
		{ Text = "We have a good life here, {Sir}. It's only that... things happen.", When = { Nature = Meek } },
		{ Text = "Strange? Sit down, {Sir}. Where do I even begin?", When = { Nature = Gossip } },
		{ Text = "Stranger every year.", When = { Nature = Stoic } },
		{ Text = "Mibu is the finest town in the land. That's why it draws trouble.", When = { Nature = Proud } },
		{ Text = "Strange, yes. I say face it with open eyes. What did you hear?", When = { Nature = Brave } },
		{ Text = "The Doshin has it in hand, {Sir}. But ask.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_More = {
	Label = "What else is odd?",
	Next = "LR_Topics2",
	Player = { "Is that all that's strange here?", "Is that all?" },
	Replies = {
		{ Text = "Is that not enough, {Sir}?", When = { Nature = Shy } },
		{ Text = "All? Ha! I've barely started.", When = { Nature = Gossip } },
		{ Text = "No.", When = { Nature = Stoic } },
		{ Text = "Far from it. You have a strong stomach, I hope.", When = { Nature = Bold } },
	},
}

Options.LR_Older = {
	Label = "Older stories?",
	Next = "LR_Topics3",
	Player = { "Any older stories in this town?", "Tell me of something less grim." },
	Replies = {
		{ Text = "Those I can tell without shaking.", When = { Nature = Shy } },
		{ Text = "Oh, plenty. Pick one!", When = { Nature = Gossip } },
		{ Text = "A few.", When = { Nature = Stoic } },
		{ Text = "A town like this has nothing but stories.", When = { Nature = Bold } },
	},
}

-- Lord Oda: what this NPC makes of him, for life (Facts.Opinions.Lord)

Options.LR_Oda = {
	Label = "Lord Oda",
	Action = "Opinion",
	Topic = "Lord",
	Next = "LR_OdaNode",
	Player = { "What do you make of Lord Oda?", "Is Oda Nobunaga a good lord?", "Tell me of the man in the castle." },
	Replies = { "He is our lord, {Sir}. What more is there to say?" },
}

Options.LR_OdaWhere = {
	Label = "Where is he now?",
	Next = "LR_OdaNode2",
	Player = { "When did anyone last see him?", "Why doesn't he come out of the castle?" },
	Replies = {
		{ Text = "Lord Oda is tired today, {Sir}. He receives no one.", When = { Role = Guard, Nature = AnyNature }, More = { "...Yes. Today as well." } },
		{ Text = "Lord Oda is unwell. That is what I was told to say, and I say it.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "I miss seeing him among us, {Sir}. But he must be ill, ever since... that.", When = { Role = Guard, Nature = AnyNature }, Next = "LR_OdaThatNode" },
		{ Text = "He used to ride through the market. Then came... that. He must be ill. We understand.", When = { Role = Guard, Nature = AnyNature }, Next = "LR_OdaThatNode" },
		{ Text = "Not since the summer of 1592, {Sir}. I was selling dumplings. He looked right at me.", When = { Role = Villager, Nature = Gossip } },
		{ Text = "They say he's ill. They always say he's ill. I'm afraid to ask of what.", When = { Role = Villager, Nature = Coward } },
		{ Text = "N-nobody has seen him in years, {Sir}. I leave flowers at the gate.", When = { Role = Villager, Nature = Timid } },
		{ Text = "He's tired, the nobles say. A man that great has earned some rest... hasn't he?", When = { Role = Villager, Nature = Meek } },
		{ Text = "In the castle. Since 1592.", When = { Role = Villager, Nature = Stoic } },
		{ Text = "A lord doesn't answer to dumpling sellers. He'll show himself when he pleases.", When = { Role = Villager, Nature = Proud } },
		{ Text = "Hiding! We pay, we bow, and we get a door. I'd like to hear it from his own mouth.", When = { Role = Villager, Nature = Brave } },
	},
}

-- The guards let slip that something happened, and never say what.
Options.LR_OdaThat = {
	Label = "Since what?",
	Next = "LR_OdaNode2",
	Player = { "Since what?", "What do you mean by 'that'?" },
	Replies = {
		{ Text = "We all go through troubles in life, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "*looks away* Everyone has troubles in this life, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "Troubles come to all of us in life. Leave it there, swordsman.", When = { Nature = { "Stoic", "Proud", "Brave" } } },
	},
}

Options.LR_OdaLong = {
	Label = "He's ruled so long",
	Next = "LR_OdaNode2",
	Player = { "Hasn't he ruled for a very long time?", "Most lords don't last half as long." },
	Replies = {
		{ Text = "Shh! People notice. People who say so out loud are noticed too.", When = { Nature = Coward } },
		{ Text = "I... yes. My mother says the same. Then she shuts the door.", When = { Nature = Timid } },
		{ Text = "A blessing, surely, {Sir}. We should be grateful. Shouldn't we?", When = { Nature = Meek } },
		{ Text = "I counted on my fingers once. Then I ran out of fingers and stopped counting.", When = { Nature = Gossip } },
		{ Text = "...I've thought so too.", When = { Nature = Stoic } },
		{ Text = "Betrayed in 1582, and he walked out of the fire. Such men don't wear out.", When = { Nature = Proud } },
		{ Text = "Long enough that nobody remembers how to say no to him.", When = { Nature = Brave } },
		{ Text = "I serve him, swordsman. I don't count his years.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_OdaPraise = {
	Label = "A great man",
	Trust = 2,
	Mood = 2,
	Clears = { "LR_OdaInsult" },
	Next = "LR_Topics",
	Player = { "He united the whole country. No small thing.", "Without him there'd still be war." },
	Replies = {
		{ Text = "Yes! No more armies on the road. I sleep because of him. Mostly.", When = { Nature = Shy } },
		{ Text = "And he chose Mibu! Of all the places in the world, our little Mibu!", When = { Nature = Gossip } },
		{ Text = "He ended the wars. I'll give him that.", When = { Nature = Stoic } },
		{ Text = "Well said, {Sir}. There's no man better fit to rule.", When = { Nature = Proud } },
		{ Text = "I'd have followed that man into any battle. That man, I mean. Not a closed door.", When = { Role = Villager, Nature = Brave } },
		{ Text = "Good to hear it from a traveller. I'll pass it on at the post.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_OdaInsult = {
	Label = "Maybe he's dead",
	Sets = { "LR_OdaInsult@1200" },
	Mood = -4,
	Next = "LR_Topics",
	NextWhenUpset = "Tense",
	Player = { "Maybe he's dead, and nobody dares to tell you.", "A lord nobody sees? Perhaps there's no lord." },
	Replies = {
		{ Text = "Don't! Don't say that, not even whispering! They'd take both of us!", When = { Nature = Coward } },
		{ Text = "*looks at the castle* ...Please don't say that.", When = { Nature = Timid } },
		{ Text = "Oh, {Sir}. Then who has been signing the orders?", When = { Nature = Meek } },
		{ Text = "*leans in* You're the third to say so this month. I didn't hear it from you.", When = { Nature = Gossip } },
		{ Text = "Someone lights the lamps up there.", When = { Nature = Stoic } },
		{ Text = "Mind your tongue. That man built the ground you stand on.", When = { Nature = Proud }, Next = "LR_OdaAmends" },
		{ Text = "Ha! Say it louder at the castle gate. I'll come and watch.", When = { Nature = Brave } },
		{ Text = "Careful, swordsman. I didn't hear that. I won't fail to hear it twice.", When = { Role = Guard, Nature = AnyNature }, Next = "LR_OdaAmends" },
	},
}

Options.LR_OdaSorry = {
	Label = "I meant no offense",
	Trust = 1,
	Mood = 3,
	Clears = { "LR_OdaInsult" },
	Next = "LR_Topics",
	Player = { "I meant no offense. I'm new here.", "Forgive me. Careless words." },
	Replies = {
		{ Text = "Then learn quickly. Words travel uphill in this town.", When = { Nature = AnyNature } },
		{ Text = "Forgiven. We're all on edge, truth be told.", When = { Nature = AnyNature } },
	},
}

Options.LR_OdaStand = {
	Label = "I'll say what I like",
	Mood = -6,
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "I say what I think.", "If he minds, let him come down and tell me." },
	Replies = {
		{ Text = "Then say it far from me.", When = { Nature = AnyNature } },
		{ Text = "Bold. The bold ones never stay long in Mibu.", When = { Nature = AnyNature } },
		{ Text = "One day that mouth will need more than a sword to save it.", When = { Role = Guard, Nature = AnyNature } },
	},
}

-- The hyakki yagyo: the last night of the tenth month

Options.LR_Night = {
	Label = "The hyakki yagyo",
	Next = "LR_NightNode",
	Player = { "What is this hyakki yagyo?", "They speak of a night of yokai.", "What happens at the hyakki yagyo?" },
	Replies = {
		{ Text = "Don't say it so loud! One night a year the gate of hell opens. One is already too many.", When = { Role = Villager, Nature = Coward }, More = { "I nail my door shut at noon." } },
		{ Text = "The l-last night of the tenth month. They come out. All of them.", When = { Role = Villager, Nature = Timid }, More = { "We put on our masks, blow out the lamp and hold hands until dawn." } },
		{ Text = "Once a year the gate of hell opens, {Sir}, and yokai walk our streets.", When = { Role = Villager, Nature = Meek }, More = { "We stay in and we pray. Travellers without a roof... we find them in the morning." } },
		{ Text = "You don't know?! One night a year, a parade of monsters, right down this street!", When = { Role = Villager, Nature = Gossip }, More = { "Houses broken, people dragged off. And more of them each year. I count from the attic." } },
		{ Text = "One night. The gate of hell opens. Stay inside.", When = { Role = Villager, Nature = Stoic } },
		{ Text = "The night hell opens. My house has stood through every one of them.", When = { Role = Villager, Nature = Proud }, More = { "Good doors, good masks, and nobody foolish enough to look outside." } },
		{ Text = "The one night a year hell comes to visit. I've looked out. Once.", When = { Role = Villager, Nature = Brave }, More = { "A thing with no face looked back. I haven't opened that shutter since." } },
		{ Text = "The night the Shinsengumi were made for, {Sir}. Hell opens, and they hold the streets.", When = { Role = Guard, Nature = AnyNature }, More = { "We get everyone indoors. Then we stand behind the wolves and hope." } },
		{ Text = "Every year there are more of them. Last year we ran out of arrows before midnight.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "You swore you'd stand in the street that night. I haven't forgotten, {Sir}.", When = { Flag = "LR_NightBoast" } },
	},
}

Options.LR_NightYears = {
	Label = "More every year?",
	Show = { Role = Guard },
	Next = "LR_NightNode",
	Player = { "Are there really more yokai each year?", "Is it getting worse?" },
	Replies = {
		{ Text = "Every year, {Sir}. It used to be one night. Now the reports come in spring.", When = { Nature = AnyNature } },
		{ Text = "My first year, we heard of two or three. Now I run out of paper.", When = { Nature = AnyNature } },
		{ Text = "More yokai each year, and the same number of us. You do the sum.", When = { Nature = { "Stoic", "Proud", "Brave" } } },
	},
}

Options.LR_NightMask = {
	Label = "Why the masks?",
	Trust = 1,
	Sets = { "LR_KnowsMasks" },
	Next = "LR_NightNode",
	Player = { "Why does everyone keep a mask?", "What good is a mask against yokai?" },
	Replies = {
		{ Text = "A yokai mask confuses them. They take you for one of their own, if you're lucky.", When = { Nature = AnyNature } },
		{ Text = "Wear a yokai's face and they may walk right past. May, {Sir}. Not will.", When = { Nature = AnyNature } },
		{ Text = "Mine is an oni. I made the teeth myself. It frightens me too.", When = { Nature = Shy } },
		{ Text = "{Someone} wore a rabbit mask one year. A rabbit! We still don't know how he lived.", When = { Nature = Gossip } },
		{ Text = "They look at the face, not the feet. Keep the mask on and don't run.", When = { Nature = { "Stoic", "Proud", "Brave" } } },
		{ Text = "Caught outside? Mask on, walk slowly, and find one of us.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_NightGood = {
	Label = "Are all yokai evil?",
	Action = "Opinion",
	Topic = "Yokai",
	Next = "LR_NightNode",
	Player = { "Are they all evil?", "Is there no such thing as a good yokai?" },
	Replies = { "Not all, they say. I would not like to be the one who checks." },
}

Options.LR_NightBoast = {
	Label = "I'll face them",
	Show = { NoFlag = "LR_NightBoast" },
	Sets = { "LR_NightBoast" },
	Trust = 1,
	Next = "LR_Topics",
	Player = { "When that night comes, I'll be in the street.", "Let them come. I have a sword." },
	Replies = {
		{ Text = "You'd... for us? Then at least take a mask, {Sir}. Please.", When = { Nature = Shy } },
		{ Text = "Out there? On purpose?! Oh, wait until everyone hears this!", When = { Nature = Gossip } },
		{ Text = "Others said that. Good men.", When = { Nature = Stoic } },
		{ Text = "Bold words. I'll look for you through the shutter, {Sir}.", When = { Role = Villager, Nature = Proud } },
		{ Text = "Ha! Then knock on my door on the way. I may come too.", When = { Role = Villager, Nature = Brave } },
		{ Text = "We never have enough blades that night. I'll hold you to that, swordsman.", When = { Role = Guard, Nature = AnyNature } },
	},
}

-- The Shinsengumi, as the guards see them

Options.LR_Shinsengumi = {
	Label = "The Shinsengumi",
	Show = { Role = Guard },
	Next = "LR_ShinNode",
	Player = { "What do you make of the Shinsengumi?", "Are the Shinsengumi as good as they say?" },
	Replies = {
		{ Text = "Lord Oda's idea, {Sir}, and a blessing. On the night of the yokai, they save us all.", When = { Nature = AnyNature } },
		{ Text = "Perfect warriors, {Sir}. If it crawls out of hell, they know where to cut it.", When = { Nature = AnyNature } },
		{ Text = "We handle thieves and drunks. What walks in the hyakki yagyo is theirs. Thank the kami.", When = { Nature = AnyNature } },
	},
}

Options.LR_ShinWolves = {
	Label = "The wolves of Mibu?",
	Next = "LR_ShinNode",
	Player = { "Why 'the wolves of Mibu'?", "I've heard of the wolves of Mibu." },
	Replies = {
		{ Text = "That's them. I've seen the wolves fight, {Sir}. As if they weren't even of this time.", When = { Nature = AnyNature } },
		{ Text = "So good that people say they don't belong to this time. I've seen them. I believe it.", When = { Nature = AnyNature } },
		{ Text = "D-don't laugh, {Sir}. Watching them is like watching another age.", When = { Nature = Shy } },
	},
}

Options.LR_ShinDoshin = {
	Label = "And the Doshin?",
	Next = "LR_ShinNode",
	Player = { "Then what do the Doshin do?", "And you? Where do the Doshin stand?" },
	Replies = {
		{ Text = "Thieves, brawls, lost children. Every other night of the year is ours.", When = { Nature = AnyNature } },
		{ Text = "We keep the peace, {Sir}. They keep hell out. I know which work I prefer.", When = { Nature = AnyNature } },
	},
}

-- The Sect of Discernment: the guards know only what its people say, and that they are best avoided

Options.LR_Sect = {
	Label = "Who should I avoid?",
	Show = { Role = Guard },
	Next = "LR_SectNode",
	Player = { "Is there anyone I should watch out for?", "Who's dangerous around here?" },
	Replies = {
		{
			Text = "There's a sect, {Sir}. The Sect of Discernment, they call themselves.",
			When = { Nature = AnyNature },
			More = { "Be careful with them." },
		},
		{
			Text = "Bandits I understand. It's the Sect of Discernment I don't.",
			When = { Nature = AnyNature },
			More = { "If you meet them, {Sir}, keep walking." },
		},
	},
}

Options.LR_SectBelieve = {
	Label = "What do they believe?",
	Next = "LR_SectNode",
	Player = { "What do they want?", "What do they believe in?" },
	Replies = {
		{
			Text = "We don't know much. They speak of some being that 'lets you see beyond'.",
			When = { Nature = AnyNature },
			More = { "And they say we need to 'listen more'. Listen to what, they don't say." },
		},
		{
			Text = "'Listen more', they tell everyone. There's a being, it seems, that 'lets you see beyond'.",
			When = { Nature = AnyNature },
			More = { "That's all we have, {Sir}. I'd rather not learn the rest." },
		},
	},
}

Options.LR_SectWhere = {
	Label = "Where are they?",
	Next = "LR_SectNode",
	Player = { "Where would I run into them?", "Where do they gather?" },
	Replies = {
		{ Text = "They wander the forests, {Sir}. But there are some of them everywhere.", When = { Nature = AnyNature } },
		{ Text = "The forests, mostly. Mostly. They could be anywhere, and that's what I don't like.", When = { Nature = AnyNature } },
	},
}

Options.LR_SectMeet = {
	Label = "I'd like to meet them",
	Next = "LR_SectNode",
	Player = { "I'd like to hear them out.", "Maybe I should talk to one." },
	Replies = {
		{ Text = "Don't go near them. They're mad, {Sir}, and they may be dangerous.", When = { Nature = AnyNature } },
		{ Text = "No. Whatever they say, stay away from them. Mad people with a cause are the worst kind.", When = { Nature = AnyNature } },
	},
}

-- The corrupted

Options.LR_Corrupted = {
	Label = "The corrupted",
	Next = "LR_CorruptedNode",
	Player = { "Who are the corrupted?", "I heard people here turn into demons.", "What is this about corrupted people?" },
	Replies = {
		{ Text = "In the middle of the day, {Sir}! He was buying radishes! And then he wasn't... he.", When = { Nature = Coward } },
		{ Text = "It was someone I greeted every morning. I don't want to say the name.", When = { Nature = Timid } },
		{ Text = "Good people, {Sir}. One day they turn, in plain daylight. The Doshin ends it.", When = { Nature = Meek } },
		{ Text = "It started a few years ago. A person, then a demon, just like that! In the sun!", When = { Nature = Gossip } },
		{ Text = "People who turn. In daylight. Nobody knows why.", When = { Nature = Stoic } },
		{ Text = "Demons. They wear a neighbour's face until the day they don't.", When = { Nature = Proud } },
		{ Text = "I held one down once until the guards came. He was crying. That's what I remember.", When = { Role = Villager, Nature = Brave } },
		{ Text = "We put them down, {Sir}. It's our duty. I knew two of them by name.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "It's fast. A scream, then claws. If you see it start, clear the street and call us.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "They're extremely dangerous, {Sir}. They can become creatures at any moment.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_CorruptedSigns = {
	Label = "How do I spot one?",
	Show = { Role = Guard },
	Next = "LR_CorruptedNode",
	Player = { "How do I tell who is corrupted?", "Are there any signs?" },
	Replies = {
		{
			Text = "Look at the eye, {Sir}. And the right hand, the right arm. Anything strange there.",
			When = { Nature = AnyNature },
			More = { "If you see it, call us or tell one of the Shinsengumi. At once." },
		},
		{
			Text = "Something wrong with an eye. Or with the right hand, or the arm.",
			When = { Nature = AnyNature },
			More = { "Don't deal with it alone. Find the Doshin or the Shinsengumi, immediately." },
		},
	},
}

Options.LR_CorruptedWhy = {
	Label = "Why does it happen?",
	Next = "LR_CorruptedNode",
	Player = { "Does anyone know why?", "What makes a person turn?" },
	Replies = {
		{ Text = "Nobody knows, {Sir}. Priest {Priest} prays. Doctor {Doctor} shakes his head.", When = { Nature = AnyNature } },
		{ Text = "I wash my hands in salt water every day. It may not help. It's all I have.", When = { Nature = Shy } },
		{ Text = "Bad water, bad blood, a curse. I've heard nine answers and believed all nine.", When = { Nature = Gossip } },
		{ Text = "If I knew, I'd sleep.", When = { Nature = Stoic } },
		{ Text = "Nobody can say. And that's worse than the claws, if you ask me.", When = { Nature = Bold } },
		{ Text = "The captains don't tell us why. I don't think they know either.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_CorruptedAlways = {
	Label = "Always demons?",
	Next = "LR_CorruptedNode2",
	Player = { "Perhaps they were demons all along.", "Maybe they were only hiding among you." },
	Replies = {
		{ Text = "Then... anyone could be. You could be. *steps back*", When = { Nature = Coward } },
		{ Text = "No. She taught me how to sew. She wasn't... no.", When = { Nature = Timid } },
		{ Text = "Some say so, {Sir}. It's easier to believe that. For the ones who stay.", When = { Nature = Meek } },
		{ Text = "That's what half the well says! The other half is related to them.", When = { Nature = Gossip } },
		{ Text = "I ate with one for ten years. He was a man.", When = { Nature = Stoic } },
		{ Text = "Of course they were. Decent people don't simply turn.", When = { Nature = Proud } },
		{ Text = "I looked one in the eyes. There was a person in there, begging.", When = { Nature = Brave } },
		{ Text = "It helps to think so, when it's your blade.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_CorruptedKind = {
	Label = "They were people",
	Bond = 3,
	Mood = 3,
	Next = "LR_Topics2",
	Player = { "They were people. They should be mourned as people.", "Someone ought to remember their names." },
	Replies = {
		{ Text = "...Thank you, {Sir}. Nobody says that out loud.", When = { Nature = Shy } },
		{ Text = "*quietly, for once* I have a list. Of the names. I never showed it to anyone.", When = { Nature = Gossip } },
		{ Text = "*bows his head a little* Yes.", When = { Nature = Stoic, Gender = { "Male" } } },
		{ Text = "*bows her head a little* Yes.", When = { Nature = Stoic, Gender = { "Female" } } },
		{ Text = "Hm. Perhaps I spoke too quickly before.", When = { Nature = Proud } },
		{ Text = "I'll drink to their names tonight. You should too.", When = { Nature = Brave } },
		{ Text = "I light a stick of incense for each one. Don't tell the others at the post.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_CorruptedCold = {
	Label = "Better cut early",
	Mood = -3,
	Next = "LR_Topics2",
	Player = { "Then best to cut them down early.", "One stroke, before they finish turning." },
	Replies = {
		{ Text = "Y-you'd do it to me too, wouldn't you?", When = { Nature = Shy } },
		{ Text = "Remind me never to sneeze near you, {Sir}.", When = { Nature = Gossip } },
		{ Text = "Easy to say. Until it's your brother.", When = { Nature = Stoic } },
		{ Text = "Hard words. Not wrong ones.", When = { Nature = Proud } },
		{ Text = "Maybe. But I'd call the name once first. Just once.", When = { Nature = Brave } },
		{ Text = "That's the order, swordsman. It doesn't make it lighter.", When = { Role = Guard, Nature = AnyNature } },
	},
}

-- The missing

Options.LR_Missing = {
	Label = "The missing",
	Next = "LR_MissingNode",
	Player = { "People have gone missing, I hear.", "Who are the missing?", "Do many people vanish here?" },
	Replies = {
		{ Text = "Workers, travellers, farmers... they go out and they don't come back, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "Three this season that I know of. I've stopped going out for firewood alone.", When = { Role = Villager, Nature = Shy } },
		{ Text = "A porter, two field hands and a man who sold brushes. And that's only this month!", When = { Nature = Gossip } },
		{ Text = "More each year. No bodies.", When = { Nature = Stoic } },
		{ Text = "People who had every reason to stay. A man doesn't leave his tools behind.", When = { Nature = Bold } },
		{ Text = "We search, {Sir}. We find a sandal, a bundle, a cold fire. Never them.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "You said you'd keep your eyes open. Bless you. There's one more gone since.", When = { Flag = "LR_Promise", Role = Villager } },
	},
}

Options.LR_MissingPromise = {
	Label = "I'll look for them",
	Show = { NoFlag = "LR_Promise" },
	Sets = { "LR_Promise" },
	Bond = 4,
	Mood = 4,
	Next = "LR_Topics2",
	Player = { "I travel a lot. I'll keep my eyes open.", "If I find any trace, you'll be told." },
	Replies = {
		{ Text = "You would? Truly? I'll tell the families. It's something to hold on to.", When = { Nature = Shy } },
		{ Text = "I'll give you every name and every face. Listen well!", When = { Nature = Gossip }, More = { "The brush seller has a crooked nose. The porter hums. Always the same song." } },
		{ Text = "Good. Few would bother.", When = { Nature = Stoic } },
		{ Text = "A traveller with honour. I had begun to think there were none.", When = { Nature = Proud } },
		{ Text = "That's the spirit. Two pairs of eyes beat one.", When = { Nature = Brave } },
		{ Text = "Bring anything you find to the post. Even a sandal.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_MissingTrust = {
	Label = "And the guards?",
	Show = { Role = Villager },
	Next = "LR_MissingNode",
	Player = { "What does the Doshin do about it?", "Do you trust the guards to find them?" },
	Replies = {
		{ Text = "They keep us safe, {Sir}. If I stopped believing that, I couldn't step outside.", When = { Nature = Shy } },
		{ Text = "They do what they can. And Okita of the Shinsengumi always asks how we are. Always!", When = { Nature = Gossip } },
		{ Text = "I trust them. They bleed for us.", When = { Nature = Stoic } },
		{ Text = "The finest force in the country. If they can't find them, nobody can.", When = { Nature = Proud } },
		{ Text = "I trust them. I'd trust them more if someone in the castle listened to them.", When = { Nature = Brave } },
	},
}

Options.LR_MissingRan = {
	Label = "Maybe they ran off",
	Mood = -2,
	Next = "LR_MissingNode",
	Player = { "Perhaps they simply left.", "People run from debts all the time." },
	Replies = {
		{ Text = "I hoped so too, {Sir}. For a while.", When = { Nature = Shy } },
		{ Text = "One, maybe. The one with two wives. But the others?", When = { Nature = Gossip } },
		{ Text = "Without shoes?", When = { Nature = Stoic } },
		{ Text = "You didn't know them. Don't speak as if you did.", When = { Nature = Bold } },
		{ Text = "I'd like that report better, {Sir}. It isn't the one I write.", When = { Role = Guard, Nature = AnyNature } },
	},
}

-- Date Masamune

Options.LR_Masamune = {
	Label = "Date Masamune",
	Action = "Opinion",
	Topic = "Masamune",
	Next = "LR_MasamuneNode",
	Player = { "Who is Date Masamune?", "Lord Oda's greatest warrior. Is he here?" },
	Replies = { "Lord Oda's greatest warrior, {Sir}. We used to see him in town. Not any more." },
}

Options.LR_MasamuneWhy = {
	Label = "What happened?",
	Next = "LR_MasamuneNode",
	Player = { "Why did he shut himself away?", "What changed him?" },
	Replies = {
		{ Text = "I don't know, {Sir}. I only know he stopped smiling before he stopped coming.", When = { Nature = Shy } },
		{ Text = "Love, illness, a curse, a quarrel with Lord Oda! Choose one. I change every week.", When = { Nature = Gossip } },
		{ Text = "He never said. He looked tired.", When = { Nature = Stoic } },
		{ Text = "A warrior's reasons are his own. He'll be back.", When = { Nature = Proud } },
		{ Text = "Something in that castle. That's all I'll say, and I'll say it to anyone.", When = { Nature = Brave } },
		{ Text = "I used to salute him every morning. Now I salute a closed gate.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "He has lost more than I can count, these last years. That must be it, {Sir}.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_MasamuneFriend = {
	Label = "Does he see no one?",
	Next = "LR_MasamuneNode",
	Player = { "Is there nobody he speaks to?", "Who still sees him?" },
	Replies = {
		{ Text = "Only Katakura, his best friend. If Katakura can't reach him, nobody can.", When = { Nature = AnyNature } },
		{ Text = "Katakura goes up to the castle and comes back down, {Sir}. And says nothing.", When = { Nature = AnyNature } },
		{ Text = "Katakura. I asked him once how Masamune was. He bought me a drink and changed the subject.", When = { Nature = { "Gossip", "Brave" } } },
	},
}

Options.LR_MasamuneDuel = {
	Label = "Is he that strong?",
	Show = { Role = Guard },
	Next = "LR_MasamuneNode",
	Player = { "Is he really that strong?", "I'm looking for a worthy opponent." },
	Replies = {
		{ Text = "If it's a great duel you want, {Sir}, Date is the opponent you're looking for.", When = { Nature = AnyNature } },
		{ Text = "The strongest warrior Lord Oda has. You won't find a better duel, {Sir}. Or a harder one.", When = { Nature = AnyNature } },
	},
}

-- The stones and the painter

Options.LR_Stones = {
	Label = "The dosojin stones",
	Action = "Opinion",
	Topic = "Stones",
	Next = "LR_StonesNode",
	Player = { "What are those old carved stones?", "Who put up the dosojin stones?" },
	Replies = { "Old road stones, {Sir}. They bless the way. Nobody reads them any more." },
}

Options.LR_StonesRead = {
	Label = "What do they say?",
	Next = "LR_StonesNode",
	Player = { "Can anyone read the writing?", "What language is that?" },
	Replies = {
		{ Text = "Nobody I know. Only that they're dedicated to Dosojin, whoever carved them.", When = { Nature = AnyNature } },
		{ Text = "It isn't ours, {Sir}. Priest {Priest} says it isn't Chinese either.", When = { Nature = AnyNature } },
		{ Text = "Ask the oldest people in town. They know more than they let on.", When = { Nature = { "Gossip", "Stoic", "Meek" } } },
	},
}

Options.LR_StonesBow = {
	Label = "I'll greet them",
	Trust = 2,
	Next = "LR_Topics3",
	Player = { "I'll bow to the next one I pass.", "It costs nothing to show respect." },
	Replies = {
		{ Text = "That's kind. My grandmother would have liked you.", When = { Nature = Shy } },
		{ Text = "Do, and tell me if it bows back!", When = { Nature = Gossip } },
		{ Text = "Good habit.", When = { Nature = Stoic } },
		{ Text = "Hm. They've stood longer than any of us. It's only proper.", When = { Nature = Bold } },
	},
}

Options.LR_Hokusai = {
	Label = "Hokusai the painter",
	Next = "LR_HokusaiNode",
	Player = { "A painter named Hokusai lived here?", "I hear a famous painter worked for Lord Oda." },
	Replies = {
		{ Text = "Old Hokusai! He gave me a painting of a wave. I'm afraid to hang it. It looks wet.", When = { Nature = Coward } },
		{ Text = "He painted my cat. He asked its permission first. He was... nice.", When = { Nature = Timid } },
		{ Text = "He came to visit, and Lord Oda kept him, {Sir}. He gave his pictures away to us.", When = { Nature = Meek } },
		{ Text = "Katsushika Hokusai! In my kitchen! He drew on the wall because he had no paper!", When = { Nature = Gossip } },
		{ Text = "Good painter. Quiet. Then gone.", When = { Nature = Stoic } },
		{ Text = "I own a Hokusai, {Sir}. Not many can say so. In Mibu, about forty.", When = { Nature = Proud } },
		{ Text = "He painted things nobody has seen. I asked where he saw them. He only laughed.", When = { Nature = Brave } },
		{ Text = "He'd sketch us on patrol. Made us all taller. Good man.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_HokusaiGone = {
	Label = "Where is he now?",
	Next = "LR_HokusaiNode",
	Player = { "What became of him?", "Did he leave?" },
	Replies = {
		{ Text = "Back to his home town, we think. He didn't say goodbye.", When = { Nature = AnyNature } },
		{ Text = "Home, I suppose. Odd, though. He left his brushes at the inn.", When = { Nature = { "Gossip", "Stoic", "Brave" } } },
		{ Text = "He went home, {Sir}. Everyone says so. So it must be true.", When = { Nature = Shy } },
	},
}

Options.LR_HokusaiIdeas = {
	Label = "Where did he get ideas?",
	Next = "LR_HokusaiNode",
	Player = { "Where did his ideas come from?", "What did he paint?" },
	Replies = {
		{ Text = "Nobody knows. He'd stare at an empty road for an hour, then paint what wasn't there.", When = { Nature = AnyNature } },
		{ Text = "Mountains, waves, and yokai with such kind faces. You'd think they had sat for him.", When = { Nature = AnyNature } },
	},
}

-- Where to go in Mibu

Options.LR_Recommend = {
	Label = "Any good places?",
	Show = { Standing = Civil, Attitude = Calm },
	Next = "LR_Places",
	Player = { "Where should a traveller go in Mibu?", "Any place you'd recommend?", "I'm new here. What's worth a visit?" },
	Replies = {
		{ Text = "Somewhere indoors, {Sir}. Before dark. What do you need?", When = { Nature = Coward } },
		{ Text = "Oh! I know a few. What are you looking for?", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "You've come to the right person! Hungry? Badly dressed? Bleeding?", When = { Nature = Gossip } },
		{ Text = "Depends what you need.", When = { Nature = Stoic } },
		{ Text = "Mibu has the best of everything. Name it.", When = { Nature = Proud } },
		{ Text = "Eat, drink, get a decent coat. In that order. Where shall we start?", When = { Nature = Brave } },
	},
}

Options.LR_Eat = {
	Label = "Food and drink",
	Trust = 1,
	Next = "LR_EatNode",
	Player = { "Where can I eat and drink?", "I'm hungry. Where do I go?" },
	Replies = {
		{ Text = "The Naginata, {Sir}. Warm sake, loud company, and nobody asks for your name.", When = { Nature = AnyNature } },
		{ Text = "The Naginata bar. If the stool wobbles, it's a good stool. It means people sit there.", When = { Nature = AnyNature } },
		{ Text = "The Naginata! Sit near the back and you'll hear everything. I do.", When = { Nature = Gossip } },
		{ Text = "The meat stall. Follow the smoke.", When = { Nature = Stoic } },
		{ Text = "The Naginata, of course. Date Masamune himself used to drink there.", When = { Nature = Bold } },
		{ Text = "The meat stall, {Sir}. One skewer and a night watch feels half as long.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_EatFish = {
	Label = "And good fish?",
	Trust = 1,
	Next = "LR_EatNode",
	Player = { "Who sells the best fish?", "I'd rather have fish." },
	Replies = {
		{ Text = "Kaigan. The freshest in the region. Some of it still objects to being sold.", When = { Nature = AnyNature } },
		{ Text = "Kaigan's stall. His father Kawashiri taught him: a good man and a good fisherman.", When = { Nature = AnyNature } },
		{ Text = "Kaigan. If you meet his father Kawashiri by the sea, give him our greetings.", When = { Nature = AnyNature } },
	},
}

Options.LR_EatMeat = {
	Label = "And meat?",
	Trust = 1,
	Next = "LR_EatNode",
	Player = { "Is there any meat to be had?", "I need something heavier than rice." },
	Replies = {
		{ Text = "The meat stall. The priest pretends not to smell it. He walks past very slowly.", When = { Nature = AnyNature } },
		{ Text = "The meat stall, {Sir}. Go early. By dusk only bones are left.", When = { Nature = AnyNature } },
	},
}

Options.LR_Shop = {
	Label = "Clothes and jewels",
	Trust = 1,
	Next = "LR_ShopNode",
	Player = { "Where can I buy clothes? Or sell a jewel?", "Any good shops here?" },
	Replies = {
		{ Text = "Clothes: Sanada Yukimura, no one better. Jewels: Warashibe buys them.", When = { Nature = AnyNature } },
		{ Text = "Yukimura for clothes and Warashibe for trinkets. That's all you need, {Sir}.", When = { Nature = AnyNature } },
	},
}

Options.LR_ShopYukimura = {
	Label = "Why Yukimura?",
	Trust = 1,
	Next = "LR_ShopNode",
	Player = { "What's so good about Yukimura's clothes?", "Is Yukimura worth the price?" },
	Replies = {
		{ Text = "I've worn his coat for six winters. The coat looks better than I do.", When = { Nature = AnyNature } },
		{ Text = "Seams you could hang a man from. Not that anyone has tried.", When = { Nature = AnyNature } },
		{ Text = "Masamune bought all his clothes there, {Sir}. Back when he still came to town.", When = { Nature = AnyNature } },
	},
}

Options.LR_ShopWarashibe = {
	Label = "Who's Warashibe?",
	Trust = 1,
	Next = "LR_ShopNode",
	Player = { "Tell me about this Warashibe.", "Does Warashibe pay fairly?" },
	Replies = {
		{ Text = "You'll know him by the moustache. Try not to laugh. I have never managed.", When = { Nature = AnyNature } },
		{ Text = "He buys jewels and sells trinkets. The moustache comes in first, then the man.", When = { Nature = AnyNature } },
		{ Text = "A fair man, {Sir}. When he's haggling, the left side of the moustache twitches.", When = { Nature = { "Gossip", "Stoic", "Proud" } } },
	},
}

Options.LR_Heal = {
	Label = "Medicine",
	Trust = 1,
	Next = "LR_Places2",
	Player = { "Where can I find medicine?", "Who heals people around here?" },
	Replies = {
		{ Text = "Takehime's remedies, {Sir}. I've seen them put dying men back on their feet.", When = { Nature = AnyNature } },
		{ Text = "Takehime. Her medicine tastes of mud and works like a miracle.", When = { Nature = AnyNature } },
		{ Text = "Takehime cured my cough, my back and my temper. My wife sent her a fish for the last one.", When = { Gender = { "Male" }, Nature = { "Brave", "Proud", "Gossip" }, Role = Villager } },
		{ Text = "We keep a jar of Takehime's salve at the post. It's the first thing we grab.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_PlacesMore = {
	Label = "What else?",
	Next = "LR_Places2",
	Player = { "What else does Mibu have?", "Anything beyond food and shops?" },
	Replies = {
		{ Text = "A few things more, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "Mibu isn't only a market, you know.", When = { Nature = AnyNature } },
	},
}

Options.LR_PlacesRest = {
	Label = "Roads and swords",
	Next = "LR_Places3",
	Player = { "I travel, and I fight. Anything for me?", "And for a swordsman on the road?" },
	Replies = {
		{ Text = "For that too, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "I thought you might ask, with that on your hip.", When = { Nature = AnyNature } },
	},
}

Options.LR_Travel = {
	Label = "Getting around",
	Trust = 1,
	Next = "LR_Places3",
	Player = { "What's the easiest way to travel?", "My feet are tired. Any other way?" },
	Replies = {
		{ Text = "Michi's palanquin, {Sir}. Smooth as sitting at home. I slept the whole way.", When = { Nature = AnyNature } },
		{ Text = "Ask for Michi. The palanquin arrives, you arrive, and your sandals last longer.", When = { Nature = AnyNature } },
	},
}

Options.LR_Library = {
	Label = "The library",
	Trust = 1,
	Next = "LR_Places2",
	Player = { "Is there somewhere to study?", "I heard there's a library." },
	Replies = {
		{ Text = "The library, {Sir}. Good studies for anyone who wants to see the world better.", When = { Nature = AnyNature } },
		{ Text = "Go to the library. A sword opens a man. A book opens the rest.", When = { Nature = { "Stoic", "Proud", "Brave" } } },
		{ Text = "I can't read much, but I like to sit there. It smells of old thoughts.", When = { Nature = { "Timid", "Meek", "Coward" } } },
		{ Text = "The library! People leave it walking slower and frowning more. That's wisdom, I think.", When = { Nature = Gossip } },
	},
}

Options.LR_Swordsmen = {
	Label = "Great swordsmen",
	Trust = 1,
	Next = "LR_SwordsNode",
	Player = { "Who's the best with a sword here?", "Any famous swordsmen in Mibu?" },
	Replies = {
		{ Text = "Ittosai, {Sir}. You don't see the cut. You only see that it's over.", When = { Nature = AnyNature } },
		{ Text = "Ittosai. I saw him split a falling leaf. Then he split the halves.", When = { Nature = AnyNature } },
		{ Text = "Ittosai, and it isn't close. Even our captains bow first.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.LR_SwordsLegend = {
	Label = "Any legends?",
	Trust = 1,
	Next = "LR_SwordsNode",
	Player = { "Are there any legends about swordsmen?", "Tell me a story with a duel in it." },
	Replies = {
		{
			Text = "They tell of a ronin who fights with two swords, one in each hand.",
			When = { Nature = AnyNature },
			More = { "And of his great rival, whose one sword is bigger than a man.", "They say neither has ever won." },
		},
		{
			Text = "There's the ronin of two swords. Nobody knows where he sleeps.",
			When = { Nature = AnyNature },
			More = { "Only one man can match him, with a blade taller than a person.", "If you hear them, {Sir}, go round. Far round." },
		},
	},
}

Options.LR_SwordsOkita = {
	Label = "The Shinsengumi?",
	Trust = 1,
	Next = "LR_SwordsNode",
	Player = { "And the Shinsengumi? Are they any good?", "What of the Shinsengumi's fighters?" },
	Replies = {
		{ Text = "They stand between us and that night, {Sir}. I never pass one without bowing.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "Okita is the gentlest soul in town. Carried my shopping once, sword and all.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "Okita knows every child here by name. And they say no blade in the corps is faster.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "They're good because they must be. And Okita? Kinder than all of us together.", When = { Role = Guard, Nature = AnyNature } },
	},
}

-- What the player promised, boasted or said, when they talk again

Options.LR_PromiseReport = {
	Label = "About the missing",
	Show = { Flag = "LR_Promise", Standing = Known, NoFlag = "LR_Reported" },
	Sets = { "LR_Reported@1200" },
	Next = "LR_ReportNode",
	Player = { "About the missing. I've been looking.", "I haven't forgotten the missing people." },
	Replies = {
		{ Text = "And? Did you... is there anything?", When = { Nature = AnyNature } },
		{ Text = "You really did look? What did you find?", When = { Nature = AnyNature } },
	},
}

Options.LR_ReportTruth = {
	Label = "Nothing yet",
	Bond = 3,
	Next = "Chat",
	Player = { "Nothing yet. I won't lie to you.", "No trace so far. I'll keep at it." },
	Replies = {
		{ Text = "Thank you for not dressing it up. Most people do.", When = { Nature = AnyNature } },
		{ Text = "Nothing... Well. You came back to say so. That counts.", When = { Nature = AnyNature } },
	},
}

Options.LR_ReportHope = {
	Label = "They're alive (lie)",
	Mood = 6,
	Sets = { "LR_FalseHope" },
	Next = "Chat",
	Player = { "I heard some were seen alive, far from here.", "They're alive. I'm nearly sure." },
	Replies = {
		{ Text = "Alive? Alive! Oh, thank the kami. I must tell their mothers!", When = { Nature = AnyNature } },
		{ Text = "*sits down* Alive. You don't know what you've just given us, {Sir}.", When = { Nature = AnyNature } },
	},
}

-- Scenes the NPC starts

Options.LR_OpMaskHave = {
	Label = "I have one",
	Trust = 1,
	Next = "Chat",
	Player = { "I have one. Don't worry.", "I never travel without it." },
	Replies = {
		{ Text = "Good. Good! Then I'll have one less thing to dream about.", When = { Nature = AnyNature } },
		{ Text = "A traveller with sense. Keep it close.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpMaskWhy = {
	Label = "What mask?",
	Next = "LR_NightNode",
	Player = { "A mask? What for?", "Why would I need a mask?" },
	Replies = {
		{ Text = "For the hyakki yagyo! The night hell opens. Yokai spare their own faces. Sometimes.", When = { Nature = AnyNature }, Sets = { "LR_KnowsMasks" } },
		{ Text = "You really aren't from here. One night a year, {Sir}, monsters walk this street.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpMaskNo = {
	Label = "I need no mask",
	Mood = -1,
	Sets = { "LR_NightBoast" },
	Next = "Chat",
	Player = { "I need no mask. I have a sword.", "Let them see my face." },
	Replies = {
		{ Text = "The last one who said that is a name on a stone, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "Brave. We'll sweep the street in the morning, then.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpSawListen = {
	Label = "What did you see?",
	Bond = 2,
	Next = "LR_OpSawNode2",
	Player = { "Slowly. What did you see?", "Tell me. I'm listening." },
	Replies = {
		{
			Text = "Long arms. Too long. It stood by the well and it was... washing its hands.",
			When = { Nature = AnyNature },
			More = { "It isn't even the season for them! They used to come one night. One!" },
		},
		{
			Text = "A lantern, floating. No one holding it. It turned round to look at me.",
			When = { Nature = AnyNature },
			More = { "Years ago you'd see one a year. Now everybody has a story." },
		},
	},
}

Options.LR_OpSawDrunk = {
	Label = "Were you drinking?",
	Mood = -3,
	Next = "Chat",
	Player = { "Had you been drinking?", "Sake sees many things." },
	Replies = {
		{ Text = "That's what I hoped too. I'd had tea, {Sir}. Tea.", When = { Nature = AnyNature } },
		{ Text = "Laugh, then. I'll remember who laughed.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpSawGuard = {
	Label = "Tell the guards",
	Trust = 1,
	Next = "Chat",
	Player = { "Tell the Doshin. Today.", "The guards should know of this." },
	Replies = {
		{ Text = "Yes. Yes, I'll go. And if they laugh, I'll tell Okita. Okita never laughs at me.", When = { Nature = AnyNature } },
		{ Text = "You're right. Better a fool at the guardhouse than a name on the list.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpSawBrave = {
	Label = "I'll walk past there",
	Bond = 5,
	Mood = 4,
	Sets = { "LR_Checked" },
	Next = "Chat",
	Player = { "I'll walk past there tonight and look.", "Show me where. I'll check it." },
	Replies = {
		{ Text = "You'd do that? I... thank you. I might sleep tonight.", When = { Nature = AnyNature } },
		{ Text = "Take care, {Sir}. If it washes its hands, don't offer it a towel.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpRoadNothing = {
	Label = "The road was quiet",
	Trust = 1,
	Next = "Chat",
	Player = { "Nothing. The road was quiet.", "Only crows and mud." },
	Replies = {
		{ Text = "Quiet is good. Quiet is what we're paid for. Go safely.", When = { Nature = AnyNature } },
		{ Text = "Hm. Too quiet is how it starts. Keep your eyes open, swordsman.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpRoadWhy = {
	Label = "Why do you ask?",
	Next = "LR_OpRoadNode2",
	Player = { "Why? What are you looking for?", "Did something happen?" },
	Replies = {
		{ Text = "Two farmers went out for bamboo and didn't come back. That's the third pair.", When = { Nature = AnyNature } },
		{ Text = "A yokai was seen in broad daylight, and it isn't their night. I don't like it.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpRoadHelp = {
	Label = "I'll keep watch too",
	Show = { NoFlag = "LR_Promise" },
	Sets = { "LR_Promise" },
	Bond = 4,
	Next = "Chat",
	Player = { "I'll keep my eyes open for you.", "If I see anything, you'll hear of it." },
	Replies = {
		{ Text = "I'd be glad of it. We're stretched thinner than we admit.", When = { Nature = AnyNature } },
		{ Text = "Good. Ask for {N} at the guardhouse.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpRoadPass = {
	Label = "Not my concern",
	Mood = -2,
	Next = "Chat",
	Player = { "That's your work, not mine.", "I'm only passing through." },
	Replies = {
		{ Text = "So were they, swordsman.", When = { Nature = AnyNature } },
		{ Text = "True enough. Pass through quickly, then.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpSectThanks = {
	Label = "I'll be careful",
	Trust = 1,
	Next = "Chat",
	Player = { "I'll be careful. Thank you.", "Good to know. I'll keep my distance." },
	Replies = {
		{ Text = "Do. And if one of them talks to you, keep walking.", When = { Nature = AnyNature } },
		{ Text = "Good. I'd rather warn you than go looking for you.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpHopeTruth = {
	Label = "I lied",
	Bond = -6,
	Mood = -6,
	Clears = { "LR_FalseHope" },
	Next = "Chat",
	NextWhenUpset = "Tense",
	Player = { "I lied. I wanted you to have some hope.", "I had no news. I'm sorry." },
	Replies = {
		{ Text = "...I told their mothers. I looked them in the eye and I told them.", When = { Nature = AnyNature } },
		{ Text = "Then you go and tell them. No. No, I'll do it. Leave me be.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpHopeKeep = {
	Label = "Keep waiting",
	Mood = 1,
	Next = "Chat",
	Player = { "The roads are slow. Keep waiting.", "Any day now." },
	Replies = {
		{ Text = "Any day. Yes. I set out one more bowl every evening.", When = { Nature = AnyNature } },
		{ Text = "I'll tell them so. They ask me every morning, you know.", When = { Nature = AnyNature } },
	},
}

local Openers: { Dialogue.Opener } = {
	{
		Id = "LR_OpMask",
		When = { Role = Villager, Attitude = Calm },
		Chance = 0.5,
		Lines = {
			{ Text = "{Sir}! You do have a mask, don't you? A yokai mask? Tell me you do.", When = { Nature = Shy } },
			{ Text = "A traveller! And I don't see a mask on your belt. Has nobody told you?", When = { Nature = Gossip } },
			{ Text = "You carry a sword. Do you carry a mask?", When = { Nature = Stoic } },
			{ Text = "A word of advice from Mibu, {Sir}: get yourself a good yokai mask.", When = { Nature = Bold } },
		},
		Node = "LR_OpMaskNode",
	},
	{
		Id = "LR_OpSaw",
		When = { Role = Villager, Nature = { "Coward", "Timid", "Meek", "Gossip" }, Time = { "Morning", "Evening", "Night" }, Attitude = Calm },
		Chance = 0.5,
		Lines = {
			{ Text = "You! You have a sword! I saw something last night. It wasn't a person.", When = { Nature = Coward } },
			{ Text = "E-excuse me... do you believe in yokai? Because I saw... something.", When = { Nature = Timid } },
			{ Text = "Forgive me, {Sir}. I saw something by the well, and nobody will listen.", When = { Nature = Meek } },
			{ Text = "{Sir}, you must hear this! I saw one! A yokai! With my own two eyes!", When = { Nature = Gossip } },
		},
		Node = "LR_OpSawNode",
	},
	{
		Id = "LR_OpRoad",
		When = { Role = Guard, Attitude = Calm },
		Chance = 0.5,
		Lines = {
			{ Text = "You came by the road, swordsman. Did you see anything out of place?", When = { Nature = AnyNature } },
			{ Text = "A moment. Any travellers on your way here? Alone, or in a hurry?", When = { Nature = AnyNature } },
		},
		Node = "LR_OpRoadNode",
	},
	{
		Id = "LR_OpSect",
		When = { Role = Guard, Attitude = Calm },
		Chance = 0.5,
		Lines = {
			{ Text = "A warning, swordsman. In the forests, beware of the Sect of Discernment.", When = { Nature = AnyNature } },
			{ Text = "You're going out there? There's a sect in the woods, {Sir}. They're not right.", When = { Nature = Shy } },
		},
		Node = "LR_OpSectNode",
	},
	{
		Id = "LR_OpHope",
		When = { Flag = "LR_FalseHope" },
		Chance = 0.9,
		Lines = {
			{ Text = "You said they were alive, {Sir}. No one has come home. When will they?", When = { Nature = AnyNature } },
			{ Text = "{Sir}! The ones you heard about, the missing... which road were they on?", When = { Nature = AnyNature } },
		},
		Node = "LR_OpHopeNode",
	},
}

Options.LR_OpCheckedNothing = {
	Label = "Nothing was there",
	Trust = 2,
	Next = "Chat",
	Player = { "I looked. There was nothing there.", "Only wet stones. You can sleep." },
	Replies = {
		{ Text = "Nothing? Then I'll use the well again. In daylight. With company.", When = { Nature = AnyNature } },
		{ Text = "You really went. Whatever it was, it saw you coming, {Sir}.", When = { Nature = AnyNature } },
	},
}

Options.LR_OpCheckedPrints = {
	Label = "I saw wet prints",
	Bond = 3,
	Mood = -2,
	Next = "Chat",
	Player = { "Wet prints. Too long to be a man's.", "Something had been there. Keep away at night." },
	Replies = {
		{ Text = "So I wasn't mad. I don't know if that's better, {Sir}.", When = { Nature = AnyNature } },
		{ Text = "I'll tell the others to draw water at noon. All of them. Thank you.", When = { Nature = AnyNature } },
	},
}

table.insert(Openers, {
	Id = "LR_OpChecked",
	When = { Flag = "LR_Checked" },
	Chance = 0.9,
	Lines = {
		{ Text = "{Sir}! You went to look, didn't you? Was it there?", When = { Nature = AnyNature } },
		{ Text = "I've been waiting for you. The thing I saw... did you find it?", When = { Nature = AnyNature } },
	},
	Node = "LR_OpCheckedNode",
})

local Pack: Dialogue.Pack = {
	Nodes = {
		LR_Topics = { "LR_Oda", "LR_Night", "LR_More", "LR_Leave" },
		LR_Topics2 = { "LR_Corrupted", "LR_Missing", "LR_Older", "LR_Leave" },
		LR_Topics3 = { "LR_Masamune", "LR_Stones", "LR_Hokusai", "LR_Leave" },

		-- What only the guards talk about; villagers get the node of the same name without Guard.
		GuardLR_Topics = { "LR_Oda", "LR_Shinsengumi", "LR_Night", "LR_More", "LR_Leave" },
		GuardLR_Topics2 = { "LR_Corrupted", "LR_Sect", "LR_Missing", "LR_Older", "LR_Leave" },
		GuardLR_NightNode = { "LR_NightYears", "LR_NightMask", "LR_NightGood", "LR_NightBoast", "LR_BackTopics" },
		GuardLR_CorruptedNode = { "LR_CorruptedSigns", "LR_CorruptedWhy", "LR_CorruptedAlways", "LR_BackMore" },
		GuardLR_MasamuneNode = { "LR_MasamuneWhy", "LR_MasamuneFriend", "LR_MasamuneDuel", "LR_BackOld" },
		LR_ShinNode = { "LR_ShinWolves", "LR_ShinDoshin", "LR_BackTopics" },
		LR_SectNode = { "LR_SectBelieve", "LR_SectWhere", "LR_SectMeet", "LR_BackMore" },
		LR_OdaThatNode = { "LR_OdaThat", "LR_OdaPraise", "LR_BackTopics" },

		LR_OdaNode = { "LR_OdaWhere", "LR_OdaLong", "LR_OdaPraise", "LR_BackTopics" },
		LR_OdaNode2 = { "LR_OdaPraise", "LR_OdaInsult", "LR_BackTopics" },
		LR_OdaAmends = { "LR_OdaSorry", "LR_OdaStand" },
		LR_NightNode = { "LR_NightMask", "LR_NightGood", "LR_NightBoast", "LR_BackTopics" },
		LR_CorruptedNode = { "LR_CorruptedWhy", "LR_CorruptedAlways", "LR_BackMore" },
		LR_CorruptedNode2 = { "LR_CorruptedKind", "LR_CorruptedCold", "LR_BackMore" },
		LR_MissingNode = { "LR_MissingPromise", "LR_MissingTrust", "LR_MissingRan", "LR_BackMore" },
		LR_MasamuneNode = { "LR_MasamuneWhy", "LR_MasamuneFriend", "LR_BackOld" },
		LR_StonesNode = { "LR_StonesRead", "LR_StonesBow", "LR_BackOld" },
		LR_HokusaiNode = { "LR_HokusaiGone", "LR_HokusaiIdeas", "LR_BackOld" },

		LR_Places = { "LR_Eat", "LR_Shop", "LR_PlacesMore", "LR_Leave2" },
		LR_Places2 = { "LR_Heal", "LR_Library", "LR_PlacesRest", "LR_Leave2" },
		LR_Places3 = { "LR_Travel", "LR_Swordsmen", "LR_Leave2" },
		LR_EatNode = { "LR_EatFish", "LR_EatMeat", "LR_BackPlaces" },
		LR_ShopNode = { "LR_ShopYukimura", "LR_ShopWarashibe", "LR_BackPlaces" },
		LR_SwordsNode = { "LR_SwordsLegend", "LR_SwordsOkita", "LR_BackPlaces" },

		LR_ReportNode = { "LR_ReportTruth", "LR_ReportHope" },
		LR_OpMaskNode = { "LR_OpMaskHave", "LR_OpMaskWhy", "LR_OpMaskNo" },
		LR_OpSawNode = { "LR_OpSawListen", "LR_OpSawDrunk", "LR_OpSawGuard" },
		LR_OpSawNode2 = { "LR_OpSawBrave", "LR_OpSawGuard", "LR_OpSawDrunk" },
		LR_OpRoadNode = { "LR_OpRoadNothing", "LR_OpRoadWhy", "LR_OpRoadPass" },
		LR_OpRoadNode2 = { "LR_OpRoadHelp", "LR_OpRoadPass" },
		LR_OpSectNode = { "LR_SectBelieve", "LR_SectWhere", "LR_OpSectThanks" },
		LR_OpHopeNode = { "LR_OpHopeTruth", "LR_OpHopeKeep" },
		LR_OpCheckedNode = { "LR_OpCheckedNothing", "LR_OpCheckedPrints" },
	},
	Options = Options,
	Openers = Openers,
	Inject = {
		VillagerTalk = { "LR_Talk", "LR_Recommend", "LR_PromiseReport" },
		GuardTalk = { "LR_Talk", "LR_Recommend", "LR_PromiseReport" },
	},
}

return Pack
