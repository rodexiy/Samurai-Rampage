-- What village NPCs say when they ask a player for a favor (NpcFavorService). Every line is a template:
-- {Sir} is how the NPC addresses the player and is filled by the conversation; {N}, {N.Spouse},
-- {N.SpouseWord} ("wife" or "husband"), {N.Son}, {Doctor}, {Lender}, {Village} and the rest come from
-- NpcChatterService:GetValues; NpcFavorService adds {Item}, {Count}, {Place}, {Direction}, {Recipient}
-- and {Minutes} where they make sense. Any person can be followed by a pronoun, which fits whether they
-- are a man or a woman: {N.He}, {N.Spouse.Him}, {Recipient.His}, {Recipient.HeCap}, {Recipient.HisCap}.
-- Received lines are said by the recipient, but their {N} is still the NPC who asked for the favor.
--
-- A line written as { Text = "...", Jobs = { "cook" } } is only said by NPCs of those trades.
export type Line = string | { Text: string, Jobs: { string }? }

-- One way to propose the favor: 1 to 3 bubbles said one after the other.
export type Ask = { Bubbles: { string }, Jobs: { string }? }

export type Kind = {
	Ask: { Ask },
	Accept: { Line },
	Hint: { Line },
	Thanks: { Line },
	-- When the favor failed (time ran out, someone else dealt with it).
	Failed: { Line },
	-- When the player gives the favor up.
	GiveUp: { Line },
}

export type Favors = {
	Kinds: { [string]: Kind },
	-- Said by the NPC a delivery is carried to, when the player arrives.
	Received: { string },
	-- What a delivery is: "Carry this {Item}".
	Parcels: { string },
	-- What an NPC may have lost: "my {Item}".
	LostThings: { string },
}

