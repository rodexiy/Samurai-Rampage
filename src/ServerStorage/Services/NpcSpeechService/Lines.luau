-- Everything village NPCs say on their own, by situation. Cooldown is how long one NPC waits before
-- saying a line of the same category again; CrowdGap is how long the whole server waits between two
-- lines of the category, so a crowd that sees the same thing does not shout in chorus.
--
-- A line that only makes sense in some weather, season or time of day is written as
-- { Text = "...", When = { Weather = { "Snow" } } }. Weather is "Clear", "Rain" or "Snow"; Season is
-- "Spring", "Summer", "Autumn" or "Winter"; Time is "Morning", "Day", "Evening" or "Night".
-- A greeting is written {GoodDay}: it becomes good morning, good day or good evening by the clock.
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
	-- How the speech bubble shows the line (BubbleConfig.Tones). Left out, it is guessed from the
	-- category's name (NpcSpeechService GetTone).
	Tone: string?,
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
			"Aagh! What have I done to you, sir?!",
			"Stop! I have nothing worth taking!",
			"Mercy! I'm only a farmer!",
			"Ah! Someone, help me!",
			"Please! I have little ones at home!",
			"Have you lost your mind?!",
			"Take my coins, only stop!",
			"Kami above, spare me!",
			"Why me?! Watchmen!",
			"Not my face, I beg you!",
			"The magistrate will hear of this!",
			"Is this how a samurai behaves?!",
			"Mercy, my lord! Mercy!",
			"My arm! Ah, my arm!",
		},
	},

	-- A villager who saw the attack with its own eyes, shouting as it runs.
	VillagerWitness = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Lines = {
			"Help! Watchmen!",
			"Murder! Murder in the street!",
			"Guards! Someone is cutting people down!",
			"Run! A madman with a blade!",
			"I saw it! In broad daylight!",
			"Call the Doshin! Hurry!",
			"Get the children inside!",
			"A ronin! A ronin gone mad!",
			"Somebody stop that swordsman!",
			"Blood! There's blood on the road!",
			"Ring the bell! Warn everyone!",
			"The watchmen are falling! Run!",
			"Fetch the headman! Fetch anyone!",
		},
	},

	-- A villager that only heard the news from someone else.
	VillagerRumor = {
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Lines = {
			"Trouble back there! Everyone run!",
			"They say a killer is loose on the road!",
			"Did you hear? Blades drawn near the road!",
			"Close the shutters! There's danger!",
			"Run first, ask later!",
			"Fetch the Doshin, quick!",
			"What's happening? Never mind, just run!",
			"Not again... not in our village!",
			"Hide the rice, hide yourselves!",
			"Away from here! Go, go!",
			"A ronin, they say! Bar the doors!",
			"The fishmonger says someone was cut down!",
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
			"I lost a sandal somewhere back there...",
			"Next time I'm staying home.",
			"Namu Amida Butsu... Namu Amida Butsu...",
			"Fall seven times, rise eight. Still breathing, at least.",
		},
	},

	-- A guard that is hit.
	GuardHurt = {
		Urgent = true,
		Cooldown = 5,
		CrowdGap = 0.5,
		Radius = 120,
		Lines = {
			"You dare strike the Doshin?!",
			"Resisting the Doshin? You'll regret it.",
			"Lay down your weapon!",
			"You'll rot in the magistrate's lockup for that!",
			"Is that all you have?",
			"Hmph. A scratch.",
			"Striking a watchman... you're finished.",
			"In the magistrate's name, stand down!",
			"Ngh! Men, to me!",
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
			"To me! A criminal!",
			"Surround them!",
			"Don't let them escape!",
			"All watchmen, this way!",
			"Close the roads!",
			"Armed criminal! Draw your blades!",
			"Reinforcements! Now!",
			"Sound the clappers! Rouse the Doshin!",
			"Bring the catching poles!",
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
			"Halt, in the magistrate's name!",
			"I see you! Don't move!",
			"Surrender and you'll keep your head!",
			"Running only makes it worse!",
			"Got you now!",
			"Come quietly and this ends here!",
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
			"Gone like a fox into the rice. Hmph.",
		},
	},

	-- Greetings to a player passing close by, by time of day.
	VillagerMorning = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Good morning, sir.",
			"Up early, honored sir?",
			"Good morning. Off somewhere important?",
			"Morning, sir. The roosters beat us both today.",
			"Ah, good morning. The rice waits for no one.",
			"Morning, master samurai. A humble farmer greets you.",
			{ Text = "A fine morning for the road, sir.", When = { Weather = { "Clear" } } },
			{ Text = "Morning, sir. Mind the puddles.", When = { Weather = { "Rain" } } },
			{ Text = "Morning, sir. Planting season. My back aches already.", When = { Season = { "Spring" } } },
			{ Text = "Morning, sir. Best work the paddies before the heat.", When = { Season = { "Summer" } } },
			{ Text = "Brr... morning. Even the well froze over.", When = { Season = { "Winter" } } },
			{ Text = "Morning, sir. Careful, the road is icy.", When = { Weather = { "Snow" } } },
			{ Text = "Morning. The maples on the hill are turning red.", When = { Season = { "Autumn" }, Weather = { "Clear" } } },
			{ Text = "Morning, sir. The rice tax is due soon. Pray the harvest is kind.", When = { Season = { "Autumn" } } },
		},
	},
	VillagerDay = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"{GoodDay} to you, sir.",
			"Welcome to {Village}, honored sir.",
			"Passing through {Village}, sir?",
			"Try the dango at the teahouse, sir.",
			"Mind your purse near the market, sir.",
			"Those two swords... you are a samurai, then?",
			"{GoodDay}, master samurai.",
			"The headman's house is up the road, if you seek him.",
			{ Text = "Hot one today, isn't it, sir?", When = { Season = { "Summer" }, Weather = { "Clear" } } },
			{ Text = "The cicadas never stop in this heat.", When = { Season = { "Summer" }, Weather = { "Clear" } } },
			{ Text = "The Bon festival is near. The ancestors come home soon.", When = { Season = { "Summer" } } },
			{ Text = "The cherry blossoms are out. Lovely, aren't they?", When = { Season = { "Spring" }, Weather = { "Clear" } } },
			{ Text = "Caught in the rain, sir? The teahouse has a roof.", When = { Weather = { "Rain" } } },
			{ Text = "Rain again. Good for the rice, at least.", When = { Weather = { "Rain" }, Season = { "Spring", "Summer" } } },
			{ Text = "Wind and rain... pray it isn't the 210th-day storm.", When = { Weather = { "Rain" }, Season = { "Summer", "Autumn" } } },
			{ Text = "Cold enough to freeze a kappa, eh, sir?", When = { Weather = { "Snow" } } },
			{ Text = "Snow again... my firewood won't last.", When = { Weather = { "Snow" } } },
			{ Text = "Bundle up, sir. Winter bites hard here.", When = { Season = { "Winter" } } },
			{ Text = "Harvest is nearly in. Busy days, sir.", When = { Season = { "Autumn" } } },
			{ Text = "Half the harvest goes to the rice tax. The rest, we pray over.", When = { Season = { "Autumn" } } },
			{ Text = "A nice breeze today, sir.", When = { Weather = { "Clear" }, Season = { "Spring", "Autumn" } } },
		},
	},
	VillagerEvening = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Good evening, sir.",
			"The sun's going down. Find an inn soon, sir.",
			"Good evening. A long day on the road?",
			"Time for a hot bath, I'd say.",
			"Evening, sir. The lanterns will be lit soon.",
			"There's the temple bell. Another day done.",
			"Evening, sir. I'll be scolded if I'm late for supper.",
			{ Text = "Get inside before the snow gets worse, sir.", When = { Weather = { "Snow" } } },
			{ Text = "Evening, sir. You're soaked through.", When = { Weather = { "Rain" } } },
			{ Text = "Listen to the frogs in the paddies.", When = { Season = { "Spring", "Summer" }, Weather = { "Clear" } } },
			{ Text = "Fireflies by the river tonight, sir. Mind the kappa.", When = { Season = { "Summer" }, Weather = { "Clear" } } },
			{ Text = "Evening. Hear the crickets? Autumn, truly.", When = { Season = { "Autumn" } } },
		},
	},
	VillagerNight = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Out so late, sir? Be careful.",
			"Bandits like the dark, sir.",
			"Can't sleep either?",
			"Keep to the lit streets, sir.",
			"They say foxes walk the roads at night...",
			"Ronin drink at the crossroads at this hour. Take care, sir.",
			"A tanuki stole my lamp oil last night. Or so I told the family.",
			{ Text = "A cold night. Don't freeze out here, sir.", When = { Season = { "Winter" } } },
			{ Text = "Look at those stars tonight.", When = { Weather = { "Clear" } } },
			{ Text = "Rainy nights bring out ghosts, my grandmother said.", When = { Weather = { "Rain" } } },
			{ Text = "Hot nights... even the mosquitoes are tired.", When = { Season = { "Summer" } } },
		},
	},

	GuardGreeting = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"Move along, sir.",
			"Keep the peace in {Village}, swordsman.",
			"No trouble in {Village}, understood?",
			"I have my eye on you, swordsman.",
			"Blades stay sheathed in the village, sir.",
			"Hm. Carry on.",
			"{GoodDay}, sir. Mind the village rules.",
			{ Text = "Out after dark, sir? Keep to the main street.", When = { Time = { "Night" } } },
			{ Text = "Wet day for a patrol. Move along, sir.", When = { Weather = { "Rain" } } },
		},
	},
	-- Reactions to what a player does around them. NpcTemperService says these.
	VillagerRunning = {
		Cooldown = 25,
		CrowdGap = 2,
		Radius = 50,
		Lines = {
			"Whoa! Where's the fire, sir?",
			"Slow down, you'll knock someone over!",
			"In a hurry, sir?",
			"Careful! I nearly dropped my basket!",
			"Running from someone, or to someone?",
			"Oi! Watch where you're going!",
			"Mind the chickens, sir!",
			{ Text = "Running in the rain? You'll slip, sir.", When = { Weather = { "Rain" } } },
			{ Text = "Careful on that ice!", When = { Weather = { "Snow" } } },
			{ Text = "Running at this hour? Is something wrong?", When = { Time = { "Night" } } },
		},
	},
	GuardRunning = {
		Cooldown = 25,
		CrowdGap = 2,
		Radius = 50,
		Lines = {
			"Hold there! No running in the streets.",
			"Slow down, sir. What's the hurry?",
			"Running like that makes a man look guilty.",
			"Easy there, swordsman. Where are you off to?",
			"Mind the villagers!",
			"Sir, walk. You'll trample someone.",
		},
	},

	-- Being stared at: the first notice, then a warning.
	VillagerStare = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Um... can I help you, sir?",
			"Is there something on my face?",
			"Why do you look at me like that, sir?",
			"Have we met, sir?",
			"You're making me nervous...",
			"Did I give offense, sir? I'm only a humble farmer.",
			"Sir? Is something the matter?",
		},
	},
	VillagerStareWarn = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Please, sir, stop staring at me!",
			"Go stare at someone else, swordsman!",
			"Keep looking and I'll call the Doshin.",
			"What do you want from me?!",
			"I've done nothing! Stop staring!",
			"Is a mere farmer so interesting? Leave me be!",
		},
	},
	GuardStare = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Something you need, sir?",
			"Is there something you want, swordsman?",
			"You have business with the Doshin?",
			"Hm? Speak up or move along.",
			"Sir. You've been looking a while.",
			"Eyes front, swordsman. I'm on duty.",
		},
	},
	GuardStareWarn = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Keep staring and see what happens, swordsman.",
			"Last warning. Eyes elsewhere.",
			"You're testing my patience, sir.",
			"You want trouble? You're close to it.",
			"Sir, I must ask you to look elsewhere. Now.",
		},
	},

	-- A villager that notices it is being followed, then loses its patience.
	VillagerFollowed = {
		Cooldown = 25,
		CrowdGap = 1,
		Radius = 40,
		Lines = {
			"Why are you following me, sir?",
			"Are you following me? What do you want?",
			"You've been behind me since the market. Please stop.",
			"I have nothing for you, sir. Leave me be.",
			"Stop walking behind me like a ghost!",
			"Sir, have I wronged you? Why do you trail me?",
		},
	},
	VillagerReport = {
		Cooldown = 20,
		CrowdGap = 1,
		Radius = 60,
		Lines = {
			"Guard! That one has been following me!",
			"Watchman, that stranger won't leave me alone!",
			"Help! Someone's been trailing me all over the village!",
			"Guard, please! That swordsman keeps watching me!",
		},
	},
	GuardConfront = {
		Cooldown = 15,
		CrowdGap = 1,
		Radius = 50,
		Lines = {
			"You there. Leave the villagers alone.",
			"I hear you're bothering people, swordsman. That stops now.",
			"Following honest folk around? Not in this village.",
			"Walk away, or I'll walk you out of {Village} myself.",
			"Sir, the people here are uneasy. Leave them be.",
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
			"Take that, you pest!",
			"Back off!",
			"Away with you! Shoo!",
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
			"Steel against the Doshin? So be it!",
			"You'll regret drawing that blade.",
			"So that is your true face. Come, then!",
		},
	},
	VillagerScared = {
		Cooldown = 10,
		CrowdGap = 1,
		Radius = 80,
		Lines = {
			"A sword?! H-help! Don't kill me!",
			"No, no, I'm sorry! Please, my lord!",
			"Guards! He drew his sword!",
			"M-mercy! I take it back, all of it!",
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
			"The post that sticks out gets hammered down. Best I keep quiet.",
		},
	},

	-- A guard breaking up a villager kicking a player (NpcJusticeService disputes). {V} is the villager; the
	-- villager's own lines use {N} for itself.
	GuardBreakUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Oi! What's going on here? Break it up, you two!",
			"Enough! Both of you, stop right there!",
			"What's all this? {V}, step back!",
			"Stop! Nobody kicks anybody on my watch. Explain.",
			"{V}! Kicking a swordsman? Do you want to lose your head?",
		},
	},
	VillagerAccuseStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"This one's been staring at me for ages, like a hungry dog!",
			"Kept staring at me! I asked politely to stop!",
			"Wouldn't stop staring, watchman. What was I supposed to do?",
		},
	},
	VillagerAccuseFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Followed me all over the village! I asked them to stop!",
			"This stranger followed me from the market to my door!",
			"Every step I took, there they were, watchman!",
		},
	},
	VillagerAccuseInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Called me a scarecrow, in front of everyone!",
			"Mocked my family, watchman! I won't stand for it!",
			"This one started it! A filthy mouth under a fine kimono!",
		},
	},
	VillagerAccuseThreat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Threatened me! Said I'd be cut down where I stood!",
			"Threatened to kill me, watchman! I was so scared!",
			"Put a hand on the hilt and said I'd lose my head!",
		},
	},
	GuardAsksPlayer = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"And you, sir? What do you have to say?",
			"Well? Your side of it, swordsman.",
			"Is that true? Speak.",
			"Talk. What happened here?",
		},
	},
	GuardSidesPlayer = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. {V}, you don't kick people for that. Go home and cool your head.",
			"Is that so? {V}, keep your feet to yourself.",
			"Kicking a samurai over that? Shame on you, {V}. Count yourself lucky.",
			"{V}, bow and go home. Sir, I ask you to let this pass.",
		},
	},
	GuardDefied = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watch your mouth. I'm not asking twice.",
			"Mind my business? This village IS my business.",
			"Say that again, swordsman. I dare you.",
		},
	},
	GuardSilence = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing to say? Then stay out of trouble. I'll be watching you.",
			"Silence. Figures. Move along, and don't let me see you again.",
			"Not a word? Fine. Go, but the Doshin remembers faces.",
		},
	},
	VillagerGrumble = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Tch... the Doshin always takes the samurai's side.",
			"Hmph. Fine. But I'm watching you.",
			"Unbelievable...",
			"Two swords, and the law bows. Of course.",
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
			"I don't believe a word. Apologize to {V}.",
		},
	},
	GuardRedirectApology = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Don't apologize to me. Apologize to {V}.",
			"Not to me. Say it to {V}.",
			"Good. Now say it to {V}'s face.",
		},
	},
	GuardDisputeSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing to say? Then apologize to {V}.",
			"Not a word, hm? Then at least apologize to {V}.",
			"Silence won't do, swordsman. Apologize to {V}.",
		},
	},
	GuardChaseStart = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Lines = {
			"Oi! Get back here!",
			"Running? Stop right there!",
			"Don't you dare run from me!",
			"Stop! In the magistrate's name!",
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
			"Running from the Doshin? Explain yourself.",
			"Well? I'm listening, swordsman.",
		},
	},
	GuardCaughtSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing to say? Then come with me.",
			"Fine. Follow me. You'll say it to {V} instead.",
			"Silent, eh? Come quietly, then. {V} is waiting.",
		},
	},
	GuardQuestionedSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Silence is answer enough. Come with me.",
			"Not talking? Then talk to {V}. Follow me.",
			"Hmph. Come quietly. You owe {V} an apology.",
		},
	},
	GuardGivesUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Lines = {
			"Run, then! Every watchman in {Village} will know your face!",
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
			"Follow me, swordsman. Not far now.",
		},
	},
	GuardAmendsPrompt = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Go on. Apologize to {V}.",
			"Here is {V}. Apologize, face to face.",
			"Well? {V} is waiting.",
			"A proper bow and an apology to {V}. Go on.",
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
			"A crooked bow, but a bow. Go.",
		},
	},
	GuardAmendsSilent = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Nothing? Then get out of my sight.",
			"Not even that much? Shameful. Go.",
			"Not a word? Your teacher should be ashamed. Go.",
		},
	},
	GuardRefusedAmends = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then you'll learn some manners.",
			"Wrong answer.",
			"So be it. The hard way, then.",
		},
	},
	GuardVictimGone = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...They're gone. Then you'll answer to me instead. Well?",
			"No one left to apologize to. So you answer to the Doshin. Well?",
			"Gone, are they? Then the Doshin hears your answer. Speak.",
		},
	},
	GuardStop = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You there! Hold it.",
			"Oi, you! A word.",
			"Stop right there, traveler.",
			"Hold there, swordsman.",
			"Sir, a moment. I must ask you something.",
		},
	},
	GuardVictimSpots = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You! Don't move!",
			"Well, well. Look who it is.",
			"You! I remember you!",
		},
	},
	GuardSoughtAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You match the one who beat {V} and mocked them in the dirt. Was that you?",
			"{V} told us of someone who looks just like you. Care to explain?",
			"Sir, I must ask. Were you the one who shamed {V} in the street?",
		},
	},
	GuardFledAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You're the one who ran from the Doshin. Explain yourself.",
			"I know your face. You ran from one of ours. Why?",
			"Hold there. The Doshin has been looking for you. Why did you run?",
		},
	},
	GuardVictimAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Remember me? You'll answer for what you did.",
			"Not so brave now, are you? Well?",
			"We meet again, swordsman. Explain yourself.",
		},
	},
	GuardFinalWarning = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Enough. You're not worth my time. But every watchman in {Village} will hear of you.",
			"That's it. I'm done with you. Pray you never need the Doshin's help.",
			"Go. But the magistrate will hear your name, swordsman.",
		},
	},
	GuardCaughtSorryEscort = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good. Then come with me. You'll say it to {V}.",
			"Sorry, is it? Come, then. {V} should hear it.",
			"Words are cheap. Follow me and say it to {V}.",
		},
	},
	GuardCaughtSorryNoVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good. Don't run from the Doshin again.",
			"Hmph. Next time, stop when I tell you to.",
			"Very well. Run from us again and it won't end with words.",
		},
	},
	GuardExplainBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...Fine. Next time, come to us instead of running.",
			"Hm. Maybe. Go, but don't make me chase you again.",
			"Very well, I believe you. This time. Go.",
		},
	},
	GuardExplainRejected = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Save it. Come with me.",
			"Excuses. Follow me.",
			"A tanuki tells better tales. Come along.",
		},
	},
	GuardInsulted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watch your mouth!",
			"Say that again!",
			"You've got some nerve, swordsman.",
		},
	},
	GuardLieBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. My mistake. Move along.",
			"...Very well. You may go.",
			"Forgive the trouble, sir.",
		},
	},
	GuardLieCaught = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Liar. Come with me.",
			"Don't lie to me. Follow me.",
			"You're a poor liar, swordsman. Move.",
		},
	},
	GuardLieCaughtWanted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Save your stories. I know that face!",
			"Liar! You're coming with me, one way or another!",
			"Every watchman knows your face! Come quietly!",
		},
	},
	GuardLieToVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Don't you lie to my face!",
			"I was THERE, you fool!",
			"Lie to the one you wronged? Shameless!",
		},
	},
	GuardExcuseBelieved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"If that's true... go. But I'll be watching you.",
			"Hmph. Could be. Stay out of trouble.",
			"Even monkeys fall from trees. Go, and mind yourself.",
		},
	},
	GuardExcuseRejected = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then you can tell {V} yourself. Come.",
			"Tell it to {V}. Follow me.",
			"Save the story for {V}. Follow me.",
		},
	},
	GuardConfessEscort = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"At least you're honest. Come with me; you'll apologize to {V}.",
			"Honest, at least. Then come and say it to {V}.",
			"Good. Follow me, and apologize to {V} properly.",
		},
	},
	GuardConfessToVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then say it. Properly.",
			"Go on, then. I'm listening.",
			"Bow, and say it properly.",
		},
	},
	GuardConfessNoVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"There's no one left to apologize to. Pray at the temple, and stay out of trouble.",
			"Regret won't fix it. But it's a start. Go, and don't come back the same.",
			"Light incense for what you did, and walk straighter from now on.",
		},
	},
	GuardConfessFled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Honest, at least. Don't run from the Doshin again.",
			"Hmph. Fine. Next time, stop when you're told.",
			"Owning it is a start. Don't make me chase you again.",
		},
	},
	GuardDefyWanted = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then you'll answer to my blade!",
			"So be it. Draw!",
			"Then we do this the hard way!",
		},
	},
	GuardAcknowledges = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I'll keep an eye out.",
			"Leave it to me.",
			"Understood. If I see them, they'll answer for it.",
		},
	},
	GuardGrudgeRise = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Ugh... I'll remember your face...",
			"This isn't over...",
			"Ngh... the magistrate will hear of this...",
		},
	},
	VillagerGrudgeRise = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Oh, my back... the Doshin will hear about this.",
			"Ugh... you'll see...",
			"Samurai or not... this isn't right...",
		},
	},
	GuardReportsHumiliation = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Eyes open. {Who} beat me and mocked me in the street. Went {Direction}.",
			"Watch for {Who}. Knocked me down and laughed at me. Went {Direction}.",
			"{Who} shamed me before the whole street. Last seen {Direction} of here.",
		},
	},
	VillagerReportsHumiliation = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"Watchman! {Who} knocked me down and laughed at me! Went {Direction}!",
			"Please, help! {Who} beat me and mocked me! Last I saw, {Direction} of here.",
			"Guard! {Who} shamed me in the dirt! That way, {Direction}!",
		},
	},

	-- A villager ran to a guard about the player; the guard asks them (NpcJusticeService). {V} is the villager.
	GuardReportStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you've been staring them down. What's that about?",
			"Leering at the villagers? {V} told me. Well?",
			"Sir, {V} says your stare frightened them. Explain.",
		},
	},
	GuardReportFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you've been following them around. Explain yourself.",
			"Shadowing the villagers? {V} is scared stiff. Well?",
			"Sir, {V} says you trailed them through the village. Why?",
		},
	},
	GuardReportInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you've been insulting them. Is that true?",
			"Mouthing off at the villagers? {V} told me everything. Well?",
			"Hold there, swordsman. {V} says you shamed them. Speak.",
		},
	},
	GuardReportThreat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"{V} says you threatened them. Is that true?",
			"Threatening the villagers? On my watch? Speak.",
			"Sir, {V} says you spoke of cutting them down. Explain.",
		},
	},
	GuardDismissesReport = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm. {V} does exaggerate. Off with you.",
			"Fine. I'll tell {V} to calm down. Move along.",
			"A misunderstanding, it seems. Keep your distance from {V} anyway.",
		},
	},

	-- Guards around a guard's fight with a player (NpcDuelService).
	GuardOfferHelp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Need a hand?",
			"Shall I take this one?",
			"Hold on, I'm coming!",
		},
	},
	GuardAcceptHelp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Yes! Together!",
			"Help me with this one!",
			"Flank them! Now!",
		},
	},
	GuardRefuseHelp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Stay back! This one's mine.",
			"Don't interfere. I'll handle this myself.",
			"Back off! This is between us.",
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
			"Down! It's over!",
			"Enough! The fight is done!",
		},
	},
	GuardProtect = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"Back off! The man is down!",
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
			"Watchman, that one won't stop watching me!",
			"Guard, please! That swordsman stares like a hawk at a mouse!",
		},
	},
	VillagerReportFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Guard! That one has been following me!",
			"Help! Someone's been trailing me all over the village!",
			"Watchman, that swordsman follows me everywhere!",
		},
	},
	VillagerReportInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watchman! That stranger has been insulting me!",
			"Guard, that one won't stop mocking me!",
			"Watchman, I was shamed in front of the whole street!",
		},
	},
	VillagerReportThreaten = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Guard! That stranger threatened me!",
			"Watchman, help! That one said I'd be cut down!",
			"Guard, please! I was threatened, right over there!",
		},
	},
	VillagerCallsGuardStare = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watchman, you see that? Staring at me like that!",
			"Guard! Look how that one glares at me!",
			"Watchman, please. That stare frightens me.",
		},
	},
	VillagerCallsGuardFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watchman! This one keeps following me!",
			"Guard! Look, right behind me again!",
			"Watchman, please, this one won't stop trailing me!",
		},
	},
	VillagerCallsGuardInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watchman, did you hear what was said to me?!",
			"You heard that, didn't you, watchman?",
			"Guard! You heard that insult with your own ears!",
		},
	},
	VillagerCallsGuardThreaten = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watchman! You heard that! I was threatened!",
			"Guard, that one wants to cut me down! Do something!",
			"Watchman, the hand went to the hilt! You saw it!",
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
			"Kami save me!",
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
			"Hold there, swordsman. Leave them be.",
		},
	},
	GuardHeardFollow = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I've been watching you trail them. Stop.",
			"Enough of that. Stay where you are.",
			"Hold there. Why do you shadow that villager?",
		},
	},
	GuardHeardInsult = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"I heard that. Stay right there.",
			"Mind your tongue! I'm right here.",
			"Hold there, swordsman. Words can wound too.",
		},
	},
	GuardHeardThreat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Threats? Right in front of me? Don't move.",
			"I heard every word. Stay right there!",
			"Hand off the hilt, swordsman! Don't move!",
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
			"Did you hear how {V} was spoken to?",
			"Some people have no manners.",
			"Tch. Leave {V} alone.",
			"Poor {V}... best not to get involved.",
			"Shh. Don't stare, or we're next.",
		},
	},
	VillagerOverhearsThreaten = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Did that swordsman just threaten {V}?!",
			"Someone call the Doshin!",
			"Kami preserve us, that one's dangerous...",
			"Poor {V}... a samurai can cut a commoner down and walk away.",
			"Don't look. Don't look, or we're next.",
		},
	},
	VillagerOverhearsInsultGuard = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Mad? Mocking the Doshin like that...",
			"Talk like that ends in the magistrate's lockup.",
			"Insulting a watchman? Bold... or foolish.",
			"The post that sticks out gets hammered down.",
		},
	},
	VillagerOverhearsThreatenGuard = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Threatening a watchman! Out of their mind!",
			"Oh no, this is going to get ugly...",
			"Namu Amida Butsu... there's going to be blood.",
		},
	},
	GuardOverhearsInsult = {
		Cooldown = 12,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"Oi! Leave the villagers be.",
			"Watch your mouth, swordsman.",
			"That's enough. Move along.",
			"Sir, a samurai should have better words than those.",
		},
	},
	GuardOverhearsInsultGuard = {
		Cooldown = 12,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"Talk to him like that again and you deal with me too.",
			"Careful. He's not alone.",
			"Insult one of the Doshin, insult us all, swordsman.",
		},
	},
	GuardOverhearsThreatenGuard = {
		Cooldown = 12,
		CrowdGap = 3,
		Radius = 50,
		Lines = {
			"Threatening the Doshin? I'm right here, fool.",
			"Lay a finger on him and you'll regret it.",
			"Hand off that hilt, swordsman. There are two of us.",
		},
	},

	-- Escorts that run off, and word of them passed guard to guard (NpcJusticeService).
	GuardEscortFled = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"Oi! Where do you think you're going?!",
			"Oh no you don't! Get back here!",
			"Running? You'll regret that!",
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
			"Word from the others: {Who} ran from the Doshin, headed {Direction}. Keep an eye out.",
			"Mark this. {Who} is dodging the Doshin. Went {Direction}, last anyone saw.",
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
			"A proper bow, swordsman. Again.",
		},
	},
	GuardRedoMock = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Is that what passes for an apology where you're from? Again.",
			"Ha. My grandmother bows deeper than that. Try again.",
			"Mumbling won't do. Once more, from the heart.",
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
			"Insulting them right in front of me? You've got some nerve.",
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
			"Hm. Said it to their face. Good. Off with you.",
			"That settles it, then. Behave yourself.",
		},
	},
	GuardInsistsAmends = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Yes. It is. Apologize.",
			"Don't look at me. Look at them, and say it.",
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
			"Ah, {P}. Come, sit a while with us.",
			"{P}! We were arguing about the rice tax. Settle it for us.",
			"Ah, {P}! Come, the tea is still warm.",
			"{P}, welcome! Have you eaten yet?",
		},
	},
	InterruptWelcomePartner = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Good to see you.",
			"Welcome back, sir!",
			"Ha, the more the merrier.",
			"Come, come. Any friend of ours.",
			"{GoodDay}, sir. Don't mind our gossip.",
			"Ah, a welcome face.",
		},
	},
	InterruptPolite = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm? Yes, sir? Can I help you?",
			"Oh. Did you need something, sir?",
			"Pardon? Were you looking for me?",
			"Ah, forgive me, sir. I didn't see you there.",
			"Yes, sir? How may a humble villager help you?",
			"Oh! Excuse us, sir. Is there something you need?",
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
			"My family expects me. Later, {N}.",
			"The paddies won't weed themselves. Later, {N}.",
			"I'll be at the well if you need me, {N}.",
		},
	},
	InterruptCurious = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hm? Can I help you, stranger?",
			"Oh? And who might you be, sir?",
			"Yes? Something on your mind, sir?",
			"Two swords... you're not from around here, are you?",
			"A traveler? We don't see many new faces in {Village}.",
			"Oh? Come from Kyoto, sir?",
		},
	},
	InterruptCuriousPartner = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Who's this, {N}?",
			"A friend of yours, {N}?",
			"Don't mind me. I'm only curious.",
			"{N}, do you know this samurai?",
			"Where do you suppose this one's from, {N}?",
			"Ooh, a samurai. Mind your manners, {N}.",
		},
	},
	InterruptAnnoyed = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Excuse me, sir, we were talking here.",
			"Do you mind? We were in the middle of something.",
			"Even a samurai can wait a moment, surely.",
			"Sir, a word is polite before you barge in.",
			"Can't two people talk in peace anymore?",
			"Hmph. Yes, sir? What is it?",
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
			"Let it go. Not worth the trouble.",
			"Careful. That one wears two swords.",
			"Hmph. The samurai hasn't eaten, yet he picks his teeth.",
		},
	},
	InterruptHushed = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...We were just talking about you, sir.",
			"Shh. That's the one.",
			"...Ah. Sir. We were only talking about the weather.",
			"...Ah, sir. Lovely day, isn't it? Lovely.",
			"Not a word more. That's them.",
			"Hm? Oh, nothing, sir. Village gossip.",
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
			"Sorry, {N}. My five-family group blames me for enough already.",
			"{N}, bow low and say nothing. I'm off.",
			"I hear my mother calling. Later, {N}.",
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
			"You again, swordsman. What is it?",
			"Say your piece and go.",
			"Hmph. Whatever it is, the answer is no.",
		},
	},
	InterruptGuard = {
		Cooldown = 8,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Something to report, sir?",
			"Hm? Need the Doshin?",
			"Make it quick. We're on duty.",
			"Speak, swordsman. What's the matter?",
			"Sir? Is there trouble?",
			"State your business with the Doshin.",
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
			"Careful. Watch the hands.",
			"I'll check the road while you deal with it.",
			"Hmph. Another wandering swordsman.",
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
			"Hm. I must be mistaken. Move along.",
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
			"Don't play the fool. I chased you through the streets. Explain.",
			"Oh, I remember now. You have some explaining to do.",
		},
	},
	GuardRecogAdmit = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"At least you're honest. You still owe {V} an apology. Come.",
			"Good. Now come with me and make it right with {V}.",
			"Honest, at least. Follow me. {V} is still owed an apology.",
		},
	},
	GuardRecogAdmitNoVictim = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hmph. At least you own it. Don't run from the Doshin again.",
			"Honest, at least. Next time, stand your ground.",
			"Fall seven times, rise eight. Just don't run again.",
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
			"You picked the wrong farmer!",
		},
	},
	VillagerUnfreezes = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...They're gone. I have to tell someone.",
			"Th-the Doshin. I need the Doshin...",
			"Kami... I need to find a guard.",
		},
	},
	VillagerSpreadsWord = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"Everyone! That stranger just threatened me!",
			"Did you all see that? Remember that face!",
			"Mark my words, the whole village will know what you did!",
		},
	},
	VillagerAppeases = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Please, no trouble. I'm going, I'm going...",
			"Sorry, sorry! I'll stay out of your way, my lord!",
			"Forget I said anything. {GoodDay}, sir!",
			"A thousand pardons, sir! A mere farmer meant nothing by it!",
		},
	},
	VillagerDefends = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Oi! Leave them alone!",
			"Pick on someone your own size!",
			"That's enough out of you, swordsman!",
			"Two swords, and you bully farmers? Shameful!",
			"We may be humble folk, but we have our pride!",
			"Go on, swordsman. The whole street is watching.",
		},
	},
	VillagerOverhearsScared = {
		Cooldown = 15,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"I don't want any part of this...",
			"Kami, let's get away from here.",
			"Don't look at that one, just keep walking...",
			"Eyes down. A samurai's temper is no joke.",
			"Namu Amida Butsu... let it pass us by.",
			"My cousin was cut down for less. Walk.",
		},
	},

	-- A player drawing a blade in the village (NpcTemperService, NpcJusticeService).
	VillagerSeesSword = {
		Cooldown = 6,
		CrowdGap = 1,
		Radius = 70,
		Urgent = true,
		Lines = {
			"A sword's drawn! Guards!",
			"A blade! Someone get the Doshin!",
			"Kami save us, he's armed! Run!",
			"Steel in the street! Run!",
			"The swordsman drew! Get inside!",
			"Hide! Someone's going to be cut down!",
		},
	},
	VillagerReportSword = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Urgent = true,
		Lines = {
			"Guard! Someone's waving a sword around back there!",
			"Watchman, a stranger drew a blade, over there!",
			"Please, hurry! A swordsman has steel drawn!",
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
			"Swordsman! Steel back in the scabbard. Now.",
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
			"I hear you drew a sword. Not in this village, understand?",
			"Sir, word is your blade was out. Keep it in its scabbard here.",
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
			"Kami preserve me... RUN!",
			"D-don't kill me! Please, my lord!",
			"A d-demon! An oni in a man's skin!",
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
			"Please, I beg your pardon, my lord! I'll go!",
			"M-my deepest apologies, honored sir!",
			"My forehead to the dirt, my lord! Forgive me!",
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
			"Kami... I have to get away!",
		},
	},
	VillagerEgoStoic = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"...I see. I'll take my leave.",
			"...That settles it. {GoodDay}.",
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
			"Kami, the air's gone heavy...",
			"Don't look at them. Don't look at them.",
			"Like standing before a tiger...",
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
			"Kami... no, no, not for three bales of rice a year!",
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
			"Not bad. Still, the law is the law here.",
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
			"A frog in a well thinks it's a dragon.",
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
			"You asked for it. Draw and come!",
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
			"Kami, someone's going to get hurt...",
			"Better than the Bon dances!",
			"Not so close, you'll lose an ear!",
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
			"Oi! You kicked me!",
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
			"You just kicked a man of the Doshin.",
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
			"Oi! Why'd you kick {V}?!",
			"What's wrong with you?!",
			"Leave {V} alone, you brute!",
			"Did you see that? {V} just got kicked!",
			"Kicking {V} like a stray dog? Shameful!",
			"Someone fetch the Doshin! {V} was kicked!",
		},
	},
	VillagerAccuseKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Kicked me! Out of nowhere!",
			"This one kicked me, watchman. For nothing!",
			"Kicked me like a stray dog!",
		},
	},
	VillagerCallsGuardKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Guard! I was just kicked!",
			"Watchman! You saw that, I was kicked!",
			"Guard! That swordsman kicked me!",
		},
	},
	VillagerReportKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Watchman! A stranger kicked me, back there!",
			"Guard, someone just kicked me for no reason!",
			"Please, sir, a swordsman kicked me! Over there!",
		},
	},
	GuardReportKick = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Word is you kicked one of the villagers. Explain yourself.",
			"Someone says you kicked them. Well?",
			"Kicking folk in the street now? What's your story, swordsman?",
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
			"No excuses. Apologize to {V}, right now.",
			"I saw it with my own eyes. Apologize to {V}.",
		},
	},
	GuardKickFollowMe = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You kicked {V}. Follow me, you're going to apologize.",
			"{V} told me what you did. Follow me and make it right.",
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
			{ Text = "Look at the sun. I have things to do.", When = { Time = { "Morning", "Day" } } },
			"Anyway. Take care of yourself, sir.",
			{ Text = "The headman wants the ditches dug by dusk. I must go.", When = { Time = { "Morning", "Day" } } },
			"Forgive me, sir. My rice is calling.",
			"A farmer's work never ends. {GoodDay}, sir.",
			"I mustn't keep you, sir. Safe travels.",
			{ Text = "The morning won't last. Back to the paddies.", When = { Time = { "Morning" } } },
			{ Text = "Supper's waiting. Good evening, sir.", When = { Time = { "Evening" } } },
			{ Text = "It's late. Off to bed with me. Mind the dark, sir.", When = { Time = { "Night" } } },
			{ Text = "I'd best get out of this rain. {GoodDay}, sir.", When = { Weather = { "Rain" } } },
			{ Text = "My toes are freezing. Back to the hearth for me.", When = { Weather = { "Snow" } } },
			{ Text = "Planting waits for no one. {GoodDay}, sir.", When = { Season = { "Spring" } } },
			{ Text = "Bon is coming and nothing's ready. Excuse me, sir!", When = { Season = { "Summer" } } },
			{ Text = "The harvest won't bring itself in. Excuse me, sir.", When = { Season = { "Autumn" } } },
		},
	},
	GuardWrapUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"That's enough chatter. I'm on duty.",
			"Move along now. I have a village to watch.",
			"My round isn't done. {GoodDay}, sir.",
			"Enough talk. Keep out of trouble, swordsman.",
			"The magistrate doesn't pay me to gossip. Move along.",
			"I must get back to my post. Mind yourself.",
			{ Text = "The night watch calls. Keep to the lit streets.", When = { Time = { "Night" } } },
			{ Text = "A wet patrol awaits. Mind yourself, sir.", When = { Weather = { "Rain" } } },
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
			"{P}! You look well.",
			"{P}! Come by the teahouse later?",
			"{P}! Stay out of trouble, eh?",
			"We made too much rice again, {P}. Come eat with us.",
			{ Text = "Morning, {P}! Sleep well?", When = { Time = { "Morning" } } },
			{ Text = "Evening, {P}. Heading home?", When = { Time = { "Evening" } } },
			{ Text = "{P}! Out late again? Mind the foxes.", When = { Time = { "Night" } } },
			{ Text = "{P}! Come under the eaves, you'll catch cold.", When = { Weather = { "Rain" } } },
			{ Text = "{P}! Brr, come warm your hands at our hearth.", When = { Weather = { "Snow" } } },
			{ Text = "{P}! Will you dance with us at Bon?", When = { Season = { "Summer" } } },
		},
	},
	VillagerGreetKnown = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"Oh, {P}. Hello.",
			"{P}. {GoodDay}.",
			"Ah, it's you, {P}.",
			"{GoodDay} to you, {P}.",
			"Back again, {P}? Welcome.",
			"Ah, {P}. The road treated you kindly, I hope.",
			{ Text = "Morning, {P}.", When = { Time = { "Morning" } } },
			{ Text = "Evening, {P}.", When = { Time = { "Evening" } } },
		},
	},
	-- A kappa walks by (NpcChatterService TryShun).
	VillagerShunsKappa = {
		Cooldown = 60,
		CrowdGap = 6,
		Radius = 40,
		Tone = "Angry",
		Lines = {
			"Don't come near my children.",
			"Keep away from the well, kappa.",
			"Children! Inside, now. There's a kappa.",
			"That's a kappa... Don't look at it.",
			"Go back to your river.",
			"I've seen what your kind does to swimmers.",
			"Take a cucumber and leave us be.",
			"Not one step closer to my horse, kappa.",
			{ Text = "Rain, and now a kappa in the street. Of course.", When = { Weather = { "Rain" } } },
			{ Text = "A kappa, at this hour? Bar the door!", When = { Time = { "Night" } } },
		},
	},
	GuardShunsKappa = {
		Cooldown = 60,
		CrowdGap = 6,
		Radius = 40,
		Tone = "Angry",
		Lines = {
			"I'm watching you, kappa.",
			"Stay out of the canals, kappa. Folk drink from them.",
			"If a child goes missing, I know whose shell to knock on.",
			"Behave in {Village}, kappa, and we'll have no trouble.",
			{ Text = "Rain suits you, kappa. Trouble won't.", When = { Weather = { "Rain" } } },
		},
	},
	VillagerThanksRaijin = {
		Cooldown = 60,
		CrowdGap = 6,
		Radius = 40,
		Lines = {
			"A raijin! Thank you, for all your kind did for us.",
			"My grandmother owed her life to a raijin. Bless you.",
			"Look, children, a raijin! Bow your heads.",
			"We have not forgotten what the raijin did for us.",
			"I sleep better with a raijin in {Village}.",
			"May your drums never fall silent, raijin.",
			{ Text = "Is this your storm, raijin? The fields thank you.", When = { Weather = { "Rain" } } },
			{ Text = "A raijin, at this hour? Then I need not fear the dark.", When = { Time = { "Night" } } },
		},
	},
	GuardThanksRaijin = {
		Cooldown = 60,
		CrowdGap = 6,
		Radius = 40,
		Lines = {
			"An honor, raijin. The guard remembers your help.",
			"Pass freely, raijin. You have friends in {Village}.",
			"With a raijin around, the yokai will think twice.",
			{ Text = "Good weather for you, raijin. Less so for my armor.", When = { Weather = { "Rain" } } },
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
			"Keep walking, swordsman.",
			"Don't bother me today.",
			"I've nothing to say to you.",
			"Hmph. Go on, then.",
		},
	},
	-- What happens in the street now and then (VillageEventService)
	HelpHail = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Calm",
		Lines = {
			"Wait! Wait, please!",
			"You there! A moment!",
			"Hello? Swordsman? Over here!",
			"Oh, good, someone with two free hands!",
		},
	},
	HelpAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Tone = "Calm",
		Lines = {
			"Forgive me for stopping you. Could you help me with something?",
			"I've asked three people already. Would you help me?",
			"I hate to ask, but I can't manage this alone. Can you help?",
			"You look like someone who gets things done. Would you hear me out?",
			"Please, I don't know who else to turn to. Do you have a moment?",
		},
	},
	HelpIgnored = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 40,
		Tone = "Calm",
		Lines = {
			"...Never mind. I'll find someone else.",
			"Busy. Of course. Everyone's busy.",
			"I'll manage. Somehow.",
		},
	},
	QuarrelKick = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"That's it! Take this!",
			"I've had enough of your mouth!",
			"Say that again! Go on! No? Then here!",
			"My foot has an answer for you, {B}!",
		},
	},
	QuarrelKickBack = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"You kicked me?! Me?!",
			"Two can play at that, {A}!",
			"Here! Have it back!",
		},
	},
	QuarrelBeaten = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Angry",
		Lines = {
			"Ow... The whole village will hear of this, {A}.",
			"You'll be sorry when you need something from me!",
			"My back... I'm not speaking to you until spring.",
		},
	},
	QuarrelGloat = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Angry",
		Lines = {
			"Good! The quiet will do me good!",
			"And there's more where that came from!",
			"Hmph. Next time, watch your tongue.",
		},
	},
	GuardStopsQuarrel = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 90,
		Tone = "Shout",
		Lines = {
			"Hey! You two! Enough!",
			"Break it up! Now!",
			"What's all this? Hands off each other!",
		},
	},
	GuardAsksQuarrel = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Calm",
		Lines = {
			"Kicking each other in the road like mules. Well? Who started it?",
			"I leave this street for one moment. Explain yourselves.",
		},
	},
	QuarrelExcuse = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Angry",
		Lines = {
			"{B.HeCap} was asking for it!",
			"It was hardly a kick. More of a push. With the foot.",
			"Ask {B} what {B.he} said first!",
		},
	},
	QuarrelComplaint = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Angry",
		Lines = {
			"Look at my clothes! Look at them!",
			"I only told the truth, and {A} kicked me for it!",
			"I want it written down. The kick. Write it down.",
		},
	},
	GuardEndsQuarrel = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Calm",
		Lines = {
			"I don't care. Go home, both of you. Next time you share a cell.",
			"Demons on the road at night, and I'm here for this. Go. Both of you.",
			"{A}, that way. {B}, the other way. Start walking.",
		},
	},
	RobberyDemand = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"Quiet. Your purse. Now.",
			"That purse looks heavy. Let me carry it for you.",
			"Your coins or your fingers. I'm in no hurry.",
			"Not a word. Hand over what you've got.",
		},
	},
	RobberyPlead = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Scared",
		Lines = {
			"Please! That's the rice tax money!",
			"H-help! Someone! Anyone!",
			"Don't hurt me! I have a family!",
			"I've barely anything, I swear it!",
		},
	},
	RobberyRefuse = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"I worked a month for this! No!",
			"Get a trade, you hungry dog!",
			"Take it from me, then! Try!",
		},
	},
	RobberyKick = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"Wrong answer.",
			"Brave. And stupid.",
		},
	},
	RobberyPress = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"The purse. I won't say it a third time.",
			"I've cut men for less than what's in there.",
			"Hurry up, before someone gets hurt over a few coins.",
		},
	},
	RobberyPay = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Scared",
		Lines = {
			"Here... take it. Just go.",
			"That's all of it. I swear that's all of it.",
			"Take it. May it buy you nothing good.",
		},
	},
	RobberyLeave = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Calm",
		Lines = {
			"Pleasure. You never saw me.",
			"Count to a hundred before you scream.",
			"Winter's long. Nothing personal.",
		},
	},
	RobberyStandsAside = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Scared",
		Lines = {
			"Careful! He has a blade!",
			"He's a robber! Don't let him go!",
			"Oh kami, oh kami, oh kami...",
		},
	},
	RobberyThanks = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Awe",
		Lines = {
			"You stood up for me... Nobody ever does. Thank you. Please, take this.",
			"I'd have lost everything today. Take this, please. I insist.",
			"Did you see his face when you stepped in? Hah! Here, you've earned it.",
		},
	},
	-- With no reward to go with it (NpcRewardLimitService)
	RobberyThanksOnly = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Awe",
		Lines = {
			"You stood up for me when nobody else would. I won't forget it.",
			"Thank you! I've nothing to give you, but thank you!",
			"You again! Mibu is lucky to have you around. Thank you.",
		},
	},
	RobberyThanksPurse = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Awe",
		Lines = {
			"My purse! You got it back! Here, part of it is yours.",
			"I thought it was gone for good. Thank you. Please, take some of it.",
		},
	},
	RobberWarnsPlayer = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Angry",
		Lines = {
			"This isn't your purse, swordsman. Walk on.",
			"Put that away and keep walking. There's no reward in it.",
			"One more step and you're next.",
		},
	},
	RobberFacesGuard = {
		Urgent = true,
		Cooldown = 10,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"The Doshin! Good. I was getting bored.",
			"One guard? Send for more. I'll wait.",
			"Come on, then! I've nothing to lose!",
		},
	},
	RobberBeatsPlayer = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Tone = "Angry",
		Lines = {
			"Heroes always carry good coin. Stay down.",
			"You should have walked on.",
		},
	},
	RobberBanished = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Tone = "Calm",
		Lines = {
			"I'm going, I'm going. This town was poor anyway.",
			"...You won't see me here again.",
			"Beaten and still hungry. What a day.",
		},
	},
	GuardStopsRobber = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 110,
		Tone = "Shout",
		Lines = {
			"Robber! Drop that and get on your knees!",
			"You! Step away from {Victim.Him}!",
			"In broad view of the Doshin?! Seize him!",
		},
	},
	GuardKilledRobber = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Calm",
		Lines = {
			"He had his chance to kneel. Somebody fetch a cart.",
			"It's over. Go back to your homes. There's nothing to see.",
		},
	},
	GuardCaughtRobber = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"Stay down. When you can walk, you walk out of Mibu.",
			"You'll live. Show your face here again and you won't.",
		},
	},
	VillagerWitnessRobbery = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Tone = "Shout",
		Lines = {
			"Thief! Thief! Somebody stop him!",
			"Guards! There's a robbery!",
			"He's robbing people! The ronin! Help!",
			"Doshin! Over here! Quick!",
		},
	},
	VillagerRumorRobbery = {
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Tone = "Shout",
		Lines = {
			"There's a robber about! Hold on to your purses!",
			"A ronin robbed someone! Fetch the guards!",
		},
	},

	-- Ronin living in the village (NpcRoninService)
	RoninHurt = {
		Cooldown = 4,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You strike without a word?!",
			"Coward! Face me properly!",
			"Tch. A scratch.",
		},
	},
	RoninGiveUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Gone. All that noise and he runs.",
			"Run, then. The road is long.",
		},
	},
	RoninGreeting = {
		Cooldown = 45,
		CrowdGap = 3,
		Radius = 40,
		Lines = {
			"*tilts his hat*",
			"Swordsman.",
			"Another one with a blade and nowhere to be.",
			"Good steel you carry.",
			"Mind the road north. Bad company on it.",
		},
	},
	RoninGreetFriend = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"{P}. Still breathing. Good.",
			"Ah, {P}. The first cup is yours today.",
			"{P}! Has anyone given you a decent fight lately?",
		},
	},
	RoninGreetCold = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"*rests a hand on the hilt and watches you pass*",
			"Keep walking.",
			"You again. Don't test me.",
		},
	},
	RoninRunning = {
		Cooldown = 60,
		CrowdGap = 6,
		Radius = 40,
		Lines = {
			"Running from someone, or to someone?",
			"A man who runs in the street arrives tired.",
		},
	},
	RoninStare = {
		Cooldown = 12,
		CrowdGap = 0,
		Radius = 40,
		Lines = {
			"Something on my face, swordsman?",
			"You look at me like a man choosing a target.",
		},
	},
	RoninStareWarn = {
		Cooldown = 12,
		CrowdGap = 0,
		Radius = 40,
		Lines = {
			"Men have drawn on me for less than that look. They're buried.",
			"Look away, or put your hand on your sword. Choose.",
		},
	},
	RoninKicked = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"You kick a swordsman?!",
			"...You'll answer for that foot.",
		},
	},
	RoninChallenge = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Enough. Draw, and we'll settle this like swordsmen.",
			"I've swallowed enough from you. Draw your sword.",
			"You've a big mouth. Let's see your blade speak. Draw.",
		},
	},
	RoninDrawn = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Good. Come!",
			"At last. Don't hold back!",
			"Steel drawn. No more words.",
		},
	},
	RoninAttacks = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"You've said your last word to me!",
			"Defend yourself!",
			"I warned you. Draw or bleed!",
		},
	},
	RoninCoward = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Hmph. All that steel and no spine.",
			"Keep it sheathed, then. And keep your mouth shut with it.",
			"Thought so. Go home.",
		},
	},
	RoninDuelWon = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Stay down. It's over, and you're alive. Learn from both.",
			"You had one good strike in you. Find the second one.",
			"Enough. I don't kill for pride.",
		},
	},
	RoninConcede = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...I yield. Whatever was between us is settled.",
			"Clean strikes. I've no quarrel left with you.",
			"Ha... it's been years since anyone put me down.",
		},
	},
	-- A ronin camped by the village (RoninCampService): someone sent to drive it off walks up, by its
	-- nature; they come with a blade out; and beaten, it gives up its camp.
	RoninCampNoticeStoic = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Another one. Sit, if you came to talk.",
			"They sent you, did they. Hm.",
			"I heard you coming a while ago. Speak.",
		},
	},
	RoninCampNoticeProud = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"That's close enough. State your business.",
			"So the village has a champion. How sweet.",
			"Look all you like. I'm not leaving for a stare.",
		},
	},
	RoninCampNoticeBrave = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Ha! A visitor! Fight or drink?",
			"You're not a farmer. Good. Farmers cry.",
			"Did they send you? Tell me they sent you!",
		},
	},
	RoninCampBlade = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"Put that away, or use it.",
			"A bare blade is a question. You have a breath to take it back.",
			"Sheathe it, or I'll take it as an answer.",
		},
	},
	RoninCampBeaten = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"All right. All right... You win. I'm going.",
			"I yield. This village has better teeth than I thought.",
			"Enough. The road was calling me anyway.",
		},
	},
	RoninGrudgeRise = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Urgent = true,
		Lines = {
			"You mock a man on the ground? Get your sword!",
			"I could forgive the loss. Not the laughing!",
		},
	},
	RoninEgoImpressed = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"...I felt that. You've killed more than bandits.",
			"Hm. That's no farm boy's spirit.",
		},
	},
	RoninEgoUnmoved = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 50,
		Lines = {
			"I've stood closer to death than you, swordsman.",
			"*doesn't blink*",
		},
	},
	RoninWatchesFight = {
		Cooldown = 20,
		CrowdGap = 4,
		Radius = 50,
		Lines = {
			"Too much shoulder. He'll tire.",
			"Watch the feet, not the blade.",
			"Now that's a stance.",
		},
	},
	RoninWrapUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 40,
		Lines = {
			"Enough talk. My throat's dry.",
			"I've used up a month of words on you. Go well.",
		},
	},

	GuardGreetFriend = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"{P}. Keeping out of trouble?",
			"Ah, {P}. A quiet day, thankfully.",
			"{P}! Good to see a familiar face.",
			"{P}. If you see anything odd, tell the Doshin.",
			"Ah, {P}. {Village} is safer with you around.",
			{ Text = "{P}. Late patrol for me. Mind the dark.", When = { Time = { "Night" } } },
			{ Text = "{P}. Miserable weather for a patrol, eh?", When = { Weather = { "Rain" } } },
		},
	},
	GuardGreetCold = {
		Cooldown = 40,
		CrowdGap = 2,
		Radius = 40,
		Lines = {
			"I have my eye on you, swordsman.",
			"Behave.",
			"Move along.",
			"One step out of line, and you're in the stocks.",
			"Hmph. You again.",
			"Keep your blade sheathed and your mouth shut.",
		},
	},

	-- Shots at the village (NpcShotService). Hit by an arrow from someone it never saw.
	VillagerShot = {
		Urgent = true,
		Cooldown = 5,
		CrowdGap = 0.5,
		Radius = 120,
		Tone = "Shout",
		Lines = {
			"Aagh! An arrow! Who shot me?!",
			"My shoulder! Somebody shot me!",
			"I'm hit! It came out of nowhere!",
			"Help! There's an arrow in me!",
			"It hurts! Where are they shooting from?!",
		},
	},

	-- The same, by a gun.
	VillagerShotGun = {
		Urgent = true,
		Cooldown = 5,
		CrowdGap = 0.5,
		Radius = 120,
		Tone = "Shout",
		Lines = {
			"Aagh! I'm shot! Somebody has a gun!",
			"My shoulder! Who fired that?!",
			"I'm bleeding! Someone, help me!",
			"That thunder... it hit me! Help!",
		},
	},

	-- Someone nearby was shot, and nobody knows by whom.
	VillagerSeesShot = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Tone = "Shout",
		Lines = {
			"An arrow! Get down!",
			"Someone's shooting at us! Run!",
			"Where did that come from?!",
			"There's an archer hiding somewhere! Take cover!",
			"Watchmen! Somebody was shot!",
		},
	},

	VillagerSeesShotGun = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 0.8,
		Radius = 150,
		Tone = "Shout",
		Lines = {
			"A gunshot! Everybody run!",
			"Someone's firing a gun! Get inside!",
			"Watchmen! There's a gunman out there!",
		},
	},

	-- It spots someone with a bow or a gun in hand soon after a shot.
	VillagerPointsShooter = {
		Urgent = true,
		Cooldown = 20,
		CrowdGap = 4,
		Radius = 120,
		Tone = "Shout",
		Lines = {
			"That one! Look what they're holding!",
			"Watchmen! Over here! The shooter!",
			"It was them! It's still in their hands!",
		},
	},

	-- A guard shot by someone it never saw.
	GuardShot = {
		Urgent = true,
		Cooldown = 5,
		CrowdGap = 0.5,
		Radius = 120,
		Tone = "Shout",
		Lines = {
			"Argh! I'm hit! Find the shooter!",
			"Show yourself, coward!",
			"You dare shoot at the Doshin?!",
		},
	},

	-- A guard who heard of a shot, calling the others to search.
	GuardShotAlarm = {
		Urgent = true,
		Cooldown = 6,
		CrowdGap = 1.5,
		Radius = 150,
		Tone = "Shout",
		Lines = {
			"It came from the {Direction}! Search there!",
			"Someone's shooting at people! Spread out!",
			"Find whoever fired that! Move!",
			"To the {Direction}! Don't let them slip away!",
		},
	},

	GuardShotSearch = {
		Cooldown = 10,
		CrowdGap = 3,
		Radius = 80,
		Lines = {
			"It came from around here. Look everywhere.",
			"Nobody? ...They can't have gone far.",
			"This is where I'd shoot from. Keep looking.",
		},
	},

	GuardShotGiveUp = {
		Cooldown = 10,
		CrowdGap = 3,
		Radius = 80,
		Lines = {
			"Nothing. They slipped away.",
			"No one here. Keep an eye out for anyone with a bow or a gun.",
			"Lost them. They may be walking among us by now.",
		},
	},

	-- A ronin shot from hiding goes looking for whoever did it.
	RoninShot = {
		Urgent = true,
		Cooldown = 4,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Shout",
		Lines = {
			"Tch. Shot from hiding? Coward.",
			"Show yourself! Face me!",
			"I'll find you. And then we'll see.",
		},
	},

	RoninShotGiveUp = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Gone. Hide well, coward.",
			"Run, then. I don't forget.",
		},
	},

	-- To an unarmed player, while the shooter is still loose.
	GuardWarnsShooter = {
		Cooldown = 60,
		CrowdGap = 15,
		Radius = 60,
		Lines = {
			"Stay off the open street. There's a shooter about.",
			"Seen anyone with a bow or a gun? If you do, tell us.",
		},
	},

	-- A guard with questions for a player who carries a bow or a gun (NpcJusticeService:StartArcher).
	GuardArcherStop = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 70,
		Lines = {
			"You there, with the {Weapon}! Don't move!",
			"You with the {Weapon}. A word.",
			"Hold it! What's that {Weapon} for?",
		},
	},

	GuardArcherAskDrawn = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Someone was just shot, and here you are, {Weapon} in hand. Explain yourself.",
			"A shot, and then you with a {Weapon} in your hands. Well? Speak.",
		},
	},

	GuardArcherAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"We're looking for whoever shot at our people. And you carry a {Weapon}. Where were you?",
			"That {Weapon} on your back. Someone was shot around here. Know anything about it?",
		},
	},

	-- The guard takes the player's word.
	GuardArcherLetGo = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...Alright. Plenty of people carry a {Weapon}. If you see anything, let us know.",
			"Very well, you may go. Anything strange you see, tell one of us.",
			"Hm. Fine. Keep it on your back, and tell us if you see anyone.",
		},
	},

	-- The shots only came close.
	GuardArcherWarned = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"Then watch where you shoot. Next time someone gets hurt, and I won't be asking.",
			"Put it away. The village is no shooting range.",
		},
	},

	-- The weapon is still in the player's hands: no excuse will do.
	GuardArcherRejects = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"Do you take me for a fool? It's still in your hands!",
			"Enough lies! To me, I found the shooter!",
		},
	},

	GuardArcherAccuses = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"So it was you! To me, I found the shooter!",
			"That's all I needed. You'll pay for that shot!",
		},
	},

	-- The ronin that was shot, to a player with a bow or a gun on their back.
	RoninArcherAsk = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"You. That {Weapon}. Someone shot me from hiding not long ago.",
			"Stop. I was shot in the back, and you carry a {Weapon}. Talk.",
		},
	},

	RoninArcherBelieves = {
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 60,
		Lines = {
			"...Hm. You don't have a coward's eyes. Go.",
			"Then it wasn't you. If you find them, they're mine.",
		},
	},

	RoninArcherDoubts = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"Lies. Defend yourself!",
			"You're a poor liar. Let's end this.",
		},
	},

	RoninArcherConfessed = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"At least you own it. Now face me properly!",
		},
	},

	-- The ronin that was shot finds a player with the weapon still in hand.
	RoninArcherSees = {
		Urgent = true,
		Cooldown = 0,
		CrowdGap = 0,
		Radius = 80,
		Tone = "Angry",
		Lines = {
			"There you are, coward!",
			"So it was you. No more hiding!",
		},
	},
}

return Lines
