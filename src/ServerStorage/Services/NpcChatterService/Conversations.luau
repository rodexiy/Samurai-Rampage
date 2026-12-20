-- What two villagers talk about when they meet in the street. A starts, B answers, and each entry of
-- Lines is { Speaker, Text }.
--
-- Names in braces are filled in when the conversation starts:
--   {A}, {B}                      the two villagers
--   {A.Job}, {B.Job}              their trade ("carpenter")
--   {A.Workplace}, {B.Workplace}  where they work ("the temple roof")
--   {A.Father}, {B.Mother}, ...   their family: Father, Mother, Wife, Son, Daughter, Brother, Sister
--   {Headman}, {Priest}, {Doctor}, {Magistrate}, {Lender}, {Okami}   people the whole village knows
--   {Someone}, {Woman}            a neighbour neither of them is related to
--   {Village}                     the village they live in
--
-- Life in a village of the Edo era: the rice tax paid through the headman, the seasons of planting
-- and harvest, festivals, the bathhouse, pilgrimages to Ise, arranged marriages, the temple school,
-- and the rumours of bandits, ronin, foxes and kappa that keep the roads empty at night.
-- A conversation that only makes sense in some weather, season or time of day has
-- When = { Weather = {...}, Season = {...}, Time = {...} }, with the same values as NpcSpeechService
-- lines; it is only picked when the moment fits.
--
-- Roles = { A's role, B's role } says who it is for; without it, two villagers. A guard is "Guard".
-- Gossip = "Good" or "Bad" marks talk about a player close by that A likes or dislikes; {P} is that
-- player's name, or "that stranger" when A never learned it.
export type Line = { string }
export type Conversation = {
	When: { Weather: { string }?, Season: { string }?, Time: { string }? }?,
	Roles: { string }?,
	Gossip: string?,
	Lines: { Line },
}

