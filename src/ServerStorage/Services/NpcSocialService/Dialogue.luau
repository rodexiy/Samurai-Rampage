-- What a player can say to a village NPC while focusing on it, and what the NPC answers.
--
-- A node is the list of options offered at one point of the conversation; at most four are shown,
-- one per button, the first ones that fit. Choosing an option has the player say one of its Player
-- lines, the NPC react (Trust, Mood, Stress) and answer with one of its Replies. The conversation
-- then moves on: to the reply's own Next when it has one (a reply that asks something leads to the
-- answers to it), else to the option's Next, or its NextWhenUpset when the NPC is annoyed or angry by
-- then. "End", or no Next at all, ends the conversation. A Next is first looked up with the NPC's role
-- in front ("Chat" is "VillagerChat" for a villager, if there is one). An option with an Action also
-- runs that action in NpcSocialService, which may change what is said and where the talk goes. When
-- more options fit than there are buttons, the last one that fits is kept: end every node with a way
-- out (Goodbye, Back...). Small talk that goes on too long is wrapped up by the NPC.
--
-- Some conversations are not started by the player: a guard of the watch asking for their side
-- (Dispute, Questioned, Caught) or someone they must apologize to (Amends), see NpcJusticeService;
-- and anyone lying beaten on the ground (Downed). Their options answer with Action "Justice" and an
-- Answer for NpcJusticeService, which says what the guard replies and what happens next.
--
-- Trust is earned slowly (NpcMemoryService): small talk adds at most a little per conversation and
-- stops at an acquaintance; becoming a friend takes favors. A stranger keeps to himself, a friend
-- talks about his family, a confidant shares his worries and secrets.
--
-- A line or option can carry When, and is only used when it fits:
--   Role      "Villager" or "Guard"
--   Job       the NPC's trade, as in NpcChatterService/Folk ("rice farmer", "guard"...)
--   Attitude  how it feels right now: "Friendly", "Neutral", "Annoyed" or "Angry"
--   Standing  how well it knows the player: "Hated", "Disliked", "Stranger", "Acquaintance",
--             "Friend" or "Confidant"
--   Met       true once they told each other their names
--   Heard     "Good" or "Bad": what other villagers told it about the player
--   Hurt      true if the player ever struck it
--   Favor     the errand it gave the player: "None", "Active", "Delivered" or "Failed"
--   Carrying  true if the player carries a message for it from someone else
--   Wanted    true or false: whether the player is wanted (Bounted)
--   Case      what the watch has on the player: "Dispute", "Sought", "Fled", "Wanted" or "None"
--   Beaten    true if the player is the one who knocked it down
--   Weather, Season, Time   as in NpcSpeechService lines
--
-- Lines can mention the NPC as {N}, {N.Job}, {N.Workplace}, {N.Father}, {N.Mother}, {N.Wife},
-- {N.Son}, {N.Daughter}, {N.Brother}, {N.Sister}; the player as {P}; the village people {Headman},
-- {Priest}, {Doctor}, {Magistrate}, {Lender}, {Okami}; a neighbour {Someone} or {Woman}; {Village};
-- for its errand {T} (who the message is for), {T.Job} and {Direction}; and for a message the player
-- brings it, {Giver}. Role is also "Player" for another player and "Fighter" for anyone else that
-- fights, for those lying on the ground.
export type Condition = {
	Role: { string }?,
	Job: { string }?,
	Attitude: { string }?,
	Standing: { string }?,
	Met: boolean?,
	Heard: string?,
	Hurt: boolean?,
	Favor: { string }?,
	Carrying: boolean?,
	Wanted: boolean?,
	Case: { string }?,
	-- The guard's last demand in the player's case (NpcJusticeService:GetPrompt).
	Prompt: { string }?,
	-- The NPC's nature (NpcTemperService): Coward, Timid, Meek, Gossip, Stoic, Proud, Brave.
	Nature: { string }?,
	Beaten: boolean?,
	Weather: { string }?,
	Season: { string }?,
	Time: { string }?,
}

-- Opens a case of that kind with NpcJusticeService (a guard asking whether the player is wanted).
-- Then ends the talk with the NPC doing something: "Threatened" sends a villager to the guards.
export type Entry = string | { Text: string, When: Condition?, Next: string?, Opens: string?, Then: string? }

export type Option = {
	Label: string,
	Show: Condition?,
	Player: { Entry },
	Replies: { Entry },
	Next: string?,
	NextWhenUpset: string?,
	-- Small talk trust: positive amounts are capped (see NpcMemoryService), negative ones are not.
	Trust: number?,
	Mood: number?,
	Stress: number?,
	Action: string?,
	-- For Action "Justice": the player's answer.
	Answer: string?,
	-- What the Stress counts as for NpcTemperService: "Insult" (the default) or "Threaten", which
	-- makes a villager likelier to run to a guard than to kick.
	Reason: string?,
}

-- A message one villager asks the player to carry to another. Ask is how the giver puts it, Tell
-- what the player says to the one it is for, and Answer what that one replies.
export type Errand = { Ask: string, Tell: string, Answer: string }

export type Dialogue = {
	Start: string,
	Nodes: { [string]: { string } },
	Options: { [string]: Option },
	Errands: { Errand },
}

local Upset = { "Annoyed", "Angry" }
local Calm = { "Friendly", "Neutral" }
local Strangers = { "Stranger", "Disliked", "Hated" }
local Known = { "Acquaintance", "Friend", "Confidant" }
local Close = { "Friend", "Confidant" }

