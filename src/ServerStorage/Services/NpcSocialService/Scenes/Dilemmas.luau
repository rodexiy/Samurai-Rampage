-- Dilemmas: moral choices, disputes and trust tests the NPC brings to the player, with consequences.
-- Each scene leaves a flag; once a few minutes have passed, "About the other day" (Talk menu) or the
-- NPC itself (a callback opener) tells the player how it turned out, and the player can answer.
local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Shy = { "Coward", "Timid", "Meek" }
local Bold = { "Proud", "Brave" }
local Proud = { "Proud" }
local Brave = { "Brave" }
local Gossip = { "Gossip" }
local Stoic = { "Stoic" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Calm = { "Friendly", "Neutral" }
local Villager = { "Villager" }
local Guard = { "Guard" }
local VillagerScene: Dialogue.Condition = { Role = Villager, Standing = Civil, Attitude = Calm, Wanted = false }
local GuardScene: Dialogue.Condition = { Role = Guard, Standing = Civil, Attitude = Calm, Wanted = false, Case = { "None" } }

-- A choice whose outcome the NPC tells later: the flag itself, and "DL_Pending" for "About the other
-- day", which only shows once "DL_Fresh" ran out.
local function Outcome(Flag: string): { string }
	return { Flag, "DL_Pending", "DL_Fresh@300" }
end

type CallbackLine = { Text: string, When: Dialogue.Condition?, More: { string }? }
type Callback = { Flag: string, Node: string, Opener: boolean?, Lines: { CallbackLine } }

-- How each outcome turned out, told once: by "About the other day" or by the NPC walking up to it.
local Callbacks: { Callback } = {
	{
		Flag = "DL_SidedWithThem",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "The boundary stone's back where it belongs, {Sir}. Thanks to you.",
				More = { "My neighbour won't look at me now, though. Funny, what a hand-span of mud costs." },
			},
			{
				Text = "I moved the stone back at noon, with half the village watching. Nobody said a word.",
				More = { "An outsider's word carries. I owe you a cup, {Sir}." },
			},
		},
	},
	{
		Flag = "DL_FairSplit",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "{Sir}! We planted beans on the disputed strip. Both of us, side by side.",
				More = { "My neighbour brought tea out to the field yesterday. First time in three years." },
			},
		},
	},
	{
		Flag = "DL_SidedNeighbor",
		Node = "DL_CbSour",
		Opener = true,
		Lines = {
			{
				Text = "You. The one who said the flood moved my stone.",
				More = { "My neighbour quotes you at the well now. 'Even the stranger with the sword said so.'" },
			},
			{
				Text = "My neighbour planted right up to that stone this spring. Smiling at me the whole time.",
				More = { "I hope you sleep well, {Sir}." },
			},
		},
	},
	{
		Flag = "DL_ToolSided",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "My neighbour paid for the smith in the end. Sour as an unripe plum about it.",
				More = { "But paid! I told everyone a sword-bearer said so. Worked like a charm." },
			},
		},
	},
	{
		Flag = "DL_ToolSplit",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "We split the smith's fee, like you said. Half each, no shouting.",
				More = { "Then my neighbour borrowed my ladder. And brought it back! Whole! A miracle." },
			},
		},
	},
	{
		Flag = "DL_ToolMended",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "{Sir}, look! Mended, and better than new. The smith even sharpened it.",
				More = { "I use it every day and think: a stranger paid for this. I won't forget." },
			},
		},
	},
	{
		Flag = "DL_LiedForThem",
		Node = "DL_CbDoubt",
		Lines = {
			{
				Text = "A guard did come asking. I said the teahouse, and that you'd seen me there.",
				More = { "My seedlings are green now. My neighbour's aren't. ...I try not to look." },
			},
		},
	},
	{
		Flag = "DL_MadeAmends",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "I went to my neighbour with a sack of rice and my head bowed low.",
				More = { "We share the sluice by turns now. Mornings mine, evenings theirs. Years too late." },
			},
		},
	},
	{
		Flag = "DL_Betrayed",
		Node = "DL_CbBetrayed",
		Opener = true,
		Lines = {
			{
				Text = "The Shinsengumi came to my door about the water. Someone talked.",
				More = { "Was it you, {Sir}? Look at me and say it." },
			},
		},
	},
	{
		Flag = "DL_CoveredSpouse",
		Node = "DL_CbSpouse",
		Lines = {
			{
				Text = "{N.Spouse} asked where I'd been. I said what we agreed. It worked!",
				More = { "Then {N.Spouse} found the dice in my sleeve. So. It worked for two days." },
			},
		},
	},
	{
		Flag = "DL_ToldSpouse",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "I told {N.Spouse} everything. There was shouting. Then tea. Then more shouting.",
				More = { "But we're speaking. And I'm not allowed near the teahouse until New Year." },
			},
		},
	},
	{
		Flag = "DL_CoveredLoss",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "{Sir}, I bought the salt with your coin. {N.Spouse} never knew a thing.",
				More = { "I haven't touched dice since. Whenever I'm tempted, I remember a stranger paid for it." },
			},
		},
	},
	{
		Flag = "DL_PurseReturned",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "That purse? A merchant's clerk. He wept, gave me two Tetsu and bowed to the ground.",
				More = { "Two Tetsu! But I sleep like a baby." },
			},
			{
				Text = "You'll never guess whose purse it was. {Lender}'s! And {Lender} thanked me!",
				More = { "Knocked a whole season of interest off my cousin's debt. The kami have a sense of humor." },
			},
		},
	},
	{
		Flag = "DL_PurseTemple",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "{Priest} found the owner of that purse. A pilgrim, robbed of nothing but luck.",
				More = { "The pilgrim left a prayer slip at the shrine with my name on it. Imagine that." },
			},
		},
	},
	{
		Flag = "DL_PurseKept",
		Node = "DL_CbPurse",
		Opener = true,
		Lines = {
			{
				Text = "Keep your voice down. A clerk came asking about a lost purse. {Magistrate}'s man.",
				More = { "I said I saw nothing. If they ask you... you saw nothing too. Yes?" },
			},
		},
	},
	{
		Flag = "DL_ShowedMercy",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "That little thief came back. With the mother. She bowed so low her brow touched dirt.",
				More = { "She sews for the loom house now. The child asks after 'the kind sword' every day." },
			},
		},
	},
	{
		Flag = "DL_PaidForChild",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "The child you paid for brought me a fistful of wildflowers this morning.",
				More = { "For the one with the sword, the child said. I'm only keeping them for you. Here, smell." },
			},
		},
	},
	{
		Flag = "DL_ChildWorks",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "That little one sweeps my step better than my own {N.Son} ever did.",
				More = { "I may keep the child on. Paid in rice. Don't tell anyone I've gone soft." },
			},
		},
	},
	{
		Flag = "DL_ChildPunished",
		Node = "DL_CbDoubt",
		Opener = true,
		Lines = {
			{
				Text = "The Shinsengumi kept that child a night in the cell. The mother hasn't spoken to me since.",
				More = { "It was the law. I know it was the law. Then why do I feel like this, {Sir}?" },
			},
		},
	},
	{
		Flag = "DL_GThiefFree",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "That brat from the market? The mother found work at the brewery.",
				More = { "The child carries water to the guard post now. For free. Says it's a debt." },
			},
		},
	},
	{
		Flag = "DL_GThiefPaid",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "The merchant took your coin and shut up. The child stares at every sword now.",
				More = { "Wants to join the Shinsengumi someday. Heaven help us." },
			},
		},
	},
	{
		Flag = "DL_GThiefLaw",
		Node = "DL_CbDoubt",
		Lines = {
			{
				Text = "The child did the night in the cell, like the book says. Didn't cry once.",
				More = { "I didn't sleep. Not a wink. Funny, that." },
			},
		},
	},
	{
		Flag = "DL_ThreatSent",
		Node = "DL_CbThreat",
		Lines = {
			{
				Text = "Word reached {Lender} that someone with a sword was asking about my debt. Another year to pay!",
				More = { "Though now {Lender} charges my cousin double. Nothing's free with that crow." },
			},
		},
	},
	{
		Flag = "DL_PaidDebt",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "{Sir}! {Lender} took your coin and tore up the old note. I watched it burn.",
				More = { "My father's field is still mine. I bow every time I pass the spot where you stood." },
			},
		},
	},
	{
		Flag = "DL_ScaredSuitor",
		Node = "DL_CbDoubt",
		Lines = {
			{
				Text = "That boy hasn't come near the house since. And {N.Daughter} hasn't spoken to me since.",
				More = { "She knows it was you. She glares at every sword that passes the gate." },
			},
		},
	},
	{
		Flag = "DL_PleadedForLove",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "The go-between came yesterday. {N.Daughter} marries after the harvest.",
				More = { "She asked who talked sense into her stubborn parent. I said a passing stranger." },
			},
		},
	},
	{
		Flag = "DL_SuitorTested",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "That boy worked my field ten days in the rain and never once complained.",
				More = { "Blast it all. I like him." },
			},
		},
	},
	{
		Flag = "DL_UrgedConfess",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "I told the {Headman}. Fined me double what my neighbour paid.",
				More = { "Then my neighbour came to my door with sake. Said the truth was worth the fine." },
			},
		},
	},
	{
		Flag = "DL_StoodBy",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "I keep thinking of you standing beside me while I confessed. My knees were water.",
				More = { "The {Headman} was gentler than I deserved. I think your sword helped." },
			},
		},
	},
	{
		Flag = "DL_KeptSecret",
		Node = "DL_CbSecret",
		Opener = true,
		Lines = {
			{
				Text = "My neighbour greeted me today, so warmly. I couldn't meet those eyes.",
				More = { "You said to bury it. It won't stay buried, {Sir}." },
			},
		},
	},
	{
		Flag = "DL_Honest",
		Node = "DL_CbHonest",
		Opener = true,
		Lines = {
			{
				Text = "I told the whole street: 'gave back twenty Tetsu!' Nobody believed me.",
				More = { "So I've decided you'll take this. Don't argue with me." },
			},
		},
	},
	{
		Flag = "DL_KeptCoin",
		Node = "DL_CbKept",
		Opener = true,
		Lines = {
			{
				Text = "Twenty-five Tetsu for holding a basket. I counted it twice before I handed it over.",
				More = { "I wanted to see what you'd do. Now I know." },
			},
			{
				Text = "You never said a word about that coin, did you? I gave you five times too much.",
				More = { "On purpose. A little test. You failed it." },
				When = { Nature = { "Gossip", "Proud", "Brave", "Stoic" } },
			},
		},
	},
	{
		Flag = "DL_TookBribe",
		Node = "DL_CbBribe",
		Lines = {
			{
				Text = "The cart got through. The village eats this winter, and you've a heavier purse.",
				More = { "Same arrangement next month?" },
			},
		},
	},
	{
		Flag = "DL_SilentFree",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "You took no coin, and still the cart got through. Who does that?",
				More = { "My {N.Son} ate real rice all week. Not millet. Rice." },
			},
		},
	},
	{
		Flag = "DL_Informed",
		Node = "DL_CbBetrayed",
		Opener = true,
		Lines = {
			{
				Text = "The Shinsengumi searched the back road the very night you and I spoke. Strange timing.",
				More = { "Did you talk, {Sir}?" },
			},
		},
	},
	{
		Flag = "DL_NapLied",
		Node = "DL_CbDoubt",
		Lines = {
			{
				Text = "The captain swallowed the bandit story. Sent three men north for nothing.",
				More = { "Every time they come back empty-handed, I feel it here. In the gut." },
			},
		},
	},
	{
		Flag = "DL_NapConfessed",
		Node = "DL_CbWarm",
		Lines = {
			{
				Text = "I told the captain. Three days of latrine duty. Three!",
				More = { "But he clasped my arm after. Said he'd rather a sleepy guard than a lying one." },
			},
		},
	},
	{
		Flag = "DL_NapSuspected",
		Node = "DL_CbWarm",
		Opener = true,
		Lines = {
			{
				Text = "I asked my suspect a few questions. Found two sacks of rice under the floorboards.",
				More = { "The captain thinks I'm clever now. I haven't corrected him." },
			},
		},
	},
}

