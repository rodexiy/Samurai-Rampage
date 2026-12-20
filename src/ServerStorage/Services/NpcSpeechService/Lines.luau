-- Everything village NPCs say on their own, by situation. Cooldown is how long one NPC waits before
-- saying a line of the same category again; CrowdGap is how long the whole server waits between two
-- lines of the category, so a crowd that sees the same thing does not shout in chorus.
--
-- A line that only makes sense in some weather, season or time of day is written as
-- { Text = "...", When = { Weather = { "Snow" } } }. Weather is "Clear", "Rain" or "Snow"; Season is
-- "Spring", "Summer", "Autumn" or "Winter"; Time is "Morning", "Day", "Evening" or "Night".
export type Condition = {
	Weather: { string }?,
	Season: { string }?,
	Time: { string }?,
}

export type Entry = string | { Text: string, When: Condition }

export type Category = {
	Cooldown: number,
	CrowdGap: number,
	Radius: number,
	-- Said even if the NPC spoke a moment ago: pain, alarm, a drawn blade.
	Urgent: boolean?,
	Lines: { Entry },
}

local Lines: { [string]: Category } = {
	-- A villager that is hit.
	VillagerHurt = {
		Urgent = true,
		Cooldown = 5,
		CrowdGap = 0.5,
		Radius = 120,
		Lines = {
			"Ow! What did I do to you?!",
			"Stop! I have nothing worth stealing!",
			"Mercy! I'm just a farmer!",
			"Ah! Someone, help me!",
			"Please! I have children at home!",
			"Have you lost your mind?!",
			"Take my coins, just stop!",
			"Gods above, spare me!",
			"Why me?! Guards!",
			"I beg you, not my face!",
			"You'll answer to the magistrate for this!",
			"Ugh! Is this how a samurai behaves?!",
		},
	},

	-- A villager who saw the attack with its own eyes, shouting as it runs.
	VillagerWitness = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Lines = {
			"Help! Guards!",
			"Murder! Murder in the street!",
			"Guards! Someone is cutting people down!",
			"Run! There's a madman with a blade!",
			"I saw it! They attacked in broad daylight!",
			"Call the watch! Hurry!",
			"Get the children inside!",
			"Bandit! There's a bandit here!",
			"Somebody stop them!",
			"Blood! There's blood on the road!",
			"Ring the bell! Warn everyone!",
			"They're attacking the guards! Run!",
		},
	},

	-- A villager that only heard the news from someone else.
	VillagerRumor = {
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Lines = {
			"Trouble back there! Everyone run!",
			"Someone said there's a killer loose!",
			"Did you hear? There's fighting near the road!",
			"Close the shutters, there's danger!",
			"Run first, ask later!",
			"Fetch the guards, quick!",
			"What's happening? Never mind, just run!",
			"Not again... not in our village!",
			"Hide the rice, hide yourselves!",
			"Away from here! Go, go!",
		},
	},

	-- A villager that fled and finally feels safe.
	VillagerRelief = {
		Cooldown = 30,
		CrowdGap = 2,
		Radius = 60,
		Lines = {
			"Haah... I think I lost them.",
			"My heart is still pounding...",
			"Thank the kami, I'm alive.",
			"I'm too old to run like that.",
			"I'll light incense at the shrine tonight.",
			"Is it over? Please let it be over.",
			"I dropped my sandals somewhere back there...",
			"Next time I'm staying home.",
		},
	},

	-- A guard that is hit.
	GuardHurt = {
		Urgent = true,
		Cooldown = 5,
		CrowdGap = 0.5,
		Radius = 120,
		Lines = {
			"You dare strike an officer?!",
			"Resisting the watch? Big mistake.",
			"Lay down your weapon!",
			"You'll rot in a cell for that!",
			"Is that all you've got?",
			"Hmph. A scratch.",
			"Assaulting a guard... you're finished.",
			"In the name of the magistrate, stand down!",
		},
	},

	-- A guard whistling the alarm to the guards around it.
	GuardAlarm = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Lines = {
			"Over here!",
			"To me! There's a criminal here!",
			"Surround them!",
			"Don't let them escape!",
			"All guards, this way!",
			"Close the roads!",
			"Armed criminal! Draw your blades!",
			"Reinforcements! Now!",
		},
	},

	-- A guard that has the attacker in sight.
	GuardChase = {
		Cooldown = 8,
		CrowdGap = 1,
		Radius = 120,
		Lines = {
			"There you are!",
			"Stop right there!",
			"You won't get away!",
			"Halt, in the name of the law!",
			"I see you! Don't move!",
			"Surrender and you'll keep your head!",
			"Running only makes it worse!",
			"Got you now!",
		},
	},

	-- A guard that lost the trail and goes back to duty.
	GuardGiveUp = {
		Cooldown = 20,
		CrowdGap = 2,
		Radius = 80,
		Lines = {
			"Tch. They slipped away.",
			"Lost them... keep your eyes open.",
			"They won't show their face here again.",
			"Back to your posts. Stay alert.",
			"Next time, they won't be so lucky.",
			"I'll report this to the magistrate.",
		},
	},

	-- Greetings to a player passing close by, by time of day.
	VillagerMorning = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Good morning, traveler.",
			"Up early, are we?",
			"Ohayo. Off somewhere important?",
			{ Text = "Fine morning for walking.", When = { Weather = { "Clear" } } },
			{ Text = "Morning. Mind the puddles.", When = { Weather = { "Rain" } } },
			{ Text = "Ohayo. The rice won't plant itself.", When = { Season = { "Spring" } } },
			{ Text = "Brr... morning. Even the well froze over.", When = { Season = { "Winter" } } },
			{ Text = "Morning. Careful, the road is icy.", When = { Weather = { "Snow" } } },
			{ Text = "Morning. The maples are turning red.", When = { Season = { "Autumn" }, Weather = { "Clear" } } },
		},
	},
	VillagerDay = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Good day to you.",
			"Konnichiwa, traveler.",
			"Passing through {Village}?",
			"Try the dango at the teahouse.",
			"Watch out for pickpockets near the market.",
			"Those swords of yours look heavy.",
			{ Text = "Hot one today, isn't it?", When = { Season = { "Summer" }, Weather = { "Clear" } } },
			{ Text = "The cicadas never stop in this heat.", When = { Season = { "Summer" }, Weather = { "Clear" } } },
			{ Text = "Cherry blossoms are out. Lovely, aren't they?", When = { Season = { "Spring" }, Weather = { "Clear" } } },
			{ Text = "Caught in the rain? The teahouse has a roof.", When = { Weather = { "Rain" } } },
			{ Text = "Rain again. Good for the rice, at least.", When = { Weather = { "Rain" }, Season = { "Spring", "Summer" } } },
			{ Text = "Cold enough to freeze a kappa, eh?", When = { Weather = { "Snow" } } },
			{ Text = "Snow again... my firewood won't last.", When = { Weather = { "Snow" } } },
			{ Text = "Bundle up, traveler. Winter bites here.", When = { Season = { "Winter" } } },
			{ Text = "Harvest is nearly in. Busy days.", When = { Season = { "Autumn" } } },
			{ Text = "Nice breeze today.", When = { Weather = { "Clear" }, Season = { "Spring", "Autumn" } } },
		},
	},
	VillagerEvening = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Good evening.",
			"The sun's going down. Find an inn soon.",
			"Konbanwa. Long day?",
			"Time for a hot bath, I'd say.",
			"Evening. The lanterns will be lit soon.",
			{ Text = "Get inside before the snow gets worse.", When = { Weather = { "Snow" } } },
			{ Text = "Evening. You're soaked, friend.", When = { Weather = { "Rain" } } },
			{ Text = "Listen to the frogs in the paddies.", When = { Season = { "Spring", "Summer" }, Weather = { "Clear" } } },
		},
	},
	VillagerNight = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Out so late? Be careful.",
			"Bandits like the dark, you know.",
			"Can't sleep either?",
			"Keep to the lit streets, friend.",
			"They say foxes walk the roads at night...",
			{ Text = "A cold night. Don't freeze out here.", When = { Season = { "Winter" } } },
			{ Text = "Look at those stars tonight.", When = { Weather = { "Clear" } } },
		},
	},

	GuardGreeting = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Move along.",
			"Keep the peace, traveler.",
			"No trouble in {Village}, understood?",
			"I've got my eye on you.",
			"Blades stay sheathed in the village.",
			"Hm. Carry on.",
		},
	},
	-- Reactions to what a player does around them. NpcTemperService says these.
	VillagerRunning = {
		Cooldown = 25,
		CrowdGap = 2,
		Radius = 50,
		Lines = {
			"Whoa! Where's the fire?",
			"Slow down, you'll knock someone over!",
			"In a hurry, are we?",
			"Careful! I nearly dropped my basket!",
			"Running from someone, or to someone?",
			"Hey! Watch where you're going!",
			{ Text = "Running in the rain? You'll slip, fool.", When = { Weather = { "Rain" } } },
			{ Text = "Careful on that ice!", When = { Weather = { "Snow" } } },
			{ Text = "Running at this hour? Something wrong?", When = { Time = { "Night" } } },
		},
	},
	GuardRunning = {
		Cooldown = 25,
		CrowdGap = 2,
		Radius = 50,
		Lines = {
			"Hey! No running in the streets!",
			"Slow down. What's the hurry?",
			"Running like that makes you look guilty.",
			"Easy there. Where are you off to?",
			"Mind the villagers!",
		},
	},

	-- Being stared at: the first notice, then a warning.
	VillagerStare = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Um... can I help you?",
			"Is there something on my face?",
			"Why are you looking at me like that?",
			"Do I know you?",
			"You're making me nervous...",
		},
	},
	VillagerStareWarn = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Stop staring at me!",
			"Go bother someone else!",
			"Keep looking and I'll call the guards.",
			"What's your problem?!",
		},
	},
	GuardStare = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Something you need?",
			"What are you looking at?",
			"Got business with me?",
			"Hm? Speak up or move along.",
		},
	},
	GuardStareWarn = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Keep staring and see what happens.",
			"Last warning. Eyes elsewhere.",
			"You're testing my patience.",
			"Do you want trouble? Because you're close.",
		},
	},

	-- A villager that notices it is being followed, then loses its patience.
	VillagerFollowed = {
		Cooldown = 25,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Why are you following me?",
			"Are you following me? What do you want?",
			"I've seen you behind me since the market. Stop it.",
			"I have nothing for you. Leave me be.",
			"Stop walking behind me like a ghost!",
		},
	},
	VillagerReport = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 60,
		Lines = {
			"Guard! That one has been following me!",
			"Officer, that stranger won't leave me alone!",
			"Help! Someone's been stalking me all over the village!",
			"Guard, please! That person keeps watching me!",
		},
	},
	GuardConfront = {
		Cooldown = 15,
		CrowdGap = 1,
		Radius = 50,
		Lines = {
			"You there. Leave the villagers alone.",
			"I've heard you're bothering people. That stops now.",
			"Following honest folk around? Not in this village.",
			"Walk away, or I'll walk you out of {Village} myself.",
		},
	},

	-- The moment patience runs out and the NPC kicks.
	VillagerKick = {
		Cooldown = 15,
		CrowdGap = 1,
		Radius = 50,
		Lines = {
			"That's enough! Get away from me!",
			"I said leave me alone!",
			"Take that, creep!",
			"Back off!",
		},
	},
	GuardKick = {
		Cooldown = 15,
		CrowdGap = 1,
		Radius = 50,
		Lines = {
			"I warned you.",
			"That's it. Out of my sight!",
			"Maybe this will teach you some respect.",
			"You asked for it.",
		},
	},

	-- Drawing a sword right after being kicked.
	GuardChallenge = {
		Cooldown = 10,
		CrowdGap = 1,
		Radius = 80,
		Lines = {
			"So you want to fight? Then draw, fool!",
			"Steel against the watch? So be it!",
			"You'll regret drawing that blade.",
			"Finally showing your true colors.",
		},
	},
	VillagerScared = {
		Cooldown = 10,
		CrowdGap = 1,
		Radius = 80,
		Lines = {
			"A sword?! Help! He's going to kill me!",
			"No, no, I'm sorry! Please!",
			"Guards! He drew his sword!",
		},
	},

	-- Calming down after a quarrel that went nowhere.
	VillagerCalm = {
		Cooldown = 30,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"Hmph. Strange folk these days.",
			"Finally, some peace.",
			"Good riddance.",
		},
	},

	-- A guard breaking up a villager kicking a player (NpcJusticeService disputes). {V} is the villager; the
	-- villager's own lines use {N} for itself.
	GuardBreakUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hey! What's going on here? Break it up, you two!",
			"Enough! Both of you, stop right there!",
			"What's all this? {V}, step back!",
			"Stop! Nobody kicks anybody on my watch. Explain.",
		},
	},
	VillagerAccuseStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"This one's been staring at me for ages, like a hungry dog!",
			"He kept staring at me! I told him to stop!",
			"He wouldn't stop staring. What was I supposed to do?",
		},
	},
	VillagerAccuseFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"He's been following me all over the village! I asked him to stop!",
			"This stranger followed me from the market to my door!",
			"He was stalking me, officer! Every step I took, there he was!",
		},
	},
	VillagerAccuseInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"He insulted me! Called me a scarecrow, in front of everyone!",
			"He mocked my family, officer! I won't stand for it!",
			"He started it! He's got a filthy mouth, this one!",
		},
	},
	VillagerAccuseThreat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"He threatened me! Said he'd cut me down!",
			"He threatened to kill me, officer! I was scared!",
		},
	},
	GuardAsksPlayer = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"And you? What do you have to say?",
			"Well? Your side of it, stranger.",
			"Is that true? Speak.",
			"Talk. What happened here?",
		},
	},
	GuardSidesPlayer = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. {V}, you don't kick people for that. Go home and cool off.",
			"Is that so? {V}, keep your feet to yourself.",
			"Kicking a traveler over that? Shame on you, {V}. Walk away, both of you.",
		},
	},
	GuardDefied = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watch your mouth. I'm not asking twice.",
			"Mind my business? This village IS my business.",
			"Say that again. I dare you.",
		},
	},
	GuardSilence = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing to say? Then stay out of trouble. I'll be watching you.",
			"Silence. Figures. Move along, and don't let me see you again.",
		},
	},
	VillagerGrumble = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Tch... the guards always take the stranger's side.",
			"Hmph. Fine. But I'm watching you.",
			"Unbelievable...",
		},
	},

	-- The watch dealing with a player (NpcJusticeService). {V} is the one the player wronged.
	GuardDemandsAmends = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Save it. I saw what I saw. Apologize to {V}.",
			"Hmph. Even so, you'll apologize to {V}. Now.",
			"I don't believe a word. Say sorry to {V}.",
		},
	},
	GuardRedirectApology = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Don't apologize to me. Apologize to {V}.",
			"Don't tell me. Tell him.",
			"Good. Now say it to {V}'s face.",
		},
	},
	GuardDisputeSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing to say? Then apologize to {V}.",
			"Not a word, hm? Then you'll at least say sorry to {V}.",
		},
	},
	GuardChaseStart = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Lines = {
			"Hey! Get back here!",
			"Running? Stop right there!",
			"Don't you dare run from me!",
			"Stop! In the name of the magistrate!",
		},
	},
	GuardCatch = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Stay right there!",
			"Got you. Stay put!",
			"Where do you think you're going?!",
		},
	},
	GuardCaughtAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Now. What do you have to say for yourself?",
			"Running from the watch? Explain yourself.",
			"Well? I'm listening.",
		},
	},
	GuardCaughtSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing to say? Then come with me.",
			"Fine. Walk. You'll say it to {V} instead.",
		},
	},
	GuardQuestionedSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Silence is answer enough. Come with me.",
			"Not talking? Then you can talk to {V}. Move.",
		},
	},
	GuardGivesUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Lines = {
			"Run, then! Every guard in {Village} will know your face!",
			"Fine! But you can't run forever!",
			"Go on, run! We'll be waiting for you!",
		},
	},
	GuardEscortWait = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Keep up.",
			"This way. Don't make me chase you again.",
			"Stay close. I'm not done with you.",
		},
	},
	GuardAmendsPrompt = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Go on. Apologize to {V}.",
			"Here he is. Say it to his face.",
			"Well? {V} is waiting.",
		},
	},
	GuardAmendsDone = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good. Now keep out of trouble.",
			"That's settled, then. Don't make me come back.",
			"There. Was that so hard? Off with you.",
		},
	},
	GuardAmendsMumbled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Close enough. Off with you.",
			"Hmph. I've heard better. Go.",
		},
	},
	GuardAmendsSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing? Then get out of my sight.",
			"Not even that much? Shameful. Go.",
		},
	},
	GuardRefusedAmends = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then you'll learn some manners.",
			"Wrong answer.",
		},
	},
	GuardVictimGone = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...He's gone. Then you'll answer to me instead. Well?",
			"No one left to apologize to. So you answer to the watch. Well?",
		},
	},
	GuardStop = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You there! Hold it.",
			"Hey, you! A word.",
			"Stop right there, traveler.",
		},
	},
	GuardVictimSpots = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You! Don't move!",
			"Well, well. Look who it is.",
		},
	},
	GuardSoughtAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You fit the description of the one who beat {V} and mocked him on the ground. Was that you?",
			"{V} told us about someone who looks just like you. Care to explain?",
		},
	},
	GuardFledAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You're the one who ran from the watch. Explain yourself.",
			"I know your face. You ran from one of ours. Why?",
		},
	},
	GuardVictimAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Remember me? You'll answer for what you did.",
			"Not so brave now, are you? Well?",
		},
	},
	GuardFinalWarning = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Enough. You're not worth my time. But every guard in {Village} will hear about you.",
			"That's it. I'm done with you. Pray you never need the watch's help.",
		},
	},
	GuardCaughtSorryEscort = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good. Then come with me. You'll say it to {V}.",
			"Sorry, is it? Come on, then. {V} should hear it.",
		},
	},
	GuardCaughtSorryNoVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good. Don't run from the watch again.",
			"Hmph. Next time, stop when I tell you to.",
		},
	},
	GuardExplainBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...Fine. Next time, come to us instead of running.",
			"Hm. Maybe. Go, but don't make me chase you again.",
		},
	},
	GuardExplainRejected = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Save it. Come with me.",
			"Excuses. Walk.",
		},
	},
	GuardInsulted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watch your mouth!",
			"Say that again!",
			"You've got some nerve.",
		},
	},
	GuardLieBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. My mistake. Move along.",
			"...Alright. You can go.",
			"Sorry for the trouble, then.",
		},
	},
	GuardLieCaught = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Liar. Come with me.",
			"Don't lie to me. Walk.",
			"You're a bad liar. Move.",
		},
	},
	GuardLieCaughtWanted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Save your stories. I know that face!",
			"Liar! You're coming with me, one way or another!",
		},
	},
	GuardLieToVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Don't you lie to my face!",
			"I was THERE, you fool!",
		},
	},
	GuardExcuseBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"If that's true... go. But I'll be watching you.",
			"Hmph. Could be. Stay out of trouble.",
		},
	},
	GuardExcuseRejected = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then you can tell him yourself. Come.",
			"Tell it to {V}. Walk.",
		},
	},
	GuardConfessEscort = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"At least you're honest. Come with me; you'll apologize to {V}.",
			"Honest, at least. Then come and say it to {V}.",
		},
	},
	GuardConfessToVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then say it. Properly.",
			"Go on, then. I'm listening.",
		},
	},
	GuardConfessNoVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"There's no one left to apologize to. Pay your respects at the temple, and stay out of trouble.",
			"Regret won't fix it. But it's a start. Go, and don't come back the same.",
		},
	},
	GuardConfessFled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Honest, at least. Don't run from the watch again.",
			"Hmph. Fine. Next time, stop when you're told.",
		},
	},
	GuardDefyWanted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then you'll answer to my blade!",
			"So be it. Draw!",
		},
	},
	GuardAcknowledges = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I'll keep an eye out.",
			"Leave it to me.",
			"Understood. If I see him, he'll answer for it.",
		},
	},
	GuardGrudgeRise = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Ugh... I'll remember your face...",
			"This isn't over...",
		},
	},
	VillagerGrudgeRise = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Oh, my back... the guards will hear about this.",
			"Ugh... you'll see...",
		},
	},
	GuardReportsHumiliation = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Keep your eyes open. {Who} beat me and mocked me in the street. Last seen {Direction} of here.",
			"Watch for {Who}. Knocked me down and laughed at me. Went {Direction}.",
		},
	},
	VillagerReportsHumiliation = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Officer! {Who} knocked me down and laughed at me! He went {Direction}!",
			"Please, help! {Who} beat me and mocked me! Last I saw, {Direction} of here.",
		},
	},

	-- A villager ran to a guard about the player; the guard asks them (NpcJusticeService). {V} is the villager.
	GuardReportStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you've been staring him down. What's that about?",
			"Leering at the villagers? {V} told me. Well?",
		},
	},
	GuardReportFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you've been following him around. Explain yourself.",
			"Shadowing the villagers? {V} is scared stiff. Well?",
		},
	},
	GuardReportInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you've been insulting him. Is that true?",
			"Mouthing off at the villagers? {V} told me everything. Well?",
		},
	},
	GuardReportThreat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you threatened him. Is that true?",
			"Threatening the villagers? On my watch? Speak.",
		},
	},
	GuardDismissesReport = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. {V} does exaggerate. Off with you.",
			"Fine. I'll tell {V} to calm down. Move along.",
			"Sounds like a misunderstanding. Keep your distance from {V} anyway.",
		},
	},

	-- Guards around a guard's fight with a player (NpcDuelService).
	GuardOfferHelp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Need a hand?",
			"Want me to take him?",
			"Hold on, I'm coming!",
		},
	},
	GuardAcceptHelp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Yes! Take him!",
			"Help me with this one!",
		},
	},
	GuardRefuseHelp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Stay back! This one's mine.",
			"Don't interfere. I'll handle him myself.",
			"Back off! This is between him and me.",
		},
	},
	GuardWatchFight = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"As you wish.",
			"Fine. I'll be right here.",
			"Your fight, then.",
		},
	},
	GuardItsOver = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"That's enough! It's over!",
			"He's down! It's over!",
			"Enough! The fight is done!",
		},
	},
	GuardProtect = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"Back off! He's down!",
			"Touch him and you'll answer to me!",
			"Not one step closer!",
		},
	},
	GuardEnough = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Enough. It's over. Walk away.",
			"That's enough! Have some honor.",
			"You won. Don't make it worse.",
		},
	},
	GuardDuelWon = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Stay down. Let that be a lesson.",
			"Hmph. Remember this next time.",
			"It's over. Don't make me do that again.",
		},
	},
	GuardConcede = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...You fight well. Now get out of my sight.",
			"Ugh... you win. This time.",
			"Hmph. A fair fight. We're done here.",
		},
	},

	-- A villager telling a guard about the player (NpcTemperService), by what the player did.
	VillagerReportStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Guard! That stranger keeps staring at me!",
			"Officer, that one won't stop watching me!",
		},
	},
	VillagerReportFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Guard! That one has been following me!",
			"Help! Someone's been stalking me all over the village!",
		},
	},
	VillagerReportInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Officer! That stranger has been insulting me!",
			"Guard, that one won't stop mouthing off at me!",
		},
	},
	VillagerReportThreaten = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Guard! That stranger threatened me!",
			"Officer, help! That one said they'd cut me down!",
			"Guard, please! I was threatened, right over there!",
		},
	},
	VillagerCallsGuardStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Officer, you see that? Staring at me like that!",
		},
	},
	VillagerCallsGuardFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Officer! This one keeps following me!",
		},
	},
	VillagerCallsGuardInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Officer, did you hear what he said to me?!",
			"You heard that, didn't you, officer?",
		},
	},
	VillagerCallsGuardThreaten = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Officer! You heard that! He threatened me!",
			"Officer, he wants to cut me down! Do something!",
		},
	},
	VillagerFlees = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Somebody help!",
			"Stay away from me!",
			"Help! Help!",
		},
	},

	-- A guard who stood by and saw the player provoke a villager (NpcJusticeService).
	GuardHeardStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Alright, that's enough staring.",
			"I saw that. Stop right there.",
		},
	},
	GuardHeardFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I've been watching you trail him. Stop.",
			"Enough of that. Stay where you are.",
		},
	},
	GuardHeardInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I heard that. Stay right there.",
			"Mind your tongue! I'm right here.",
		},
	},
	GuardHeardThreat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Threats? Right in front of me? Don't move.",
			"I heard every word. Stay right there!",
		},
	},
	GuardHeardAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Care to explain yourself?",
			"Well? What was that about?",
			"Go on. Tell me why I shouldn't haul you in.",
		},
	},

	-- Bystanders who hear the player insult or threaten someone (NpcTemperService). {V} is that someone.
	VillagerOverhearsInsult = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"How rude...",
			"Did you hear how he spoke to {V}?",
			"Some people have no manners.",
			"Tch. Leave {V} alone.",
		},
	},
	VillagerOverhearsThreaten = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Did he just threaten {V}?!",
			"Someone call the guards!",
			"Gods, he's dangerous...",
		},
	},
	VillagerOverhearsInsultGuard = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Is he mad? Mocking the watch...",
			"He'll end up in a cell talking like that.",
			"Insulting a guard? Bold.",
		},
	},
	VillagerOverhearsThreatenGuard = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"He threatened a guard! He's out of his mind!",
			"Oh no, this is going to get ugly...",
		},
	},
	GuardOverhearsInsult = {
		Cooldown = 12,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"Hey! Leave the villagers be.",
			"Watch your mouth, stranger.",
			"That's enough. Move along.",
		},
	},
	GuardOverhearsInsultGuard = {
		Cooldown = 12,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"Talk to him like that again and you deal with me too.",
			"Careful. He's not alone.",
		},
	},
	GuardOverhearsThreatenGuard = {
		Cooldown = 12,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"Threatening the watch? I'm right here, fool.",
			"Lay a finger on him and you'll regret it.",
		},
	},

	-- Escorts that run off, and word of them passed guard to guard (NpcJusticeService).
	GuardEscortFled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"Hey! Where do you think you're going?!",
			"Oh no you don't! Get back here!",
			"Running? Big mistake!",
		},
	},
	GuardRelaysFled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{Who} ran off on me, headed {Direction}. Stop them if you see them.",
			"Keep your eyes open. {Who} slipped away from me, went {Direction}.",
			"{Who} owes an apology and ran for it. Last seen {Direction}.",
		},
	},
	GuardRelaysWord = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Word from the others: {Who} ran from the watch, headed {Direction}. Keep an eye out.",
			"Heads up. {Who} is dodging the watch. Went {Direction}, last anyone saw.",
			"Pass it on: {Who} ran from one of ours. Stop them on sight.",
		},
	},

	-- The guard wanting a proper apology, with the one owed it listening (NpcJusticeService).
	GuardRedoStern = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"No. Say it properly. Like you mean it.",
			"That wasn't an apology. Again.",
			"Look {V} in the eye and say it right.",
		},
	},
	GuardRedoMock = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Is that what passes for an apology where you're from? Again.",
			"Ha. My grandmother apologizes better. Try again.",
			"Mumbling won't cut it. Once more, with feeling.",
		},
	},
	GuardRedoLastChance = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Last chance. Say it properly.",
			"I'm losing my patience. Properly, now.",
			"Don't test me. Apologize. Properly.",
		},
	},
	GuardRedoDone = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"There. Was that so hard? Now move along.",
			"Good. We're done here. Behave yourself.",
			"That's settled, then. Off with you.",
		},
	},
	GuardLosesPatience = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"That's it. You think this is a game?",
			"Enough! You'll learn some respect.",
			"I warned you.",
		},
	},
	GuardWarnsMouth = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watch your mouth. One more word and you'll be eating dirt.",
			"Careful. I'm the one being patient here.",
			"Say that again. Go on. I dare you.",
		},
	},
	GuardInsultedVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Insulting him right in front of me? You've got some nerve.",
			"That's it. I've heard enough out of you.",
			"You came to apologize, not to make it worse!",
		},
	},
	VictimSeesKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Ha! Serves you right.",
			"Hmph. You had that coming.",
			"That'll teach you.",
		},
	},

	-- The player turning to the other one of a case (NpcJusticeService).
	GuardAsideApology = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Well. That's more like it. We're done here.",
			"Hm. Said it to his face. Good. Off with you.",
			"That settles it, then. Behave yourself.",
		},
	},
	GuardInsistsAmends = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Yes. It is. Apologize.",
			"Don't look at me. Look at him, and say it.",
			"We're not forgetting anything. Go on.",
		},
	},

	-- Two NPCs chatting when the player walks up on them (NpcSocialService). {N} is the one singled out.
	InterruptWelcome = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Oh, {P}! Come, join us.",
			"{P}! Good timing, we were just talking.",
			"Ah, {P}. Pull up a spot.",
		},
	},
	InterruptWelcomePartner = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good to see you.",
			"Hello again!",
			"Ha, the more the merrier.",
		},
	},
	InterruptPolite = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm? Yes? Can I help you?",
			"Oh. Did you need something?",
			"Pardon? Were you looking for me?",
		},
	},
	InterruptPartnerLeaves = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I'll leave you to it.",
			"We'll talk later, {N}.",
			"I should get going anyway.",
		},
	},
	InterruptCurious = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm? Can I help you, stranger?",
			"Oh? And who might you be?",
			"Yes? Something on your mind?",
		},
	},
	InterruptCuriousPartner = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Who's this, {N}?",
			"A friend of yours?",
			"Don't mind me. I'm just curious.",
		},
	},
	InterruptAnnoyed = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Excuse me, we were talking here.",
			"Do you mind? We were in the middle of something.",
			"Ever heard of waiting your turn?",
		},
	},
	InterruptAnnoyedPartner = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Rude.",
			"Some people have no manners.",
			"Tch. Go on, then. Say what you want.",
		},
	},
	InterruptHushed = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...Speak of the devil.",
			"Shh. That's the one.",
			"...We were just talking about you.",
		},
	},
	InterruptPartnerNervous = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I-I should go. Good luck, {N}.",
			"I'm not getting mixed up in this.",
			"Don't look at me. I'm leaving.",
		},
	},
	InterruptCold = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"What do you want?",
			"Oh. It's you.",
			"We were having a nice talk. Until now.",
		},
	},
	InterruptGuard = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Something to report, citizen?",
			"Hm? Need the watch?",
			"Make it quick. We're on duty.",
		},
	},
	InterruptGuardPartner = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I'll keep an eye on this one.",
			"Go on. We're listening.",
			"Hm. Let's hear it.",
		},
	},

	GuardRelaysDefiance = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{Who} mouthed off at me and refused to make amends. Stop them if you see them.",
			"Watch for {Who}. Owes an apology and won't give it.",
			"If {Who} comes by, stop them. We're not done with that one.",
		},
	},

	-- A guard who once chased the player and sees them again (NpcJusticeService).
	GuardRecognizesFled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"You again! Thought you'd lost me?",
			"There you are! Get back here!",
			"I remember that face! Stop!",
		},
	},
	GuardVaguelyRecognizes = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hold on... I think I know you from somewhere.",
			"Wait. Have we met? You look familiar.",
			"Hm. That face... Where have I seen you before?",
		},
	},
	GuardRecogBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. Must be mistaken. Move along.",
			"...Maybe not. My mistake.",
			"Could've sworn... Never mind. Go on.",
		},
	},
	GuardRecogRemembers = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"No... it IS you. You ran from me! Why?",
			"Don't play dumb. I chased you through the streets. Explain.",
			"Oh, I remember now. You've got some explaining to do.",
		},
	},
	GuardRecogAdmit = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"At least you're honest. You still owe {V} an apology. Come.",
			"Good. Now come with me and make it right with {V}.",
		},
	},
	GuardRecogAdmitNoVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hmph. At least you own it. Don't run from the watch again.",
			"Honest, at least. Next time, stand your ground.",
		},
	},

	-- Villagers reacting to the player by their nature (NpcTemperService).
	VillagerBraveKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Threaten me, will you? Take that!",
			"Here's what I think of your threats!",
			"You picked the wrong one!",
		},
	},
	VillagerUnfreezes = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...They're gone. I have to tell someone.",
			"Th-the guards. I need the guards...",
			"Gods... I need to find a guard.",
		},
	},
	VillagerSpreadsWord = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"Everyone! That stranger just threatened me!",
			"Did you all see that? Remember that face!",
			"Mark my words, everyone will know what you did!",
		},
	},
	VillagerAppeases = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Please, no trouble. I'm going, I'm going...",
			"Sorry, sorry! I'll stay out of your way!",
			"Forget I said anything. Good day!",
		},
	},
	VillagerDefends = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Hey! Leave him alone!",
			"Pick on someone your own size!",
			"That's enough out of you, stranger!",
		},
	},
	VillagerOverhearsScared = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"I don't want any part of this...",
			"Gods, let's get away from here.",
			"Don't look at him, just keep walking...",
		},
	},

	-- A player drawing a blade in the village (NpcTemperService, NpcJusticeService).
	VillagerSeesSword = {
		Cooldown = 6,
		CrowdGap = 1,
		Radius = 70,
		Urgent = true,
		Lines = {
			"He's drawn a sword! Guards!",
			"A blade! Someone get the watch!",
			"Gods, he's armed! Run!",
		},
	},
	VillagerReportSword = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"Guard! Someone's waving a sword around back there!",
			"Officer, a stranger drew his blade, over there!",
			"Please, hurry! There's a man with a sword!",
		},
	},
	GuardSwordAlert = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"A blade? Where?!",
			"Out of the way! Where is he?",
			"Stay back, I'll handle this.",
		},
	},
	GuardLowerWeapon = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"Lower your weapon. Now.",
			"Sheathe that blade, or I'll make you.",
			"Put the sword away. I won't ask twice.",
		},
	},
	GuardWeaponLowered = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"Good. Keep it sheathed in this village.",
			"Wise choice. Don't let me see it again.",
			"That's better. Move along.",
		},
	},
	GuardSwordSheathed = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"Someone said you were waving a blade around. Keep it sheathed.",
			"Heard you drew a sword. Not in this village, understand?",
		},
	},
	GuardDrawsOnYou = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"So be it. Draw, then!",
			"You've made your choice. Defend yourself!",
			"Then we settle this with steel!",
		},
	},

	-- NPCs facing a player's ego (NpcIntimidationService), and a guard taking up a dare.
	VillagerEgoCower = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"W-what are you?! Stay away!",
			"Gods preserve me... RUN!",
			"D-don't kill me! Please!",
		},
	},
	VillagerEgoFreeze = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"...",
			"I-I c-can't... move...",
			"Ah... ah...",
		},
	},
	VillagerEgoBow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"F-forgive me! I meant no offense!",
			"Please, I beg your pardon! I'll go!",
			"M-my apologies, honored one!",
		},
	},
	VillagerEgoGossip = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"W-what kind of monster are you?!",
			"N-nobody will believe this...",
			"Gods... I have to get away!",
		},
	},
	VillagerEgoStoic = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"...I see. I'll take my leave.",
			"...That settles it. Good day.",
			"Hm. Point taken.",
		},
	},
	VillagerEgoProud = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Y-you win. This time.",
			"F-fine! Have it your way!",
			"I... I'll let it go. For now.",
		},
	},
	VillagerEgoBrave = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"I-I'm not scared of you! ...I'm leaving anyway.",
			"D-don't think this means you won!",
			"My legs are shaking, not me!",
		},
	},
	VillagerEgoAwe = {
		Cooldown = 15,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"What... what is that feeling?",
			"Gods, the air's gone heavy...",
			"Don't look at him. Don't look at him.",
		},
	},
	GuardEgoTerrified = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"I-I didn't see anything! Forget it, all of it!",
			"Stay back! I-it's nothing, you're free to go!",
			"Gods... no, no, I'm not paid enough for this!",
		},
	},
	GuardEgoShaken = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"...Fine. Go. And keep that to yourself.",
			"I... we'll call it a warning. Move along.",
			"That's... enough. Just go, and stay out of trouble.",
		},
	},
	GuardEgoImpressed = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Huh. Impressive. Now, where were we?",
			"Quite the presence. Doesn't change a thing, though.",
			"Not bad. Still the law here.",
		},
	},
	GuardEgoUnmoved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Is that meant to frighten me?",
			"I've stood before worse. Calm yourself.",
			"Put that away. It won't work here.",
		},
	},
	GuardEgoMock = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Ha! Is that all? I've seen children glare harder.",
			"You call that killing intent? Pathetic.",
			"Puffing yourself up won't save you.",
		},
	},
	GuardEgoChallenge = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"You want a fight? Then draw.",
			"Big talk for a small spirit. Draw your blade.",
			"Come on, then. Steel, not stares.",
		},
	},
	GuardDareAccepted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"So you do have a spine. Come on!",
			"Finally. Let's see what you've got!",
			"You asked for it. En garde!",
		},
	},

	-- NPCs stopping to watch a fight that is no crime (NpcSpectatorService).
	VillagerWatchesFight = {
		Cooldown = 20,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"A fight! Look, over there!",
			"Stand back, stand back! They're going at it!",
			"My coin's on the tall one.",
			"Gods, someone's going to get hurt...",
		},
	},
	GuardWatchesFight = {
		Cooldown = 20,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Their quarrel, not mine. Keep it clean, you two.",
			"Settle it, then. Nobody else gets hurt.",
			"Hm. Let them get it out of their system.",
		},
	},

	-- A player kicking a village NPC: a scuffle the watch settles, not a crime (NpcTemperService).
	VillagerKicked = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Ow! What was that for?!",
			"Hey! You kicked me!",
			"Ugh! Are you mad?!",
		},
	},
	VillagerKickBack = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Kick me, will you? Here's one back!",
			"Two can play at that!",
			"How do you like it?!",
		},
	},
	GuardKicked = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"You just kicked an officer of the watch.",
			"That was a mistake.",
			"Did you just... kick me?",
		},
	},
	GuardKickBack = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Here's your answer!",
			"Keep your feet to yourself!",
			"Back off!",
		},
	},
	VillagerWitnessKick = {
		Cooldown = 10,
		CrowdGap = 2,
		Radius = 50,
		Lines = {
			"Hey! Why'd you kick {V}?!",
			"What's wrong with you?!",
			"Leave {V} alone, you brute!",
			"Did you see that? He just kicked {V}!",
		},
	},
	VillagerAccuseKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"He kicked me! Out of nowhere!",
			"This one kicked me, officer. For nothing!",
			"He kicked me like a stray dog!",
		},
	},
	VillagerCallsGuardKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Guard! He just kicked me!",
			"Officer! You saw that, he kicked me!",
		},
	},
	VillagerReportKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Officer! A stranger kicked me, back there!",
			"Guard, someone just kicked me for no reason!",
			"Please, sir, a man kicked me! He's over there!",
		},
	},
	GuardReportKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Word is you kicked one of the villagers. Explain yourself.",
			"Someone says you kicked them. Well?",
			"Kicking folk in the street now? What's your story?",
		},
	},
	GuardHeardKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"I saw that! Stay right there.",
			"Hold it! You just kicked that villager.",
			"Right in front of me? Kicking people? Don't move.",
		},
	},

	GuardKickApologizeNow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You kicked {V}. Apologize. Now.",
			"No excuses. Say you're sorry to {V}, right now.",
			"I saw it with my own eyes. Apologize to {V}.",
		},
	},
	GuardKickFollowMe = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You kicked {V}. Follow me, you're going to apologize.",
			"{V} told me what you did. Come with me and make it right.",
			"Kicking people, are we? Follow me. You owe {V} an apology.",
		},
	},

	-- An NPC ending small talk that has gone on long enough.
	VillagerWrapUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Well, I should get back to work.",
			"Look at the time. I have things to do.",
			"Anyway. Take care of yourself.",
		},
	},
	GuardWrapUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"That's enough chatter. I'm on duty.",
			"Move along now. I have a village to watch.",
		},
	},

	-- Greetings to a player the NPC knows (NpcMemoryService). {P} is the player's name.
	VillagerGreetFriend = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"{P}! Good to see you again.",
			"Ah, {P}! How have you been?",
			"Morning, {P}!",
			{ Text = "Morning, {P}! Sleep well?", When = { Time = { "Morning" } } },
			{ Text = "Evening, {P}. Heading home?", When = { Time = { "Evening" } } },
			"Hey, {P}! Come by the teahouse later?",
			"{P}! Stay out of trouble, eh?",
		},
	},
	VillagerGreetKnown = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"Oh, {P}. Hello.",
			"{P}. Good day.",
			"Ah, it's you, {P}.",
		},
	},
	VillagerGreetCold = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"Hmph.",
			"You again.",
			"...",
			"Keep walking.",
			"Don't bother me today.",
		},
	},
	GuardGreetFriend = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"{P}. Keeping out of trouble?",
			"Ah, {P}. Quiet day, thankfully.",
			"{P}! Good to see a familiar face.",
		},
	},
	GuardGreetCold = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"I've got my eye on you.",
			"Behave.",
			"Move along.",
		},
	},
}

return Lines
