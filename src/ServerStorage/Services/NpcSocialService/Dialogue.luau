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
-- (Dispute, Questioned, Archer, Caught) or someone they must apologize to (Amends), see NpcJusticeService;
-- and anyone lying beaten on the ground (Downed). Their options answer with Action "Justice" and an
-- Answer for NpcJusticeService, which says what the guard replies and what happens next.
--
-- Trust is earned slowly (NpcMemoryService): small talk adds at most a little per conversation and
-- stops at an acquaintance; becoming a friend takes favors and choices that matter (an option's Bond).
-- A stranger still talks about their trade, their family and their day and takes help; an
-- acquaintance shares their worries, a friend their secrets.
--
-- More of the dialogue lives in NpcSocialService/Scenes, one Pack per theme: its own nodes and
-- options, Openers (scenes the NPC starts when the player walks up) and Inject (its options added to
-- the nodes here).
--
-- A line or option can carry When, and is only used when it fits:
--   Role      "Villager" or "Guard"
--   Job       the NPC's trade, as in NpcChatterService/Folk ("rice farmer", "guard"...)
--   Attitude  how it feels right now: "Friendly", "Neutral", "Annoyed" or "Angry"
--   Standing  how well it knows the player: "Hated", "Disliked", "Stranger", "Acquaintance",
--             "Friend" or "Confidant"
--   Met       true once they told each other their names
--   Recall    how well it remembers the player from other talks: "None", "Vague" or "Clear"
--   Heard     "Good" or "Bad": what other villagers told it about the player
--   Hurt      true if the player ever struck it
--   Favor     the errand it gave the player: "None", "Active", "Delivered" or "Failed"
--   Carrying  true if the player carries a message for it from someone else
--   Wanted    true or false: whether the player is wanted (Bounted)
--   Case      what the watch has on the player: "Dispute", "Sought", "Fled", "Wanted" or "None"
--   Beaten    true if the player is the one who knocked it down
--   Weather, Season, Time   as in NpcSpeechService lines
--   Gender    the NPC's: "Male" or "Female"
--   Flag/NoFlag   a flag the NPC holds (or not) about the player, set by an option's or reply's Sets
--
-- Lines can mention the NPC as {N}, {N.Job}, {N.Workplace}, {N.Father}, {N.Mother}, {N.Spouse},
-- {N.SpouseWord}, {N.He}/{N.His}/{N.HeCap}..., {N.Son}, {N.Daughter}, {N.Brother}, {N.Sister}; the player as {P}; the village people {Headman},
-- {Priest}, {Doctor}, {Magistrate}, {Lender}, {Okami}; a neighbour {Someone} or {Woman}; {Village};
-- for its errand {T} (who the message is for), {T.Job} and {Direction}; for a message the player
-- brings it, {Giver}; and another villager it knows, the same for the whole talk, {Neighbor} (with
-- {Neighbor.Job}, {Neighbor.He}, {Neighbor.His}...). Role is also "Player" for another player and "Fighter" for anyone else that
-- fights, for those lying on the ground.
export type Condition = {
	Role: { string }?,
	Job: { string }?,
	Attitude: { string }?,
	Standing: { string }?,
	Met: boolean?,
	-- How well it remembers talking with the player: "None" (never did), "Vague" or "Clear".
	Recall: { string }?,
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
	-- Something the NPC remembers about the player (NpcMemoryService:SetFlag), or doesn't.
	Flag: string?,
	NoFlag: string?,
	-- Whether it already told the player about something ("FactWorry", "OpinionHeadman"...).
	Told: string?,
	Untold: string?,
	-- What the village thinks of the player (VillageStandingService): "Revered", "Respected",
	-- "Unknown", "Distrusted" or "Infamous".
	Repute: { string }?,
	Gender: { string }?,
}

-- Opens a case of that kind with NpcJusticeService (a guard asking whether the player is wanted).
-- Then ends the talk with the NPC doing something: "Threatened" sends a villager to the guards, "Duel" has
-- a ronin wait for the player to draw, "Attacks" has it draw first, and "Leaves" has one camping by the
-- village go (RoninCampService). "GoesFishing" sets out for the pier with the player, and "StopsFishing"
-- ends that trip (NpcFishingTripService). "GoesHome" has the player take it back home (NpcRideHomeService).
-- More: lines the NPC goes on to say after Text, one bubble each. Sets: flags it then holds about the
-- player ("Name" for good, "Name@600" for 600 seconds).
export type Entry = string | {
	Text: string,
	When: Condition?,
	Next: string?,
	Opens: string?,
	Then: string?,
	More: { string }?,
	Sets: { string }?,
}

export type Option = {
	Label: string,
	Show: Condition?,
	Player: { Entry },
	-- What the player does as they say it (NpcSpeechService:Gesture), when the line itself doesn't tell.
	Gesture: string?,
	Replies: { Entry },
	Next: string?,
	NextWhenUpset: string?,
	-- Instead of Next while they haven't told each other their names.
	NextUnmet: string?,
	-- Small talk trust: positive amounts are capped (see NpcMemoryService), negative ones are not.
	Trust: number?,
	Mood: number?,
	Stress: number?,
	-- An apology: if the NPC is calm once it answered, it forgives whatever the player did to it.
	Mends: boolean?,
	Action: string?,
	-- For Action "CampPlea": what the player puts to the ronin (RoninCampService.Plea).
	Plea: string?,
	-- For Action "Justice": the player's answer.
	Answer: string?,
	-- What the Stress counts as for NpcTemperService: "Insult" (the default) or "Threaten", which
	-- makes a villager likelier to run to a guard than to kick.
	Reason: string?,
	-- Only opens the Next menu: nothing is said and it costs no turn.
	Menu: boolean?,
	-- Hidden once the NPC told the player about this (NpcMemoryService:WasTold).
	Once: string?,
	-- Shown only when the talk has it: "Coin" (Cost Tetsu), or about the topic just told,
	-- "TopicMore", "TopicWhere", "TopicWho" (the rumor's details) or "TopicHook" (a way to help).
	Needs: string?,
	Cost: number?,
	-- For Action "Fact": "Family", "Worry" or "Secret". For Action "Opinion": a key of Facts.Opinions.
	-- For Action "VisitTalk": "News", "Place" or "About" (NpcRideService:GetVisitLine).
	Fact: string?,
	Topic: string?,
	-- For Action "ReadLetter": the letters the NPC may hand over (kinds of ReceivedLetters) and the node
	-- each leads to once the player has read it.
	Letters: { [string]: string }?,
	-- Only opens the letter read in this talk again: nothing is said and it costs no turn.
	Rereads: boolean?,
	-- For Action "Answer": what the player claims about themselves, "Key=Value".
	Claim: string?,
	-- Replies an action chooses between by name (NpcSocialService), instead of Replies.
	Branches: { [string]: { Entry } }?,
	-- Flags the NPC sets or forgets about the player once it answered ("Name" or "Name@Seconds").
	Sets: { string }?,
	Clears: { string }?,
	-- Trust that counts in full, not capped like small talk: for what really matters to the NPC.
	Bond: number?,
	-- Coin the NPC pays the player; coin the player must have and hands over; an item the NPC gives.
	Pay: number?,
	Spend: number?,
	-- Spend buys something from the NPC, so it costs what RaceTraits says; a gift or a bribe does not.
	Purchase: boolean?,
	Give: { Item: string, Count: number }?,
}

-- Something the NPC starts on its own when the player walks up to it: it says one of Lines and the
-- talk opens on Node. Each opener happens once per NPC and player; Chance (default 1) makes it rarer.
export type Opener = { Id: string, When: Condition?, Lines: { Entry }, Node: string, Chance: number? }

-- More nodes and options from NpcSocialService/Scenes. Inject adds option ids to existing nodes, just
-- before their last option (the way out).
export type Pack = {
	Nodes: { [string]: { string } }?,
	Options: { [string]: Option }?,
	Openers: { Opener }?,
	-- What the NPC says when a talk starts on one of the nodes.
	Greetings: { [string]: { Entry } }?,
	Inject: { [string]: { string } }?,
}

-- Something the NPC asks the player about themselves; Node holds the answers.
export type Question = { Key: string, Role: string?, Node: string, Ask: { Entry } }

-- A message one villager asks the player to carry to another. Ask is how the giver puts it, Tell
-- what the player says to the one it is for, and Answer what that one replies.
export type Errand = { Ask: string, Tell: string, Answer: string }

export type Dialogue = {
	Start: string,
	Nodes: { [string]: { string } },
	Options: { [string]: Option },
	Errands: { Errand },
	Questions: { Question },
	-- What an NPC says in some cases: Lie, when it caught the player lying about themselves; SawIt, asked
	-- who told it something it saw itself.
	-- Swap: giving its name and asking the player's, when it asks a favor of someone it never met.
	-- Camp: a ronin camped by the village, to the player sent to drive it off (RoninCampService).
	-- ErrandCheck: asking how the message it gave the player went; ErrandRecall: what that was.
	Greetings: { Lie: { Entry }, SawIt: { Entry }, Swap: { Entry }, Camp: { Entry }, ErrandCheck: { Entry }, ErrandRecall: { Entry } },
	-- What an NPC may start on its own when the player walks up (more come from Scenes).
	Openers: { Opener },
}

local Upset = { "Annoyed", "Angry" }
local Calm = { "Friendly", "Neutral" }
local Strangers = { "Stranger", "Disliked", "Hated" }
local Known = { "Acquaintance", "Friend", "Confidant" }
local Close = { "Friend", "Confidant" }
-- Anyone not set against the player.
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
-- Lines written for one nature win over lines with no Nature at all (NpcSocialService), so a line
-- meant to stand beside them lists every nature.
local AnyNature = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Daytime = { "Morning", "Day" }
local Late = { "Evening", "Night" }
local Honored = { "Respected", "Revered" }
local Mistrusted = { "Distrusted", "Infamous" }
local Guard = { "Guard" }
local Villager = { "Villager" }
local Ronin = { "Ronin" }
local Shy = { "Coward", "Timid", "Meek" }
local Bold = { "Proud", "Brave" }

local Dialogue: Dialogue = {
	Start = "Start",

	Nodes = {
		-- Errands come first: an errand to report on is what the player walked up for.
		Start = { "Deliver", "FavorDone", "FavorTurnIn", "FavorWhere", "FavorTask", "FavorFailed", "FavorTaskFailed", "Greet", "GestureMenu", "PressMenu", "NeverMind" },
		-- Also where a talk with an NPC already upset with the player starts.
		Tense = { "Apologize", "GestureMenu", "PressMenu", "Goodbye" },
		-- Right after a first greeting, while they don't know each other's name
		Meet = { "Introduce", "TalkMenu", "GestureMenu", "Goodbye" },
		-- It remembers the player only vaguely, and not their name
		Remember = { "RemindName", "RemindGuess", "RemindNever", "Goodbye" },
		FavorOffer = { "AcceptFavor", "DeclineFavor" },
		-- It asks how the favor it asked for went. Only the answers that are true are offered.
		FavorCheckIn = { "FavorDone", "FavorTurnIn", "FavorFailed", "FavorTaskFailed", "FavorNotYet", "FavorRecall", "FavorGiveUp", "FavorAside" },
		-- Talking about a favor that is still to be done
		FavorTask = { "FavorGiveUp", "BackRoot" },
		-- It came to the player for help (VillageEventService).
		HelpRequest = { "HearHelp", "RefuseHelp" },

		-- Answers to what the NPC just asked
		Business = { "BusinessPassing", "BusinessWork", "BusinessLooking", "BusinessRude" },
		WhoAreYou = { "Introduce", "Evasive", "Goodbye" },
		Reputation = { "DenyRumors", "JustTalk", "Goodbye" },
		HurtConfront = { "ApologizeHurt", "ShrugHurt", "DogezaHurt", "Goodbye" },
		Feared = { "NotHere", "Scare", "Goodbye" },
		QOrigin = { "FromWest", "FromCapital", "FromNorth", "FromRefuse" },
		QPurpose = { "ForWork", "ForPassing", "ForBandits", "ForShrine" },
		QLord = { "LordRetainer", "LordRonin", "LordRefuse" },

		-- The four ways a calm talk goes, one per button
		VillagerChat = { "TalkMenu", "GestureMenu", "PressMenu", "Goodbye" },
		-- A ronin takes the villager's nodes wherever it has none of its own.
		RoninChat = { "TalkMenu", "ChallengeRonin", "GestureMenu", "Goodbye" },
		RoninTalk = { "Deliver", "Introduce", "RoninWhyHere", "RoninMaster", "RoninBlade", "AskNews", "PressMenu", "BackRoot" },
		RoninTense = { "Apologize", "ChallengeRonin", "GestureMenu", "PressMenu", "Goodbye" },
		RoninSpar = { "ChallengeRonin", "RoninDecline", "Goodbye" },
		GuardChat = { "TalkMenu", "GestureMenu", "PressMenu", "Goodbye" },
		VillagerTalk = { "Deliver", "FavorDone", "FavorTurnIn", "FavorWhere", "FavorTask", "FavorFailed", "FavorTaskFailed", "Introduce", "TopicPersonal", "AskNews", "TopicVillage", "OfferHelp", "BackRoot" },
		GuardTalk = { "Deliver", "FavorDone", "FavorTurnIn", "FavorWhere", "FavorTask", "FavorFailed", "FavorTaskFailed", "Introduce", "AskTrouble", "AskNews", "AskRules", "TopicGuardPersonal", "PraiseWatch", "OfferHelp", "BackRoot" },
		Gesture = { "Bow", "DeepBow", "Dogeza", "OfferCoin", "ShareSake", "HandOnHilt", "BackRoot" },
		Press = { "Demand", "Antagonize", "Threaten", "BackRoot" },

		Personal = { "AskTrade", "AskWork", "AskHow", "AskFamily", "AskWorries", "AskWorriesSake", "AskWorryAgain", "AskSecret", "Back" },
		WorkFollow = { "HelpTopic", "OfferWorkHelp", "MockWork", "Back" },
		FamilyFollow = { "WishWell", "MockFamily", "Back" },
		WorriesFollow = { "HelpTopic", "Reassure", "Back" },
		SecretFollow = { "KeepSecret", "Back" },

		VillageTalk = { "AskPlace", "AskHeadman", "AskTemple", "AskDoctor", "AskMagistrate", "AskLender", "AskTeahouse", "AskGuardsOpinion", "AskRonin", "Back" },
		NewsFollow = { "AskMore", "AskWhere", "AskWho", "HelpTopic", "AskNewsMore", "Back" },
		OpinionFollow = { "AskHeadman", "AskTemple", "AskMagistrate", "AskLender", "AskRonin", "Back" },

		TroubleFollow = { "AskBandits", "OfferGuardHelp", "Back" },
		RulesFollow = { "AskNight", "AskSword", "Back" },

		-- The watch (NpcJusticeService)
		Dispute = { "DisputeBlame", "DisputeSorry", "DisputeDefy" },
		Questioned = { "CaseLie", "CaseExcuse", "CaseConfess", "CaseDefy" },
		-- Someone was shot, and the player carries a bow or a gun.
		Archer = { "ArcherExcuse", "ArcherLie", "ArcherConfess", "ArcherDefy" },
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

		-- Answering what the NPC just brought up about the player; NpcSocialService opens it.
		React = {
			"ReactMurderDeny", "ReactMurderDeserved", "ReactMurderHush",
			"ReactAssaultProvoked", "ReactAssaultSorry", "ReactAssaultDeny",
			"ReactKickProud", "ReactKickSorry", "ReactKickSource",
			"ReactDuelWonFair", "ReactDuelWonSource", "ReactDuelWonDare",
			"ReactDuelLostFair", "ReactDuelLostNext", "ReactDuelLostDeny",
			"ReactArrestDuty", "ReactArrestProud", "ReactArrestSource",
			"ReactRescueDuty", "ReactRescueProud",
			"ReactFavorNothing", "ReactFavorSource", "ReactFavorRepaid",
			"ReactGiftKind", "ReactGiftSource", "ReactGiftPrice",
			"ReactApologyMeant", "ReactApologyDeny", "ReactApologySource",
			"ReactReveredHumble", "ReactReveredProud", "ReactReveredSource",
			"ReactRespectedHumble", "ReactRespectedProud", "ReactRespectedSource",
			"ReactDistrustedDeny", "ReactDistrustedChance", "ReactDistrustedProud",
			"ReactInfamousDeny", "ReactInfamousFear", "ReactInfamousChange",
			"ReactLieReasons", "ReactLieAdmit", "ReactLieDeny",
			"ReactLetItGo",
		},
	},

	Options = {
		-- Opening
		Greet = {
			Label = "Greet",
			Gesture = "Bow",
			Action = "Greet",
			Trust = 1,
			Next = "Chat",
			NextUnmet = "Meet",
			NextWhenUpset = "Tense",
			Player = {
				"Pardon the intrusion.",
				{ Text = "Good morning.", When = { Time = { "Morning" } } },
				{ Text = "{GoodDay} to you.", When = { Time = { "Day" } } },
				{ Text = "Good evening.", When = { Time = { "Evening" } } },
				{ Text = "Still awake at this hour?", When = { Time = { "Night" } } },
				{ Text = "Bitter cold today.", When = { Weather = { "Snow" } } },
				{ Text = "Wet weather, isn't it?", When = { Weather = { "Rain" } } },
				{ Text = "We meet again, {N}.", When = { Met = true } },
				{ Text = "{N}! Are you well?", When = { Met = true, Standing = Close } },
				"Well met.",
				"A moment of your time?",
				{ Text = "Forgive me for interrupting your work.", When = { Role = Villager } },
				{ Text = "Peace to you, watchman.", When = { Role = Guard } },
				{ Text = "Still on watch at this hour?", When = { Role = Guard, Time = Late } },
				{ Text = "You're up early.", When = { Time = { "Morning" } } },
				{ Text = "Quiet evening.", When = { Time = { "Evening" } } },
				{ Text = "Hot enough to cook rice on the stones.", When = { Season = { "Summer" }, Weather = { "Clear" }, Time = Daytime } },
				{ Text = "The cherry trees are blooming.", When = { Season = { "Spring" }, Weather = { "Clear" } } },
				{ Text = "The maples are turning red.", When = { Season = { "Autumn" } } },
				{ Text = "Cold enough to freeze the sake.", When = { Season = { "Winter" } } },
				{ Text = "Mind if I shelter here a moment?", When = { Weather = { "Rain" } } },
				{ Text = "Good to see you, {N}.", When = { Met = true, Standing = Known } },
				{ Text = "Hello again. You remember me?", When = { Met = true, Standing = { "Stranger" } } },
				{ Text = "{N}. I hope I'm not keeping you.", When = { Met = true, Standing = Civil } },
			},
			Replies = {
				{ Text = "Mm. You walk like someone who's used that sword.", When = { Role = Ronin, Attitude = Calm, Standing = Civil } },
				{ Text = "Swordsman. Sit, stand, talk. It's all the same to me.", When = { Role = Ronin, Attitude = Calm, Standing = Civil } },
				{ Text = "A greeting. Most people here just cross the street.", When = { Role = Ronin, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "{P}. Good. Someone who doesn't flinch at a sword.", When = { Role = Ronin, Attitude = Calm, Met = true, Standing = Known } },
				{ Text = "Say what you want and say it from there.", When = { Role = Ronin, Attitude = Upset } },
				-- What can't wait: a blow, a bounty, what the village says.
				{ Text = "You! You struck me, and now you want to talk?!", When = { Hurt = true }, Next = "HurtConfront" },
				{ Text = "Wait. That face... you're the one we're looking for, aren't you?", When = { Role = { "Guard" }, Wanted = true }, Opens = "Wanted" },
				{ Text = "Hold there. You match the description of someone wanted in {Village}. Well?", When = { Role = { "Guard" }, Wanted = true }, Opens = "Wanted" },
				{ Text = "Y-you're the one everyone's whispering about...", When = { Role = { "Villager" }, Wanted = true }, Next = "Feared" },
				{ Text = "You must be the one {Someone} spoke well of. Welcome, {Sir}.", When = { Heard = "Good", Met = false } },
				{ Text = "Ah, the swordsman {Someone} keeps praising. An honor, {Sir}.", When = { Heard = "Good", Met = false } },
				{ Text = "I've heard about you. What do you want here?", When = { Heard = "Bad", Met = false }, Next = "Reputation" },
				{ Text = "So you're the one people talk about. What brings you to me?", When = { Heard = "Bad", Met = false }, Next = "Reputation" },
				{ Text = "Oh! You're the one everyone talks about! Is it true, what they say?", When = { Heard = "Bad", Met = false, Nature = { "Gossip" } }, Next = "Reputation" },

				-- A villager meeting a swordsman it doesn't know
				{ Text = "Good morning, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Morning" } } },
				{ Text = "Up with the rooster, {Sir}? Good morning to you.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Morning" } } },
				{ Text = "Hm? ...{GoodDay}, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Day" } } },
				{ Text = "{GoodDay}, {Sir}. Can I help you with something?", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = Daytime }, Next = "Business" },
				{ Text = "Oh. I don't believe we've met, {Sir}. And you are...?", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Met = false, Attitude = Calm, Hurt = false, Wanted = false }, Next = "WhoAreYou" },
				{ Text = "Good evening, {Sir}. The day's nearly done.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Evening" } } },
				{ Text = "Out late, {Sir}? Honest folk are abed by now.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Night" } } },
				{ Text = "At this hour, {Sir}? ...What is it you need?", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = Late }, Next = "Business" },
				{ Text = "A wet day to be on the road, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Rain" } } },
				{ Text = "Mind the ice on the path, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Snow" } } },
				{ Text = "Hot as a bathhouse kettle today, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Summer" }, Time = { "Day" }, Weather = { "Clear" } } },
				{ Text = "Fine weather for planting, {Sir}. {GoodDay}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Spring" }, Time = Daytime, Weather = { "Clear" } } },
				{ Text = "Forgive the bustle, {Sir}. Harvest waits for no one.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Autumn" }, Time = Daytime } },
				{ Text = "Y-yes, {Sir}? I've done nothing wrong, I swear it.", When = { Role = { "Villager" }, Nature = { "Coward" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Ah! {Sir}! Forgive me, I didn't see you there.", When = { Role = { "Villager" }, Nature = { "Coward" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Oh... I... yes, {Sir}? Can I... help you?", When = { Role = { "Villager" }, Nature = { "Timid" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*bows quickly* {SirCap}... um...", When = { Role = { "Villager" }, Nature = { "Timid" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Forgive me, {Sir}. Am I in your way?", When = { Role = { "Villager" }, Nature = { "Meek" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Pardon me, {Sir}. How may I be of use?", When = { Role = { "Villager" }, Nature = { "Meek" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "A new face in {Village}! Everyone will want to hear about you, {Sir}.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Oh my, a swordsman! Wait till {Woman} hears.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Yes? Be quick, {Sir}. I have work to do.", When = { Role = { "Villager" }, Nature = { "Proud" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Hm. {Sir}.", When = { Role = { "Villager" }, Nature = { "Proud" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*nods* {SirCap}.", When = { Role = { "Villager" }, Nature = { "Stoic" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Mm. {Sir}.", When = { Role = { "Villager" }, Nature = { "Stoic" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You have an honest look about you, {Sir}. What can I do for you?", When = { Role = { "Villager" }, Nature = { "Brave" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "A sword on the road, and not a bandit's. Welcome, {Sir}.", When = { Role = { "Villager" }, Nature = { "Brave" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },

				-- A guard meeting a swordsman it doesn't know
				{ Text = "State your business, swordsman.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "Business" },
				{ Text = "Mm. Swordsman.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Armed and abroad after dark. Your business, swordsman?", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = Late }, Next = "Business" },
				{ Text = "Honored sir. The Doshin has heard good things of you.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Repute = Honored } },
				{ Text = "I know your name, swordsman. Keep that blade where it is.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Repute = Mistrusted } },

				-- Someone it knows
				{ Text = "Ah, {Sir}. Good to see you again.", When = { Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Back again, {Sir}?", When = { Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{GoodDay}, {Sir}. Keeping well?", When = { Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Day" } } },
				{ Text = "Evening, {Sir}. Out late again?", When = { Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false, Time = Late } },
				{ Text = "{P}! Good to see you!", When = { Nature = AnyNature, Standing = { "Friend" }, Met = true, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "There you are, {Sir}. I was hoping you'd come by.", When = { Nature = AnyNature, Standing = { "Friend" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}, my friend! Sit a while.", When = { Nature = AnyNature, Standing = { "Confidant" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Late to be out. Come sit by the fire a while.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false, Time = Late } },
				{ Text = "{Sir}! Get out of the rain, come under the eaves.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Rain" } } },
				{ Text = "{Sir}. Quiet watch so far.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Back again, {Sir}. Behaving yourself?", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Ah, it's only you, {Sir}. My heart nearly stopped.", When = { Role = { "Villager" }, Nature = { "Coward" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Oh, it's you, {Sir}. Good... that's good.", When = { Role = { "Villager" }, Nature = { "Timid" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! I won't keep you long... but it's good to see you.", When = { Role = { "Villager" }, Nature = { "Meek" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Just in time. I've heard the most curious thing.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. You again. Well, I suppose I don't mind.", When = { Role = { "Villager" }, Nature = { "Proud" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*nods* {SirCap}. Good to see you.", When = { Role = { "Villager" }, Nature = { "Stoic" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Ha, {Sir}! Still in one piece, I see.", When = { Role = { "Villager" }, Nature = { "Brave" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },

				-- What it remembers of the player
				{ Text = "You remembered my troubles, {Sir}. Not many would.", When = { Nature = AnyNature, Told = "FactWorry", Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You listened to my troubles last time, {Sir}. Thank you for that.", When = { Nature = AnyNature, Told = "FactWorry", Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! I haven't forgotten your kindness with the coin.", When = { Nature = AnyNature, Flag = "Coin", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Your coin put rice in every bowl at home, {Sir}. Thank you.", When = { Role = { "Villager" }, Nature = AnyNature, Flag = "Coin", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! My head still aches from that sake. Worth it.", When = { Nature = AnyNature, Flag = "Sake", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Another cup soon, {Sir}? Ha, I only jest.", When = { Nature = AnyNature, Flag = "Sake", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "No more kneeling in the dirt, I hope, {Sir}.", When = { Nature = AnyNature, Flag = "Dogeza", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "What's done is done, {Sir}. We start fresh.", When = { Nature = AnyNature, Flag = "Dogeza", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Keep your hand off that sword this time, {Sir}.", When = { Nature = AnyNature, Flag = "Hilt", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You again, {Sir}... I told you all I know.", When = { Role = { "Villager" }, Nature = AnyNature, Flag = "Forced", Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Did you find {T} yet, {Sir}?", When = { Nature = AnyNature, Favor = { "Active" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "FavorCheckIn" },
				{ Text = "Did {T} get my message, {Sir}?", When = { Nature = AnyNature, Favor = { "Delivered" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "FavorCheckIn" },
				{ Text = "Any luck with what I asked, {Sir}?", When = { Nature = AnyNature, Favor = { "Task" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "FavorCheckIn" },
				{ Text = "You have the look of good news, {Sir}.", When = { Nature = AnyNature, Favor = { "Ready" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "FavorCheckIn" },
				{ Text = "You look like someone carrying a message, {Sir}.", When = { Nature = AnyNature, Carrying = true, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! The whole village speaks well of you.", When = { Role = { "Villager" }, Nature = AnyNature, Repute = Honored, Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You honor us by stopping, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Repute = Honored, Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "...{Sir}. I'd rather keep my distance, if it's all the same.", When = { Role = { "Villager" }, Nature = AnyNature, Repute = Mistrusted, Standing = { "Stranger", "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "People say things about you, {Sir}. I hope they're wrong.", When = { Role = { "Villager" }, Nature = AnyNature, Repute = Mistrusted, Standing = { "Stranger", "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },

				-- Anything else
				{ Text = "Hm? ...Yes, {Sir}?", When = { Standing = Civil, Attitude = Calm } },
				{ Text = "You again. What is it now?", When = { Attitude = Upset } },
				{ Text = "I've nothing to say to you.", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
				{ Text = "Mind the dikes, {Sir}. Paddy mud has swallowed better sandals than yours.", When = { Job = { "rice farmer" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Mud to the knees and the frogs singing. Planting time, {Sir}. {GoodDay}.", When = { Job = { "rice farmer" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Spring" } } },
				{ Text = "Careful under the scaffold, {Sir}. Tools have a way of falling.", When = { Job = { "carpenter" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "The fish aren't biting, {Sir}, if that's what you came to ask.", When = { Job = { "fisherman" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Back from the river already. Dawn's the hour for carp, {Sir}.", When = { Job = { "fisherman" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Morning" } } },
				{ Text = "Yes, {Sir}? If it's a blade that needs an edge, I'll look at it.", When = { Job = { "blacksmith" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "That's good steel at your hip, {Sir}. I'd know.", When = { Job = { "blacksmith" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Up since before the rooster pressing tofu. What can I do for you, {Sir}?", When = { Job = { "tofu maker" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Speak softly near the sheds, {Sir}. The silkworms hate a loud voice.", When = { Job = { "silk farmer" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Forgive the smell of mulberry leaves, {Sir}. It never washes out.", When = { Job = { "silk farmer" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You've a thirsty look, {Sir}. The new sake isn't ready, though.", When = { Job = { "sake brewer" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Brewing season, {Sir}. The colder the night, the finer the sake.", When = { Job = { "sake brewer" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Winter" } } },
				{ Text = "Pardon the soot, {Sir}. I'm only down from the kilns for rice.", When = { Job = { "charcoal burner" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "A traveler! Combs, needles, a lucky charm? No? {GoodDay} all the same, {Sir}.", When = { Job = { "peddler" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You've been eyeing my pack, {Sir}. Looking for something?", When = { Job = { "peddler" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "Business" },
				{ Text = "Need a barrel, {Sir}? Ha, I didn't think so. {GoodDay}.", When = { Job = { "cooper" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Those straps are nearly through, {Sir}. Come by the workshop sometime.", When = { Job = { "sandal maker" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "No crossing till the river calms, {Sir}. Don't even ask.", When = { Job = { "ferryman" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Rain" } } },
				{ Text = "The ferry's tied up on the far bank this hour, {Sir}. {GoodDay}.", When = { Job = { "ferryman" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Just resting my back, {Sir}. Don't mind me.", When = { Job = { "porter" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Smell the cedar on me? {GoodDay}, {Sir}.", When = { Job = { "woodcutter" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Forgive me, {Sir}. I'd bow properly, but I'd get clay on your sleeve.", When = { Job = { "potter" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Rain's good for business, {Sir}. Need an umbrella?", When = { Job = { "umbrella maker" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Rain" } } },
				{ Text = "Clear skies. Nobody buys umbrellas on a day like this, {Sir}.", When = { Job = { "umbrella maker" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Clear" } } },
				{ Text = "See the lanterns lit along the street, {Sir}? My paper, every one.", When = { Job = { "lantern maker" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = Late } },
				{ Text = "{GoodDay}, {Sir}. Every lantern on this street came from my hands.", When = { Job = { "lantern maker" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = Daytime } },
				{ Text = "Hungry, {Sir}? The teahouse kitchen never sleeps. Nor do I, it seems.", When = { Job = { "cook" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{GoodDay}, {Sir}. Forgive me, my head's still full of the loom's clatter.", When = { Job = { "weaver" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Your sleeve's torn at the seam, {Sir}. I notice such things. {GoodDay}.", When = { Job = { "seamstress" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Welcome, {Sir}! Tea, or are you only passing by?", When = { Job = { "teahouse maid" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false }, Next = "Business" },
				{ Text = "A traveler! There's a free seat at the teahouse, {Sir}, if you're weary.", When = { Job = { "teahouse maid" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You look worn, {Sir}. Ginger root does wonders, you know.", When = { Job = { "herb seller" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "H-halt! ...Oh. You're only passing through? Good. Good.", When = { Role = Guard, Nature = { "Coward" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Ah... swordsman. Please, um, keep to the main road.", When = { Role = Guard, Nature = { "Timid" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Forgive me, swordsman, but I must ask you to keep the peace here.", When = { Role = Guard, Nature = { "Meek" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "A new blade in town! Where are you from, swordsman? The whole post will ask.", When = { Role = Guard, Nature = { "Gossip" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*watches you without a word*", When = { Role = Guard, Nature = { "Stoic" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You stand before the Doshin. Mind your manners, swordsman.", When = { Role = Guard, Nature = { "Proud" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Fine steel. I hope you know how to use it, and when not to.", When = { Role = Guard, Nature = { "Brave" }, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Early on the road, swordsman. Keep it peaceful.", When = { Role = Guard, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Morning" } } },
				{ Text = "Rain or not, the Doshin stands. What is it, swordsman?", When = { Role = Guard, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Rain" } } },
				{ Text = "Cold watch. Speak quickly, swordsman.", When = { Role = Guard, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Snow" } } },
				{ Text = "Oh, {Sir}. Thank the kami it's you. I thought it was trouble.", When = { Role = Guard, Nature = { "Coward" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. A familiar face makes the watch go faster.", When = { Role = Guard, Nature = { "Timid", "Meek" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! You heard about the chicken thief? No? Sit, I'll tell you.", When = { Role = Guard, Nature = { "Gossip" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*nods once* All quiet, {Sir}.", When = { Role = Guard, Nature = { "Stoic" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. Set a good example for the other swordsmen, will you?", When = { Role = Guard, Nature = { "Proud" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. If bandits show, I'll want your sword beside mine.", When = { Role = Guard, Nature = { "Brave" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{P}! Just in time to keep me awake.", When = { Role = Guard, Nature = AnyNature, Standing = Close, Met = true, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Long night, {Sir}. Walk with me to the corner, if you like.", When = { Role = Guard, Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Time = Late } },
				{ Text = "I'm watching you, {Sir}. Every step.", When = { Role = Guard, Nature = AnyNature, Standing = Known, Repute = Mistrusted, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Come to watch the rice grow? It's slower than gossip.", When = { Job = { "rice farmer" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! The temple roof leaks less every day. Mostly thanks to me.", When = { Job = { "carpenter" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! I caught one this long today. Well... nearly this long.", When = { Job = { "fisherman" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. Still keeping that blade oiled? Good.", When = { Job = { "blacksmith" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! I saved you the edge pieces. Best part of the tofu.", When = { Job = { "tofu maker" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! The worms are spinning at last. I could weep.", When = { Job = { "silk farmer" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Ah, {Sir}! The new barrel's coming along nicely. Don't tell anyone.", When = { Job = { "sake brewer" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. Down from the hill for once. The air here's too clean for me.", When = { Job = { "charcoal burner" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Still here? I'll be on the road again by the new moon.", When = { Job = { "peddler" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Come to hear me hammer hoops again? Pull up a stump.", When = { Job = { "cooper" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Let me see those sandals. ...Hm. Holding, barely.", When = { Job = { "sandal maker" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. The river's in a mood today. Mind the bank.", When = { Job = { "ferryman" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! I've carried rice to the next post and back since we last spoke.", When = { Job = { "porter" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Felled a cedar this morning. Still have all my toes.", When = { Job = { "woodcutter" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Three bowls cracked in the kiln, but one came out lovely.", When = { Job = { "potter" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Pray for rain, would you? Business is as dry as the road.", When = { Job = { "umbrella maker" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Clear" } } },
				{ Text = "{Sir}! I painted a new lantern. Cranes, this time.", When = { Job = { "lantern maker" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Smell that? Miso. Come by the kitchen later.", When = { Job = { "cook" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. The loom's been kind to me today.", When = { Job = { "weaver" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Let me see that sleeve. ...Still holding. My stitches, of course.", When = { Job = { "seamstress" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Your usual seat by the window is free.", When = { Job = { "teahouse maid" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! You look better than last time. My herbs, no doubt.", When = { Job = { "herb seller" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Morning, {Sir}. Sleep well?", When = { Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Morning" } } },
				{ Text = "{Sir}! The blossoms are out. Even a swordsman must have noticed.", When = { Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Spring" }, Weather = { "Clear" } } },
				{ Text = "{Sir}. Find some shade before you melt.", When = { Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Summer" }, Time = { "Day" } } },
				{ Text = "{Sir}! The harvest's nearly in. Good to see you.", When = { Role = Villager, Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Season = { "Autumn" } } },
				{ Text = "{Sir}, your shoulders are white with snow. Shake it off.", When = { Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Snow" } } },
				{ Text = "Wet again, {Sir}? You never carry an umbrella, do you?", When = { Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Weather = { "Rain" } } },
				{ Text = "{Sir}? Can't sleep either?", When = { Nature = AnyNature, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false, Time = { "Night" } } },
				{ Text = "Oh, {Sir}! Have you eaten? You look thin.", When = { Role = Villager, Nature = AnyNature, Gender = { "Female" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Good. I needed an excuse to stop working.", When = { Role = Villager, Nature = AnyNature, Gender = { "Male" }, Standing = Known, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! When you're near, I almost stop worrying.", When = { Role = Villager, Nature = { "Coward" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}... I hoped you'd come by today.", When = { Role = Villager, Nature = { "Timid" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! You came to see me? Sit, sit, please.", When = { Role = Villager, Nature = { "Meek" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}, at last! I've been saving news just for you.", When = { Role = Villager, Nature = { "Gossip" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. I'd admit it to no one else, but I'm glad you came.", When = { Role = Villager, Nature = { "Proud" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*a rare smile* There you are.", When = { Role = Villager, Nature = { "Stoic" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}! Come, tell me what fights you've had since last time.", When = { Role = Villager, Nature = { "Brave" }, Standing = Close, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "{Sir}. Just the face I wanted to see today.", When = { Nature = AnyNature, Standing = { "Confidant" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "You're the one everyone praises! Oh, wait till they hear I met you.", When = { Role = Villager, Nature = { "Gossip" }, Repute = Honored, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Y-you're the swordsman they all talk about? An honor, {Sir}.", When = { Role = Villager, Nature = Shy, Repute = Honored, Standing = { "Stranger" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "I've heard what you've done, {Sir}. I'm not afraid of you.", When = { Role = Villager, Nature = { "Brave" }, Repute = Mistrusted, Standing = { "Stranger", "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*backs away a step* W-what do you want, {Sir}?", When = { Role = Villager, Nature = { "Coward", "Timid" }, Repute = Mistrusted, Standing = { "Stranger", "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "Your name's been dragged through the mud here, {Sir}. Speak carefully.", When = { Role = Villager, Nature = { "Proud" }, Repute = Mistrusted, Standing = { "Stranger", "Acquaintance" }, Attitude = Calm, Hurt = false, Wanted = false } },
				{ Text = "*glares* What?", When = { Attitude = Upset } },
				{ Text = "Haven't you said enough already?", When = { Attitude = Upset } },
				{ Text = "Make it short. I'm in no mood.", When = { Attitude = Upset } },
				{ Text = "Leave me be.", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
				{ Text = "Not you again. Go bother someone else.", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
				{ Text = "*turns away from you*", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
			},
			Branches = {
				-- It talked with the player before, and remembers them well or only vaguely.
				Vague = {
					{ Text = "Wait. I know that face. We've spoken before, haven't we?", When = { Met = true }, Next = "Remember" },
					{ Text = "You told me your name once, {Sir}. It's right on the tip of my tongue.", When = { Met = true }, Next = "Remember" },
					{ Text = "Oh! We've met. I'm sure we've met. I... I've forgotten your name. Forgive me!", When = { Role = Villager, Nature = Shy, Met = true }, Next = "Remember" },
					{ Text = "Don't tell me! I never forget a face. Names, though... names I lose.", When = { Role = Villager, Nature = { "Gossip" }, Met = true }, Next = "Remember" },
					{ Text = "*studies your face* ...We've met.", When = { Role = Villager, Nature = { "Stoic" }, Met = true }, Next = "Remember" },
					{ Text = "I've seen you before. Said a few words, no more. Who were you again?", When = { Role = Villager, Nature = Bold, Met = true }, Next = "Remember" },
					{ Text = "You've given me your name before, swordsman. I talk to forty faces a day. Again?", When = { Role = Guard, Nature = AnyNature, Met = true }, Next = "Remember" },
					{ Text = "Haven't I seen you around, {Sir}? I don't think I got your name.", When = { Met = false } },
					{ Text = "You... you've been by before, {Sir}. I think. Haven't you?", When = { Role = Villager, Nature = Shy, Met = false } },
					{ Text = "I know you from somewhere! No name, though. How did I let that happen?", When = { Role = Villager, Nature = { "Gossip" }, Met = false } },
					{ Text = "You again, I think. Never gave a name, did you?", When = { Role = Villager, Nature = Bold, Met = false } },
					{ Text = "I've seen you pass this post. No name in the log, though.", When = { Role = Guard, Nature = AnyNature, Met = false } },
				},
				Clear = {
					{ Text = "Ah, {P}. Back so soon?", When = { Met = true } },
					{ Text = "{P}! I remember you. What can I do for you?", When = { Met = true } },
					{ Text = "Oh, {P}. Good. Someone I know.", When = { Role = Villager, Nature = Shy, Met = true } },
					{ Text = "{P}! I was just talking about you. Only good things. Mostly.", When = { Role = Villager, Nature = { "Gossip" }, Met = true } },
					{ Text = "{P}. *nods*", When = { Role = Villager, Nature = { "Stoic" }, Met = true } },
					{ Text = "{P}, isn't it? See, I listen when people tell me things.", When = { Role = Villager, Nature = Bold, Met = true } },
					{ Text = "{P}. Still in {Village}, I see.", When = { Role = Guard, Nature = AnyNature, Met = true } },
					{ Text = "You're back, {Sir}. We talked, but you never told me your name.", When = { Met = false } },
					{ Text = "Oh, you again, {Sir}. I... didn't dare ask your name last time.", When = { Role = Villager, Nature = Shy, Met = false } },
					{ Text = "You! All that talk and not one name! I couldn't sleep, {Sir}.", When = { Role = Villager, Nature = { "Gossip" }, Met = false } },
					{ Text = "Back again. Do you have a name, or do I make one up?", When = { Role = Villager, Nature = Bold, Met = false } },
					{ Text = "You again. A name would make this easier, swordsman.", When = { Role = Guard, Nature = AnyNature, Met = false } },
				},
				-- They never spoke, but others put in a good word.
				HeardOf = {
					"We've never spoken, {Sir}, but I've heard good things about you.",
					"So you're the one people speak well of. I pictured someone taller.",
				},
			},
		},

		-- Answers to an NPC that can't quite place the player
		RemindName = {
			Label = "Tell your name again",
			Action = "Remind",
			Trust = 2,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{P}. We've talked before.", "It's {P}. No harm done." },
			Replies = {
				"{P}! Of course. It won't slip away again.",
				{ Text = "{P}, {P}, {P}... There. Now I have it. Sorry, {P}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "{P}! I was going to say that. I was about to say exactly that.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{P}. Yes.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{P}. Right. Come by more often and I won't forget.", When = { Role = Villager, Nature = Bold } },
				{ Text = "{P}. Good. I'll put it higher in the log.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		RemindGuess = {
			Label = "Make them guess",
			Action = "Remind",
			Trust = 1,
			Mood = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Take a guess.", "You tell me." },
			Replies = {
				"Hm... {Someone}? No, he owes me money. {P}! It's {P}.",
				{ Text = "Oh no. Um. Is it... {P}? It is? Oh, thank goodness.", When = { Role = Villager, Nature = Shy } },
				{ Text = "I don't play games. ...{P}. Ha! It was {P}.", When = { Role = Villager, Nature = Bold } },
				{ Text = "The Doshin doesn't guess. ...{P}. There. Not a guess.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		RemindNever = {
			Label = "It doesn't matter",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It doesn't matter.", "We only exchanged a few words." },
			Replies = {
				"As you like, {Sir}. It'll come to me tonight, in bed.",
				{ Text = "I'll remember next time, {Sir}. I promise.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Move along, then. I'll know you next time.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Ronin
		ChallengeRonin = {
			Label = "Challenge to a duel",
			Action = "RoninDuel",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Cross blades with me.", "I want to test my sword against yours.", "A duel. You and me." },
			Replies = {
				{ Text = "Ha! I was starting to think nobody here would ask. Draw.", When = { Role = Ronin, Attitude = Calm }, Then = "Duel" },
				{ Text = "Until one of us is down, no further. Draw when you're ready.", When = { Role = Ronin, Attitude = Calm }, Then = "Duel" },
				{ Text = "*steps back and bows* Whenever you like.", When = { Role = Ronin, Attitude = Calm, Nature = { "Stoic" } }, Then = "Duel" },
				{ Text = "I was about to say the same. Draw!", When = { Role = Ronin, Attitude = Upset }, Then = "Duel" },
			},
			Branches = {
				Rest = {
					"We've only just crossed blades. Let my arms remember what they are.",
					"Later. A man only bleeds so much in a day.",
				},
				Wounded = {
					"Look at me. You'd beat a wounded man and learn nothing.",
				},
			},
		},

		RoninWhyHere = {
			Label = "What brings you here?",
			Next = "Talk",
			NextWhenUpset = "Tense",
			Player = { "What brings a ronin to {Village}?", "Why this village?" },
			Replies = {
				{ Text = "Oda's castle. Where there's a castle there's coin, and men paid to be afraid of ghosts.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "The Naginata bar. I came for one cup. That was in spring.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "They say yokai come through the gate once a year. I'd like to see if one bleeds.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "I'm looking for a man with two swords. It's a legend, probably. So was I, once.", When = { Role = Ronin, Attitude = Calm } },
			},
		},

		RoninMaster = {
			Label = "Your old lord",
			Next = "Talk",
			NextWhenUpset = "Tense",
			Player = { "Who did you serve?", "What happened to your lord?" },
			Replies = {
				{ Text = "A small lord on the wrong side of a big war. Now there's one lord, and he has enough swords.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "He died in his bed. I had sworn to die before him. You see the problem.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "Ask me when we've had more sake. Or never.", When = { Role = Ronin, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "I left. He ordered something I couldn't do. I kept the sword and lost the name.", When = { Role = Ronin, Attitude = Calm, Standing = Known } },
			},
		},

		RoninBlade = {
			Label = "That sword",
			Trust = 1,
			Next = "Talk",
			NextWhenUpset = "Tense",
			Player = { "That sword has seen some road.", "Tell me about your blade." },
			Replies = {
				{ Text = "My father's. I've sold everything else twice.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "Three chips. I remember a name for each.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "I cleaned it this morning. I clean it every morning. It's that or think.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "Look, don't touch. ...All right, look closer.", When = { Role = Ronin, Attitude = Calm } },
			},
		},

		RoninDecline = {
			Label = "Not today",
			Gesture = "NodNo",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Not today.", "I've no quarrel with you." },
			Replies = {
				{ Text = "Shame. Another day, then.", When = { Role = Ronin } },
				{ Text = "Wise, or afraid. I can't tell yet.", When = { Role = Ronin } },
			},
		},

		Introduce = {
			Label = "Introduce yourself",
			Gesture = "Bow",
			Show = { Met = false },
			Trust = 2,
			Action = "Introduce",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"My name is {P}.",
				"I am {P}. I've only just arrived.",
				"We haven't been introduced. I'm {P}.",
				"*bows* {P}. A pleasure.",
				"They call me {P}.",
				"Name's {P}. And yours?",
				"{P}. Of no house worth naming.",
				{ Text = "I'm {P}, for your records.", When = { Role = Guard } },
				{ Text = "Forgive the hour. I'm {P}.", When = { Time = Late } },
				{ Text = "I'm {P}. I should have said so sooner.", When = { Standing = Known } },
			},
			Replies = {
				{ Text = "{N}. Ronin. There used to be a lord's name after mine.", When = { Role = Ronin, Attitude = Calm, Standing = Civil } },
				{ Text = "I'm {N}. No house, no master, no debts. Well, some debts.", When = { Role = Ronin, Attitude = Calm, Standing = Civil } },
				{ Text = "{P}. I'll remember it. {N}, if anyone asks who beat you.", When = { Role = Ronin, Attitude = Calm, Standing = Civil, Nature = Bold } },
				{ Text = "{N}. That's all there is.", When = { Role = Ronin, Attitude = Calm, Standing = Civil, Nature = { "Stoic" } } },
				{ Text = "I'm {N}, {Sir}. Most days you'll find me at {N.Workplace}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, the {N.Job}. An honor, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = Civil, Attitude = Calm } },
				{ Text = "{P}... I'll remember it. I'm {N}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = Known, Attitude = Calm } },
				{ Text = "Welcome to {Village}, {Sir}. I'm {N}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = Civil, Attitude = Calm, Time = Daytime } },
				{ Text = "{N}, {Sir}! At your service. Please, don't mind me.", When = { Role = { "Villager" }, Nature = { "Coward" }, Standing = Civil, Attitude = Calm } },
				{ Text = "I-I'm {N}, {Sir}. Nobody important.", When = { Role = { "Villager" }, Nature = { "Timid" }, Standing = Civil, Attitude = Calm } },
				{ Text = "Oh! I'm only {N}, {Sir}. Forgive me for not saying sooner.", When = { Role = { "Villager" }, Nature = { "Meek" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{P}, is it? I'll remember. I'm {N}, and I know everyone here.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. My family has lived in {Village} for six generations.", When = { Role = { "Villager" }, Nature = { "Proud" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. *bows slightly*", When = { Role = { "Villager" }, Nature = { "Stoic" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}! Good to know you, {Sir}. If you need anything, ask.", When = { Role = { "Villager" }, Nature = { "Brave" }, Standing = Civil, Attitude = Calm } },
				{ Text = "Guard {N}, of the {Village} watch. Keep the peace and we'll get along.", When = { Role = { "Guard" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Remember it, if you make trouble.", When = { Role = { "Guard" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, of the Doshin. I'll remember your name as well, {Sir}.", When = { Role = { "Guard" }, Standing = Civil, Attitude = Calm } },
				{ Text = "I didn't ask.", When = { Attitude = Upset } },
				{ Text = "I know who you are. That's enough.", When = { Standing = { "Disliked", "Hated" } }, Next = "Tense" },
				{ Text = "{N}. I grow rice, and worry about rain. Mostly the worrying.", When = { Job = { "rice farmer" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, carpenter. If it's wood and still standing, I've probably touched it.", When = { Job = { "carpenter" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Fisherman. If you smell carp, that'll be me.", When = { Job = { "fisherman" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, the smith. When your blade needs an edge, follow the smoke.", When = { Job = { "blacksmith" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, from the tofu shop. Come early, {Sir}, before it sells out.", When = { Job = { "tofu maker" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. I raise silkworms. Fussier than children, they are.", When = { Job = { "silk farmer" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, the brewer. And no, I don't give it away.", When = { Job = { "sake brewer" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. I burn charcoal up the hill. That's why I'm this colour.", When = { Job = { "charcoal burner" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}! Peddler. If I don't carry it, you don't need it.", When = { Job = { "peddler" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, cooper. Barrels, buckets, tubs. Tight hoops, never a leak.", When = { Job = { "cooper" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Half the feet in this village walk on my straw.", When = { Job = { "sandal maker" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. I pole the ferry. You pay before you board, {Sir}.", When = { Job = { "ferryman" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, porter. If it's heavy and must go far, it goes on my back.", When = { Job = { "porter" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Woodcutter. I know every cedar in that grove by its bark.", When = { Job = { "woodcutter" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. I make bowls. Some even come out of the kiln whole.", When = { Job = { "potter" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Umbrellas. I pray for rain, which makes me unpopular.", When = { Job = { "umbrella maker" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Lanterns are my trade. At Bon, my work lights the whole street.", When = { Job = { "lantern maker" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. I cook at the teahouse. If you've eaten there, you know my work.", When = { Job = { "cook" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. I weave at the loom house. My cloth goes all the way to Kyoto.", When = { Job = { "weaver" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Seamstress. Bring me your torn things, {Sir}. Swordsmen always have some.", When = { Job = { "seamstress" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, {Sir}. I serve at the teahouse. Do come by.", When = { Job = { "teahouse maid" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Herbs for aches, fevers and broken hearts, if you believe me.", When = { Job = { "herb seller" }, Standing = Civil, Attitude = Calm } },
				{ Text = "I'm {N}. But if trouble comes, {Sir}, you never met me.", When = { Role = Villager, Nature = { "Coward" }, Standing = Civil, Attitude = Calm } },
				{ Text = "Um... {N}. *barely above a whisper*", When = { Role = Villager, Nature = { "Timid" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, {Sir}. A plain name for a plain person.", When = { Role = Villager, Nature = { "Meek" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}! And you're {P}. Oh, that'll be all over the well by noon.", When = { Role = Villager, Nature = { "Gossip" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. You'll find no better {N.Job} from here to Kyoto.", When = { Role = Villager, Nature = { "Proud" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. ...{P}. Good.", When = { Role = Villager, Nature = { "Stoic" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}! A good strong name you've got, {P}. Glad to know you.", When = { Role = Villager, Nature = { "Brave" }, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Come in under the eaves, {Sir}. No sense getting wet for courtesy.", When = { Role = Villager, Nature = AnyNature, Standing = Civil, Attitude = Calm, Weather = { "Rain" } } },
				{ Text = "Names at this hour? Well, I'm {N}. Now let me get to bed, {Sir}.", When = { Role = Villager, Nature = AnyNature, Standing = Civil, Attitude = Calm, Time = { "Night" } } },
				{ Text = "{N}, of the Doshin. You'll find me at the guard post, most days.", When = { Role = Guard, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}. Keep your name clean, {P}, and we'll get along.", When = { Role = Guard, Standing = Civil, Attitude = Calm } },
				{ Text = "{N}, night watch. Not many stop to give their names at this hour.", When = { Role = Guard, Standing = Civil, Attitude = Calm, Time = Late } },
				{ Text = "{N}. I've heard your name already, {P}. Good things, for once.", When = { Role = Guard, Standing = Civil, Attitude = Calm, Repute = Honored } },
				{ Text = "{N}. And I've heard yours, {Sir}. Not all of it good.", When = { Role = Guard, Standing = Civil, Attitude = Calm, Repute = Mistrusted } },
				{ Text = "Keep your name to yourself.", When = { Attitude = Upset } },
			},
		},

		Antagonize = {
			Label = "Antagonize",
			Trust = -6,
			Mood = -10,
			Stress = 30,
			Next = "Tense",
			Player = {
				"That hat of yours. Did a crow nest in it?",
				"You stink of the paddies.",
				"Out of my way, peasant.",
				"I've seen scarecrows with more spine.",
				{ Text = "Does the magistrate pay you to stand about all day?", When = { Role = { "Guard" } } },
				{ Text = "Some guard. A child could take that sword off you.", When = { Role = { "Guard" } } },
				{ Text = "A whole life at {N.Workplace}? No wonder you look so miserable.", When = { Role = { "Villager" }, Met = true } },
				"Is that face a punishment from the kami?",
				{ Text = "Does your family know how dull you are?", When = { Role = Villager } },
				{ Text = "You look more like a scarecrow with a spear.", When = { Role = Guard } },
			},
			Replies = {
				{ Text = "Careful. I've nothing to lose, and you've a pretty face.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "I've killed men who were funnier.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "*thumb moves to the guard of his sword* Again. Slowly.", When = { Role = Ronin, Attitude = Upset } },
				{ Text = "One more, and we finish this with steel.", When = { Role = Ronin, Attitude = Upset } },
				{ Text = "W-why would you say such a thing to me?", When = { Role = { "Villager" }, Nature = { "Coward" }, Attitude = Calm } },
				{ Text = "*stares at the ground, silent*", When = { Role = { "Villager" }, Nature = { "Timid" }, Attitude = Calm } },
				{ Text = "Forgive me if I offended you somehow, {Sir}...", When = { Role = { "Villager" }, Nature = { "Meek" }, Attitude = Calm } },
				{ Text = "Oh, I'll remember that. So will the whole village.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "Say that again and you'll be picking up your teeth.", When = { Role = { "Villager" }, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "I won't be spoken to like that, swordsman or no.", When = { Role = { "Villager" }, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "Hm. If it makes you feel better.", When = { Role = { "Villager" }, Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "And here I thought you were decent, {Sir}.", When = { Nature = AnyNature, Standing = Close, Attitude = Calm } },
				{ Text = "How dare you! Have you no shame?", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Is that how swordsmen speak now?", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Watch your tongue, or lose it.", When = { Role = { "Guard" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Careful. Men have been flogged for less.", When = { Role = { "Guard" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Say that again. I dare you.", When = { Attitude = { "Annoyed" } } },
				{ Text = "You want to settle this with steel? Draw, then.", When = { Role = { "Guard" }, Attitude = { "Annoyed", "Angry" } }, Then = "Dare" },
				{ Text = "One more word and I'll call the Doshin!", When = { Role = { "Villager" }, Attitude = { "Annoyed" } } },
				{ Text = "That's your last warning.", When = { Attitude = { "Angry" } } },
				{ Text = "*flinches* P-please, I've done nothing to you...", When = { Role = Villager, Nature = { "Coward" }, Attitude = Calm } },
				{ Text = "*eyes fill with tears, but says nothing*", When = { Role = Villager, Nature = { "Timid" }, Attitude = Calm } },
				{ Text = "If I've displeased you, {Sir}, I'll get out of your way.", When = { Role = Villager, Nature = { "Meek" }, Attitude = Calm } },
				{ Text = "My, my. Wait till {Woman} hears what the swordsman said.", When = { Role = Villager, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "From a wandering sword with mud on the hem? Ha.", When = { Role = Villager, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "*looks at you, then goes back to work*", When = { Role = Villager, Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "Say it louder, {Sir}. I want the whole street to hear you.", When = { Role = Villager, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "Insult me again, here, next to my hammer. Go on.", When = { Job = { "blacksmith" }, Attitude = Calm } },
				{ Text = "We get drunks with better manners than you, {Sir}.", When = { Job = { "teahouse maid", "cook" }, Attitude = Calm } },
				{ Text = "I've hauled carp with more charm than you.", When = { Job = { "fisherman" }, Attitude = Calm } },
				{ Text = "S-stop that, swordsman, or I'll... I'll report you!", When = { Role = Guard, Nature = { "Coward", "Timid" }, Attitude = Calm } },
				{ Text = "Insulting the Doshin, in front of witnesses? Bold. And foolish.", When = { Role = Guard, Nature = { "Gossip", "Meek" }, Attitude = Calm } },
				{ Text = "Mind who you mock, swordsman. My family served before yours held a sword.", When = { Role = Guard, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "*stares at you until you look away*", When = { Role = Guard, Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "Keep talking. I'm hoping you'll give me an excuse.", When = { Role = Guard, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "Enough! Get away from me!", When = { Attitude = Upset } },
				{ Text = "Keep at it and see what happens.", When = { Attitude = { "Annoyed" } } },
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
				"Another word, and my blade answers for me.",
				"You'd be wise to fear me.",
				"Cross me, and they'll pull you out of the river.",
			},
			Replies = {
				{ Text = "Then why is your sword still asleep? Defend yourself!", When = { Role = Ronin, Nature = Bold }, Then = "Threatened" },
				{ Text = "A threat is a promise, where I come from. Draw.", When = { Role = Ronin }, Then = "Threatened" },
				{ Text = "*sighs and draws* So be it.", When = { Role = Ronin, Nature = { "Stoic" } }, Then = "Threatened" },
				{ Text = "You threaten a man of the Doshin?!", When = { Role = { "Guard" } } },
				{ Text = "Try it. See how far you get.", When = { Role = { "Guard" } }, Then = "Dare" },
				{ Text = "Go on, draw. Try your luck.", When = { Role = { "Guard" } }, Then = "Dare" },
				{ Text = "P-please don't hurt me! GUARDS! GUARDS!", When = { Role = { "Villager" }, Nature = { "Coward" } }, Then = "Threatened" },
				{ Text = "I... I... p-please... I didn't...", When = { Role = { "Villager" }, Nature = { "Timid" } }, Then = "Threatened" },
				{ Text = "I-I want no trouble, {Sir}! I'll go, I'll go!", When = { Role = { "Villager" }, Nature = { "Meek" } }, Then = "Threatened" },
				{ Text = "Oh, you'll regret that. The whole village will hear of it!", When = { Role = { "Villager" }, Nature = { "Gossip" } }, Then = "Threatened" },
				{ Text = "Threaten ME? Come on, then. Let's see you try!", When = { Role = { "Villager" }, Nature = { "Brave" } }, Then = "Threatened" },
				{ Text = "You dare threaten me? Say that again. I dare you.", When = { Role = { "Villager" }, Nature = { "Proud" } } },
				{ Text = "Words are wind, swordsman. Move along.", When = { Role = { "Villager" }, Nature = { "Stoic" } } },
				{ Text = "Threatening the Doshin is a flogging offense, swordsman.", When = { Role = Guard } },
				{ Text = "Say that once more and the whole post comes running.", When = { Role = Guard } },
				{ Text = "*runs, shouting for the Doshin*", When = { Role = Villager, Nature = { "Coward" } }, Then = "Threatened" },
				{ Text = "*backs away, shaking* ...p-please...", When = { Role = Villager, Nature = { "Timid" } }, Then = "Threatened" },
				{ Text = "Please, {Sir}, I have a family...!", When = { Role = Villager, Nature = { "Meek" } }, Then = "Threatened" },
				{ Text = "You'll regret this. Everyone will know your face!", When = { Role = Villager, Nature = { "Gossip" } }, Then = "Threatened" },
				{ Text = "Big words. Let's see your hands match them.", When = { Role = Villager, Nature = { "Brave" } }, Then = "Threatened" },
				{ Text = "I'll not be cowed by a wandering sword.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "*keeps working* Kill me or leave. I've work to do.", When = { Role = Villager, Nature = { "Stoic" } } },
			},
		},

		Apologize = {
			Label = "Apologize",
			Gesture = "BowDeep",
			Show = { Attitude = Upset },
			Mood = 5,
			Stress = -40,
			Mends = true,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"Forgive me. I meant no harm.",
				"Forgive me, I spoke out of turn.",
				"My apologies. It's been a long road.",
				"I was out of line.",
				"That was badly done of me. Forgive me.",
			},
			Replies = {
				{ Text = "...Said plainly. I'll take it.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "Hm. It takes more spine to say that than to draw.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "...Fine. Just watch yourself, {Sir}.", When = { Attitude = Calm } },
				{ Text = "Hmph. Apology accepted. This time.", When = { Attitude = Calm } },
				{ Text = "Enough, {Sir}. Let's forget it.", When = { Attitude = Calm, Standing = Close } },
				{ Text = "Sorry won't mend it.", When = { Attitude = Upset } },
				{ Text = "Sorry? You struck me!", When = { Hurt = true }, Next = "HurtConfront" },
				{ Text = "...All right. But mind that tongue, {Sir}.", When = { Attitude = Calm } },
				{ Text = "Mm. Words are cheap, but I'll take them.", When = { Attitude = Calm } },
				{ Text = "You're lucky I like you, {Sir}.", When = { Attitude = Calm, Standing = Close } },
				{ Text = "Noted, swordsman. Don't make a habit of it.", When = { Attitude = Calm, Role = Guard } },
				{ Text = "Not now. I'm still angry.", When = { Attitude = Upset } },
				{ Text = "Keep your apology. Just leave me be.", When = { Attitude = { "Angry" } } },
			},
		},

		Goodbye = {
			Label = "Goodbye",
			Player = {
				"Take care.",
				"I'll be going.",
				"Farewell.",
				"Until next time.",
				{ Text = "Rest well.", When = { Time = { "Night" } } },
				"Be well.",
				"Until we meet again.",
				"I'll leave you be.",
				{ Text = "I'll leave you to your work.", When = { Role = Villager } },
				{ Text = "Good watch to you.", When = { Role = Guard } },
				{ Text = "Have a good day.", When = { Time = Daytime } },
				{ Text = "Good evening, then.", When = { Time = { "Evening" } } },
				{ Text = "Keep dry.", When = { Weather = { "Rain" } } },
				{ Text = "Stay warm.", When = { Weather = { "Snow" } } },
				{ Text = "Take care of yourself, {N}.", When = { Met = true, Standing = Close } },
				{ Text = "I'm leaving.", When = { Attitude = Upset } },
			},
			Replies = {
				{ Text = "The road's long. Walk it well.", When = { Role = Ronin, Attitude = Calm, Nature = AnyNature, Standing = Civil } },
				{ Text = "If we meet with swords out, no hard feelings.", When = { Role = Ronin, Attitude = Calm, Nature = AnyNature, Standing = Civil } },
				{ Text = "Mm. Go safely, {Sir}.", When = { Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Safe travels, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Move along, then.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Keep the peace, swordsman.", When = { Role = { "Guard" }, Nature = AnyNature, Standing = { "Stranger" }, Attitude = Calm } },
				{ Text = "Take care, {Sir}.", When = { Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm } },
				{ Text = "Until next time, {Sir}.", When = { Nature = AnyNature, Standing = { "Acquaintance" }, Attitude = Calm } },
				{ Text = "Come by again, {P}!", When = { Nature = AnyNature, Standing = Close, Met = true, Attitude = Calm } },
				{ Text = "Don't stay away too long, {Sir}.", When = { Nature = AnyNature, Standing = Close, Attitude = Calm } },
				{ Text = "Get home before dark, {Sir}.", When = { Nature = AnyNature, Time = { "Evening" }, Attitude = Calm, Standing = Known } },
				{ Text = "Mind the dark roads, {Sir}.", When = { Nature = AnyNature, Time = { "Night" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Stay warm out there, {Sir}.", When = { Nature = AnyNature, Weather = { "Snow" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Keep dry, {Sir}. If you can.", When = { Nature = AnyNature, Weather = { "Rain" }, Attitude = Calm, Standing = Civil } },
				{ Text = "It was an honor, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Repute = Honored, Attitude = Calm, Standing = Civil } },
				{ Text = "Don't forget my message for {T}, {Sir}.", When = { Nature = AnyNature, Favor = { "Active" }, Attitude = Calm } },
				{ Text = "Don't forget what I asked of you, {Sir}.", When = { Nature = AnyNature, Favor = { "Task" }, Attitude = Calm } },
				{ Text = "Farewell, {Sir}! M-mind the bandits.", When = { Role = { "Villager" }, Nature = { "Coward" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Y-yes. Goodbye, {Sir}...", When = { Role = { "Villager" }, Nature = { "Timid" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Thank you for your time, {Sir}. Forgive me for keeping you.", When = { Role = { "Villager" }, Nature = { "Meek" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Come back soon, {Sir}! I'll have more to tell.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Hm. Off with you, then.", When = { Role = { "Villager" }, Nature = { "Proud" }, Attitude = Calm, Standing = Civil } },
				{ Text = "*nods*", When = { Role = { "Villager" }, Nature = { "Stoic" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Watch your back out there, {Sir}.", When = { Role = { "Villager" }, Nature = { "Brave" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Finally.", When = { Attitude = Upset } },
				{ Text = "Good riddance.", When = { Attitude = Upset } },
				{ Text = "Hmph.", When = { Standing = { "Disliked", "Hated" } } },
				{ Text = "Back to the mud for me. Go safely, {Sir}.", When = { Job = { "rice farmer" }, Attitude = Calm, Standing = Civil } },
				{ Text = "If you pass the river, wave. I'll be there till dark.", When = { Job = { "fisherman" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Keep that edge clean, {Sir}.", When = { Job = { "blacksmith" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Come by early some morning, {Sir}. Tofu's best still warm.", When = { Job = { "tofu maker" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Mind your head under the eaves, {Sir}. Low beams everywhere.", When = { Job = { "carpenter" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Back to my worms. They sulk when I'm gone. Farewell, {Sir}.", When = { Job = { "silk farmer" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Come back when the new sake's ready, {Sir}. Maybe I'll spare a cup.", When = { Job = { "sake brewer" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Back up the hill for me. Breathe some clean air for me, {Sir}.", When = { Job = { "charcoal burner" }, Attitude = Calm, Standing = Civil } },
				{ Text = "May the road be kind to us both, {Sir}.", When = { Job = { "peddler", "porter" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Off you go, {Sir}. These hoops won't hammer themselves.", When = { Job = { "cooper" }, Attitude = Calm, Standing = Civil } },
				{ Text = "When those sandals give out, {Sir}, you know where I am.", When = { Job = { "sandal maker" }, Attitude = Calm, Standing = Civil } },
				{ Text = "If you need a crossing, you know where to find me. Farewell.", When = { Job = { "ferryman" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Travel light, {Sir}. That's a porter's only wisdom.", When = { Job = { "porter" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Keep out of the grove after dark, {Sir}. Not everything there is a tree.", When = { Job = { "woodcutter" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Farewell, {Sir}. The kiln won't wait.", When = { Job = { "potter" }, Attitude = Calm, Standing = Civil } },
				{ Text = "No umbrella? Then run, {Sir}. Ha!", When = { Job = { "umbrella maker" }, Attitude = Calm, Standing = Civil, Weather = { "Rain" } } },
				{ Text = "Walk under the lanterns, {Sir}. They're mine. They'll see you home.", When = { Job = { "lantern maker" }, Attitude = Calm, Standing = Civil, Time = Late } },
				{ Text = "Don't leave the village without eating at the teahouse, {Sir}.", When = { Job = { "cook" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Back to the loom. Farewell, {Sir}.", When = { Job = { "weaver" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Try not to tear anything before we meet again, {Sir}.", When = { Job = { "seamstress" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Please come again, {Sir}! The tea's always hot.", When = { Job = { "teahouse maid" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Drink something warm tonight, {Sir}. That's the herb seller's orders.", When = { Job = { "herb seller" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Go quickly, {Sir}, before the light goes.", When = { Role = Villager, Nature = { "Coward" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Farewell! And if anyone asks, we never spoke.", When = { Role = Villager, Nature = { "Coward" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Th-thank you for... talking to me.", When = { Role = Villager, Nature = { "Timid" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Please forgive anything I said wrong, {Sir}.", When = { Role = Villager, Nature = { "Meek" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Already? But I haven't told you about {Someone}'s roof yet!", When = { Role = Villager, Nature = { "Gossip" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Go on, then. I'll find out where you went anyway.", When = { Role = Villager, Nature = { "Gossip" }, Attitude = Calm, Standing = Civil } },
				{ Text = "You may go.", When = { Role = Villager, Nature = { "Proud" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Mind your manners in the village, {Sir}.", When = { Role = Villager, Nature = { "Proud" }, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "Mm. Go well.", When = { Role = Villager, Nature = { "Stoic" }, Attitude = Calm, Standing = Civil } },
				{ Text = "If you find trouble, shout. I'll come running.", When = { Role = Villager, Nature = { "Brave" }, Attitude = Calm, Standing = Known } },
				{ Text = "Go well, {Sir}. Bring me back a story.", When = { Role = Villager, Nature = { "Brave" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Stay out of trouble, swordsman.", When = { Role = Guard, Nature = AnyNature, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "Off with you. And keep that blade sheathed.", When = { Role = Guard, Nature = AnyNature, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "Watch the roads at dusk, {Sir}.", When = { Role = Guard, Nature = AnyNature, Attitude = Calm, Standing = Civil, Time = { "Evening" } } },
				{ Text = "I'll be here. I always am.", When = { Role = Guard, Nature = AnyNature, Attitude = Calm, Standing = Known } },
				{ Text = "If you see bandits, come get me first. I mean it.", When = { Role = Guard, Nature = { "Brave" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Come back with news, {Sir}. The post is so dull.", When = { Role = Guard, Nature = { "Gossip" }, Attitude = Calm, Standing = Civil } },
				{ Text = "G-go safely. And don't bring trouble back with you.", When = { Role = Guard, Nature = { "Coward", "Timid" }, Attitude = Calm, Standing = Civil } },
				{ Text = "*a stiff nod* Swordsman.", When = { Role = Guard, Nature = { "Stoic", "Proud" }, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "A good day's work to you, {Sir}.", When = { Nature = AnyNature, Attitude = Calm, Standing = Civil, Time = { "Morning" } } },
				{ Text = "Drink plenty of water, {Sir}. This heat fells strong men.", When = { Nature = AnyNature, Attitude = Calm, Standing = Civil, Season = { "Summer" }, Time = { "Day" } } },
				{ Text = "Enjoy the blossoms while they last, {Sir}.", When = { Nature = AnyNature, Attitude = Calm, Standing = Civil, Season = { "Spring" } } },
				{ Text = "Watch the sky, {Sir}. Autumn storms come quickly.", When = { Nature = AnyNature, Attitude = Calm, Standing = Civil, Season = { "Autumn" } } },
				{ Text = "Keep your hands in your sleeves, {Sir}. Frostbite is no joke.", When = { Nature = AnyNature, Attitude = Calm, Standing = Civil, Season = { "Winter" } } },
				{ Text = "Lantern-lit streets only, {Sir}. Bandits love the dark.", When = { Nature = AnyNature, Attitude = Calm, Standing = Civil, Time = { "Night" } } },
				{ Text = "Eat properly, {Sir}. You look thin.", When = { Role = Villager, Nature = AnyNature, Gender = { "Female" }, Attitude = Calm, Standing = Known } },
				{ Text = "Off you go. Don't get yourself killed, {Sir}.", When = { Role = Villager, Nature = AnyNature, Gender = { "Male" }, Attitude = Calm, Standing = Known } },
				{ Text = "Come back soon, {Sir}. I mean it.", When = { Nature = AnyNature, Attitude = Calm, Standing = Close } },
				{ Text = "The door's always open for you, {P}.", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Standing = Close, Met = true } },
				{ Text = "...Go, then.", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Repute = Mistrusted, Standing = { "Stranger" } } },
				{ Text = "Don't come back.", When = { Attitude = { "Angry" } } },
				{ Text = "*turns away without a word*", When = { Attitude = Upset } },
			},
		},

		NeverMind = {
			Label = "Never mind",
			Player = {
				"Forgive me. It's nothing.",
				"Nothing. Pardon the intrusion.",
				"Sorry. I took you for someone else.",
				"Ah, no. Carry on.",
				{ Text = "Don't let me keep you from your work.", When = { Role = Villager } },
				{ Text = "Nothing, watchman. Carry on.", When = { Role = Guard } },
			},
			Replies = {
				{ Text = "Hm? ...As you like, {Sir}.", When = { Nature = AnyNature, Attitude = Calm } },
				{ Text = "Mm.", When = { Nature = AnyNature, Attitude = Calm } },
				{ Text = "Then stop staring.", When = { Nature = AnyNature, Attitude = Upset } },
				{ Text = "Oh! Oh, good. I thought I'd done something.", When = { Nature = { "Coward" }, Attitude = Calm } },
				{ Text = "O-oh. All right...", When = { Nature = { "Timid" }, Attitude = Calm } },
				{ Text = "Of course, {Sir}. Forgive me for being in the way.", When = { Nature = { "Meek" }, Attitude = Calm } },
				{ Text = "Nothing? Nobody walks up for nothing. ...Hmm.", When = { Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "Then don't waste my time, {Sir}.", When = { Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "*shrugs and goes back to work*", When = { Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "Ha! Changed your mind? Come back when you find your tongue.", When = { Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "Then move along, swordsman.", When = { Role = Guard, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Staring at the Doshin is a poor way to pass the day.", When = { Role = Guard, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Then I'll get back to my weeds.", When = { Job = { "rice farmer" }, Attitude = Calm } },
				{ Text = "If you change your mind, there's tea, {Sir}.", When = { Job = { "teahouse maid", "cook" }, Attitude = Calm } },
				{ Text = "Nothing? Not even a comb? ...Pity.", When = { Job = { "peddler" }, Attitude = Calm } },
				{ Text = "*goes back to hammering*", When = { Job = { "blacksmith", "cooper", "carpenter" }, Attitude = Calm } },
				{ Text = "Then hush. You'll scare the fish.", When = { Job = { "fisherman" }, Attitude = Calm } },
				{ Text = "Then get out of the rain, {Sir}.", When = { Nature = AnyNature, Attitude = Calm, Weather = { "Rain" } } },
				{ Text = "Then get some sleep, {Sir}. It's late.", When = { Nature = AnyNature, Attitude = Calm, Time = { "Night" } } },
				{ Text = "Then leave.", When = { Nature = AnyNature, Attitude = Upset } },
				{ Text = "Good. Go.", When = { Nature = AnyNature, Attitude = Upset } },
			},
		},

		-- Menus: nothing is said, no turn is spent
		Back = {
			Label = "Back",
			Menu = true,
			Next = "Talk",
			NextWhenUpset = "Tense",
			Player = {},
			Replies = {},
		},

		-- Leaves its question about the favor for later.
		FavorAside = {
			Label = "Something else",
			Menu = true,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {},
			Replies = {},
		},

		BackRoot = {
			Label = "Back",
			Menu = true,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {},
			Replies = {},
		},

		TalkMenu = { Label = "Talk", Menu = true, Next = "Talk", Player = {}, Replies = {} },
		GestureMenu = { Label = "Gesture", Menu = true, Next = "Gesture", Player = {}, Replies = {} },
		PressMenu = { Label = "Press", Menu = true, Next = "Press", Player = {}, Replies = {} },

		-- Topics
		TopicPersonal = {
			Label = "About you",
			Show = { Standing = { "Stranger", "Acquaintance", "Friend", "Confidant" } },
			Next = "Personal",
			Player = {
				"Tell me about yourself.",
				"How are things with you?",
				"What's your story?",
				"Have you always lived here?",
				{ Text = "Tell me about yourself, {N}.", When = { Met = true } },
			},
			Replies = {
				{ Text = "Me? Only a {N.Job} here, {Sir}. But ask, if you're curious.", When = { Nature = AnyNature, Standing = Strangers, Met = false } },
				{ Text = "A stranger asking about me? That's new. Go on, {Sir}.", When = { Nature = AnyNature, Standing = Strangers, Met = false } },
				{ Text = "We've only just met, {Sir}, but ask what you like.", When = { Nature = AnyNature, Standing = Strangers, Met = true } },
				{ Text = "Me? What would you like to know, {Sir}?", When = { Nature = AnyNature, Standing = { "Acquaintance" } } },
				{ Text = "Ha! Where do I start, {Sir}?", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "M-me? There's not much to tell, {Sir}...", When = { Nature = { "Timid" }, Standing = Civil, Met = true } },
				{ Text = "About me? Nothing worth your time, {Sir}, truly.", When = { Nature = { "Coward" }, Standing = Civil, Met = true } },
				{ Text = "You're kind to ask, {Sir}. What would you like to know?", When = { Nature = { "Meek" }, Standing = Civil, Met = true } },
				{ Text = "Me? I'd rather talk about everyone else. But go on, ask.", When = { Nature = { "Gossip" }, Standing = Civil, Met = true } },
				{ Text = "My family was here before the temple bell. Ask what you like.", When = { Nature = { "Proud" }, Standing = Civil, Met = true } },
				{ Text = "Little to tell. Ask.", When = { Nature = { "Stoic" }, Standing = Civil, Met = true } },
				{ Text = "Ask away, {Sir}. I've nothing to hide.", When = { Nature = { "Brave" }, Standing = Civil, Met = true } },
				{ Text = "M-me? Why do you want to know, {Sir}? ...All right. Ask.", When = { Nature = { "Coward" }, Standing = Strangers } },
				{ Text = "Oh... about me? I... I suppose you can ask.", When = { Nature = { "Timid" }, Standing = Strangers } },
				{ Text = "There's little to say, {Sir}, but I'll answer what I can.", When = { Nature = { "Meek" }, Standing = Strangers } },
				{ Text = "Ha! Usually I'm the one asking. Fine. A question for a question.", When = { Nature = { "Gossip" }, Standing = Strangers } },
				{ Text = "You're forward, {Sir}. Well, I've nothing to be ashamed of. Ask.", When = { Nature = { "Proud" }, Standing = Strangers } },
				{ Text = "Hm. Ask, then.", When = { Nature = { "Stoic" }, Standing = Strangers } },
				{ Text = "Curious, are you? Good. Ask what you like, {Sir}.", When = { Nature = { "Brave" }, Standing = Strangers } },
				{ Text = "A {N.Job}'s life isn't very interesting, {Sir}. But go on.", When = { Role = Villager, Nature = AnyNature, Standing = Civil } },
				{ Text = "Customers don't often ask about me. What would you like to know?", When = { Job = { "teahouse maid", "cook" } } },
				{ Text = "Me? I've been everywhere and belong nowhere. Ask.", When = { Job = { "peddler", "porter" } } },
				{ Text = "Not many talk to the {N.Job}, {Sir}. Most just want something mended.", When = { Job = { "blacksmith", "cooper", "carpenter", "seamstress" } } },
				{ Text = "Evening's a good time for talk. Go on, {Sir}.", When = { Nature = AnyNature, Standing = Civil, Time = { "Evening" } } },
				{ Text = "Nothing else to do in this rain. Ask away.", When = { Nature = AnyNature, Standing = Civil, Weather = { "Rain" } } },
				{ Text = "About me? Well, since you asked so nicely...", When = { Nature = { "Gossip", "Meek" }, Standing = { "Acquaintance" } } },
				{ Text = "For you, {Sir}? Anything. Well, nearly anything.", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "You know most of it already, {Sir}. But ask.", When = { Nature = AnyNature, Standing = { "Confidant" } } },
			},
		},

		TopicGuardPersonal = {
			Label = "About you",
			Show = { Standing = Civil },
			Next = "Personal",
			Player = {
				"How long have you been in the Doshin?",
				"What's life like in the Doshin?",
				"Why did you join the Doshin?",
				"Does the village treat you well?",
				{ Text = "Long shift tonight?", When = { Time = Late } },
			},
			Replies = {
				{ Text = "You ask a lot for a stranger. ...Fine. What is it?", When = { Nature = AnyNature, Standing = { "Stranger" } } },
				{ Text = "Long enough. What would you know, {Sir}?", When = { Nature = AnyNature, Standing = { "Acquaintance" } } },
				{ Text = "Ha! Sit on the bench a while, {Sir}.", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "Me? Oh... three years. Too many. Why do you ask?", When = { Nature = { "Coward" }, Standing = { "Stranger" } } },
				{ Text = "I-I... not long, {Sir}. What did you want to know?", When = { Nature = { "Timid" }, Standing = { "Stranger" } } },
				{ Text = "There's little to say about a common watchman, {Sir}. But ask.", When = { Nature = { "Meek" }, Standing = { "Stranger" } } },
				{ Text = "Ha! A stranger asking about the Doshin! Sit, I'll tell you everything.", When = { Nature = { "Gossip" }, Standing = { "Stranger" } } },
				{ Text = "Since I was old enough to hold a spear. Ask your question.", When = { Nature = { "Proud" }, Standing = { "Stranger" } } },
				{ Text = "Long enough. Ask.", When = { Nature = { "Stoic" }, Standing = { "Stranger" } } },
				{ Text = "Long enough to have scars. Want to hear about them?", When = { Nature = { "Brave" }, Standing = { "Stranger" } } },
				{ Text = "Ten winters on this post, {Sir}. Ask what you like.", When = { Nature = AnyNature, Standing = Known } },
				{ Text = "Night watch makes anyone talkative. Go on.", When = { Nature = AnyNature, Standing = Civil, Time = { "Night" } } },
				{ Text = "Nothing to do in this rain but talk. Go on.", When = { Nature = AnyNature, Standing = Civil, Weather = { "Rain" } } },
			},
		},

		TopicVillage = {
			Label = "Village & news",
			Next = "VillageTalk",
			Player = {
				"What goes on around here?",
				"Tell me about the village.",
				"Anything I should know about this place?",
				{ Text = "What should a stranger know here?", When = { Role = Guard } },
				{ Text = "How are things in the village?", When = { Standing = Known } },
			},
			Replies = {
				"What would you know, {Sir}?",
				"Ask, {Sir}.",
				"Hm. What about it?",
				{ Text = "The village? Ask. The Doshin knows every alley.", When = { Role = Guard } },
				{ Text = "Curious about us, {Sir}? There's little to tell, but ask.", When = { Role = Villager, Standing = Strangers } },
				{ Text = "What would you like to know this time, {Sir}?", When = { Standing = Known } },
				{ Text = "Bon is coming. Ask anything, it's all anyone talks about.", When = { Season = { "Summer" } } },
				{ Text = "The harvest has everyone busy, but go on.", When = { Season = { "Autumn" } } },
				{ Text = "Winter's quiet. Ask while there's time to talk.", When = { Season = { "Winter" } } },
				{ Text = "Planting season. Ask quickly, {Sir}.", When = { Season = { "Spring" }, Role = Villager } },
				{ Text = "At this hour? Well... ask.", When = { Time = { "Night" } } },
				{ Text = "Nothing better to do in the rain. Go on.", When = { Weather = { "Rain" } } },
			},
		},

		-- About the NPC
		AskTrade = {
			Label = "What do you do?",
			Show = { Met = false },
			Once = "Trade",
			Trust = 1,
			Next = "Personal",
			Player = {
				"What do you do around here?",
				"What's your trade?",
				"What keeps you busy?",
				{ Text = "Is this where you work?", When = { Role = Villager } },
				{ Text = "So you're with the Doshin?", When = { Role = Guard } },
			},
			Replies = {
				{ Text = "I work at {N.Workplace}, {Sir}. Same as my parents before me.", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "I'm the {N.Job} here. It's honest work, at least.", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Oh, I... I work at {N.Workplace}, {Sir}. Nothing grand.", When = { Role = { "Villager" }, Nature = { "Timid", "Coward" }, Attitude = Calm } },
				{ Text = "Only a humble {N.Job}, {Sir}. Nothing worth your notice.", When = { Role = { "Villager" }, Nature = { "Meek" }, Attitude = Calm } },
				{ Text = "I'm the {N.Job}. Ask me who owes whom, though. That I know better.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "The best {N.Job} in {Village}. Ask anyone.", When = { Role = { "Villager" }, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "{N.Workplace}. Every day.", When = { Role = { "Villager" }, Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "I'm the {N.Job}, and I can swing more than a tool if bandits come.", When = { Role = { "Villager" }, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "I keep the peace. Obviously.", When = { Role = { "Guard" } } },
				{ Text = "None of your business.", When = { Attitude = Upset } },
				{ Text = "Rice, {Sir}. Planting, weeding, praying, harvesting. Then the tax men take their share.", When = { Job = { "rice farmer" }, Attitude = Calm } },
				{ Text = "I'm a carpenter. Right now it's the temple roof. Has been for two years.", When = { Job = { "carpenter" }, Attitude = Calm } },
				{ Text = "I fish the river. Carp, sweetfish, the odd eel when the kami are kind.", When = { Job = { "fisherman" }, Attitude = Calm } },
				{ Text = "I'm the smith. Hoes, sickles, nails... and the odd blade, when someone pays.", When = { Job = { "blacksmith" }, Attitude = Calm } },
				{ Text = "Tofu. Soak the beans at night, grind them before dawn. Every single day.", When = { Job = { "tofu maker" }, Attitude = Calm } },
				{ Text = "I keep silkworms. They eat mulberry day and night, so I pick it day and night.", When = { Job = { "silk farmer" }, Attitude = Calm } },
				{ Text = "I brew sake. Rice, water, koji and patience. Mostly patience.", When = { Job = { "sake brewer" }, Attitude = Calm } },
				{ Text = "I burn charcoal up the hill. Every hearth in the village owes me its warmth.", When = { Job = { "charcoal burner" }, Attitude = Calm } },
				{ Text = "I peddle. Needles, thread, medicine, charms. Whatever the road gives me.", When = { Job = { "peddler" }, Attitude = Calm } },
				{ Text = "I'm the cooper. Barrels for the brewer, tubs for the bathhouse.", When = { Job = { "cooper" }, Attitude = Calm } },
				{ Text = "I braid straw sandals. A pair lasts a traveler three days, which suits me fine.", When = { Job = { "sandal maker" }, Attitude = Calm } },
				{ Text = "I pole the ferry across the river. Been doing it since I could stand.", When = { Job = { "ferryman" }, Attitude = Calm } },
				{ Text = "I carry loads down the highway. Rice, sake, letters, whatever pays.", When = { Job = { "porter" }, Attitude = Calm } },
				{ Text = "I cut wood in the cedar grove. Only what the shrine allows, mind.", When = { Job = { "woodcutter" }, Attitude = Calm } },
				{ Text = "I throw pots. Bowls, jars, and the odd teacup for {Okami}.", When = { Job = { "potter" }, Attitude = Calm } },
				{ Text = "Oiled paper umbrellas. Bamboo ribs, persimmon oil, and a prayer for rain.", When = { Job = { "umbrella maker" }, Attitude = Calm } },
				{ Text = "I make paper lanterns. Bon is my busy season. The rest of the year, I paint.", When = { Job = { "lantern maker" }, Attitude = Calm } },
				{ Text = "I cook at the teahouse. Soba, rice, pickles, whatever's in season.", When = { Job = { "cook" }, Attitude = Calm } },
				{ Text = "I weave cotton, and some silk, at the loom house. My back pays for it.", When = { Job = { "weaver" }, Attitude = Calm } },
				{ Text = "I sew. Kimono, hems, patches. A swordsman's sleeves tear often enough.", When = { Job = { "seamstress" }, Attitude = Calm } },
				{ Text = "I serve at the teahouse, {Sir}. Tea, dango, and a smile for every customer.", When = { Job = { "teahouse maid" }, Attitude = Calm } },
				{ Text = "I gather and sell herbs. Mugwort, ginger, dokudami. Ask if something ails you.", When = { Job = { "herb seller" }, Attitude = Calm } },
				{ Text = "Me? I... I just work, {Sir}. I have nothing worth stealing.", When = { Role = Villager, Nature = { "Coward" }, Attitude = Calm } },
				{ Text = "Oh, a little of this, a little of that. Mostly, I listen.", When = { Role = Villager, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "The Doshin. Day and night, rain and snow.", When = { Role = Guard } },
				{ Text = "I stand here so the village can sleep.", When = { Role = Guard } },
				{ Text = "I break up fights, chase thieves and listen to complaints. Mostly complaints.", When = { Role = Guard } },
			},
		},

		AskWork = {
			Label = "Ask about work",
			Trust = 1,
			Action = "Work",
			Next = "WorkFollow",
			Player = {
				"How goes the work?",
				"How are things at {N.Workplace}?",
				"Busy day?",
				"Hard work today?",
				{ Text = "Long watch?", When = { Role = Guard } },
				{ Text = "Is the work going well?", When = { Role = Villager } },
			},
			Replies = {
				{ Text = "Too much work, too little rice. Same as always, {Sir}.", When = { Role = { "Villager" } } },
				{ Text = "Busy enough, {Sir}.", When = { Role = { "Villager" } } },
				{ Text = "A quiet watch, so far.", When = { Role = { "Guard" } } },
				{ Text = "Work's work, {Sir}. Why would a swordsman ask?", When = { Role = Villager, Standing = Strangers } },
				{ Text = "Busy. I'd show you, but you'd only get dirty.", When = { Role = Villager, Standing = Strangers } },
				{ Text = "Hard, but honest. You know how it goes by now, {Sir}.", When = { Role = Villager, Standing = Known } },
				{ Text = "Slow, with this rain. Everything's soaked.", When = { Role = Villager, Weather = { "Rain" } } },
				{ Text = "Snow slows everything but the tax collector.", When = { Role = Villager, Weather = { "Snow" } } },
				{ Text = "Planting season. No one rests till the seedlings are in.", When = { Role = Villager, Season = { "Spring" } } },
				{ Text = "Harvest. We sleep when it's done, {Sir}.", When = { Role = Villager, Season = { "Autumn" } } },
				{ Text = "Walk, watch, walk again.", When = { Role = Guard } },
				{ Text = "Night watch. Long, cold and dull, if we're lucky.", When = { Role = Guard, Time = Late } },
				{ Text = "The Doshin's work isn't for strangers' ears.", When = { Role = Guard, Standing = Strangers } },
			},
		},

		AskHow = {
			Label = "Ask how they fare",
			Show = { Standing = Civil },
			Trust = 1,
			Next = "Personal",
			Player = {
				"How are you holding up?",
				"You look tired. Is all well?",
				"How have you been?",
				"Everything all right?",
				{ Text = "Can't sleep?", When = { Time = { "Night" } } },
				{ Text = "Staying dry?", When = { Weather = { "Rain" } } },
				{ Text = "Cold enough for you?", When = { Weather = { "Snow" } } },
			},
			Replies = {
				{ Text = "Getting by, {Sir}. The tax men come soon, so everyone's on edge.", When = { Role = { "Villager" }, Nature = AnyNature } },
				{ Text = "Tired, but alive. Can't ask for more these days.", When = { Nature = AnyNature } },
				{ Text = "Better, now that someone asked.", When = { Nature = AnyNature } },
				{ Text = "Freezing. My fingers won't stop shaking.", When = { Nature = AnyNature, Weather = { "Snow" } } },
				{ Text = "This heat will be the death of me.", When = { Nature = AnyNature, Season = { "Summer" }, Weather = { "Clear" } } },
				{ Text = "Damp to the bone, {Sir}. But the paddies are glad of it.", When = { Nature = AnyNature, Weather = { "Rain" } } },
				{ Text = "The 210th day came and went, and my roof's still on. I'm content.", When = { Role = { "Villager" }, Nature = AnyNature, Season = { "Autumn" } } },
				{ Text = "Still carrying what I told you, {Sir}. But I manage.", When = { Nature = AnyNature, Told = "FactWorry" } },
				{ Text = "Sore feet, cold rice and a long watch. The usual.", When = { Role = { "Guard" }, Nature = AnyNature } },
				{ Text = "Jumping at every shadow, {Sir}. Bandits, tax men... all of it.", When = { Nature = { "Coward" } } },
				{ Text = "I... I'm well enough, {Sir}. Thank you for asking.", When = { Nature = { "Timid" } } },
				{ Text = "Oh, don't trouble yourself over me, {Sir}. I'm fine.", When = { Nature = { "Meek" } } },
				{ Text = "Me? Fine! But {Someone}... now there's a story.", When = { Nature = { "Gossip" } } },
				{ Text = "Well enough. I don't complain.", When = { Nature = { "Proud" } } },
				{ Text = "I endure. Like everyone.", When = { Nature = { "Stoic" } } },
				{ Text = "Never better. Let trouble come.", When = { Nature = { "Brave" } } },
				{ Text = "Well enough, {Sir}. Kind of a stranger to ask.", When = { Nature = AnyNature, Standing = { "Stranger" } } },
				{ Text = "Fine, fine. Why, do I look ill?", When = { Nature = AnyNature, Standing = { "Stranger" } } },
				{ Text = "Me? F-fine! Why? Has something happened?", When = { Nature = { "Coward" }, Standing = { "Stranger" } } },
				{ Text = "Oh... no one's asked me that in a long while.", When = { Nature = { "Timid" }, Standing = { "Stranger" } } },
				{ Text = "You needn't worry about the likes of me, {Sir}.", When = { Nature = { "Meek" }, Standing = { "Stranger" } } },
				{ Text = "Better than {Woman}, I'll tell you that much! But that's another story.", When = { Nature = { "Gossip" }, Standing = { "Stranger" } } },
				{ Text = "I hardly see why that concerns you, {Sir}. But well, since you ask.", When = { Nature = { "Proud" }, Standing = { "Stranger" } } },
				{ Text = "Alive.", When = { Nature = { "Stoic" }, Standing = { "Stranger" } } },
				{ Text = "Strong as an ox, {Sir}. And you?", When = { Nature = { "Brave" }, Standing = { "Stranger" } } },
				{ Text = "My back aches from bending over seedlings, but the rice is green.", When = { Job = { "rice farmer" }, Season = { "Spring", "Summer" } } },
				{ Text = "Tired. Every stalk must be cut and hung before the rains come.", When = { Job = { "rice farmer" }, Season = { "Autumn" } } },
				{ Text = "Wet to the knees as always. But the nets came back full this morning.", When = { Job = { "fisherman" } } },
				{ Text = "Burned my arm on the forge again. Otherwise, fine.", When = { Job = { "blacksmith" } } },
				{ Text = "Hit my thumb twice before noon. It's going to be that sort of day.", When = { Job = { "carpenter" } } },
				{ Text = "Sleepy. I was grinding beans before the first rooster.", When = { Job = { "tofu maker" } } },
				{ Text = "Worried. The worms aren't eating the way they should.", When = { Job = { "silk farmer" } } },
				{ Text = "Cold hands and a warm heart, {Sir}. It's brewing season.", When = { Job = { "sake brewer" }, Season = { "Winter" } } },
				{ Text = "My nose is ruined by the koji, but otherwise I'm well.", When = { Job = { "sake brewer" } } },
				{ Text = "Coughing, as always. Comes with the kilns.", When = { Job = { "charcoal burner" } } },
				{ Text = "Sore feet, heavy pack, light purse. A peddler's life.", When = { Job = { "peddler" } } },
				{ Text = "My hands are all splinters, but the barrels hold.", When = { Job = { "cooper" } } },
				{ Text = "Fingers raw from the straw. They'll heal by spring.", When = { Job = { "sandal maker" } } },
				{ Text = "The river's angry. I'm not crossing till it calms, whoever asks.", When = { Job = { "ferryman" }, Weather = { "Rain" } } },
				{ Text = "Arms like rope and a back like a bow. Fine, {Sir}.", When = { Job = { "ferryman" } } },
				{ Text = "My shoulders creak like an old cart. I'll live.", When = { Job = { "porter" } } },
				{ Text = "Nearly lost a foot to a falling branch. The kami were with me.", When = { Job = { "woodcutter" } } },
				{ Text = "A whole firing cracked. I'll start again tomorrow.", When = { Job = { "potter" } } },
				{ Text = "Dry weather. Nobody buys umbrellas. I'm poorer, thank you for asking.", When = { Job = { "umbrella maker" }, Weather = { "Clear" } } },
				{ Text = "Rain! Business is wonderful, {Sir}.", When = { Job = { "umbrella maker" }, Weather = { "Rain" } } },
				{ Text = "Busy, busy. Bon is coming and everyone wants a lantern.", When = { Job = { "lantern maker" }, Season = { "Summer" } } },
				{ Text = "Burned the rice this morning. {Okami} hasn't stopped scolding.", When = { Job = { "cook" } } },
				{ Text = "My eyes are tired from the loom. The cloth is beautiful, though.", When = { Job = { "weaver" } } },
				{ Text = "Pricked my finger twenty times today. Twenty-one, now I think of it.", When = { Job = { "seamstress" } } },
				{ Text = "My feet ache, but the customers were kind today.", When = { Job = { "teahouse maid" }, Time = Daytime } },
				{ Text = "Long day. A drunk spilled tea on me twice.", When = { Job = { "teahouse maid" }, Time = Late } },
				{ Text = "Healthy as a horse. It wouldn't do for the herb seller to look sickly.", When = { Job = { "herb seller" } } },
				{ Text = "Nervous, honestly. Every shadow could be a bandit.", When = { Role = Guard, Nature = { "Coward", "Timid" } } },
				{ Text = "Restless. Nothing's happened for days.", When = { Role = Guard, Nature = { "Brave" } } },
				{ Text = "The Doshin doesn't complain, {Sir}.", When = { Role = Guard, Nature = { "Proud", "Stoic" } } },
				{ Text = "Tired. {Someone} was shouting at his neighbours half the night.", When = { Role = Guard, Nature = { "Gossip" } } },
				{ Text = "The blossoms make everyone a little foolish. Me too.", When = { Nature = AnyNature, Season = { "Spring" }, Standing = Known } },
				{ Text = "Wrapped in every layer I own and still cold.", When = { Nature = AnyNature, Season = { "Winter" } } },
				{ Text = "Barely awake, {Sir}. Ask me again after some tea.", When = { Nature = AnyNature, Time = { "Morning" } } },
				{ Text = "Sleepy. You should be too, at this hour.", When = { Nature = AnyNature, Time = { "Night" } } },
				{ Text = "Tired. The house, the work, the children... it never stops.", When = { Role = Villager, Nature = AnyNature, Gender = { "Female" }, Standing = Known } },
				{ Text = "Fine. A cup of sake would make me finer.", When = { Role = Villager, Nature = AnyNature, Gender = { "Male" }, Standing = Known } },
				{ Text = "Better for seeing you, {Sir}. Truly.", When = { Nature = AnyNature, Standing = Close } },
			},
		},

		AskFamily = {
			Label = "Ask about family",
			Show = { Standing = Civil },
			Trust = 1,
			Action = "Fact",
			Fact = "Family",
			Next = "FamilyFollow",
			Player = {
				"How is your family?",
				"Is everyone well at home?",
				"How are your people?",
				{ Text = "Do you have family here?", When = { Standing = Strangers } },
			},
			Replies = {
				"They're well, thank you, {Sir}.",
				"Fine, fine. The children grow too fast.",
				{ Text = "My family? They're well, {Sir}. That's all I'll tell a stranger.", When = { Standing = Strangers } },
				{ Text = "Why would a swordsman ask after my family? ...They're well.", When = { Standing = Strangers } },
				{ Text = "Everyone's healthy, thank the kami.", When = { Standing = Known } },
				{ Text = "Noisy as ever. I wouldn't have it any other way.", When = { Standing = Known } },
			},
		},

		AskWorries = {
			Label = "Something on your mind?",
			Show = { Standing = Known, Untold = "FactWorry" },
			Trust = 1,
			Action = "Fact",
			Fact = "Worry",
			Next = "WorriesFollow",
			Player = { "Something's on your mind. I can tell.", "You seem troubled, {N}." },
			Replies = { "Nothing I'd burden you with, {Sir}.", "Only the usual worries. Rice and taxes." },
		},

		AskSecret = {
			Label = "Tell me something true",
			Show = { Standing = Close },
			Action = "Fact",
			Fact = "Secret",
			Next = "SecretFollow",
			Player = { "Is there anything you've never told anyone?", "You can trust me, {N}." },
			Replies = { "Some things are best left unsaid, {Sir}.", "Another time, perhaps. Not here." },
		},

		-- Follow-ups
		OfferWorkHelp = {
			Label = "Offer a hand",
			Mood = 8,
			Trust = 2,
			Next = "Chat",
			Player = { "Need a hand with that?", "I could help, if you like." },
			Replies = {
				{ Text = "Kind of you, {Sir}, but I manage. Been doing it all my life.", When = { Nature = AnyNature, Standing = Strangers } },
				{ Text = "Ha! Come by {N.Workplace} at dawn, then. Bring strong arms.", When = { Nature = AnyNature, Standing = Known } },
				{ Text = "A swordsman doing honest work? Now that I'd like to see.", When = { Nature = AnyNature, Standing = Known } },
				{ Text = "That's... very kind, {Sir}. Truly, I'm fine.", When = { Nature = { "Coward" } } },
				{ Text = "Oh! N-no, {Sir}, I couldn't let you...", When = { Nature = { "Timid" } } },
				{ Text = "A samurai's hands, on my work? I couldn't allow it, {Sir}.", When = { Nature = { "Meek" } } },
				{ Text = "You? Helping at {N.Workplace}? The whole village would talk!", When = { Nature = { "Gossip" } } },
				{ Text = "I need no help with my own trade, {Sir}.", When = { Nature = { "Proud" } } },
				{ Text = "Mm. Another time, perhaps.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! I'll hold you to that, {Sir}. Dawn, at {N.Workplace}.", When = { Nature = { "Brave" } } },
			},
		},

		MockWork = {
			Label = "Tease",
			Trust = -4,
			Mood = -8,
			Stress = 15,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Sounds dull.", "That's all? I'd go mad." },
			Replies = {
				"Easy to say for one who's never pulled a weed.",
				"Someone has to fill your rice bowl, {Sir}.",
				{ Text = "Ha! Says the one with no work at all, {Sir}.", When = { Standing = Close } },
			},
		},

		WishWell = {
			Label = "Wish them well",
			Mood = 10,
			Trust = 2,
			Next = "Chat",
			Player = {
				"Give them my best.",
				"May the kami watch over them.",
				"I hope they stay well.",
				{ Text = "Tell them a friend asked after them.", When = { Standing = Close } },
			},
			Replies = {
				{ Text = "That's kind of you. I'll tell them.", When = { Nature = AnyNature } },
				{ Text = "Thank you, {Sir}. Truly.", When = { Nature = AnyNature } },
				{ Text = "You have a good heart, {Sir}.", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "Oh! Thank you, {Sir}. That's kind.", When = { Nature = { "Coward" } } },
				{ Text = "Th-thank you, {Sir}. I'll tell them.", When = { Nature = { "Timid" } } },
				{ Text = "You're too kind, {Sir}. Far too kind.", When = { Nature = { "Meek" } } },
				{ Text = "A swordsman sends his blessing! They'll never believe it.", When = { Nature = { "Gossip" } } },
				{ Text = "Hm. My family thanks you.", When = { Nature = { "Proud" } } },
				{ Text = "*bows* Thank you.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! I'll pass it on, {Sir}.", When = { Nature = { "Brave" } } },
				{ Text = "Kind words from a stranger. I'll pass them on.", When = { Nature = AnyNature, Standing = Strangers } },
				{ Text = "They ask after you too, {Sir}. Often.", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "I'll tell them a kind swordsman asked after them. They'll be pleased.", When = { Role = Villager, Nature = AnyNature, Gender = { "Female" } } },
				{ Text = "Ha! The old ones will want to feed you for that.", When = { Role = Villager, Nature = AnyNature, Gender = { "Male" } } },
				{ Text = "May the kami watch our fields too, while they're at it.", When = { Job = { "rice farmer" } } },
				{ Text = "I'll tell them at supper. If I'm ever home for supper.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Oh! Wait till I tell them. They'll talk of nothing else for days.", When = { Nature = { "Gossip" } } },
				{ Text = "That... that means a lot, {Sir}.", When = { Nature = { "Timid", "Meek" }, Standing = Known } },
				{ Text = "Mm. Good of you.", When = { Nature = { "Stoic", "Proud" } } },
			},
		},

		MockFamily = {
			Label = "Make a joke",
			Trust = -10,
			Mood = -15,
			Stress = 25,
			Next = "Tense",
			Player = { "Sounds like a family of fools.", "Your {N.SpouseWord} could do better." },
			Replies = { "Say that again about my family. I dare you.", "Leave my family out of your mouth!" },
		},

		Reassure = {
			Label = "Reassure",
			Mood = 10,
			Trust = 2,
			Next = "Chat",
			Player = {
				"It will work out. It always does.",
				"You're stronger than you think, {N}.",
				"This too shall pass.",
				"You're not alone in this, {N}.",
			},
			Replies = {
				{ Text = "...I hope you're right.", When = { Nature = AnyNature } },
				{ Text = "Thank you, {Sir}. I needed to hear that.", When = { Nature = AnyNature } },
				{ Text = "Ha. Easy to say. But thank you.", When = { Nature = AnyNature } },
				{ Text = "I wish I had your courage, {Sir}.", When = { Nature = { "Coward" } } },
				{ Text = "You think so? ...Thank you, {Sir}.", When = { Nature = { "Timid" } } },
				{ Text = "You're kind to say so, {Sir}.", When = { Nature = { "Meek" } } },
				{ Text = "From your mouth to the kami's ears, {Sir}.", When = { Nature = { "Gossip" } } },
				{ Text = "I don't need pity. ...But thank you.", When = { Nature = { "Proud" } } },
				{ Text = "Fall seven times, rise eight. I know.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! You're right. I won't be beaten by it.", When = { Nature = { "Brave" } } },
				{ Text = "Strange, taking comfort from a stranger. But I do.", When = { Nature = AnyNature, Standing = Strangers } },
				{ Text = "You always know what to say, {Sir}.", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "Rice grows back after a flood. I suppose I can too.", When = { Job = { "rice farmer" } } },
				{ Text = "The river always calms in the end. ...You're right.", When = { Job = { "fisherman", "ferryman" } } },
				{ Text = "Even cracked pots hold water, if you mend them right. Thank you.", When = { Job = { "potter", "cooper" } } },
				{ Text = "Things look darker at night. Maybe tomorrow will be kinder.", When = { Nature = AnyNature, Time = Late } },
				{ Text = "...You're right. I'm being a coward. More than usual.", When = { Nature = { "Coward" } } },
				{ Text = "I'll... I'll try to believe that.", When = { Nature = { "Timid", "Meek" } } },
				{ Text = "Don't tell anyone I needed to hear that.", When = { Nature = { "Proud", "Gossip" } } },
				{ Text = "*nods slowly* ...Yes.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Right. Let it come, then.", When = { Nature = { "Brave" } } },
			},
		},

		KeepSecret = {
			Label = "Your secret's safe",
			Mood = 10,
			Next = "Chat",
			Player = {
				"Your secret's safe with me.",
				"I won't tell a soul.",
				"It goes no further than me.",
				"I'll take it to my grave.",
			},
			Replies = {
				{ Text = "I know. That's why I told you.", When = { Nature = AnyNature } },
				{ Text = "Good. Not a word, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "If it gets out, I'm finished. Please.", When = { Nature = { "Coward" } } },
				{ Text = "P-please... not a soul.", When = { Nature = { "Timid" } } },
				{ Text = "Thank you, {Sir}. Forgive me for burdening you.", When = { Nature = { "Meek" } } },
				{ Text = "Funny, coming to me with a promise like that. ...Thank you, {Sir}.", When = { Nature = { "Gossip" } } },
				{ Text = "I'd expect nothing less.", When = { Nature = { "Proud" } } },
				{ Text = "*nods once*", When = { Nature = { "Stoic" } } },
				{ Text = "I know. I trust you, {Sir}.", When = { Nature = { "Brave" } } },
				{ Text = "I know, {Sir}. I'd trust no one else with it.", When = { Nature = AnyNature, Standing = Close } },
				{ Text = "If the captain hears of it, I'm finished. Remember that.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Ha! A secret kept, in this village? You'd be the first.", When = { Nature = { "Gossip" } } },
				{ Text = "Thank you. I feel lighter already.", When = { Nature = { "Coward", "Timid", "Meek" } } },
				{ Text = "See that you do.", When = { Nature = { "Proud" } } },
				{ Text = "Good. Then it's done.", When = { Nature = { "Stoic", "Brave" } } },
			},
		},

		-- The village
		AskNews = {
			Label = "Any news?",
			Action = "Rumor",
			Next = "NewsFollow",
			Branches = {
				Enough = {
					{ Text = "That's all I'd tell a stranger, {Sir}.", When = { Standing = Strangers } },
					{ Text = "Nothing more that I know of, {Sir}.", When = { Standing = Known } },
					{ Text = "My tongue's run dry, {Sir}. Ask someone else.", When = { Standing = Known } },
					{ Text = "Ask me again when I know your face better, {Sir}.", When = { Standing = Strangers } },
					{ Text = "I don't spread tales to strangers, {Sir}.", When = { Standing = Strangers, Role = Villager } },
					{ Text = "The Doshin doesn't gossip with strangers.", When = { Standing = Strangers, Role = Guard } },
					{ Text = "That's all I have. Try the well, or the teahouse.", When = { Standing = Known, Role = Villager } },
					{ Text = "My ears haven't caught anything else, {Sir}.", When = { Standing = Known } },
					{ Text = "That's all I can say without the captain hearing.", When = { Standing = Known, Role = Guard } },
				},
			},
			Player = {
				"Heard anything of note?",
				"What's the talk of the village?",
				"Anything interesting lately?",
				"What are people saying?",
				{ Text = "Anything the Doshin is keeping an eye on?", When = { Role = Guard } },
			},
			Replies = { "Nothing worth telling, {Sir}.", "Quiet times. Thank the kami." },
		},

		AskMore = {
			Label = "Tell me more",
			Action = "RumorDetail",
			Needs = "TopicMore",
			Next = "NewsFollow",
			Player = { "Tell me more.", "And then?" },
			Replies = {
				{ Text = "That's all I'd tell a stranger.", When = { Standing = Strangers } },
				{ Text = "That's all I know, {Sir}.", When = { Standing = Known } },
			},
		},

		PromiseHelp = {
			Label = "I'll handle it",
			Gesture = "NodYes",
			Mood = 6,
			Next = "Chat",
			Player = { "Perhaps I'll look into it.", "Leave it to me." },
			Replies = {
				"You? ...Well, someone has to.",
				"Be careful. The last brave one came back on a door.",
				{ Text = "I believe you would, {Sir}.", When = { Standing = Close } },
			},
		},

		AskPlace = {
			Label = "About {Village}",
			Next = "VillageTalk",
			Player = {
				"What is {Village} like?",
				"Have you lived here long?",
				"Is it always this quiet?",
				"What's it like to live here?",
			},
			Replies = {
				"{Village}? A handful of huts, once. Then Lord Oda built his castle here, and look at us now.",
				"A quiet place. Rice, festivals, and too much gossip.",
				{ Text = "All my life. My father, his father... we're all buried by the temple.", When = { Standing = Known } },
				{ Text = "Wait for Bon, {Sir}. The whole village dances under the lanterns.", When = { Season = { "Summer" } } },
				"Rice in the paddies, tea at {Okami}'s, gossip at the well. That's us, {Sir}.",
				"The town's grown, but the shrine's old. Older than Lord Oda's castle by centuries.",
				{ Text = "It's a quiet place, {Sir}. We'd like it to stay quiet.", When = { Standing = Strangers } },
				{ Text = "Peaceful, mostly. The Doshin keeps it that way.", When = { Role = Guard } },
				{ Text = "Come back when the cherry trees by the shrine bloom. Nowhere prettier.", When = { Season = { "Spring" } } },
				{ Text = "Gold paddies and red maples. Autumn suits us.", When = { Season = { "Autumn" } } },
				{ Text = "Snowed in half the winter. We drink and tell ghost stories.", When = { Season = { "Winter" } } },
				{ Text = "Been here all my life. I know every crack in every wall.", When = { Standing = Known } },
				{ Text = "Old place. They say a fox spirit once lived by the well.", When = { Standing = Known }, More = { "My grandmother swore she saw it.", "Of course, she also swore she saw the headman sober." } },
			},
		},

		AskHeadman = {
			Action = "Opinion",
			Topic = "Headman",
			Label = "The headman",
			Next = "VillageTalk",
			Player = {
				"What about the headman?",
				"Who runs things here?",
			},
			Replies = {
				"Headman {Headman}? Rich, stubborn, but fair. Mostly.",
				"{Headman} settles our quarrels. Not always the way we'd like.",
				{ Text = "The headman? You'd do well to bow to {Headman}, {Sir}.", When = { Standing = Strangers } },
			},
		},

		AskTemple = {
			Action = "Opinion",
			Topic = "Priest",
			Label = "The temple",
			Next = "VillageTalk",
			Player = {
				"And the temple?",
				"Who keeps the temple?",
			},
			Replies = {
				"Priest {Priest} keeps the temple. The bell wakes us all at dawn.",
				"{Priest} prays for us all. Someone has to.",
				{ Text = "Go and light some incense, {Sir}. The dead like visitors.", When = { Standing = Known } },
			},
		},

		AskTeahouse = {
			Action = "Opinion",
			Topic = "Teahouse",
			Label = "The teahouse",
			Next = "VillageTalk",
			Player = {
				"Where can I get something to eat?",
				"Is there a teahouse here?",
			},
			Replies = {
				"{Okami}'s teahouse, by the main road.",
				{ Text = "The teahouse. A hot bowl of soba will warm your bones, {Sir}.", When = { Season = { "Winter" } } },
				"Try {Okami}'s teahouse. The dango alone are worth the walk.",
				{ Text = "The teahouse, {Sir}. Cold barley tea will save your life in this heat.", When = { Season = { "Summer" } } },
			},
		},

		AskWhere = {
			Label = "Where?",
			Action = "RumorDetail",
			Needs = "TopicWhere",
			Next = "NewsFollow",
			Player = { "Where was this?", "Where, exactly?" },
			Replies = { "..." },
		},

		AskWho = {
			Label = "Who says so?",
			Action = "RumorDetail",
			Needs = "TopicWho",
			Next = "NewsFollow",
			Player = { "Who told you that?", "Who says so?" },
			Replies = { "..." },
		},

		AskNewsMore = {
			Label = "Anything else?",
			Action = "Rumor",
			Next = "NewsFollow",
			Player = { "Anything else going on?", "What else do people say?" },
			Replies = { "..." },
			Branches = {
				Enough = {
					{ Text = "That's all I know, {Sir}.", When = { Standing = Known } },
					{ Text = "I've said enough to a stranger, {Sir}.", When = { Standing = Strangers } },
					{ Text = "That's the lot, {Sir}. Even I run out eventually.", When = { Standing = Known } },
					{ Text = "Enough tales for one day, {Sir}.", When = { Standing = Strangers } },
				},
			},
		},

		HelpTopic = {
			Label = "Offer to help",
			Gesture = "NodYes",
			Needs = "TopicHook",
			Action = "HelpWithTopic",
			Next = "Talk",
			Mood = 5,
			Player = {
				"Perhaps I can help with that.",
				"Let me see what I can do.",
				"I could look into it.",
				"Let me take care of it.",
			},
			Replies = {
				"Kind of you, {Sir}, but there's nothing to be done for now.",
				{ Text = "You'd do that? ...Another time, perhaps.", When = { Standing = Known } },
				{ Text = "That's kind, {Sir}, but I couldn't ask a stranger. Not yet.", When = { Standing = Strangers } },
				{ Text = "Let me think on it, {Sir}. Ask me again later.", When = { Standing = Known } },
				"Not just now. But thank you for caring.",
				{ Text = "The Doshin will deal with it. For now.", When = { Role = Guard } },
			},
		},

		AskWorriesSake = {
			Label = "Something on your mind?",
			Show = { Standing = { "Stranger" }, Flag = "Sake", Untold = "FactWorry" },
			Action = "Fact",
			Fact = "Worry",
			Trust = 1,
			Next = "WorriesFollow",
			Player = { "Sake loosens the tongue. What troubles you?", "Go on, tell me what's eating at you." },
			Replies = { "...It's nothing, {Sir}." },
		},

		AskWorryAgain = {
			Label = "About your worry...",
			Show = { Told = "FactWorry" },
			Action = "Fact",
			Fact = "Worry",
			Next = "WorriesFollow",
			Player = { "About what you told me last time...", "Is that trouble of yours any better?" },
			Replies = { "...Still the same, {Sir}." },
		},

		AskDoctor = {
			Label = "The doctor",
			Action = "Opinion",
			Topic = "Doctor",
			Next = "VillageTalk",
			Player = {
				"What about the doctor?",
				"Is there a doctor here?",
			},
			Replies = {
				"Doctor {Doctor}? He does what he can with his herbs, {Sir}.",
				"{Doctor} has set half the bones in the village. Mine twice.",
				"If you're hurt, go to {Doctor}. If you're dying, go to the temple.",
			},
		},

		AskMagistrate = {
			Label = "The magistrate",
			Action = "Opinion",
			Topic = "Magistrate",
			Next = "VillageTalk",
			Player = {
				"And the magistrate?",
				"Who answers for the lord's law here?",
			},
			Replies = {
				"Magistrate {Magistrate} collects the lord's rice. That's all a farmer needs to know.",
				"{Magistrate} counts every grain of rice. And every coin, I'd wager.",
				{ Text = "The magistrate isn't spoken of lightly, {Sir}. Not to strangers.", When = { Standing = Strangers } },
			},
		},

		AskLender = {
			Label = "The moneylender",
			Action = "Opinion",
			Topic = "Lender",
			Next = "VillageTalk",
			Player = {
				"Who lends money around here?",
				"Is there a moneylender in the village?",
			},
			Replies = {
				"{Lender}. Half the village owes him. Don't be the other half, {Sir}.",
				"{Lender} smiles when you borrow and smiles wider when you can't pay.",
				"Borrow from {Lender} in spring, and you'll pay with your harvest.",
			},
		},

		AskGuardsOpinion = {
			Label = "The Doshin",
			Action = "Opinion",
			Topic = "Guards",
			Next = "VillageTalk",
			Player = {
				"What do you make of the Doshin?",
				"Are the guards any good?",
			},
			Replies = {
				"They keep the peace, {Sir}. Most days.",
				"Some are honest. Some sleep at the post. Same as anywhere, {Sir}.",
				"When bandits came last year, the Doshin stood. That counts for something.",
			},
		},

		AskRonin = {
			Label = "Ronin",
			Action = "Opinion",
			Topic = "Ronin",
			Next = "VillageTalk",
			Player = {
				"What do people here think of ronin?",
				"Do many ronin pass through?",
			},
			Replies = {
				"Masterless men... some hungry, some dangerous. Most are both, {Sir}.",
				"A ronin stole {Someone}'s chickens last winter. Another chased the thief off.",
				{ Text = "No offense, {Sir}, but swords without masters make people nervous.", When = { Standing = Strangers } },
			},
		},

		-- Gestures
		Bow = {
			Label = "Bow",
			Trust = 1,
			Mood = 5,
			Stress = -15,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"*bows*",
				"*bows politely*",
				"*bows slightly*",
				"*inclines the head*",
				{ Text = "*bows with a smile*", When = { Standing = Close } },
			},
			Replies = {
				{ Text = "*bows back* {SirCap}.", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "*bows low* You honor me, {Sir}.", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm, Repute = Honored } },
				{ Text = "*returns a curt nod*", When = { Role = { "Guard" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "*bows back, stiffly* {SirCap}.", When = { Role = { "Guard" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "Oh! *bows lower* You honor me, {Sir}.", When = { Role = { "Villager" }, Nature = { "Coward" }, Attitude = Calm } },
				{ Text = "*bows hastily, nearly losing balance*", When = { Role = { "Villager" }, Nature = { "Timid" }, Attitude = Calm } },
				{ Text = "*bows deeper than you did* {SirCap}.", When = { Role = { "Villager" }, Nature = { "Meek" }, Attitude = Calm } },
				{ Text = "*bows* Such manners! Not like the other swordsmen, {Sir}.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "Hmph. At least you have manners.", When = { Role = { "Villager" }, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "*returns the bow, exactly as deep*", When = { Role = { "Villager" }, Nature = { "Stoic" }, Attitude = Calm } },
				{ Text = "*bows back with a grin* {SirCap}.", When = { Role = { "Villager" }, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "A bow won't undo it, {Sir}.", When = { Attitude = Upset } },
				{ Text = "*bows* Polite! Not like the last ronin who came through.", When = { Role = Guard, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "*acknowledges the bow with the barest nod*", When = { Role = Guard, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "*bows back, grinning* Good form, swordsman.", When = { Role = Guard, Nature = { "Brave" }, Attitude = Calm } },
				{ Text = "*bows nervously, spear wobbling*", When = { Role = Guard, Nature = { "Coward", "Timid" }, Attitude = Calm } },
				{ Text = "*bows, mud and all*", When = { Job = { "rice farmer" }, Attitude = Calm } },
				{ Text = "*bows prettily* Welcome, {Sir}.", When = { Job = { "teahouse maid" }, Attitude = Calm } },
				{ Text = "*bows, hammer still in hand*", When = { Job = { "blacksmith", "cooper" }, Attitude = Calm } },
				{ Text = "*bows, dripping river water on your sandals*", When = { Job = { "fisherman", "ferryman" }, Attitude = Calm } },
				{ Text = "*bows, careful not to smear clay on you*", When = { Job = { "potter" }, Attitude = Calm } },
				{ Text = "*bows, pack rattling*", When = { Job = { "peddler" }, Attitude = Calm } },
				{ Text = "*bows as far as the load allows*", When = { Job = { "porter" }, Attitude = Calm } },
				{ Text = "*bows, a needle tucked behind her ear*", When = { Job = { "seamstress" }, Attitude = Calm } },
				{ Text = "*bows, sawdust drifting from his sleeves*", When = { Job = { "carpenter", "woodcutter" }, Attitude = Calm } },
				{ Text = "*bows, smelling of mint and ginger*", When = { Job = { "herb seller" }, Attitude = Calm } },
				{ Text = "*bows, wiping both hands on a cloth*", When = { Job = { "cook", "tofu maker" }, Attitude = Calm } },
				{ Text = "*bows, smelling faintly of rice wine*", When = { Job = { "sake brewer" }, Attitude = Calm } },
				{ Text = "*bows, leaving a little cloud of soot*", When = { Job = { "charcoal burner" }, Attitude = Calm } },
				{ Text = "*bows back* Always so formal, {Sir}.", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Standing = Known } },
				{ Text = "Ha! You don't need to bow to me, {Sir}. *bows anyway*", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Standing = Close } },
				{ Text = "*bows, a little surprised*", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "*bows stiffly, eyes on your sword*", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Repute = Mistrusted } },
				{ Text = "*doesn't bow back*", When = { Attitude = Upset } },
			},
		},

		DeepBow = {
			Label = "Bow deeply",
			Mood = 10,
			Stress = -35,
			Mends = true,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"*bows deeply*",
				"*bows low and holds it*",
				"*bows from the waist and holds it*",
			},
			Replies = {
				{ Text = "{SirCap}, please! A man of the sword shouldn't bow so low to the likes of me.", When = { Role = { "Villager" }, Nature = AnyNature, Attitude = Calm, Standing = { "Stranger" } } },
				{ Text = "...Very well. Let's put it behind us.", When = { Nature = AnyNature, Attitude = Calm, Standing = { "Disliked", "Hated" } } },
				{ Text = "*bows in return* You're a strange one, {Sir}. A good strange.", When = { Nature = AnyNature, Attitude = Calm, Standing = Known } },
				{ Text = "Rise. The Doshin has no quarrel with courtesy.", When = { Role = { "Guard" }, Nature = AnyNature, Attitude = Calm } },
				{ Text = "P-please, {Sir}, rise! What if someone sees?", When = { Role = { "Villager" }, Nature = { "Coward" }, Attitude = Calm, Standing = Civil } },
				{ Text = "*drops into a flustered bow* {SirCap}, I... I don't know what to say.", When = { Role = { "Villager" }, Nature = { "Timid" }, Attitude = Calm, Standing = Civil } },
				{ Text = "*bows lower still* I'm not worthy of that, {Sir}.", When = { Role = { "Villager" }, Nature = { "Meek" }, Attitude = Calm, Standing = Civil } },
				{ Text = "A deep bow, to me! Wait till the bathhouse hears.", When = { Role = { "Villager" }, Nature = { "Gossip" }, Attitude = Calm, Standing = Civil } },
				{ Text = "*bows in return* ...Courtesy is rarer than steel these days.", When = { Role = { "Villager" }, Nature = { "Proud" }, Attitude = Calm, Standing = Civil } },
				{ Text = "*holds the bow as long as you do*", When = { Role = { "Villager" }, Nature = { "Stoic" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Ha! Up, {Sir}. Save that for the headman.", When = { Role = { "Villager" }, Nature = { "Brave" }, Attitude = Calm, Standing = Civil } },
				{ Text = "Bowing is easy. I'm still angry.", When = { Attitude = Upset } },
				{ Text = "*fumbles a hasty bow* N-no need, swordsman!", When = { Role = Guard, Nature = { "Coward", "Timid", "Meek" }, Attitude = Calm } },
				{ Text = "A deep bow to the Doshin? I'll tell the whole post.", When = { Role = Guard, Nature = { "Gossip" }, Attitude = Calm } },
				{ Text = "Hm. That is how one greets the Doshin.", When = { Role = Guard, Nature = { "Proud" }, Attitude = Calm } },
				{ Text = "*returns the bow, a soldier's bow*", When = { Role = Guard, Nature = { "Brave", "Stoic" }, Attitude = Calm } },
				{ Text = "Oh my! {Sir}, you'll have the customers staring.", When = { Job = { "teahouse maid" }, Attitude = Calm } },
				{ Text = "Careful, {Sir}. Bowing that low is bad for the back. I'd know.", When = { Job = { "herb seller", "porter" }, Attitude = Calm } },
				{ Text = "{Sir}, we're past such formality, surely.", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Standing = Close } },
				{ Text = "*bows lower still* You, bowing to me? The village won't believe it.", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Repute = Honored } },
				{ Text = "*bows in the dark* A strange hour for courtesy, {Sir}.", When = { Role = Villager, Nature = AnyNature, Attitude = Calm, Time = { "Night" } } },
				{ Text = "Save your bows.", When = { Attitude = Upset } },
			},
		},

		Dogeza = {
			Label = "Kneel (dogeza)",
			Action = "Dogeza",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"*kneels, forehead to the ground* Forgive me.",
				"*kneels in the dirt* I was wrong. Forgive me.",
				"*kneels and presses the forehead to the earth* I beg your pardon.",
			},
			Replies = { "..." },
			Branches = {
				Forgiven = {
					{ Text = "...Rise, {Sir}. I won't hold it against you.", When = { Nature = AnyNature } },
					{ Text = "Get up, get up! People are staring. ...You're forgiven.", When = { Nature = AnyNature } },
					{ Text = "*long silence* ...Rise. It is forgotten.", When = { Nature = { "Stoic", "Proud" } } },
					{ Text = "On your knees, in front of everyone? ...Fine. I forgive you.", When = { Nature = { "Gossip", "Brave" } } },
					{ Text = "R-rise, {Sir}, please! Of course I forgive you!", When = { Nature = { "Coward", "Timid", "Meek" } } },
					{ Text = "Rise, swordsman. The Doshin will hear you made it right.", When = { Role = { "Guard" }, Nature = AnyNature } },
					{ Text = "Please, {Sir}, rise! I-I'm not angry anymore!", When = { Nature = Shy } },
					{ Text = "Kneeling! Oh, everyone saw. ...Fine, fine. You're forgiven.", When = { Nature = { "Gossip" } } },
					{ Text = "That is how an apology is made. Rise, {Sir}.", When = { Nature = { "Proud" } } },
					{ Text = "Ha! Up, up. Takes guts to kneel like that. Forgiven.", When = { Nature = { "Brave" } } },
					{ Text = "*looks at you a long while* ...Rise.", When = { Nature = { "Stoic" } } },
					{ Text = "Get up. The Doshin notes you made amends.", When = { Role = Guard, Nature = AnyNature } },
					{ Text = "Get up, you fool. I could never stay angry with you.", When = { Nature = AnyNature, Standing = Close } },
				},
				Puzzled = {
					{ Text = "{SirCap}! Rise, please! What have I done to deserve this?", When = { Nature = AnyNature } },
					{ Text = "W-what are you doing? Get up, people will think I've cursed you!", When = { Nature = AnyNature } },
					{ Text = "Ha! A swordsman in the dirt for nothing. Now I've seen everything.", When = { Nature = { "Proud", "Gossip" } } },
					{ Text = "Get up off the ground, swordsman. You're blocking the road.", When = { Role = { "Guard" }, Nature = AnyNature } },
					{ Text = "W-what? Is someone after me? Why are you kneeling?!", When = { Nature = { "Coward" } } },
					{ Text = "*backs away* {Sir}? I-I don't understand...", When = { Nature = { "Timid" } } },
					{ Text = "Please, {Sir}, don't kneel to me! I'm nobody!", When = { Nature = { "Meek" } } },
					{ Text = "*raises an eyebrow* ...Get up.", When = { Nature = { "Stoic" } } },
					{ Text = "Ha! What did you do that I don't know about?", When = { Nature = { "Brave" } } },
					{ Text = "Oh my. What did you do? Tell me everything.", When = { Nature = { "Gossip" } } },
				},
			},
		},

		OfferCoin = {
			Label = "Give coin",
			Needs = "Coin",
			Cost = 10,
			Action = "GiveCoin",
			Next = "Chat",
			Player = { "Here. Take this.", "For your trouble.", "Buy something for your family." },
			Replies = { "..." },
			Branches = {
				Accepted = {
					"For me? ...Thank you, {Sir}. Truly.",
					{ Text = "{SirCap}, I couldn't... thank you. Thank you.", When = { Nature = { "Coward", "Timid", "Meek" } } },
					{ Text = "Ooh! Wait till {Woman} hears about this.", When = { Nature = { "Gossip" } } },
					{ Text = "...I'll remember this face.", When = { Nature = { "Stoic" } } },
					{ Text = "A gift between friends, then. I won't forget it, {Sir}.", When = { Nature = AnyNature, Standing = Close } },
					{ Text = "The Doshin takes no coin, {Sir}. ...But the shrine box does. I'll see it there.", When = { Role = { "Guard" }, Nature = AnyNature } },
				},
				Refused = {
					"I'm no beggar, {Sir}. Keep your coin.",
					"Put that away. I earn my own rice.",
				},
				Enough = {
					"You've given plenty already, {Sir}. Keep it.",
					"No, no. Once was more than enough.",
				},
			},
		},

		ShareSake = {
			Label = "Share sake",
			Needs = "Coin",
			Cost = 5,
			Action = "ShareSake",
			Next = "Chat",
			Player = { "Let me buy you a cup of sake.", "Drink with me. My treat." },
			Replies = { "..." },
			Branches = {
				Accepted = {
					"Well... one cup can't hurt. Your health, {Sir}.",
					{ Text = "Ha! Now you're talking. To your health!", When = { Nature = { "Brave", "Gossip", "Proud" } } },
					{ Text = "J-just a little, then... {N.Spouse} will smell it.", When = { Nature = { "Timid", "Meek", "Coward" } } },
					{ Text = "*drinks in silence, then nods* Good sake.", When = { Nature = { "Stoic" } } },
					{ Text = "Off duty in spirit, at least. To the Doshin!", When = { Role = { "Guard" }, Nature = AnyNature } },
				},
				OnDuty = {
					"Not while I'm on watch, {Sir}.",
					"Sake on duty? The captain would have my head.",
				},
				Enough = {
					"Another? No, no. My head's spinning already.",
					"One more and I'll be singing in the street, {Sir}.",
				},
			},
		},

		HandOnHilt = {
			Label = "Hand on hilt",
			Action = "HandOnHilt",
			Reason = "Threaten",
			Trust = -8,
			Mood = -15,
			Stress = 35,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"*rests a hand on the sword hilt*",
				"*thumbs the guard of the sword*",
				"*grips the hilt and stares*",
				"*loosens the blade in its scabbard*",
			},
			Replies = {
				{ Text = "*his hand is already on his own* Slowly, now.", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "Do you know how to finish that gesture?", When = { Role = Ronin, Attitude = Calm } },
				{ Text = "Good. Draw it, then.", When = { Role = Ronin, Attitude = Upset }, Then = "Dare" },
				{ Text = "{SirCap}! I meant no offense! Please!", When = { Role = { "Villager" }, Nature = { "Coward", "Timid" } } },
				{ Text = "*goes pale and looks at the ground*", When = { Role = { "Villager" }, Nature = { "Meek" } } },
				{ Text = "Go on, then. Cut down a commoner and see what the magistrate says.", When = { Role = { "Villager" }, Nature = { "Brave", "Proud" } } },
				{ Text = "*doesn't flinch* I've seen steel before, {Sir}.", When = { Role = { "Villager" }, Nature = { "Stoic" } } },
				{ Text = "Everyone saw that! Everyone!", When = { Role = { "Villager" }, Nature = { "Gossip" } } },
				{ Text = "Take your hand off that blade, swordsman. Now.", When = { Role = { "Guard" }, Nature = AnyNature } },
				{ Text = "Draw it and you'll answer to the whole watch.", When = { Role = { "Guard" }, Nature = AnyNature, Attitude = Upset }, Then = "Dare" },
				{ Text = "*grips the spear, voice cracking* S-step back, swordsman!", When = { Role = Guard, Nature = { "Coward", "Timid" } } },
				{ Text = "*hand drops to the spear* Go on. I'd like to see it.", When = { Role = Guard, Nature = { "Brave" } } },
				{ Text = "You dare grip steel before the Doshin?", When = { Role = Guard, Nature = { "Proud" } } },
				{ Text = "*eyes your hand and says nothing*", When = { Role = Guard, Nature = { "Stoic" } } },
				{ Text = "Hand off the hilt, swordsman. Half the street is watching.", When = { Role = Guard, Nature = { "Gossip", "Meek" } } },
				{ Text = "*drops everything* T-take anything, {Sir}! Anything!", When = { Role = Villager, Nature = { "Coward" } } },
				{ Text = "*freezes, barely breathing*", When = { Role = Villager, Nature = { "Timid" } } },
				{ Text = "If I've offended you, {Sir}, I beg your pardon.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "Oh, the whole village will hear how you treat folk here.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Steel doesn't make you right, {Sir}.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "*keeps working, but watches your hand*", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "I've faced wolves on the hill road, {Sir}. You'll have to do better.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "I know that steel. I also know the magistrate.", When = { Job = { "blacksmith" } } },
				{ Text = "Cut me, and who'll sell you herbs for the wound?", When = { Job = { "herb seller" } } },
				{ Text = "{Sir}... it's me. Why would you...?", When = { Role = Villager, Nature = AnyNature, Standing = Close } },
			},
		},

		-- Pressing
		Demand = {
			Label = "Demand answers",
			Action = "Demand",
			Reason = "Threaten",
			Mood = -10,
			Stress = 25,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"Enough games. Tell me what you know.",
				"Talk. What are you hiding?",
				"I'll ask once. What goes on here?",
				"Speak. Now.",
				"Don't make me ask twice.",
			},
			Replies = { "..." },
			Branches = {
				Talks = { "..." },
				Refuses = {
					{ Text = "I know nothing, and I'd tell you nothing if I did.", When = { Nature = AnyNature } },
					{ Text = "You'll get nothing out of me by barking, swordsman.", When = { Nature = { "Proud", "Brave", "Stoic" } } },
					{ Text = "Questions are the Doshin's business. Move along.", When = { Role = { "Guard" }, Nature = AnyNature } },
					{ Text = "I-I don't know anything, I swear!", When = { Nature = { "Coward", "Timid", "Meek" } } },
					{ Text = "Oh, I know plenty. But not for someone who barks at me.", When = { Nature = { "Gossip" } } },
					{ Text = "Speak to me like that again and see what you get. Nothing.", When = { Nature = { "Proud" } } },
					{ Text = "Ha! Make me.", When = { Nature = { "Brave" } } },
					{ Text = "*says nothing at all*", When = { Nature = { "Stoic" } } },
					{ Text = "P-please, I don't know anything! Ask someone else!", When = { Nature = Shy } },
					{ Text = "Bark at the Doshin again and you'll spend a night in the cells.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		DogezaHurt = {
			Label = "Kneel (dogeza)",
			Action = "Dogeza",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "*kneels, forehead to the ground* I struck you. Forgive me." },
			Replies = { "..." },
			Branches = {
				Forgiven = {
					"...You'd kneel in the dirt for me? Rise. I forgive you.",
					{ Text = "*rubs the bruise* ...Fine. Rise. Don't ever do it again.", When = { Nature = { "Brave", "Proud" } } },
				},
				Puzzled = { "...Get up. It's done." },
			},
		},

		-- Answers to the NPC's questions about the player
		FromWest = {
			Label = "From the west",
			Action = "Answer",
			Claim = "Origin=West",
			Trust = 1,
			Next = "Chat",
			Player = {
				"From the western provinces.",
				"I come from the west.",
				"From the west, beyond the mountains.",
			},
			Replies = {
				"The west... I hear the roads are bad there now.",
				"A long way to walk, {Sir}.",
				{ Text = "The west! My cousin went west years ago. Never wrote.", When = { Role = Villager } },
				"A long road from the west. Rest your feet, {Sir}.",
				{ Text = "The west. Plenty of masterless men coming from there lately.", When = { Role = Guard } },
			},
		},

		FromCapital = {
			Label = "From the capital",
			Action = "Answer",
			Claim = "Origin=Capital",
			Trust = 1,
			Next = "Chat",
			Player = {
				"From the capital.",
				"Kyoto, once.",
				"The capital. Too many people, too little sky.",
			},
			Replies = {
				"The capital! You must find {Village} very dull, {Sir}.",
				{ Text = "City folk. Watch your purse at the teahouse, then.", When = { Nature = { "Gossip", "Proud" } } },
				{ Text = "The capital! Is it true the lanterns burn there all night?", When = { Role = Villager } },
				"Then you've seen more than I ever will, {Sir}.",
				{ Text = "City swords think the rules are softer out here. They aren't.", When = { Role = Guard } },
			},
		},

		FromNorth = {
			Label = "From the north",
			Action = "Answer",
			Claim = "Origin=North",
			Trust = 1,
			Next = "Chat",
			Player = {
				"From the snow country, up north.",
				"The north. Where the snow buries the roofs.",
			},
			Replies = {
				"No wonder you don't mind the cold.",
				"The north... they say the winters there kill more than swords.",
				"The north? Then our winters will feel like spring to you.",
				"Snow country... I hear the drifts bury whole houses.",
				{ Text = "Northerners drink hard and fight harder. Don't do either here.", When = { Role = Guard } },
			},
		},

		FromRefuse = {
			Label = "Not your concern",
			Gesture = "NodNo",
			Action = "Answer",
			Claim = "Origin=Refused",
			Trust = -3,
			Next = "Chat",
			Player = {
				"That's not your concern.",
				"Here and there.",
				"Does it matter?",
			},
			Replies = {
				"...As you say, {Sir}.",
				{ Text = "One who won't say where he's from usually has a reason.", When = { Role = { "Guard" } } },
				"Fine. Keep your road to yourself.",
				"Hm. Everyone's from somewhere, {Sir}.",
				{ Text = "Noted, swordsman.", When = { Role = Guard } },
			},
		},

		ForWork = {
			Label = "Looking for work",
			Action = "Answer",
			Claim = "Purpose=Work",
			Trust = 1,
			Next = "Chat",
			Player = {
				"Looking for work. Any honest work.",
				"I need rice in my bowl, like anyone.",
				"Work, if anyone has it.",
			},
			Replies = {
				"Honest work's scarce, but ask around, {Sir}.",
				{ Text = "Then stay out of trouble and you'll find some.", When = { Role = { "Guard" } } },
				{ Text = "Then you've come at a good time. There's always something.", When = { Role = Villager } },
				{ Text = "Folk here pay in rice if not coin, {Sir}. Ask around.", When = { Role = Villager } },
				{ Text = "Honest work, mind. Not the kind that needs a mask.", When = { Role = Guard } },
			},
		},

		ForPassing = {
			Label = "Passing through",
			Action = "Answer",
			Claim = "Purpose=Passing",
			Next = "Chat",
			Player = {
				"Only passing through, in peace.",
				"I'm on the road. I'll be gone soon.",
				"Just resting my feet before the road.",
			},
			Replies = {
				"Those who come in peace are welcome, {Sir}.",
				{ Text = "In peace. Remember you said that.", When = { Role = { "Guard" } } },
				{ Text = "Rest at the teahouse before you go, {Sir}.", When = { Role = Villager } },
				"May the road be kind, {Sir}.",
				{ Text = "Then don't stay long enough to make trouble.", When = { Role = Guard } },
			},
		},

		ForBandits = {
			Label = "Hunting bandits",
			Action = "Answer",
			Claim = "Purpose=Bandits",
			Trust = 2,
			Next = "Chat",
			Player = {
				"I hunt bandits. I heard there are some near here.",
				"Bandits. I hear they've been troubling the roads.",
			},
			Replies = {
				"Bandits? Then the gods sent you, {Sir}.",
				{ Text = "Hunt them outside the gate, swordsman. Not in my streets.", When = { Role = { "Guard" } } },
				{ Text = "Gods be thanked. They took {Someone}'s ox last month.", When = { Role = Villager } },
				"Be careful. There are more of them than you'd think.",
				{ Text = "The magistrate pays for proof. Sometimes.", When = { Role = Guard } },
			},
		},

		ForShrine = {
			Label = "Visiting the shrine",
			Action = "Answer",
			Claim = "Purpose=Pilgrim",
			Trust = 1,
			Next = "Chat",
			Player = {
				"I came to pray at the shrine.",
				"A pilgrimage. Nothing more.",
				"To pray, and to rest.",
			},
			Replies = {
				"The foxes of Inari will be glad of a visitor, {Sir}.",
				"A pilgrim with two swords. Strange times.",
				{ Text = "Pray for good rain while you're there, {Sir}.", When = { Role = Villager } },
				"Leave an offering for the foxes. They notice.",
				{ Text = "Pilgrims are welcome. Pilgrims who draw steel are not.", When = { Role = Guard } },
			},
		},

		LordRetainer = {
			Label = "I serve a lord",
			Action = "Answer",
			Claim = "Lord=Retainer",
			Trust = 2,
			Next = "Chat",
			Player = {
				"I serve a house in the west.",
				"I'm a retainer. My lord's business brings me here.",
				"I carry my lord's name. I'll not shame it.",
			},
			Replies = {
				"Then your lord's name goes with you, {Sir}. Keep it clean.",
				{ Text = "A retainer! Forgive me if I was rude, {Sir}.", When = { Role = { "Villager" }, Nature = { "Coward", "Timid", "Meek" } } },
				{ Text = "A lord's man! Then the village is safer while you're here.", When = { Role = Villager } },
				"A retainer, alone and on foot? Your lord must trust you, {Sir}.",
				{ Text = "Then you know the law better than most. Keep it.", When = { Role = Guard } },
			},
		},

		LordRonin = {
			Label = "I'm masterless",
			Action = "Answer",
			Claim = "Lord=Ronin",
			Trust = 1,
			Next = "Chat",
			Player = {
				"No lord. I'm ronin.",
				"I serve no one anymore.",
				"My lord is dead. I walk alone now.",
			},
			Replies = {
				"Honest, at least. Masterless men drift into trouble here.",
				{ Text = "A ronin... then you have no lord to blame for what you do.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "R-ronin? I-I see. Welcome, {Sir}...", When = { Nature = { "Coward", "Timid" } } },
				"Everyone needs rice. Keep it honest, {Sir}.",
				"No lord? Then you'll be judged by what you do here.",
				{ Text = "Ronin. Then I'll be keeping an eye on you.", When = { Role = Guard } },
			},
		},

		LordRefuse = {
			Label = "That's my business",
			Action = "Answer",
			Claim = "Lord=Refused",
			Trust = -3,
			Next = "Chat",
			Player = {
				"Whom I serve is my own business.",
				"Some names are better left unsaid.",
			},
			Replies = {
				"Silence is remembered too, swordsman.",
				"...Of course, {Sir}. Forgive me for asking.",
				"As you like. People will guess anyway.",
				{ Text = "A silent sword is a suspicious sword.", When = { Role = Guard } },
			},
		},

		-- Guards
		AskTrouble = {
			Label = "Any trouble?",
			Trust = 1,
			Next = "TroubleFollow",
			Player = {
				"Any trouble around here?",
				"Quiet day?",
				"Anything I should watch out for?",
				"Keeping busy?",
			},
			Replies = {
				{ Text = "Nothing that concerns you.", When = { Standing = Strangers }, Next = "Chat" },
				{ Text = "Quiet, mostly. A drunk or two. Bandits near the pass.", When = { Standing = Known } },
				{ Text = "Someone's been stealing chickens. Not exactly a duel to the death.", When = { Standing = Known } },
				{ Text = "Trouble? You're looking at it.", When = { Attitude = Upset }, Next = "Tense" },
				{ Text = "Night's when the trouble comes. Keep your eyes open.", When = { Time = { "Evening", "Night" } } },
				{ Text = "None that a stranger needs to know about.", When = { Standing = Strangers }, Next = "Chat" },
				{ Text = "If there were, I'd hardly tell a passing sword.", When = { Standing = Strangers }, Next = "Chat" },
				{ Text = "A fox got into {Someone}'s henhouse. Half the street blamed the ronin.", When = { Standing = Known } },
				{ Text = "A peddler swore he was robbed. We found his purse in his other sleeve.", When = { Standing = Known } },
				{ Text = "Two drunks fought at the teahouse over a game of go. Neither could count.", When = { Standing = Known } },
				{ Text = "The rain keeps the bandits home. And keeps me wet.", When = { Standing = Known, Weather = { "Rain" } } },
				{ Text = "Snow tells tales. Footprints by the storehouse last night, and no one owns them.", When = { Standing = Known, Weather = { "Snow" } } },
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
			Player = {
				"What are the rules here?",
				"Anything I shouldn't do?",
				"Anything a stranger should know?",
				"How do things work here?",
			},
			Replies = {
				"Keep your blade sheathed, start no fights, and leave the villagers be.",
				"And don't stare at the guards. It makes us nervous.",
				"No drawing steel inside the village. No brawling. No stealing. Simple.",
				"Pay what you owe, bow to the headman, and leave the shrine offerings alone.",
				"Strike a villager and the Doshin will find you. We always do.",
				{ Text = "After dark, keep to the lit streets. We question anyone in the shadows.", When = { Time = Late } },
			},
		},

		AskNight = {
			Label = "At night?",
			Next = "RulesFollow",
			Player = { "Is it safe at night?" },
			Replies = { "Honest folk are home after dark.", "Keep to the lantern-lit streets. Bandits like shadows." },
		},

		AskSword = {
			Label = "Carrying swords?",
			Next = "RulesFollow",
			Player = { "May I carry my sword here?" },
			Replies = { "Carry it, fine. Draw it, and we'll have a problem." },
		},

		PraiseWatch = {
			Label = "Praise the Doshin",
			Show = { Standing = Strangers },
			Trust = 2,
			Mood = 8,
			Next = "Chat",
			Player = { "The village feels safe with you around.", "Thankless work, but someone has to do it." },
			Replies = { "Hmph. Flattery won't get you out of trouble. ...But thanks.", "Someone noticed. Finally." },
		},

		-- Favors
		OfferHelp = {
			Label = "Need anything?",
			Show = { Standing = Civil, Favor = { "None" } },
			Action = "AskFavor",
			Player = {
				"Is there anything I can do for you?",
				"Need a hand with anything?",
				"I've time on my hands. Can I help?",
				{ Text = "I'm new here, but I can help, if you need it.", When = { Standing = Strangers } },
				{ Text = "Anything the Doshin needs done?", When = { Role = Guard } },
			},
			Replies = {
				{ Text = "Not just now, {Sir}. Kind of you to ask, though.", When = { Nature = AnyNature } },
				{ Text = "Kind of a stranger to offer. Not today, though.", When = { Nature = AnyNature, Standing = Strangers } },
				{ Text = "I don't know you well enough to ask favors yet, {Sir}. Ask again some time.", When = { Nature = AnyNature, Standing = Strangers } },
				{ Text = "Not right now, {Sir}. But I'll remember you offered.", When = { Nature = AnyNature, Standing = Known } },
				{ Text = "N-no, nothing, {Sir}! Truly. ...Well, not today.", When = { Role = Villager, Nature = { "Coward" } } },
				{ Text = "Oh! I... no, nothing. Thank you, though.", When = { Role = Villager, Nature = { "Timid" } } },
				{ Text = "I couldn't ask anything of you, {Sir}. Not today.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "Nothing now. But if I hear of anyone in trouble, you'll know first!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "I manage my own affairs, {Sir}. But it was kindly meant.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "No. ...Thank you.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Not today! Save your strength for something worth it.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "The Doshin handles its own. Come back if bandits show.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Nothing now. Keep your ears open in the village, though.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "My paddies are in order today. Ask again in a few days.", When = { Job = { "rice farmer" } } },
				{ Text = "Nets are mended, boat's sound. Another day, maybe.", When = { Job = { "fisherman", "ferryman" } } },
				{ Text = "The forge is quiet today. Ask again soon.", When = { Job = { "blacksmith" } } },
				{ Text = "All the tea's served, {Sir}! Come back later.", When = { Job = { "teahouse maid", "cook" } } },
				{ Text = "If my pack strap breaks, you'll be the first I call.", When = { Job = { "peddler", "porter" } } },
			},
		},

		HearHelp = {
			Label = "What do you need?",
			Action = "AskFavor",
			Player = { "What do you need?", "I'm listening. Tell me.", "All right. What's the trouble?" },
			Replies = {
				"Oh, thank you. Let me think how to put it...",
			},
		},

		RefuseHelp = {
			Label = "I can't now",
			Gesture = "NodNo",
			Next = "End",
			Player = { "Forgive me, I can't right now.", "You'll have to ask someone else." },
			Replies = {
				"Ah. No, no, I understand. Sorry to bother you.",
				"Of course. You must have places to be.",
				{ Text = "Hmph. And here I thought swords were for helping people.", When = { Nature = Bold } },
			},
		},

		ReactRescueDuty = {
			Label = "Anyone would have",
			Show = { Flag = "ReactRescue" },
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Anyone would have done the same.", "I happened to be there. That's all." },
			Replies = {
				"Anyone? I know a dozen who'd have looked at their sandals.",
				"{Victim} doesn't think so. Neither do I.",
			},
		},

		ReactRescueProud = {
			Label = "He chose badly",
			Show = { Flag = "ReactRescue" },
			Action = "React",
			Trust = 1,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "He picked the wrong day to rob someone.", "{Culprit} won't try that again." },
			Replies = {
				"Hah! I'd have paid to see it.",
				"Good. Let the others hear about it too.",
			},
		},

		AcceptFavor = {
			Label = "I'll do it",
			Gesture = "NodYes",
			Action = "AcceptFavor",
			Next = "Talk",
			Mood = 5,
			Player = { "Consider it done.", "Leave it to me.", "I'll see to it." },
			Replies = { "Thank you. Tell them {N} sent you.", "Bless you, {Sir}. Off you go, then." },
		},

		DeclineFavor = {
			Label = "Not now",
			Gesture = "NodNo",
			Next = "Talk",
			Player = { "Forgive me, not now." },
			Replies = { "No matter. Another time.", "Mm. I'll ask someone else." },
		},

		FavorWhere = {
			Label = "Where's {T} again?",
			Show = { Favor = { "Active" } },
			Action = "FavorWhere",
			Next = "FavorTask",
			Player = { "Remind me, where was {T}?" },
			Replies = { "..." },
		},

		FavorDone = {
			Label = "It's done",
			Show = { Favor = { "Delivered" } },
			Action = "CompleteFavor",
			Next = "Chat",
			Player = { "I told {T}.", "Your message reached {T}." },
			Replies = {
				"You did? Thank you, {Sir}. I'm in your debt.",
				"Good, good. You've been a real help.",
				{ Text = "Again you come through. You're a true friend, {P}.", When = { Standing = Close } },
			},
		},

		FavorFailed = {
			Label = "About {T}...",
			Gesture = "Bow",
			Show = { Favor = { "Failed" } },
			Action = "FavorFailed",
			Next = "Chat",
			Player = { "I couldn't find {T}. I heard... {T} is gone." },
			Replies = { "Gone? ...Gods. Thank you for telling me.", "No... Thank you for trying." },
		},

		FavorTask = {
			Label = "About your request",
			Show = { Favor = { "Task" } },
			Action = "FavorCheck",
			Next = "FavorTask",
			Player = { "About what you asked of me...", "About that favor..." },
			Replies = { "No hurry, {Sir}. But don't forget us." },
			Branches = { Done = { "..." } },
		},

		FavorNotYet = {
			Label = "Not yet",
			Gesture = "NodNo",
			Show = { Favor = { "Active", "Task" } },
			Next = "Chat",
			Sets = { "FavorChecked@60" },
			Player = { "Not yet. I'm still working on it.", "No, I haven't done it yet.", "Give me a little more time." },
			Replies = {
				{ Text = "No hurry, {Sir}. It will keep a while longer.", When = { Nature = AnyNature } },
				{ Text = "I see. Well, you know where to find me.", When = { Nature = AnyNature } },
				{ Text = "Not yet? All right. Just don't forget me, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "These things take time. I'm glad you're still willing.", When = { Nature = AnyNature } },
				{ Text = "Then I'll go on waiting. Thank you for telling me, {Sir}.", When = { Nature = AnyNature } },
				{ Text = "O-of course, {Sir}! I didn't mean to rush you!", When = { Role = Villager, Nature = { "Coward", "Timid" } } },
				{ Text = "Forgive me for asking, {Sir}. Whenever you can.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "No? And I already told half the street you were on it!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Then what are you doing here?", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "I could have done it myself by now. ...But I'll wait.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! Then get back out there, {Sir}! I believe in you.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Then see to it when you can. I still have my rounds.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Noted. Don't leave it too long, {Sir}.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- It says again what it asked for (NpcSocialService); then the talk goes on as usual.
		FavorRecall = {
			Label = "What was it again?",
			Show = { Favor = { "Active", "Task" } },
			Action = "FavorRecall",
			Next = "Chat",
			Sets = { "FavorChecked@60" },
			Player = { "Remind me, what did you need?", "What was it you asked of me again?", "Forgive me, it slipped my mind. What was it?" },
			Replies = { "Never mind, {Sir}. It was a small thing." },
		},

		FavorGiveUp = {
			Label = "I can't do it",
			Gesture = "Bow",
			Show = { Favor = { "Active", "Task" } },
			Action = "FavorFailed",
			Next = "Chat",
			Trust = -3,
			Player = { "Forgive me. I can't do this for you after all." },
			Replies = { "...It can't be helped, {Sir}.", "I see. I'll ask someone else, then." },
		},

		FavorTurnIn = {
			Label = "It's done",
			Show = { Favor = { "Ready" } },
			Action = "CompleteFavor",
			Next = "Talk",
			Player = { "It's done.", "I took care of it." },
			Replies = { "Then I'm in your debt, {Sir}." },
		},

		FavorTaskFailed = {
			Label = "About your request...",
			Gesture = "Bow",
			Show = { Favor = { "TaskFailed" } },
			Action = "FavorFailed",
			Next = "Talk",
			Player = { "Forgive me. I couldn't do what you asked." },
			Replies = { "...It can't be helped, {Sir}." },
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
			Player = {
				"Just passing through.",
				"On my way somewhere else.",
				"Just on the road. I won't stay long.",
			},
			Replies = {
				{ Text = "Then pass quietly.", When = { Role = { "Guard" } } },
				{ Text = "Mind the road north. Bandits.", When = { Role = { "Guard" } } },
				{ Text = "Safe travels, then, {Sir}. {Village} is a quiet place.", When = { Role = { "Villager" } } },
				{ Text = "Ah. Stop by the teahouse before you go. {Okami} makes good dango.", When = { Role = { "Villager" } } },
				{ Text = "The road east is clear, I hear. Go safely, {Sir}.", When = { Role = Villager } },
				{ Text = "In this rain? Wait it out at the teahouse, {Sir}.", When = { Role = Villager, Weather = { "Rain" } } },
				{ Text = "Passing is fine. Lingering is when I start asking questions.", When = { Role = Guard } },
				{ Text = "At night? Find an inn, swordsman. The road isn't safe.", When = { Role = Guard, Time = Late } },
			},
		},

		BusinessWork = {
			Label = "Looking for work",
			Trust = 1,
			Next = "Chat",
			Player = {
				"I'm looking for work.",
				"Know anyone who needs a hand?",
				"Anything that pays. I'm not proud.",
			},
			Replies = {
				{ Text = "The magistrate pays for bandit heads. Honest work, if you live.", When = { Role = { "Guard" } } },
				{ Text = "Work? Ask {Someone}. He always needs strong arms.", When = { Role = { "Villager" } } },
				{ Text = "Hm. Get to know folk here first, {Sir}. Nobody hires a face they don't know.", When = { Role = { "Villager" }, Standing = Strangers } },
				{ Text = "Try {Neighbor}, the {Neighbor.Job}. Always short of hands.", When = { Role = Villager } },
				{ Text = "Help folk out here and they'll find work for you, {Sir}.", When = { Role = Villager } },
				{ Text = "Ask the villagers. Every one of them needs something done.", When = { Role = Guard } },
			},
		},

		BusinessLooking = {
			Label = "Just looking around",
			Next = "Chat",
			Player = {
				"Just looking around.",
				"Nothing. Only curious.",
				"I like to know where I am.",
			},
			Replies = {
				{ Text = "Look all you like, {Sir}. Just don't touch.", When = { Role = { "Villager" } } },
				{ Text = "Look, then. I'll be looking at you.", When = { Role = { "Guard" } } },
				{ Text = "Plenty to see. The shrine's lovely this time of year.", When = { Role = Villager } },
				{ Text = "Mind the dogs. And {Woman}'s tongue.", When = { Role = Villager } },
				{ Text = "Looking's free. Touching costs.", When = { Role = Guard } },
				{ Text = "Looking around at night? That's what thieves say.", When = { Role = Guard, Time = Late } },
			},
		},

		BusinessRude = {
			Label = "None of your business",
			Trust = -4,
			Mood = -8,
			Stress = 20,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = {
				"None of your business.",
				"Why do you care?",
				"Mind your own affairs.",
			},
			Replies = {
				{ Text = "Well! Forgive me for asking.", When = { Role = { "Villager" } } },
				{ Text = "Everything in {Village} is my business.", When = { Role = { "Guard" } } },
				{ Text = "Careful. I asked nicely once.", When = { Role = { "Guard" } } },
				{ Text = "Hmph. Swordsmen and their manners.", When = { Role = Villager } },
				{ Text = "Fine. I was only being polite.", When = { Role = Villager } },
				{ Text = "It becomes my business when you walk my streets armed.", When = { Role = Guard } },
			},
		},

		Evasive = {
			Label = "Nobody important",
			Trust = -1,
			Next = "Chat",
			Player = { "Nobody important.", "A traveler. Names don't matter." },
			Replies = {
				{ Text = "Hm. Keep your secrets, then.", When = { Role = { "Villager" } } },
				{ Text = "Nobody, hm? I'll be watching this 'nobody'.", When = { Role = { "Guard" } } },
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
			Label = "Sorry for striking you",
			Gesture = "BowDeep",
			Trust = 3,
			Mood = 10,
			Stress = -40,
			Mends = true,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'm sorry I struck you. I was wrong.", "About that... forgive me. It shouldn't have happened." },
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
			Player = { "You had it coming.", "Next time, perhaps you'll stay out of my way." },
			Replies = { "Get away from me!", "You... you're a monster!", "The Doshin will hear about this." },
		},

		NotHere = {
			Label = "I mean no harm",
			Mood = 5,
			Stress = -20,
			Next = "Chat",
			Player = { "Easy. I'm not here to hurt anyone.", "Calm yourself. I'll do nothing." },
			Replies = {
				{ Text = "...Then please, just go.", When = { Standing = Strangers }, Next = "End" },
				{ Text = "I-if you say so, {Sir}...", When = { Standing = Known } },
			},
		},

		Scare = {
			Label = "Frighten them",
			Reason = "Threaten",
			Trust = -6,
			Mood = -20,
			Stress = 60,
			Player = { "*lunges forward* Hah!", "Run along, before I change my mind." },
			Replies = {
				{ Text = "AAAH! Guards! Guards!", When = { Role = { "Villager" }, Nature = { "Coward" } }, Then = "Threatened" },
				{ Text = "*gasps and freezes*", When = { Role = { "Villager" }, Nature = { "Timid" } }, Then = "Threatened" },
				{ Text = "F-forgive me! I'll get out of your way!", When = { Role = { "Villager" }, Nature = { "Meek" } }, Then = "Threatened" },
				{ Text = "How childish. Wait till the others hear about you.", When = { Role = { "Villager" }, Nature = { "Gossip" } }, Then = "Threatened" },
				{ Text = "Try that again and you'll get a kick for it.", When = { Role = { "Villager" }, Nature = { "Brave" } }, Then = "Threatened" },
				{ Text = "Was that meant to frighten me?", When = { Role = { "Villager" }, Nature = { "Proud" } } },
				{ Text = "...Are you finished?", When = { Role = { "Villager" }, Nature = { "Stoic" } } },
				{ Text = "Mind yourself.", When = { Role = { "Guard" } } },
			},
		},

		-- The watch. The guard's side of each exchange comes from NpcJusticeService.
		DisputeBlame = {
			Label = "They started it",
			Action = "Justice",
			Answer = "Blame",
			Player = {
				{ Text = "That one kicked me first! I did nothing!", When = { Case = { "Dispute" } } },
				{ Text = "Lies, watchman. I barely said a word to that one.", When = { Case = { "Reported" } } },
				"Lies. I was minding my own business.",
			},
			Replies = { "..." },
		},

		DisputeSorry = {
			Label = "Apologize",
			Gesture = "BowDeep",
			Action = "Justice",
			Answer = "Sorry",
			Player = { "Forgive me, watchman. It won't happen again.", "My fault. I'll leave them be." },
			Replies = { "..." },
		},

		DisputeDefy = {
			Label = "Mind your business",
			Action = "Justice",
			Answer = "Defy",
			Player = { "Mind your own business.", "Keep out of this, watchman." },
			Replies = { "..." },
		},

		CaseLie = {
			Label = "Lie: it wasn't me",
			Action = "Justice",
			Answer = "Lie",
			Player = {
				{ Text = "You have the wrong one. I only just arrived.", When = { Case = { "Wanted" } } },
				{ Text = "Wanted? Me? You must be thinking of someone else.", When = { Case = { "Wanted" } } },
				{ Text = "Wasn't me. I don't even know who you mean.", When = { Case = { "Sought" } } },
				{ Text = "Me? I've been at the teahouse all day.", When = { Case = { "Sought" } } },
				{ Text = "Ran? You must mean someone else.", When = { Case = { "Fled" } } },
				"It wasn't me. You have the wrong one.",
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
				{ Text = "That one came at me first. I only finished it.", When = { Case = { "Sought" } } },
				{ Text = "That one drew on me. Was I to stand there?", When = { Case = { "Sought" } } },
				{ Text = "I panicked. I didn't mean to run.", When = { Case = { "Fled" } } },
				{ Text = "I thought you were after someone else.", When = { Case = { "Fled" } } },
				"There's a reason for all of it. Hear me out.",
			},
			Replies = { "..." },
		},

		CaseConfess = {
			Label = "Confess",
			Action = "Justice",
			Answer = "Confess",
			Player = {
				{ Text = "...Yes. It was me. I regret it.", When = { Case = { "Wanted" } } },
				{ Text = "Yes, it was me. I shouldn't have mocked them.", When = { Case = { "Sought" } } },
				{ Text = "It was me. I'm not proud of it.", When = { Case = { "Sought" } } },
				{ Text = "Yes. I ran. Forgive me.", When = { Case = { "Fled" } } },
				"...It was me. I won't deny it.",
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
				{ Text = "That one had it coming.", When = { Case = { "Sought" } } },
				{ Text = "I'll run whenever I please.", When = { Case = { "Fled" } } },
				"And if it was me? What of it?",
			},
			Replies = { "..." },
		},

		ArcherExcuse = {
			Label = "Make an excuse",
			Action = "Justice",
			Answer = "Excuse",
			Player = {
				"I hunt deer, nothing more. I've shot at no one.",
				"I carry it for the road. There are bandits out there.",
				"I came running when I heard the screams, same as you.",
			},
			Replies = { "..." },
		},

		ArcherLie = {
			Label = "Lie: it wasn't me",
			Action = "Justice",
			Answer = "Lie",
			Player = {
				"It wasn't me. Look somewhere else.",
				"Me? I haven't fired a shot all day.",
				"Whoever it was, they're long gone. It wasn't me.",
			},
			Replies = { "..." },
		},

		ArcherConfess = {
			Label = "Confess",
			Action = "Justice",
			Answer = "Confess",
			Player = {
				"...It was me. I regret that shot.",
				"Yes. The shot was mine.",
			},
			Replies = { "..." },
		},

		ArcherDefy = {
			Label = "Defy",
			Action = "Justice",
			Answer = "Defy",
			Player = {
				"And if it was me? What will you do?",
				"Ask again and the next one is yours.",
			},
			Replies = { "..." },
		},

		CaughtSorry = {
			Label = "Alright, I'm sorry",
			Action = "Justice",
			Answer = "Apologize",
			Player = { "Enough! I yield. I'm sorry.", "Fine, fine. I give up. I'm sorry." },
			Replies = { "..." },
		},

		CaughtExplain = {
			Label = "Explain yourself",
			Action = "Justice",
			Answer = "Explain",
			Player = {
				{ Text = "That one kicked me first! I only ran because you'd never believe me!", When = { Case = { "Dispute" } } },
				{ Text = "It's all lies! I only ran because you'd never believe me!", When = { Case = { "Reported" } } },
				{ Text = "I panicked, that's all. I did nothing wrong.", When = { Case = { "Fled", "Sought" } } },
				"Hear me out! I can explain everything.",
			},
			Replies = { "..." },
		},

		CaughtInsult = {
			Label = "Insult the guard",
			Action = "Justice",
			Answer = "Insult",
			Player = { "Get your hands off me, dog!", "Kick me again and see what happens.", "You call that a kick?" },
			Replies = { "..." },
		},

		-- Said to the one the guard has the player apologize to; it answers for itself.
		AmendsSorry = {
			Label = "Apologize",
			Gesture = "BowDeep",
			Action = "Justice",
			Answer = "Apologize",
			Player = {
				"Forgive me. I was wrong.",
				"I owe you an apology. It won't happen again.",
				{ Text = "Forgive me, {N}. It won't happen again.", When = { Met = true } },
			},
			Replies = {
				{ Text = "...Very well. Apology accepted.", When = { Role = { "Villager" } } },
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
			Player = { "...Sorry. There.", "Fine. Sorry, then." },
			Replies = { "That's it? ...Hmph. Fine.", "Was that meant to be an apology?" },
		},

		AmendsInsult = {
			Label = "Insult them",
			Action = "Justice",
			Answer = "Insult",
			Player = {
				{ Text = "Sorry you weep so easily, perhaps.", When = { Role = { "Villager" } } },
				{ Text = "Apologize? To this sniveling wretch?", When = { Role = { "Villager" } } },
				{ Text = "I'd sooner kiss a horse than apologize to you.", When = { Role = { "Guard" } } },
			},
			Replies = {
				{ Text = "You heard that, sir?! You heard how this one talks?", When = { Role = { "Villager" } } },
				{ Text = "Did you hear that? Right in front of the Doshin!", When = { Role = { "Villager" } } },
				{ Text = "You're making this so much worse for yourself.", When = { Role = { "Guard" } } },
			},
		},

		RecogDeny = {
			Label = "Deny it",
			Action = "Justice",
			Answer = "Lie",
			Player = {
				"Me? No, you must be thinking of someone else.",
				"First time in this village, watchman.",
				"I have a common face. People often say so.",
			},
			Replies = { "..." },
		},

		RecogAdmit = {
			Label = "Admit it",
			Action = "Justice",
			Answer = "Confess",
			Player = {
				"...Yes. That was me. I'm sorry I ran.",
				"You have a good memory. It was me.",
				"I panicked back then. Forgive me.",
			},
			Replies = { "..." },
		},

		RecogDefy = {
			Label = "Tell him off",
			Action = "Justice",
			Answer = "Defy",
			Player = {
				"So what if you do? What of it?",
				"Know me or not, it's none of your business.",
			},
			Replies = { "..." },
		},

		AsideSorry = {
			Label = "Apologize to them",
			Gesture = "BowDeep",
			Action = "Justice",
			Answer = "Apologize",
			Player = {
				"Look... I'm sorry. I shouldn't have done that.",
				"Never mind the guard. I'm truly sorry.",
				{ Text = "{N}, forgive me. I was out of line.", When = { Met = true } },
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
				"You'll pay for this, tattler.",
				"Keep talking and see what happens once he leaves.",
				"Running to the Doshin? How brave.",
			},
			Replies = {
				"Sir! You heard that!",
				"D-did you hear? That's a threat!",
				"Th-that's exactly what I mean, sir!",
			},
		},

		AsidePlead = {
			Label = "Plead with the guard",
			Action = "Justice",
			Answer = "Plead",
			Player = {
				"Watchman, is this truly necessary?",
				"Come now. Can't we let this go?",
				"You can't be serious. Over this?",
			},
			Replies = { "..." },
		},

		AsideInsultGuard = {
			Label = "Insult the guard",
			Action = "Justice",
			Answer = "Insult",
			Player = {
				"Have you no real bandits to chase?",
				"You enjoy this, don't you? Lording it over people.",
				"Some watchman. Minding petty grudges.",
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
			Gesture = "BowDeep",
			Action = "Justice",
			Answer = "Apologize",
			Player = {
				{ Text = "...Very well. I'm sorry, {N}. Truly. It won't happen again.", When = { Prompt = { "GuardRedoStern" } } },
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
				"I said I'm sorry. Satisfied?",
				"Sorry. There. May I go?",
				{ Text = "So-o-orry, {N}. Is that proper enough?", When = { Prompt = { "GuardRedoMock" } } },
			},
			Replies = {
				"Sir, this one's mocking me!",
				"Not a word of it is meant.",
				"...Unbelievable.",
			},
		},

		RedoTalkBack = {
			Label = "Talk back to guard",
			Action = "Justice",
			Answer = "TalkBack",
			Player = {
				{ Text = "You're not my father, watchman. I apologized.", When = { Prompt = { "GuardRedoStern" } } },
				{ Text = "Funny. Do they pay you extra for the jokes?", When = { Prompt = { "GuardRedoMock" } } },
				{ Text = "Or what? You'll kick me again?", When = { Prompt = { "GuardWarnsMouth" } } },
				{ Text = "Last chance? You sound like my mother.", When = { Prompt = { "GuardRedoLastChance" } } },
				"Mind your own business, watchman.",
			},
			Replies = {
				"Hah. Now you've done it.",
				"Talking back to the Doshin... are you mad?",
				"...I'll just stand over here.",
			},
		},

		RedoRefuse = {
			Label = "Refuse",
			Gesture = "NodNo",
			Action = "Justice",
			Answer = "Refuse",
			Player = { "No. I've said all I'm going to say.", "Forget it. I'm done apologizing." },
			Replies = { "You see, sir? Rotten to the core.", "I knew it." },
		},

		AmendsRefuse = {
			Label = "Refuse",
			Gesture = "NodNo",
			Action = "Justice",
			Answer = "Refuse",
			Player = {
				{ Text = "I won't apologize to this one.", When = { Role = { "Villager" } } },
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
				"I told you not to cross me.",
				"You should have walked away.",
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
				{ Text = "Forgive me. You left me no choice.", When = { Beaten = true } },
				{ Text = "I didn't want it to come to this.", When = { Beaten = true } },
				{ Text = "Easy. Breathe. You'll live.", When = { Beaten = false } },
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

		-- Answers to what the NPC just brought up about the player: a deed, their repute, a lie. Each
		-- shows while the NPC's flag "React<Kind>" lasts (NpcSocialService); "Let it be" always does.
		-- Lines can also mention what the NPC brought up: {Victim}, {Culprit}, {Place}, {Winner},
		-- {Loser}, {Target}, {Name}, and for "Who told you?" the neighbour it names, {Teller}.

		-- Murder
		ReactMurderDeny = {
			Label = "I killed no one",
			Show = { Flag = "ReactMurder" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I killed no one. You have the wrong swordsman.", "{Victim}? I never laid a hand on {Victim.Him}." },
			Replies = {},
			Branches = {
				Believed = {
					"...If you say so, {Sir}. I pray you're right.",
					"Then someone else carries that blood. Forgive me, {Sir}.",
					{ Text = "Y-yes, of course, {Sir}! I never believed it! Not for a moment!", When = { Role = Villager, Nature = { "Coward", "Timid" } } },
					{ Text = "Forgive me, {Sir}. I should not repeat what frightened people say.", When = { Role = Villager, Nature = { "Meek" } } },
					{ Text = "Then the Doshin will find who did. Stay where we can see you meanwhile.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"Your sleeve says otherwise, {Sir}.",
					"Words are cheap. {Victim} is still dead.",
					{ Text = "I-I believe you, {Sir}! *edges away*", When = { Role = Villager, Nature = Shy } },
					{ Text = "Everyone saw, {Sir}. Everyone. Lying only makes it worse.", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "Look me in the eye and say it again. ...No. I thought not.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "The magistrate will decide that, not you. Keep your hands where I see them.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		ReactMurderDeserved = {
			Label = "It was deserved",
			Show = { Flag = "ReactMurder" },
			Action = "React",
			Trust = -6,
			Mood = -15,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{Victim} had it coming.", "{Victim.HeCap} got what {Victim.He} deserved." },
			Replies = {
				"No one deserves to die in the dirt like that.",
				"...Gods. You say it as if it were nothing.",
				{ Text = "I-I see. Yes. Of course, {Sir}. Whatever you say.", When = { Role = Villager, Nature = { "Coward", "Timid" } } },
				{ Text = "{Victim} was kind to me once... *looks away*", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "Deserved it? Wait until the village hears you said that.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Deserved it? Say that to {Victim}'s family, if you dare.", When = { Role = Villager, Nature = Bold } },
				{ Text = "Then you will carry that, {Sir}. Not I.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Say that to the magistrate. I'd like to watch.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Deserved or not, killing is the law's work, not yours.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactMurderHush = {
			Label = "Hold your tongue",
			Show = { Flag = "ReactMurder" },
			Action = "React",
			Trust = -8,
			Mood = -15,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "You saw nothing. Remember that.", "Speak of it again and you'll join {Victim}." },
			Replies = {
				"...I understand, {Sir}.",
				"Threats. Of course.",
				{ Text = "N-nothing! I saw nothing! I know nothing!", When = { Role = Villager, Nature = { "Coward" } } },
				{ Text = "*nods quickly, trembling*", When = { Role = Villager, Nature = { "Timid" } } },
				{ Text = "I won't say a word, {Sir}. Please... just go.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "M-my lips are sealed, {Sir}. Sealed!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Kill me too, then. It won't buy you silence.", When = { Role = Villager, Nature = Bold } },
				{ Text = "Threaten me all you like. The dead still speak.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Threaten the Doshin, will you? That goes in my report.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Careful, swordsman. That tongue will hang you faster than any witness.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Assault
		ReactAssaultProvoked = {
			Label = "I was provoked",
			Show = { Flag = "ReactAssault" },
			Action = "React",
			Trust = -2,
			Mood = -5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{Victim} provoked me. I only answered.", "{Victim.HeCap} insulted me. A blow was the least of it." },
			Replies = {
				"{Victim} is no swordsman, {Sir}. It was hardly a fair answer.",
				"Words are answered with words here, {Sir}.",
				{ Text = "I... I'll be careful what I say to you, then, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Provoked? {Victim} does have a sharp tongue. Still... in the street, {Sir}?", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Provoked. And if I provoke you, do I get the same?", When = { Role = Villager, Nature = Bold } },
				{ Text = "Someone easily provoked is easily led, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Then you bring it to the Doshin. You don't settle it with your fists.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Provoked is no excuse in {Village}. Next time, call a guard.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactAssaultSorry = {
			Label = "I regret it",
			Show = { Flag = "ReactAssault" },
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I regret striking {Victim}. It shouldn't have happened.", "I lost my temper with {Victim}. I'm ashamed of it." },
			Replies = {
				"Tell {Victim} that, {Sir}, not me.",
				"Good. Regret is the start of mending.",
				{ Text = "Oh... that's... good, {Sir}. That's good to hear.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Truly? I'll tell everyone you said so. {Victim} too!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Regret is easy. Mending it is harder.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Then make it right with {Victim}. That's what matters.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "*nods* Then the matter can rest, if {Victim} allows it.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Good. A bow to {Victim} wouldn't hurt either.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "The Doshin will take that into account. Don't make me regret it.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactAssaultDeny = {
			Label = "It wasn't me",
			Show = { Flag = "ReactAssault" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I never struck {Victim}.", "Whoever beat {Victim}, it wasn't me." },
			Replies = {},
			Branches = {
				Believed = {
					"Then I'm sorry I spoke, {Sir}.",
					"Hm. Perhaps {Victim} saw wrong. It was a confused moment.",
					{ Text = "Of course, {Sir}! My mistake. Forgive me.", When = { Role = Villager, Nature = Shy } },
					{ Text = "Very well. But {Victim} named you, and the Doshin will be listening.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"{Victim} named you, {Sir}. By face and by sword.",
					"Odd. {Victim} described you rather well.",
					{ Text = "Y-yes, {Sir}. Not you. Never you. *steps back*", When = { Role = Villager, Nature = Shy } },
					{ Text = "Oh, {Sir}. Half the street watched it happen.", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "A poor lie, {Sir}. I expected better from a sword.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "Witnesses say otherwise. Don't lie to the Doshin, swordsman.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		-- Kick
		ReactKickProud = {
			Label = "Taught some manners",
			Show = { Flag = "ReactKick" },
			Action = "React",
			Trust = -4,
			Mood = -10,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{Victim} needed a lesson in manners.", "{Victim} was in my way. Now {Victim.He} knows better." },
			Replies = {
				"Manners? From someone who kicks people in the road?",
				"Kicking folk like dogs. Some lesson.",
				{ Text = "I... I'll stay out of your way, then, {Sir}. Far out of it.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Manners! Oh, wait until {Victim} hears that.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Then perhaps someone should teach you some, {Sir}.", When = { Role = Villager, Nature = Bold } },
				{ Text = "Kicks teach fear, {Sir}. Not manners.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Teaching manners is the Doshin's work. Kick another and you'll learn ours.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "The next lesson you give, you'll be explaining to the captain.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactKickSorry = {
			Label = "That was wrong",
			Show = { Flag = "ReactKick" },
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I shouldn't have kicked {Victim}. It was wrong of me.", "That kick was beneath me. I'll make it right." },
			Replies = {
				"That's more than most swordsmen would say, {Sir}.",
				"Say it to {Victim}. {Victim.HeCap} has the bruise.",
				{ Text = "Oh! Well... I'm glad you see it, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "You'll make it right? {Victim} will faint when I tell {Victim.Him}!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. At least you know it.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Good. Then go and tell {Victim} yourself.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Seeing it is the first step, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Hm. See that it doesn't happen again.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactKickSource = {
			Label = "Who told you?",
			Show = { Flag = "ReactKick" },
			Action = "ReactSource",
			Mood = -2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you that?", "And who's been saying that?" },
			Replies = {
				"{Teller} told me, {Sir}. Half the street saw it besides.",
				"{Teller} spoke of it. {Teller.HeCap} was most upset.",
				{ Text = "N-no one! ...Well. {Teller}. But please don't tell {Teller.Him} I said so!", When = { Role = Villager, Nature = { "Coward", "Timid" } } },
				{ Text = "I heard it from {Teller}, {Sir}. I shouldn't have repeated it.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "{Teller}, of course! {Teller.HeCap} tells everyone everything.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. Go and argue with {Teller.Him}, if you like. It won't change what you did.", When = { Role = Villager, Nature = Bold } },
				{ Text = "Does it matter? ...{Teller}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Teller} came to the guardhouse about it. As people should.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "The Doshin has its ears, swordsman. {Teller} was one of them.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- A duel won
		ReactDuelWonFair = {
			Label = "A fair fight",
			Show = { Flag = "ReactDuelWon" },
			Action = "React",
			Trust = 1,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It was a fair fight. {Loser} knew the rules.", "{Loser} fought well. I was only quicker." },
			Replies = {
				"Fair or not, {Sir}, few could have done it.",
				"So I heard. Clean, they say.",
				{ Text = "Fair... yes, of course, {Sir}. I'd never say otherwise.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Fair and quick! I'll tell it just that way, {Sir}.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Fair, perhaps. It still doesn't make you better than us.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! Then {Loser} has no excuse. Well fought, {Sir}.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "A fair fight is the only kind worth winning, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Fair, yes. {Loser} won't hear the end of it at the guardhouse, though.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "{Loser} said as much. Grudgingly. Don't let it go to your head.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactDuelWonSource = {
			Label = "Who told you?",
			Show = { Flag = "ReactDuelWon" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you about that?", "Word travels fast. Who told you?" },
			Replies = {
				"{Teller}, {Sir}. {Teller.HeCap} spoke of nothing else.",
				"{Teller} told me. The children are acting it out already.",
				{ Text = "{Teller}, {Sir}... I hope that's no trouble.", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller} told me first, but I've told six people since! Was that wrong?", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. And {Loser}'s sour face told me the rest.", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. Such news does not stay quiet.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Loser} won't speak of it. {Teller} was happy to, though.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "{Teller} brought word to the guardhouse. The whole watch knows.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactDuelWonDare = {
			Label = "Care to try?",
			Show = { Flag = "ReactDuelWon" },
			Action = "React",
			Trust = -4,
			Mood = -10,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Would you like to see for yourself? I could show you.", "Pray you never find out how it went." },
			Replies = {
				"No, {Sir}. I've no wish to.",
				"...That isn't funny, {Sir}.",
				{ Text = "N-no! No, {Sir}! I've never held a sword in my life!", When = { Role = Villager, Nature = { "Coward" } } },
				{ Text = "*shakes head quickly* N-no, thank you, {Sir}...", When = { Role = Villager, Nature = { "Timid" } } },
				{ Text = "Please, {Sir}. I meant no offense.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "Oh! I... no. No, I'll just hear about it, thank you.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "A sword doesn't frighten me, {Sir}. Nor does a boast.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Draw on an unarmed villager? Go on, then. Show everyone who you are.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Beating {Loser} made you bold. It did not make you wise.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Careful. {Loser} is one of mine. I might take you up on it.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Win once and you want the whole watch? Mind your tongue, swordsman.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- A duel lost
		ReactDuelLostFair = {
			Label = "I lost fairly",
			Show = { Flag = "ReactDuelLost" },
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{Winner} beat me fairly. There's no shame in it.", "{Winner} was the better blade that day." },
			Replies = {
				"Spoken like a true swordsman, {Sir}.",
				"Not many would admit that, {Sir}.",
				{ Text = "Oh... I'm glad you're not angry about it, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "How gracious! Everyone said you'd sulk. I'll tell them they're wrong.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. At least you lose with dignity.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "That's the spirit. Train hard and try again.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Losing well is a skill too, {Sir}. You have it.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Winner} said you fought well. That's rare praise from {Winner}.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Good. Take it with grace and we'll get along fine.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactDuelLostNext = {
			Label = "Next time, I win",
			Show = { Flag = "ReactDuelLost" },
			Action = "React",
			Mood = -3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Next time, {Winner} won't be so lucky.", "One loss. It won't happen twice." },
			Replies = {
				"Luck had little to do with it, from what I hear.",
				"Perhaps, {Sir}. Perhaps.",
				{ Text = "I-I'm sure you'll win, {Sir}. Of course you will.", When = { Role = Villager, Nature = Shy } },
				{ Text = "A rematch?! Oh, tell me when. I'll bring everyone.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Lucky? Hm. That's what the beaten always say.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! I'd pay to see that rematch.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Anger is a poor teacher, {Sir}. Train instead.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Winner} will be waiting. And training.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Challenge {Winner} again if you like. Fairly, mind.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactDuelLostDeny = {
			Label = "That's not true",
			Show = { Flag = "ReactDuelLost" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I didn't lose to {Winner}. Whoever told you that is lying.", "Lose to {Winner}? Never." },
			Replies = {},
			Branches = {
				Believed = {
					"Oh. Then I heard it wrong, {Sir}. Forgive me.",
					"Hm. Village talk twists everything.",
					{ Text = "O-of course not, {Sir}! How foolish of me.", When = { Role = Villager, Nature = Shy } },
					{ Text = "Hm. Then {Winner} has been boasting. I'll have a word.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"Your bruises tell a different story, {Sir}.",
					"Then why are you limping?",
					{ Text = "Y-yes, {Sir}. You won. Surely. *glances at your bruises*", When = { Role = Villager, Nature = Shy } },
					{ Text = "Oh, {Sir}. The whole village watched.", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "Losing is no shame. Lying about it is.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "{Winner} had the bout written in the guardhouse log, swordsman.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		-- An arrest
		ReactArrestDuty = {
			Label = "Only did my part",
			Show = { Flag = "ReactArrest" },
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I only did what anyone should.", "{Culprit} needed bringing in. That's all." },
			Replies = {
				"Not anyone would, {Sir}. Thank you.",
				"{Village} owes you for it, {Sir}.",
				{ Text = "Still... I'll sleep better tonight, {Sir}. Thank you.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Modest, too! Oh, I'll tell everyone that part.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Most swords on the road wouldn't bother.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! I'd have liked to help you drag {Culprit} in.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Duty well done needs no praise. You have mine anyway.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "The Doshin thanks you all the same. {Culprit} won't trouble anyone now.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "If ever you want a post in the Doshin, {Sir}, speak to the captain.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactArrestProud = {
			Label = "Crime has a price",
			Show = { Flag = "ReactArrest" },
			Action = "React",
			Trust = 1,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{Culprit} got what was coming. So will the next one.", "Crime has a price. I collect it." },
			Replies = {
				"Let's hope there isn't a next one, {Sir}.",
				"Hard words. But {Village} needs them.",
				{ Text = "I... I'll be sure to behave, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "So will the next one! Oh, I like that. I'll tell everyone.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Just keep that sword pointed at the right people.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Good! The roads have too many like {Culprit}.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Justice is not a game, {Sir}. Remember that.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Leave the next one to the Doshin, swordsman. We're not short of hands.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Hm. Hunt for the law, not for coin, and we'll be friends.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactArrestSource = {
			Label = "Who told you?",
			Show = { Flag = "ReactArrest" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you about that?", "Who's been saying that?" },
			Replies = {
				"{Teller}, {Sir}. {Teller.HeCap} watched you drag {Culprit} through the street.",
				"{Teller} told me. Everyone is saying it.",
				{ Text = "{Teller}, {Sir}. {Teller.HeCap} was so relieved.", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller}! Though I'd already guessed, of course.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. Why? Are you shy about it?", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. Good news travels too.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "The captain told us at roll call. {Teller} had already spread it.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "{Teller} came running to the guardhouse with it. Half the village knew before we did.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- A favor done
		ReactFavorNothing = {
			Label = "It was nothing",
			Show = { Flag = "ReactFavor" },
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It was nothing. {Target} needed a hand.", "Anyone would have helped {Target}." },
			Replies = {
				"Not anyone, {Sir}. Most would walk by.",
				"{Target} doesn't think it was nothing.",
				{ Text = "You're too kind, {Sir}. Truly.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Nothing! {Target} hasn't stopped talking about it.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Modest. I didn't expect that from a swordsman.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! Nothing, you say. Well done all the same.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Small kindnesses are the ones remembered, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Fewer troubles for the Doshin, too. Thank you, {Sir}.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactFavorSource = {
			Label = "Who told you?",
			Show = { Flag = "ReactFavor" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you about that?", "How did you hear of that?" },
			Replies = {
				"{Teller} heard it from {Target}, and told me.",
				"{Teller} told me, {Sir}. {Target} tells everyone else.",
				{ Text = "{Teller}, {Sir}. I hope you don't mind.", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller}! Well, and {Target}. And {Okami}. Everyone, really.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. Good deeds don't stay secret, {Sir}.", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. Such things get around.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Teller} mentioned it at the guardhouse. The Doshin likes to hear such things.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactFavorRepaid = {
			Label = "I'll be repaid",
			Show = { Flag = "ReactFavor" },
			Action = "React",
			Trust = -3,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I expect {Target} to repay me.", "Nothing is free. {Target} knows that." },
			Replies = {
				"Ah. So it wasn't kindness after all.",
				"...I see. Of course.",
				{ Text = "Oh... I-I hope {Target} can pay, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Repaid! Oh, {Target} won't like hearing that.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. There it is. Swordsmen always want something.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Then call it a trade, not a kindness.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "A favor with a price is a debt, {Sir}. Say so at the start next time.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Collect your debts fairly, swordsman. No squeezing folk in {Village}.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- A gift given
		ReactGiftKind = {
			Label = "Only a kindness",
			Show = { Flag = "ReactGift" },
			Action = "React",
			Trust = 2,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Only a small kindness.", "{Target} looked like {Target.He} could use it." },
			Replies = {
				"A rare thing, {Sir}. Thank you for it.",
				"{Target} was very touched, {Sir}.",
				{ Text = "That's... that's so kind of you, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Only a kindness? {Target} is telling everyone it was a fortune!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. If you say so.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Then you're a better sort than most swords on the road.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Kindness needs no reason. Well done.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "As long as it's a kindness and not a bribe, I've no quarrel with it.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactGiftSource = {
			Label = "Who told you?",
			Show = { Flag = "ReactGift" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you about that?", "How did you hear of that?" },
			Replies = {
				"{Target} showed {Teller}, and {Teller} told me.",
				"{Teller} told me, {Sir}. Half the village has seen it now.",
				{ Text = "{Teller}, {Sir}... was it meant to be secret?", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller}! But I'd have found out anyway, {Sir}. I always do.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. You gave it in the open, {Sir}.", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. Nothing stays hidden here.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Teller} mentioned it. The Doshin notes gifts. Just in case.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactGiftPrice = {
			Label = "Nothing is free",
			Show = { Flag = "ReactGift" },
			Action = "React",
			Trust = -3,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Nothing is free. {Target} will remember that.", "Gifts buy friends. Remember who gave it." },
			Replies = {
				"So there was a price. I thought as much.",
				"...I'll warn {Target}, then.",
				{ Text = "Oh... I-I'd better not accept anything from you, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "A price! I knew it. I said so to {Woman} only this morning.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "As I thought. A swordsman's gift always hides a hook.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Then {Target} should give it back.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "A gift with strings is a leash, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Buying people? The Doshin doesn't care for that, swordsman.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- An apology made
		ReactApologyMeant = {
			Label = "I meant it",
			Show = { Flag = "ReactApology" },
			Action = "React",
			Trust = 4,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I meant every word I said to {Victim}.", "I wronged {Victim}. Bowing was the least I could do." },
			Replies = {
				"That's rare in a swordsman, {Sir}. Truly.",
				"Then I'm glad to hear it, {Sir}.",
				{ Text = "That's good... that's very good, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Every word? Oh, I must tell {Victim} you said so!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Then don't make it necessary again.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Good. A bow like that takes more courage than a sword.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Then let your deeds keep saying it, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Good. The Doshin would rather see bows than blades.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactApologyDeny = {
			Label = "I never bowed",
			Show = { Flag = "ReactApology" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I bowed to no one.", "Apologize to {Victim}? You heard wrong." },
			Replies = {},
			Branches = {
				Believed = {
					"Oh. Forgive me, {Sir}. People say all sorts.",
					"Hm. My mistake, then.",
					{ Text = "O-of course, {Sir}! I shouldn't have said anything.", When = { Role = Villager, Nature = Shy } },
					{ Text = "Hm. Pity. It was the best thing I'd heard of you.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"{Victim} says otherwise, {Sir}. There's no shame in it.",
					"Pride is a heavy thing to carry, {Sir}.",
					{ Text = "Y-yes, {Sir}. Of course not. *hides a smile*", When = { Role = Villager, Nature = Shy } },
					{ Text = "Oh, but everyone saw! Your forehead was in the dirt!", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "Ashamed of the one decent thing you did? Strange.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "Don't be ashamed of it, swordsman. It's the best report the Doshin has of you.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		ReactApologySource = {
			Label = "Who told you?",
			Show = { Flag = "ReactApology" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you about that?", "Who's been saying that?" },
			Replies = {
				"{Victim} told {Teller}, and {Teller} told me.",
				"{Teller}, {Sir}. Bows that deep get noticed.",
				{ Text = "{Teller}, {Sir}. Was I not meant to know?", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller}! And {Okami}. And then I told the rest.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. Why hide it? It did you credit.", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. Good deeds have loud neighbours.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Teller} mentioned it at the guardhouse. Good to hear, for once.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Revered by the village
		ReactReveredHumble = {
			Label = "I've done little",
			Show = { Flag = "ReactReputeRevered" },
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I only do what I can.", "They're too kind. I've done little." },
			Replies = {
				"Little? You've done more than most, {Sir}.",
				"Modest, too. No wonder they love you.",
				{ Text = "Oh, {Sir}... you're too humble.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Humble as well! I'll tell everyone.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. A little pride would suit you, {Sir}.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! Do a little more, and they'll build you a shrine.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Those who do much rarely say so.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "The Doshin knows what you've done, {Sir}. Don't belittle it.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactReveredProud = {
			Label = "As it should be",
			Show = { Flag = "ReactReputeRevered" },
			Action = "React",
			Trust = -1,
			Mood = -3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "As it should be. I've earned every word.", "Good. They should." },
			Replies = {
				"...Of course, {Sir}.",
				"Hm. Respect is easier lost than earned, {Sir}.",
				{ Text = "Y-yes, {Sir}. Of course you have.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Oh! Well. I'll... tell them you agree.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Earned, yes. Don't let it go to your head.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! Confident. Just don't let it slip.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Pride comes before the fall, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Keep earning it, then. The Doshin remembers.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactReveredSource = {
			Label = "Who says so?",
			Show = { Flag = "ReactReputeRevered" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who says such things?", "Who's been speaking of me?" },
			Replies = {
				"{Teller}, for one. Everyone, really, {Sir}.",
				"{Teller} speaks of you often, {Sir}.",
				{ Text = "{Teller}, {Sir}. And... well, everyone.", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller} started it, but I've added a few things. All true!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}, and anyone with eyes.", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. And deeds speak for themselves.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Teller}, the captain, half the guardhouse. You're well spoken of.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Respected by the village
		ReactRespectedHumble = {
			Label = "Kind of them",
			Show = { Flag = "ReactReputeRespected" },
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "That's kind of them.", "I'm glad to be welcome here." },
			Replies = {
				"You've earned it, {Sir}.",
				"Keep on as you are, and it'll stay that way.",
				{ Text = "And we're glad to have you, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Kind? They'd say more, if you gave them a reason!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Don't waste it.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha. Not many swords are welcome here. Treasure it.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Respect is kept the way it's earned, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Mind you keep it that way.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactRespectedProud = {
			Label = "I've earned it",
			Show = { Flag = "ReactReputeRespected" },
			Action = "React",
			Trust = -1,
			Mood = -2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I've earned it.", "And they should. I've done enough for {Village}." },
			Replies = {
				"Hm. So you have, {Sir}. Mostly.",
				"Perhaps. Don't spend it all at once.",
				{ Text = "Y-yes, {Sir}. Of course.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Oh, and so modest! ...That's a jest, {Sir}.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Earned some of it. Don't count the rest.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Ha! Then earn some more.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Earned once, it must be earned again, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "The Doshin decides who's earned what, swordsman. But yes. Mostly.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactRespectedSource = {
			Label = "Who says so?",
			Show = { Flag = "ReactReputeRespected" },
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who says so?", "Who's been speaking of me?" },
			Replies = {
				"{Teller} spoke well of you, {Sir}.",
				"{Teller}, mostly. And others.",
				{ Text = "{Teller}, {Sir}. Only good things!", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller}! Though {Teller.He} exaggerates. A little.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller}. Why, do you doubt it?", When = { Role = Villager, Nature = Bold } },
				{ Text = "{Teller}. And your own conduct.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "{Teller}, and the reports at the guardhouse.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Distrusted by the village
		ReactDistrustedDeny = {
			Label = "They're wrong",
			Show = { Flag = "ReactReputeDistrusted" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Whatever they say, they're wrong about me.", "People talk. It isn't true." },
			Replies = {},
			Branches = {
				Believed = {
					"Perhaps, {Sir}. People do talk.",
					"I hope so, {Sir}. I'd like to think better of you.",
					{ Text = "Oh! Then... I'm glad, {Sir}.", When = { Role = Villager, Nature = Shy } },
					{ Text = "Then prove it. The Doshin is still watching.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"People don't make such things up from nothing, {Sir}.",
					"Words won't change their minds. Deeds might.",
					{ Text = "I-I'm sure you're right, {Sir}. *keeps a step back*", When = { Role = Villager, Nature = Shy } },
					{ Text = "Oh, they're not wrong, {Sir}. I've heard everything.", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "Then show them. Talking won't do it.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "The Doshin has its own reports, swordsman. They agree with the village.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		ReactDistrustedChance = {
			Label = "Give me a chance",
			Show = { Flag = "ReactReputeDistrusted" },
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Give me a chance. I'll prove them wrong.", "I know what they think. I mean to change it." },
			Replies = {
				"A chance, then, {Sir}. Don't waste it.",
				"We'll see. Deeds, not words.",
				{ Text = "I... I'll try, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Oh, I'd love to tell them they were wrong! Give me something to tell.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Chances are earned too, {Sir}.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Fair enough. Show me.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Time will tell, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "One chance. The Doshin keeps count.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactDistrustedProud = {
			Label = "Let them talk",
			Show = { Flag = "ReactReputeDistrusted" },
			Action = "React",
			Trust = -3,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Let them talk. I don't care what they think.", "Whispers don't trouble me." },
			Replies = {
				"Then don't wonder why doors close on you, {Sir}.",
				"As you like. They will talk.",
				{ Text = "O-oh... yes, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Oh, they will, {Sir}. Believe me.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Then why ask anything of us?", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Brave words. Lonely ones, too.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Those who care nothing for others rarely keep friends.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "The Doshin cares, swordsman. Remember that.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Infamous in the village
		ReactInfamousDeny = {
			Label = "Lies, all of it",
			Show = { Flag = "ReactReputeInfamous" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Lies. Every word they say about me.", "Whatever they say, it's lies." },
			Replies = {},
			Branches = {
				Believed = {
					"I... I hope so, {Sir}. I truly do.",
					"Then the village has been unkind to you, {Sir}.",
					{ Text = "Y-yes! Of course! Lies! I never believed them!", When = { Role = Villager, Nature = Shy } },
					{ Text = "Hm. Then the reports are wrong. We'll see.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"Then the blood on the road is a lie too, {Sir}?",
					"Everyone can't be lying, {Sir}.",
					{ Text = "Of c-course, {Sir}... *trembling*", When = { Role = Villager, Nature = Shy } },
					{ Text = "Lies? I've heard it from too many mouths, {Sir}.", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "Say that to the families you've hurt.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "The Doshin has your name in its book, swordsman. That's no lie.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		ReactInfamousFear = {
			Label = "Then fear me",
			Show = { Flag = "ReactReputeInfamous" },
			Action = "React",
			Trust = -8,
			Mood = -15,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Then you know to fear me.", "Good. Then you know what I'll do." },
			Replies = {
				"*steps back*",
				"...I'll stay out of your way.",
				{ Text = "P-please! I have a family!", When = { Role = Villager, Nature = { "Coward" } } },
				{ Text = "*whimpers and stares at the ground*", When = { Role = Villager, Nature = { "Timid" } } },
				{ Text = "Y-yes, {Sir}. Whatever you want.", When = { Role = Villager, Nature = { "Meek" } } },
				{ Text = "I... I'll tell no one I saw you. No one!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Fear you? I'll spit on your grave first.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "I won't run from you. Do what you like.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Fear isn't respect, {Sir}. You'll learn the difference.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Threatening folk in front of the Doshin? You make my work easy.", When = { Role = Guard, Nature = AnyNature } },
				{ Text = "Keep talking, swordsman. Every word is another length of rope.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactInfamousChange = {
			Label = "I want to change",
			Show = { Flag = "ReactReputeInfamous" },
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I know what I've done. I mean to change.", "I'm not proud of it. I want to make amends." },
			Replies = {
				"...Then start now, {Sir}. Before it's too late.",
				"Change takes years. Ruin took a day.",
				{ Text = "R-really? I... hope so, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Change? Oh, that would be a story to tell!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Words, {Sir}. Show me deeds.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Then make amends. The village will see it.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "The road back is long. Walk it.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "The Doshin will believe it when it sees it.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		-- Caught lying about themselves
		ReactLieReasons = {
			Label = "I had my reasons",
			Show = { Flag = "ReactLie" },
			Action = "React",
			Trust = -1,
			Mood = -2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I had my reasons for what I said.", "A stranger doesn't tell everything at first meeting." },
			Replies = {
				"Reasons. Everyone has reasons, {Sir}.",
				"Then trust is something you'll have to earn back.",
				{ Text = "I-I'm sure they were good reasons, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Reasons! What reasons? Tell me!", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Reasons don't make a lie honest.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Then tell the truth now.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "A lie with reasons is still a lie.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Give your reasons to the Doshin, then. Truthfully, this time.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactLieAdmit = {
			Label = "So I lied.",
			Show = { Flag = "ReactLie" },
			Action = "React",
			Trust = -3,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "So I lied. What of it?", "Yes, I lied. I'd do it again." },
			Replies = {
				"At least you admit it, {Sir}.",
				"Then I'll believe nothing you say.",
				{ Text = "Oh... I... see, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "You admit it! Wait until everyone hears.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Shameless. I'll remember it.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Honest about lying. A strange sort of honor.", When = { Role = Villager, Nature = { "Brave" } } },
				{ Text = "Then your words are worth nothing here.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Lying to the Doshin is no small matter, swordsman. Remember that.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		ReactLieDeny = {
			Label = "I told no lie",
			Show = { Flag = "ReactLie" },
			Action = "ReactDeny",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I told no lie.", "Everything I said was true." },
			Replies = {},
			Branches = {
				Believed = {
					"Perhaps the village misjudged you, {Sir}.",
					"Hm. Then I'll take you at your word. Once.",
					{ Text = "O-of course, {Sir}. Forgive me.", When = { Role = Villager, Nature = Shy } },
					{ Text = "Very well. The Doshin will keep its own counsel.", When = { Role = Guard, Nature = AnyNature } },
				},
				Doubted = {
					"Peaceful folk don't leave blood in the street, {Sir}.",
					"A second lie on top of the first, {Sir}?",
					{ Text = "Y-yes, {Sir}. True. All true.", When = { Role = Villager, Nature = Shy } },
					{ Text = "Oh, {Sir}. Everyone knows. Everyone.", When = { Role = Villager, Nature = { "Gossip" } } },
					{ Text = "Your deeds say otherwise.", When = { Role = Villager, Nature = { "Stoic", "Proud", "Brave" } } },
					{ Text = "The Doshin keeps records, swordsman. They don't match your story.", When = { Role = Guard, Nature = AnyNature } },
				},
			},
		},

		-- Answers written for particular opening lines rather than a whole subject. They are in no node:
		-- a line of Deeds offers them through its Answers.
		AnswerNoHarm = {
			Label = "I won't hurt you",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I won't hurt you. You have my word.", "Easy. My sword stays where it is." },
			Replies = {
				"...I'd like to believe that, {Sir}.",
				{ Text = "Y-you mean it? Then... then may I breathe now?", When = { Role = Villager, Nature = Shy } },
				{ Text = "Oh, thank the kami. My knees were about to go.", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerMurderRegret = {
			Label = "I'm not proud of it",
			Action = "React",
			Trust = 1,
			Mood = 3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'm not proud of it. I see {Victim}'s face every night.", "I'd take that blow back if I could." },
			Replies = {
				"That won't bring {Victim} back, {Sir}. But it's something.",
				{ Text = "Then... light some incense for {Victim}, {Sir}. Please.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Good. I hope it keeps you awake for years.", When = { Role = Villager, Nature = Bold } },
				{ Text = "Save the regret for the magistrate. He'll want to hear it.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerMurderAdmit = {
			Label = "It's true",
			Action = "React",
			Trust = -6,
			Mood = -12,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It's true. I killed {Victim}.", "They say right. It was me." },
			Replies = {
				"...I was hoping you'd say no.",
				{ Text = "Oh. Oh... I s-see. I think I hear my mother calling.", When = { Role = Villager, Nature = Shy } },
				{ Text = "You just... say it? Out loud? To me, of all people?", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Then we have your own word for it, swordsman. That will be remembered.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerMindYours = {
			Label = "Not your concern",
			Action = "React",
			Trust = -4,
			Mood = -8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "That's between us. It doesn't concern you.", "Mind your own affairs." },
			Replies = {
				"It happened on our street, {Sir}. That makes it our concern.",
				{ Text = "Y-yes, {Sir}. None of my business. None at all.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Everything here is my concern, {Sir}. Ask anyone.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "I'll mind what I please.", When = { Role = Villager, Nature = Bold } },
				{ Text = "Everything on this street concerns the Doshin.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerStayClear = {
			Label = "Stay out of my way",
			Action = "React",
			Trust = -5,
			Mood = -10,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Then stay out of my way.", "Good. Keep it that way." },
			Replies = {
				"...Gladly, {Sir}.",
				{ Text = "Yes! Out of the way! I'm out of the way! Is this far enough?", When = { Role = Villager, Nature = Shy } },
				{ Text = "The road is wide enough for both of us, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
			},
		},

		AnswerSource = {
			Label = "Who told you?",
			Action = "ReactSource",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Who told you that?", "Where did you hear it?" },
			Replies = {
				"{Teller} told me, {Sir}.",
				{ Text = "{Teller}... but please, {Sir}, don't say it came from me.", When = { Role = Villager, Nature = Shy } },
				{ Text = "{Teller}! And you know how {Teller.He} loves to talk. Not like me.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "{Teller} reported it. That's how it should be done.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerBackDown = {
			Label = "I've no quarrel here",
			Action = "React",
			Trust = 2,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I've no quarrel with you.", "One fight was enough for me." },
			Replies = {
				"Hm. Then we'll leave it there.",
				{ Text = "Hm. Didn't expect that. Good.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerTempt = {
			Label = "Don't tempt me",
			Action = "React",
			Trust = -4,
			Mood = -12,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Don't tempt me.", "Say that again when I'm in a worse mood." },
			Replies = {
				"I'm still standing here, aren't I?",
				{ Text = "Tempt you? I'm telling you. Hands off people here.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerBehave = {
			Label = "It won't happen again",
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It won't happen again. You have my word.", "That was the last time." },
			Replies = {
				"I'll hold you to that, {Sir}.",
				{ Text = "That's... a relief, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "We'll see how long that lasts.", When = { Role = Villager, Nature = Bold } },
				{ Text = "A promise is only as good as its second day, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Good. Then we won't need to speak of it twice.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerTraining = {
			Label = "Years of training",
			Action = "React",
			Trust = 1,
			Mood = 3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Years of training. Nothing more.", "Ten thousand cuts at a post, and one that counted." },
			Replies = {
				"Then it was time well spent, {Sir}.",
				{ Text = "Years... I get tired just sweeping the step.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Years! And I tell people you were born with it. It sounds better.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "It shows. My recruits could learn from that.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerThanks = {
			Label = "My thanks",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "My thanks. That means something.", "Kind words. Thank you." },
			Replies = {
				"I only say what I think, {Sir}.",
				{ Text = "Oh! Y-you're welcome, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Don't thank me. Just give me no reason to take it back.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerTooKind = {
			Label = "You're too kind",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "You're too kind.", "You make me sound better than I am." },
			Replies = {
				"Not at all, {Sir}. I mean it.",
				{ Text = "*blushes* I-it's only the truth, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Kind? Wait until you hear how I tell it to the others!", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerChildren = {
			Label = "Swords aren't toys",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Tell the children a sword isn't a toy.", "They'd do better to learn letters." },
			Replies = {
				"I'll tell them, {Sir}. They'll go on hitting each other with ladles.",
				{ Text = "Wise. I've confiscated four sticks this morning.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerNoChallenge = {
			Label = "I won't challenge you",
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I won't challenge you. I don't draw on farmers.", "You're safe. I only duel those who want it." },
			Replies = {
				"That's good to hear, {Sir}.",
				{ Text = "Oh, thank you! I'd have lost, you know. Very quickly.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerHoe = {
			Label = "A hoe is honest work",
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "A hoe feeds people. A sword never has.", "There's no shame in a hoe. It's honest work." },
			Replies = {
				"No swordsman ever said that to me before, {Sir}.",
				{ Text = "I... I'll tell my hoe you said so, {Sir}.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerNotRespect = {
			Label = "I didn't ask for it",
			Action = "React",
			Trust = -1,
			Mood = -2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I didn't ask for respect.", "Then keep your respect. I have my sword." },
			Replies = {
				"No. And that's just as well.",
				{ Text = "Hm. An honest answer, at least.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerAgree = {
			Label = "You're right",
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "You're right. Winning proves little.", "I know. Respect takes longer than a duel." },
			Replies = {
				"Hm. Not many with a sword would say so.",
				{ Text = "Hm. Now that earns you a little.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerAlwaysFair = {
			Label = "I always fight fair",
			Action = "React",
			Trust = 2,
			Mood = 3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I always fight fairly.", "I know no other way to fight." },
			Replies = {
				"Then we'll have no trouble, you and I.",
				{ Text = "Keep to that and you'll never see the inside of our cells.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerDuelTell = {
			Label = "Let me tell you",
			Action = "React",
			Trust = 3,
			Mood = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "{Loser} rushed in. I stepped aside. The rest was quick.", "We circled a while. {Loser} blinked first." },
			Replies = {
				"I could listen to that twice, {Sir}.",
				{ Text = "And then? No, don't tell me. I'll make up the rest!", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerDuelNothing = {
			Label = "Nothing to tell",
			Action = "React",
			Mood = -2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "There's little to tell. It ended.", "Two swords, one winner. That's the story." },
			Replies = {
				"Short story, {Sir}.",
				{ Text = "That's all? I'll have to add a storm. And a crying widow.", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerProtect = {
			Label = "I'd protect it",
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "If {Village} needs a sword, it has mine.", "I'd rather guard a village than burn one." },
			Replies = {
				"Then I'm glad you came, {Sir}.",
				{ Text = "I'll remember you said so, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
				{ Text = "Good. We'll stand beside you, then.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerNeither = {
			Label = "I'm passing through",
			Action = "React",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Neither. I'm only passing through.", "I came for rice and a bed, not for that." },
			Replies = {
				"Storms pass through too, {Sir}.",
				{ Text = "Then pass gently.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerRuin = {
			Label = "That depends on you",
			Action = "React",
			Trust = -6,
			Mood = -12,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "That depends on how I'm treated.", "Be good to me and you'll never find out." },
			Replies = {
				"...That's no answer to give, {Sir}.",
				{ Text = "Threaten us and you'll find we have teeth.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerHurtFine = {
			Label = "I'm fine",
			Action = "React",
			Trust = 1,
			Mood = 2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'm fine. It's only a bruise.", "I've had worse from doorframes." },
			Replies = {
				"If you say so, {Sir}. {Doctor} is there if it swells.",
				{ Text = "You're... leaning a little, {Sir}. But if you're sure.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerHurtYes = {
			Label = "It does hurt",
			Action = "React",
			Trust = 3,
			Mood = 5,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It hurts, yes. Thank you for asking.", "My ribs would agree with you." },
			Replies = {
				"Then go and see {Doctor}, {Sir}. Today, not tomorrow.",
				{ Text = "Oh no. Oh dear. Sit, {Sir}. Please. Slowly.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerTongue = {
			Label = "Watch your tongue",
			Action = "React",
			Trust = -4,
			Mood = -12,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Watch your tongue.", "Fearsome enough for you." },
			Replies = {
				"There's the temper. No wonder you lost.",
				{ Text = "Ha. {Winner} should have hit you a little harder.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerOurSide = {
			Label = "I'm on your side",
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'm on your side. You needn't worry.", "These arms won't be turned on you." },
			Replies = {
				"I'll sleep better for hearing it, {Sir}.",
				{ Text = "Good. Good! Because I bruise very easily, {Sir}.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerLeaveIt = {
			Label = "I'll leave it to you",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Next time I'll leave it to you.", "I was only closer. The work is yours." },
			Replies = {
				"Hm. Well said.",
				{ Text = "Hm. You can hold the rope next time. Nothing more.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerTooSlow = {
			Label = "You were too slow",
			Action = "React",
			Trust = -3,
			Mood = -8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Someone had to. You were too slow.", "Then be faster than me." },
			Replies = {
				"...I said I wouldn't complain. Don't push it.",
				{ Text = "I had the other side of the village to walk, swordsman. Alone.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerArrestTell = {
			Label = "It was {Culprit}",
			Action = "React",
			Trust = 3,
			Mood = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It was {Culprit}. A lot of shouting, then none.", "{Culprit}. Ran well, but not far." },
			Replies = {
				"{Culprit}! Well. That's one less to worry about.",
				{ Text = "{Culprit}! I knew it! I always said so! From today I always said so!", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerForNothing = {
			Label = "For nothing, yes",
			Action = "React",
			Trust = 4,
			Mood = 7,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "For nothing, yes. {Target} needed help.", "I got a smile for it. That was plenty." },
			Replies = {
				"Then there's hope for swordsmen yet.",
				{ Text = "For nothing! Nobody will believe me. I'll tell them anyway.", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerGods = {
			Label = "Not for the gods",
			Action = "React",
			Trust = 2,
			Mood = 3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I did it for {Target}, not for the gods.", "If the gods were watching, they could have helped." },
			Replies = {
				"All the more reason for them to notice, {Sir}.",
				{ Text = "Perhaps they did, {Sir}. Perhaps they sent you.", When = { Role = Villager, Nature = { "Stoic" } } },
			},
		},

		AnswerNotAlike = {
			Label = "Not all are alike",
			Action = "React",
			Trust = 2,
			Mood = 3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Not every sword on the road is the same.", "Judge me by what I do, then." },
			Replies = {
				"That's what I'll do.",
				{ Text = "I will. And so far, not bad.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerAskMe = {
			Label = "Just ask me",
			Action = "React",
			Trust = 4,
			Mood = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "If you need something, just ask me.", "I'll think of you. You have my word." },
			Replies = {
				"I'll hold you to it, {Sir}!",
				{ Text = "R-really? I'll have to think of something. Something small!", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerBusy = {
			Label = "My hands are full",
			Action = "React",
			Trust = -1,
			Mood = -3,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "My hands are full for now.", "I can't help everyone." },
			Replies = {
				"Of course, {Sir}. Another time.",
				{ Text = "Oh, no, of course! I shouldn't have said anything.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerNoRomance = {
			Label = "It's not like that",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It's not like that. {Target} needed it.", "There's nothing for the village to know." },
			Replies = {
				"Of course not, {Sir}.",
				{ Text = "No, no. Of course. I'll tell everyone it's not like that. Twice.", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerSecret = {
			Label = "That's our secret",
			Action = "React",
			Trust = 2,
			Mood = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "That's between {Target} and me.", "If I told you, the whole village would know." },
			Replies = {
				"As you like, {Sir}.",
				{ Text = "A SECRET? You can't say that to me and just stand there!", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerNoPrice = {
			Label = "There's no price",
			Action = "React",
			Trust = 3,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "There's no price. {Target} owes me nothing.", "This one came without strings." },
			Replies = {
				"Then I spoke too soon.",
				{ Text = "Hm. We'll see if you still say so in a month.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerPurse = {
			Label = "My purse has a bottom",
			Action = "React",
			Trust = 1,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Then they'll find my purse has a bottom.", "They'll be disappointed. I'm nearly out of coin." },
			Replies = {
				"Ha. Most purses do, {Sir}.",
				{ Text = "An empty purse makes an honest friend, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
			},
		},

		AnswerLetThemAsk = {
			Label = "Let them ask",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Let them ask. If I can help, I will.", "Asking is free." },
			Replies = {
				"Don't say that too loudly, {Sir}. There'd be a line to the bridge.",
			},
		},

		AnswerNoBribe = {
			Label = "I'd never bribe you",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'd never insult the Doshin that way.", "A bribe? No. I'd rather be arrested honestly." },
			Replies = {
				"Good. Then there's nothing more to say.",
				{ Text = "Hah. Good answer. Keep it.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerHowMuch = {
			Label = "What would it cost?",
			Action = "React",
			Trust = -6,
			Mood = -12,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Out of curiosity, what would one cost?", "Everyone has a price. What's yours?" },
			Replies = {
				"I'll pretend I didn't hear that.",
				{ Text = "The last one who asked me that is still in a cell. Shall I introduce you?", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerForced = {
			Label = "I had no choice",
			Action = "React",
			Trust = -2,
			Mood = -4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I had no choice. Don't make much of it.", "It was that or worse trouble." },
			Replies = {
				"Ah. And here I was, thinking well of you.",
				{ Text = "Oh. Well... it was still a very nice bow, {Sir}.", When = { Role = Villager, Nature = Shy } },
				{ Text = "A bow without the heart is only a stretch, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
			},
		},

		AnswerNoPromise = {
			Label = "I promise nothing",
			Action = "React",
			Trust = -3,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I promise nothing.", "That depends on the next one who crosses me." },
			Replies = {
				"Then the bow was worth little, {Sir}.",
				{ Text = "Thought so. A bow with one eye open.", When = { Role = Villager, Nature = Bold } },
			},
		},

		AnswerSamePeople = {
			Label = "A farmer deserves it",
			Action = "React",
			Trust = 4,
			Mood = 7,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "A wrong is a wrong, farmer or lord.", "{Victim} deserved it as much as any lord." },
			Replies = {
				"Say that at the castle one day, {Sir}.",
				{ Text = "I... I have to sit down. Nobody says such things.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerTea = {
			Label = "I'd love some tea",
			Action = "React",
			Trust = 3,
			Mood = 8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Tea would be welcome. Thank you.", "I never turn down tea." },
			Replies = {
				"I'll put the water on, {Sir}! The good leaves today.",
				{ Text = "Oh! You said yes! I'd better find the good cup.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerNoTea = {
			Label = "Another time",
			Action = "React",
			Trust = 1,
			Mood = 2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Another time. But thank you.", "Keep it warm for me." },
			Replies = {
				"The kettle is always on for you, {Sir}.",
			},
		},

		AnswerBeBetter = {
			Label = "Better than me",
			Action = "React",
			Trust = 3,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Let them be better than me.", "Tell them to be kind first. The sword can wait." },
			Replies = {
				"That's just why they look up to you, {Sir}.",
			},
		},

		AnswerGladRoads = {
			Label = "So am I",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "So am I. They're good roads.", "And I'm glad you guard them." },
			Replies = {
				"Safe travels, then.",
				{ Text = "Hm. Between the two of us, they might stay that way.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerMightAsk = {
			Label = "I may do that",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I may take you up on that.", "I'll remember that. Thank you." },
			Replies = {
				"Please do, {Sir}.",
				{ Text = "My door isn't barred to you, {Sir}.", When = { Role = Villager, Nature = { "Stoic" } } },
			},
		},

		AnswerNeedNothing = {
			Label = "I need nothing",
			Action = "React",
			Trust = 1,
			Mood = 2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I need nothing. The welcome is enough.", "Keep it for someone who has less." },
			Replies = {
				"Then you'll have the welcome every time, {Sir}.",
			},
		},

		AnswerMostly = {
			Label = "Mostly?",
			Action = "React",
			Trust = 2,
			Mood = 6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Mostly? What about the rest?", "I'd like to hear the other things." },
			Replies = {
				"Small things, {Sir}. Nothing worth repeating.",
				{ Text = "That you snore. I defended you! I said nobody could know that.", When = { Role = Villager, Nature = { "Gossip" } } },
			},
		},

		AnswerTreatsWell = {
			Label = "It does",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It does. Better than most places.", "Well enough that I keep coming back." },
			Replies = {
				"That's good to hear, {Sir}.",
				{ Text = "Oh, good! I worried. I worry a lot.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerCouldBetter = {
			Label = "It could be warmer",
			Action = "React",
			Mood = -2,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "It could be warmer.", "Some doors still close when I pass." },
			Replies = {
				"Give them time, {Sir}.",
				{ Text = "Oh... I'm sorry, {Sir}. One of those might have been mine.", When = { Role = Villager, Nature = Shy } },
			},
		},

		AnswerNoTrouble = {
			Label = "I want no trouble",
			Action = "React",
			Trust = 2,
			Mood = 4,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'm not here for trouble.", "No trouble. Not today." },
			Replies = {
				"See that it stays so.",
				{ Text = "Oh, good. Thank you, {Sir}. We've had enough of it.", When = { Role = Villager, Nature = Shy } },
				{ Text = "Then walk on, hands where I can see them, and we'll get along.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerWatchAll = {
			Label = "Watch all you like",
			Action = "React",
			Trust = -3,
			Mood = -6,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Watch all you like.", "Then I hope it enjoys the view." },
			Replies = {
				"We will.",
				{ Text = "We will, swordsman. In shifts.", When = { Role = Guard, Nature = AnyNature } },
			},
		},

		AnswerStay = {
			Label = "I'll go when I please",
			Action = "React",
			Trust = -3,
			Mood = -8,
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'll leave when I please.", "The road is free. So am I." },
			Replies = {
				"Then the rest of us will wait, {Sir}.",
				{ Text = "Then don't expect a single door to open for you.", When = { Role = Villager, Nature = Bold } },
			},
		},

		-- Leaving what the NPC brought up unanswered
		ReactLetItGo = {
			Label = "Let it be",
			Action = "React",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "I'd rather not speak of it.", "Let's leave that be." },
			Replies = {
				"As you wish, {Sir}.",
				"Mm. As you like.",
				{ Text = "Y-yes, {Sir}. Forget I said anything.", When = { Role = Villager, Nature = { "Coward", "Timid" } } },
				{ Text = "Oh, but I so wanted to hear it! ...Very well.", When = { Role = Villager, Nature = { "Gossip" } } },
				{ Text = "Hm. Suit yourself.", When = { Role = Villager, Nature = { "Proud" } } },
				{ Text = "Hm. As you like.", When = { Role = Guard, Nature = AnyNature } },
			},
		},
	},

	Errands = {
		{
			Ask = "Would you tell {T} the borrowed tools are ready? The {T.Job}, last seen {Direction} of here.",
			Tell = "{Giver} says the tools you lent are ready.",
			Answer = "At last! My thanks, {Sir}.",
		},
		{
			Ask = "Would you find {T}, the {T.Job}, and say I'm paying at the teahouse tonight? Last seen {Direction} of here.",
			Tell = "{Giver} is paying at the teahouse tonight.",
			Answer = "{Giver}, paying? A miracle. Tell {Giver} I'll be there.",
		},
		{
			Ask = "{T} still owes me for the sake. Remind them, would you? The {T.Job}, last seen {Direction} of here.",
			Tell = "{Giver} says you still owe for the sake.",
			Answer = "Tch. Tell {Giver} I'll pay after the harvest.",
		},
		{
			Ask = "Would you ask after {T}'s mother? I can't leave my work. The {T.Job}, {Direction} of here.",
			Tell = "{Giver} asks whether your mother is any better.",
			Answer = "She is, thanks be to the kami. Kind of {Giver} to ask.",
		},
		{
			Ask = "Warn {T} the river's too high for the low path home. The {T.Job}, last seen {Direction} of here.",
			Tell = "{Giver} says the river's too high. Don't take the low path home.",
			Answer = "Good to know, {Sir}. I'm in {Giver}'s debt.",
		},
		{
			Ask = "Tell {T} I need a hand at {N.Workplace} at dawn tomorrow. The {T.Job}, last seen {Direction} of here.",
			Tell = "{Giver} needs a hand at dawn tomorrow.",
			Answer = "Again? ...Fine. Tell {Giver} I'll be there.",
		},
	},

	-- Asked by an NPC now and then, once the talk has warmed up; guards care most who you serve.
	Questions = {
		{
			Key = "Lord",
			Role = "Guard",
			Node = "QLord",
			Ask = {
				"Before you go on, swordsman: whose man are you?",
				"Your crest is worn smooth. Whom do you serve, sir?",
				"A sword like that belongs to someone's house. Whose?",
			},
		},
		{
			Key = "Purpose",
			Node = "QPurpose",
			Ask = {
				"Forgive my asking, {Sir}... what brings a swordsman to {Village}?",
				"And what business brings you here, if I may ask?",
				{ Text = "State your purpose in {Village}, swordsman.", When = { Role = { "Guard" } } },
				{ Text = "Y-you're not here for trouble, are you, {Sir}?", When = { Nature = { "Coward", "Timid" } } },
			},
		},
		{
			Key = "Origin",
			Node = "QOrigin",
			Ask = {
				"You're not from around here. Where do you hail from, {Sir}?",
				"That accent... where are you from, {Sir}?",
				{ Text = "A new face! Where from, {Sir}? Everyone will want to know.", When = { Nature = { "Gossip" } } },
			},
		},
		{
			Key = "Lord",
			Role = "Villager",
			Node = "QLord",
			Ask = {
				"Do you serve some great house, {Sir}? Or... are you on your own?",
				{ Text = "Two swords and no retinue. Masterless, are you, {Sir}?", When = { Nature = { "Proud", "Brave", "Stoic" } } },
			},
		},
	},

	Openers = {
		{
			Id = "RN_Spar",
			When = { Role = Ronin, Nature = Bold, Standing = Civil, Attitude = Calm, Wanted = false },
			Lines = {
				"You there. I've been bored since breakfast. Is that sword any good?",
				"Good shoulders, steady hands. Tell me you know how to use them.",
			},
			Node = "RoninSpar",
			Chance = 0.6,
		},
		{
			Id = "RN_Lord",
			When = { Role = Ronin, Standing = { "Stranger" }, Attitude = Calm, Wanted = false },
			Lines = {
				"Two swords and no crest. Whose man are you?",
				"Let me guess. You had a lord too, once.",
			},
			Node = "QLord",
			Chance = 0.5,
		},
	},

	Greetings = {
		Lie = {
			"You told us you came in peace, swordsman. The village remembers.",
			"A retainer, you said? Retainers don't leave blood in the street.",
			"Came in peace, did you? Everyone knows what you did.",
			{ Text = "You lied to the Doshin about who you are. That's noted, swordsman.", When = { Role = { "Guard" } } },
		},
		Swap = {
			"I'm {N}, by the way. And you are? ...{P}. I'll remember that.",
			"Ask for {N} when you're back. {P}, was it? Good.",
			{ Text = "Oh, I never said... I'm {N}. And you? ...{P}. Thank you, {P}.", When = { Role = Villager, Nature = Shy } },
			{ Text = "{N}, of the Doshin. Your name, for the log? ...{P}. Noted.", When = { Role = Guard, Nature = AnyNature } },
		},
		Camp = {
			{ Text = "The village sent you. Say what you came to say, then.", When = { Nature = { "Stoic" } } },
			{ Text = "You walk like someone with a message. I'm listening.", When = { Nature = { "Stoic" } } },
			{ Text = "So they found someone to speak for them. Choose your words well.", When = { Nature = { "Proud" } } },
			{ Text = "You address a samurai. Remember it when you open your mouth.", When = { Nature = { "Proud" } } },
			{ Text = "Company! Did you bring coin, sake or trouble? I'll take any.", When = { Nature = { "Brave" } } },
			{ Text = "Let me guess. They want me gone and nobody dared say it.", When = { Nature = { "Brave" } } },
		},
		ErrandCheck = {
			"Did {T} get my message, {Sir}?",
			"Did you find {T} yet, {Sir}?",
			"{Sir}! Were you able to speak with {T}?",
			"And my message, {Sir}? What did {T} say?",
		},
		ErrandRecall = {
			"I gave you a message for {T}, {Sir}.",
			"A word to {T}, {Sir}. That was all.",
		},
		SawIt = {
			"Nobody had to tell me, {Sir}. I was there.",
			"I saw it with my own eyes, {Sir}.",
			{ Text = "N-nobody told me, {Sir}. I was right there. I wish I hadn't been.", When = { Role = Villager, Nature = { "Coward", "Timid", "Meek" } } },
			{ Text = "Told me? I had the best view in the street!", When = { Role = Villager, Nature = { "Gossip" } } },
			{ Text = "My own eyes.", When = { Role = Villager, Nature = { "Stoic" } } },
			{ Text = "I was standing there. You were too busy to notice.", When = { Role = Villager, Nature = { "Proud", "Brave" } } },
			{ Text = "I was on duty, swordsman. Watching is what I'm for.", When = { Role = Guard } },
		},
	},
}

return Dialogue