local Openers: { Dialogue.Opener } = {
	-- A boundary stone that moved in the night.
	{
		Id = "DL_Stone",
		When = VillagerScene,
		Node = "DL_Stone",
		Lines = {
			{
				Text = "You there, {Sir}! You wear a sword, so you know justice. Judge something for me.",
				When = { Nature = Bold },
				More = { "{Neighbor} moved the boundary stone between our plots. Two hand-spans onto my side!", "In the night, like a fox. Well?" },
			},
			{
				Text = "Oh, {Sir}, a fresh pair of eyes! You won't believe what {Neighbor} did.",
				When = { Nature = Gossip },
				More = { "Moved the boundary stone between our fields! Everyone's talking. Well. I'm talking.", "So who's right? Say it's me." },
			},
			{
				Text = "P-pardon, {Sir}... could I ask your opinion? Only if it's no trouble.",
				When = { Nature = Shy },
				More = { "The stone between my plot and {Neighbor}'s... it's moved. Toward me. I think.", "I can't say it to {Neighbor.His} face. Would you judge it?" },
			},
			{
				Text = "{Sir}. A question of land.",
				When = { Nature = Stoic },
				More = { "{Neighbor} moved our boundary stone. Two hand-spans. I want an outside eye." },
			},
		},
	},

	-- A borrowed tool returned broken.
	{
		Id = "DL_Tool",
		When = VillagerScene,
		Node = "DL_Tool",
		Lines = {
			{
				Text = "Look at this hoe, {Sir}. {Neighbor} borrowed it for one morning. One!",
				When = { Job = { "rice farmer", "silk farmer" } },
				More = { "The blade's cracked clean through. And {Neighbor.He} swears it came cracked." },
			},
			{
				Text = "See this axe? {Neighbor} borrowed it to split one stump. Look at the edge. A saw!",
				When = { Job = { "woodcutter", "charcoal burner", "carpenter" } },
				More = { "Notched like teeth. And {Neighbor.He} says the wood was full of nails. What nails?" },
			},
			{
				Text = "My second net. {Neighbor} borrowed it for a single night and gave it back in rags.",
				When = { Job = { "fisherman", "ferryman" } },
				More = { "Says a pike tore it. A pike! In that ditch {Neighbor.He} calls a pond." },
			},
			{
				Text = "See this kettle, {Sir}? {Neighbor} borrowed it for a wedding and gave it back cracked.",
				More = { "My mother's kettle! Now {Neighbor.He} says it was cracked before. It was NOT." },
			},
			{
				Text = "My good iron pot. {Neighbor} borrowed it at New Year. Now look at the crack in it.",
				More = { "And {Neighbor.He} looks me in the eye and says, 'it was like that.' What would you do?" },
			},
		},
	},

	-- Stolen water, and a lie for the watch.
	{
		Id = "DL_Water",
		When = { Role = Villager, Standing = Civil, Attitude = Calm, Wanted = false, Season = { "Spring", "Summer" } },
		Node = "DL_Water",
		Lines = {
			{
				Text = "{Sir}, a word. Quietly. Last night I opened {Neighbor}'s sluice into my paddy.",
				More = {
					"Only an hour! My seedlings were yellowing. But {Neighbor}'s field dried up.", "And {Neighbor.He} called the Shinsengumi.",
					"If a guard asks... would you say you saw me at the teahouse last night?",
				},
			},
			{
				Text = "Don't look at me like that, {Sir}. I've done nothing. Officially.",
				When = { Nature = Bold },
				More = {
					"I let {Neighbor}'s water into my paddy last night. Mine was cracking like an old bowl.",
					"Now the Shinsengumi asks questions. You'll say I was at the teahouse with you. Won't you?",
				},
			},
			{
				Text = "{Sir}! Oh, please, you have to help me. I did something stupid.",
				When = { Nature = Shy },
				More = {
					"I opened {Neighbor}'s sluice at night. Just for a little. And {Neighbor.He} called the Shinsengumi!",
					"Could you... say you saw me at the teahouse? Please?",
				},
			},
		},
	},

	-- A lie to the NPC's own spouse.
	{
		Id = "DL_Spouse",
		When = VillagerScene,
		Node = "DL_Spouse",
		Lines = {
			{
				Text = "{Sir}, between us. I lost the salt money at dice behind the teahouse.",
				When = { Nature = Bold },
				More = { "All of it. If {N.Spouse} asks, say I was helping you find the mountain road. All evening." },
			},
			{
				Text = "Psst, {Sir}! You'll keep a secret? Of course you will, you've an honest face.",
				When = { Nature = Gossip },
				More = { "I bet the salt money on the festival wrestler. He fell over. Fell over!", "If {N.Spouse} asks, I was with you all evening. Agreed?" },
			},
			{
				Text = "{Sir}... I've done something foolish, and I've no one else to ask.",
				When = { Nature = Shy },
				More = { "I lent the salt money to {N.Brother}. {N.Brother} gambles. It's gone.", "If {N.Spouse} asks, could you say I paid you to carry firewood?" },
			},
			{
				Text = "{Sir}. The salt money is gone. Dice.",
				When = { Nature = Stoic },
				More = { "{N.Spouse} will ask. Say I was with you. That's all." },
			},
		},
	},

	-- A heavy purse found on the road.
	{
		Id = "DL_Purse",
		When = VillagerScene,
		Node = "DL_Purse",
		Lines = {
			{
				Text = "{Sir}! Look what I found in the ditch by the road. A purse. Heavy. With a crest on it.",
				When = { Nature = { "Brave", "Stoic", "Meek", "Timid" } },
				More = { "There's enough here to pay my taxes twice. What would you do?" },
			},
			{
				Text = "Don't shout. Look. A purse, fat as a tanuki, lying in the ditch.",
				When = { Nature = Gossip },
				More = { "I've a guess or three whose it is. But nobody saw me pick it up. So... what now?" },
			},
			{
				Text = "Th-there's a purse in my sleeve. I didn't steal it! I found it!",
				When = { Nature = { "Coward" } },
				More = { "What if it's a trap? What if the owner's a ronin? What do I do with it, {Sir}?" },
			},
			{
				Text = "{Sir}, a question of honor. I found a purse on the road. Full of Tetsu, with a crest.",
				When = { Nature = Proud },
				More = { "I know what's right, of course. I want to hear what a stranger says." },
			},
		},
	},

	-- A hungry child caught stealing.
	{
		Id = "DL_Thief",
		When = VillagerScene,
		Node = "DL_Thief",
		Lines = {
			{
				Text = "{Sir}! I've caught a thief. A very small one. Three rice balls, gone in a blink.",
				More = { "Third time this week. Hungry, I know. But rice doesn't grow on pity. What do I do?" },
			},
			{
				Text = "This little one's been stealing tofu off my board. Caught red-handed, by the collar.",
				When = { Job = { "tofu maker", "cook", "teahouse maid" } },
				More = { "Skin and bones. But that's my living. What would you do with the child, {Sir}?" },
			},
			{
				Text = "Hold still, you! {Sir}, look at this. Caught stealing my rice, bold as a crow.",
				When = { Nature = Bold },
				More = { "In my day a thief got the cane. But the child's ribs show. Well? You judge." },
			},
			{
				Text = "Ah, {Sir}... a child took rice from my basket. I grabbed a sleeve without thinking.",
				When = { Nature = Shy },
				More = { "Now the child's crying and I'm shaking. I don't know what to do." },
			},
		},
	},
	{
		Id = "DL_GuardThief",
		When = GuardScene,
		Node = "DL_GuardThief",
		Lines = {
			{
				Text = "You. A moment. I caught this one with a stolen daikon at the market.",
				More = { "By the book it's a beating and a night in the cell. The child's maybe eight.", "What would you do?" },
			},
			{
				Text = "{Sir}. Settle a thing for me. I've a thief, and the thief barely reaches my belt.",
				When = { Nature = Bold },
				More = { "The merchant wants the cane. The captain wants the book. I want... I don't know." },
			},
		},
	},

	-- A threat to deliver to the lender.
	{
		Id = "DL_Threat",
		When = VillagerScene,
		Node = "DL_Threat",
		Lines = {
			{
				Text = "{Sir}, you've a hard face. Hard faces get listened to.",
				More = { "{Lender} wants my field for a debt I've nearly paid. My father's field.", "Tell {Lender} that swords cut debts too. Just a word. A look." },
			},
			{
				Text = "{Sir}... I hate to ask. But {Lender} wants my field, and I can't sleep.",
				When = { Nature = Shy },
				More = { "If someone with a sword were to... speak to {Lender}. Gently. Only gently!" },
			},
		},
	},

	-- A suitor to frighten away.
	{
		Id = "DL_Suitor",
		When = VillagerScene,
		Node = "DL_Suitor",
		Lines = {
			{
				Text = "{Sir}. That {Someone} is sniffing around my {N.Daughter} again.",
				More = { "A straw-headed boy without two Tetsu to rub together. Would you frighten him off?", "Just show him the blade. A little." },
			},
			{
				Text = "Oh, {Sir}, you'll love this. {Someone} meets my {N.Daughter} at the well every dusk.",
				When = { Nature = Gossip },
				More = { "Everyone knows. I'm the last to know, and I know everything!", "Scare the boy off for me? A scowl is enough. You've a good scowl." },
			},
			{
				Text = "My {N.Daughter} deserves a merchant's son, at least. Not that {Someone}.",
				When = { Nature = Proud },
				More = { "You've a sword. He has a weak heart, I'd wager. Make him see sense." },
			},
		},
	},

	-- A wrong done, and someone else blamed for it.
	{
		Id = "DL_Confess",
		When = VillagerScene,
		Node = "DL_Confess",
		Lines = {
			{
				Text = "{Sir}, you're not from here. That makes this easier to say.",
				More = {
					"The fire in the {Headman}'s storehouse last winter. It was my lantern. I left it burning.",
					"{Neighbor} was blamed, and fined. And I said nothing. Should I tell the {Headman}?",
				},
			},
			{
				Text = "Can I tell you something, {Sir}? You'll be gone soon. It won't matter to you.",
				When = { Nature = Shy },
				More = {
					"I broke the fox statue at the shrine. With a cart. {Neighbor} got blamed for it.",
					"Everyone thinks {Neighbor.He} did it drunk. Should I... confess to the {Headman}?",
				},
			},
			{
				Text = "{Sir}. A weight on me. You'll do as a listener.",
				When = { Nature = { "Stoic", "Proud" } },
				More = {
					"I left the dam gate open in the storm. {Neighbor}'s paddy flooded. The {Headman} blamed {Neighbor.Him}.",
					"Do I confess? Tell me straight.",
				},
			},
		},
	},

	-- An honesty test: far too much coin for a moment's help.
	{
		Id = "DL_Overpay",
		When = VillagerScene,
		Node = "DL_Overpay",
		Lines = {
			"{Sir}, could you hold my basket while I fix this sandal strap? Only a moment.",
			"Ah, {Sir}, perfect timing! Hold this for me, would you? My strap's snapped.",
			{ Text = "Could you... hold this? Just for a moment? My sandal...", When = { Nature = { "Timid", "Meek" } } },
		},
	},

	-- Coin to look the other way.
	{
		Id = "DL_Bribe",
		When = VillagerScene,
		Node = "DL_Bribe",
		Lines = {
			{
				Text = "Psst. {Sir}. A cart comes down the back road tonight. Rice that never met the tax man.",
				More = { "If you happen to walk there, you'd see nothing. Twenty Tetsu says you see nothing." },
			},
			{
				Text = "I-I'm only passing a message! Someone wants you to see nothing tonight.",
				When = { Nature = Shy },
				More = { "A cart on the back road. Rice for the village, not the {Magistrate}. Twenty Tetsu, if you're blind." },
			},
		},
	},

	-- A guard who dozed at his post.
	{
		Id = "DL_GuardNap",
		When = GuardScene,
		Node = "DL_GuardNap",
		Lines = {
			{
				Text = "You. Were you near the rice storehouse last night? ...No. Never mind. Listen.",
				More = { "I dozed at my post. Someone took two sacks. The captain wants a report.", "Say you saw bandits running north. If anyone asks. Just say it." },
			},
			{
				Text = "I did not sleep at my post. I rested my eyes. There's a difference.",
				When = { Nature = Proud },
				More = { "Two sacks went missing from the storehouse while my eyes rested.", "You'll say you saw bandits running north. It's practically true." },
			},
			{
				Text = "{Sir}, please. If the captain finds out, I'm finished. Finished!",
				When = { Nature = Shy },
				More = { "I fell asleep. Two sacks of rice gone. Could you say you saw bandits? Running north?" },
			},
		},
	},
}