local Dialogue: Dialogue = {
	Start = "Start",

	Nodes = {
		Start = { "Deliver", "FavorDone", "FavorWhere", "FavorFailed", "Introduce", "Greet", "Apologize", "Antagonize", "NeverMind" },
		-- Also where a talk with an NPC already upset with the player starts.
		Tense = { "Apologize", "Antagonize", "Threaten", "Goodbye" },
		FavorOffer = { "AcceptFavor", "DeclineFavor" },

		-- Answers to what the NPC just asked
		Business = { "BusinessPassing", "BusinessWork", "BusinessLooking", "BusinessRude" },
		WhoAreYou = { "Introduce", "Evasive", "Goodbye" },
		Reputation = { "DenyRumors", "JustTalk", "Goodbye" },
		HurtConfront = { "ApologizeHurt", "ShrugHurt", "Goodbye" },
		Feared = { "NotHere", "Scare", "Goodbye" },

		VillagerChat = { "Introduce", "TopicPersonal", "TopicVillage", "OfferHelp", "Goodbye" },
		GuardChat = { "Introduce", "AskTrouble", "AskRules", "TopicGuardPersonal", "PraiseWatch", "OfferHelp", "Goodbye" },

		Personal = { "AskTrade", "AskWork", "AskHow", "AskFamily", "AskWorries", "AskSecret", "Back" },
		WorkFollow = { "OfferWorkHelp", "MockWork", "Back" },
		FamilyFollow = { "WishWell", "MockFamily", "Back" },
		WorriesFollow = { "Reassure", "PromiseHelp", "Back" },
		SecretFollow = { "KeepSecret", "Back" },

		VillageTalk = { "AskNews", "AskPlace", "Back" },
		NewsFollow = { "AskMore", "PromiseHelp", "Back" },
		VillageFollow = { "AskHeadman", "AskTemple", "AskTeahouse", "Back" },

		TroubleFollow = { "AskBandits", "OfferGuardHelp", "Back" },
		RulesFollow = { "AskNight", "AskSword", "Back" },

		-- The watch (NpcJusticeService)
		Dispute = { "DisputeBlame", "DisputeSorry", "DisputeDefy" },
		Questioned = { "CaseLie", "CaseExcuse", "CaseConfess", "CaseDefy" },
		Caught = { "CaughtSorry", "CaughtExplain", "CaughtInsult" },
		Amends = { "AmendsSorry", "AmendsMumble", "AmendsInsult", "AmendsRefuse" },
		-- The guard wants a proper apology; the one owed it is still listening.
		AmendsRedo = { "RedoSorry", "RedoMumble", "RedoTalkBack", "RedoRefuse" },
		-- Turning to the other one of the case while the speaker waits: the one wronged while the guard
		-- asks, or the guard while the player should be apologizing.
		-- A guard who chased the player a good while ago half recognizes them.
		Recognized = { "RecogDeny", "RecogAdmit", "RecogDefy" },
		AsideVictim = { "AsideSorry", "AsideThreaten", "AsideNothing" },
		AsideGuard = { "AsidePlead", "AsideInsultGuard", "AsideNothing" },

		-- Someone lying beaten on the ground
		Downed = { "Gloat", "Humiliate", "SorryDowned", "StayDown" },
	},

	Options = {
		-- Opening
		Greet = {
			Label = "Greet",
			Trust = 1,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"Good day.",
				"Hello there.",
				{ Text = "Good morning.", When = { Time = { "Morning" } } },
				{ Text = "Good evening.", When = { Time = { "Evening", "Night" } } },
				{ Text = "Cold day, isn't it?", When = { Weather = { "Snow" } } },
				{ Text = "Some rain, eh?", When = { Weather = { "Rain" } } },
				{ Text = "Hello again, {N}.", When = { Met = true } },
				{ Text = "{N}! How are you?", When = { Met = true, Standing = Close } },
			},
			Replies = {
				{ Text = "Hm? ...Good day.", When = { Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Good day. Can I help you with something?", When = { Standing = { "Stranger" }, Attitude = Calm }, Next = "Business" },
				{ Text = "Oh. Hello. Don't think I know you. And you are...?", When = { Standing = { "Stranger" }, Met = false, Attitude = Calm }, Next = "WhoAreYou" },
				{ Text = "Mm. Traveler.", When = { Role = { "Guard" }, Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "State your business.", When = { Role = { "Guard" }, Standing = { "Stranger" }, Attitude = Calm }, Next = "Business" },
				{ Text = "You must be the one {Someone} spoke well of. Good day to you.", When = { Heard = "Good", Met = false } },
				{ Text = "I've heard about you. What do you want?", When = { Heard = "Bad", Met = false }, Next = "Reputation" },
				{ Text = "Ah, {P}. Good day.", When = { Standing = { "Acquaintance" }, Met = true } },
				{ Text = "{P}. Back again?", When = { Standing = { "Acquaintance" }, Met = true } },
				{ Text = "{P}! Good to see you!", When = { Standing = { "Friend" }, Met = true } },
				{ Text = "There you are, {P}. I was hoping you'd come by.", When = { Standing = { "Friend" }, Met = true } },
				{ Text = "{P}, my friend! Stay a while.", When = { Standing = { "Confidant" }, Met = true } },
				{ Text = "You again. What now?", When = { Attitude = Upset } },
				{ Text = "I've got nothing to say to you.", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
				{ Text = "You! You hit me, and now you want to chat?!", When = { Hurt = true }, Next = "HurtConfront" },
				{ Text = "Wait. That face... You're the one we're looking for, aren't you?", When = { Role = { "Guard" }, Wanted = true }, Opens = "Wanted" },
				{ Text = "Hold on. You match the description of someone wanted in {Village}. Well?", When = { Role = { "Guard" }, Wanted = true }, Opens = "Wanted" },
				{ Text = "Y-you're the one everyone's whispering about...", When = { Role = { "Villager" }, Wanted = true }, Next = "Feared" },
			},
		},

		Introduce = {
			Label = "Introduce yourself",
			Show = { Met = false },
			Trust = 2,
			Action = "Introduce",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"I'm {P}. I'm new around here.",
				"Name's {P}. Just passing through.",
				"We haven't met. I'm {P}.",
			},
			Replies = {
				{ Text = "{N}. I'm a {N.Job} here.", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "...{N}. Nice to meet you, I suppose.", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "{P}? Odd name. I'm {N}, the {N.Job}.", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "Welcome to {Village}, {P}. I'm {N}.", When = { Role = { "Villager" }, Standing = Known } },
				{ Text = "Guard {N}, of the {Village} watch. Keep the peace and we'll get along.", When = { Role = { "Guard" }, Attitude = Calm } },
				{ Text = "{N}. Remember it if you cause trouble.", When = { Role = { "Guard" }, Attitude = Calm } },
				{ Text = "I didn't ask.", When = { Attitude = Upset } },
				{ Text = "I know who you are. That's enough.", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
			},
		},

		Antagonize = {
			Label = "Antagonize",
			Trust = -6,
			Mood = -10,
			Stress = 30,
			Next = "Tense",
			Player = {
				"Nice hat. Did a crow die on your head?",
				"You smell like the paddies.",
				"Out of my way, peasant.",
				"I've seen scarecrows with more spine.",
				{ Text = "Do they pay you to stand around all day?", When = { Role = { "Guard" } } },
				{ Text = "Some guard. A child could take that sword off you.", When = { Role = { "Guard" } } },
				{ Text = "A {N.Job}? No wonder you look so miserable.", When = { Role = { "Villager" }, Met = true } },
			},
			Replies = {
				{ Text = "W-why are you being so mean to me?", When = { Role = { "Villager" }, Nature = { "Coward" }, Attitude = Calm } },
				{ Text = "...", When = { Role = { "Villager" }, Nature = { "Timid" }, Attitude = Calm } },
				{ Text = "I'm sorry if I offended you somehow...", When = { Role = { "Villager" }, Nature = { "Meek" }, Attitude = Calm } },
				{ Text = "Oh, I'll remember that. So will everyone else.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "Say that again and you'll be picking up your teeth.", When = { Role = { "Villager" }, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "I won't be spoken to like that by the likes of you.", When = { Role = { "Villager" }, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "Hm. If that makes you feel better.", When = { Role = { "Villager" }, Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "Excuse me?! Who do you think you are?", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "How rude! Were you raised by wolves?", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "And here I thought you were decent, {P}.", When = { Standing = Close } },
				{ Text = "Watch your tongue, or lose it.", When = { Role = { "Guard" }, Attitude = Calm } },
				{ Text = "Careful. I've thrown men in the cell for less.", When = { Role = { "Guard" }, Attitude = Calm } },
				{ Text = "Say that again. I dare you.", When = { Attitude = { "Annoyed" } } },
				{ Text = "You want to settle this with steel? Draw, then.", When = { Role = { "Guard" }, Attitude = { "Annoyed", "Angry" } }, Then = "Dare" },
				{ Text = "One more word and I'll call the guards!", When = { Role = { "Villager" }, Attitude = { "Annoyed" } } },
				{ Text = "That's your last warning.", When = { Attitude = { "Angry" } } },
			},
		},

		Threaten = {
			Label = "Threaten",
			Reason = "Threaten",
			Trust = -20,
			Mood = -25,
			Stress = 45,
			Next = "Tense",
			Player = {
				"Keep talking and you'll regret it.",
				"I could cut you down where you stand.",
			},
			Replies = {
				{ Text = "Are you threatening an officer of the watch?!", When = { Role = { "Guard" } } },
				{ Text = "Try it. See how far you get.", When = { Role = { "Guard" } }, Then = "Dare" },
				{ Text = "Go on, draw. Try your luck.", When = { Role = { "Guard" } }, Then = "Dare" },
				{ Text = "P-please don't hurt me! GUARDS! GUARDS!", When = { Role = { "Villager" }, Nature = { "Coward" } }, Then = "Threatened" },
				{ Text = "I... I... p-please... I didn't...", When = { Role = { "Villager" }, Nature = { "Timid" } }, Then = "Threatened" },
				{ Text = "I-I don't want any trouble! I'll go, I'll go!", When = { Role = { "Villager" }, Nature = { "Meek" } }, Then = "Threatened" },
				{ Text = "Oh, you'll regret that. Everyone will hear about this!", When = { Role = { "Villager" }, Nature = { "Gossip" } }, Then = "Threatened" },
				{ Text = "Threaten ME? Come on, then. Let's see you try!", When = { Role = { "Villager" }, Nature = { "Brave" } }, Then = "Threatened" },
				{ Text = "You dare threaten me? Say that again. I dare you.", When = { Role = { "Villager" }, Nature = { "Proud" } } },
				{ Text = "Words are wind, stranger. Move along.", When = { Role = { "Villager" }, Nature = { "Stoic" } } },
			},
		},

		Apologize = {
			Label = "Apologize",
			Show = { Attitude = Upset },
			Mood = 5,
			Stress = -40,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Sorry. I meant no harm.", "Forgive me, I spoke out of turn.", "My apologies. Long day." },
			Replies = {
				{ Text = "...Fine. Just watch yourself.", When = { Attitude = Calm } },
				{ Text = "Hmph. Apology accepted. This time.", When = { Attitude = Calm } },
				{ Text = "Alright, {P}. Let's forget it.", When = { Attitude = Calm, Standing = Close } },
				{ Text = "Sorry won't cut it.", When = { Attitude = Upset } },
				{ Text = "Sorry? You hit me!", When = { Hurt = true }, Next = "HurtConfront" },
			},
		},

		Goodbye = {
			Label = "Goodbye",
			Player = { "Take care.", "I'll be going.", "Farewell.", "See you around." },
			Replies = {
				{ Text = "Mm. Goodbye.", When = { Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Safe travels.", When = { Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Move along, then.", When = { Role = { "Guard" }, Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Take care, {P}.", When = { Standing = { "Acquaintance" }, Attitude = Calm } },
				{ Text = "Come by again, {P}!", When = { Standing = Close, Attitude = Calm } },
				{ Text = "Don't be a stranger, {P}.", When = { Standing = Close, Attitude = Calm } },
				{ Text = "Finally.", When = { Attitude = Upset } },
				{ Text = "Get home before dark.", When = { Time = { "Evening" }, Attitude = Calm, Standing = Known } },
				{ Text = "Stay warm out there.", When = { Weather = { "Snow" }, Attitude = Calm } },
			},
		},

		NeverMind = {
			Label = "Never mind",
			Player = { "Sorry, never mind.", "Ah, nothing. Sorry to bother you." },
			Replies = { "Hm? ...Alright.", "Mm.", { Text = "Then stop staring.", When = { Attitude = Upset } } },
		},

		Back = {
			Label = "Something else",
			Next = "Chat",
			Player = { "Anyway...", "Let's talk about something else.", "Never mind that." },
			Replies = { "Sure.", "Hm? What is it?", "Go on." },
		},

		-- Topics
		TopicPersonal = {
			Label = "About you",
			Show = { Standing = { "Stranger", "Acquaintance", "Friend", "Confidant" } },
			Next = "Personal",
			Player = { "So, tell me about yourself.", "How's life treating you?" },
			Replies = {
				{ Text = "Not much to tell a stranger. Who are you, anyway?", When = { Standing = Strangers, Met = false }, Next = "WhoAreYou" },
				{ Text = "We've only just met. Ask me something simple, then.", When = { Standing = Strangers, Met = true } },
				{ Text = "Me? What do you want to know?", When = { Standing = { "Acquaintance" } } },
				{ Text = "Ha! Where do I start?", When = { Standing = Close } },
			},
		},

		TopicGuardPersonal = {
			Label = "About you",
			Show = { Standing = Known },
			Next = "Personal",
			Player = { "How long have you been on the watch?", "What's a guard's life like?" },
			Replies = {
				{ Text = "Long enough. What do you want to know?", When = { Standing = { "Acquaintance" } } },
				{ Text = "Ha! Pull up a crate, {P}.", When = { Standing = Close } },
			},
		},

		TopicVillage = {
			Label = "Village & news",
			Next = "VillageTalk",
			Player = { "What's going on around here?", "Tell me about the village." },
			Replies = { "What do you want to know?", "Ask away.", "Hm. What about it?" },
		},

		-- About the NPC
		AskTrade = {
			Label = "What do you do?",
			Show = { Met = false },
			Trust = 1,
			Next = "Personal",
			Player = { "What do you do around here?", "What's your trade?" },
			Replies = {
				{ Text = "I'm a {N.Job}. Same as my father.", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "{N.Job}. It's honest work, at least.", When = { Role = { "Villager" }, Attitude = Calm } },
				{ Text = "I keep the peace. Obviously.", When = { Role = { "Guard" } } },
				{ Text = "None of your business.", When = { Attitude = Upset } },
			},
		},

		AskWork = {
			Label = "Ask about work",
			Show = { Met = true, Standing = { "Stranger", "Acquaintance", "Friend" } },
			Trust = 1,
			Next = "WorkFollow",
			Player = { "How's work?", "How's it going at {N.Workplace}?", "Busy day?" },
			Replies = {
				{ Text = "The paddies need weeding again. My back is screaming.", When = { Job = { "rice farmer" }, Season = { "Spring", "Summer" } } },
				{ Text = "Harvest time. We cut from dawn till we can't see.", When = { Job = { "rice farmer" }, Season = { "Autumn" } } },
				{ Text = "Nothing grows in this cold. I mend tools and pray for spring.", When = { Job = { "rice farmer" }, Season = { "Winter" } } },
				{ Text = "Priest {Priest} wants the whole temple roof redone before the festival.", When = { Job = { "carpenter" } } },
				{ Text = "The river gave me three carp this morning. Not bad.", When = { Job = { "fisherman" } } },
				{ Text = "Too rough to take the boat out today.", When = { Job = { "fisherman" }, Weather = { "Rain", "Snow" } } },
				{ Text = "Everybody needs iron, nobody wants to pay for it.", When = { Job = { "blacksmith" } } },
				{ Text = "Up at the hour of the ox soaking beans. Tofu waits for no one.", When = { Job = { "tofu maker" } } },
				{ Text = "The silkworms are eating like lords.", When = { Job = { "silk farmer" } } },
				{ Text = "This batch of sake might be my best. Or my worst.", When = { Job = { "sake brewer" } } },
				{ Text = "Covered in soot from head to toe, as always.", When = { Job = { "charcoal burner" } } },
				{ Text = "Selling needles, combs and gossip. Mostly gossip.", When = { Job = { "peddler" } } },
				{ Text = "The brewery ordered twenty barrels. My hands are raw.", When = { Job = { "cooper" } } },
				{ Text = "Straw sandals wear out fast. Good for business, bad for feet.", When = { Job = { "sandal maker" } } },
				{ Text = "River's high. The passengers complain the whole way across.", When = { Job = { "ferryman" } } },
				{ Text = "Carried a merchant's chest up the highway. Heavy as sin.", When = { Job = { "porter" } } },
				{ Text = "The cedars up the hill are fine and tall this year.", When = { Job = { "woodcutter" } } },
				{ Text = "Half my bowls cracked in the kiln. Again.", When = { Job = { "potter" } } },
				{ Text = "Rain's good for business, at least!", When = { Job = { "umbrella maker" }, Weather = { "Rain" } } },
				{ Text = "Nobody buys umbrellas when the sun's out.", When = { Job = { "umbrella maker" } } },
				{ Text = "A hundred lanterns for the festival, and I've made forty.", When = { Job = { "lantern maker" } } },
				{ Text = "{Okami} has me making dango from morning till night.", When = { Job = { "cook" } } },
				{ Text = "Long shifts, cold nights, and the magistrate's pay is late again.", When = { Job = { "guard" } } },
				{ Text = "Same as always. Too much work, too little rice.", When = { Role = { "Villager" } } },
			},
		},

		AskHow = {
			Label = "How are you holding up?",
			Show = { Standing = { "Acquaintance" } },
			Trust = 1,
			Next = "Personal",
			Player = { "How are you holding up?", "You look tired. Everything alright?" },
			Replies = {
				"Getting by. The tax collectors come soon, so everyone's on edge.",
				"Tired, but alive. Can't ask for more these days.",
				"Better, now that someone asked.",
				{ Text = "Freezing. My hands won't stop shaking.", When = { Weather = { "Snow" } } },
				{ Text = "This heat is killing me.", When = { Season = { "Summer" }, Weather = { "Clear" } } },
			},
		},

		AskFamily = {
			Label = "Ask about family",
			Show = { Standing = Known },
			Trust = 1,
			Next = "FamilyFollow",
			Player = { "How's the family?", "Everyone well at home?" },
			Replies = {
				{ Text = "They're well, thank you. My wife keeps us all in line.", When = { Standing = { "Acquaintance" } } },
				{ Text = "Fine, fine. The children grow too fast.", When = { Standing = { "Acquaintance" } } },
				{ Text = "{N.Father}'s back is acting up again. He won't rest.", When = { Standing = Close } },
				{ Text = "My wife {N.Wife} is expecting! Our second, if the gods allow.", When = { Standing = Close } },
				{ Text = "{N.Son} started at the temple school. Priest {Priest} says he's sharp.", When = { Standing = Close } },
				{ Text = "My sister {N.Sister} is getting married. The go-between found a cooper.", When = { Standing = Close } },
				{ Text = "{N.Daughter} went to serve at a merchant house in the castle town. I miss her.", When = { Standing = Close } },
				{ Text = "{N.Brother} ran off to Ise on pilgrimage. Didn't even say goodbye.", When = { Standing = Close } },
				{ Text = "{N.Mother} caught a chill. Doctor {Doctor} is brewing her something bitter.", When = { Standing = Close, Season = { "Autumn", "Winter" } } },
			},
		},

		AskWorries = {
			Label = "Something on your mind?",
			Show = { Standing = Close },
			Trust = 1,
			Next = "WorriesFollow",
			Player = { "Something's on your mind. I can tell.", "You seem troubled, {N}." },
			Replies = {
				{ Text = "I borrowed from {Lender} after the bad harvest. The interest is eating us alive.", When = { Role = { "Villager" } } },
				{ Text = "{N.Son} wants to leave and become a swordsman. I can't stop him, and I can't bear it.", When = { Role = { "Villager" } } },
				{ Text = "If the tax goes up again, I don't know how we'll eat this winter.", When = { Role = { "Villager" } } },
				{ Text = "My wife coughs at night. Doctor {Doctor} says it's nothing. I don't believe him.", When = { Role = { "Villager" } } },
				{ Text = "The bandits at the pass outnumber us. If they come, we won't hold.", When = { Role = { "Guard" } } },
				{ Text = "The magistrate hasn't paid us in two months. Some of the men are talking.", When = { Role = { "Guard" } } },
			},
		},

		AskSecret = {
			Label = "Tell me something true",
			Show = { Standing = { "Confidant" } },
			Next = "SecretFollow",
			Player = { "Is there anything you've never told anyone?", "You can trust me, {N}." },
			Replies = {
				"Between us... Headman {Headman} keeps two ledgers. One for the magistrate, one for himself.",
				"I saw the magistrate's men bury something by the river at night. I never went back to look.",
				"{Someone} isn't who he says he is. He came here ten years ago with a sword and no name.",
				"When I was young, I ran from my lord's service. If anyone found out, they'd take my head.",
				"{Okami} at the teahouse feeds the ronin by the shrine. If the guards knew...",
			},
		},

		-- Follow-ups
		OfferWorkHelp = {
			Label = "Offer a hand",
			Mood = 8,
			Trust = 2,
			Next = "Chat",
			Player = { "Need a hand with that?", "I could help, if you like." },
			Replies = {
				{ Text = "Kind of you, but I manage. Been doing it all my life.", When = { Standing = Strangers } },
				{ Text = "Ha! Come by {N.Workplace} at dawn, then. Bring strong arms.", When = { Standing = Known } },
				{ Text = "A swordsman doing honest work? Now that I'd like to see.", When = { Standing = Known } },
			},
		},

		MockWork = {
			Label = "Tease",
			Trust = -4,
			Mood = -8,
			Stress = 15,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Sounds boring.", "That's it? I'd go mad." },
			Replies = {
				"Easy for you to say, with your fancy swords.",
				"Someone has to feed fools like you.",
				{ Text = "Ha! Says the one with no work at all, {P}.", When = { Standing = Close } },
			},
		},

		WishWell = {
			Label = "Wish them well",
			Mood = 10,
			Trust = 2,
			Next = "Chat",
			Player = { "Give them my best.", "May the kami watch over them." },
			Replies = { "That's kind of you. I'll tell them.", "Thank you. Truly.", "Ha, you're alright, you know that?" },
		},

		MockFamily = {
			Label = "Make a joke",
			Trust = -10,
			Mood = -15,
			Stress = 25,
			Next = "Tense",
			Player = { "Sounds like a family of fools.", "Your wife could do better." },
			Replies = { "Say that again about my family. I dare you.", "Leave my family out of your mouth!" },
		},

		Reassure = {
			Label = "Reassure",
			Mood = 10,
			Trust = 2,
			Next = "Chat",
			Player = { "It'll work out. It always does.", "You're stronger than you think, {N}." },
			Replies = { "...I hope you're right.", "Thank you, {P}. I needed to hear that.", "Ha. Easy to say. But thank you." },
		},

		KeepSecret = {
			Label = "Your secret's safe",
			Mood = 10,
			Next = "Chat",
			Player = { "Your secret's safe with me.", "I won't tell a soul." },
			Replies = { "I know. That's why I told you.", "Good. Not a word, {P}." },
		},

		-- The village
		AskNews = {
			Label = "Any news?",
			Next = "NewsFollow",
			Player = { "Heard anything interesting?", "What's the talk of the village?" },
			Replies = {
				"Bandits were seen near the mountain pass. Nobody travels alone now.",
				"There's a ronin sleeping by the old shrine. Keeps to himself, but still...",
				"Magistrate {Magistrate} wants to raise the rice tax again.",
				"A kabuki troupe might pass through soon. The whole village is excited.",
				"{Someone} swears he found a gold coin in the river. He's been drunk for three days.",
				"The lord's procession comes down the highway soon. Everyone on their knees.",
				{ Text = "Lights moving in the rice fields at night. Fox fire, the old folk say.", When = { Season = { "Spring", "Summer", "Autumn" } } },
				{ Text = "The snow buried {Someone}'s woodshed. We dug for hours.", When = { Weather = { "Snow" } } },
				{ Text = "News? You're the news. People are talking about you.", When = { Wanted = true } },
				{ Text = "People talk about you, you know. Not kindly.", When = { Heard = "Bad" } },
			},
		},

		AskMore = {
			Label = "Tell me more",
			Next = "Chat",
			Player = { "Tell me more.", "And then?" },
			Replies = {
				{ Text = "That's all I'd tell a stranger.", When = { Standing = Strangers } },
				{ Text = "They say the bandits hide in the bamboo north of the village.", When = { Standing = Known } },
				{ Text = "Headman {Headman} is meeting the magistrate about the tax. Pray for us.", When = { Standing = Known } },
				{ Text = "{Woman} at the bathhouse knows more. She knows everything, that one.", When = { Standing = Known } },
			},
		},

		PromiseHelp = {
			Label = "I'll handle it",
			Mood = 6,
			Next = "Chat",
			Player = { "Maybe I'll look into it.", "Leave it to me." },
			Replies = {
				"You? ...Well, someone has to.",
				"Be careful. The last brave one came back on a door.",
				{ Text = "I believe you would, {P}.", When = { Standing = Close } },
			},
		},

		AskPlace = {
			Label = "About {Village}",
			Next = "VillageFollow",
			Player = { "What's {Village} like?", "Lived here long?" },
			Replies = {
				"{Village}? Small, but honest. Headman {Headman} keeps things running.",
				"Quiet place. Rice, festivals, and too much gossip.",
				{ Text = "All my life. My father, his father... we're all buried by the temple.", When = { Standing = Known } },
			},
		},

		AskHeadman = {
			Label = "The headman",
			Next = "VillageFollow",
			Player = { "What about the headman?" },
			Replies = {
				"Headman {Headman}? Rich, stubborn, but fair. Mostly.",
				"He speaks for us to the magistrate. Not an easy job.",
			},
		},

		AskTemple = {
			Label = "The temple",
			Next = "VillageFollow",
			Player = { "And the temple?" },
			Replies = {
				"Priest {Priest}. He teaches the children to read and the adults to behave.",
				"The bell at dawn wakes the whole village. Some love it. Some don't.",
			},
		},

		AskTeahouse = {
			Label = "The teahouse",
			Next = "VillageFollow",
			Player = { "Where can I get something to eat?" },
			Replies = {
				"{Okami}'s teahouse, by the main road. Her chestnut dango are famous.",
				{ Text = "Get a hot bowl of soba at the teahouse. It'll warm your bones.", When = { Season = { "Winter" } } },
			},
		},

		-- Guards
		AskTrouble = {
			Label = "Any trouble?",
			Trust = 1,
			Next = "TroubleFollow",
			Player = { "Any trouble around here?", "Quiet day?" },
			Replies = {
				{ Text = "Nothing that concerns you.", When = { Standing = Strangers }, Next = "Chat" },
				{ Text = "Quiet, mostly. A drunk or two. Bandits near the pass.", When = { Standing = Known } },
				{ Text = "Someone's been stealing chickens. Not exactly a duel to the death.", When = { Standing = Known } },
				{ Text = "Trouble? You're looking at it.", When = { Attitude = Upset }, Next = "Tense" },
				{ Text = "Night's when the trouble comes. Keep your eyes open.", When = { Time = { "Evening", "Night" } } },
			},
		},

		AskBandits = {
			Label = "Bandits?",
			Next = "TroubleFollow",
			Player = { "Tell me about the bandits." },
			Replies = {
				"They camp in the hills. If you go, go armed, and come back alive.",
				"Ronin, deserters, farmers who gave up. Dangerous, all of them.",
			},
		},

		OfferGuardHelp = {
			Label = "Offer help",
			Mood = 6,
			Next = "Chat",
			Player = { "Need a hand with them?" },
			Replies = {
				"Kill a few bandits and the magistrate might even pay you. Might.",
				"Brave or foolish. In my experience, there's no difference.",
			},
		},

		AskRules = {
			Label = "The rules here?",
			Show = { Standing = Strangers },
			Next = "RulesFollow",
			Player = { "What are the rules here?", "Anything I shouldn't do?" },
			Replies = {
				"Keep your blade sheathed, don't start fights, and don't bother the villagers.",
				"And don't stare at the guards. It makes us nervous.",
			},
		},

		AskNight = {
			Label = "At night?",
			Next = "RulesFollow",
			Player = { "Is it safe at night?" },
			Replies = { "Honest folk are home after dark.", "Stay on the lit streets. Bandits like shadows." },
		},

		AskSword = {
			Label = "Carrying swords?",
			Next = "RulesFollow",
			Player = { "Can I carry my sword here?" },
			Replies = { "Carry it, fine. Draw it, and we'll have a problem." },
		},

		PraiseWatch = {
			Label = "Praise the watch",
			Show = { Standing = Strangers },
			Trust = 2,
			Mood = 8,
			Next = "Chat",
			Player = { "The village feels safe with you around.", "Thankless job, but someone has to." },
			Replies = { "Hmph. Flattery won't get you out of trouble. ...But thanks.", "Someone noticed. Finally." },
		},

		-- Favors
		OfferHelp = {
			Label = "Need anything?",
			Show = { Standing = Known, Favor = { "None" } },
			Action = "AskFavor",
			Player = { "Anything I can do for you?", "Need a hand with anything?" },
			Replies = { "Not right now. Kind of you to ask, though." },
		},

		AcceptFavor = {
			Label = "I'll do it",
			Action = "AcceptFavor",
			Mood = 5,
			Player = { "Consider it done.", "I'll find him." },
			Replies = { "Thank you. Tell him {N} sent you.", "You're a good sort. Off you go." },
		},

		DeclineFavor = {
			Label = "Not now",
			Next = "Chat",
			Player = { "Sorry, not right now." },
			Replies = { "No matter. Another time.", "Mm. I'll ask someone else." },
		},

		FavorWhere = {
			Label = "Where's {T} again?",
			Show = { Favor = { "Active" } },
			Action = "FavorWhere",
			Next = "Chat",
			Player = { "Remind me, where was {T}?" },
			Replies = { "..." },
		},

		FavorDone = {
			Label = "It's done",
			Show = { Favor = { "Delivered" } },
			Action = "CompleteFavor",
			Next = "Chat",
			Player = { "I told {T}.", "Your message got to {T}." },
			Replies = {
				"You did? Thank you, {P}. I owe you one.",
				"Good, good. You've been a real help.",
				{ Text = "Again you come through. You're a true friend, {P}.", When = { Standing = Close } },
			},
		},

		FavorFailed = {
			Label = "About {T}...",
			Show = { Favor = { "Failed" } },
			Action = "FavorFailed",
			Next = "Chat",
			Player = { "I couldn't find {T}. I heard... he's gone." },
			Replies = { "Gone? ...Gods. Thank you for telling me.", "No... Thank you for trying." },
		},

		Deliver = {
			Label = "Message from {Giver}",
			Show = { Carrying = true },
			Action = "Deliver",
			Next = "Chat",
			Player = { "..." },
			Replies = { "..." },
		},

		-- Answers to what the NPC just asked
		BusinessPassing = {
			Label = "Just passing through",
			Next = "Chat",
			Player = { "Just passing through.", "On my way somewhere else." },
			Replies = {
				{ Text = "Then pass quietly.", When = { Role = { "Guard" } } },
				{ Text = "Mind the road north. Bandits.", When = { Role = { "Guard" } } },
				{ Text = "Safe travels, then. {Village} is a quiet place. Keep it that way.", When = { Role = { "Villager" } } },
				{ Text = "Ah. Stop by the teahouse before you go. {Okami} makes good dango.", When = { Role = { "Villager" } } },
			},
		},

		BusinessWork = {
			Label = "Looking for work",
			Trust = 1,
			Next = "Chat",
			Player = { "I'm looking for work.", "Know anyone who needs a hand?" },
			Replies = {
				{ Text = "The magistrate pays for bandit heads. Honest work, if you live.", When = { Role = { "Guard" } } },
				{ Text = "Work? Ask {Someone}. He always needs strong arms.", When = { Role = { "Villager" } } },
				{ Text = "Hm. Get to know folk around here first. Nobody hires a stranger.", When = { Role = { "Villager" }, Standing = Strangers } },
			},
		},

		BusinessLooking = {
			Label = "Just looking around",
			Next = "Chat",
			Player = { "Just looking around.", "Nothing. Just curious." },
			Replies = {
				{ Text = "Look all you like. Just don't touch.", When = { Role = { "Villager" } } },
				{ Text = "Look, then. I'll be looking at you.", When = { Role = { "Guard" } } },
			},
		},

		BusinessRude = {
			Label = "None of your business",
			Trust = -4,
			Mood = -8,
			Stress = 20,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "None of your business.", "Why do you care?" },
			Replies = {
				{ Text = "Well! Excuse me for asking.", When = { Role = { "Villager" } } },
				{ Text = "Everything in {Village} is my business.", When = { Role = { "Guard" } } },
				{ Text = "Careful. I asked nicely once.", When = { Role = { "Guard" } } },
			},
		},

		Evasive = {
			Label = "Nobody important",
			Trust = -1,
			Next = "Chat",
			Player = { "Nobody important.", "Just a traveler. Names don't matter." },
			Replies = {
				{ Text = "Hm. Keep your secrets, then.", When = { Role = { "Villager" } } },
				{ Text = "Nobody, hm? I'll be watching 'nobody'.", When = { Role = { "Guard" } } },
			},
		},

		DenyRumors = {
			Label = "It isn't true",
			Trust = 1,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Whatever you heard, it isn't true.", "People talk. Don't believe all of it." },
			Replies = { "We'll see.", "Mm. People don't usually make such things up.", "Prove it, then." },
		},

		JustTalk = {
			Label = "Only to talk",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I only want to talk.", "Nothing. Just a word." },
			Replies = {
				"Talk, then. But keep your hands where I can see them.",
				"...Fine. Make it quick.",
			},
		},

		ApologizeHurt = {
			Label = "I'm sorry I hurt you",
			Trust = 3,
			Mood = 10,
			Stress = -40,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'm sorry I hurt you. I was wrong.", "About that... I'm sorry. It shouldn't have happened." },
			Replies = {
				{ Text = "...I won't forget it. But... fine.", When = { Attitude = Calm } },
				{ Text = "Sorry doesn't heal bruises.", When = { Attitude = Upset } },
				{ Text = "Sorry doesn't heal bruises. Leave me be.", When = { Standing = { "Hated" } }, Next = "Tense" },
			},
		},

		ShrugHurt = {
			Label = "You had it coming",
			Trust = -8,
			Mood = -20,
			Stress = 40,
			Next = "Tense",
			Player = { "You had it coming.", "Maybe next time you'll stay out of my way." },
			Replies = { "Get away from me!", "You... you're a monster!", "Guards should hear about you." },
		},

		NotHere = {
			Label = "I mean no harm",
			Mood = 5,
			Stress = -20,
			Next = "Chat",
			Player = { "Easy. I'm not here to hurt anyone.", "Calm down. I won't do anything." },
			Replies = {
				{ Text = "...Then please, just go.", When = { Standing = Strangers }, Next = "End" },
				{ Text = "I-if you say so...", When = { Standing = Known } },
			},
		},

		Scare = {
			Label = "Boo!",
			Reason = "Threaten",
			Trust = -6,
			Mood = -20,
			Stress = 60,
			Player = { "Boo!", "Run along, before I change my mind." },
			Replies = {
				{ Text = "AAAH! Guards! Guards!", When = { Role = { "Villager" }, Nature = { "Coward" } }, Then = "Threatened" },
				{ Text = "Eep! ...", When = { Role = { "Villager" }, Nature = { "Timid" } }, Then = "Threatened" },
				{ Text = "S-sorry! I'll get out of your way!", When = { Role = { "Villager" }, Nature = { "Meek" } }, Then = "Threatened" },
				{ Text = "How childish. Wait till the others hear about you.", When = { Role = { "Villager" }, Nature = { "Gossip" } }, Then = "Threatened" },
				{ Text = "Boo yourself. Want a kick to go with it?", When = { Role = { "Villager" }, Nature = { "Brave" } }, Then = "Threatened" },
				{ Text = "Was that supposed to scare me?", When = { Role = { "Villager" }, Nature = { "Proud" } } },
				{ Text = "...Are you finished?", When = { Role = { "Villager" }, Nature = { "Stoic" } } },
				{ Text = "Mind yourself.", When = { Role = { "Guard" } } },
			},
		},

		-- The watch. The guard's side of each exchange comes from NpcJusticeService.
		DisputeBlame = {
			Label = "He started it",
			Action = "Justice",
			Answer = "Blame",
			Player = {
				{ Text = "He kicked me first! I didn't do anything!", When = { Case = { "Dispute" } } },
				{ Text = "He's making it up, officer. I barely said a word to him.", When = { Case = { "Reported" } } },
				"He's lying. I was minding my own business.",
			},
			Replies = { "..." },
		},

		DisputeSorry = {
			Label = "Apologize",
			Action = "Justice",
			Answer = "Sorry",
			Player = { "I'm sorry, officer. It won't happen again.", "My fault. I'll leave him be." },
			Replies = { "..." },
		},

		DisputeDefy = {
			Label = "Mind your business",
			Action = "Justice",
			Answer = "Defy",
			Player = { "Mind your own business.", "Stay out of this, guard." },
			Replies = { "..." },
		},

		CaseLie = {
			Label = "Lie: it wasn't me",
			Action = "Justice",
			Answer = "Lie",
			Player = {
				{ Text = "You've got the wrong man. I just got here.", When = { Case = { "Wanted" } } },
				{ Text = "Wanted? Me? You must be thinking of someone else.", When = { Case = { "Wanted" } } },
				{ Text = "Wasn't me. I don't even know who you mean.", When = { Case = { "Sought" } } },
				{ Text = "Me? I've been at the teahouse all day.", When = { Case = { "Sought" } } },
				{ Text = "Ran? You must mean someone else.", When = { Case = { "Fled" } } },
			},
			Replies = { "..." },
		},

		CaseExcuse = {
			Label = "Make an excuse",
			Action = "Justice",
			Answer = "Excuse",
			Player = {
				{ Text = "They attacked me first. I only defended myself.", When = { Case = { "Wanted" } } },
				{ Text = "It was a misunderstanding. I never meant for anyone to get hurt.", When = { Case = { "Wanted" } } },
				{ Text = "He came at me first. I only finished it.", When = { Case = { "Sought" } } },
				{ Text = "He drew on me. What was I supposed to do, let him?", When = { Case = { "Sought" } } },
				{ Text = "I panicked. I didn't mean to run.", When = { Case = { "Fled" } } },
				{ Text = "I thought you were after someone else.", When = { Case = { "Fled" } } },
			},
			Replies = { "..." },
		},

		CaseConfess = {
			Label = "Confess",
			Action = "Justice",
			Answer = "Confess",
			Player = {
				{ Text = "...Yes. It was me. I regret it.", When = { Case = { "Wanted" } } },
				{ Text = "Yes, it was me. I shouldn't have mocked him.", When = { Case = { "Sought" } } },
				{ Text = "It was me. I'm not proud of it.", When = { Case = { "Sought" } } },
				{ Text = "Yes. I ran. I'm sorry.", When = { Case = { "Fled" } } },
			},
			Replies = { "..." },
		},

		CaseDefy = {
			Label = "Defy",
			Action = "Justice",
			Answer = "Defy",
			Player = {
				{ Text = "And what if I am?", When = { Case = { "Wanted" } } },
				{ Text = "What of it?", When = { Case = { "Sought" } } },
				{ Text = "He had it coming.", When = { Case = { "Sought" } } },
				{ Text = "I'll run whenever I please.", When = { Case = { "Fled" } } },
			},
			Replies = { "..." },
		},

		CaughtSorry = {
			Label = "Alright, I'm sorry",
			Action = "Justice",
			Answer = "Apologize",
			Player = { "Alright, alright! I'm sorry.", "Fine, fine. I give up. I'm sorry." },
			Replies = { "..." },
		},

		CaughtExplain = {
			Label = "Explain yourself",
			Action = "Justice",
			Answer = "Explain",
			Player = {
				{ Text = "He kicked me first! I only ran because you'd never believe me!", When = { Case = { "Dispute" } } },
				{ Text = "He's making it all up! I only ran because you'd never believe me!", When = { Case = { "Reported" } } },
				{ Text = "I panicked, that's all. I didn't do anything wrong.", When = { Case = { "Fled", "Sought" } } },
			},
			Replies = { "..." },
		},

		CaughtInsult = {
			Label = "Insult him",
			Action = "Justice",
			Answer = "Insult",
			Player = { "Get your hands off me, dog!", "Kick me again and see what happens.", "You call that a kick?" },
			Replies = { "..." },
		},

		-- Said to the one the guard has the player apologize to; it answers for itself.
		AmendsSorry = {
			Label = "Apologize",
			Action = "Justice",
			Answer = "Apologize",
			Player = {
				"I'm sorry. I was wrong.",
				"I owe you an apology. It won't happen again.",
				{ Text = "Forgive me, {N}. It won't happen again.", When = { Met = true } },
			},
			Replies = {
				{ Text = "...Alright. Apology accepted.", When = { Role = { "Villager" } } },
				{ Text = "Hmph. Fine. Just leave me be from now on.", When = { Role = { "Villager" } } },
				{ Text = "I accept it because the guard is watching. Not because I believe you.", When = { Standing = { "Hated" } } },
				{ Text = "...Fine. But I'll be watching you.", When = { Role = { "Guard" } } },
				{ Text = "Took you long enough. Now get out of my sight.", When = { Role = { "Guard" } } },
			},
		},

		AmendsMumble = {
			Label = "Mumble an apology",
			Action = "Justice",
			Answer = "Mumble",
			Player = { "...Sorry, I guess.", "Yeah, yeah. Sorry." },
			Replies = { "That's it? ...Hmph. Fine.", "Was that supposed to be an apology?" },
		},

		AmendsInsult = {
			Label = "Insult them",
			Action = "Justice",
			Answer = "Insult",
			Player = {
				{ Text = "Sorry you're such a crybaby, maybe.", When = { Role = { "Villager" } } },
				{ Text = "Apologize? To this sniveling wretch?", When = { Role = { "Villager" } } },
				{ Text = "I'd rather kiss a horse than say sorry to you.", When = { Role = { "Guard" } } },
			},
			Replies = {
				{ Text = "You hear that, officer?! You hear how he talks?", When = { Role = { "Villager" } } },
				{ Text = "Did... did he just say that? In front of you?", When = { Role = { "Villager" } } },
				{ Text = "You're making this so much worse for yourself.", When = { Role = { "Guard" } } },
			},
		},

		RecogDeny = {
			Label = "Deny it",
			Action = "Justice",
			Answer = "Lie",
			Player = {
				"Me? No, you must be thinking of someone else.",
				"First time in this village, officer.",
				"I get that a lot. Common face.",
			},
			Replies = { "..." },
		},

		RecogAdmit = {
			Label = "Admit it",
			Action = "Justice",
			Answer = "Confess",
			Player = {
				"...Yeah. That was me. Sorry for running.",
				"You've got a good memory. It was me.",
				"I panicked back then. I'm sorry.",
			},
			Replies = { "..." },
		},

		RecogDefy = {
			Label = "Tell him off",
			Action = "Justice",
			Answer = "Defy",
			Player = {
				"So what if you do? Got a problem?",
				"Know me or not, it's none of your business.",
			},
			Replies = { "..." },
		},

		AsideSorry = {
			Label = "Apologize to them",
			Action = "Justice",
			Answer = "Apologize",
			Player = {
				"Look... I'm sorry. I shouldn't have done that.",
				"Forget the guard. I'm sorry, really.",
				{ Text = "{N}, I'm sorry. I was out of line.", When = { Met = true } },
			},
			Replies = {
				"...Oh. Well. Apology accepted, I suppose.",
				"Hmph. At least you said it to my face.",
				{ Text = "Fine. But don't think I'll forget.", When = { Standing = { "Disliked", "Hated" } } },
			},
		},

		AsideThreaten = {
			Label = "Threaten them",
			Action = "Justice",
			Answer = "Threaten",
			Player = {
				"You'll pay for this, snitch.",
				"Keep talking and see what happens after he leaves.",
				"Running to the guards? Real brave.",
			},
			Replies = {
				"Officer! You heard that!",
				"D-did you hear him? He's threatening me!",
				"Th-that's exactly what I mean, officer!",
			},
		},

		AsidePlead = {
			Label = "Plead with the guard",
			Action = "Justice",
			Answer = "Plead",
			Player = {
				"Officer, is this really necessary?",
				"Come on. Can't we just forget about it?",
				"You can't be serious. Over this?",
			},
			Replies = { "..." },
		},

		AsideInsultGuard = {
			Label = "Insult the guard",
			Action = "Justice",
			Answer = "Insult",
			Player = {
				"Don't you have real criminals to chase?",
				"You enjoy this, don't you? Playing nanny.",
				"Some officer. Babysitting grudges.",
			},
			Replies = { "..." },
		},

		AsideNothing = {
			Label = "Nothing",
			Next = "End",
			Player = { "...Nothing.", "Never mind." },
			Replies = { "Then don't waste my time.", "Hmph." },
		},

		RedoSorry = {
			Label = "Apologize properly",
			Action = "Justice",
			Answer = "Apologize",
			Player = {
				{ Text = "...Fine. I'm sorry, {N}. Truly. It won't happen again.", When = { Prompt = { "GuardRedoStern" } } },
				{ Text = "Alright, alright. I'm sorry, {N}. I mean it.", When = { Prompt = { "GuardRedoMock" } } },
				{ Text = "Understood. {N}, I apologize. Sincerely.", When = { Prompt = { "GuardWarnsMouth", "GuardRedoLastChance" } } },
				"I'm sorry. Properly this time. I was wrong.",
			},
			Replies = {
				"...That's better. Apology accepted.",
				"Hmph. Was that so hard? Fine. I accept.",
				{ Text = "I'll take it. But I won't forget.", When = { Standing = { "Disliked", "Hated" } } },
			},
		},

		RedoMumble = {
			Label = "Mumble again",
			Action = "Justice",
			Answer = "Mumble",
			Player = {
				"I said I'm sorry. Happy now?",
				"Sorry. There. Can I go?",
				{ Text = "Soooorry, {N}. Is that proper enough?", When = { Prompt = { "GuardRedoMock" } } },
			},
			Replies = {
				"Officer, he's mocking me!",
				"He doesn't mean a word of it.",
				"...Unbelievable.",
			},
		},

		RedoTalkBack = {
			Label = "Talk back to the guard",
			Action = "Justice",
			Answer = "TalkBack",
			Player = {
				{ Text = "You're not my father, officer. I apologized.", When = { Prompt = { "GuardRedoStern" } } },
				{ Text = "Funny. Do they pay you extra for the jokes?", When = { Prompt = { "GuardRedoMock" } } },
				{ Text = "Or what? You'll kick me again?", When = { Prompt = { "GuardWarnsMouth" } } },
				{ Text = "Last chance? You sound like my mother.", When = { Prompt = { "GuardRedoLastChance" } } },
				"Mind your own business, officer.",
			},
			Replies = {
				"Hah. Now you've done it.",
				"Talking back to the watch... are you mad?",
				"...I'll just stand over here.",
			},
		},

		RedoRefuse = {
			Label = "Refuse",
			Action = "Justice",
			Answer = "Refuse",
			Player = { "No. I've said all I'm going to say.", "Forget it. I'm done apologizing." },
			Replies = { "See, officer? Rotten to the core.", "I knew it." },
		},

		AmendsRefuse = {
			Label = "Refuse",
			Action = "Justice",
			Answer = "Refuse",
			Player = {
				{ Text = "I'm not apologizing to him.", When = { Role = { "Villager" } } },
				{ Text = "I won't apologize. Not to you.", When = { Role = { "Guard" } } },
			},
			Replies = {
				{ Text = "See? Rotten to the core.", When = { Role = { "Villager" } } },
				{ Text = "Then you'll learn some manners.", When = { Role = { "Guard" } } },
			},
		},

		-- Someone lying beaten on the ground. Another player can't answer.
		Gloat = {
			Label = "I warned you",
			Action = "Gloat",
			Player = {
				"I warned you.",
				"Told you not to mess with me.",
				"Should've walked away.",
				{ Text = "Next time, stay out of my way.", When = { Beaten = true } },
			},
			Replies = {
				{ Text = "P-please... no more...", When = { Role = { "Villager" } } },
				{ Text = "This... isn't over...", When = { Role = { "Guard" } } },
				{ Text = "Enjoy it... while it lasts...", When = { Role = { "Guard" } } },
				{ Text = "Tch... finish it, then...", When = { Role = { "Fighter" } } },
			},
		},

		Humiliate = {
			Label = "Humiliate",
			Action = "Humiliate",
			Player = {
				"Look at you. Crawling in the dirt like a worm.",
				"Pathetic.",
				{ Text = "Some guard. My grandmother kicks harder.", When = { Role = { "Guard" } } },
				{ Text = "So this is the famous {Village} watch?", When = { Role = { "Guard" } } },
				{ Text = "Stay down there, where you belong.", When = { Role = { "Villager", "Fighter", "Player" } } },
			},
			Replies = {
				{ Text = "Why... why are you doing this...", When = { Role = { "Villager" } } },
				{ Text = "You'll pay for this... I swear it...", When = { Role = { "Guard" } } },
				{ Text = "Laugh while you can...", When = { Role = { "Fighter" } } },
			},
		},

		SorryDowned = {
			Label = "Sorry about that",
			Action = "SorryDowned",
			Player = {
				{ Text = "Sorry about that. You didn't give me a choice.", When = { Beaten = true } },
				{ Text = "I didn't want it to come to this.", When = { Beaten = true } },
				{ Text = "Hang in there. You'll be alright.", When = { Beaten = false } },
			},
			Replies = {
				{ Text = "...Just... go away.", When = { Role = { "Villager" }, Beaten = true } },
				{ Text = "...Thank you. I'll be fine.", When = { Role = { "Villager" }, Beaten = false } },
				{ Text = "...Hmph. At least you have some honor.", When = { Role = { "Guard" } } },
				{ Text = "...Strange one, you are.", When = { Role = { "Fighter" } } },
			},
		},

		StayDown = {
			Label = "Stay down",
			Player = { "Stay down.", "Rest a while." },
			Replies = {
				{ Text = "Ugh...", When = { Role = { "Villager" } } },
				{ Text = "...You'll regret this.", When = { Role = { "Guard" } } },
				{ Text = "...", When = { Role = { "Fighter" } } },
			},
		},
	},

	Errands = {
		{
			Ask = "Could you tell {T} the tools he lent me are ready? He's the {T.Job}. Last I saw him he was {Direction} of here.",
			Tell = "{Giver} says the tools you lent him are ready.",
			Answer = "Finally! Thank you, stranger.",
		},
		{
			Ask = "Would you find {T}, the {T.Job}, and tell him I'm buying at the teahouse tonight? He was {Direction} of here, last I saw.",
			Tell = "{Giver} says he's buying at the teahouse tonight.",
			Answer = "He's buying? Must be a miracle. Tell him I'll be there.",
		},
		{
			Ask = "{T} still owes me for the sake. Remind him, would you? The {T.Job}. He went {Direction} of here.",
			Tell = "{Giver} says you still owe him for the sake.",
			Answer = "Tch. Tell him I'll pay after the harvest.",
		},
		{
			Ask = "Ask {T} if his mother is feeling better, would you? I can't leave my work. He's the {T.Job}, somewhere {Direction} of here.",
			Tell = "{Giver} asks if your mother is feeling better.",
			Answer = "She is, thank the kami. That was kind of him.",
		},
		{
			Ask = "Warn {T} the river's too high to take the low path home. He's a {T.Job}; he was {Direction} of here.",
			Tell = "{Giver} says the river's too high. Don't take the low path home.",
			Answer = "Good to know. I owe him one.",
		},
		{
			Ask = "Tell {T} I need a hand at {N.Workplace} at dawn tomorrow. He's the {T.Job}, last seen {Direction} of here.",
			Tell = "{Giver} needs a hand at dawn tomorrow.",
			Answer = "Again? ...Fine. Tell him I'll be there.",
		},
	},
}

return Dialogue
