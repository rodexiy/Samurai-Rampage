local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Small talk that never goes the same way twice. "Chat a while" (in the Talk menu) opens ST_Topics, which
-- offers up to three topics at once, one per slot, each chosen by the weather, season and hour:
--   slot 1, the sky and the season: the weather or the season now, then its festivals and food;
--   slot 2, tales and beliefs: yokai stories at night or in the rain, omens by day, then the shrine;
--   slot 3, something lighter: riddles, jokes, songs, taxes and dreams of travel.
-- Talking about a topic hides its slot's first topic for five minutes (ST_S1/ST_S2/ST_S3) and the slot
-- offers a second one. Each story, riddle and joke is told once per NPC (its ST_T*, ST_R*, ST_J* flag),
-- and which ones an NPC knows depends on its nature and trade. What the player made of them (mocking the
-- kappa, singing along, cracking a riddle...) sets flags that later replies and the Openers bring back.

type Option = Dialogue.Option
type Entry = Dialogue.Entry
type Condition = Dialogue.Condition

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
local Daytime = { "Morning", "Day" }
local Late = { "Evening", "Night" }
local Dry = { "Clear", "Snow" }
local Wet = { "Rain", "Snow" }
local Clear = { "Clear" }
local Guard = { "Guard" }
local Villager = { "Villager" }
local Growers = { "rice farmer", "silk farmer" }
local Water = { "fisherman", "ferryman" }
local Kitchen = { "cook", "teahouse maid", "tofu maker", "sake brewer" }
local Crafts = { "carpenter", "blacksmith", "cooper", "potter", "sandal maker", "umbrella maker", "lantern maker", "weaver", "seamstress" }
local Road = { "peddler", "porter" }
local Woods = { "woodcutter", "charcoal burner" }
local Paper = { "umbrella maker", "lantern maker" }

local Options: { [string]: Option } = {}