local Favors: Favors = {
	Kinds = {
		Fish = {
			Ask = {
				{
					Jobs = { "fisherman" },
					Bubbles = {
						"My nets came up torn this morning, {Sir}, and the river gave me nothing.",
						"If you could catch {Count} {Item}, my family would not go to bed hungry tonight.",
					},
				},
				{
					Jobs = { "cook" },
					Bubbles = {
						"The teahouse expects {Item} on the table tonight, and I have none, {Sir}.",
						"Bring me {Count} and the okami will not turn me out into the street.",
					},
				},
				{
					Jobs = { "ferryman", "tofu maker" },
					Bubbles = {
						"I am bound to my work from dawn to dusk, {Sir}, and cannot go to the water.",
						"My {N.SpouseWord} {N.Spouse} lies sick and craves {Item}. Could you catch {Count} for {N.Spouse.Him}?",
					},
				},
				{
					Bubbles = {
						"My father is old, {Sir}, and his stomach keeps nothing down but fish broth.",
						"Could you bring me {Count} {Item}? I cannot leave his side to go fishing.",
					},
				},
				{
					Bubbles = {
						"The tax collector took our rice, and the children grow thinner every day.",
						"Even {Count} {Item} from the river would keep them a few days more, {Sir}.",
					},
				},
			},
			Accept = {
				"Bless you, {Sir}. Any rod will do, and the river is patient.",
				"Thank you. I will tell the household to set the pot on the fire.",
				"You have a kind heart, {Sir}. I will be waiting here.",
				{ Text = "Thank you, {Sir}. Not too small, mind; the guests have sharp eyes.", Jobs = { "cook" } },
			},
			Hint = {
				"Cast where the water runs slow and deep, {Sir}. Fish like the shade under the banks.",
				"Any river or stretch of coast will do. This season the {Item} are biting.",
				"Take a fishing rod and be patient. When the fish bites, pull, but not too hard.",
				"I need {Count} {Item}, {Sir}. Others will not do for this.",
			},
			Thanks = {
				"Fresh from the water! My family will eat tonight, {Sir}.",
				"I will not forget this. Take these coins; it is little, but honestly earned.",
				"My father will have his broth. May the river gods favor you, {Sir}.",
				{ Text = "These will do nicely. The okami will never know how close it was.", Jobs = { "cook" } },
			},
			Failed = {
				"No matter, {Sir}. The river gives and takes as it pleases.",
				"Then we will make do with millet again. It is not the first time.",
			},
			GiveUp = {
				"I understand, {Sir}. The river is not kind to everyone.",
				"Then I will mend my nets and try again myself. Thank you all the same.",
			},
		},

		Wood = {
			Ask = {
				{
					Jobs = { "carpenter" },
					Bubbles = {
						"The temple roof must be closed before the rains, {Sir}, and I am short of timber.",
						"If I fail, the priest will hire another man, and my sons will go without work.",
						"Could you cut me {Count} {Item}?",
					},
				},
				{
					Jobs = { "charcoal burner" },
					Bubbles = {
						"My kilns have gone cold, {Sir}. Without charcoal the smith will not pay us.",
						"Bring me {Count} {Item} and I can light them again before the month is out.",
					},
				},
				{
					Jobs = { "cooper" },
					Bubbles = {
						"The brewer wants his barrels by the new moon, and I have no staves left, {Sir}.",
						"If you could bring {Count} {Item}, I would not lose the brewery's custom.",
					},
				},
				{
					Jobs = { "potter" },
					Bubbles = {
						"My pots are shaped and drying, {Sir}, but I have no wood to fire the kiln.",
						"If they dry too long they crack, and a season of work is lost. Bring {Count} {Item}?",
					},
				},
				{
					Bubbles = {
						"Our woodshed is empty, {Sir}, and my mother coughs all night from the cold.",
						"Could you cut {Count} {Item} for us? My back is too bad to swing an axe.",
					},
				},
			},
			Accept = {
				"Thank you, {Sir}. Cedar or pine, it makes no difference to me.",
				"Bless you. I will clear a space by the door for the wood.",
				"You have strong arms, {Sir}. I am grateful.",
			},
			Hint = {
				"Take an axe to any tree in the woods, {Sir}. Fell it, then cut the trunk into logs.",
				"The forest outside the village is full of good timber. I need {Count} {Item}.",
				"Swing low and steady, and mind where the tree falls, {Sir}.",
			},
			Thanks = {
				"Good straight wood! The work can go on, {Sir}. Please, take this.",
				"Now we will be warm tonight. I have little, but this is yours.",
				{ Text = "The kilns will burn again. The smith will pay, and so do I.", Jobs = { "charcoal burner" } },
				{ Text = "The roof will be closed before the rains. The priest will hear your name.", Jobs = { "carpenter" } },
			},
			Failed = {
				"Never mind, {Sir}. Someone else brought wood in the end.",
				"It is too late now. The work went to another man.",
			},
			GiveUp = {
				"I see. Felling trees is hard work; I cannot blame you, {Sir}.",
				"Then I will ask my nephew. He is lazy, but he owns an axe.",
			},
		},

		Medicine = {
			Ask = {
				{
					Bubbles = {
						"My daughter {N.Daughter} cut her leg on a sickle, {Sir}, and the wound has gone red.",
						"Doctor {Doctor} has no clean cloth left. Could you bring me {Count} {Item}?",
					},
				},
				{
					Jobs = { "guard" },
					Bubbles = {
						"Two of our men were cut by bandits on the road, {Sir}. The wounds will fester.",
						"Bring {Count} {Item} for them, and the guard post will owe you.",
					},
				},
				{
					Bubbles = {
						"My father fell from the roof, {Sir}, and the bleeding never stops for long.",
						"Please, {Count} {Item}. I would not ask a stranger if there were another way.",
					},
				},
				{
					Bubbles = {
						"Doctor {Doctor} has been run off his feet since the fever came to {Village}.",
						"He asked me to find {Count} {Item}, {Sir}, but I do not know how they are made.",
					},
				},
				{
					Jobs = { "blacksmith" },
					Bubbles = {
						"A bar slipped at the forge and burned my apprentice's arm to the elbow, {Sir}.",
						"If it is not bound with clean cloth soon, he will lose it. Bring {Count} {Item}?",
					},
				},
			},
			Accept = {
				"Thank you, {Sir}. I will boil water and wait for you.",
				"Bless you. Please do not be long.",
				"The gods will remember this, {Sir}, even if I am too poor to repay it.",
			},
			Hint = {
				"Bandages are made from healing herbs, {Sir}. Two bundles of herbs make one.",
				"Healing herbs grow wild in the grass outside the village. Gather them, then bind them.",
				"I need {Count} {Item}, {Sir}, clean ones if you can.",
			},
			Thanks = {
				"The bleeding has stopped, {Sir}. You may well have saved a life today.",
				"Clean cloth at last. Please, take this for your trouble.",
				"Doctor {Doctor} will be glad of these. And I am glad of you, {Sir}.",
				{ Text = "The men will fight again thanks to you, {Sir}. The post is in your debt.", Jobs = { "guard" } },
			},
			Failed = {
				"The doctor found cloth elsewhere, {Sir}. No harm done.",
				"It is too late now. We did what we could without it.",
			},
			GiveUp = {
				"I understand, {Sir}. I will ask at the temple instead.",
				"Then I will tear up my old kimono. It will have to do.",
			},
		},

		Fox = {
			Ask = {
				{
					Bubbles = {
						"A fox has been at our hens, {Sir}. Three gone this week, and only feathers left.",
						"Without eggs to sell we cannot pay the lender. Could you hunt it down?",
					},
				},
				{
					Jobs = { "rice farmer", "silk farmer" },
					Bubbles = {
						"The fox comes every night and takes another hen. My {N.SpouseWord} weeps over the empty coop.",
						"I am no hunter, {Sir}. Would you kill it for us?",
					},
				},
				{
					Jobs = { "guard" },
					Bubbles = {
						"The headman wants the fox that raids the coops dead, and I cannot leave my post.",
						"Hunt it down for me, {Sir}, and I will see that you are paid.",
					},
				},
				{
					Bubbles = {
						"Some say the fox is a spirit and should be left alone. My children say it must eat too.",
						"But it took our last laying hen, {Sir}. I need it gone before it takes the rooster.",
					},
				},
			},
			Accept = {
				"Foxes are clever, {Sir}. Watch the edges of the woods.",
				"Thank you. I will sleep better knowing someone is after it.",
				"Bring me no tail, {Sir}. Only tell me it is done.",
			},
			Hint = {
				"Foxes keep to the woods {Direction} of here, {Sir}. Go quietly; they hear well.",
				"Any fox will do. They all smell of my hens to me.",
				"A bow serves best. A fox runs faster than any man, {Sir}.",
			},
			Thanks = {
				"Dead? Then my hens can roost in peace. Take this, {Sir}, with my thanks.",
				"You have done what no one else would. The children will have eggs again.",
				"I will burn incense for the fox's spirit, and pay you for your trouble, {Sir}.",
			},
			Failed = {
				"The guards trapped a fox at last, {Sir}. Never mind it now.",
				"The fox has moved on, it seems. We will mend the coop and hope.",
			},
			GiveUp = {
				"I see. Foxes are hard to catch; no shame in it, {Sir}.",
				"Then I will sit up with a stick tonight. Thank you all the same.",
			},
		},

		Ronin = {
			Ask = {
				{
					Bubbles = {
						"A masterless samurai has camped {Direction} of the village, {Sir}. He takes what he likes.",
						"He beat {Someone} half to death for refusing him sake. Please drive him away.",
					},
				},
				{
					Jobs = { "guard" },
					Bubbles = {
						"A ronin is bullying the farmers {Direction} of here, and he is better with a blade than I.",
						"Drive him off, {Sir}, and I need not report my failure to the magistrate.",
					},
				},
				{
					Bubbles = {
						"There is a ronin near the village who demands rice from every house, {Sir}.",
						"My daughter is afraid to fetch water. Will you deal with him?",
					},
				},
				{
					Jobs = { "peddler", "porter" },
					Bubbles = {
						"A ronin stopped me on the road {Direction} of here and took half my goods, {Sir}.",
						"Next time he will take all of it, and my life with it. Will you make him leave?",
					},
				},
			},
			Accept = {
				"Be careful, {Sir}. He wears two swords and knows how to use them.",
				"Thank you. I will bar the door until I hear he is gone.",
				"May the gods guide your blade, {Sir}.",
			},
			Hint = {
				"He was last seen {Direction} of here, near the edge of the village.",
				"Look for a man with a long sword and no master's crest, {Sir}.",
				"Whether he dies or runs, I do not care, {Sir}. Only that he goes.",
			},
			Thanks = {
				"He is gone? Then we can sleep with the doors unbarred tonight. Take this, {Sir}.",
				"You did what the guards would not. The whole village owes you.",
				"I knew there was still honor in a blade. Please, accept this, {Sir}.",
			},
			Failed = {
				"The guards took care of him in the end, {Sir}. Still, thank you for listening.",
				"The ronin moved on before you found him. Perhaps he grew bored of us.",
			},
			GiveUp = {
				"I understand, {Sir}. No one should die for another man's rice.",
				"Then we will pay him and pray he leaves. Thank you for hearing me out.",
			},
		},

		LostItem = {
			Ask = {
				{
					Bubbles = {
						"I lost my {Item} somewhere around the village, {Sir}. It was my late father's.",
						"If I cannot find it before his memorial, I will shame his spirit.",
					},
				},
				{
					Bubbles = {
						"My {Item} slipped from my sash on the way home, {Sir}. It is all my mother left me.",
						"My eyes are not what they were. Would you search for it?",
					},
				},
				{
					Jobs = { "peddler", "porter" },
					Bubbles = {
						"I dropped my {Item} somewhere near the village, {Sir}, and my trade depends on it.",
						"Without it no merchant in {Village} will deal with me. Could you look for it?",
					},
				},
				{
					Bubbles = {
						"My son {N.Son} hid my {Item} for a joke and cannot remember where.",
						"I will tan the boy's hide unless it turns up. Could you look, {Sir}?",
					},
				},
			},
			Accept = {
				"Thank you, {Sir}. It cannot be far, I am sure of it.",
				"Bless you. Sharp young eyes will find it sooner than mine.",
				"I will wait here, {Sir}, in case it turns up on its own.",
			},
			Hint = {
				"I walked {Direction} of here before I noticed it was gone, {Sir}.",
				"I set it down by some old jars, I think. Look near pots and vases.",
				"It cannot be far, {Sir}. Somewhere {Direction} of here.",
			},
			Thanks = {
				"My {Item}! You found it! I could weep, {Sir}. Please, take this.",
				"My father's spirit can rest now. Thank you, {Sir}.",
				"I had given it up for lost. You have a good eye, {Sir}.",
			},
			Failed = {
				"Never mind it now, {Sir}. Some things are meant to be lost.",
				"Someone else found it in the end. Thank you for looking.",
			},
			GiveUp = {
				"I understand, {Sir}. It is only a small thing to anyone but me.",
				"Then I will light a candle at the temple and hope it turns up.",
			},
		},

		Delivery = {
			Ask = {
				{
					Bubbles = {
						"This {Item} must reach {Recipient} in {Place} at once, {Sir}.",
						"If it is late, the bargain is lost and my family with it. Have you a horse?",
					},
				},
				{
					Jobs = { "peddler", "porter" },
					Bubbles = {
						"My legs are too slow, and the {Item} is promised to {Recipient} in {Place}.",
						"Ride hard, {Sir}, and I will pay you a porter's wage twice over.",
					},
				},
				{
					Bubbles = {
						"{Recipient} in {Place} is waiting on this {Item}, {Sir}. {Recipient.HisCap} mother is gravely ill.",
						"On foot I would never arrive in time. Could you ride there for me?",
					},
				},
				{
					Jobs = { "guard" },
					Bubbles = {
						"Orders for {Place}, {Sir}. {Recipient} must have this {Item} quickly.",
						"I cannot leave my watch. Take a horse and ride.",
					},
				},
			},
			Accept = {
				"Ride {Direction}, {Sir}, and do not stop to rest. You have {Minutes} minutes at most.",
				"Thank you! Give it to {Recipient} {Recipient.Him}self and no one else.",
				"Go now, {Sir}. Every moment counts.",
			},
			Hint = {
				"{Place} lies {Direction} of here. Follow the road and ask for {Recipient}.",
				"You have no time to walk, {Sir}. Call your horse and ride.",
				"Put the {Item} in {Recipient}'s own hands, {Sir}.",
			},
			Thanks = {
				"{Recipient} has it in time? Thank the gods. Here, take this for your trouble.",
				"You rode like the wind, {Sir}. I owe you more than these coins.",
				"The bargain is saved, and so is my family. Thank you, {Sir}.",
			},
			Failed = {
				"Too late, {Sir}. {Recipient} would not wait. The fault is mine for asking so much.",
				"The {Item} is worthless now. Still, you tried, and I thank you.",
				"It did not arrive in time. Well, the gods decide these things.",
			},
			GiveUp = {
				"Then give it back, {Sir}. I will find a runner, if one can still be had.",
				"I understand. It was a long road to ask of a stranger.",
			},
		},
	},

	Received = {
		"Ah, the {Item} from {N}! Just in time. Tell {N.Him} {N.He} has my thanks.",
		"From {N}? Good. I had nearly given up hope.",
		"You rode hard, I see. I will send word to {N} that it arrived.",
	},

	Parcels = {
		"letter",
		"packet of medicine",
		"rice ledger",
		"wedding gift",
		"sealed contract",
		"bolt of silk",
	},

	LostThings = {
		"tobacco pouch",
		"prayer beads",
		"hair comb",
		"family seal",
		"bamboo flute",
		"coin purse",
		"protective charm",
	},
}

return Favors