local Options: { [string]: Dialogue.Option } = {
	-- The boundary stone
	DL_StoneMine = {
		Label = "You're in the right",
		Bond = 5,
		Mood = 6,
		Sets = Outcome("DL_SidedWithThem"),
		Next = "DL_StoneHaul",
		Player = { "If you say it moved, it moved. The land is yours.", "Two hand-spans in the night? That's theft." },
		Replies = {
			{ Text = "Ha! Even a stranger sees it! I'll haul it back myself.", When = { Nature = Bold }, More = { "But {Neighbor} has a temper like a boar. What then?" } },
			{ Text = "Y-you think so? Then I'm not imagining it. Thank you, {Sir}.", When = { Nature = Shy }, More = { "But if I move it back, {Neighbor} will be furious. What do I do?" } },
			{ Text = "I knew it! Wait till the well hears this.", When = { Nature = Gossip }, More = { "Now, how do I get it back without a war over the fence?" } },
			{ Text = "Good. Then it goes back.", When = { Nature = Stoic }, More = { "{Neighbor} won't take it quietly. Advice?" } },
		},
	},
	DL_HaulStand = {
		Label = "Do it by daylight",
		Bond = 4,
		Next = "Chat",
		Player = { "Move it at noon, openly. If {Neighbor} objects, send {Neighbor.Him} to me.", "Do it in daylight, with witnesses. And mention my name." },
		Replies = {
			{ Text = "That's what I wanted to hear! Noon it is.", When = { Nature = Bold } },
			{ Text = "With a sword behind me? {Neighbor} wouldn't dare... I hope.", When = { Nature = Shy } },
			{ Text = "Oh, {Neighbor.He}'ll be livid. I can hardly wait.", When = { Nature = Gossip } },
			{ Text = "Noon. Agreed.", When = { Nature = Stoic } },
		},
	},
	DL_HaulTalk = {
		Label = "Show the old furrow",
		Trust = 2,
		Next = "Chat",
		Player = { "Show {Neighbor} the old furrow line first. Furrows don't lie.", "Walk the furrows with {Neighbor}. Let the soil argue for you." },
		Replies = {
			{ Text = "The old furrow... yes! It never lies. Clever, {Sir}.", When = { Nature = AnyNature } },
			{ Text = "Talk first? Hmph. Fine. But I'm bringing my brother.", When = { Nature = Proud } },
			{ Text = "I'll... I'll try. If my voice holds.", When = { Nature = { "Timid", "Coward" } } },
		},
	},
	DL_HaulAlone = {
		Label = "That's up to you",
		Mood = -2,
		Next = "Chat",
		Player = { "How you move it is your affair.", "I gave my word on the stone. The rest is yours." },
		Replies = {
			{ Text = "Of course. You've done enough, {Sir}.", When = { Nature = AnyNature } },
			{ Text = "Hm. Half an answer is still half.", When = { Nature = Stoic } },
		},
	},
	DL_StoneProof = {
		Label = "How do you know?",
		Trust = 1,
		Next = "DL_StoneJudge",
		Player = { "How do you know it moved? Stones don't walk.", "What proof is there?" },
		Replies = {
			{ Text = "My grandfather set it by the old pine! ...The pine fell in the 210th day storm. Still.", When = { Nature = Bold } },
			{ Text = "Everyone knows! Well, I know. ...The spring flood did shove the mud about, I suppose.", When = { Nature = Gossip } },
			{ Text = "I... I'm not certain. The flood moved everything last spring. But it looks closer.", When = { Nature = Shy } },
			{ Text = "The furrows don't line up. The flood muddied it. I can't swear to it.", When = { Nature = Stoic } },
		},
	},
	DL_StoneOther = {
		Label = "Heard {Neighbor}'s side?",
		Trust = 1,
		Next = "DL_StoneJudge",
		Player = { "Have you asked {Neighbor} why {Neighbor.He} moved it?", "What does {Neighbor} say about it?" },
		Replies = {
			{ Text = "Ask? I don't beg answers from thieves.", When = { Nature = Proud } },
			{ Text = "Asked? I shouted. Same thing, near enough.", When = { Nature = Brave } },
			{ Text = "I couldn't. {Neighbor.He} looks at me and my words run off like rabbits.", When = { Nature = Shy } },
			{ Text = "{Neighbor.HeCap} says the flood did it. Of course {Neighbor.He} does.", When = { Nature = Gossip } },
			{ Text = "{Neighbor.HeCap} says the flood. Maybe.", When = { Nature = Stoic } },
		},
	},
	DL_StoneSplit = {
		Label = "Split the strip",
		Bond = 6,
		Sets = Outcome("DL_FairSplit"),
		Next = "Chat",
		Player = { "Neither of you can be sure. Split the strip down the middle.", "Plant the strip together and share what grows on it." },
		Replies = {
			{ Text = "Halve my own land? ...Hmph. Better half than a feud. Fine.", When = { Nature = Proud } },
			{ Text = "Ha! Fair. I'd rather keep a neighbour than a hand-span of mud.", When = { Nature = Brave } },
			{ Text = "Half each... yes. Nobody shamed. Thank you, {Sir}.", When = { Nature = Shy } },
			{ Text = "Split it? How dull. ...But wise. {Neighbor} will hate that I agreed first.", When = { Nature = Gossip } },
			{ Text = "Fair. I'll take it to {Neighbor.Him} today.", When = { Nature = Stoic } },
		},
	},
	DL_StoneHeadman = {
		Label = "Ask the {Headman}",
		Trust = 1,
		Next = "Chat",
		Player = { "That's for the {Headman} to settle. The village map shows the plots.", "Take it to the {Headman}. That's what a headman is for." },
		Replies = {
			{ Text = "The {Headman}? Owes {Neighbor} a favor. Useless.", When = { Nature = Proud } },
			{ Text = "The map in the {Headman}'s house! I forgot it shows the plots. Thank you!", When = { Nature = { "Brave", "Stoic", "Meek" } } },
			{ Text = "The {Headman}? Oh no, I could never bother the {Headman} with this...", When = { Nature = { "Timid", "Coward" } } },
			{ Text = "The {Headman} and {Neighbor} drink together. But I'll go. Loudly.", When = { Nature = Gossip } },
		},
	},
	DL_StoneNeighbor = {
		Label = "{Neighbor} may be right",
		Bond = -5,
		Mood = -7,
		Sets = Outcome("DL_SidedNeighbor"),
		Next = "Chat",
		Player = { "The flood moved it, not {Neighbor}. Let it lie.", "Honestly? I think {Neighbor} is in the right." },
		Replies = {
			{ Text = "Then you're a fool with a sword. {GoodDay}.", When = { Nature = Proud }, Next = "End" },
			{ Text = "Hah. You say that to my face? ...You've a spine, at least.", When = { Nature = Brave } },
			{ Text = "Oh. I see. I'm sorry I troubled you, {Sir}.", When = { Nature = Shy } },
			{ Text = "{Neighbor.HisCap} side? Did {Neighbor.He} pay you? I ask because people will.", When = { Nature = Gossip } },
			{ Text = "...Hm.", When = { Nature = Stoic } },
		},
	},
	DL_StoneLeave = {
		Label = "Not my quarrel",
		Mood = -2,
		Next = "Chat",
		Player = { "Land quarrels aren't mine to settle.", "Settle it between yourselves." },
		Replies = {
			{ Text = "Hmph. All that steel and not one opinion.", When = { Nature = Bold } },
			{ Text = "Of course, of course. Forgive me.", When = { Nature = Shy } },
			{ Text = "Coward! ...I'm joking. Mostly.", When = { Nature = Gossip } },
			{ Text = "Fair.", When = { Nature = Stoic } },
		},
	},

	-- The broken tool
	DL_ToolPay = {
		Label = "{Neighbor} should pay",
		Bond = 4,
		Mood = 5,
		Sets = Outcome("DL_ToolSided"),
		Next = "DL_ToolDoor",
		Player = { "You lent it whole. {Neighbor} returns it whole, or pays the smith.", "Borrower breaks, borrower pays. That's the custom." },
		Replies = {
			{ Text = "Exactly! Will you come to {Neighbor.His} door with me? A sword says it louder.", When = { Nature = Bold } },
			{ Text = "That's what I said! Well, thought. Would you... come with me to say it?", When = { Nature = Shy } },
			{ Text = "Ha! I'll tell everyone a sword-bearer agreed. But come say it to {Neighbor.Him}?", When = { Nature = Gossip } },
			{ Text = "Yes. Will you stand there while I ask?", When = { Nature = Stoic } },
		},
	},
	DL_ToolDoorGo = {
		Label = "I'll come along",
		Bond = 3,
		Next = "Chat",
		Player = { "Lead the way. I'll stand where {Neighbor} can see my sword.", "I'll be at your shoulder. Say it plainly." },
		Replies = {
			{ Text = "Ha! {Neighbor} will be counting coins before I open my mouth.", When = { Nature = Bold } },
			{ Text = "I'll go at dusk, when {Neighbor.He}'s home. Just knowing you'd come is enough.", When = { Nature = Shy } },
			{ Text = "Oh, I'll tell it so the whole lane hears. Tonight.", When = { Nature = Gossip } },
			{ Text = "Good. Tonight, then.", When = { Nature = Stoic } },
		},
	},
	DL_ToolDoorAsk = {
		Label = "Ask nicely first",
		Trust = 1,
		Next = "Chat",
		Player = { "Ask kindly first. A sword in the doorway makes enemies.", "Bring tea, not a sword. Ask once, politely." },
		Replies = {
			{ Text = "Politely? With {Neighbor}? ...Fine. Once.", When = { Nature = Bold } },
			{ Text = "Tea, yes. Tea I can manage.", When = { Nature = AnyNature } },
		},
	},
	DL_ToolDoubt = {
		Label = "Was it cracked before?",
		Trust = 1,
		Mood = -2,
		Next = "DL_ToolJudge",
		Player = { "Are you sure it wasn't cracked before you lent it?", "Could the crack have been there already?" },
		Replies = {
			{ Text = "Are you calling me a liar, {Sir}? ...There may have been a hairline. A tiny one.", When = { Nature = Proud } },
			{ Text = "Before? No! ...Well. I don't look at it every day.", When = { Nature = { "Brave", "Gossip" } } },
			{ Text = "There was... a little line. Maybe. I didn't think it mattered.", When = { Nature = Shy } },
			{ Text = "...A small one. It grew.", When = { Nature = Stoic } },
		},
	},
	DL_ToolHalf = {
		Label = "Each pay half",
		Bond = 5,
		Sets = Outcome("DL_ToolSplit"),
		Next = "Chat",
		Player = { "It was old and it was used hard. Split the smith's fee.", "Half each to the smith, and drink a cup after." },
		Replies = {
			{ Text = "Half? ...Hmph. It's fair. I hate that it's fair.", When = { Nature = Proud } },
			{ Text = "Half. Done. Better than a feud over iron.", When = { Nature = Brave } },
			{ Text = "Half each... yes, that's kind to both of us. Thank you, {Sir}.", When = { Nature = Shy } },
			{ Text = "Half! And {Neighbor} thought I'd never let it go. Ha!", When = { Nature = Gossip } },
			{ Text = "Fair.", When = { Nature = Stoic } },
		},
	},
	DL_ToolNoFault = {
		Label = "No one's fault",
		Bond = -3,
		Mood = -5,
		Next = "Chat",
		Player = { "Old iron cracks. That's nobody's fault.", "It was cracked already. Let {Neighbor} be." },
		Replies = {
			{ Text = "Easy to say when it's not your mother's kettle.", When = { Nature = AnyNature } },
			{ Text = "Nobody's fault. And nobody's kettle. Wonderful.", When = { Nature = Gossip } },
			{ Text = "Then I'll buy a new one and never lend again. To anyone.", When = { Nature = Bold } },
		},
	},
	DL_ToolMend = {
		Label = "I'll pay to mend it",
		Spend = 15,
		Bond = 9,
		Mood = 8,
		Sets = Outcome("DL_ToolMended"),
		Next = "Chat",
		Player = { "Here. Fifteen Tetsu for the smith. Now no one needs to quarrel.", "Take this to the smith. Keep the peace with your neighbour." },
		Replies = {
			{ Text = "You'd... for a stranger's tool? I don't know what to say.", When = { Nature = Shy } },
			{ Text = "I can't take... ...Very well. I won't forget this, {Sir}.", When = { Nature = Proud } },
			{ Text = "Ha! You'd pay to stop a fight you're not in? You're a strange one. Thank you.", When = { Nature = Brave } },
			{ Text = "Fifteen Tetsu! The whole village will hear how generous... I mean, thank you!", When = { Nature = Gossip } },
			{ Text = "...Thank you. Truly.", When = { Nature = Stoic } },
		},
	},
	DL_ToolLeave = {
		Label = "Not my business",
		Next = "Chat",
		Player = { "Between you and {Neighbor}, I'm afraid.", "I'll stay out of it." },
		Replies = {
			{ Text = "Hmph. Fine.", When = { Nature = Bold } },
			{ Text = "Of course. Sorry to bother you.", When = { Nature = Shy } },
			{ Text = "Pity. You'd have made a good story.", When = { Nature = Gossip } },
			{ Text = "Mm.", When = { Nature = Stoic } },
		},
	},

	-- The stolen water
	DL_WaterLie = {
		Label = "I'll say I saw you",
		Bond = 7,
		Mood = 6,
		Sets = Outcome("DL_LiedForThem"),
		Next = "Chat",
		Player = { "Fine. You were at the teahouse. I saw you there myself.", "If a guard asks, we shared a cup at the teahouse." },
		Replies = {
			{ Text = "Thank you, thank you! I'll never forget this, {Sir}.", When = { Nature = Shy } },
			{ Text = "Good. I knew you had sense.", When = { Nature = Bold } },
			{ Text = "Oh, you're a treasure. We had the grilled eel, if they ask. Remember that.", When = { Nature = Gossip } },
			{ Text = "Owed.", When = { Nature = Stoic } },
		},
	},
	DL_WaterAmends = {
		Label = "Make it right instead",
		Trust = 2,
		Next = "DL_WaterPush",
		Player = { "Go to {Neighbor}. Give back the water, and a sack of rice for the trouble.", "Don't lie. Make it right with {Neighbor} before the Shinsengumi comes." },
		Replies = {
			{ Text = "Apologize? To {Neighbor}? I'd sooner face the Shinsengumi.", When = { Nature = Proud } },
			{ Text = "You're right. I'll go tonight and say it to {Neighbor.His} face.", When = { Nature = Brave }, Next = "Chat", Sets = Outcome("DL_MadeAmends") },
			{ Text = "But {Neighbor.He}'s so angry... would you come? Just stand nearby?", When = { Nature = Shy }, Next = "DL_WaterCome" },
			{ Text = "Confess? Then everyone will know! ...Though everyone will know anyway, won't they.", When = { Nature = Gossip } },
			{ Text = "...Yes. That's the straight road.", When = { Nature = Stoic }, Next = "Chat", Sets = Outcome("DL_MadeAmends") },
		},
	},
	DL_WaterHonor = {
		Label = "A lie costs more later",
		Bond = 3,
		Sets = Outcome("DL_MadeAmends"),
		Next = "Chat",
		Player = { "A lie grows. The rice you owe {Neighbor} doesn't.", "You'll see {Neighbor} every day for thirty years. Think on that." },
		Replies = {
			{ Text = "...Thirty years of glares. Fine. Fine! I'll take the rice over.", When = { Nature = Proud } },
			{ Text = "Ugh. You sound like my mother. ...I'll go.", When = { Nature = Gossip } },
			{ Text = "You're right. I'll go before I lose my nerve.", When = { Nature = { "Brave", "Stoic", "Coward", "Timid", "Meek" } } },
		},
	},
	DL_WaterComeYes = {
		Label = "I'll stand nearby",
		Bond = 8,
		Sets = Outcome("DL_MadeAmends"),
		Next = "Chat",
		Player = { "I'll stand at the end of the lane. Go on, before you lose your nerve.", "I'll be close. Say it plainly and bow low." },
		Replies = {
			"Then I'll go now. Right now. Before my legs decide otherwise.",
			{ Text = "Y-yes. Now. I'll bring the good rice, not the broken grains.", When = { Nature = Shy } },
		},
	},
	DL_WaterNo = {
		Label = "I won't lie for you",
		Mood = -3,
		Next = "Chat",
		Player = { "I won't lie to the Shinsengumi. But I won't run to them either.", "Your secret's safe from me. But don't ask me to lie." },
		Replies = {
			{ Text = "...Fair. Forget I said anything.", When = { Nature = AnyNature } },
			{ Text = "Then what good is a stranger? Hmph.", When = { Nature = Proud } },
			{ Text = "Oh... all right. Just... don't look at me like that.", When = { Nature = Shy } },
		},
	},
	DL_WaterReport = {
		Label = "Shinsengumi will hear",
		Bond = -10,
		Mood = -12,
		Sets = Outcome("DL_Betrayed"),
		Next = "Chat",
		Player = { "Stealing water in a dry season? The Shinsengumi should hear of this.", "You'll confess to the Shinsengumi, or I'll tell them myself." },
		Replies = {
			{ Text = "No! Please, {Sir}... my children...", When = { Nature = Shy } },
			{ Text = "Go on, then. See whose word the Shinsengumi believes.", When = { Nature = Proud }, Next = "End" },
			{ Text = "Then do it. I'll not beg.", When = { Nature = Brave }, Next = "End" },
			{ Text = "You wouldn't! ...You would. I should've kept my mouth shut.", When = { Nature = Gossip } },
			{ Text = "So be it.", When = { Nature = Stoic }, Next = "End" },
		},
	},
	DL_WaterLeave = {
		Label = "Leave it",
		Next = "Chat",
		Player = { "Do what you think best.", "That's yours to decide." },
		Replies = { "Easy for you. You don't live here.", "Mm. I'll think on it." },
	},

	-- The lie to the spouse
	DL_SpouseLie = {
		Label = "Fine, I'll say it",
		Bond = 5,
		Sets = Outcome("DL_CoveredSpouse"),
		Next = "Chat",
		Player = { "If {N.Spouse} asks, you were with me all evening.", "Very well. Our story is the same story." },
		Replies = {
			{ Text = "Ha! A friend in need. Don't overdo it, though. {N.Spouse} smells a lie at fifty paces.", When = { Nature = Bold } },
			{ Text = "Oh, thank you! I'll pay it back somehow. I'll... I'll win it back. No! No dice.", When = { Nature = Shy } },
			{ Text = "Splendid. And if anyone else asks, you were showing me your sword. Very long story.", When = { Nature = Gossip } },
			{ Text = "Good.", When = { Nature = Stoic } },
		},
	},
	DL_SpouseTruth = {
		Label = "Tell the truth",
		Trust = 2,
		Next = "DL_SpousePush",
		Player = { "Tell {N.Spouse} tonight. Found out later, it'll be ten times worse.", "Better a scolding now than a cold house all winter." },
		Replies = {
			{ Text = "And be scolded like a child? Never.", When = { Nature = Proud } },
			{ Text = "...You're right. A cold house all winter is worse. Tonight.", When = { Nature = Brave }, Next = "Chat", Sets = Outcome("DL_ToldSpouse") },
			{ Text = "{N.Spouse} will be so hurt... but you're right. I'll do it.", When = { Nature = Shy }, Next = "Chat", Sets = Outcome("DL_ToldSpouse") },
			{ Text = "The truth? In this village, {N.Spouse} probably heard before I got home.", When = { Nature = Gossip }, Next = "Chat", Sets = Outcome("DL_ToldSpouse") },
			{ Text = "...Tonight, then.", When = { Nature = Stoic }, Next = "Chat", Sets = Outcome("DL_ToldSpouse") },
		},
	},
	DL_SpouseShame = {
		Label = "Then live with it",
		Mood = -4,
		Next = "Chat",
		Player = { "Then live with the lie. Alone. I want no part of it.", "Lie if you like. Just don't use my name." },
		Replies = { "Hmph. Moralizing ronin. {GoodDay}.", "Fine. Keep your clean hands." },
	},
	DL_SpouseCover = {
		Label = "Cover the loss",
		Spend = 20,
		Bond = 9,
		Mood = 8,
		Sets = Outcome("DL_CoveredLoss"),
		Next = "Chat",
		Player = { "Here. Twenty Tetsu. Buy the salt, and no more dice.", "Take this for the salt. And stay away from the teahouse." },
		Replies = {
			{ Text = "You'd... why? You don't even know me. ...I won't forget it.", When = { Nature = Shy } },
			{ Text = "I'm not a beggar, {Sir}. ...But {N.Spouse} would be. Thank you.", When = { Nature = Proud } },
			{ Text = "Ha! You're mad. Thank you. No more dice, I swear on my grandmother.", When = { Nature = Brave } },
			{ Text = "Oh! You're a kami in sandals. I'll tell no one. Well, almost no one.", When = { Nature = Gossip } },
			{ Text = "...I'll repay it. Somehow.", When = { Nature = Stoic } },
		},
	},
	DL_SpouseLeave = {
		Label = "Leave me out of it",
		Next = "Chat",
		Player = { "Your house, your quarrel.", "Keep me out of your marriage." },
		Replies = { "Fair enough. Forget I said anything.", "Hmph. Some help you are." },
	},

	-- The found purse
	DL_PurseOwner = {
		Label = "Find the owner",
		Bond = 4,
		Sets = Outcome("DL_PurseReturned"),
		Next = "Chat",
		Player = { "Take it to the Shinsengumi. Someone's missing it badly.", "Find the owner. That crest will lead you." },
		Replies = {
			{ Text = "Of course. I only wanted to hear you say it.", When = { Nature = Proud } },
			{ Text = "Yes. Taxes twice... but it would sit on my chest like a stone. I'll go.", When = { Nature = { "Brave", "Stoic", "Meek", "Timid" } } },
			{ Text = "The Shinsengumi? They'll count it twice and hand back half. ...Fine. I'll go.", When = { Nature = Gossip } },
			{ Text = "Yes! Get it out of my sleeve! Right now!", When = { Nature = { "Coward" } } },
		},
	},
	DL_PurseTemple = {
		Label = "Give it to the temple",
		Trust = 1,
		Sets = Outcome("DL_PurseTemple"),
		Next = "Chat",
		Player = { "Give it to {Priest}. The temple knows every traveler who passes.", "Leave it with the temple. Let the kami sort it out." },
		Replies = {
			{ Text = "The temple... yes. {Priest} keeps the pilgrims' names. Good thinking.", When = { Nature = AnyNature } },
			{ Text = "{Priest}? Fine, if the purse comes back lighter, I'll know whose sleeve it's in.", When = { Nature = Gossip } },
		},
	},
	DL_PurseKeep = {
		Label = "Keep it",
		Mood = -1,
		Next = "Chat",
		Player = { "Keep it. The road gave it to you.", "Finders keepers. Nobody saw." },
		Replies = {
			{ Text = "Keep it? But what if... no. You're right. Times are hard.", When = { Nature = Shy }, Next = "DL_PurseSplit", Sets = Outcome("DL_PurseKept") },
			{ Text = "Keep it... and say nothing? Me? Say nothing? ...I'll try.", When = { Nature = Gossip }, Next = "DL_PurseSplit", Sets = Outcome("DL_PurseKept") },
			{ Text = "Keep a stranger's Tetsu? I'm no thief, {Sir}. Shame on you.", When = { Nature = Proud } },
			{ Text = "No. I'd see the owner's face every time I ate. It goes back.", When = { Nature = { "Brave", "Stoic" } } },
		},
	},
	DL_PurseTakeCut = {
		Label = "I want a share",
		Pay = 15,
		Bond = 2,
		Next = "Chat",
		Player = { "Then we split it. My silence has a price.", "A share for me, and I never saw a thing." },
		Replies = {
			"Here. Fifteen. Now we're both in it, so not a word.",
			{ Text = "Fifteen for you. My hands are shaking. Take it, take it.", When = { Nature = Shy } },
		},
	},
	DL_PurseNoCut = {
		Label = "Keep all of it",
		Bond = 4,
		Next = "Chat",
		Player = { "It's yours. Pay your taxes and forget my face.", "Keep it all. I want nothing." },
		Replies = { "All of it? You're... thank you. I'll pay the tax man early. He'll faint.", "Bless you. My children eat this winter." },
	},
	DL_PurseRethink = {
		Label = "On second thought...",
		Bond = 3,
		Sets = Outcome("DL_PurseReturned"),
		Clears = { "DL_PurseKept" },
		Next = "Chat",
		Player = { "No. Forget what I said. Take it to the Shinsengumi.", "I spoke badly. Someone's searching for that purse." },
		Replies = { "...Yes. Thank the kami. It was burning a hole in my sleeve.", "Oh, good. I'd never have slept again." },
	},
	DL_PurseLeave = {
		Label = "Your choice",
		Next = "Chat",
		Player = { "Your find, your choice.", "I'll not decide for you." },
		Replies = { "Mm. A stranger's way of saying 'keep it,' I think.", "Some help. I'll ask the shrine fox, then." },
	},

	-- The hungry thief
	DL_ThiefMercy = {
		Label = "Let the child go",
		Bond = 2,
		Sets = Outcome("DL_ShowedMercy"),
		Next = "Chat",
		Player = { "Let the child go. Nobody steals rice for fun.", "A hungry child isn't a thief. Let go of the sleeve." },
		Replies = {
			{ Text = "And reward thieving? ...Fine. Run! Before I change my mind! ...Now, who pays for my rice?", When = { Nature = Proud }, Next = "DL_ThiefWho" },
			{ Text = "Go. And next time, ask me first. I'm not made of stone.", When = { Nature = Brave } },
			{ Text = "Y-yes... go on, little one. Go.", When = { Nature = Shy } },
			{ Text = "Go! And tell your mother I want to know why she can't feed you! ...So who pays me?", When = { Nature = Gossip }, Next = "DL_ThiefWho" },
			{ Text = "...Go.", When = { Nature = Stoic } },
		},
	},
	DL_ThiefPay = {
		Label = "I'll pay for the rice",
		Spend = 10,
		Bond = 8,
		Mood = 6,
		Sets = Outcome("DL_PaidForChild"),
		Next = "Chat",
		Player = { "Here. Ten Tetsu for the rice. Let the child eat in peace.", "I'll pay. Give the child another one, too." },
		Replies = {
			{ Text = "You'd pay for a stranger's brat? ...Here, child. Take another. Bow to the stranger!", When = { Nature = Bold } },
			{ Text = "Oh... oh, that's kind. The child's staring at you like you're a kami.", When = { Nature = Shy } },
			{ Text = "Paid! The neighbours will talk for a week. In your favor, for once.", When = { Nature = Gossip } },
			{ Text = "...Kind. Go on, child.", When = { Nature = Stoic } },
		},
	},
	DL_ThiefWork = {
		Label = "Let them work it off",
		Bond = 5,
		Sets = Outcome("DL_ChildWorks"),
		Next = "Chat",
		Player = { "Let the child sweep your step a week. Rice for work.", "Put the child to work. A full belly and a lesson both." },
		Replies = {
			{ Text = "Work for rice... yes. That's sense, {Sir}. You hear? Tomorrow, dawn, with a broom.", When = { Nature = AnyNature } },
			{ Text = "Work? Ha! I've a step that hasn't been swept since the last Obon. Done.", When = { Nature = Gossip } },
		},
	},
	DL_ThiefWatch = {
		Label = "Call the Shinsengumi",
		Bond = -1,
		Sets = Outcome("DL_ChildPunished"),
		Next = "Chat",
		Player = { "A thief is a thief. Call the Shinsengumi.", "Let the Shinsengumi deal with it. That's what they're for." },
		Replies = {
			{ Text = "Exactly. The Shinsengumi can teach what the mother didn't.", When = { Nature = Proud } },
			{ Text = "The Shinsengumi? For three rice balls? ...You're colder than you look.", When = { Nature = Brave } },
			{ Text = "The Shinsengumi... they'll cane the child. But... if you say so.", When = { Nature = Shy } },
			{ Text = "Ooh, the Shinsengumi! The mother will hear of this. Everyone will.", When = { Nature = Gossip } },
			{ Text = "...If that's the law.", When = { Nature = Stoic } },
		},
	},
	DL_ThiefAlms = {
		Label = "Call it alms",
		Trust = 1,
		Next = "Chat",
		Player = { "Call it alms. The kami notice such things.", "Write it off as an offering to the shrine." },
		Replies = { "Alms. Hmph. The kami had better notice, then.", "An offering to a very small, very hungry kami. Fine." },
	},
	DL_ThiefFavor = {
		Label = "Let me help instead",
		Show = { Favor = { "None" } },
		Action = "AskFavor",
		Bond = 3,
		Player = { "Let me make it up to you instead. Is there work I can do?", "I'll pay you back in sweat. What needs doing?" },
		Replies = {},
	},

	-- The guard's little thief
	DL_GThiefLaw = {
		Label = "Do your duty",
		Bond = 2,
		Sets = Outcome("DL_GThiefLaw"),
		Next = "Chat",
		Player = { "The book is the book. Do your duty.", "Bend the law once and it bends forever." },
		Replies = {
			{ Text = "Hmph. Spoken like a magistrate. Very well.", When = { Nature = Proud } },
			{ Text = "...That's what the book says. I'd hoped you'd say otherwise.", When = { Nature = Brave } },
			{ Text = "R-right. The captain would want it so. Come along, little one.", When = { Nature = Shy } },
			{ Text = "Duty. Yes. Everyone will hear the Shinsengumi was firm today.", When = { Nature = Gossip } },
			{ Text = "Duty, then.", When = { Nature = Stoic } },
		},
	},
	DL_GThiefFree = {
		Label = "Let the child go",
		Bond = 4,
		Sets = Outcome("DL_GThiefFree"),
		Next = "Chat",
		Player = { "Let the child go. A radish won't ruin the market.", "The cell makes thieves. A full belly doesn't." },
		Replies = {
			{ Text = "And if the captain asks? I say a passing stranger told me to?", When = { Nature = Proud }, Next = "DL_GThiefCaptain" },
			{ Text = "Ha. I was hoping you'd say that. Run, child. And don't come back hungry.", When = { Nature = Brave } },
			{ Text = "But the merchant saw! If the captain hears... what do I tell him?", When = { Nature = Shy }, Next = "DL_GThiefCaptain" },
			{ Text = "Off you go! I'll tell the merchant a dog ran off with it. Ha!", When = { Nature = Gossip } },
			{ Text = "...Run.", When = { Nature = Stoic } },
		},
	},
	DL_GThiefBlame = {
		Label = "Say I took the child",
		Bond = 5,
		Next = "Chat",
		Player = { "Tell your captain a stranger paid and took the child off your hands.", "Blame me. I'm a stranger. Strangers are good for blaming." },
		Replies = {
			{ Text = "Blame the stranger. Ha! That's the oldest trick in the post. Done.", When = { Nature = AnyNature } },
			{ Text = "You'd carry that for a child you don't know? ...Fine. Go on, brat. Run.", When = { Nature = Proud } },
		},
	},
	DL_GThiefPay = {
		Label = "I'll pay the merchant",
		Spend = 10,
		Bond = 7,
		Sets = Outcome("DL_GThiefPaid"),
		Next = "Chat",
		Player = { "Here. Ten Tetsu for the merchant. Then there's no theft to report.", "Pay the merchant with this. Paid isn't stolen." },
		Replies = {
			{ Text = "Paid isn't stolen. Hah. I'll write that in the book. Go on, child.", When = { Nature = AnyNature } },
			{ Text = "Ten Tetsu for a daikon thief. You're either a saint or a fool. ...Thank you.", When = { Nature = Proud } },
		},
	},
	DL_GThiefLeave = {
		Label = "Your call, guard",
		Next = "Chat",
		Player = { "That's the Shinsengumi's call, not mine.", "You wear the badge. You decide." },
		Replies = { "Hm. Everyone says that. Then they complain about what I decide.", "Fine. I'll flip a coin. Joking." },
	},

	-- The threat for the lender
	DL_ThreatYes = {
		Label = "I'll have a word",
		Bond = 6,
		Sets = Outcome("DL_ThreatSent"),
		Next = "Chat",
		Player = { "I'll pay {Lender} a polite visit. With my hand on my hilt.", "{Lender} will hear from me. Quietly." },
		Replies = {
			{ Text = "W-wait! Not too frightening! If {Lender} hires ronin, I'm the one they'll visit!", When = { Nature = { "Coward", "Timid" } }, Next = "DL_ThreatHow" },
			{ Text = "Ha! Let the old crow sweat. And tell {Lender} it was my idea. I'm not hiding.", When = { Nature = Bold } },
			{ Text = "Oh, I'd pay to see {Lender}'s face! Well. I can't pay. That's the point.", When = { Nature = Gossip } },
			{ Text = "Thank you, {Sir}. Truly. Only... gently, yes?", When = { Nature = { "Meek" } }, Next = "DL_ThreatHow" },
			{ Text = "Good.", When = { Nature = Stoic } },
		},
	},
	DL_ThreatSoft = {
		Label = "Only words, then",
		Trust = 2,
		Next = "Chat",
		Player = { "Only words. I'll remind {Lender} the village is watching.", "No blade. Just a reminder that people talk." },
		Replies = { "Yes. Words. Words are safe. Mostly.", "Thank you. Words, and maybe one stern look." },
	},
	DL_ThreatHard = {
		Label = "Fear works better",
		Mood = -3,
		Next = "Chat",
		Player = { "Fear works better than words. Trust me.", "A frightened lender is a patient lender." },
		Replies = { "Oh no. Oh no, no. What have I started?", "I... I didn't... please don't hurt anyone." },
	},
	DL_ThreatPay = {
		Label = "I'll pay part of it",
		Spend = 30,
		Bond = 11,
		Mood = 8,
		Sets = Outcome("DL_PaidDebt"),
		Next = "Chat",
		Player = { "How much is left? Here. Thirty Tetsu. Take it to {Lender} today.", "No threats. Take this to {Lender} and get your note back." },
		Replies = {
			{ Text = "Thirty... that's the last of it. The last! {Sir}, I... I can't...", When = { Nature = Shy } },
			{ Text = "I don't take charity. ...I take this. Thank you. My father thanks you.", When = { Nature = Proud } },
			{ Text = "Ha! You'd rather pay than fight? Wiser than me. I'll go now, before it vanishes.", When = { Nature = Brave } },
			{ Text = "Wait until the lane hears! A stranger paid {Lender}! Thank you, thank you!", When = { Nature = Gossip } },
			{ Text = "...My field. Thank you.", When = { Nature = Stoic } },
		},
	},
	DL_ThreatHeadman = {
		Label = "Go to the {Headman}",
		Trust = 1,
		Next = "Chat",
		Player = { "Take the note to the {Headman}. If you've nearly paid, there'll be a record.", "The {Headman} can check {Lender}'s sums." },
		Replies = {
			{ Text = "The {Headman} and {Lender} drink together every tenth day. Some help.", When = { Nature = Gossip } },
			{ Text = "A record... yes. I kept my receipts in the rice jar. I'll go.", When = { Nature = AnyNature } },
		},
	},
	DL_ThreatNo = {
		Label = "I'm no hired threat",
		Mood = -3,
		Next = "Chat",
		Player = { "I don't frighten people for others.", "Find someone else to wave a sword at {Lender}." },
		Replies = {
			{ Text = "Then what's the sword for? Decoration?", When = { Nature = Bold } },
			{ Text = "No... no, of course. I shouldn't have asked.", When = { Nature = Shy } },
			{ Text = "Pity. It would've been the talk of the year.", When = { Nature = Gossip } },
			{ Text = "Mm.", When = { Nature = Stoic } },
		},
	},

	-- The suitor
	DL_SuitorScare = {
		Label = "I'll scare him off",
		Bond = 5,
		Sets = Outcome("DL_ScaredSuitor"),
		Next = "Chat",
		Player = { "Point him out. He'll find another well.", "One look at my sword, and he'll court someone in the next valley." },
		Replies = {
			{ Text = "Ha! Good. Don't cut him. Much.", When = { Nature = Bold } },
			{ Text = "Just a little scare. He's not a bad boy, really. Just poor.", When = { Nature = Shy } },
			{ Text = "Do it at the well, at dusk. In front of everyone. Oh, I'll bring a cushion.", When = { Nature = Gossip } },
			{ Text = "Good.", When = { Nature = Stoic } },
		},
	},
	DL_SuitorAsk = {
		Label = "What does she want?",
		Trust = 1,
		Next = "DL_SuitorPlead",
		Player = { "And what does {N.Daughter} want?", "Have you asked {N.Daughter}?" },
		Replies = {
			{ Text = "Want? She's sixteen. She wants what she's told.", When = { Nature = Proud } },
			{ Text = "Him. Fool girl. ...The same as I was, at her age.", When = { Nature = Brave } },
			{ Text = "She... she cries when I forbid it. I hate that.", When = { Nature = Shy } },
			{ Text = "She'd wed him tomorrow under the plum tree, she says. Ugh. Plum trees.", When = { Nature = Gossip } },
			{ Text = "Him.", When = { Nature = Stoic } },
		},
	},
	DL_SuitorBless = {
		Label = "Give them a chance",
		Bond = 4,
		Sets = Outcome("DL_PleadedForLove"),
		Next = "Chat",
		Player = { "A poor match with love beats a rich one without it.", "Let them marry. You'll keep a daughter instead of losing one." },
		Replies = {
			{ Text = "...My own father said the same about me. I hated him for being right.", When = { Nature = Proud } },
			{ Text = "Ha. You sound like my grandmother. ...She was usually right.", When = { Nature = Brave } },
			{ Text = "Keep a daughter... yes. I don't want to lose her.", When = { Nature = Shy } },
			{ Text = "A wedding! Oh, the gossip. I mean the joy. Both.", When = { Nature = Gossip } },
			{ Text = "...Maybe.", When = { Nature = Stoic } },
		},
	},
	DL_SuitorTest = {
		Label = "Test the boy",
		Bond = 6,
		Sets = Outcome("DL_SuitorTested"),
		Next = "Chat",
		Player = { "Set him a task. Work your field ten days. See if he stays.", "Test him. A boy who'll sweat for her might be worth her." },
		Replies = {
			{ Text = "Ten days in the paddy! Ha! He'll run by the third. ...Won't he?", When = { Nature = Bold } },
			{ Text = "A test... that's fair. Nobody can say I was cruel.", When = { Nature = Shy } },
			{ Text = "Oh, that's wicked. I love it. The whole lane will watch.", When = { Nature = Gossip } },
			{ Text = "Ten days. Good.", When = { Nature = Stoic } },
		},
	},
	DL_SuitorLeave = {
		Label = "Not my place",
		Next = "Chat",
		Player = { "Family matters aren't for strangers.", "I'll stay out of your daughter's heart." },
		Replies = { "Hmph. Wise, maybe. Unhelpful, certainly.", "Fair. I'll scowl at him myself." },
	},

	-- The confession
	DL_ConfessYes = {
		Label = "Confess to the {Headman}",
		Bond = 4,
		Sets = Outcome("DL_UrgedConfess"),
		Next = "Chat",
		Player = { "Confess. Every day you wait, it grows heavier.", "Tell the {Headman}. {Neighbor} has carried your fault long enough." },
		Replies = {
			{ Text = "The fine... the shame... but you're right. Tomorrow at dawn. Before I lose my nerve.", When = { Nature = Shy } },
			{ Text = "...Yes. It galls me. But yes.", When = { Nature = Proud } },
			{ Text = "You're right. Today. I'll go today.", When = { Nature = Brave } },
			{ Text = "Everyone will know by supper. Well. I'd rather they heard it from me.", When = { Nature = Gossip } },
			{ Text = "Yes.", When = { Nature = Stoic } },
		},
	},
	DL_ConfessWith = {
		Label = "I'll stand with you",
		Bond = 9,
		Sets = Outcome("DL_StoodBy"),
		Next = "DL_ConfessAfter",
		Player = { "Confess, and I'll stand beside you when you do.", "You won't face the {Headman} alone. I'll be there." },
		Replies = {
			{ Text = "You'd... beside me? Then I can do it. I think I can do it.", When = { Nature = Shy }, More = { "And {Neighbor}? I owe {Neighbor.Him} more than words." } },
			{ Text = "I don't need a nursemaid. ...But I'll not refuse a witness.", When = { Nature = Proud }, More = { "And {Neighbor}. Words won't repay {Neighbor.Him}." } },
			{ Text = "Then let's go now, before I think better of it. And {Neighbor}... I owe {Neighbor.Him}.", When = { Nature = { "Brave", "Stoic", "Gossip" } } },
		},
	},
	DL_ConfessRepay = {
		Label = "Help repay {Neighbor}",
		Show = { Favor = { "None" } },
		Action = "AskFavor",
		Bond = 2,
		Player = { "Let me help you make it up to {Neighbor}. What's needed?", "Words aren't enough. What can I do?" },
		Replies = {},
	},
	DL_ConfessDone = {
		Label = "That's for you two",
		Next = "Chat",
		Player = { "What you owe {Neighbor} is between you two.", "Confess first. The rest will follow." },
		Replies = { "Yes. One weight at a time.", "Mm. First the {Headman}. Then {Neighbor}." },
	},
	DL_ConfessHide = {
		Label = "Keep it buried",
		Bond = 2,
		Sets = Outcome("DL_KeptSecret"),
		Next = "Chat",
		Player = { "What's done is done. Speak of it to no one.", "The fine's paid. Digging it up helps no one." },
		Replies = {
			{ Text = "Bury it... yes. Oh, thank you. I couldn't have faced the {Headman}.", When = { Nature = Shy } },
			{ Text = "Bury it? ...I'd hoped you'd tell me to be braver than that.", When = { Nature = Brave } },
			{ Text = "Good. My family name stays clean.", When = { Nature = Proud } },
			{ Text = "Bury it. Me? Keep a secret? ...Gods help me.", When = { Nature = Gossip } },
			{ Text = "...Hm.", When = { Nature = Stoic } },
		},
	},
	DL_ConfessLeave = {
		Label = "I can't judge that",
		Next = "Chat",
		Player = { "That's between you and your conscience.", "I'm the wrong one to ask." },
		Replies = { "Mm. My conscience is poor company these days.", "Of course. Thank you for listening, at least." },
	},

	-- The honesty test
	DL_OverHold = {
		Label = "Hold the basket",
		Trust = 1,
		Pay = 25,
		Next = "DL_OverCount",
		Player = { "Of course. Hand it here.", "Go on, I've got it." },
		Replies = {
			{ Text = "There, fixed. Thank you, {Sir}. Here, five Tetsu for your trouble. No, I insist!", When = { Nature = AnyNature } },
			{ Text = "Done. A small thanks, {Sir}. Don't refuse, it's rude.", When = { Nature = Bold } },
			{ Text = "Th-thank you. Here, a little something. It's not much.", When = { Nature = { "Timid", "Meek", "Coward" } } },
		},
	},
	DL_OverBusy = {
		Label = "Not now",
		Next = "Chat",
		Player = { "Forgive me, I'm in a hurry.", "Set it down on the step instead." },
		Replies = { "Oh. Of course. Hop, hop, then.", "Mm. I'll manage on one sandal." },
	},
	DL_OverReturn = {
		Label = "You gave too much",
		Spend = 20,
		Bond = 10,
		Sets = Outcome("DL_Honest"),
		Next = "Chat",
		Player = { "This is twenty-five, not five. Take the rest back.", "You've miscounted. Here's twenty back." },
		Replies = {
			{ Text = "Twenty-five? Ha! I counted it out on purpose. You passed, {Sir}.", When = { Nature = Gossip } },
			{ Text = "I know. I was watching what you'd do. Few hand it back.", When = { Nature = Proud } },
			{ Text = "Twenty-five?! Oh, my eyes... that was the rice money. Thank you, thank you.", When = { Nature = Shy } },
			{ Text = "...Good. I counted. I wanted to see.", When = { Nature = Stoic } },
			{ Text = "Ha! I wondered if you'd notice. An honest blade, then. Rare thing.", When = { Nature = Brave } },
		},
	},
	DL_OverKeep = {
		Label = "Thank you kindly",
		Bond = -8,
		Sets = Outcome("DL_KeptCoin"),
		Next = "Chat",
		Player = { "Thank you kindly.", "Most generous of you." },
		Replies = {
			{ Text = "...Mm. Yes. Safe roads, {Sir}.", When = { Nature = AnyNature } },
			{ Text = "Mm. Spend it well.", When = { Nature = { "Proud", "Stoic" } } },
		},
	},
	DL_OverAsk = {
		Label = "What's this really?",
		Trust = 1,
		Next = "DL_OverCaught",
		Player = { "Twenty-five Tetsu for holding a basket? What's this about?", "Nobody pays twenty-five for a moment's help. Why?" },
		Replies = {
			{ Text = "Sharp eyes. It's a little test. What will you do with it?", When = { Nature = { "Gossip", "Proud", "Brave", "Stoic" } } },
			{ Text = "T-twenty-five? Oh no, I meant five! ...Will you give it back?", When = { Nature = Shy } },
		},
	},
	DL_OverKeepBold = {
		Label = "Keep it anyway",
		Bond = -10,
		Sets = Outcome("DL_KeptCoin"),
		Next = "Chat",
		Player = { "A test is still a payment. I'll keep it.", "Your mistake, my luck." },
		Replies = {
			{ Text = "...I see. Then I've learned what I wanted.", When = { Nature = AnyNature } },
			{ Text = "That was the rice money... fine. Fine. Go.", When = { Nature = Shy } },
		},
	},

	-- The bribe
	DL_BribeTake = {
		Label = "Take the coin",
		Pay = 20,
		Bond = 3,
		Sets = Outcome("DL_TookBribe"),
		Next = "Chat",
		Player = { "Twenty Tetsu buys a lot of blindness. Deal.", "I see nothing. Pay me." },
		Replies = {
			"Smart. And you never saw me either.",
			{ Text = "Oh, thank the kami. Here. Don't let anyone see you count it.", When = { Nature = Shy } },
		},
	},
	DL_BribeWhy = {
		Label = "Whose rice is it?",
		Trust = 1,
		Next = "DL_BribeJudge",
		Player = { "Whose rice? Stolen from whom?", "What's really on that cart?" },
		Replies = {
			{ Text = "Ours! Grown here, hidden from the {Magistrate}'s tax men. Is that a crime?", When = { Nature = AnyNature }, More = { "Well. Yes. But is it wrong?" } },
			{ Text = "The village's own rice. Last year the tax took half, and old {Woman} starved in Second Month.", When = { Nature = AnyNature } },
		},
	},
	DL_BribeFree = {
		Label = "I saw nothing. Free.",
		Bond = 6,
		Sets = Outcome("DL_SilentFree"),
		Next = "Chat",
		Player = { "Keep your coin. Feed someone with it. I saw nothing.", "For that? No charge. I'm blind tonight." },
		Replies = {
			{ Text = "No coin? ...You're a strange one, {Sir}. A good strange one.", When = { Nature = AnyNature } },
			{ Text = "Free! Nobody does anything for free here. I'll tell— no. I'll tell no one.", When = { Nature = Gossip } },
		},
	},
	DL_BribeRefuse = {
		Label = "Keep your coin",
		Mood = -2,
		Next = "Chat",
		Player = { "Keep your coin. I'll walk where I please.", "I don't sell my eyes." },
		Replies = {
			{ Text = "Suit yourself. Just walk somewhere else tonight.", When = { Nature = AnyNature } },
			{ Text = "Oh. Oh dear. Forget I said anything. Please.", When = { Nature = Shy } },
		},
	},
	DL_BribeReport = {
		Label = "Shinsengumi will hear",
		Bond = -10,
		Mood = -10,
		Sets = Outcome("DL_Informed"),
		Next = "Chat",
		Player = { "Smuggling under the {Magistrate}'s nose? The Shinsengumi will hear of this.", "I'll tell the Shinsengumi exactly which road." },
		Replies = {
			{ Text = "You'd starve a village for a pat on the head from the {Magistrate}? Go, then.", When = { Nature = Bold }, Next = "End" },
			{ Text = "No... no, please. Half the village is counting on that cart.", When = { Nature = Shy } },
			{ Text = "Then I never spoke to you. And I'll make sure everyone knows what you are.", When = { Nature = Gossip }, Next = "End" },
			{ Text = "Do as you like.", When = { Nature = Stoic }, Next = "End" },
		},
	},

	-- The guard who dozed
	DL_NapLie = {
		Label = "I saw bandits. North.",
		Bond = 6,
		Sets = Outcome("DL_NapLied"),
		Next = "Chat",
		Player = { "Bandits, running north. Three of them. I saw them clearly.", "If the captain asks, I saw bandits on the north road." },
		Replies = {
			{ Text = "Three! Good, three is believable. You've done this before.", When = { Nature = Bold } },
			{ Text = "Oh, thank you. Thank you. I'll never close my eyes again. Never!", When = { Nature = Shy } },
			{ Text = "Three bandits, north road, one with a scar. Add a scar. Captains love a scar.", When = { Nature = Gossip } },
			{ Text = "Owed.", When = { Nature = Stoic } },
		},
	},
	DL_NapTruth = {
		Label = "Tell the captain",
		Trust = 2,
		Next = "DL_NapPush",
		Player = { "Tell your captain the truth. A lying guard is worse than a sleepy one.", "Own it. The captain will find out anyway." },
		Replies = {
			{ Text = "Easy for you. You don't answer to him.", When = { Nature = Proud } },
			{ Text = "...You're right. I'd rather be shamed than false.", When = { Nature = Brave }, Next = "Chat", Sets = Outcome("DL_NapConfessed") },
			{ Text = "He'll take my badge! My mother will hear! I can't...", When = { Nature = Shy } },
			{ Text = "The whole post will laugh at me for a year. ...They'd laugh longer if I lied. Fine.", When = { Nature = Gossip }, Next = "Chat", Sets = Outcome("DL_NapConfessed") },
			{ Text = "...Yes.", When = { Nature = Stoic }, Next = "Chat", Sets = Outcome("DL_NapConfessed") },
		},
	},
	DL_NapShame = {
		Label = "Better shamed than false",
		Bond = 3,
		Sets = Outcome("DL_NapConfessed"),
		Next = "Chat",
		Player = { "A sleepy guard gets latrine duty. A lying one gets the road.", "Shame fades. A lie on your record doesn't." },
		Replies = { "...Latrine duty. I can live through latrine duty. I'll tell him.", "Fine. Fine! I'll tell him. Don't watch me go." },
	},
	DL_NapHunt = {
		Label = "Let's find the thief",
		Trust = 2,
		Next = "DL_NapSuspect",
		Player = { "Who knew the storehouse would be unguarded? Think.", "Forget the lie. Who'd know your shift?" },
		Replies = {
			{ Text = "...{Neighbor}. {Neighbor.HeCap} asked when my shift ended. Yesterday. Very friendly.", When = { Nature = AnyNature }, More = { "I can't accuse a villager on a feeling. Unless someone looked into it for me." } },
		},
	},
	DL_NapAccuse = {
		Label = "Question {Neighbor}",
		Bond = 3,
		Sets = Outcome("DL_NapSuspected"),
		Next = "Chat",
		Player = { "Ask {Neighbor} a few questions. Look under the floor while you do.", "Visit {Neighbor}. Friendly. Watch {Neighbor.His} eyes." },
		Replies = {
			{ Text = "Under the floor... yes. Two sacks don't vanish. I'll go at shift change.", When = { Nature = AnyNature } },
			{ Text = "Question a villager? Me? ...With the badge, I suppose I can. Gods.", When = { Nature = Shy } },
		},
	},
	DL_NapFavor = {
		Label = "I'll look into it",
		Show = { Favor = { "None" } },
		Action = "AskFavor",
		Bond = 3,
		Player = { "I'll look into it for you. What do you need?", "Leave it with me. Where do I start?" },
		Replies = {},
	},
	DL_NapLeave = {
		Label = "Not my concern",
		Next = "Chat",
		Player = { "Your post, your trouble.", "I saw nothing, and I'll say nothing." },
		Replies = { "Hm. Saying nothing. That's something, I suppose.", "Then forget my face. Please." },
	},

	-- About the other day: how a choice turned out.
	DL_Followup = {
		Label = "About the other day",
		Show = { Flag = "DL_Pending", NoFlag = "DL_Fresh" },
		Clears = { "DL_Pending" },
		Next = "Chat",
		Player = { "How did that business turn out?", "I've been wondering how things went.", "So? What came of it?" },
		-- Filled in below from Callbacks.
		Replies = { "That business? Settled, {Sir}. Let's leave it there.", "Oh, that. It's done with. Thank you for asking." },
	},

	-- Answering how it turned out
	DL_CbGlad = {
		Label = "Glad to hear it",
		Trust = 2,
		Next = "Chat",
		Player = { "I'm glad it turned out well.", "Good. That's good to hear." },
		Replies = {
			{ Text = "It's thanks to you, {Sir}. Truly.", When = { Nature = Shy } },
			{ Text = "Well. You had a part in it, I'll admit.", When = { Nature = Proud } },
			{ Text = "Ha! Drink with me sometime. I'm buying. Once.", When = { Nature = Brave } },
			{ Text = "I've told everyone it was your idea. I hope you don't mind!", When = { Nature = Gossip } },
			{ Text = "Mm. Thanks to you.", When = { Nature = Stoic } },
		},
	},
	DL_CbHumble = {
		Label = "You did the hard part",
		Bond = 2,
		Next = "Chat",
		Player = { "I only talked. You did the hard part.", "The courage was yours, not mine." },
		Replies = {
			{ Text = "Courage? Me? ...Maybe a little. Thank you for saying so.", When = { Nature = Shy } },
			{ Text = "True. But you pointed the way. I'll not forget it.", When = { Nature = Bold } },
			{ Text = "Oh, stop. No, go on, say it again, louder.", When = { Nature = Gossip } },
			{ Text = "...Kind of you.", When = { Nature = Stoic } },
		},
	},
	DL_CbSorry = {
		Label = "I spoke too quickly",
		Bond = 4,
		Mood = 5,
		Next = "Chat",
		Player = { "I spoke too quickly. I'm sorry it went that way.", "I judged without knowing enough. Forgive me." },
		Replies = {
			{ Text = "...Hmph. An apology from a sword. That's rarer than justice. Accepted.", When = { Nature = Proud } },
			{ Text = "Oh, no, it's not your fault, {Sir}. Not really.", When = { Nature = Shy } },
			{ Text = "Well! I'll tell everyone you said that. Fair's fair.", When = { Nature = Gossip } },
			{ Text = "Said honestly. That's enough.", When = { Nature = { "Brave", "Stoic" } } },
		},
	},
	DL_CbStand = {
		Label = "I said what I saw",
		Mood = -3,
		Next = "Chat",
		Player = { "I said what I thought was right. I'd say it again.", "I don't take it back." },
		Replies = {
			{ Text = "...Hm. At least you don't bend with the wind. I can respect that.", When = { Nature = { "Brave", "Stoic" } } },
			{ Text = "Then we've nothing more to say.", When = { Nature = Proud }, Next = "End" },
			{ Text = "Oh. Of course. You're right, I'm sure.", When = { Nature = Shy } },
			{ Text = "Stubborn! I'll add that to the story.", When = { Nature = Gossip } },
		},
	},
	DL_CbAdmit = {
		Label = "Yes. It was me.",
		Bond = -3,
		Mood = -4,
		Next = "Chat",
		Player = { "Yes. I told them. What you did was wrong.", "It was me. I won't lie about it." },
		Replies = {
			{ Text = "At least you say it to my face. More than most would.", When = { Nature = { "Brave", "Stoic" } } },
			{ Text = "Then we're done, you and I.", When = { Nature = Proud }, Next = "End" },
			{ Text = "I knew it. I knew it and I still hoped.", When = { Nature = Shy } },
			{ Text = "I knew it! I told everyone it was you, and I was right.", When = { Nature = Gossip } },
		},
	},
	DL_CbDeny = {
		Label = "It wasn't me",
		Bond = 2,
		Mood = 3,
		Next = "Chat",
		Player = { "It wasn't me. This village has plenty of eyes.", "Not me. Look closer to home." },
		Replies = {
			{ Text = "Hmm. True, half the lane has eyes like hawks. I'll believe you. For now.", When = { Nature = Gossip } },
			{ Text = "...Fine. I'll take your word. Don't make me regret it.", When = { Nature = Bold } },
			{ Text = "Oh... then I'm sorry I asked. It's been eating at me.", When = { Nature = Shy } },
			{ Text = "Mm.", When = { Nature = Stoic } },
		},
	},
	DL_CbReassure = {
		Label = "You did what you had to",
		Trust = 2,
		Next = "Chat",
		Player = { "You did what you had to. Let it rest.", "No choice was clean. You picked one. Live with it." },
		Replies = {
			{ Text = "I hope so. I keep telling myself so.", When = { Nature = AnyNature } },
			{ Text = "Let it rest. Easier said, {Sir}. But thank you.", When = { Nature = Shy } },
			{ Text = "Hmph. I didn't need telling. ...But I'm glad you did.", When = { Nature = Proud } },
		},
	},
	DL_CbMend = {
		Label = "Then make it right",
		Bond = 3,
		Next = "Chat",
		Player = { "Then make it right. It's not too late.", "If it weighs on you, set it down. Go and mend it." },
		Replies = {
			{ Text = "...Yes. I know what I have to do. I think I always knew.", When = { Nature = AnyNature } },
			{ Text = "Mend it. Right. Tomorrow. ...Today. Today.", When = { Nature = Shy } },
			{ Text = "You're right. And I'll do it loudly, so everyone sees.", When = { Nature = Gossip } },
		},
	},
	DL_CbSpouseLaugh = {
		Label = "Ha! Serves you right",
		Trust = 2,
		Next = "Chat",
		Player = { "Ha! Serves you right.", "Two whole days? Impressive, really." },
		Replies = {
			"Laugh, go on. I sleep with the ox now.",
			{ Text = "Don't laugh! ...All right, laugh. It was a bit funny. {N.Spouse} threw the dice in the well.", When = { Nature = AnyNature } },
		},
	},
	DL_CbPurseQuiet = {
		Label = "I saw nothing",
		Bond = 3,
		Next = "Chat",
		Player = { "I saw nothing. I don't even remember your face.", "What purse?" },
		Replies = { "Good. Good. ...What purse indeed.", "Thank you. My heart hasn't stopped pounding in days." },
	},
	DL_CbPurseReturn = {
		Label = "Give it back now",
		Bond = 2,
		Sets = Outcome("DL_PurseReturned"),
		Next = "Chat",
		Player = { "Give it back. Say you just found it. Nobody will doubt you.", "Return it today, and you'll sleep again." },
		Replies = {
			{ Text = "Just found it... yes. In the ditch. Again. ...I'll go now.", When = { Nature = AnyNature } },
			{ Text = "Return it? After all this? ...Fine. You're right. I hate that you're right.", When = { Nature = Proud } },
		},
	},
	DL_CbThreatAgain = {
		Label = "Shall I visit again?",
		Mood = 2,
		Next = "Chat",
		Player = { "Shall I pay {Lender} another visit?", "Want me to remind {Lender} about your cousin?" },
		Replies = { "No! No. One visit is plenty. The whole village is talking.", "Ha. Tempting. But no. Let the crow forget my name." },
	},
	DL_CbThreatFair = {
		Label = "Pay what you owe",
		Trust = 1,
		Next = "Chat",
		Player = { "Use the year well. Pay what you owe and be free of {Lender}.", "Clear the debt this year. Then no one owns you." },
		Replies = { "Every Tetsu. I've a jar under the floor for it already.", "That's the plan. Free by next harvest, or bust." },
	},
	DL_CbSecretConfess = {
		Label = "Then confess now",
		Bond = 4,
		Sets = Outcome("DL_UrgedConfess"),
		Clears = { "DL_KeptSecret" },
		Next = "Chat",
		Player = { "Then dig it up. Go to the {Headman} now.", "I was wrong to say bury it. Confess." },
		Replies = {
			{ Text = "...Yes. Today. Before the next kind greeting kills me.", When = { Nature = AnyNature } },
			{ Text = "You change your mind like the wind. ...But this time the wind is right.", When = { Nature = Proud } },
		},
	},
	DL_CbSecretHold = {
		Label = "Hold your tongue",
		Bond = -2,
		Next = "Chat",
		Player = { "Hold your tongue. It'll pass.", "Guilt fades. Fines don't." },
		Replies = { "...Will it? I hope you're right, {Sir}.", "Mm. Maybe for you." },
	},
	DL_CbHonestGift = {
		Label = "Accept the gift",
		Once = "DL_HonestGift",
		Trust = 2,
		Give = { Item = "Rice", Count = 2 },
		Next = "Chat",
		Player = { "Thank you. I'll eat it gladly.", "Then I won't argue." },
		Replies = { "Good. Honest people should eat well. Somebody has to.", "There. Now we're even. Almost." },
	},
	DL_CbKeptReturn = {
		Label = "Take it back",
		Spend = 20,
		Bond = 7,
		Next = "Chat",
		Player = { "You're right. Here. Twenty Tetsu. I should have said so.", "I kept it, and I've regretted it. Take it back." },
		Replies = {
			{ Text = "...Late is better than never. Thank you, {Sir}.", When = { Nature = AnyNature } },
			{ Text = "Hmph. Late. But it's back. I'll think better of you. A little.", When = { Nature = Proud } },
		},
	},
	DL_CbKeptShrug = {
		Label = "You paid me",
		Bond = -3,
		Mood = -5,
		Next = "Chat",
		Player = { "You paid me. That's all I know.", "Test me with coin, lose coin." },
		Replies = { "So I did. I won't make that mistake twice.", "Hm. {GoodDay}, {Sir}." },
	},
	DL_CbBribeAgain = {
		Label = "Same price",
		Bond = 2,
		Mood = 3,
		Next = "Chat",
		Player = { "Same price, same blindness.", "Send word when the next cart comes." },
		Replies = { "Ha! A partner. I'll send word with the moon.", "Good. Quiet as an owl, you are." },
	},
	DL_CbBribeDone = {
		Label = "Never again",
		Mood = -2,
		Next = "Chat",
		Player = { "Once was enough. Don't ask again.", "Never again. Find other eyes." },
		Replies = { "Suit yourself. You know where to find me.", "Pity. Rice tastes better when it's untaxed." },
	},
}