-- The same topic offered again under other conditions (another slot or an opener's node).
local function Alike(Base: Option, Label: string?, Show: Condition?, Sets: { string }?): Option
	local Copy = table.clone(Base)
	Copy.Label = Label or Base.Label
	Copy.Show = Show
	Copy.Sets = Sets
	return Copy
end

-- The way into the topics, from the Talk menu
Options.ST_Chat = {
	Label = "Chat a while",
	Show = { Standing = Civil, Attitude = Calm },
	Trust = 1,
	Next = "ST_Topics",
	Player = {
		"No business. Just talk a while?",
		"Mind if we chat? Nothing important.",
		"Got a moment to talk of nothing much?",
		{ Text = "Long night. Talk with me a bit?", When = { Time = { "Night" } } },
		{ Text = "Wait out the rain with me?", When = { Weather = { "Rain" } } },
	},
	Replies = {
		{ Text = "Just... talk? Not about anything I've done? Oh. Yes, alright.", When = { Nature = Coward } },
		{ Text = "Talk, {Sir}? As long as it's nothing dangerous... yes.", When = { Nature = Coward } },
		{ Text = "Oh... um. I'm not much of a talker, {Sir}. But I'll try.", When = { Nature = Timid } },
		{ Text = "Me? Chat? ...Alright. You start, though.", When = { Nature = Timid } },
		{ Text = "You'd spend your time on me? Then gladly, {Sir}.", When = { Nature = Meek } },
		{ Text = "I've a little time, {Sir}. Not much worth hearing, but ask.", When = { Nature = Meek } },
		{ Text = "Finally, someone with time to talk! Sit, sit.", When = { Nature = Gossip } },
		{ Text = "Oh, I could talk till the cows come home, {Sir}. Where shall we start?", When = { Nature = Gossip } },
		{ Text = "Talk. Hm. Briefly.", When = { Nature = Stoic } },
		{ Text = "*shrugs* Speak, then.", When = { Nature = Stoic } },
		{ Text = "I can spare a little time. Don't bore me, {Sir}.", When = { Nature = Proud } },
		{ Text = "Conversation with a swordsman. Very well. Impress me.", When = { Nature = Proud } },
		{ Text = "Ha! A sword on the hip and still wants to chat? Gladly.", When = { Nature = Brave } },
		{ Text = "Always, {Sir}. The work can wait a moment.", When = { Nature = Brave } },
		{ Text = "The road's quiet. I can talk, if I keep one eye on it.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "A watch is long, {Sir}. Talk. It keeps me awake.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "For you, {Sir}? Always a moment.", When = { Nature = AnyNature, Standing = Known } },
		{ Text = "Can't sleep either? Talk, then. Quietly.", When = { Nature = AnyNature, Time = { "Night" } } },
		{ Text = "Talk, yes. But laugh at my stories again and I walk off.", When = { Flag = "ST_MockedKappa" } },
		{ Text = "The riddle-cracker! Sit. I'm still sore about that one.", When = { Flag = "ST_Solved" } },
		{ Text = "Since we prayed together, my luck's turned. Talk, {Sir}.", When = { Flag = "ST_Prayed" } },
		{ Text = "My singing partner! What shall we talk about?", When = { Flag = "ST_SangWith" } },
		{ Text = "If you've come to mock my singing again, I'm not singing.", When = { Flag = "ST_MockedSong" } },
		{ Text = "Not another joke like your last one, I hope. Talk, then.", When = { Flag = "ST_TheirJoke" } },
	},
}

----------------------------------------------------------------------------------------------------
-- Slot 1: the sky and the season. The first topic is whatever the sky is doing now.
----------------------------------------------------------------------------------------------------

Options.ST_Rain = {
	Label = "This rain...",
	Show = { Weather = { "Rain" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_RainNode",
	Player = { "Will this rain ever stop?", "Wet enough for you?", "Listen to it come down." },
	Replies = {
		{ Text = "Let it fall, {Sir}! Every drop is rice in the bowl come autumn.", When = { Job = Growers } },
		{ Text = "The paddies drink and grow fat. I could kiss every cloud.", When = { Job = Growers } },
		{ Text = "The river's rising. Good for fish, bad for anyone crossing.", When = { Job = Water } },
		{ Text = "Rain is my rice bowl, {Sir}. I'd pray for it every day.", When = { Job = { "umbrella maker" } } },
		{ Text = "The damp gets in the thread. Everything sticks and frays.", When = { Job = { "weaver", "seamstress" } } },
		{ Text = "Nothing dries in this. My pots sit there wet as frogs.", When = { Job = { "potter" } } },
		{ Text = "Paper and rain, {Sir}. We are not friends.", When = { Job = { "lantern maker" } } },
		{ Text = "Mud to the knees on the highway. My feet are rotting.", When = { Job = Road } },
		{ Text = "Rain on watch. My straw cape weighs more than my spear.", When = { Job = { "guard" } } },
		{ Text = "Rain like this hides footsteps, {Sir}. Bandits love it.", When = { Nature = Coward } },
		{ Text = "I like it, a little. Nobody looks at you in the rain.", When = { Nature = Timid } },
		{ Text = "It's kind to the fields, {Sir}, even if it's cruel to the rest of us.", When = { Nature = Meek } },
		{ Text = "Rain means everyone's indoors. Nothing to see! It's torture, {Sir}.", When = { Nature = Gossip } },
		{ Text = "It falls. It stops. Mm.", When = { Nature = Stoic } },
		{ Text = "My house has a tiled roof. The rain doesn't trouble me much.", When = { Nature = Proud } },
		{ Text = "I'd work through a typhoon. A little rain is nothing.", When = { Nature = Brave } },
	},
}

Options.ST_RainGood = {
	Label = "Good for the rice",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "At least the paddies are happy.", "Rice needs it, they say." },
	Replies = {
		{ Text = "Now you sound like my {N.Father}. And you're right.", When = { Job = Growers } },
		{ Text = "Seedlings like it soft, like this. A storm would flatten them.", When = { Job = Growers } },
		{ Text = "Yes... if it doesn't wash the seedlings away.", When = { Nature = Shy } },
		{ Text = "That's what {Someone} says, but {Someone}'s field floods every year!", When = { Nature = Gossip } },
		{ Text = "True.", When = { Nature = Stoic } },
		{ Text = "Spoken like someone who doesn't have to plant it. But yes.", When = { Nature = Bold } },
		{ Text = "Rice in the paddy, rice in the storehouse, rice for the tax man. Ha.", When = { Role = Villager, Nature = Bold } },
	},
}

Options.ST_RainCurse = {
	Label = "Curse this rain",
	Sets = { "ST_S1@300" },
	Next = "ST_Topics",
	Player = { "Curse it. My sandals are soup.", "Rain ruins everything." },
	Replies = {
		{ Text = "Curse the rain and you curse my harvest, {Sir}. Careful.", When = { Job = Growers } },
		{ Text = "Curse it louder! Maybe it'll go and soak the next village.", When = { Job = { "potter", "weaver", "seamstress", "lantern maker" } } },
		{ Text = "Shh! The rain kami might hear you, {Sir}.", When = { Nature = Shy } },
		{ Text = "Ha! You sound like {Woman}. She curses it every morning.", When = { Nature = Gossip } },
		{ Text = "Cursing won't dry you.", When = { Nature = Stoic } },
		{ Text = "Then stand under a better roof, {Sir}.", When = { Nature = Proud } },
		{ Text = "Ha! Kick off the sandals and go barefoot like a farmer.", When = { Nature = Brave } },
	},
}

Options.ST_RainSound = {
	Label = "I like the sound",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "I like the sound of it, though.", "Rain on a roof. Nothing better for sleep." },
	Replies = {
		{ Text = "As long as it's only rain I'm hearing out there...", When = { Nature = Coward } },
		{ Text = "Me too... It's like the whole world goes quiet.", When = { Nature = Timid } },
		{ Text = "My {N.Mother} used to say it's the sky washing the day away.", When = { Nature = Meek } },
		{ Text = "You'd love my roof, then. It leaks in four places. A little song each.", When = { Nature = Gossip } },
		{ Text = "Mm. Good sleeping weather.", When = { Nature = Stoic } },
		{ Text = "A poet with a sword. How unusual, {Sir}.", When = { Nature = Proud } },
		{ Text = "Ha! Then sleep, and let the rest of us work in it.", When = { Nature = Brave } },
	},
}

Options.ST_Snow = {
	Label = "All this snow",
	Show = { Weather = { "Snow" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_SnowNode",
	Player = { "The whole village has gone white.", "Snow again. Does it ever end here?" },
	Replies = {
		{ Text = "Snow on the fields is a blanket, {Sir}. Under it the soil sleeps.", When = { Job = Growers } },
		{ Text = "Firewood's worth double when it snows. I'm not complaining.", When = { Job = Woods } },
		{ Text = "Night watch in snow. My toes fell asleep at dusk and never woke.", When = { Job = { "guard" } } },
		{ Text = "Snow shows every footprint, {Sir}. Even the ones you don't want to see.", When = { Nature = Coward } },
		{ Text = "It's pretty... when I'm not the one shovelling it.", When = { Nature = Timid } },
		{ Text = "My hands crack, but I don't mind. It's pretty, at least.", When = { Nature = Meek } },
		{ Text = "Snow means everyone huddles at the teahouse brazier. Best gossip of the year!", When = { Nature = Gossip } },
		{ Text = "Winter. It comes.", When = { Nature = Stoic } },
		{ Text = "In my grandfather's time it reached the eaves. This is nothing.", When = { Nature = Proud } },
		{ Text = "I like it! Cold air makes the blood run quick.", When = { Nature = Brave } },
	},
}

Options.ST_SnowPretty = {
	Label = "So beautiful",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "It's beautiful, though.", "Look how quiet it makes everything." },
	Replies = {
		{ Text = "It is... like the whole valley is holding its breath.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Beautiful, until a wolf comes down for the hens. But yes.", When = { Nature = Coward } },
		{ Text = "It is! And it shows who visited whom in the night. Very useful.", When = { Nature = Gossip } },
		{ Text = "Mm. Quiet. Good.", When = { Nature = Stoic } },
		{ Text = "From the temple steps you can see the whole valley white. Go look.", When = { Nature = Proud } },
		{ Text = "It is. Fresh snow, and nobody's track in it yet. I'll make the first!", When = { Nature = Brave } },
	},
}

Options.ST_SnowEndure = {
	Label = "How do you bear it",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "How do you bear the cold?", "How does anyone get through winter here?" },
	Replies = {
		{ Text = "Feet under the kotatsu, {Sir}, and never come out. That's the secret.", When = { Nature = AnyNature } },
		{ Text = "Pickles, hot rice and patience. And sleeping close to the ox.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "I stand near the brazier and pretend I'm watching the road.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "I... wrap up in everything I own and try not to think of it.", When = { Nature = Shy } },
		{ Text = "Hot sake at the teahouse, and listening to everyone's troubles.", When = { Nature = Gossip } },
		{ Text = "You don't bear it. You work. Then it's spring.", When = { Nature = Stoic } },
		{ Text = "Our house has thick walls and a good hearth. We bear it well.", When = { Nature = Proud } },
		{ Text = "Split wood till you sweat. Then the cold can't touch you.", When = { Nature = Brave } },
	},
}

Options.ST_Snowball = {
	Label = "Throw a snowball",
	Sets = { "ST_S1@300", "ST_Snowball" },
	Mood = 2,
	Next = "ST_Topics",
	Player = { "*scoops up some snow and tosses it*", "*flicks a little snowball at {N.Him}*" },
	Replies = {
		{ Text = "Ah! An attack?! Oh... oh, a game. Ha... ha.", When = { Nature = Coward } },
		{ Text = "Eep! ...*can't help giggling*", When = { Nature = Timid } },
		{ Text = "*brushes it off and smiles* You got me, {Sir}.", When = { Nature = Meek } },
		{ Text = "Wait till I tell everyone a swordsman threw snow at me! Ha!", When = { Nature = Gossip } },
		{ Text = "*a long look* ...*throws one back, very hard*", When = { Nature = Stoic } },
		{ Text = "How dare... *snow down the collar* ...You will regret that, {Sir}.", When = { Nature = Proud } },
		{ Text = "Ha! You've started a war, {Sir}! *hurls one back*", When = { Nature = Brave } },
		{ Text = "On duty! On... ha! Wait till the watch ends, {Sir}.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_Stars = {
	Label = "The stars tonight",
	Show = { Weather = Clear, Time = { "Night" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_StarsNode",
	Player = { "Look at all those stars.", "The sky's so clear tonight." },
	Replies = {
		{ Text = "Fishermen read those like a map, {Sir}. The river at night is all stars.", When = { Job = Water } },
		{ Text = "Best part of the night watch. The stars never cause trouble.", When = { Job = { "guard" } } },
		{ Text = "I don't look up too long at night. Something might look back.", When = { Nature = Coward } },
		{ Text = "I count them when I can't sleep. I never finish.", When = { Nature = Timid } },
		{ Text = "My {N.Mother} said the dead watch us from up there. I like to think so.", When = { Nature = Meek } },
		{ Text = "See those two across the River of Heaven? Lovers, kept apart. Isn't it sad?", When = { Nature = Gossip } },
		{ Text = "Clear night. Cold tomorrow.", When = { Nature = Stoic } },
		{ Text = "My grandfather could walk by them alone. He taught me every one.", When = { Nature = Proud } },
		{ Text = "On nights like this I want to walk till dawn, just to see where they set.", When = { Nature = Brave } },
	},
}

Options.ST_StarWish = {
	Label = "Make a wish",
	Sets = { "ST_S1@300", "ST_StarWish" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "Let's each make a wish.", "Make a wish on them, then." },
	Replies = {
		{ Text = "I wish... for one quiet year. No bandits, no fevers. Just one.", When = { Nature = Coward } },
		{ Text = "I... I can't say mine out loud. Then it won't come true.", When = { Nature = Timid } },
		{ Text = "That my family eats well this winter. That's all I'd ask.", When = { Nature = Meek } },
		{ Text = "I wish to know what {Woman} keeps in that locked chest! And you?", When = { Nature = Gossip } },
		{ Text = "A good harvest. Enough.", When = { Nature = Stoic } },
		{ Text = "That my name outlasts me. Is that too much to ask the sky?", When = { Nature = Proud } },
		{ Text = "To see the sea before I die. Your turn, {Sir}.", When = { Nature = Brave } },
		{ Text = "A quiet watch. Every night, till I'm old. *smiles*", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_StarName = {
	Label = "Which star?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Which star is that bright one?", "Do the stars have names here?" },
	Replies = {
		{
			Text = "That's the Weaver, {Sir}. Across the River of Heaven, the Herdsman.",
			When = { Nature = AnyNature },
			More = { "They meet one night a year, at Tanabata. If it rains, the river floods and they can't." },
		},
		{
			Text = "The one that never moves? The north star. Everything turns around it.",
			When = { Nature = AnyNature },
			More = { "And the seven there, like a ladle. Dipping rice from the River of Heaven, I'd say." },
		},
		{ Text = "I... don't know their names. I just like them.", When = { Nature = Timid } },
		{ Text = "Names? They're stars. The bright one means cold.", When = { Nature = Stoic } },
	},
}

Options.ST_StarJust = {
	Label = "Just lights",
	Sets = { "ST_S1@300" },
	Mood = -1,
	Next = "ST_Topics",
	Player = { "They're just lights in the sky.", "Stars are stars." },
	Replies = {
		{ Text = "Oh... I suppose. *looks down*", When = { Nature = Shy } },
		{ Text = "Hmph! No romance in you at all, {Sir}.", When = { Nature = Gossip } },
		{ Text = "Mm. True.", When = { Nature = Stoic } },
		{ Text = "Spoken like someone who never looked properly.", When = { Nature = Proud } },
		{ Text = "Then why do sailors trust their lives to them, eh?", When = { Nature = Brave } },
	},
}

Options.ST_Sunset = {
	Label = "Fine evening",
	Show = { Weather = Clear, Time = { "Evening" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_SunsetNode",
	Player = { "Look at that sunset.", "The sky's on fire tonight." },
	Replies = {
		{ Text = "Red sky at dusk, fair tomorrow. Good for the field.", When = { Job = Growers } },
		{ Text = "Dusk. Change of the watch soon, then the lanterns.", When = { Job = { "guard" } } },
		{ Text = "Pretty. But it's nearly dark, and dark's when they come out.", When = { Nature = Coward } },
		{ Text = "It's my favourite hour... the work's done and nobody needs me.", When = { Nature = Timid } },
		{ Text = "The day's done, and I'm still standing. I'm grateful, {Sir}.", When = { Nature = Meek } },
		{ Text = "Everyone's walking home now. Best hour to see who walks with whom!", When = { Nature = Gossip } },
		{ Text = "Day's end. Mm.", When = { Nature = Stoic } },
		{ Text = "From my roof the whole valley goes red. A fine sight.", When = { Nature = Proud } },
		{ Text = "A good day's work behind me and a red sky. What more is there?", When = { Nature = Brave } },
	},
}

Options.ST_DuskPretty = {
	Label = "It's beautiful",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "It's beautiful.", "Worth stopping for, a sky like that." },
	Replies = {
		{ Text = "It is. Gone in a moment, though. That's why it's lovely, I think.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Beautiful... and then the night. *shivers*", When = { Nature = Coward } },
		{ Text = "{Woman} says it's prettier over the paddies. {Woman} says a lot.", When = { Nature = Gossip } },
		{ Text = "Mm.", When = { Nature = Stoic } },
		{ Text = "You have an eye, {Sir}. Not every swordsman stops to look.", When = { Nature = Bold } },
	},
}

Options.ST_DuskWork = {
	Label = "Day's work done?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Is your day's work done?", "Finished for the day?" },
	Replies = {
		{ Text = "Done when it's too dark to see the weeds. So, nearly.", When = { Job = Growers } },
		{ Text = "Mine starts now, {Sir}! Everyone's hungry at dusk.", When = { Job = Kitchen } },
		{ Text = "The light's gone. Tools down till morning.", When = { Job = Crafts } },
		{ Text = "Mine's just starting. The night watch is mine this week.", When = { Job = { "guard" } } },
		{ Text = "One more crossing, if anyone's foolish enough to want one.", When = { Job = Water } },
		{ Text = "My legs say yes. My pack says one more village.", When = { Job = Road } },
		{ Text = "Done? Never, {Sir}. But I'll stop. That's different.", When = { Nature = AnyNature } },
		{ Text = "Nearly. Then a bath, if the water's still warm.", When = { Nature = AnyNature } },
	},
}

Options.ST_DuskFox = {
	Label = "Foxes walk at dusk",
	Sets = { "ST_S1@300" },
	Mood = 1,
	Next = "ST_Topics",
	Player = { "They say foxes walk at dusk.", "Isn't this the fox's hour?" },
	Replies = {
		{ Text = "Don't say that! Not now, with the light going!", When = { Nature = Coward } },
		{ Text = "*glances at the trees* ...They do. My aunt saw one in a woman's kimono.", When = { Nature = Timid } },
		{ Text = "We leave fried tofu at the little shrine, so they stay kind.", When = { Nature = Meek } },
		{ Text = "They do! And {Someone} swears one married his cousin!", When = { Nature = Gossip } },
		{ Text = "Foxes walk any hour. Hens vanish any hour.", When = { Nature = Stoic } },
		{ Text = "Fox tales are for children and drunks, {Sir}.", When = { Nature = Proud } },
		{ Text = "Let them walk. I'd like to meet one.", When = { Nature = Brave } },
		{ Text = "You believed my fox story. Then you know to be indoors before dark.", When = { Flag = "ST_BelievedFox" } },
		{ Text = "Says the one who laughed at the fox wife. Walk the grove at dusk, then.", When = { Flag = "ST_MockedFox" } },
	},
}

-- On a clear day, the season itself

Options.ST_Blossoms = {
	Label = "The blossoms",
	Show = { Weather = Clear, Time = Daytime, Season = { "Spring" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_BlossomNode",
	Player = { "The cherry trees are blooming.", "Petals everywhere today." },
	Replies = {
		{ Text = "Blossoms mean planting, {Sir}. My back aches just looking at them.", When = { Job = Growers } },
		{ Text = "Flower-viewing parties all week. I've made dango till my arms fell off.", When = { Job = Kitchen } },
		{ Text = "Pretty. But bees in the blossoms, and bees sting...", When = { Nature = Coward } },
		{ Text = "I walked the long way this morning, just to pass under them.", When = { Nature = Timid } },
		{ Text = "Even a plain village looks rich in cherry season, doesn't it?", When = { Nature = Meek } },
		{ Text = "And under every tree, a couple pretending they came for the flowers!", When = { Nature = Gossip } },
		{ Text = "A week. Then gone.", When = { Nature = Stoic } },
		{ Text = "The old tree by the shrine is the finest in the province. Everyone agrees.", When = { Nature = Proud } },
		{ Text = "Spring! I could climb one of those trees, like a boy.", When = { Nature = Brave } },
	},
}

Options.ST_BlossomView = {
	Label = "View them with me?",
	Sets = { "ST_S1@300", "ST_Hanami" },
	Bond = 2,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "We should sit under them a while.", "Join me for some flower viewing?" },
	Replies = {
		{ Text = "Out there? In the open? ...Alright. If it's near the village.", When = { Nature = Coward } },
		{ Text = "W-with me? Oh... I'd like that, {Sir}.", When = { Nature = Timid } },
		{ Text = "You'd sit with someone like me? Then yes. Thank you.", When = { Nature = Meek } },
		{ Text = "Under the big tree by the shrine, so everyone can see us!", When = { Nature = Gossip } },
		{ Text = "*a small nod* ...After work.", When = { Nature = Stoic } },
		{ Text = "If we sit at the best tree. I won't sit under a scraggly one.", When = { Nature = Proud } },
		{ Text = "Bring sake and I'll bring rice balls! Done.", When = { Nature = Brave } },
	},
}

Options.ST_BlossomFall = {
	Label = "They fall so fast",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 1,
	Next = "ST_Topics",
	Player = { "Shame they fall so fast.", "A week, and they're gone." },
	Replies = {
		{ Text = "Don't talk of things ending, {Sir}. Please.", When = { Nature = Coward } },
		{ Text = "I keep one petal folded in paper every year. So something stays.", When = { Nature = Timid } },
		{ Text = "Maybe that's why we love them. Nothing so lovely should last.", When = { Nature = Meek } },
		{ Text = "Like {Someone}'s marriage! ...Forgive me, that was cruel. True, but cruel.", When = { Nature = Gossip } },
		{ Text = "Like men. That's the point of them.", When = { Nature = Stoic } },
		{ Text = "The warrior's flower, {Sir}. Bright, short and without regret.", When = { Nature = Proud } },
		{ Text = "Then enjoy them today and stop sighing!", When = { Nature = Brave } },
	},
}

Options.ST_BlossomPlant = {
	Label = "Planting soon?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Planting season soon, then?", "Busy weeks ahead?" },
	Replies = {
		{
			Text = "The seedbeds are green already. Soon we flood the paddies and wade in.",
			When = { Job = Growers },
			More = { "Whole families, bent double, singing so the backs forget to ache." },
		},
		{ Text = "The silkworms wake when the mulberry leafs. Then no sleep for a month.", When = { Job = { "silk farmer" } } },
		{ Text = "For the farmers. For me, it's everyone needing new sandals at once.", When = { Job = { "sandal maker" } } },
		{ Text = "Planting means tools break. Tools break means me. Busy, yes.", When = { Job = { "blacksmith", "carpenter" } } },
		{ Text = "Everyone's busy, {Sir}. Even the ones who say they aren't.", When = { Nature = AnyNature } },
		{ Text = "Soon. The field god comes down from the mountain to watch us plant.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "Busy for them. For the Shinsengumi, it's quarrels over water. Every year.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_Heat = {
	Label = "This heat!",
	Show = { Weather = Clear, Time = Daytime, Season = { "Summer" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_HeatNode",
	Player = { "Hot enough to cook rice on a rock.", "This heat is killing me." },
	Replies = {
		{ Text = "The forge in summer, {Sir}. I'm boiled like an eel.", When = { Job = { "blacksmith" } } },
		{ Text = "Weeding in this sun. My hat's the only friend I have.", When = { Job = Growers } },
		{ Text = "Armour in this heat. I'm cooking inside it like a clam.", When = { Job = { "guard" } } },
		{ Text = "Heat makes tempers short, {Sir}. Fights break out. Be careful.", When = { Nature = Coward } },
		{ Text = "I... sit in the shade when no one's looking.", When = { Nature = Timid } },
		{ Text = "It's hard, but the rice loves it. So we endure.", When = { Nature = Meek } },
		{ Text = "{Woman} fainted at the well yesterday! Well, she says fainted.", When = { Nature = Gossip } },
		{ Text = "Summer. Sweat. Then autumn.", When = { Nature = Stoic } },
		{ Text = "Heat is for the weak to complain of. I don't sweat, {Sir}. I glow.", When = { Nature = Proud } },
		{ Text = "Ha! Good heat. Makes the rice tall and the men honest.", When = { Nature = Brave } },
	},
}

Options.ST_HeatCicadas = {
	Label = "Those cicadas...",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 1,
	Next = "ST_Topics",
	Player = { "Do those cicadas ever stop?", "The cicadas are deafening." },
	Replies = {
		{ Text = "Seven years under the earth, they say, and one summer to sing. Let them.", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "When they stop all at once, that's when you worry, {Sir}.", When = { Nature = Coward } },
		{ Text = "Like the women at the well! Never stop, and all at once.", When = { Nature = Gossip } },
		{ Text = "They stop at dusk.", When = { Nature = Stoic } },
		{ Text = "The children catch them in baskets. I did too. Better than me, I was.", When = { Nature = Bold } },
	},
}

Options.ST_HeatSwim = {
	Label = "A swim, maybe?",
	Sets = { "ST_S1@300" },
	Mood = 2,
	Next = "ST_Topics",
	Player = { "I'd give anything for a swim in the river.", "Fancy a swim to cool off?" },
	Replies = {
		{ Text = "Not past the bend, {Sir}. That's kappa water. Ask any ferryman.", When = { Job = Water } },
		{ Text = "Not the river! The kappa drown swimmers in summer!", When = { Nature = Coward } },
		{ Text = "Mind the deep pools... and bow if anything bows to you.", When = { Nature = Timid } },
		{ Text = "Go, {Sir}. I'll mind your things. That's what I'm good for.", When = { Nature = Meek } },
		{ Text = "{Someone}'s boy swam past the rocks and came back white as rice. Wouldn't say why.", When = { Nature = Gossip } },
		{ Text = "Mind the current.", When = { Nature = Stoic } },
		{ Text = "Swimming where the whole village can see? Hardly dignified.", When = { Nature = Proud } },
		{ Text = "Race you to the far bank! ...After work.", When = { Nature = Brave } },
		{ Text = "Swim, then, unbeliever. I'll tell the kappa you're coming.", When = { Flag = "ST_MockedKappa" } },
		{ Text = "Remember: bow first, so the water spills from its dish!", When = { Flag = "ST_BelievedKappa" } },
	},
}

Options.ST_HeatShade = {
	Label = "Rest in the shade",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "Come, rest in the shade a moment.", "You should rest. You'll faint out here." },
	Replies = {
		{ Text = "Is... is that allowed? Just a moment, then.", When = { Nature = Coward } },
		{ Text = "*sits, red-faced* Thank you. I didn't want to be the first to stop.", When = { Nature = Timid } },
		{ Text = "You're kind to think of me, {Sir}. Just for a breath.", When = { Nature = Meek } },
		{ Text = "Only if you tell me where you're from. Every bit of it.", When = { Nature = Gossip } },
		{ Text = "Work first. *wipes brow* ...Then shade.", When = { Nature = Stoic } },
		{ Text = "I don't need rest. *sits anyway* ...I'm keeping you company.", When = { Nature = Proud } },
		{ Text = "After this row! ...Alright, now. Ha.", When = { Nature = Brave } },
	},
}

Options.ST_Harvest = {
	Label = "The harvest",
	Show = { Weather = Clear, Time = Daytime, Season = { "Autumn" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_HarvestNode",
	Player = { "Is the harvest going well?", "Busy time of year, isn't it?" },
	Replies = {
		{ Text = "Heavy heads on the rice this year, {Sir}. The kami were kind.", When = { Job = Growers } },
		{ Text = "Barrels for rice, barrels for sake. I haven't slept since the moon was new.", When = { Job = { "cooper" } } },
		{ Text = "New rice means new sake. The brewery wakes up, {Sir}.", When = { Job = { "sake brewer" } } },
		{ Text = "Everyone's in the fields. Even thieves. Nothing to steal till it's in.", When = { Job = { "guard" } } },
		{ Text = "Well enough, unless the storms come back. Or locusts. Or the tax men.", When = { Nature = Coward } },
		{ Text = "I think so... nobody's shouted at me yet today.", When = { Nature = Timid } },
		{ Text = "We'll eat this winter, {Sir}. That's all I pray for.", When = { Nature = Meek } },
		{ Text = "Better than {Someone}'s, I can tell you that! His field's all weeds.", When = { Nature = Gossip } },
		{ Text = "Mm. It's coming in.", When = { Nature = Stoic } },
		{ Text = "Our fields always yield best. Good soil, and good hands.", When = { Nature = Proud } },
		{ Text = "Hard work, good rice. Ask me again when it's all in.", When = { Nature = Brave } },
	},
}

Options.ST_HarvestHelp = {
	Label = "Need a hand?",
	Once = "ST_HarvestHelp",
	Sets = { "ST_S1@300" },
	Trust = 2,
	Mood = 3,
	Give = { Item = "Apple", Count = 1 },
	Next = "ST_Topics",
	Player = { "Need another pair of hands?", "I could carry a bale or two." },
	Replies = {
		{ Text = "A swordsman carrying bales? The headman would faint! Here, take this for the thought.", When = { Nature = AnyNature } },
		{ Text = "Kind of you, {Sir}. We manage. But take an apple, at least.", When = { Nature = AnyNature } },
		{ Text = "M-me? Ordering a samurai about? No, no. Here, an apple. Please.", When = { Nature = Shy } },
		{ Text = "No need. But the offer... Hm. Take this. Fresh off the tree.", When = { Nature = { "Stoic", "Proud" } } },
	},
}

Options.ST_HarvestYield = {
	Label = "A good yield?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Will it be a good yield?", "Enough to last the winter?" },
	Replies = {
		{ Text = "Good enough, if the tax men count honestly. They never do.", When = { Job = Growers } },
		{ Text = "Enough rice, not enough hands. Same as every year.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "Good yields mean good spirits. Fewer fights. Fewer for me to break up.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "Don't say it's good! The kami hear, and they get jealous.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "The best in years, {Sir}, but I won't brag. Well. A little.", When = { Nature = { "Gossip", "Proud" } } },
		{ Text = "We'll see when it's dry.", When = { Nature = Stoic } },
	},
}

Options.ST_HarvestFood = {
	Label = "What's in season?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "What's good to eat this time of year?", "What's in season, now?" },
	Replies = {
		{
			Text = "Everything, {Sir}! Chestnut rice, grilled saury, the first new rice...",
			When = { Nature = AnyNature },
			More = { "And persimmons. Hang them under the eaves and they turn sweet as honey by winter." },
		},
		{ Text = "Mushrooms from the pine woods. If {Someone} hasn't picked them all first.", When = { Nature = Gossip } },
		{ Text = "New rice. Plain, with salt. Nothing better.", When = { Nature = Stoic } },
		{ Text = "Sweet potatoes roasted in the leaf piles. Children wait all year for it.", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "Our chestnut rice is so good, Magistrate {Magistrate} sends for it.", When = { Job = Kitchen } },
	},
}

Options.ST_Frost = {
	Label = "Cold one today",
	Show = { Weather = Clear, Time = Daytime, Season = { "Winter" }, NoFlag = "ST_S1" },
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_FrostNode",
	Player = { "Cold enough to crack stones.", "Clear skies, but bitter cold." },
	Replies = {
		{ Text = "Frost on the paddy stubble. Nothing to do but mend straw.", When = { Job = Growers } },
		{ Text = "The forge is the warmest place in the village, {Sir}. Come stand by it.", When = { Job = { "blacksmith" } } },
		{ Text = "The kilns keep me warm. Everyone else freezes. Ha.", When = { Job = { "charcoal burner", "potter" } } },
		{ Text = "Spear's so cold it sticks to my glove. Good day for standing still.", When = { Job = { "guard" } } },
		{ Text = "Clear and cold means wolves come down, {Sir}. Bolt your door.", When = { Nature = Coward } },
		{ Text = "My breath looks like smoke. I pretend I'm a dragon. ...Forget I said that.", When = { Nature = Timid } },
		{ Text = "Cold, yes. But the sky's so blue, {Sir}. That's something.", When = { Nature = Meek } },
		{ Text = "{Someone}'s well froze solid. He's been borrowing water from everyone!", When = { Nature = Gossip } },
		{ Text = "Cold. Clear. Fine.", When = { Nature = Stoic } },
		{ Text = "Cold builds character. Ours is a hardy village, {Sir}.", When = { Nature = Proud } },
		{ Text = "A good cold! Wakes you up better than tea.", When = { Nature = Brave } },
	},
}

Options.ST_FrostWarm = {
	Label = "Keeping warm?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "How do you keep warm out here?", "What's the trick to winter here?" },
	Replies = {
		{ Text = "Kotatsu, {Sir}. Feet under the quilt over the coals. I'd live there if I could.", When = { Nature = AnyNature } },
		{ Text = "Hot amazake from the teahouse. Sweet and warm. Better than any fire.", When = { Nature = { "Gossip", "Meek" } } },
		{ Text = "Work. Nobody's cold with an axe in their hands.", When = { Nature = { "Stoic", "Brave" } } },
		{ Text = "I sleep between the children. They're like little braziers.", When = { Nature = { "Timid", "Coward" } } },
		{ Text = "A good padded coat. Mine was my grandfather's. Still the best in the village.", When = { Nature = Proud } },
		{ Text = "Stamp your feet and think of summer. And curse the night watch roster.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_FrostStores = {
	Label = "Enough stores?",
	Sets = { "ST_S1@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Will your stores last till spring?", "Is there enough rice to see the winter out?" },
	Replies = {
		{ Text = "If we're careful. Millet with the rice, and no second bowls.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "I count the bales every night, {Sir}. Every night.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "We'll stretch it. We always do. The children eat first.", When = { Nature = Meek } },
		{ Text = "Ours will. {Someone} sold half his to the lender in autumn, the fool.", When = { Nature = Gossip } },
		{ Text = "They'll last.", When = { Nature = Stoic } },
		{ Text = "My family has never gone hungry in winter. Never.", When = { Nature = Proud } },
		{ Text = "If they don't, I'll hunt. There's boar in the hills.", When = { Nature = Brave } },
		{ Text = "The Shinsengumi eats from the headman's store. So yes, unless he's lying.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_FrostTale = {
	Label = "Snow-woman weather",
	Sets = { "ST_S1@300" },
	Next = "ST_Topics",
	Player = { "Isn't this snow-woman weather?", "On nights like this, the snow woman walks, they say." },
	Replies = {
		{
			Text = "Ah. You know of her? Then I'll tell you how our valley tells it.",
			When = { Nature = AnyNature, NoFlag = "ST_TYuki" },
			Sets = { "ST_TYuki" },
			Next = "ST_Yuki",
			More = {
				"Two woodcutters, an old man and a boy, caught in a storm. They slept in a ferryman's hut.",
				"In the night the door blew open. A woman, white as the snow, breathed on the old man. He froze.",
			},
		},
		{ Text = "I told you of her already. Don't sleep out in the cold, that's all.", When = { Flag = "ST_TYuki" } },
		{ Text = "Don't! Don't speak of her in winter. She hears her name.", When = { Nature = Coward, NoFlag = "ST_TYuki" } },
	},
}

----------------------------------------------------------------------------------------------------
-- Slot 1, second topic: the season's festivals and food
----------------------------------------------------------------------------------------------------

Options.ST_FestSpring = {
	Label = "Spring festivals?",
	Show = { Season = { "Spring" }, Flag = "ST_S1", NoFlag = "ST_S1b" },
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_FestSpringNode",
	Player = { "What festivals come in spring here?", "Any celebrations this season?" },
	Replies = {
		{
			Text = "Flower viewing, of course! Then Girls' Day, with the dolls on their red steps.",
			When = { Nature = AnyNature },
			More = { "And Boys' Day, carp streamers over every house with a son. Swimming up the wind." },
		},
		{ Text = "The planting rites. Drums, and the field god carried down from the hills.", When = { Role = Villager, Nature = AnyNature } },
		{ Text = "Festivals mean sake, and sake means fights. Spring is busy for the Shinsengumi.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "Have you forgotten? We're viewing the blossoms together, {Sir}!", When = { Flag = "ST_Hanami" } },
		{ Text = "I like Girls' Day. My {N.Mother}'s old dolls come out of their box.", When = { Gender = { "Female" }, Nature = { "Timid", "Meek" } } },
	},
}

Options.ST_SpringFood = {
	Label = "What do you eat?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "What do you eat for it?", "What's good to eat in spring?" },
	Replies = {
		{ Text = "Dango in three colours: pink, white and green. Like the season.", When = { Nature = AnyNature } },
		{ Text = "Bamboo shoots! Dig them at dawn, before they see the sun, or they go bitter.", When = { Nature = AnyNature } },
		{ Text = "Sakura mochi, wrapped in a salted cherry leaf. I make the best ones, {Sir}.", When = { Job = Kitchen } },
		{ Text = "Wild greens from the riverbank. Free, and they taste of spring.", When = { Nature = { "Meek", "Stoic" } } },
		{ Text = "Whatever {Woman} brings to the viewing. She cooks to show off.", When = { Nature = Gossip } },
	},
}

Options.ST_SpringRite = {
	Label = "Planting rites?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Tell me about the planting rites.", "What happens at the planting?" },
	Replies = {
		{
			Text = "The young women plant the first row in new clothes, and the men drum and sing.",
			When = { Nature = AnyNature },
			More = { "The field god comes down from the mountain to watch. If the song's good, the rice grows." },
		},
		{ Text = "I planted the first row once! In front of everyone. I... dropped a seedling.", When = { Nature = Timid, Gender = { "Female" } } },
		{ Text = "I drum. Loudest drum in the valley. The field god hears me, believe it.", When = { Nature = Bold, Gender = { "Male" } } },
		{ Text = "Mud, song, then sake. Mm.", When = { Nature = Stoic } },
	},
}

Options.ST_SpringNever = {
	Label = "I've never been",
	Sets = { "ST_S1b@300", "ST_Hanami" },
	Bond = 2,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "I've never had a proper flower viewing.", "Where I come from, nobody had time for flowers." },
	Replies = {
		{ Text = "Never? Then come with us, {Sir}. Nobody should miss it twice.", When = { Nature = AnyNature } },
		{ Text = "Oh... that's sad. You could... sit with us. If you like.", When = { Nature = Shy } },
		{ Text = "Never! Come, I'll introduce you to everyone. Everyone!", When = { Nature = Gossip } },
		{ Text = "Then come. Under the old tree.", When = { Nature = Stoic } },
		{ Text = "Then you'll see it done properly, here. You may sit with my family.", When = { Nature = Proud } },
	},
}

Options.ST_FestSummer = {
	Label = "Tanabata and Obon",
	Show = { Season = { "Summer" }, Flag = "ST_S1", NoFlag = "ST_S1b" },
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_FestSummerNode",
	Player = { "Tanabata's soon, isn't it? And Obon?", "What's summer like here? Festivals?" },
	Replies = {
		{
			Text = "Tanabata first: wishes on paper strips, tied to bamboo. Then Obon, when the dead come home.",
			When = { Nature = AnyNature },
			More = { "Lanterns to light their way, and the Bon dance in the square till late." },
		},
		{ Text = "Obon's the busiest night of the year. Everyone in the square, half of them drunk.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "Tanabata! Remember your wish on the stars? Write it on a strip, {Sir}.", When = { Flag = "ST_StarWish" } },
		{ Text = "I like Obon best. I dance badly, but in the dark no one sees.", When = { Nature = Timid } },
	},
}

Options.ST_SummerWish = {
	Label = "Your wish?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "What will you write on your strip?", "What's your Tanabata wish?" },
	Replies = {
		{ Text = "That nothing bad happens. To anyone. Is that allowed?", When = { Nature = Coward } },
		{ Text = "I... I write it very small, so no one reads it.", When = { Nature = Timid } },
		{ Text = "Good health for my family. I always wish the same.", When = { Nature = Meek } },
		{ Text = "I'll tell you mine if you tell me yours. ...No? Then I'll read the others'!", When = { Nature = Gossip } },
		{ Text = "Better handwriting.", When = { Nature = Stoic } },
		{ Text = "That my work is the finest in the province. It's nearly true already.", When = { Nature = Proud } },
		{ Text = "A strong year. And one good fight, against someone worth it.", When = { Nature = Brave } },
		{ Text = "A kind match, {Sir}. Don't laugh! Every girl writes it.", When = { Gender = { "Female" }, Nature = { "Timid", "Gossip" } } },
	},
}

Options.ST_SummerObon = {
	Label = "Who comes home?",
	Sets = { "ST_S1b@300" },
	Bond = 3,
	Mood = 1,
	Next = "ST_Topics",
	Player = { "Who do you welcome home at Obon?", "Who do you light the lantern for?" },
	Replies = {
		{
			Text = "My grandmother. She raised me. I leave her eggplant and cucumber, so she can ride home.",
			When = { Nature = AnyNature },
			More = { "A horse to come quickly, an ox to leave slowly. That's the custom. *smiles* Thank you for asking." },
		},
		{
			Text = "My first child. Didn't see the first winter. I light the lantern bright, so she finds it.",
			When = { Nature = { "Meek", "Stoic", "Brave" } },
			More = { "...It's been years. It's good to say it to someone, {Sir}." },
		},
		{ Text = "My old master. He'd scold me for how I keep the shop. I'll scold him back.", When = { Job = Crafts } },
		{ Text = "Everyone! And my great-aunt, who'll complain about the food. Even dead.", When = { Nature = Gossip } },
		{ Text = "My ancestors, {Sir}. All of them, back to the founding. It's a large lantern.", When = { Nature = Proud } },
		{ Text = "I... I'd rather not say. But thank you for asking. Truly.", When = { Nature = Timid } },
		{ Text = "Comrades of the Shinsengumi. Two of them, from the bandit winter.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_SummerFood = {
	Label = "Summer food?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "What do you eat in summer?", "What's good to eat in this heat?" },
	Replies = {
		{ Text = "Cold noodles in a bowl of well water. And watermelon, cooled down the well.", When = { Nature = AnyNature } },
		{ Text = "Grilled eel on the Ox Day, for strength. If you can afford eel.", When = { Nature = AnyNature } },
		{ Text = "Cucumbers with miso, straight from the garden. Crunch.", When = { Nature = { "Stoic", "Meek" } } },
		{ Text = "{Okami} makes shaved ice for the rich guests. I had some once. Once.", When = { Nature = { "Gossip", "Timid" } } },
		{ Text = "Chilled tofu with ginger. Everyone wants it. I can't make it fast enough.", When = { Job = { "tofu maker" } } },
	},
}

Options.ST_FestAutumn = {
	Label = "Moon viewing soon?",
	Show = { Season = { "Autumn" }, Flag = "ST_S1", NoFlag = "ST_S1b" },
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_FestAutumnNode",
	Player = { "Is there moon viewing here?", "What festivals come with autumn?" },
	Replies = {
		{
			Text = "Moon viewing on the full moon: pampas grass, dumplings piled like a little mountain.",
			When = { Nature = AnyNature },
			More = { "Then the harvest festival. The shrine's palanquin goes round the village, everyone shouting." },
		},
		{ Text = "The festival palanquin. Twenty men under it, all drunk. My job is to count them after.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "You promised to view the moon with me, {Sir}. Remember?", When = { Flag = "ST_MoonTogether" } },
		{ Text = "The 210th day is past and the roofs stayed on. That's festival enough.", When = { Nature = Stoic } },
	},
}

Options.ST_MoonRabbit = {
	Label = "The moon rabbit?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "Is there really a rabbit in the moon?", "Why do they say a rabbit lives on the moon?" },
	Replies = {
		{
			Text = "An old man begged food of a monkey, a fox and a rabbit. The rabbit had nothing.",
			When = { Nature = AnyNature },
			More = {
				"So it jumped into the fire, to be his meal. The old man was the moon god in disguise.",
				"He pulled it out and took it to the moon. It pounds rice cakes up there still. Look. There.",
			},
		},
		{ Text = "Pounding mochi, {Sir}. See the ears? And the mallet? You need to squint.", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "A rabbit. With a mallet. Mm.", When = { Nature = Stoic } },
	},
}

Options.ST_MoonTogether = {
	Label = "View it with me?",
	Sets = { "ST_S1b@300", "ST_MoonTogether" },
	Bond = 2,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "Watch the full moon with me?", "Let's view the moon together, when it's full." },
	Replies = {
		{ Text = "Me? ...Yes. I'll bring the dumplings. I'll make extra.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "At night? Outside? ...Near the lanterns, then. Yes.", When = { Nature = Coward } },
		{ Text = "Oh, everyone will see us! I mean... yes, gladly!", When = { Nature = Gossip } },
		{ Text = "*nods* Full moon. The temple steps.", When = { Nature = Stoic } },
		{ Text = "I know the best spot. The hill above the shrine. Don't be late.", When = { Nature = Proud } },
		{ Text = "Done! Bring sake. The moon is better with sake.", When = { Nature = Brave } },
	},
}

Options.ST_AutumnFood = {
	Label = "Autumn food?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "What do you eat at the moon viewing?", "What's best to eat this autumn?" },
	Replies = {
		{ Text = "Moon dumplings, fifteen of them, round and white. Then taro, boiled soft.", When = { Nature = AnyNature } },
		{ Text = "Chestnuts. Roasted in the coals till they pop. Mind your eyes.", When = { Nature = AnyNature } },
		{ Text = "Saury, grilled with salt. The whole village smells of it.", When = { Job = Water } },
		{ Text = "Persimmons! Sweet ones. Not the ones on {Someone}'s tree, those are bitter.", When = { Nature = Gossip } },
	},
}

Options.ST_FestWinter = {
	Label = "New Year's soon",
	Show = { Season = { "Winter" }, Flag = "ST_S1", NoFlag = "ST_S1b" },
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_FestWinterNode",
	Player = { "New Year's not far off.", "How does the village greet the New Year?" },
	Replies = {
		{
			Text = "The great cleaning first, every corner. Then pine at the gates and mochi pounding.",
			When = { Nature = AnyNature },
			More = { "At midnight the temple bell rings and rings. At dawn we all go to the shrine together." },
		},
		{ Text = "Debts settled before the year turns. Ask {Lender}. He's the only one smiling.", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "New Year. Everyone visits the shrine, everyone's pockets are full. Thieves love it.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_WinterMochi = {
	Label = "Pound mochi?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "Let me swing the mallet this year.", "I'd like to pound mochi with you." },
	Replies = {
		{ Text = "You swing, I turn the dough? ...Mind my hands. Please mind my hands.", When = { Nature = Coward } },
		{ Text = "Oh! Yes... I'll turn. I'm good at turning. Just... not too fast.", When = { Nature = Timid } },
		{ Text = "You'd help us? Then we'll make extra, {Sir}. For you to take on the road.", When = { Nature = Meek } },
		{ Text = "A swordsman with a mallet! The whole street will come to watch!", When = { Nature = Gossip } },
		{ Text = "Swing straight. Don't miss.", When = { Nature = Stoic } },
		{ Text = "You'll need strong arms. Ours is the heaviest mallet in the village.", When = { Nature = Proud } },
		{ Text = "Ha! We'll see who tires first, {Sir}!", When = { Nature = Brave } },
	},
}

Options.ST_WinterDebts = {
	Label = "Debts by New Year?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Will your debts be settled by New Year?", "The lender must be busy this month." },
	Replies = {
		{ Text = "Don't... don't say the word, {Sir}. I hide when I see {Lender} coming.", When = { Nature = Coward } },
		{ Text = "Most of them. The rest... I'll pay in spring. I hope.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Half the village owes {Lender}! I could tell you who, but I won't. Well...", When = { Nature = Gossip } },
		{ Text = "Paid.", When = { Nature = Stoic } },
		{ Text = "My family owes no one, {Sir}. We never have.", When = { Nature = Proud } },
		{ Text = "Paid every Tetsu, and I'll start the year owing nothing. Feels good.", When = { Nature = Brave } },
	},
}

Options.ST_WinterBell = {
	Label = "The 108 bells?",
	Sets = { "ST_S1b@300" },
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Why does the temple bell ring 108 times?", "What's the bell for, at New Year?" },
	Replies = {
		{ Text = "One stroke for each worldly desire, {Priest} says. 108 of them. I have more.", When = { Nature = AnyNature } },
		{ Text = "To ring the old year's sins away. I listen to every one. I need them all.", When = { Nature = Shy } },
		{ Text = "{Priest} lets the village boys take turns. They fight over it!", When = { Nature = Gossip } },
		{ Text = "Desires. 108. Then quiet.", When = { Nature = Stoic } },
	},
}

----------------------------------------------------------------------------------------------------
-- Slot 2: tales and beliefs. Yokai stories at night or in the rain, omens by day, then the shrine.
-- Each story is told once per NPC (ST_T*), and which ones it knows depends on its nature and trade.
----------------------------------------------------------------------------------------------------

local function Story(Text: string, Nature: { string }?, Job: { string }?, Key: string, Node: string, More: { string }, Role: { string }?): Entry
	return {
		Text = Text,
		When = { Nature = Nature, Job = Job, Role = Role, NoFlag = Key },
		Sets = { Key },
		Next = Node,
		More = More,
	}
end

local TaleReplies: { Entry } = {
	-- The kappa of the river
	Story("Oh, the kappa in our river! Green, child-sized, a little dish of water on its head.", Gossip, nil, "ST_TKappa", "ST_Kappa", {
		"It pulls swimmers and horses under. Takes their insides out through... well, the back way.",
		"But it's terribly polite, {Sir}. That's its weakness.",
	}),
	Story("There's a kappa at the river bend. I've felt something tug my line too hard to be a fish.", Brave, nil, "ST_TKappa", "ST_Kappa", {
		"Beak like a turtle, strong as three men. As long as the dish on its head stays wet.",
	}),
	Story("Grandmother made us bow to the river every morning, {Sir}. For the kappa.", Meek, nil, "ST_TKappa", "ST_Kappa", {
		"It drowns children who forget their manners. Or so she said. I still bow. Out of habit.",
	}),
	Story("Kappa. River imp. Drowns the careless.", Stoic, nil, "ST_TKappa", "ST_Kappa", {
		"Child-sized. A dish of water on its head. Its strength is in the water.",
	}),
	Story("Every ferryman knows the kappa, {Sir}. We throw it a cucumber before the first crossing.", nil, Water, "ST_TKappa", "ST_Kappa", {
		"My {N.Father} skipped it once. The boat spun three times in still water. Never again.",
	}),

	-- The fox wife
	Story("Have you heard of the fox wife? A man up the valley married a lovely girl from nowhere.", Gossip, nil, "ST_TFox", "ST_Fox", {
		"Three fine children she gave him. Then one day the dog barked at her, and she ran...",
		"...into the hills. With a tail, {Sir}. A tail!",
	}),
	Story("There's... a fox story my grandmother told. About a wife who wasn't a wife.", Timid, nil, "ST_TFox", "ST_Fox", {
		"She was kind, and lovely, and came from no village anyone knew. And the dogs always hated her.",
	}),
	Story("Foxes are Inari's messengers, {Sir}. But the wild ones like to play at being people.", Meek, nil, "ST_TFox", "ST_Fox", {
		"A girl came to a farmer's door in the rain. He took her in, and married her. She was a fox.",
	}),
	Story("The fox wife. Everyone tells it, but my family tells it true.", Proud, nil, "ST_TFox", "ST_Fox", {
		"A fox took a woman's shape to repay a man who spared her cub. She kept his house seven years.",
	}),
	Story("A guest once stayed a month at the teahouse. Lovely. Ate nothing but fried tofu.", nil, Kitchen, "ST_TFox", "ST_Fox", {
		"She left in the first snow. And her tracks in it, {Sir}... were a fox's.",
	}),

	-- Tanuki tricks
	Story("Tanuki! Big bellies, bigger tricks. One stole my uncle's sake by turning into a jar of it.", Brave, nil, "ST_TTanuki", "ST_Tanuki", {
		"My uncle poured himself a cup... and the jar burped. Ha!",
	}),
	Story("You know the tanuki that shopped at the market? Paid in gold, so polite.", Gossip, nil, "ST_TTanuki", "ST_Tanuki", {
		"By evening every coin in the till was a leaf. Half the stalls still bite their coins.",
	}),
	Story("The old temple had a tea kettle that grew a tail when it was put on the fire.", Proud, nil, "ST_TTanuki", "ST_Tanuki", {
		"A tanuki, of course. The monks sold it to a junk man, who made a fortune showing it off.",
	}),
	Story("Tanuki. Fat. Fond of sake. Turns into things.", Stoic, nil, "ST_TTanuki", "ST_Tanuki", {
		"A kettle once. A monk. A rock in the road. Kick no rocks.",
	}),
	Story("I sold a whole pack of fans to a jolly fat traveller once. Paid in gold.", nil, Road, "ST_TTanuki", "ST_Tanuki", {
		"By the next village, {Sir}, my purse was full of leaves. Wet ones.",
	}),
	Story("Every brewery has a tanuki, {Sir}. Ours drinks from the third barrel. Only ever the third.", nil, { "sake brewer" }, "ST_TTanuki", "ST_Tanuki", {
		"We leave it a cup at New Year. The sake's been good ever since.",
	}),

	-- The faceless one
	Story("Don't tell anyone I told you. On the slope road at night, there's a woman crying...", Coward, nil, "ST_TFace", "ST_Face", {
		"You go to help her. She turns round... and her face is smooth as an egg. No eyes. No mouth.",
	}),
	Story("There's a... a thing on the old road. It looks like a person from behind. Until it turns.", Timid, nil, "ST_TFace", "ST_Face", {
		"A smooth face. Nothing on it at all. My cousin saw it. She doesn't walk that way any more.",
	}),
	Story("A peddler ran in one night screaming about a faceless woman by the moat.", Brave, nil, "ST_TFace", "ST_Face", {
		"We laughed. Then I walked that road myself. I saw her back... and I didn't wait for the front.",
	}),
	Story("On night watch you hear things, {Sir}. Last winter a man came running, white as paper.", AnyNature, nil, "ST_TFace", "ST_Face", {
		"He'd met someone with no face. He ran to a noodle stall, told the cook everything...",
	}, Guard),

	-- The snow woman
	Story("Snow woman. Pale. Breath like frost. Two woodcutters, one storm. One froze.", Stoic, nil, "ST_TYuki", "ST_Yuki", {
		"She looked at the young one. Spared him. On a promise: never speak of her.",
	}),
	Story("On snowy nights, never open the door to a pale woman, {Sir}. Whatever she says.", Coward, nil, "ST_TYuki", "ST_Yuki", {
		"An old woodcutter did. She breathed on him and he froze where he sat. The boy with him, she spared.",
	}),
	Story("Our valley has its own snow woman. Older than the shrine.", Proud, nil, "ST_TYuki", "ST_Yuki", {
		"She took a woodcutter in a storm and spared his apprentice. On one condition.",
	}),
	Story("A woodcutter's tale, {Sir}, the oldest there is. My master's master, caught in a blizzard...", nil, Woods, "ST_TYuki", "ST_Yuki", {
		"A woman white as snow came in, breathed on the old man, and he froze. She looked at the boy...",
		"...and spared him. 'Tell no one,' she said. 'Or I'll come back.'",
	}),

	-- Old things that wake up
	Story("Old things get lonely, {Sir}. After a hundred years, a thrown-away thing can wake up.", Meek, nil, "ST_TUmbrella", "ST_Umbrella", {
		"An umbrella. A lantern. A sandal. They hop about at night, angry they were tossed aside.",
	}),
	Story("Never throw out an old umbrella, {Sir}. Never! Burn it with a prayer, or it comes back.", Coward, nil, "ST_TUmbrella", "ST_Umbrella", {
		"One eye, one leg, and a long tongue. Hopping, hopping, after whoever threw it away.",
	}),
	Story("Have you ever seen an umbrella hop? With one eye and a long tongue? I... I think I did.", Timid, nil, "ST_TUmbrella", "ST_Umbrella", {
		"Behind the paper shop. It looked at me. I looked at it. Then I ran.",
	}),
	Story("In my trade we bless old stock before we burn it, {Sir}. Or it wakes up angry.", nil, Paper, "ST_TUmbrella", "ST_Umbrella", {
		"My master didn't bother, once. Next night his old lanterns grinned at him from the rafters.",
	}),

	-- Nothing left to tell
	"That's every tale I know, {Sir}. Ask {Neighbor}. {Neighbor.HeCap} knows stranger ones.",
	"My tales are all told. You'll have to go and find your own yokai.",
	"I've nothing new, {Sir}. Unless you want one twice? No? Ha.",
}

Options.ST_TaleLate = {
	Label = "Know any tales?",
	Show = { Time = Late, NoFlag = "ST_S2" },
	Sets = { "ST_S2@300" },
	Next = "ST_Topics",
	Player = {
		"Know any good tales? Spooky ones?",
		"Tell me a story. Something with yokai in it.",
		{ Text = "A night like this wants a ghost story.", When = { Time = { "Night" } } },
		{ Text = "Rain all day. Perfect for a tale.", When = { Weather = { "Rain" } } },
	},
	Replies = TaleReplies,
}
Options.ST_TaleRain = Alike(Options.ST_TaleLate, nil, { Time = Daytime, Weather = { "Rain" }, NoFlag = "ST_S2" }, { "ST_S2@300" })
Options.ST_TaleMore = Alike(Options.ST_TaleLate, "Another tale?", { Time = Late, Flag = "ST_S2", NoFlag = "ST_S2b" }, { "ST_S2b@300" })

-- What the player makes of each story: hear the end, believe it, or laugh at it.

Options.ST_KappaEnd = {
	Label = "And then?",
	Once = "ST_KappaEnd",
	Trust = 1,
	Next = "ST_Kappa",
	Player = { "And then? How do you beat one?", "Go on. What happens?" },
	Replies = {
		{
			Text = "Bow to it! It must bow back. The water spills from its dish and it goes weak as a wet rag.",
			When = { Nature = AnyNature },
			More = { "{Someone}'s grandfather did just that. The kappa begged for mercy and taught him to set bones." },
		},
		{
			Text = "Cucumbers, {Sir}. It loves them more than livers. We throw them in every summer.",
			When = { Nature = { "Meek", "Gossip", "Timid" } },
			More = { "Carve your family name in one first. Then it knows whose children not to drown." },
		},
		{ Text = "Bow. It bows. Water spills. It's helpless. Then you choose.", When = { Nature = Stoic } },
	},
}

Options.ST_KappaBelieve = {
	Label = "I'll bow, then",
	Sets = { "ST_BelievedKappa" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "I'll bow before I swim, then.", "I'll keep a cucumber handy." },
	Replies = {
		{ Text = "Good. Good! Better safe, {Sir}.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "You're wise to, {Sir}. Most travellers laugh.", When = { Nature = Meek } },
		{ Text = "Ha! A swordsman who respects the kappa. I'll tell everyone.", When = { Nature = Gossip } },
		{ Text = "Mm. Wise.", When = { Nature = Stoic } },
		{ Text = "A sensible guest, at last.", When = { Nature = Proud } },
		{ Text = "Bow low! And if it doesn't bow back, run.", When = { Nature = Brave } },
	},
}

Options.ST_KappaMock = {
	Label = "A turtle? Ha!",
	Sets = { "ST_MockedKappa" },
	Clears = { "ST_BelievedKappa" },
	Mood = -3,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "A turtle with a bowl on its head? Ha!", "I've swum every river from here to Kyoto. No kappa." },
	Replies = {
		{ Text = "Don't laugh near the water, {Sir}! Please!", When = { Nature = Coward } },
		{ Text = "*shrinks* I... I shouldn't have told it.", When = { Nature = Timid } },
		{ Text = "...I suppose it does sound silly, said aloud.", When = { Nature = Meek } },
		{ Text = "Oh, wait till I tell everyone the swordsman laughed at the kappa!", When = { Nature = Gossip } },
		{ Text = "Hm. Swim the bend, then.", When = { Nature = Stoic } },
		{ Text = "Laugh. The river remembers.", When = { Nature = Proud } },
		{ Text = "Laugh now. Swim the bend at dusk, then laugh.", When = { Nature = Brave } },
	},
}

Options.ST_FoxEnd = {
	Label = "What became of her",
	Once = "ST_FoxEnd",
	Trust = 1,
	Next = "ST_Fox",
	Player = { "What became of her?", "And the children? The husband?" },
	Replies = {
		{
			Text = "She fled. But every night she came back as a fox, to watch her children sleep.",
			When = { Nature = AnyNature },
			More = { "The husband left the door open for her the rest of his life. Isn't that sad, {Sir}?" },
		},
		{
			Text = "She left a poem on the paper door. 'If you miss me, come to the forest of Shinoda.'",
			When = { Nature = { "Proud", "Gossip" } },
			More = { "Her son went, years later. A white fox came out of the trees and wept to see him." },
		},
	},
}

Options.ST_FoxBelieve = {
	Label = "Poor fox",
	Sets = { "ST_BelievedFox" },
	Clears = { "ST_MockedFox" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "Poor fox. I'd have left the door open too.", "She loved them. Fox or not." },
	Replies = {
		{ Text = "Yes... that's what I always thought. You understand, {Sir}.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Kind words. But don't go marrying strangers from the rain!", When = { Nature = Coward } },
		{ Text = "Oh, you're a soft one! I like that.", When = { Nature = Gossip } },
		{ Text = "Mm. She did.", When = { Nature = Stoic } },
		{ Text = "That's the right answer, {Sir}. Most people only ask about the tail.", When = { Nature = Bold } },
	},
}

Options.ST_FoxMock = {
	Label = "Married a fox? Ha!",
	Sets = { "ST_MockedFox" },
	Clears = { "ST_BelievedFox" },
	Mood = -3,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "Married a fox? He was drunk for seven years.", "Sounds like a wife who ran off. Fox, my foot." },
	Replies = {
		{ Text = "Shh! The fox shrine is just there!", When = { Nature = Coward } },
		{ Text = "Oh... I... yes. Maybe. *quiet*", When = { Nature = Timid } },
		{ Text = "Maybe so, {Sir}. It's only an old story.", When = { Nature = Meek } },
		{ Text = "Ha! That's what his mother said too!", When = { Nature = Gossip } },
		{ Text = "Hm.", When = { Nature = Stoic } },
		{ Text = "My family's tale is not a drunkard's joke, {Sir}.", When = { Nature = Proud } },
		{ Text = "Laugh all you like. You'll check your bride's shadow, one day.", When = { Nature = Brave } },
	},
}

Options.ST_TanukiEnd = {
	Label = "How to spot one?",
	Once = "ST_TanukiEnd",
	Trust = 1,
	Next = "ST_Tanuki",
	Player = { "How do you tell a tanuki from a man?", "And how do you catch one out?" },
	Replies = {
		{
			Text = "Get it drunk! The tail pops out after the third cup. Every time.",
			When = { Nature = AnyNature },
			More = { "And on moonlit nights they drum on their bellies. Hear drumming with no festival? That's them." },
		},
		{ Text = "Check the coins in lantern light. Gold that won't bend is gold. Gold that rustles isn't.", When = { Job = Road } },
		{ Text = "Look for the tail. Look at the coins. Don't drink with strangers.", When = { Nature = Stoic } },
	},
}

Options.ST_TanukiBelieve = {
	Label = "I'll bite my coins",
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "I'll bite every coin I'm paid, then.", "Hah. I'll watch for tails at the teahouse." },
	Replies = {
		{ Text = "Do! And not just coins. Strangers, too.", When = { Nature = Shy } },
		{ Text = "Ha! Start with {Someone}. Round belly, always laughing. Suspicious.", When = { Nature = Gossip } },
		{ Text = "Good.", When = { Nature = Stoic } },
		{ Text = "Ha! Good. A careful traveller lives longer, {Sir}.", When = { Nature = Bold } },
	},
}

Options.ST_TanukiMock = {
	Label = "Drunks see tanuki",
	Mood = -2,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "Drunk men see tanuki everywhere.", "Your uncle drank his own sake, more like." },
	Replies = {
		{ Text = "M-maybe. But the jar burped, {Sir}...", When = { Nature = Shy } },
		{ Text = "Ha! That's what his wife said too!", When = { Nature = Gossip } },
		{ Text = "*shrugs* Maybe.", When = { Nature = Stoic } },
		{ Text = "Mock the tanuki and it plays its tricks on you, {Sir}. You'll see.", When = { Nature = Bold } },
	},
}

Options.ST_FaceEnd = {
	Label = "What happened?",
	Once = "ST_FaceEnd",
	Trust = 1,
	Next = "ST_Face",
	Player = { "What happened then?", "And then? Don't stop there." },
	Replies = {
		{
			Text = "The worst part: you run for help, and the one who helps you turns round...",
			When = { Nature = AnyNature },
			More = { "'Was it like this?' And wipes a hand down a face that isn't there. *shudders*" },
		},
		{
			Text = "The noodle cook said, 'Like this?' And wiped his face off with one hand. Smooth as an egg.",
			When = { Role = Guard, Nature = AnyNature },
			More = { "The man fainted. When he woke, no stall, no cook. Just the road. I walk that road every night." },
		},
	},
}

Options.ST_FaceBelieve = {
	Label = "I'll avoid it",
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "I'll keep off that road at night.", "If someone's crying on that road, I'll walk on." },
	Replies = {
		{ Text = "Yes. Please. And don't look back if someone calls.", When = { Nature = Shy } },
		{ Text = "Good. I'd hate to tell your story next.", When = { Nature = Gossip } },
		{ Text = "Mm.", When = { Nature = Stoic } },
		{ Text = "Or walk it with a lantern and a friend. That's what I do now.", When = { Nature = Bold } },
	},
}

Options.ST_FaceMock = {
	Label = "Face like an egg?",
	Mood = -3,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "A face like a boiled egg? Ha!", "Probably just someone with a cloth over their face." },
	Replies = {
		{ Text = "Laugh in daylight, {Sir}. Not on the slope road.", When = { Nature = Coward } },
		{ Text = "*goes quiet* ...My cousin doesn't laugh about it.", When = { Nature = Timid } },
		{ Text = "Maybe so, {Sir}. Maybe so.", When = { Nature = Meek } },
		{ Text = "Then walk it tonight and tell us how it goes!", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "Walk it alone, then.", When = { Nature = { "Stoic", "Proud" } } },
	},
}

Options.ST_YukiEnd = {
	Label = "And the boy?",
	Once = "ST_YukiEnd",
	Trust = 1,
	Next = "ST_Yuki",
	Player = { "And the boy who was spared?", "Did he keep his promise?" },
	Replies = {
		{
			Text = "Years later he married a pale, lovely wife. One winter night he told her the old story.",
			When = { Nature = AnyNature },
			More = {
				"She went white. 'That was me,' she said. 'You promised.'",
				"For the children's sake she let him live. Then she melted away into the snow.",
			},
		},
		{ Text = "He married. Told his wife. She was the snow woman. Gone.", When = { Nature = Stoic } },
	},
}

Options.ST_YukiBelieve = {
	Label = "Sad tale",
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "That's a sad tale.", "She loved him, then. In her way." },
	Replies = {
		{ Text = "It is. I think of her every snowfall.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Sad? Terrifying! Bolt your door in winter, {Sir}.", When = { Nature = Coward } },
		{ Text = "Everyone cries at that one. {Woman} cries every single time.", When = { Nature = Gossip } },
		{ Text = "Mm. Promises.", When = { Nature = Stoic } },
		{ Text = "A tale about keeping your word, {Sir}. That's why the old ones tell it.", When = { Nature = Bold } },
	},
}

Options.ST_YukiMock = {
	Label = "Just a frozen man",
	Mood = -2,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "An old man froze in a storm. That's all.", "Snow women. People will believe anything." },
	Replies = {
		{ Text = "Say that in a blizzard, {Sir}, and see who answers.", When = { Nature = Shy } },
		{ Text = "So unromantic! You'd freeze too, and serve you right.", When = { Nature = Gossip } },
		{ Text = "Maybe.", When = { Nature = Stoic } },
		{ Text = "Then sleep in a hut in a snowstorm and tell me about it.", When = { Nature = Bold } },
	},
}

Options.ST_UmbrellaEnd = {
	Label = "Do they ever stop?",
	Once = "ST_UmbrellaEnd",
	Trust = 1,
	Next = "ST_Umbrella",
	Player = { "What do they do, these old things?", "And then? They just hop about?" },
	Replies = {
		{
			Text = "Once a year they all march together. Pots, sandals, lanterns, drums. The Night Parade.",
			When = { Nature = AnyNature },
			More = { "If you see it, lie flat and hold your breath till it's passed. And mend your things, {Sir}." },
		},
		{ Text = "So we bless old brushes and needles at the temple, and thank them. Then they rest.", When = { Job = Crafts } },
	},
}

Options.ST_UmbrellaBelieve = {
	Label = "I'll mend things",
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "I'll mend my sandals instead of tossing them.", "I'll thank my old things, then." },
	Replies = {
		{ Text = "Good. Treat things kindly and they treat you kindly.", When = { Nature = { "Meek", "Timid" } } },
		{ Text = "And never leave a broken lantern lying about. Never.", When = { Nature = Coward } },
		{ Text = "Ha! A swordsman thanking his sandals. I'll tell everyone.", When = { Nature = Gossip } },
		{ Text = "Mm. Good habit.", When = { Nature = Stoic } },
		{ Text = "Your sword most of all. It's older than both of us, I'd wager.", When = { Nature = Bold } },
	},
}

Options.ST_UmbrellaMock = {
	Label = "Hopping umbrellas?",
	Mood = -2,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "A hopping umbrella with a tongue? Ha!", "Next you'll tell me my sandals talk." },
	Replies = {
		{ Text = "Laugh. Your sandals heard that, {Sir}.", When = { Nature = Shy } },
		{ Text = "Ha! Fine, but don't come crying when your old hat licks you.", When = { Nature = Gossip } },
		{ Text = "*shrugs*", When = { Nature = Stoic } },
		{ Text = "Laugh. My grandfather laughed too, till his old drum beat by itself.", When = { Nature = Bold } },
	},
}

-- Omens, by day

Options.ST_Omens = {
	Label = "Any omens lately?",
	Show = { Time = Daytime, Weather = Dry, NoFlag = "ST_S2" },
	Sets = { "ST_S2@300" },
	Trust = 1,
	Next = "ST_OmenNode",
	Player = { "Seen any omens lately?", "Are folk here superstitious?" },
	Replies = {
		{ Text = "A crow sat on my roof three mornings running. Three, {Sir}! Someone's going to die.", When = { Nature = Coward } },
		{ Text = "My sandal thong snapped this morning. That's... that's bad luck, isn't it?", When = { Nature = Timid } },
		{ Text = "I cut my nails after dark last night. Mother always said it shortens your parents' lives.", When = { Nature = Meek } },
		{ Text = "{Woman} found a white snake in her storehouse! That's luck. She won't stop bragging.", When = { Nature = Gossip } },
		{ Text = "A tea stalk floated upright in my cup. Good luck. Or a stalk.", When = { Nature = Stoic } },
		{ Text = "I don't fret over omens. But I don't whistle at night, either. Snakes come.", When = { Nature = Proud } },
		{ Text = "Someone whistled after dark and a snake did come. I killed it. Omen solved.", When = { Nature = Brave } },
		{ Text = "The Shinsengumi has its own: never hang your spear on the north wall. Never.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "A potter never fires on an unlucky day. The kiln knows, {Sir}.", When = { Job = { "potter" } } },
		{ Text = "You said my omen was chance, {Sir}. Next morning my well bucket broke. Explain that.", When = { Flag = "ST_ChanceOmen" } },
	},
}

Options.ST_OmenChance = {
	Label = "Surely just chance",
	Sets = { "ST_ChanceOmen" },
	Next = "ST_Topics",
	Player = { "Surely that's just chance.", "Omens are coincidence, aren't they?" },
	Replies = {
		{ Text = "Chance! Tell that to the crow!", When = { Nature = Coward } },
		{ Text = "Maybe... I hope so...", When = { Nature = Timid } },
		{ Text = "You're probably right, {Sir}. I worry too much.", When = { Nature = Meek } },
		{ Text = "Chance! {Someone} said that too, and then his roof fell in!", When = { Nature = Gossip } },
		{ Text = "Likely.", When = { Nature = Stoic } },
		{ Text = "Of course. Only fools fret about crows.", When = { Nature = Proud } },
		{ Text = "Agreed. Make your own luck, I say.", When = { Nature = Brave } },
	},
}

Options.ST_OmenWard = {
	Label = "How to ward it?",
	Sets = { "ST_WardedOmen" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "How do you ward it off?", "Is there a cure for bad luck?" },
	Replies = {
		{ Text = "Salt at the doorway, {Sir}. A little pile each side. I'll do it tonight. Twice.", When = { Nature = Coward } },
		{ Text = "A charm from the shrine... {Priest} sells them. I'll buy one. Maybe two.", When = { Nature = Timid } },
		{ Text = "Pray, and be kind to someone. Luck goes where kindness goes, they say.", When = { Nature = Meek } },
		{ Text = "Throw beans at the door and shout 'Demons out!' Works for {Woman}'s husband!", When = { Nature = Gossip } },
		{ Text = "Salt. A prayer. Then forget it.", When = { Nature = Stoic } },
		{ Text = "My family keeps a charm from the great shrine at Ise. Nothing ill comes near us.", When = { Nature = Proud } },
		{ Text = "Spit, curse it, and walk on. Bad luck hates being ignored.", When = { Nature = Brave } },
	},
}

Options.ST_OmenMine = {
	Label = "My luck's bad too",
	Trust = 1,
	Mood = 1,
	Next = "ST_Topics",
	Player = { "My luck's been rotten lately too.", "Bad luck follows me like a stray dog." },
	Replies = {
		{ Text = "Then don't stand so close! ...Sorry, sorry. That was rude.", When = { Nature = Coward } },
		{ Text = "Oh... then we're the same. That's a comfort, somehow.", When = { Nature = Timid } },
		{ Text = "I'll say a prayer for you too, {Sir}. It costs nothing.", When = { Nature = Meek } },
		{ Text = "Tell me everything! Bad luck stories are the best ones.", When = { Nature = Gossip } },
		{ Text = "It turns. It always turns.", When = { Nature = Stoic } },
		{ Text = "Bad luck is for those who expect it, {Sir}.", When = { Nature = Proud } },
		{ Text = "Then make it work for its supper. Bad luck tires.", When = { Nature = Brave } },
	},
}

-- The shrine, once the first topic of the slot is spent

Options.ST_Shrine = {
	Label = "The shrine's kami",
	Show = { Time = Daytime, Flag = "ST_S2", NoFlag = "ST_S2b" },
	Sets = { "ST_S2b@300" },
	Trust = 1,
	Next = "ST_ShrineNode",
	Player = { "Tell me about the shrine here.", "Which kami watches over this village?" },
	Replies = {
		{ Text = "The rice kami. Comes down from the mountain each spring, back up each autumn.", When = { Job = Growers } },
		{ Text = "Never spit in the river, {Sir}. The river kami has a long memory.", When = { Job = Water } },
		{ Text = "The forge has its own kami. Fire's a god, {Sir}. Treat it like one.", When = { Job = { "blacksmith" } } },
		{ Text = "I pray every morning. Twice when the tax men are coming.", When = { Nature = Coward } },
		{ Text = "The stone foxes at the gate watch you... I always bow to them.", When = { Nature = Timid } },
		{ Text = "{Priest} keeps it. I sweep the steps when I can. It's the least I can do.", When = { Nature = Meek } },
		{ Text = "{Priest} says it's the mountain god. Grandmother said a drowned princess. Much better!", When = { Nature = Gossip } },
		{ Text = "A god. A rope. A bell. We pray.", When = { Nature = Stoic } },
		{ Text = "My family gave the stone lanterns at the gate. Look for our name.", When = { Nature = Proud } },
		{ Text = "I don't ask the kami for much. Just to see me coming.", When = { Nature = Brave } },
		{ Text = "Since we prayed together, my luck's been good. Truly, {Sir}.", When = { Flag = "ST_Prayed" } },
		{ Text = "Come to sneer at the kami again, {Sir}?", When = { Flag = "ST_MockedKami" } },
	},
}

Options.ST_ShrinePray = {
	Label = "Pray (5 Tetsu)",
	Once = "ST_Prayed",
	Spend = 5,
	Sets = { "ST_Prayed" },
	Clears = { "ST_MockedKami" },
	Bond = 3,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "Let's both make an offering.", "*drops coins in the offering box and claps twice*" },
	Replies = {
		{ Text = "*claps too, eyes shut tight* ...Now nothing bad can happen. Right?", When = { Nature = Coward } },
		{ Text = "*bows beside you, very still* ...Thank you, {Sir}.", When = { Nature = Timid } },
		{ Text = "You offered for both of us? {Sir}, I don't know what to say.", When = { Nature = Meek } },
		{ Text = "What did you wish for? You can tell me. I'll only tell one person.", When = { Nature = Gossip } },
		{ Text = "*bows. Claps. Bows.* ...Good.", When = { Nature = Stoic } },
		{ Text = "A proper offering. The kami will remember you, {Sir}. So will I.", When = { Nature = Proud } },
		{ Text = "Ha! Two claps, loud enough to wake the god. Good!", When = { Nature = Brave } },
	},
}

Options.ST_ShrineOften = {
	Label = "Do you pray often?",
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Do you pray often?", "What do you ask the kami for?" },
	Replies = {
		{ Text = "Every day! For safety. Mostly for safety. Only for safety.", When = { Nature = Coward } },
		{ Text = "When no one's watching... I ask for courage.", When = { Nature = Timid } },
		{ Text = "For my family. Never for me, {Sir}. That would be greedy.", When = { Nature = Meek } },
		{ Text = "Every morning, on the way to the well. It's where you hear everything.", When = { Nature = Gossip } },
		{ Text = "New Year. Harvest. When it matters.", When = { Nature = Stoic } },
		{ Text = "Properly, at the proper times. My family has always led the festival prayers.", When = { Nature = Proud } },
		{ Text = "I thank them. I don't beg. They like that better, I think.", When = { Nature = Brave } },
		{ Text = "Before every night watch. A quick bow at the gate.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_ShrineMock = {
	Label = "Kami don't care",
	Sets = { "ST_MockedKami" },
	Clears = { "ST_Prayed" },
	Trust = -1,
	Mood = -3,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "The kami don't care about us.", "Prayers never fed anyone." },
	Replies = {
		{ Text = "Don't! Not out loud, not here!", When = { Nature = Coward } },
		{ Text = "*makes a quick warding sign and looks away*", When = { Nature = Timid } },
		{ Text = "Maybe not, {Sir}. But it helps me.", When = { Nature = Meek } },
		{ Text = "Ooh. Wait till {Priest} hears that one.", When = { Nature = Gossip } },
		{ Text = "Maybe. I pray anyway.", When = { Nature = Stoic } },
		{ Text = "Mind your tongue near the shrine, {Sir}. Some of us were raised properly.", When = { Nature = Proud } },
		{ Text = "Then why are you still alive, wandering roads full of bandits? Think on it.", When = { Nature = Brave } },
	},
}

----------------------------------------------------------------------------------------------------
-- Slot 3: something lighter. Riddles, jokes, songs, taxes and dreams of the road.
----------------------------------------------------------------------------------------------------

-- Riddles: each is posed once per NPC (ST_R<n>) and has its own node of answers. A wrong answer is
-- teased and the player may guess again; a second wrong answer (ST_R<n>Miss) gives the answer away.

local function Riddle(Text: string, Nature: { string }?, Job: { string }?, Key: string, Role: { string }?): Entry
	return { Text = Text, When = { Nature = Nature, Job = Job, Role = Role, NoFlag = Key }, Sets = { Key }, Next = Key .. "Node" }
end

local RiddleReplies: { Entry } = {
	Riddle("Here's one. I have a mouth but never eat, a bed but never sleep. What am I?", { "Gossip", "Brave", "Meek", "Stoic" }, nil, "ST_R1"),
	Riddle("A ferryman's riddle: I run all day and never leave my bed. What am I?", nil, Water, "ST_R1"),
	Riddle("The more of me you take, the more of me you leave behind. What am I?", { "Proud", "Timid", "Coward", "Gossip" }, nil, "ST_R2"),
	Riddle("Every traveller makes me, and every traveller leaves me. What am I?", nil, Road, "ST_R2"),
	Riddle("I've a neck but no head, and I'm emptied at every festival. What am I?", { "Brave", "Proud", "Gossip" }, nil, "ST_R3"),
	Riddle("I've a neck but no head, and the guests empty me all night. What am I?", nil, Kitchen, "ST_R3"),
	Riddle("Rich and poor can catch me, but no one can throw me. What am I?", { "Meek", "Coward", "Stoic", "Timid" }, nil, "ST_R4"),
	Riddle("Water is my mother, and my mother kills me. What am I?", { "Stoic", "Proud", "Timid" }, nil, "ST_R5"),
	Riddle("A woodcutter's riddle: born of water, killed by water, and in winter I'm everywhere.", nil, Woods, "ST_R5"),
	Riddle("I have many teeth, but I never bite. I make the ladies prettier. What am I?", { "Gossip", "Meek", "Coward" }, nil, "ST_R6"),
	Riddle("I follow you all day. At noon I hide under your feet. At night I'm gone. What am I?", { "Brave", "Stoic", "Timid", "Proud" }, nil, "ST_R7"),
	Riddle("A watchman's riddle: I walk beside you all day, I'm gone at night, and I never speak.", AnyNature, nil, "ST_R7", Guard),

	"You've cracked all mine, {Sir}. Give me a season to think up more.",
	"No more riddles in this head, {Sir}. Ask {Neighbor}. {Neighbor.HeCap} has a cruel one.",
}

local function RightReplies(Flourish: string): { Entry }
	return {
		{ Text = "Oh! You got it. Cleverer than me, {Sir}.", When = { Nature = Coward }, More = { Flourish } },
		{ Text = "Y-yes! That's it! You're quick, {Sir}.", When = { Nature = Timid }, More = { Flourish } },
		{ Text = "Well done, {Sir}. I never guessed it myself, the first time.", When = { Nature = Meek }, More = { Flourish } },
		{ Text = "Right! I'll tell everyone the swordsman's as sharp as the sword!", When = { Nature = Gossip }, More = { Flourish } },
		{ Text = "*a slow nod* Right.", When = { Nature = Stoic }, More = { Flourish } },
		{ Text = "Hm. Correct. That one's never been solved so fast.", When = { Nature = Proud }, More = { Flourish } },
		{ Text = "Ha! Right! A head on you as well as a sword.", When = { Nature = Brave }, More = { Flourish } },
		{ Text = "Right at last! I was starting to worry about you, {Sir}.", When = { Flag = "ST_Fooled" }, More = { Flourish } },
	}
end

local function Right(Label: string, Player: { Entry }, Flourish: string): Option
	return {
		Label = Label,
		Sets = { "ST_Solved" },
		Trust = 2,
		Mood = 5,
		Next = "ST_Topics",
		Player = Player,
		Replies = RightReplies(Flourish),
	}
end

local function Wrong(Label: string, Player: { Entry }, Key: string, Answer: string): Option
	local Miss = Key .. "Miss"
	local Again = Key .. "Node"
	return {
		Label = Label,
		Once = Key .. "_" .. (Label:gsub("%W", "")),
		Next = Again,
		Player = Player,
		Replies = {
			{ Text = "N-no, I'm afraid not. Try again? Please don't be cross.", When = { Nature = Coward, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "Um... no. Sorry. Once more?", When = { Nature = Timid, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "Not quite, {Sir}. Forgive me. Try again?", When = { Nature = Meek, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "Ha! Wrong! Oh, that's going round the village. Guess again!", When = { Nature = Gossip, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "No. Again.", When = { Nature = Stoic, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "Wrong. I expected better of you. Again.", When = { Nature = Proud, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "Ha! Not even close! Another swing?", When = { Nature = Brave, NoFlag = Miss }, Sets = { Miss } },
			{ Text = "No... it's " .. Answer .. ". Sorry! It's a hard one.", When = { Nature = Shy, Flag = Miss }, Sets = { "ST_Fooled" }, Next = "ST_Topics" },
			{ Text = "Wrong twice! It's " .. Answer .. "! Wait till everyone hears.", When = { Nature = Gossip, Flag = Miss }, Sets = { "ST_Fooled" }, Next = "ST_Topics" },
			{ Text = "No. " .. Answer .. ".", When = { Nature = Stoic, Flag = Miss }, Sets = { "ST_Fooled" }, Next = "ST_Topics" },
			{ Text = "Ha! " .. Answer .. "! You owe me a cup of sake for that.", When = { Nature = Bold, Flag = Miss }, Sets = { "ST_Fooled" }, Next = "ST_Topics" },
		},
	}
end

local function GiveUp(Answer: string): Option
	local Upper = Answer:sub(1, 1):upper() .. Answer:sub(2)
	return {
		Label = "I give up",
		Sets = { "ST_Fooled" },
		Next = "Talk",
		Player = { "I give up. What is it?", "You've got me. Tell me." },
		Replies = {
			{ Text = "Already? " .. Upper .. ", {Sir}! ...Sorry. It's an easy one, once you know.", When = { Nature = Shy } },
			{ Text = "Ha! " .. Upper .. "! Oh, I'll be telling that one at the well.", When = { Nature = Gossip } },
			{ Text = Upper .. ".", When = { Nature = Stoic } },
			{ Text = "Giving up, a swordsman? " .. Upper .. ". Think harder next time.", When = { Nature = Proud } },
			{ Text = "Ha! " .. Upper .. "! Don't sulk, {Sir}. Next time.", When = { Nature = Brave } },
		},
	}
end

Options.ST_Riddle = {
	Label = "Know any riddles?",
	Show = { Time = { "Morning" }, NoFlag = "ST_S3" },
	Sets = { "ST_S3@300" },
	Next = "ST_Topics",
	Player = { "Know any good riddles?", "Test me. Give me a riddle.", { Text = "Riddle me again. I'm ready this time.", When = { Flag = "ST_Fooled" } } },
	Replies = RiddleReplies,
}
Options.ST_Riddle2 = Alike(Options.ST_Riddle, nil, { Time = { "Day" }, Weather = Clear, Flag = "ST_S3", NoFlag = "ST_S3b" }, { "ST_S3b@300" })
Options.ST_RiddleRematch = Alike(Options.ST_Riddle, "Let's hear it")

Options.ST_R1Right = Right("A river", { "A river!", "It's a river." }, "Mouth at the sea, a bed of stones. Our own river, {Sir}.")
Options.ST_R1A = Wrong("A grave", { "A grave?", "Is it a grave?" }, "ST_R1", "a river")
Options.ST_R1B = Wrong("A lazy monk", { "A lazy monk.", "The temple's lazy monk?" }, "ST_R1", "a river")
Options.ST_R1Give = GiveUp("a river")

Options.ST_R2Right = Right("Footsteps", { "Footsteps.", "Your footsteps!" }, "The more you walk, the more you leave. Like you, {Sir}, on the road.")
Options.ST_R2A = Wrong("Debts", { "Debts?", "Debts. Take more, leave more." }, "ST_R2", "footsteps")
Options.ST_R2B = Wrong("Rice", { "Rice.", "Is it rice?" }, "ST_R2", "footsteps")
Options.ST_R2Give = GiveUp("footsteps")

Options.ST_R3Right = Right("A sake flask", { "A sake flask!", "A sake bottle, surely." }, "Long neck, no head, empty by midnight. Like half the village at Obon.")
Options.ST_R3A = Wrong("A crane", { "A crane?", "A crane. A headless one?" }, "ST_R3", "a sake flask")
Options.ST_R3B = Wrong("The headman", { "The headman.", "Is it the headman?" }, "ST_R3", "a sake flask")
Options.ST_R3Give = GiveUp("a sake flask")

Options.ST_R4A = Wrong("A fish", { "A fish?", "You catch a fish." }, "ST_R4", "a cold")
Options.ST_R4Right = Right("A cold", { "A cold!", "You catch a cold. It's a cold." }, "Everyone catches one each winter, and nobody can throw it at their neighbour.")
Options.ST_R4B = Wrong("A thief", { "A thief.", "The guards catch a thief?" }, "ST_R4", "a cold")
Options.ST_R4Give = GiveUp("a cold")

Options.ST_R5A = Wrong("A frog", { "A frog?", "A frog. Born in water." }, "ST_R5", "ice")
Options.ST_R5B = Wrong("A fish", { "A fish.", "Is it a fish?" }, "ST_R5", "ice")
Options.ST_R5Right = Right("Ice", { "Ice!", "It's ice. Water melts it." }, "Water's child, and water swallows it again come spring.")
Options.ST_R5Give = GiveUp("ice")

Options.ST_R6A = Wrong("An old dog", { "An old dog?", "A toothless old dog." }, "ST_R6", "a comb")
Options.ST_R6Right = Right("A comb", { "A comb!", "It's a comb." }, "A comb, {Sir}. Teeth all along it, and never a bite.")
Options.ST_R6B = Wrong("A rice bale", { "A rice bale.", "Is it a bale of rice?" }, "ST_R6", "a comb")
Options.ST_R6Give = GiveUp("a comb")

Options.ST_R7A = Wrong("A debt", { "A debt?", "A debt. It follows you everywhere." }, "ST_R7", "your shadow")
Options.ST_R7B = Wrong("A stray cat", { "A stray cat.", "That stray cat by the well?" }, "ST_R7", "your shadow")
Options.ST_R7Right = Right("My shadow", { "My shadow.", "It's a shadow!" }, "Even a swordsman can't cut that one loose, {Sir}.")
Options.ST_R7Give = GiveUp("your shadow")

-- Jokes: each NPC knows a few, told once each (ST_J<n>). The player laughs, groans or tells one back.

local function Joke(Text: string, Nature: { string }?, Job: { string }?, Key: string, More: { string }, Role: { string }?): Entry
	return {
		Text = Text,
		When = { Nature = Nature, Job = Job, Role = Role, NoFlag = Key },
		Sets = { Key },
		Next = "ST_JokeNode",
		More = More,
	}
end

local JokeReplies: { Entry } = {
	Joke("A peddler sells a man a flea cure. 'How do I use it?' 'Easy. Catch the flea...'", { "Gossip", "Brave", "Proud" }, nil, "ST_J1", {
		"'...open its mouth, and put one grain of powder on its tongue.' Ha!",
	}),
	Joke("I sold a man a flea cure once. 'How do I use it?' I said, 'First, catch the flea...'", nil, Road, "ST_J1", {
		"'...then a pinch on its tongue. Never fails.' He's still out there, chasing fleas. Ha!",
	}),
	Joke("A miser falls ill. Doctor says, 'This medicine will cure you, but it's dear.'", { "Gossip", "Meek", "Stoic" }, nil, "ST_J2", {
		"The miser says, 'Dear? Then I'll get better on my own, thank you.' And he did! Out of spite.",
	}),
	Joke("Why won't anyone gamble with a tanuki?", { "Timid", "Brave", "Coward" }, nil, "ST_J3", {
		"Because when you win, it pays you in leaves! Hee... that's the joke.",
	}),
	Joke("A thief breaks into a poor man's house at night. The poor man wakes up and laughs.", { "Coward", "Meek", "Proud" }, nil, "ST_J4", {
		"'You hope to find something here in the dark? I can't find anything in broad daylight!'",
	}),
	Joke("The headman made the scarecrow head of the field. Best worker he ever had.", { "Timid", "Gossip", "Brave" }, nil, "ST_J5", {
		"Never once asked for rice. Never once talked back. Never once moved, mind you.",
	}),
	Joke("Why does the Shinsengumi carry lanterns at night, {Sir}?", AnyNature, nil, "ST_J6", {
		"So the thieves know exactly where not to be. *sighs* That's not a joke, that's my job.",
	}, Guard),
	Joke("A joke. Hm. A man once asked me for a joke. I said nothing.", Stoic, nil, "ST_J7", {
		"He laughed. So that's my joke.",
	}),
	Joke("My neighbour bought a rooster to wake him at dawn. Proud of it, he was.", { "Gossip", "Proud", "Meek" }, nil, "ST_J8", {
		"The rooster sleeps till noon. Now my neighbour wakes it. Ha!",
	}),

	{ Text = "I'm out of jokes, {Sir}. You've had every one I own.", Next = "ST_Topics" },
	{ Text = "No more jokes. You'll have to make do with my face.", Next = "ST_Topics" },
}

Options.ST_Joke = {
	Label = "Heard any jokes?",
	Show = { Time = { "Day" }, Weather = Clear, NoFlag = "ST_S3" },
	Sets = { "ST_S3@300" },
	Next = "ST_Topics",
	Player = { "Heard any good jokes lately?", "Make me laugh. You look like you could." },
	Replies = JokeReplies,
}
Options.ST_Joke2 = Alike(Options.ST_Joke, nil, { Time = { "Day" }, Weather = Wet, Flag = "ST_S3", NoFlag = "ST_S3b" }, { "ST_S3b@300" })

Options.ST_JokeLaugh = {
	Label = "Laugh",
	Trust = 1,
	Mood = 4,
	Next = "ST_Topics",
	Player = { "*laughs out loud*", "Ha! That's a good one." },
	Replies = {
		{ Text = "You laughed! Oh, good. I was afraid you'd draw on me.", When = { Nature = Coward } },
		{ Text = "*beams* I practised that one.", When = { Nature = Timid } },
		{ Text = "You're too kind, {Sir}. It's an old one.", When = { Nature = Meek } },
		{ Text = "Isn't it? {Someone} told it to me. Well, I tell it better.", When = { Nature = Gossip } },
		{ Text = "*the corner of the mouth twitches*", When = { Nature = Stoic } },
		{ Text = "Of course it's good. I only tell good ones.", When = { Nature = Proud } },
		{ Text = "Ha! Now we're friends. That's how it works.", When = { Nature = Brave } },
	},
}

Options.ST_JokeGroan = {
	Label = "Groan",
	Mood = -1,
	Next = "ST_Topics",
	Player = { "*groans*", "That was terrible." },
	Replies = {
		{ Text = "Oh... sorry. I'm no good at jokes.", When = { Nature = Shy } },
		{ Text = "Terrible! Then why are you smiling, {Sir}?", When = { Nature = Gossip } },
		{ Text = "Mm. It is.", When = { Nature = Stoic } },
		{ Text = "Hmph. It's funnier in my village dialect.", When = { Nature = Proud } },
		{ Text = "Ha! The groan's the best part. I win.", When = { Nature = Brave } },
	},
}

Options.ST_JokeTell = {
	Label = "Tell one back",
	Sets = { "ST_TheirJoke" },
	Trust = 1,
	Mood = 3,
	Next = "ST_Topics",
	Player = {
		"A ronin tries to sell his sword. 'Never been used!' he says. 'That's why I'm so hungry.'",
		"A monk takes two rice bowls. 'Why two?' 'One for rice. One for the rice I mustn't want.'",
		"I asked a carp the road to Kyoto. It said, 'Upstream, like everybody else.'",
		"A samurai's horse wouldn't cross a bridge. So he carried it. Now the horse won't walk at all.",
	},
	Replies = {
		{ Text = "*giggles behind a hand* That's... that's good, {Sir}.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "Ha! Ha... is it alright to laugh at that? It is? Ha!", When = { Nature = Coward } },
		{ Text = "Ha! I'm stealing that one. Everyone will think it's mine.", When = { Nature = Gossip } },
		{ Text = "...Heh.", When = { Nature = Stoic } },
		{ Text = "Hm. Passable. For a traveller.", When = { Nature = Proud } },
		{ Text = "Ha! Again, louder, so {Neighbor} can hear!", When = { Nature = Brave } },
		{ Text = "I told your last one to {Neighbor}. {Neighbor.HeCap} stared at me like a carp. This one's better.", When = { Flag = "ST_TheirJoke" } },
	},
}

-- Taxes: the villagers grumble; the watch serves the ones collecting.

Options.ST_Taxes = {
	Label = "These taxes...",
	Show = { Time = { "Day" }, Weather = Wet, NoFlag = "ST_S3" },
	Sets = { "ST_S3@300" },
	Trust = 1,
	Next = "ST_TaxNode",
	Player = { "How heavy are the taxes here?", "Have the tax men been round yet?" },
	Replies = {
		{ Text = "Five bales of ten to the lord, {Sir}. Then the clerk's 'spillage'. Then we eat.", When = { Job = Growers } },
		{ Text = "They tax the silk, the mulberry and the shed it's spun in. Next, the worms.", When = { Job = { "silk farmer" } } },
		{ Text = "A tax on every barrel, full or empty. Empty ones too, {Sir}!", When = { Job = { "cooper", "sake brewer" } } },
		{ Text = "Shh... not so loud. The magistrate's clerk has big ears and bigger friends.", When = { Nature = Coward } },
		{ Text = "They came... they always come. We gave what they asked.", When = { Nature = Timid } },
		{ Text = "We manage, {Sir}. The lord must keep his castle, I suppose.", When = { Nature = Meek } },
		{ Text = "Did you hear? {Someone} hid a bale in the well and the clerk found it! Fished it out himself!", When = { Nature = Gossip } },
		{ Text = "Heavy. Always.", When = { Nature = Stoic } },
		{ Text = "We pay our share in full. Some families can't say the same.", When = { Nature = Proud } },
		{ Text = "Heavier every year, and Lord Oda hasn't shown his face in as long.", When = { Nature = Brave } },
		{ Text = "Taxes keep the lord's castle up, {Sir}. And pay me. Not well, but they pay me.", When = { Role = Guard, Nature = AnyNature } },
	},
}
Options.ST_Taxes2 = Alike(Options.ST_Taxes, nil, { Time = { "Morning" }, Flag = "ST_S3", NoFlag = "ST_S3b" }, { "ST_S3b@300" })

Options.ST_TaxRobbery = {
	Label = "It's robbery",
	Show = { Role = Villager },
	Sets = { "ST_TaxGrumble" },
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "Half your rice? That's robbery.", "The lord takes too much." },
	Replies = {
		{ Text = "Shh! Not so loud, {Sir}! Walls have ears and guards have friends!", When = { Nature = Coward } },
		{ Text = "*glances around* ...Yes. But please don't say it here.", When = { Nature = Timid } },
		{ Text = "We manage, {Sir}. We always manage. But... thank you for saying it.", When = { Nature = Meek } },
		{ Text = "Robbery! That's what {Someone} said, before the clerk came calling. Careful.", When = { Nature = Gossip } },
		{ Text = "Yes. And?", When = { Nature = Stoic } },
		{ Text = "The lord takes his due. It's the clerks who pad it. Thieves with brushes.", When = { Nature = Proud } },
		{ Text = "Robbery, yes! Someone should say it to the magistrate's face. Maybe me.", When = { Nature = Brave } },
	},
}

Options.ST_TaxLord = {
	Label = "Lord must eat too",
	Mood = -2,
	Next = "ST_Topics",
	Player = { "The lord has soldiers to feed too.", "Without taxes, who'd keep the bandits off?" },
	Replies = {
		{ Text = "Y-yes, of course, {Sir}. Quite right. I said nothing against the lord.", When = { Nature = Shy } },
		{ Text = "Spoken like someone who doesn't pay them!", When = { Nature = Gossip } },
		{ Text = "Mm. Some truth in that.", When = { Nature = Stoic } },
		{ Text = "Exactly. Order costs rice. Some people forget that.", When = { Nature = Proud } },
		{ Text = "Bandits? We drove off the last ones ourselves. The lord's men came a week late.", When = { Nature = Brave } },
		{ Text = "Exactly, {Sir}. That's what I tell them. They don't listen.", When = { Role = Guard, Nature = AnyNature } },
	},
}

Options.ST_TaxHide = {
	Label = "Hide a few bales?",
	Show = { Role = Villager },
	Sets = { "ST_HidRice" },
	Mood = 1,
	Next = "ST_Topics",
	Player = { "Why not hide a few bales?", "The tax men can't count what they can't find." },
	Replies = {
		{ Text = "Are you mad?! They flogged a man for that! ...How many bales, exactly?", When = { Nature = Coward } },
		{ Text = "I... couldn't. Could I? No. No.", When = { Nature = Timid } },
		{ Text = "Oh, no, {Sir}. I couldn't lie to the lord's men.", When = { Nature = Meek } },
		{ Text = "Half the village does, {Sir}! Don't tell anyone I told you.", When = { Nature = Gossip } },
		{ Text = "*a long look* ...Didn't hear that.", When = { Nature = Stoic } },
		{ Text = "I am not a thief, {Sir}. And neither should you be.", When = { Nature = Proud } },
		{ Text = "*grins* Who says I don't already?", When = { Nature = Brave } },
	},
}

Options.ST_TaxGuardPay = {
	Label = "Paid well?",
	Show = { Role = Guard },
	Trust = 1,
	Mood = 1,
	Next = "ST_Topics",
	Player = { "Does the Shinsengumi get its share, at least?", "Do they pay you well for this?" },
	Replies = {
		{ Text = "Pay? Rice, a roof and a spear. And blame, whenever something goes wrong.", When = { Nature = AnyNature } },
		{ Text = "Enough to eat, not enough to drink. Which is probably wise.", When = { Nature = AnyNature } },
		{ Text = "D-don't ask that, {Sir}. If the captain hears I complained...", When = { Nature = Shy } },
		{ Text = "Less than the clerk who counts the rice! Can you believe it?", When = { Nature = Gossip } },
		{ Text = "Enough.", When = { Nature = Stoic } },
		{ Text = "I don't serve for the pay, {Sir}.", When = { Nature = Bold } },
	},
}

Options.ST_TaxGuardRobbery = {
	Label = "Taxes are robbery",
	Show = { Role = Guard },
	Sets = { "ST_TaxGrumble" },
	Mood = -2,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "The lord's taxes are robbery.", "Half the harvest? The lord's a thief." },
	Replies = {
		{ Text = "Careful, {Sir}. That's the kind of talk I'm paid to remember.", When = { Nature = AnyNature } },
		{ Text = "I didn't hear that. Say it again and I'll have to.", When = { Nature = AnyNature } },
		{ Text = "Please don't say that near me, {Sir}. Please.", When = { Nature = Shy } },
		{ Text = "Ooh. Say that to the magistrate, I'd pay to watch.", When = { Nature = Gossip } },
		{ Text = "Watch your tongue.", When = { Nature = Stoic } },
		{ Text = "One more word against the lord and we'll talk at the guard post.", When = { Nature = Bold } },
		{ Text = "You again with your treason talk. I'm keeping count, {Sir}.", When = { Flag = "ST_TaxGrumble" } },
	},
}

-- Songs, in the evening

Options.ST_Song = {
	Label = "Sing me something",
	Show = { Time = { "Evening" }, NoFlag = "ST_S3" },
	Sets = { "ST_S3@300" },
	Next = "ST_SongNode",
	Player = { "Know any songs? Sing one.", "Every village has a song. What's yours?" },
	Replies = {
		{ Text = "*sings* Plant the seedlings, row on row, the mountain god is watching so...", When = { Job = Growers }, More = { "*sings* ...bend your back and bless the mud, and autumn pays in golden flood!" } },
		{ Text = "*sings* Over the river the boat goes slow, the fish below and the moon also...", When = { Job = Water } },
		{ Text = "*sings low* Stir the mash and mind the vat, the god of sake likes it fat...", When = { Job = { "sake brewer" } } },
		{ Text = "*sings under breath* Lanterns lit at the gate, the watch is long and the dawn is late...", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "*mumbles* I only know the lullaby... *hums it softly, eyes on the road*", When = { Nature = Coward } },
		{ Text = "*very quietly* Firefly, firefly, come over here... the water there is bitter... that's all I know.", When = { Nature = Timid } },
		{ Text = "*sings* The wind in the pines says nothing at all, and still I stop to listen...", When = { Nature = Meek } },
		{ Text = "*sings loudly* The headman's hat flew down the well, and what came up I'll never tell!", When = { Nature = Gossip } },
		{ Text = "*one low line* Snow on the pass. Nobody comes.", When = { Nature = Stoic } },
		{ Text = "*sings well* Our valley's song, sung at every wedding for a hundred years...", When = { Nature = Proud }, More = { "*sings* ...green the hills and deep the river, may this house stand on forever." } },
		{ Text = "*bellows* Heave-ho, heave the rope! Pull the temple bell up the slope!", When = { Nature = Brave } },
		{ Text = "You'll sing with me again? *starts the old song at once*", When = { Flag = "ST_SangWith" } },
		{ Text = "And you won't laugh this time? ...Fine. *sings, glaring*", When = { Flag = "ST_MockedSong" } },
	},
}
Options.ST_Song2 = Alike(Options.ST_Song, nil, { Time = { "Night" }, Flag = "ST_S3", NoFlag = "ST_S3b" }, { "ST_S3b@300" })

Options.ST_SongJoin = {
	Label = "Sing along",
	Sets = { "ST_SangWith" },
	Clears = { "ST_MockedSong" },
	Trust = 2,
	Mood = 4,
	Next = "ST_Topics",
	Player = { "*joins in on the second line*", "*hums along, then sings the end with {N.Him}*" },
	Replies = {
		{ Text = "*sings a little louder now, then laughs* You know it!", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "Oh! You sing well, {Sir}. Much better than me.", When = { Nature = Meek } },
		{ Text = "A swordsman singing! The whole street's looking. Good!", When = { Nature = Gossip } },
		{ Text = "*finishes the verse* ...Mm. Good voice.", When = { Nature = Stoic } },
		{ Text = "Not bad. You held the long note. Few do.", When = { Nature = Proud } },
		{ Text = "Ha! Again, from the top! Louder!", When = { Nature = Brave } },
	},
}

Options.ST_SongClap = {
	Label = "Clap",
	Trust = 1,
	Mood = 2,
	Next = "ST_Topics",
	Player = { "*claps* Well sung.", "*claps politely* Lovely." },
	Replies = {
		{ Text = "Oh... thank you. *red to the ears*", When = { Nature = Shy } },
		{ Text = "I have a better one, but it's not fit for a guest! Ha!", When = { Nature = Gossip } },
		{ Text = "*nods*", When = { Nature = Stoic } },
		{ Text = "Thank you. I know.", When = { Nature = Proud } },
		{ Text = "Ha! Next time you sing, {Sir}.", When = { Nature = Brave } },
	},
}

Options.ST_SongMock = {
	Label = "Spare my ears",
	Sets = { "ST_MockedSong" },
	Clears = { "ST_SangWith" },
	Mood = -4,
	Next = "ST_Topics",
	NextWhenUpset = "Tense",
	Player = { "Please. Spare my ears.", "Was that a song or a sick ox?" },
	Replies = {
		{ Text = "Oh... I'm sorry, {Sir}. I won't again.", When = { Nature = Shy } },
		{ Text = "Rude! My singing is famous. Ask anyone. Well, don't ask anyone.", When = { Nature = Gossip } },
		{ Text = "Hm. Then sing better.", When = { Nature = Stoic } },
		{ Text = "I sang at the headman's wedding, {Sir}. You've no ear at all.", When = { Nature = Proud } },
		{ Text = "Ha! A sick ox! Fair enough. But you'll hear it again.", When = { Nature = Brave } },
	},
}

-- Dreams of the road, at night

Options.ST_Travel = {
	Label = "Dreams of travel?",
	Show = { Time = { "Night" }, NoFlag = "ST_S3" },
	Sets = { "ST_S3@300" },
	Trust = 1,
	Next = "ST_TravelNode",
	Player = { "Ever wanted to see Kyoto? Or Sakai?", "Do you ever dream of leaving?" },
	Replies = {
		{ Text = "I've walked the highway to Kyoto four times, {Sir}. It's mostly mud and inns.", When = { Job = Road } },
		{ Text = "I'd like to see the palace guards in Kyoto. Proper armour, they say. Gold crests.", When = { Role = Guard, Nature = AnyNature } },
		{ Text = "The roads are full of bandits and wolves. I'll dream from here, thank you.", When = { Nature = Coward } },
		{ Text = "Me? I've never been past the next village... I'd get lost.", When = { Nature = Timid } },
		{ Text = "Kyoto, maybe. The old temples. Just once, before I'm old.", When = { Nature = Meek } },
		{ Text = "Kyoto! A million people and every one with a story. I'd never sleep!", When = { Nature = Gossip } },
		{ Text = "Ise. Everyone should go once.", When = { Nature = Stoic } },
		{ Text = "My great-grandfather saw the Golden Pavilion. He described it to us every New Year.", When = { Nature = Proud } },
		{ Text = "The sea! I've never seen it. I'd walk to it tomorrow if I could.", When = { Nature = Brave } },
		{ Text = "Tell me about Kyoto's bridges again, {Sir}. I dream of them now.", When = { Flag = "ST_ToldEdo" } },
	},
}
Options.ST_Travel2 = Alike(Options.ST_Travel, nil, { Time = { "Evening" }, Flag = "ST_S3", NoFlag = "ST_S3b" }, { "ST_S3b@300" })

Options.ST_TravelGo = {
	Label = "You should go",
	Sets = { "ST_Encouraged" },
	Bond = 2,
	Mood = 3,
	Next = "ST_Topics",
	Player = { "You should go. Life's short.", "Save your Tetsu and go." },
	Replies = {
		{ Text = "Me? Alone? ...You really think I could?", When = { Nature = Coward } },
		{ Text = "...Maybe I will. Someday. *smiles at the ground*", When = { Nature = Timid } },
		{ Text = "Someone like me? ...You're kind to say so, {Sir}.", When = { Nature = Meek } },
		{ Text = "I'd have to say goodbye to everyone first! It'd take a year!", When = { Nature = Gossip } },
		{ Text = "...Mm. Maybe.", When = { Nature = Stoic } },
		{ Text = "Of course I could. When I choose to.", When = { Nature = Proud } },
		{ Text = "That's what I keep telling myself! Thank you, {Sir}.", When = { Nature = Brave } },
	},
}

Options.ST_TravelTell = {
	Label = "Tell of Kyoto",
	Sets = { "ST_ToldEdo" },
	Trust = 2,
	Mood = 4,
	Next = "ST_Topics",
	Player = {
		"Kyoto's great bridge is packed from dawn to dusk. Fish sellers, monks, lords in palanquins.",
		"In Kyoto the temples climb the hills, and the bells answer each other at dusk.",
		"On the highway the inns hang red lanterns, and the girls call you in from the road.",
	},
	Replies = {
		{ Text = "*listens, wide-eyed* ...And no one gets lost? With so many people?", When = { Nature = Shy } },
		{ Text = "Go on, go on! What do they wear? What do they eat? Who's courting whom?", When = { Nature = Gossip } },
		{ Text = "*quiet for a while* ...I'd like to see that.", When = { Nature = Stoic } },
		{ Text = "Just as my great-grandfather said! Go on, {Sir}.", When = { Nature = Proud } },
		{ Text = "Ha! That's it. I'm going. Someday. Tell me more.", When = { Nature = Brave } },
	},
}

Options.ST_TravelStay = {
	Label = "Stay home",
	Trust = 1,
	Next = "ST_Topics",
	Player = { "Stay. The roads are cruel.", "Home is better. Believe me." },
	Replies = {
		{ Text = "Yes! I knew it. Thank you, {Sir}. I'll stay right here.", When = { Nature = Coward } },
		{ Text = "...I thought so. *a little sad*", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "You'd know, I suppose. Tell me the worst thing you've seen, then!", When = { Nature = Gossip } },
		{ Text = "Mm. Maybe.", When = { Nature = Stoic } },
		{ Text = "Cruel to the weak, {Sir}. I'll manage.", When = { Nature = Bold } },
	},
}

----------------------------------------------------------------------------------------------------
-- What the NPC brings up by itself: the sky, and callbacks to what the player said before.
----------------------------------------------------------------------------------------------------

Options.ST_RainbowWish = {
	Label = "Make a wish on it",
	Trust = 1,
	Mood = 3,
	Next = "Chat",
	Player = { "Quick, make a wish before it fades.", "A bridge for the kami? Then let's wish on it." },
	Replies = {
		{ Text = "*shuts eyes tight* ...Done. Don't ask what. It won't come true.", When = { Nature = Shy } },
		{ Text = "I wished to know what you wished! Ha. Now tell me.", When = { Nature = Gossip } },
		{ Text = "*a moment, eyes closed* ...Mm.", When = { Nature = Stoic } },
		{ Text = "I wished for the obvious. A long life and a good name.", When = { Nature = Bold } },
	},
}

Options.ST_RainbowLight = {
	Label = "Just sun and rain",
	Mood = -1,
	Next = "Chat",
	Player = { "It's just sunlight through the rain.", "Sun and water, nothing more." },
	Replies = {
		{ Text = "Oh. ...It's still pretty, though. Isn't it?", When = { Nature = Shy } },
		{ Text = "You're no fun at all, {Sir}.", When = { Nature = Gossip } },
		{ Text = "Mm. Still pretty.", When = { Nature = Stoic } },
		{ Text = "And a sword is just iron. Some things are more than what they're made of.", When = { Nature = Bold } },
	},
}

Options.ST_FoxWedWhat = {
	Label = "A fox wedding?",
	Trust = 1,
	Mood = 2,
	Next = "Chat",
	Player = { "A fox wedding? What do you mean?", "Why do you call it that?" },
	Replies = {
		{
			Text = "Rain from a clear sky means the foxes are marrying. They make it rain so no one sees the procession.",
			When = { Nature = AnyNature },
			More = { "Lanterns in the hills, and a bride with a tail under her veil. Don't stare. They hate being watched." },
		},
		{ Text = "The foxes are marrying. Close your eyes when you pass the grove. Please.", When = { Nature = Coward } },
		{ Text = "Didn't you believe me about the fox wife? This is her people's wedding day.", When = { Flag = "ST_BelievedFox" } },
	},
}

Options.ST_FoxWedPeek = {
	Label = "I'd like to see it",
	Mood = 1,
	Next = "Chat",
	Player = { "I'd like to see that procession.", "Where do they march? I'll go look." },
	Replies = {
		{ Text = "No! They'll curse you. Or marry you! Don't!", When = { Nature = Coward } },
		{ Text = "*tugs at your sleeve* Don't... please.", When = { Nature = Timid } },
		{ Text = "Then go quietly, {Sir}, and bow if you see them.", When = { Nature = Meek } },
		{ Text = "Oh, go! And come straight back and tell me everything!", When = { Nature = Gossip } },
		{ Text = "The grove. Don't be seen.", When = { Nature = Stoic } },
		{ Text = "Foolish. But brave. Go on, then.", When = { Nature = Proud } },
		{ Text = "Ha! I'd come with you, if I hadn't work. Tell me if the bride's pretty.", When = { Nature = Brave } },
	},
}

Options.ST_KappaStill = {
	Label = "Still don't buy it",
	Mood = -1,
	Next = "Chat",
	Player = { "Still don't believe it.", "Kappa? Still no." },
	Replies = {
		{ Text = "Then I won't pull you out when it drags you under.", When = { Nature = { "Gossip", "Brave", "Proud" } } },
		{ Text = "*sighs* Stay out of the river, at least.", When = { Nature = { "Coward", "Timid", "Meek" } } },
		{ Text = "Hm. Swim, then.", When = { Nature = Stoic } },
	},
}

Options.ST_KappaMaybe = {
	Label = "Maybe a little...",
	Sets = { "ST_BelievedKappa" },
	Clears = { "ST_MockedKappa" },
	Trust = 1,
	Mood = 3,
	Next = "Chat",
	Player = { "Maybe I'll bow to the river. Just in case.", "...Is a cucumber enough?" },
	Replies = {
		{ Text = "Ha! I knew it. A cucumber, and a bow. You'll live.", When = { Nature = { "Gossip", "Brave", "Proud" } } },
		{ Text = "Oh, good. I worried about you, {Sir}. Truly.", When = { Nature = { "Coward", "Timid", "Meek" } } },
		{ Text = "*a small smile* Wise.", When = { Nature = Stoic } },
	},
}

Options.ST_SongAgainSing = {
	Label = "Sing the verse",
	Sets = { "ST_SangWith" },
	Bond = 2,
	Mood = 4,
	Next = "Chat",
	Player = { "*takes up the verse where {N.He} left it*", "*sings the second verse, loudly*" },
	Replies = {
		{ Text = "*sings the last line with you, then laughs* Every evening, {Sir}. Promise?", When = { Nature = AnyNature } },
		{ Text = "You remembered the words! Oh, that's... that's lovely.", When = { Nature = Shy } },
		{ Text = "*listens, then nods* Good. You remembered.", When = { Nature = Stoic } },
	},
}

Options.ST_SongAgainNot = {
	Label = "Not tonight",
	Mood = -1,
	Next = "Chat",
	Player = { "Not tonight. My throat's dry.", "Some other evening." },
	Replies = {
		{ Text = "Oh. Alright. *hums alone, a bit quieter*", When = { Nature = Shy } },
		{ Text = "Dry throat? I know a cure. It's sold at the teahouse.", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "Mm.", When = { Nature = { "Stoic", "Proud" } } },
	},
}

Options.ST_TravelProud = {
	Label = "I'm glad",
	Bond = 2,
	Mood = 3,
	Next = "Chat",
	Player = { "Good. I'm glad you're going.", "Then you'll go. I knew you would." },
	Replies = {
		{ Text = "Don't tell anyone yet. I'm still... scared. But less.", When = { Nature = Shy } },
		{ Text = "Everyone knows already. I couldn't help it. Ha!", When = { Nature = Gossip } },
		{ Text = "*nods* Spring. When the roads dry.", When = { Nature = Stoic } },
		{ Text = "I'll bring you back something from the road, {Sir}. That's a promise.", When = { Nature = Bold } },
	},
}

Options.ST_TravelWarn = {
	Label = "Mind the roads",
	Trust = 1,
	Mood = 1,
	Next = "Chat",
	Player = { "Travel with others. The roads are hard.", "Join a pilgrim band. Safer that way." },
	Replies = {
		{ Text = "With others. Yes. A big group. The biggest.", When = { Nature = Coward } },
		{ Text = "I will, {Sir}. Thank you for worrying.", When = { Nature = { "Timid", "Meek" } } },
		{ Text = "A pilgrim band! More people to talk to on the way. Perfect.", When = { Nature = Gossip } },
		{ Text = "Mm. Sensible.", When = { Nature = Stoic } },
		{ Text = "Let the bandits come. I've a staff, and a temper.", When = { Nature = Bold } },
	},
}

Options.ST_EdoMore = {
	Label = "Tell more of Kyoto",
	Trust = 1,
	Mood = 3,
	Next = "Chat",
	Player = {
		"In Kyoto they sell food on every corner: noodles, eel, sushi from little stalls.",
		"The fire watchtowers stand over every quarter, with a bell to ring at the first smoke.",
		"Kabuki in Kyoto lasts all day. People bring their lunch and cry at the same parts.",
	},
	Replies = {
		{ Text = "*sighs* Food on every corner... I'd be fat as a tanuki.", When = { Nature = { "Timid", "Meek", "Coward" } } },
		{ Text = "All day! And everyone crying! I'd watch the audience, not the stage.", When = { Nature = Gossip } },
		{ Text = "*listens, eyes far away* ...One day.", When = { Nature = Stoic } },
		{ Text = "One day I'll tell you what I saw there, {Sir}. Just wait.", When = { Nature = Bold } },
	},
}

Options.ST_OmenAfterGlad = {
	Label = "Glad it worked",
	Trust = 1,
	Mood = 2,
	Next = "Chat",
	Player = { "Good. I'm glad it worked.", "The salt did its job, then." },
	Replies = {
		{ Text = "I'll keep a pile there forever now. Thank you, {Sir}.", When = { Nature = Shy } },
		{ Text = "I told everyone your cure! Now half the street's salted.", When = { Nature = Gossip } },
		{ Text = "Mm.", When = { Nature = Stoic } },
		{ Text = "Well. I'd have been fine anyway. But thank you.", When = { Nature = Bold } },
	},
}

Options.ST_OmenAfterLuck = {
	Label = "Maybe just luck",
	Mood = -1,
	Next = "Chat",
	Player = { "Maybe it was just luck.", "Nothing was ever going to happen." },
	Replies = {
		{ Text = "Don't say that! You'll undo it!", When = { Nature = Shy } },
		{ Text = "Luck, salt, what's the difference? It worked!", When = { Nature = Gossip } },
		{ Text = "Maybe.", When = { Nature = Stoic } },
		{ Text = "Then the salt cost nothing. Fine by me.", When = { Nature = Bold } },
	},
}

Options.ST_RiceKeep = {
	Label = "Your secret's safe",
	Sets = { "ST_RiceSecret" },
	Bond = 4,
	Mood = 2,
	Next = "Chat",
	Player = { "Your secret's safe with me.", "I heard nothing. Ever." },
	Replies = {
		{ Text = "*breathes out* Thank you. Thank you, {Sir}. I'll sleep tonight.", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "I knew I could trust you! ...Don't tell {Woman}, she can't keep anything.", When = { Nature = Gossip } },
		{ Text = "*nods once* Good.", When = { Nature = Stoic } },
		{ Text = "Ha! Partners in crime. Come by when it's eaten, there's a rice ball in it for you.", When = { Nature = Brave } },
	},
}

Options.ST_RiceWarn = {
	Label = "That's dangerous",
	Trust = 1,
	Next = "Chat",
	Player = { "That's dangerous. Be careful.", "If the clerk finds it, you'll be flogged." },
	Replies = {
		{ Text = "I know! I know. I'll move it tonight. Or tomorrow. Or...", When = { Nature = { "Coward", "Timid" } } },
		{ Text = "The clerk? He couldn't find his own feet. Don't worry.", When = { Nature = { "Gossip", "Brave" } } },
		{ Text = "I know.", When = { Nature = Stoic } },
	},
}

Options.ST_SnowballBack = {
	Label = "Throw one back",
	Trust = 1,
	Mood = 4,
	Next = "Chat",
	Player = { "*packs a snowball and lets fly*", "*ducks, then fires back*" },
	Replies = {
		{ Text = "Ah! *laughing* Truce! Truce, {Sir}!", When = { Nature = Shy } },
		{ Text = "Ha! Everyone's watching! Now you've done it!", When = { Nature = Gossip } },
		{ Text = "*wipes snow off calmly* ...Even.", When = { Nature = Stoic } },
		{ Text = "You'll pay for that! *scoops more* Ha!", When = { Nature = Bold } },
	},
}

Options.ST_SnowballTruce = {
	Label = "Truce! Truce!",
	Mood = 2,
	Next = "Chat",
	Player = { "Truce! I yield!", "Alright, alright! You win!" },
	Replies = {
		{ Text = "I... I win? Oh. I've never won anything.", When = { Nature = Shy } },
		{ Text = "The swordsman surrenders! I'll tell everyone!", When = { Nature = Gossip } },
		{ Text = "*nods, satisfied*", When = { Nature = Stoic } },
		{ Text = "Ha! A wise retreat, {Sir}. Remember it.", When = { Nature = Bold } },
	},
}

Options.ST_WishYes = {
	Label = "It came true",
	Mood = 3,
	Trust = 1,
	Next = "Chat",
	Player = { "It did, in a way.", "I think it's coming true." },
	Replies = {
		{ Text = "Really? Then maybe mine will too. *smiles*", When = { Nature = Shy } },
		{ Text = "What was it?! You can tell me now it's come true. That's the rule.", When = { Nature = Gossip } },
		{ Text = "Good.", When = { Nature = Stoic } },
		{ Text = "Then the stars like you, {Sir}. Use it while it lasts.", When = { Nature = Bold } },
	},
}

Options.ST_WishNotYet = {
	Label = "Not yet",
	Trust = 1,
	Next = "Chat",
	Player = { "Not yet.", "Still waiting on it." },
	Replies = {
		{ Text = "Write it on a strip at Tanabata. The Weaver reads them all.", When = { Nature = AnyNature } },
		{ Text = "Mine neither. We'll wait together, {Sir}.", When = { Nature = Shy } },
		{ Text = "Wishes are slow. Like rice.", When = { Nature = Stoic } },
	},
}

local Openers: { Dialogue.Opener } = {
	{
		Id = "ST_OpSunset",
		When = { Weather = Clear, Time = { "Evening" }, Standing = Civil, Attitude = Calm },
		Chance = 0.7,
		Node = "ST_SunsetNode",
		Lines = {
			{ Text = "Look at that sky, {Sir}. Red as a ripe persimmon.", When = { Nature = AnyNature } },
			{ Text = "Stop a moment, {Sir}. Look west. Worth it, isn't it?", When = { Nature = AnyNature } },
			{ Text = "Pretty sky. Means the dark's coming, though...", When = { Nature = Coward } },
			{ Text = "*points at the sunset* ...Look.", When = { Nature = { "Timid", "Stoic" } } },
			{ Text = "The whole valley's gone gold, {Sir}! Everyone's stopped to stare.", When = { Nature = Gossip } },
		},
	},
	{
		Id = "ST_OpFirstSnow",
		When = { Weather = { "Snow" }, Season = { "Winter" }, Standing = Civil, Attitude = Calm },
		Node = "ST_SnowNode",
		Lines = {
			{ Text = "Snow! The first real snow, I think. Look, {Sir}, on your sleeve!", When = { Nature = AnyNature } },
			{ Text = "It's snowing... The children will be out of their minds.", When = { Nature = AnyNature } },
			{ Text = "Snow. Mm. Winter's here.", When = { Nature = Stoic } },
			{ Text = "Snow already? The woodpile's not half high enough...", When = { Nature = { "Coward", "Meek" } } },
		},
	},
	{
		Id = "ST_OpRainbow",
		When = { Weather = Clear, Time = { "Day" }, Season = { "Spring", "Summer" }, Standing = Civil, Attitude = Calm },
		Chance = 0.4,
		Node = "ST_RainbowNode",
		Lines = {
			{ Text = "{Sir}, look! A rainbow over the paddies! A bridge for the kami, they say.", When = { Nature = AnyNature } },
			{ Text = "A rainbow! Quick, before it fades. My {N.Mother} always made us wish on them.", When = { Nature = AnyNature } },
			{ Text = "*tugs at your sleeve and points* ...A rainbow.", When = { Nature = { "Timid", "Stoic" } } },
		},
	},
	{
		Id = "ST_OpStars",
		When = { Weather = Clear, Time = { "Night" }, Standing = Civil, Attitude = Calm },
		Chance = 0.7,
		Node = "ST_StarsNode",
		Lines = {
			{ Text = "Can't sleep either, {Sir}? Look up. Not a cloud.", When = { Nature = AnyNature } },
			{ Text = "Shh. Look up. The River of Heaven, right across the sky.", When = { Nature = AnyNature } },
			{ Text = "Quiet night on the watch, {Sir}. Just me and the stars.", When = { Role = Guard, Nature = AnyNature } },
		},
	},
	{
		Id = "ST_OpRainRoof",
		When = { Weather = { "Rain" }, Standing = Civil, Attitude = Calm },
		Chance = 0.6,
		Node = "ST_RainNode",
		Lines = {
			{ Text = "Hear it on the roofs, {Sir}? Like a thousand little drums.", When = { Nature = AnyNature } },
			{ Text = "Come under the eaves, {Sir}! You'll drown standing there.", When = { Nature = AnyNature } },
			{ Text = "Rain, rain, rain. My work's ruined and my sandals are soup.", When = { Nature = { "Gossip", "Proud" } } },
		},
	},
	{
		Id = "ST_OpCicadas",
		When = { Weather = Clear, Time = { "Day" }, Season = { "Summer" }, Standing = Civil, Attitude = Calm },
		Chance = 0.6,
		Node = "ST_HeatNode",
		Lines = {
			{ Text = "Those cicadas, {Sir}! They'll scream till they burst.", When = { Nature = AnyNature } },
			{ Text = "*fans {N.Him}self* Hot enough for you, {Sir}? The road must be an oven.", When = { Nature = AnyNature } },
		},
	},
	{
		Id = "ST_OpMoon",
		When = { Weather = Clear, Time = Late, Season = { "Autumn" }, Standing = Civil, Attitude = Calm },
		Chance = 0.7,
		Node = "ST_FestAutumnNode",
		Lines = {
			{ Text = "Look at the moon, {Sir}. Nearly full. Moon viewing soon.", When = { Nature = AnyNature } },
			{ Text = "Bright as a lantern tonight, that moon. You can see the rabbit.", When = { Nature = AnyNature } },
			{ Text = "Full moon soon. Mm.", When = { Nature = Stoic } },
		},
	},
	{
		Id = "ST_OpPetal",
		When = { Weather = Clear, Time = Daytime, Season = { "Spring" }, Standing = Civil, Attitude = Calm },
		Chance = 0.6,
		Node = "ST_BlossomNode",
		Lines = {
			{ Text = "There's a petal in your hair, {Sir}. Ha! Spring's caught you.", When = { Nature = AnyNature } },
			{ Text = "The cherry by the well opened this morning. Did you see it, {Sir}?", When = { Nature = AnyNature } },
			{ Text = "Um... {Sir}... a petal. On your shoulder. Sorry.", When = { Nature = Timid } },
		},
	},
	{
		Id = "ST_OpFoxWedding",
		When = { Weather = { "Rain" }, Time = { "Day" }, Season = { "Spring", "Summer" }, Standing = Civil, Attitude = Calm },
		Chance = 0.6,
		Node = "ST_FoxWedNode",
		Lines = {
			{ Text = "Rain, and the sun still out! A fox wedding, {Sir}. Don't look at the hills.", When = { Nature = AnyNature } },
			{ Text = "Sun-shower! The foxes are marrying somewhere. Lucky day, or very unlucky.", When = { Nature = AnyNature } },
			{ Text = "Sun and rain at once... the foxes are out. Don't go near the grove.", When = { Nature = Coward } },
		},
	},

	-- Callbacks
	{
		Id = "ST_OpKappaTease",
		When = { Flag = "ST_MockedKappa", Standing = Civil, Attitude = Calm },
		Node = "ST_KappaTeaseNode",
		Lines = {
			{ Text = "Rain's up, {Sir}. Kappa weather. But you don't believe in them, do you?", When = { Nature = AnyNature, Weather = { "Rain" } } },
			{ Text = "Off to the river to cool down, unbeliever? Give the kappa my regards.", When = { Nature = AnyNature, Season = { "Summer" } } },
			{ Text = "Ah, the one who laughed at the kappa! Still got your liver?", When = { Nature = AnyNature } },
			{ Text = "{Someone}'s cucumber vanished off the bank last night. Still laughing, {Sir}?", When = { Nature = AnyNature } },
		},
	},
	{
		Id = "ST_OpSongAgain",
		When = { Flag = "ST_SangWith", Time = { "Evening" }, Standing = Civil, Attitude = Calm },
		Node = "ST_SongAgainNode",
		Lines = {
			{ Text = "*sings the first verse, then stops and looks at you* ...Well? Your part, {Sir}!", When = { Nature = AnyNature } },
			{ Text = "My singing partner! I've been humming that song all day because of you.", When = { Nature = AnyNature } },
			{ Text = "*hums the tune, very quietly, then glances at you* ...You remember it?", When = { Nature = Shy } },
		},
	},
	{
		Id = "ST_OpTravelAgain",
		When = { Flag = "ST_Encouraged", Standing = Civil, Attitude = Calm },
		Node = "ST_TravelAgainNode",
		Lines = {
			{ Text = "I've put some Tetsu aside, {Sir}. For the road to Ise. Your fault entirely.", When = { Nature = AnyNature } },
			{ Text = "I asked a pilgrim band if I could join them in spring. Because of you!", When = { Nature = { "Gossip", "Brave" } } },
			{ Text = "I... I bought straw sandals for a long walk. Don't laugh. You said I should go.", When = { Nature = Shy } },
			{ Text = "Spring. I'm going. Thought you should know.", When = { Nature = Stoic } },
		},
	},
	{
		Id = "ST_OpEdoAgain",
		When = { Flag = "ST_ToldEdo", Time = Late, Standing = Civil, Attitude = Calm },
		Node = "ST_EdoAgainNode",
		Lines = {
			{ Text = "{Sir}! I dreamed of that Kyoto bridge you told me about. Tell me more?", When = { Nature = AnyNature } },
			{ Text = "I told everyone about Kyoto. As if I'd been. Tell me more so I get it right!", When = { Nature = Gossip } },
		},
	},
	{
		Id = "ST_OpOmenAfter",
		When = { Flag = "ST_WardedOmen", Standing = Civil, Attitude = Calm },
		Node = "ST_OmenAfterNode",
		Lines = {
			{ Text = "{Sir}! The charm worked. Nothing ill came of that omen. Nothing!", When = { Nature = AnyNature } },
			{ Text = "Salt at the door, like I said. And look: still alive! Ha!", When = { Nature = AnyNature } },
			{ Text = "The omen passed. Mm. Thought you'd want to know.", When = { Nature = Stoic } },
		},
	},
	{
		Id = "ST_OpRice",
		When = { Flag = "ST_HidRice", Role = Villager, Nature = { "Coward", "Timid", "Gossip", "Stoic", "Brave" }, Standing = Civil, Attitude = Calm },
		Node = "ST_RiceNode",
		Lines = {
			{ Text = "*whispers* About the rice... I did it. One bale. I haven't slept since.", When = { Nature = { "Coward", "Timid" } } },
			{ Text = "*leans close* Two bales under the floorboards. Not a word, {Sir}. Not one.", When = { Nature = { "Brave", "Stoic" } } },
			{ Text = "*whispers* I took your advice! The whole street did. Don't tell anyone!", When = { Nature = Gossip } },
		},
	},
	{
		Id = "ST_OpSnowball",
		When = { Flag = "ST_Snowball", Weather = { "Snow" }, Standing = Civil, Attitude = Calm },
		Node = "ST_SnowballNode",
		Lines = {
			{ Text = "*a snowball hits your shoulder* That's for last time, {Sir}!", When = { Nature = AnyNature } },
			{ Text = "*throws a snowball, then hides behind the post* ...It wasn't me.", When = { Nature = Shy } },
			{ Text = "*snowball, straight to the chest* ...Even now.", When = { Nature = Stoic } },
		},
	},
	{
		Id = "ST_OpWish",
		When = { Flag = "ST_StarWish", Season = { "Summer" }, Standing = Civil, Attitude = Calm },
		Node = "ST_WishNode",
		Lines = {
			{ Text = "Tanabata's near, {Sir}. Did your star wish come true?", When = { Nature = AnyNature } },
			{ Text = "Remember the stars? The night we wished? Has yours come true yet?", When = { Nature = AnyNature } },
		},
	},
	{
		Id = "ST_OpRematch",
		When = { Flag = "ST_Fooled", Standing = Civil, Attitude = Calm },
		Node = "ST_RematchNode",
		Lines = {
			{ Text = "I've thought of another riddle, {Sir}. An easier one. For you.", When = { Nature = AnyNature } },
			{ Text = "Ha! The one who couldn't crack my riddle! Ready for another?", When = { Nature = { "Gossip", "Brave", "Proud" } } },
			{ Text = "Um... I have another riddle. If you want. It's not hard.", When = { Nature = Shy } },
		},
	},
	{
		Id = "ST_OpRiddleBack",
		When = { Flag = "ST_Solved", NoFlag = "ST_Fooled", Standing = Civil, Attitude = Calm },
		Node = "ST_RematchNode",
		Lines = {
			{ Text = "Riddle-cracker! I lay awake thinking of one you won't solve.", When = { Nature = AnyNature } },
			{ Text = "You solved my last one too fast, {Sir}. I've a harder one now.", When = { Nature = { "Proud", "Brave", "Gossip" } } },
			{ Text = "Another riddle. Harder.", When = { Nature = Stoic } },
		},
	},
}

local Pack: Dialogue.Pack = {
	Nodes = {
		-- Up to one topic per slot fits at a time, then the way out
		ST_Topics = {
			"ST_Rain", "ST_Snow", "ST_Stars", "ST_Sunset", "ST_Blossoms", "ST_Heat", "ST_Harvest", "ST_Frost",
			"ST_FestSpring", "ST_FestSummer", "ST_FestAutumn", "ST_FestWinter",
			"ST_TaleLate", "ST_TaleRain", "ST_Omens", "ST_Shrine", "ST_TaleMore",
			"ST_Riddle", "ST_Joke", "ST_Taxes", "ST_Song", "ST_Travel",
			"ST_Taxes2", "ST_Riddle2", "ST_Joke2", "ST_Travel2", "ST_Song2",
			"Back",
		},

		-- The sky and the season
		ST_RainNode = { "ST_RainGood", "ST_RainCurse", "ST_RainSound", "Back" },
		ST_SnowNode = { "ST_SnowPretty", "ST_SnowEndure", "ST_Snowball", "Back" },
		ST_StarsNode = { "ST_StarWish", "ST_StarName", "ST_StarJust", "Back" },
		ST_SunsetNode = { "ST_DuskPretty", "ST_DuskWork", "ST_DuskFox", "Back" },
		ST_BlossomNode = { "ST_BlossomView", "ST_BlossomFall", "ST_BlossomPlant", "Back" },
		ST_HeatNode = { "ST_HeatCicadas", "ST_HeatSwim", "ST_HeatShade", "Back" },
		ST_HarvestNode = { "ST_HarvestHelp", "ST_HarvestYield", "ST_HarvestFood", "Back" },
		ST_FrostNode = { "ST_FrostWarm", "ST_FrostStores", "ST_FrostTale", "Back" },
		ST_FestSpringNode = { "ST_SpringFood", "ST_SpringRite", "ST_SpringNever", "Back" },
		ST_FestSummerNode = { "ST_SummerWish", "ST_SummerObon", "ST_SummerFood", "Back" },
		ST_FestAutumnNode = { "ST_MoonRabbit", "ST_MoonTogether", "ST_AutumnFood", "Back" },
		ST_FestWinterNode = { "ST_WinterMochi", "ST_WinterDebts", "ST_WinterBell", "Back" },

		-- Tales and beliefs
		ST_Kappa = { "ST_KappaEnd", "ST_KappaBelieve", "ST_KappaMock", "Back" },
		ST_Fox = { "ST_FoxEnd", "ST_FoxBelieve", "ST_FoxMock", "Back" },
		ST_Tanuki = { "ST_TanukiEnd", "ST_TanukiBelieve", "ST_TanukiMock", "Back" },
		ST_Face = { "ST_FaceEnd", "ST_FaceBelieve", "ST_FaceMock", "Back" },
		ST_Yuki = { "ST_YukiEnd", "ST_YukiBelieve", "ST_YukiMock", "Back" },
		ST_Umbrella = { "ST_UmbrellaEnd", "ST_UmbrellaBelieve", "ST_UmbrellaMock", "Back" },
		ST_OmenNode = { "ST_OmenChance", "ST_OmenWard", "ST_OmenMine", "Back" },
		ST_ShrineNode = { "ST_ShrinePray", "ST_ShrineOften", "ST_ShrineMock", "Back" },

		-- Something lighter
		ST_R1Node = { "ST_R1Right", "ST_R1A", "ST_R1B", "ST_R1Give" },
		ST_R2Node = { "ST_R2A", "ST_R2Right", "ST_R2B", "ST_R2Give" },
		ST_R3Node = { "ST_R3A", "ST_R3B", "ST_R3Right", "ST_R3Give" },
		ST_R4Node = { "ST_R4A", "ST_R4Right", "ST_R4B", "ST_R4Give" },
		ST_R5Node = { "ST_R5A", "ST_R5B", "ST_R5Right", "ST_R5Give" },
		ST_R6Node = { "ST_R6A", "ST_R6Right", "ST_R6B", "ST_R6Give" },
		ST_R7Node = { "ST_R7A", "ST_R7B", "ST_R7Right", "ST_R7Give" },
		ST_JokeNode = { "ST_JokeLaugh", "ST_JokeGroan", "ST_JokeTell", "Back" },
		ST_TaxNode = { "ST_TaxRobbery", "ST_TaxLord", "ST_TaxHide", "Back" },
		GuardST_TaxNode = { "ST_TaxGuardPay", "ST_TaxGuardRobbery", "ST_TaxLord", "Back" },
		ST_SongNode = { "ST_SongJoin", "ST_SongClap", "ST_SongMock", "Back" },
		ST_TravelNode = { "ST_TravelGo", "ST_TravelTell", "ST_TravelStay", "Back" },

		-- The Openers' own scenes
		ST_RainbowNode = { "ST_RainbowWish", "ST_RainbowLight", "Back" },
		ST_FoxWedNode = { "ST_FoxWedWhat", "ST_FoxWedPeek", "Back" },
		ST_KappaTeaseNode = { "ST_KappaStill", "ST_KappaMaybe", "Back" },
		ST_SongAgainNode = { "ST_SongAgainSing", "ST_SongAgainNot", "Back" },
		ST_TravelAgainNode = { "ST_TravelProud", "ST_TravelWarn", "Back" },
		ST_EdoAgainNode = { "ST_EdoMore", "Back" },
		ST_OmenAfterNode = { "ST_OmenAfterGlad", "ST_OmenAfterLuck", "Back" },
		ST_RiceNode = { "ST_RiceKeep", "ST_RiceWarn", "Back" },
		ST_SnowballNode = { "ST_SnowballBack", "ST_SnowballTruce", "Back" },
		ST_WishNode = { "ST_WishYes", "ST_WishNotYet", "Back" },
		ST_RematchNode = { "ST_RiddleRematch", "Back" },
	},
	Options = Options,
	Openers = Openers,
	Inject = {
		VillagerTalk = { "ST_Chat" },
		GuardTalk = { "ST_Chat" },
	},
}

return Pack
