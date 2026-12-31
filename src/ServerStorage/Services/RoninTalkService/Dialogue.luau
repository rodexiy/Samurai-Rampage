-- What there is to say to a ronin met on the road (RoninTalkService). The lines are English templates,
-- translated by LocalizationService (its RoninRoad dictionaries).
export type Topic = {
	Id: string,
	Label: string,
	-- Only comes up once the ronin has talked about this other topic.
	After: string?,
	Player: { string },
	Replies: { string },
}
export type Exchange = { Label: string, Player: { string }, Replies: { string } }

-- In the order they come up; each is asked once.
local Topics: { Topic } = {
	{
		Id = "Headed",
		Label = "Where are you headed?",
		Player = { "Where does this road take you?", "Headed somewhere, or just walking?" },
		Replies = {
			"Mibu, if my sandals last. After that, wherever nobody knows my face.",
			"Away from the last place. That's as far as the plan goes.",
			"Two days from here there's a man who owes me an apology. Or a fight. I'll take either.",
		},
	},
	{
		Id = "Alone",
		Label = "You travel alone?",
		After = "Headed",
		Player = { "All this way by yourself?", "Nobody walks with you?" },
		Replies = {
			"I had a companion. He snored all night, every night. Then one night he didn't.",
			"Alone, nobody slows me down. Nobody to close my eyes, either.",
			"There's me and there's the sword. One of us is good company.",
		},
	},
	{
		Id = "Road",
		Label = "Is the road safe?",
		Player = { "Is it safe to keep going this way?", "Can anyone walk this road in peace?" },
		Replies = {
			"By day, mostly. At dusk I stop counting the lights between the trees.",
			"Safe? I saw a yokai two nights ago, and it isn't even that night of the year.",
			"Bandits I can hear coming. It's the quiet stretches I don't like.",
		},
	},
	{
		Id = "Forest",
		Label = "What's in the forest?",
		After = "Road",
		Player = { "And in the forest? What did you see?", "What's out there, between the trees?" },
		Replies = {
			"People from that Sect. They told me to listen more. I listened to my own feet, going the other way.",
			"Folk who smile too much and talk about seeing beyond. I slept sitting up, sword in hand.",
			"A man holding his right arm as if it weren't his. I didn't stop to ask.",
		},
	},
	{
		Id = "Fights",
		Label = "Why do you duel?",
		Player = { "Why cross blades with strangers?", "What do you get out of these duels?" },
		Replies = {
			"A lord used to tell me what I was worth. Now I find out one traveler at a time.",
			"They speak of a ronin with two swords. I want to be worth his time when I meet him.",
			"In a duel, nobody asks where you came from. Or who you buried.",
		},
	},
	{
		Id = "Advice",
		Label = "Any words of advice?",
		After = "Fights",
		Player = { "Any advice for someone on the road?", "What has the road taught you?" },
		Replies = {
			"Watch the shoulders, not the blade. Shoulders don't know how to lie.",
			"Rest before you're tired. The sword can wait. Your legs can't.",
			"If you hear your name called from the trees, you didn't.",
		},
	},
}

local Duel: Exchange = {
	Label = "Challenge to a duel",
	Player = { "Cross blades with me, ronin.", "I'd like to see that sword at work. Duel me." },
	Replies = {
		"Ha. I thought you'd never ask.",
		"Good. My arm was falling asleep.",
		"Until one of us goes down, and not a step further.",
	},
}

local Farewell: Exchange = {
	Label = "Farewell",
	Player = { "Safe travels.", "May the road be kind to you." },
	Replies = {
		"And to you. Don't look back, it slows you down.",
		"That would be a first. But thank you.",
		"*bows* Walk well, traveler.",
	},
}

-- Answers to a ronin who called out for a duel.
local Accept: Exchange = {
	Label = "Accept",
	Player = { "I accept.", "Very well. Show me what you've got." },
	Replies = {},
}
local Decline: Exchange = {
	Label = "Decline",
	Player = { "Not today.", "I have no quarrel with you." },
	Replies = {
		"Coward!",
		"All that steel and no spine.",
		"Keep walking, then.",
		"I thought you'd have the courage.",
	},
}

return {
	Topics = Topics,
	Duel = Duel,
	Farewell = Farewell,
	Accept = Accept,
	Decline = Decline,

	-- What it calls out to a traveler passing by.
	Challenges = {
		"Traveler, will you cross blades with me?",
		"Stop a moment, traveler. My sword has slept for days. Will you help me wake it?",
	},

	Greetings = {
		"Mm. Another pair of sandals on this road. Speak.",
		"You walk loudly. So you aren't after my purse. What is it?",
		"A traveler. I was starting to think I was the last one.",
	},
	GreetingsAgain = {
		"You again. What else?",
		"Still here? So am I, it seems.",
	},
	GreetingsAfterDuel = {
		"Our swords have said what they had to say. Now it's our turn.",
		"You. My ears are still ringing from the steel. What is it?",
	},
}