local Nodes: { [string]: { string } } = {
	DL_Stone = { "DL_StoneMine", "DL_StoneProof", "DL_StoneOther", "DL_StoneLeave" },
	DL_StoneHaul = { "DL_HaulStand", "DL_HaulTalk", "DL_HaulAlone" },
	DL_StoneJudge = { "DL_StoneSplit", "DL_StoneHeadman", "DL_StoneNeighbor", "DL_StoneLeave" },

	DL_Tool = { "DL_ToolPay", "DL_ToolDoubt", "DL_ToolMend", "DL_ToolLeave" },
	DL_ToolDoor = { "DL_ToolDoorGo", "DL_ToolDoorAsk", "DL_ToolLeave" },
	DL_ToolJudge = { "DL_ToolHalf", "DL_ToolNoFault", "DL_ToolMend", "DL_ToolLeave" },

	DL_Water = { "DL_WaterLie", "DL_WaterAmends", "DL_WaterNo", "DL_WaterReport" },
	DL_WaterPush = { "DL_WaterHonor", "DL_WaterLie", "DL_WaterLeave" },
	DL_WaterCome = { "DL_WaterComeYes", "DL_WaterLie", "DL_WaterLeave" },

	DL_Spouse = { "DL_SpouseLie", "DL_SpouseTruth", "DL_SpouseCover", "DL_SpouseLeave" },
	DL_SpousePush = { "DL_SpouseLie", "DL_SpouseCover", "DL_SpouseShame" },

	DL_Purse = { "DL_PurseOwner", "DL_PurseTemple", "DL_PurseKeep", "DL_PurseLeave" },
	DL_PurseSplit = { "DL_PurseTakeCut", "DL_PurseNoCut", "DL_PurseRethink" },

	DL_Thief = { "DL_ThiefMercy", "DL_ThiefPay", "DL_ThiefWork", "DL_ThiefWatch" },
	DL_ThiefWho = { "DL_ThiefPay", "DL_ThiefFavor", "DL_ThiefAlms" },
	DL_GuardThief = { "DL_GThiefLaw", "DL_GThiefFree", "DL_GThiefPay", "DL_GThiefLeave" },
	DL_GThiefCaptain = { "DL_GThiefBlame", "DL_GThiefPay", "DL_GThiefLeave" },

	DL_Threat = { "DL_ThreatYes", "DL_ThreatPay", "DL_ThreatHeadman", "DL_ThreatNo" },
	DL_ThreatHow = { "DL_ThreatSoft", "DL_ThreatHard" },

	DL_Suitor = { "DL_SuitorScare", "DL_SuitorAsk", "DL_SuitorLeave" },
	DL_SuitorPlead = { "DL_SuitorBless", "DL_SuitorTest", "DL_SuitorScare", "DL_SuitorLeave" },

	DL_Confess = { "DL_ConfessYes", "DL_ConfessWith", "DL_ConfessHide", "DL_ConfessLeave" },
	DL_ConfessAfter = { "DL_ConfessRepay", "DL_ConfessDone" },

	DL_Overpay = { "DL_OverHold", "DL_OverBusy" },
	DL_OverCount = { "DL_OverReturn", "DL_OverAsk", "DL_OverKeep" },
	DL_OverCaught = { "DL_OverReturn", "DL_OverKeepBold" },

	DL_Bribe = { "DL_BribeTake", "DL_BribeWhy", "DL_BribeReport", "DL_BribeRefuse" },
	DL_BribeJudge = { "DL_BribeFree", "DL_BribeTake", "DL_BribeRefuse" },

	DL_GuardNap = { "DL_NapLie", "DL_NapTruth", "DL_NapHunt", "DL_NapLeave" },
	DL_NapPush = { "DL_NapShame", "DL_NapLie", "DL_NapLeave" },
	DL_NapSuspect = { "DL_NapAccuse", "DL_NapFavor", "DL_NapLeave" },

	-- Answering how it turned out
	DL_CbWarm = { "DL_CbGlad", "DL_CbHumble", "BackRoot" },
	DL_CbSour = { "DL_CbSorry", "DL_CbStand", "BackRoot" },
	DL_CbBetrayed = { "DL_CbAdmit", "DL_CbDeny", "BackRoot" },
	DL_CbDoubt = { "DL_CbReassure", "DL_CbMend", "BackRoot" },
	DL_CbSpouse = { "DL_CbSpouseLaugh", "DL_CbMend", "BackRoot" },
	DL_CbPurse = { "DL_CbPurseQuiet", "DL_CbPurseReturn", "BackRoot" },
	DL_CbThreat = { "DL_CbThreatAgain", "DL_CbThreatFair", "BackRoot" },
	DL_CbSecret = { "DL_CbSecretConfess", "DL_CbSecretHold", "BackRoot" },
	DL_CbHonest = { "DL_CbHonestGift", "DL_CbGlad", "BackRoot" },
	DL_CbKept = { "DL_CbKeptReturn", "DL_CbKeptShrug", "BackRoot" },
	DL_CbBribe = { "DL_CbBribeAgain", "DL_CbBribeDone", "BackRoot" },
}