local Conversations: { Conversation } = {
	-- Family
	{
		When = { Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Ah, {B}! How is your father doing?" },
			{ "B", "{B.Father}? His back gave out again after the rice planting." },
			{ "A", "Tell him to see Doctor {Doctor}. The moxa did wonders for my knees." },
			{ "B", "I'll try. But he's too proud to admit he's old." },
		},
	},
	{
		Lines = {
			{ "A", "{B}, how's your mother? I heard she had a fever." },
			{ "B", "She's better, thank the kami. Doctor {Doctor} brewed her some bitter tea." },
			{ "A", "Bitter is good. Bitter means it works." },
			{ "B", "That's what she said, right before she spat it out." },
		},
	},
	{
		Lines = {
			{ "A", "Is it true? Your sister {B.Sister} is getting married?" },
			{ "B", "It is. The go-between found a cooper's son from the next village." },
			{ "A", "A cooper! Good, steady work. Have they met yet?" },
			{ "B", "Once, at the shrine. She says he has kind eyes and big ears." },
			{ "A", "Ha! Big ears hear their wife well. A good match." },
		},
	},
	{
		Lines = {
			{ "A", "How is little {B.Son} doing at the temple school?" },
			{ "B", "Priest {Priest} says he can write his name now. And count on the abacus!" },
			{ "A", "Ho! A scholar in the family. He'll be keeping the headman's books one day." },
			{ "B", "If he stops drawing frogs on his practice paper, maybe." },
		},
	},
	{
		Lines = {
			{ "A", "Haven't seen your daughter in a while, {B}." },
			{ "B", "{B.Daughter} went to serve at a merchant house in the castle town." },
			{ "A", "That's a fine position. She'll learn manners and bring home silver." },
			{ "B", "I just hope they feed her well. She was always a small eater." },
		},
	},
	{
		Lines = {
			{ "A", "{B}, where's your brother been? His stall has been closed for days." },
			{ "B", "{B.Brother}? He ran off on a pilgrimage to Ise without telling anyone!" },
			{ "A", "Without a travel pass?" },
			{ "B", "With a borrowed one. He says the gods will forgive him." },
			{ "A", "The gods, maybe. Your father, never." },
		},
	},
	{
		Lines = {
			{ "A", "Congratulations, {B}! I heard {B.Wife} gave birth." },
			{ "B", "A healthy boy! Loud as a temple bell, too." },
			{ "A", "Have you named him yet?" },
			{ "B", "Priest {Priest} will help us choose on the seventh night." },
		},
	},
	{
		Lines = {
			{ "A", "How's {B.Wife} these days?" },
			{ "B", "Angry. I lost three hundred mon at dice behind the inn." },
			{ "A", "Three hundred?! You fool, that's a month of tofu." },
			{ "B", "I know, I know. I'm sleeping next to the woodpile tonight." },
		},
	},
	{
		Lines = {
			{ "A", "Your grandmother still telling those ghost stories, {B}?" },
			{ "B", "Every night. The children won't go to the privy alone anymore." },
			{ "A", "Which one is it now?" },
			{ "B", "The woman by the well who counts plates. One... two... three..." },
			{ "A", "Stop it! I have to walk home past the well!" },
		},
	},

	-- Work
	{
		Lines = {
			{ "A", "How's the work at {B.Workplace}, {B}?" },
			{ "B", "Endless. A {B.Job} never rests, not even on festival days." },
			{ "A", "At least you're never short of rice." },
			{ "B", "Short of sleep, though. Always short of sleep." },
		},
	},
	{
		Lines = {
			{ "A", "Busy day at {A.Workplace}?" },
			{ "B", "You tell me, you're the {A.Job}." },
			{ "A", "Ha! Busy enough that I'm hiding out here talking to you." },
			{ "B", "Your secret is safe with me." },
		},
	},
	{
		Lines = {
			{ "A", "{B}, could you lend me a hand at {A.Workplace} tomorrow?" },
			{ "B", "Tomorrow? I promised {Someone} I'd help him fix his roof." },
			{ "A", "Then the day after. I'll pay you in sake." },
			{ "B", "For sake, I'd fix two roofs." },
		},
	},
	{
		Lines = {
			{ "A", "I'm thinking of giving up being a {A.Job}." },
			{ "B", "And do what? Your father was a {A.Job}, and his father before him." },
			{ "A", "I know. Still, a man can dream." },
			{ "B", "Dream at night. In the morning, go back to {A.Workplace}." },
		},
	},
	{
		Lines = {
			{ "A", "Did {Someone} ever pay you back for those sandals?" },
			{ "B", "Not a single mon. He says he'll pay after the harvest." },
			{ "A", "He said that last harvest too." },
			{ "B", "And the one before. I'm starting to see a pattern." },
		},
	},

	-- Tax, headman and magistrate
	{
		Lines = {
			{ "A", "Have you heard? Magistrate {Magistrate} is raising the rice tax again." },
			{ "B", "Again? Half of what we grow already goes to the lord's storehouse." },
			{ "A", "Headman {Headman} is going to plead with him." },
			{ "B", "Pleading never filled a bowl. But it's better than a revolt." },
			{ "A", "Hush! Don't say that word so loud." },
		},
	},
	{
		When = { Time = { "Morning", "Day", "Evening" }, Season = { "Spring", "Summer", "Autumn" } },
		Lines = {
			{ "A", "Headman {Headman} called a meeting tonight." },
			{ "B", "What for this time?" },
			{ "A", "The irrigation ditch. Every household has to send one man to dig." },
			{ "B", "Then I'll send my brother. He owes me." },
		},
	},
	{
		When = { Season = { "Autumn", "Winter" } },
		Lines = {
			{ "A", "I had to go to {Lender} again. Pawned my winter coat." },
			{ "B", "In this cold? You'll freeze, {A}." },
			{ "A", "Better cold than owing the headman for the tax." },
			{ "B", "Come by my house. {B.Wife} has an old padded jacket." },
		},
	},
	{
		Lines = {
			{ "A", "Rice price went up again at the market." },
			{ "B", "And the price of lamp oil. And salt. Everything but my wages." },
			{ "A", "We'll be eating millet till New Year." },
			{ "B", "Millet's not so bad with a little miso." },
		},
	},

	-- Seasons and weather
	{
		When = { Weather = { "Clear" }, Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Looks like rain, {B}." },
			{ "B", "Good. The paddies need it. Last month was dry as a monk's joke." },
			{ "A", "Ha! Don't let Priest {Priest} hear you say that." },
			{ "B", "He's the one who told it to me." },
		},
	},
	{
		When = { Season = { "Summer", "Autumn" }, Weather = { "Clear", "Rain" } },
		Lines = {
			{ "A", "The old men say a big storm is coming from the south." },
			{ "B", "Then we'd better tie down the roofs and bring in the rice." },
			{ "A", "I'll pray at the shrine tonight." },
			{ "B", "Pray, and also tie down the roof. The kami help those who work." },
		},
	},
	{
		When = { Season = { "Summer", "Autumn" } },
		Lines = {
			{ "A", "Is the harvest looking good this year, {B}?" },
			{ "B", "Better than last year. The ears are heavy and golden." },
			{ "A", "Then the festival will be a big one!" },
			{ "B", "If the magistrate leaves us anything to celebrate with." },
		},
	},
	{
		When = { Season = { "Autumn" }, Time = { "Morning" } },
		Lines = {
			{ "A", "Cold morning. I could see my breath." },
			{ "B", "Winter's coming early. Time to stack the firewood." },
			{ "A", "And to sit by the hearth with hot sake." },
			{ "B", "Now that's a season I can look forward to." },
		},
	},

	-- Festivals and leisure
	{
		When = { Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Are you carrying the mikoshi at the summer festival, {B}?" },
			{ "B", "Of course! My shoulders are still bruised from last year." },
			{ "A", "Ha! That's how you know you did it right." },
			{ "B", "Wasshoi! Wasshoi! I can hear it already." },
		},
	},
	{
		When = { Season = { "Summer" } },
		Lines = {
			{ "A", "Will you come to the Bon dance this year?" },
			{ "B", "I'll come. I have to welcome my grandfather's spirit home." },
			{ "A", "He always loved the dancing." },
			{ "B", "He loved the sake more. I'll leave him a cup at the altar." },
		},
	},
	{
		When = { Season = { "Autumn", "Winter" } },
		Lines = {
			{ "A", "We're pounding mochi at {Someone}'s house for New Year. Join us!" },
			{ "B", "Gladly! Just don't let me swing the mallet this time." },
			{ "A", "Why not?" },
			{ "B", "Last year I nearly smashed {Someone}'s hand." },
		},
	},
	{
		Lines = {
			{ "A", "A troupe of kabuki actors is passing through next week!" },
			{ "B", "Kabuki? Here in {Village}? I've only ever seen the prints." },
			{ "A", "They'll play on the riverbank. Bring a mat and some rice balls." },
			{ "B", "And a handkerchief. My wife cries at every play." },
		},
	},
	{
		When = { Time = { "Morning", "Day" } },
		Lines = {
			{ "A", "There's a sumo match at the shrine this afternoon." },
			{ "B", "Is {Someone} wrestling? He eats enough for three men." },
			{ "A", "He is! Against a porter from the highway." },
			{ "B", "My coin's on {Someone}. Nobody pushes a mountain." },
		},
	},

	-- Gossip
	{
		Lines = {
			{ "A", "Did you hear what they were saying at the bathhouse?" },
			{ "B", "I was there! {Woman} has been seen walking with a samurai's servant." },
			{ "A", "No! And her father thinks she's at the weaving house." },
			{ "B", "Everyone knows. Except her father." },
		},
	},
	{
		When = { Time = { "Morning" }, Season = { "Autumn" } },
		Lines = {
			{ "A", "{Okami} at the teahouse has a new sweet. Chestnut dango." },
			{ "B", "Chestnut? I'll have to taste it myself." },
			{ "A", "Go before noon. By afternoon the porters have eaten them all." },
			{ "B", "Then I'll go right now. Excuse me, {A}!" },
		},
	},
	{
		Lines = {
			{ "A", "They say {Someone} found a gold coin in the river." },
			{ "B", "A gold ryō? Nonsense. Probably a shiny pebble." },
			{ "A", "He's been buying sake for everyone at the inn." },
			{ "B", "...Which part of the river, did he say?" },
		},
	},
	{
		Lines = {
			{ "A", "The fishermen caught a swordfish this big near the coast!" },
			{ "B", "Liar. Swordfish don't come that close." },
			{ "A", "I saw it with my own eyes. They cooked it at the teahouse." },
			{ "B", "Then why didn't you bring me a piece?" },
		},
	},

	-- Danger and the roads
	{
		Lines = {
			{ "A", "Be careful on the mountain road, {B}. Bandits were seen near the pass." },
			{ "B", "Again? The guards should do something." },
			{ "A", "The guards only patrol the village. Out there, you're on your own." },
			{ "B", "Then I'll wait for a merchant caravan and walk with them." },
		},
	},
	{
		Lines = {
			{ "A", "There's a ronin sleeping by the old shrine." },
			{ "B", "A masterless samurai? What does he want here?" },
			{ "A", "Rice, work, a reason to live. Same as all of us." },
			{ "B", "Same as us, except with two swords. Keep the children away." },
		},
	},
	{
		Lines = {
			{ "A", "Have you heard of the swordsman cutting down bandits in the hills?" },
			{ "B", "I have! They say he took on ten men alone." },
			{ "A", "Some call him a hero. Others say he's a demon." },
			{ "B", "In my experience, it's usually both." },
		},
	},
	{
		Lines = {
			{ "A", "The lord's procession is coming down the highway in three days." },
			{ "B", "Then everybody on their knees, foreheads in the dirt." },
			{ "A", "Last time {Someone} looked up and a retainer nearly drew his sword." },
			{ "B", "Eyes on the ground. A curious man is a short-lived man." },
		},
	},
	{
		Lines = {
			{ "A", "Did you lock up last night? There was another fire in the next village." },
			{ "B", "Another one? That's the third this season." },
			{ "A", "They say it started in a lantern shop." },
			{ "B", "Fires and quarrels... the flowers of every town, as they say." },
		},
	},

	-- Spirits and superstition
	{
		When = { Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Don't swim near the bend in the river, {B}." },
			{ "B", "Why not? The water's calm there." },
			{ "A", "{Someone}'s boy swears he saw a kappa pull a cucumber off the bank." },
			{ "B", "Then I'll bring a cucumber of my own. Kappa love them." },
		},
	},
	{
		When = { Season = { "Spring", "Summer", "Autumn" } },
		Lines = {
			{ "A", "I saw lights moving in the rice fields last night." },
			{ "B", "Fox fire. The foxes of the Inari shrine are holding a wedding." },
			{ "A", "A fox wedding? Isn't that when it rains while the sun shines?" },
			{ "B", "Exactly. Leave some fried tofu at the shrine, just to be safe." },
		},
	},
	{
		Lines = {
			{ "A", "A tanuki stole my rice balls right out of my basket!" },
			{ "B", "A tanuki? Are you sure it wasn't {Someone}?" },
			{ "A", "...Now that you mention it, it did have a big belly." },
			{ "B", "Ha! Then you know where to look for your lunch." },
		},
	},
	{
		Lines = {
			{ "A", "A wandering monk came by today. Straw basket over his whole head." },
			{ "B", "A komusō. They play the bamboo flute and never show their face." },
			{ "A", "Some say they're spies for the shogunate." },
			{ "B", "Some say everything. Did you give him rice?" },
			{ "A", "Of course. Spy or saint, a full bowl never hurts." },
		},
	},

	-- Weather and seasons
	{
		When = { Weather = { "Snow" } },
		Lines = {
			{ "A", "Have you ever seen this much snow, {B}?" },
			{ "B", "Not since I was a boy. {B.Father} says the old shrine roof might cave in." },
			{ "A", "Priest {Priest} was up there with a broom this morning." },
			{ "B", "At his age? Someone should help the old man before he flies off." },
		},
	},
	{
		When = { Weather = { "Snow" } },
		Lines = {
			{ "A", "My hands are frozen stiff." },
			{ "B", "Come to my house. {B.Wife} has the hearth going and a pot of hot miso." },
			{ "A", "You're a good man, {B}." },
			{ "B", "Just bring your own bowl. Mine are all cracked." },
		},
	},
	{
		When = { Weather = { "Rain" } },
		Lines = {
			{ "A", "This rain won't stop, will it?" },
			{ "B", "The river is already high. The ferryman stopped crossing." },
			{ "A", "And I left my straw raincoat at {A.Workplace}." },
			{ "B", "Then you'll be a drowned rat before you get home." },
		},
	},
	{
		When = { Weather = { "Rain" } },
		Lines = {
			{ "A", "Lucky I brought my umbrella today." },
			{ "B", "Is that one of those oiled paper ones? Fancy." },
			{ "A", "Bought it from the umbrella maker. Cost me half a week of work." },
			{ "B", "Then hold it over me too, rich man." },
		},
	},
	{
		When = { Season = { "Summer" }, Weather = { "Clear" } },
		Lines = {
			{ "A", "This heat is killing me, {B}." },
			{ "B", "Go jump in the river. That's what the children are doing." },
			{ "A", "With the kappa? No thank you." },
			{ "B", "Then fan yourself and suffer like the rest of us." },
		},
	},
	{
		When = { Season = { "Spring" }, Weather = { "Clear" } },
		Lines = {
			{ "A", "The cherry trees by the shrine are in full bloom." },
			{ "B", "Let's go blossom viewing tomorrow! I'll bring the sake." },
			{ "A", "And I'll bring rice balls. {A.Wife} makes the best ones." },
			{ "B", "Then it's settled. Before the rain blows the petals away." },
		},
	},
	{
		When = { Season = { "Autumn" }, Weather = { "Clear" }, Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Look at the moon tonight. Full and bright." },
			{ "B", "A moon viewing moon. My mother used to set out dumplings for it." },
			{ "A", "They say a rabbit lives up there, pounding rice." },
			{ "B", "Lucky rabbit. Nobody taxes his rice." },
		},
	},

	-- Short exchanges
	{
		When = { Time = { "Morning" } },
		Lines = {
			{ "A", "Morning, {B}. Off to {B.Workplace}?" },
			{ "B", "Where else? See you at the bathhouse tonight, {A}." },
		},
	},
	{
		Lines = {
			{ "A", "{B}! You still owe me a cup of sake." },
			{ "B", "And you still owe me a pair of sandals. We're even." },
		},
	},
	{
		Lines = {
			{ "A", "Tired, {B}?" },
			{ "B", "Up before the roosters. {B.Son} kept crying all night." },
			{ "A", "Children... a blessing and a curse." },
		},
	},
	{
		Lines = {
			{ "A", "Give my regards to your father, {B}." },
			{ "B", "I will. And mine to {A.Mother}." },
		},
	},
	-- A villager and a guard
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Good day, officer. Quiet morning?" },
			{ "B", "So far, {A}. Let's keep it that way." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Officer, any word on those bandits by the pass?" },
			{ "B", "They haven't come down yet. Keep your doors barred at night anyway." },
			{ "A", "My wife hasn't slept properly in days." },
			{ "B", "Tell her the watch is awake so she doesn't have to be." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "{B}, my neighbour's chickens keep wandering into my garden." },
			{ "B", "And you want the watch to arrest chickens?" },
			{ "A", "...When you put it like that." },
			{ "B", "Talk to him, {A}. Or build a fence." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Long shift, {B}?" },
			{ "B", "Since dawn. My feet have forgotten what sitting feels like." },
			{ "A", "Come by {A.Workplace} later. I'll find you something to drink." },
			{ "B", "Careful, {A}. That sounds like bribing an officer." },
			{ "A", "Ha! Only with tea." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		When = { Weather = { "Rain", "Snow" } },
		Lines = {
			{ "A", "Standing out in this weather, officer? You'll catch your death." },
			{ "B", "The magistrate doesn't pay me to stay dry, {A}." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Is it true Magistrate {Magistrate} wants more men on the watch?" },
			{ "B", "He wants more men. He doesn't want to pay them. You see the problem." },
		},
	},

	-- Two guards
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Anything?" },
			{ "B", "A drunk asleep by the well. Nothing else." },
			{ "A", "Good. Let's keep it boring." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "{B}, you heard about the bandits at the pass?" },
			{ "B", "Everyone has. If they come down here, we're four men and a rusty spear." },
			{ "A", "Then let's hope they're lazy bandits." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "My shift ends at the hour of the rooster. Yours?" },
			{ "B", "Not until the bell. Then sake, then sleep." },
			{ "A", "In that order?" },
			{ "B", "Always in that order." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "Too quiet tonight." },
			{ "B", "Don't say that. It's always when you say that." },
		},
	},

	-- Gossip about a player close by
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "{B}, see that one? Don't look now." },
			{ "B", "Who? Oh... what about him?" },
			{ "A", "Trouble, that's what. Keep your distance from {P}." },
			{ "B", "I will. Thanks for the warning." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "There goes {P} again. I don't like the look of it." },
			{ "B", "What did he do?" },
			{ "A", "Nothing good. Ask anyone at the market." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "Psst. {P}'s around. Watch your purse." },
			{ "B", "Gods. I'll keep my hand on it." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "{B}, you see {P} there? Good sort, that one." },
			{ "B", "Oh? Didn't think much of strangers, myself." },
			{ "A", "Neither did I. But he's alright. Helped me out." },
			{ "B", "Huh. I'll keep that in mind." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "If you ever need a hand, ask {P}. Decent person." },
			{ "B", "That's high praise, coming from you, {A}." },
		},
	},
	{
		Gossip = "Bad",
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Officer, a word. Keep an eye on {P} over there." },
			{ "B", "Why? Did something happen?" },
			{ "A", "Let's say I don't trust him." },
			{ "B", "Noted. I'll be watching." },
		},
	},
	{
		Gossip = "Good",
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Officer, that {P} over there is alright. Don't go hard on him." },
			{ "B", "If he's as good as you say, he's got nothing to fear." },
		},
	},
}

return Conversations