-- Each callback becomes a reply of "About the other day" and, for some, a scene the NPC starts itself.
-- Either one tells it once ("<Flag>Done").
local FollowupReplies = Options.DL_Followup.Replies
for _, Callback in Callbacks do
	local Done = Callback.Flag .. "Done"
	local Lines: { Dialogue.Entry } = {}
	for _, Line in Callback.Lines do
		local When: Dialogue.Condition = { Flag = Callback.Flag, NoFlag = Done }
		for Key, Value in Line.When or {} do
			(When :: any)[Key] = Value
		end
		local Entry: Dialogue.Entry = { Text = Line.Text, More = Line.More, When = When, Sets = { Done }, Next = Callback.Node }
		table.insert(FollowupReplies, Entry)
		table.insert(Lines, Entry)
	end

	if Callback.Opener then
		table.insert(Openers, {
			Id = "DL_Cb" .. Callback.Flag,
			When = { Flag = Callback.Flag, NoFlag = Done },
			Lines = Lines,
			Node = Callback.Node,
		})
	end
end

local Pack: Dialogue.Pack = {
	Nodes = Nodes,
	Options = Options,
	Openers = Openers,
	Inject = {
		VillagerTalk = { "DL_Followup" },
		GuardTalk = { "DL_Followup" },
	},
}

return Pack
