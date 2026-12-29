-- What two villagers talk about when they meet in the street. A starts, B answers, and each entry of
-- Lines is { Speaker, Text }.
--
-- Names in braces are filled in when the conversation starts:
--   {A}, {B}                      the two villagers
--   {A.Job}, {B.Job}              their trade ("carpenter")
--   {A.Workplace}, {B.Workplace}  where they work ("the temple roof")
--   {A.Father}, {B.Mother}, ...   their family: Father, Mother, Spouse, Son, Daughter, Brother, Sister
--   {A.SpouseWord}                "wife" or "husband"
--   {A.He}, {A.Him}, {A.His}, {A.HeCap}, {A.HisCap}, {A.Man}   pronouns, also {A.Spouse.He}, ...
--   {Headman}, {Priest}, {Doctor}, {Magistrate}, {Lender}, {Okami}   people the whole village knows
--   {Someone}, {Woman}            a neighbour neither of them is related to
--   {Village}                     the village they live in
--
-- Life in Mibu, the town under Lord Oda's castle: the rice tax paid through the headman, the seasons of planting
-- and harvest, festivals, the bathhouse, pilgrimages to Ise, arranged marriages, the temple school,
-- and the rumours of bandits, ronin, foxes and kappa that keep the roads empty at night.
-- A conversation that only makes sense in some weather, season or time of day has
-- When = { Weather = {...}, Season = {...}, Time = {...} }, with the same values as NpcSpeechService
-- lines; it is only picked when the moment fits.
--
-- Roles = { A's role, B's role } says who it is for; without it, two villagers. A guard is "Guard".
-- Gossip = "Good" or "Bad" marks talk about a player close by that A likes or dislikes; {P} is that
-- player's name, or "that stranger" when A never learned it.
-- News marks A telling B of something that happened in the village (NpcNewsService): "Murder", "Assault",
-- "Kick", "Duel", "Arrest", "Bounty", "Favor", "Gift", "Brawl", "Robbery", "RobberKilled", "RobberCaught" or
-- "Rescue". Whoever the speakers are, unless it has Roles.
-- Own is for when it happened to A itself, Seen for when A saw it (true) or only heard of it (false).
-- Lines can use the same values as the live rumors of Rumors: {Culprit}, {Victim}, {Winner}...
export type Line = { string }
export type Conversation = {
	When: { Weather: { string }?, Season: { string }?, Time: { string }? }?,
	Roles: { string }?,
	Gossip: string?,
	News: string?,
	Own: boolean?,
	Seen: boolean?,
	Lines: { Line },
}

local Conversations: { Conversation } = {
	-- Strange times: Lord Oda, the missing, the corrupted, the hyakki yagyo and the town's famous people
	{
		Lines = {
			{ "A", "Did you see the castle last night, {B}? Lamps in every window." },
			{ "B", "I saw. And nobody at any of them." },
			{ "A", "Maybe Lord Oda doesn't sleep." },
			{ "B", "Maybe. He doesn't do anything else we can see, either." },
		},
	},
	{
		Lines = {
			{ "A", "They say Lord Oda is tired again." },
			{ "B", "He was tired in spring. He was tired last year." },
			{ "A", "My grandfather was that tired once." },
			{ "B", "And?" },
			{ "A", "We buried him." },
		},
	},
	{
		Lines = {
			{ "A", "We should be thankful, {B}. He could have built his castle anywhere." },
			{ "B", "I am thankful. I'd like to be thankful to his face, that's all." },
			{ "A", "Not since 1592..." },
			{ "B", "I had just bought this hat. Look at it now." },
		},
	},
	{
		Lines = {
			{ "A", "{Someone} hasn't come back from the mountain." },
			{ "B", "How long?" },
			{ "A", "Four days. He said he'd be home for supper." },
			{ "B", "Tell the Doshin. And don't go up alone to look for him, {A}." },
		},
	},
	{
		When = { Season = { "Autumn" } },
		Lines = {
			{ "A", "Is your mask ready for the hyakki yagyo?" },
			{ "B", "New horns and all. Yours?" },
			{ "A", "One tusk fell off. I'm a very sad oni." },
			{ "B", "Better a sad oni than somebody's supper." },
		},
	},
	{
		When = { Season = { "Autumn" } },
		Lines = {
			{ "A", "Every autumn I count the days until that night." },
			{ "B", "Fill the water jars, nail the shutters, blow out the lamp." },
			{ "A", "And if someone knocks?" },
			{ "B", "Nobody we want to meet knocks on that night, {A}." },
		},
	},
	{
		When = { Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Did you hear that? By the ditch." },
			{ "B", "It's a cat." },
			{ "A", "A cat that hums?" },
			{ "B", "...Walk faster, {A}." },
		},
	},
	{
		Lines = {
			{ "A", "My neighbour's cousin turned. In the middle of breakfast." },
			{ "B", "Kami... and his family?" },
			{ "A", "They got out. He was holding the door shut. From the inside." },
			{ "B", "Then he was still himself. At the end." },
		},
	},
	{
		Lines = {
			{ "A", "They were always demons, the corrupted. That's what I tell myself." },
			{ "B", "You ate at his wedding, {A}." },
			{ "A", "I know. That's why I tell myself." },
		},
	},
	{
		Lines = {
			{ "A", "Has Masamune been to the Naginata lately?" },
			{ "B", "Not in an age. They still keep his stool." },
			{ "A", "And Katakura?" },
			{ "B", "He sits beside it. Orders two cups. Drinks one." },
		},
	},
	{
		Lines = {
			{ "A", "I got a new coat from Yukimura. Feel that sleeve!" },
			{ "B", "Hm. It's better than my house." },
			{ "A", "It's better than everyone's house." },
			{ "B", "I'm going there tomorrow. Don't tell my {B.SpouseWord}." },
		},
	},
	{
		Lines = {
			{ "A", "I sold my old hairpin to Warashibe." },
			{ "B", "Did you manage not to look at the moustache?" },
			{ "A", "I looked. It looked back." },
			{ "B", "It always does." },
		},
	},
	{
		Lines = {
			{ "A", "Kaigan had mackerel this morning. Eyes as clear as glass." },
			{ "B", "And you didn't bring me one?" },
			{ "A", "I told you about it. That's half a gift." },
		},
	},
	{
		Lines = {
			{ "A", "You're walking better, {B}." },
			{ "B", "Takehime's medicine. Three days of it." },
			{ "A", "Does it taste as bad as they say?" },
			{ "B", "Worse. I'd rather have the leg back. No, I wouldn't." },
		},
	},
	{
		Lines = {
			{ "A", "Do you still have that painting Hokusai gave you?" },
			{ "B", "Over the stove. Sometimes I'd swear the boat has moved." },
			{ "A", "He was an odd one. I miss him." },
			{ "B", "He could at least have said goodbye." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Is it true there are more of them every year?" },
			{ "B", "It's true there are more of us, too." },
			{ "A", "That isn't what I asked." },
			{ "B", "I know. Lock your door at dusk, {A}." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Two names added to the list this week." },
			{ "B", "And how many crossed off?" },
			{ "A", "None. We never cross any off." },
			{ "B", "I'll take the east road tonight. Get some sleep, {A}." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "I've been told to say Lord Oda is tired today." },
			{ "B", "I had 'unwell'. When did it change?" },
			{ "A", "This morning." },
			{ "B", "Then he's improving." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Okita gave a child a ride on their shoulders. On patrol." },
			{ "B", "And the captain?" },
			{ "A", "Pretended to look at a wall." },
			{ "B", "It was a good wall." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Why do you look everyone in the eyes, {B}?" },
			{ "B", "To see who is about to turn." },
			{ "A", "And how can you tell?" },
			{ "B", "Dark eyes. Shaking. Two voices at once. ...You look fine, {A}." },
			{ "A", "I felt fine too, until now." },
		},
	},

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
			{ "B", "She's better, thank the kami. Doctor {Doctor} brewed her some bitter medicine." },
			{ "A", "Good medicine is bitter to the mouth, as they say." },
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
			{ "B", "{B.Daughter} went to serve at a merchant house in Kyoto." },
			{ "A", "That's a fine position. She'll learn manners and send home a few Tetsu." },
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
			{ "A", "Congratulations, {B}! I heard there's a new baby in your house." },
			{ "B", "A healthy boy! Loud as a temple bell, too." },
			{ "A", "Have you named him yet?" },
			{ "B", "Priest {Priest} will help us choose on the seventh night." },
		},
	},
	{
		Lines = {
			{ "A", "How's {B.Spouse} these days?" },
			{ "B", "Angry. I lost three hundred Tetsu at dice behind the inn." },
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
	{
		Lines = {
			{ "A", "My father has found a match for me, {B}." },
			{ "B", "Ho! Who is it?" },
			{ "A", "A farmer's child from upriver. We meet at the shrine next month." },
			{ "B", "Wear your good kimono, and let your mother do the talking." },
			{ "A", "That's what I'm afraid of." },
		},
	},
	{
		Lines = {
			{ "A", "They say {Woman} is to marry the headman's nephew." },
			{ "B", "Does she know him?" },
			{ "A", "She's seen him twice. The go-between swears the match is blessed." },
			{ "B", "The go-between swears whatever earns a fee. Still, it's a good house." },
		},
	},
	{
		Lines = {
			{ "A", "{Someone} sent his daughter into service at {Lender}'s house." },
			{ "B", "To work off the debt? Poor girl. For how long?" },
			{ "A", "Three years on the contract. Longer if the interest grows." },
			{ "B", "It always grows. Interest is the one crop that never fails." },
		},
	},
	{
		Lines = {
			{ "A", "I saw {Someone}'s girl at {Lender}'s gate, scrubbing the step." },
			{ "B", "In service there since spring. Her father couldn't pay the loan." },
			{ "A", "She used to sing at the planting. She didn't even look up." },
			{ "B", "Give her a nod when you pass. That's all any of us can give." },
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
			{ "B", "Then I never saw you." },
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
			{ "B", "And do what? Your family has lived by that trade for three generations." },
			{ "A", "I know. Still, a {A.Man} may wish." },
			{ "B", "Wish at night. In the morning, go back to {A.Workplace}." },
		},
	},
	{
		Lines = {
			{ "A", "Did {Someone} ever pay you back for those sandals?" },
			{ "B", "Not a single Tetsu. He says he'll pay after the harvest." },
			{ "A", "He said that last harvest too." },
			{ "B", "The harvest comes every year. His payment never does." },
		},
	},
	{
		When = { Time = { "Morning" } },
		Lines = {
			{ "A", "You're up early, even for a {B.Job}." },
			{ "B", "The temple bell rang and I couldn't sleep again. Might as well work." },
			{ "A", "Up with the bell, down with the sun." },
			{ "B", "That's every life in {Village}, {A}. Mine's no different." },
		},
	},
	{
		When = { Time = { "Morning" } },
		Lines = {
			{ "A", "Off to {A.Workplace} already? You haven't even eaten." },
			{ "B", "I ate. Cold rice and a pickled plum, standing up." },
			{ "A", "A pickled plum in the morning keeps sickness away, my mother says." },
			{ "B", "Then I'll live forever. I've eaten nothing else for a week." },
		},
	},
	{
		Lines = {
			{ "A", "Bad luck again at {A.Workplace}. A whole week of work, ruined." },
			{ "B", "Fall seven times, rise eight. Start again tomorrow." },
			{ "A", "Easy to say when it's not your week." },
			{ "B", "It was my week last month. You told me the very same thing." },
		},
	},
	{
		Lines = {
			{ "A", "Did you see? {Someone} fell off the roof he was mending." },
			{ "B", "{Someone}? He's been climbing roofs for thirty years." },
			{ "A", "Even monkeys fall from trees." },
			{ "B", "Was he hurt?" },
			{ "A", "Only his pride. He landed in the dung heap." },
		},
	},
	{
		Lines = {
			{ "A", "{Someone} bought his son a fine brush and inkstone for the temple school." },
			{ "B", "That boy? He can't sit still long enough to grind the ink." },
			{ "A", "Gold coins to a cat, if you ask me." },
			{ "B", "Maybe the brush will tame him. Stranger things have happened." },
		},
	},

	-- Temple school
	{
		Lines = {
			{ "A", "Priest {Priest} caught the boys sleeping through their reading again." },
			{ "B", "Mine among them, I suppose." },
			{ "A", "He made them kneel on the veranda and copy the same character fifty times." },
			{ "B", "Good. My father used a stick. Fifty characters is kindness." },
		},
	},
	{
		Lines = {
			{ "A", "Should I send my daughter to the temple school too?" },
			{ "B", "A girl? What for? She'll marry and keep a house." },
			{ "A", "A wife who can read the accounts won't be cheated at {Lender}'s." },
			{ "B", "...Hm. Put that way, send her twice a week." },
		},
	},

	-- Tax, headman and magistrate
	{
		Lines = {
			{ "A", "Have you heard? Magistrate {Magistrate} is raising the rice tax again." },
			{ "B", "Again? Five parts to the lord and five to us, they say. It feels like six." },
			{ "A", "Headman {Headman} is going to plead with him." },
			{ "B", "Pleading never filled a bowl. But it's better than an uprising." },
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
			{ "A", "Better cold than short on the tax." },
			{ "B", "Come by my house. {B.Spouse} has an old padded jacket." },
		},
	},
	{
		Lines = {
			{ "A", "Rice went up again at the market." },
			{ "B", "And lamp oil. And salt. Everything but my wages." },
			{ "A", "We'll be eating millet till New Year." },
			{ "B", "Millet's not so bad with a little miso." },
		},
	},
	{
		Lines = {
			{ "A", "Salt went up again. The peddler says the coast road is closed." },
			{ "B", "Closed for what?" },
			{ "A", "A landslide, or a new toll. Depends which peddler you ask." },
			{ "B", "Either way, the pickles will be thin this winter." },
		},
	},
	{
		Lines = {
			{ "A", "{Someone} is short on his tax again. Two bales, they say." },
			{ "B", "Two bales? Then it falls on his five-family group. That's us, {A}." },
			{ "A", "I know. My own storehouse isn't exactly overflowing." },
			{ "B", "We share the blame, so we share the rice. That's the law of the group." },
			{ "A", "Then we visit him tonight. Before the headman does." },
		},
	},
	{
		Lines = {
			{ "A", "The headman read the new rules to our five-family group." },
			{ "B", "What now? No silk, no sake at weddings, bow lower?" },
			{ "A", "No gambling, no feuds, and report any stranger who stays two nights." },
			{ "B", "And if one of us breaks them, all five houses pay. As always." },
		},
	},
	{
		Lines = {
			{ "A", "Headman {Headman} looks ten years older since spring." },
			{ "B", "He's caught between us and the magistrate. Like grain between millstones." },
			{ "A", "If the village falls short, it's his head the magistrate asks for." },
			{ "B", "And if he squeezes us too hard, it's his gate we march on. Poor man." },
		},
	},
	{
		Lines = {
			{ "A", "I saw the headman's lamp lit past midnight again." },
			{ "B", "Writing petitions to Magistrate {Magistrate}. The third this year." },
			{ "A", "Asking for what?" },
			{ "B", "Mercy on the tax, for the paddies the flood took. The answer never comes quickly." },
		},
	},
	{
		Lines = {
			{ "A", "{Someone} told the inspector to his face that his guess was too high." },
			{ "B", "Brave. Foolish, but brave." },
			{ "A", "The post that sticks out gets hammered down. They fined him a bale." },
			{ "B", "And next year he'll keep his mouth shut, like the rest of us." },
		},
	},
	{
		Lines = {
			{ "A", "The peddler says Kyoto has more people than every village in this province." },
			{ "B", "Where do they grow their rice?" },
			{ "A", "They don't. They eat ours. That's what the tax is for." },
			{ "B", "Then next time I eat millet, I'll think of some fat Kyoto merchant." },
		},
	},

	-- Spring
	{
		When = { Season = { "Spring" } },
		Lines = {
			{ "A", "The seedlings are green. We plant the paddies in five days, {B}." },
			{ "B", "My whole family will be in the mud from dawn to dusk." },
			{ "A", "{Woman} and the other girls will sing the planting songs again." },
			{ "B", "Good. The singing is the only thing that makes my back forget." },
		},
	},
	{
		When = { Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Planting's done. Coming to the sanaburi tonight?" },
			{ "B", "To send the rice god back up the mountain? I wouldn't miss it." },
			{ "A", "Headman {Headman} is opening a cask of sake for the whole village." },
			{ "B", "Then the rice god won't be the only one going home unsteady." },
		},
	},
	{
		When = { Season = { "Spring" } },
		Lines = {
			{ "A", "Did you hear? {Someone} opened the sluice to his field at night." },
			{ "B", "Stealing water before planting? The upper fields will dry out." },
			{ "A", "The headman says he'll settle it at the meeting. Before fists do." },
			{ "B", "Water quarrels have split villages before. I hope he's quick." },
		},
	},
	{
		When = { Season = { "Spring" }, Weather = { "Clear" } },
		Lines = {
			{ "A", "The cherry trees by the shrine are in full bloom." },
			{ "B", "Let's go blossom viewing tomorrow! I'll bring the sake." },
			{ "A", "And I'll bring rice balls. {A.Spouse} makes the best ones." },
			{ "B", "Then it's settled. Before the rain blows the petals away." },
		},
	},
	{
		When = { Season = { "Spring", "Winter" } },
		Lines = {
			{ "A", "Our Ise group is sending two men to the Grand Shrine this spring." },
			{ "B", "Who drew the lots?" },
			{ "A", "{Someone} and the cooper. The whole group paid in for their journey." },
			{ "B", "Then they'd better bring back a charm for every house that paid." },
		},
	},
	{
		Lines = {
			{ "A", "My father says I should see Ise once before I die." },
			{ "B", "Everyone says that. It's a month on foot, there and back." },
			{ "A", "They say people along the road feed pilgrims for nothing." },
			{ "B", "And the dice players at every inn rob them. Keep your coins in your sash." },
		},
	},

	-- Summer
	{
		When = { Season = { "Summer" }, Time = { "Morning", "Day" } },
		Lines = {
			{ "A", "Third weeding this month. My knees are paddy mud by now." },
			{ "B", "Pull them now or the weeds eat the rice by autumn." },
			{ "A", "I know. My father said it every summer, in those same words." },
			{ "B", "And one day you'll say it to your son. That's how it goes." },
		},
	},
	{
		When = { Season = { "Summer" } },
		Lines = {
			{ "A", "The leafhoppers are in the lower paddies, {B}. Thick as dust." },
			{ "B", "Then we drive the insects out tonight. Torches and drums to the village edge." },
			{ "A", "Priest {Priest} will chant a sutra at the boundary stone." },
			{ "B", "And we'll beat the drums loud enough to wake the dead. Bring a torch." },
		},
	},
	{
		When = { Season = { "Summer" }, Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Did the insect sending go well? I saw the torches from the hill." },
			{ "B", "We burned the straw doll at the boundary and threw the ashes in the river." },
			{ "A", "Let the bugs plague the next village, then." },
			{ "B", "Shh. The next village does the same, and sends them right back to us." },
		},
	},
	{
		When = { Season = { "Summer" } },
		Lines = {
			{ "A", "Coming to the Bon dance this year?" },
			{ "B", "I'll come. I have to welcome my grandfather's spirit home." },
			{ "A", "He always loved the dancing." },
			{ "B", "He loved the sake more. I'll leave him a cup at the altar." },
		},
	},
	{
		When = { Season = { "Summer" }, Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "The lanterns are up for Bon. My mother's spirit comes home tomorrow." },
			{ "B", "Have you made the cucumber horse for her to ride?" },
			{ "A", "A cucumber horse to come quickly, an eggplant ox to leave slowly." },
			{ "B", "So she stays a little longer. That's how it should be." },
		},
	},
	{
		When = { Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Carrying the mikoshi at the summer festival, {B}?" },
			{ "B", "Of course! My shoulders are still bruised from last year." },
			{ "A", "Ha! That's how you know you did it right." },
			{ "B", "Wasshoi! Wasshoi! I can hear it already." },
		},
	},
	{
		When = { Season = { "Summer" }, Weather = { "Clear" } },
		Lines = {
			{ "A", "This heat is killing me, {B}." },
			{ "B", "Go jump in the river. That's what the children are doing." },
			{ "A", "With the kappa? No, thank you." },
			{ "B", "Then fan yourself and suffer like the rest of us." },
		},
	},
	{
		When = { Season = { "Summer" }, Weather = { "Clear" }, Time = { "Day" } },
		Lines = {
			{ "A", "Even the cicadas sound tired today." },
			{ "B", "The well at the crossroads is getting low." },
			{ "A", "If no rain comes, the headman will have us pray for it at the shrine." },
			{ "B", "Last time it poured on the way home, and nobody had a straw coat." },
		},
	},
	{
		When = { Season = { "Summer", "Autumn" } },
		Lines = {
			{ "A", "The two hundred and tenth day is close, {B}." },
			{ "B", "Typhoon season. Every year my stomach turns before it comes." },
			{ "A", "The rice is flowering. One bad wind and half the year is gone." },
			{ "B", "Then we pray at the shrine, and tie down every roof in {Village}." },
		},
	},
	{
		When = { Season = { "Summer", "Autumn" }, Weather = { "Clear", "Rain" } },
		Lines = {
			{ "A", "The old men say a big storm is coming from the south." },
			{ "B", "Then we'd better tie down the roofs and bring in what we can." },
			{ "A", "I'll pray at the shrine tonight." },
			{ "B", "Pray, and also tie down the roof. The kami help those who work." },
		},
	},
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
		When = { Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "They still haven't found {Someone}'s boy." },
			{ "B", "Three days now. His sandals were left by the river bend." },
			{ "A", "The old women say a kappa took him. Pulled him under for his liver." },
			{ "B", "Or the current did. Either way, keep your children from the water." },
		},
	},

	-- Autumn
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
		When = { Season = { "Autumn" }, Time = { "Morning", "Day" } },
		Lines = {
			{ "A", "The whole family's in the fields cutting from dawn, {B}." },
			{ "B", "Ours too. The sheaves are drying on the racks already." },
			{ "A", "Then threshing, then hulling, then bowing to the tax inspector." },
			{ "B", "And whatever's left, we eat. If anything's left." },
		},
	},
	{
		When = { Season = { "Autumn" } },
		Lines = {
			{ "A", "The inspector from Magistrate {Magistrate}'s office comes tomorrow." },
			{ "B", "To walk the fields and guess our yield? He always guesses high." },
			{ "A", "Headman {Headman} will feed him well and pray he guesses low." },
			{ "B", "Feed him well, but not too well, or he'll think we're rich." },
		},
	},
	{
		When = { Season = { "Autumn" } },
		Lines = {
			{ "A", "We carry the nengu to the lord's storehouse in three days." },
			{ "B", "Every bale weighed, every bale poked with that bamboo pipe." },
			{ "A", "Last year they rejected two of {Someone}'s bales for being damp." },
			{ "B", "And his five families had to make it up. I'm drying mine twice." },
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
	{
		When = { Season = { "Autumn" }, Weather = { "Clear" }, Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Look at the moon tonight. Full and bright." },
			{ "B", "A moon-viewing moon. My mother used to set out dumplings and pampas grass." },
			{ "A", "They say a rabbit lives up there, pounding rice." },
			{ "B", "Lucky rabbit. Nobody taxes his rice." },
		},
	},
	{
		When = { Season = { "Autumn" }, Time = { "Morning" } },
		Lines = {
			{ "A", "{Okami} at the teahouse has a new sweet. Chestnut dango." },
			{ "B", "Chestnut? I'll have to taste it myself." },
			{ "A", "Go before noon. By afternoon the porters have eaten them all." },
			{ "B", "Then I'll go right now. Excuse me, {A}!" },
		},
	},

	-- Winter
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
		When = { Season = { "Winter" } },
		Lines = {
			{ "A", "{Lender} sent a clerk to my door again. The year's end is coming." },
			{ "B", "Every debt settled before New Year. That's the custom." },
			{ "A", "With what? My best rice went to the lord's storehouse." },
			{ "B", "Then hide in the woodshed on the last night, like half of {Village}." },
		},
	},
	{
		When = { Season = { "Winter" }, Time = { "Morning", "Day" } },
		Lines = {
			{ "A", "Going up the hill for firewood, {B}?" },
			{ "B", "Only fallen branches. The lord's foresters count the standing trees." },
			{ "A", "Cut one cedar without leave and they'll fine the whole village." },
			{ "B", "Then I'll gather twigs like a sparrow and keep out of trouble." },
		},
	},
	{
		When = { Season = { "Winter" } },
		Lines = {
			{ "A", "The coughing sickness is going round. Three houses on the east side have it." },
			{ "B", "Doctor {Doctor} hasn't slept in days." },
			{ "A", "{A.Spouse} hung a charm from the shrine over our door." },
			{ "B", "Hang the charm, and keep the children away from the east side too." },
		},
	},
	{
		When = { Season = { "Winter" } },
		Lines = {
			{ "A", "Have you swept the soot from your rafters yet? New Year's nearly here." },
			{ "B", "Tomorrow. Then the pine by the door and the straw rope over it." },
			{ "A", "And the round mochi on the shelf for the year god." },
			{ "B", "If {Lender} leaves me enough to buy the rice for it." },
		},
	},
	{
		When = { Season = { "Winter" }, Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Long nights. {A.Spouse} and I sit by the hearth weaving straw till late." },
			{ "B", "Sandals and rope to sell in spring?" },
			{ "A", "And a raincoat for {A.Son}. He's grown out of the last one." },
			{ "B", "Children grow faster than straw. That's the trouble with them." },
		},
	},

	-- Weather
	{
		When = { Weather = { "Clear" }, Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Not a cloud for days, {B}." },
			{ "B", "The paddies need rain. Last month was dry as a monk's joke." },
			{ "A", "Ha! Don't let Priest {Priest} hear you say that." },
			{ "B", "He's the one who told it to me." },
		},
	},
	{
		When = { Weather = { "Snow" } },
		Lines = {
			{ "A", "Have you ever seen this much snow, {B}?" },
			{ "B", "Not since I was small. {B.Father} says the old shrine roof might cave in." },
			{ "A", "Priest {Priest} was up there with a broom this morning." },
			{ "B", "At his age? Someone should help the old man before he blows away." },
		},
	},
	{
		When = { Weather = { "Snow" } },
		Lines = {
			{ "A", "My hands are frozen stiff." },
			{ "B", "Come to my house. {B.Spouse} has the hearth going and a pot of hot miso." },
			{ "A", "You're a good {B.Man}, {B}." },
			{ "B", "Just bring your own bowl. Mine are all cracked." },
		},
	},
	{
		When = { Weather = { "Snow" } },
		Lines = {
			{ "A", "The pass is snowed in. No peddlers until spring." },
			{ "B", "Then no salt either. I hope you laid some by." },
			{ "A", "A little. The price doubled the moment the first snow fell." },
			{ "B", "The salt seller reads the weather better than any priest." },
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
			{ "B", "Oiled paper and bamboo? That's fine work." },
			{ "A", "Bought it from the umbrella maker. Cost me half a week of work." },
			{ "B", "Then hold it over me too, rich {A.Man}." },
		},
	},
	{
		When = { Weather = { "Rain" } },
		Lines = {
			{ "A", "Third day of rain. My roof drips straight onto my sleeping mat." },
			{ "B", "The village rethatches it after the harvest. Everyone helps, you know that." },
			{ "A", "My turn comes after {Someone}'s. He asked first." },
			{ "B", "Then put a bucket under the drip and sleep at the other end." },
		},
	},

	-- Festivals and leisure
	{
		Lines = {
			{ "A", "A troupe of travelling players is passing through next week!" },
			{ "B", "Players? Here in {Village}? I've only heard of them from porters." },
			{ "A", "They'll perform on the riverbank. Bring a mat and some rice balls." },
			{ "B", "And a spare sleeve. {B.Spouse} weeps at every play." },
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
	{
		Lines = {
			{ "A", "Coming to the bathhouse tonight?" },
			{ "B", "If {Someone} isn't there. He sings in the water." },
			{ "A", "Badly?" },
			{ "B", "Like a frog in a well. But the hot water is worth it." },
		},
	},
	{
		Lines = {
			{ "A", "Coming to {Okami}'s teahouse tonight? She's opened a new cask." },
			{ "B", "From the brewery downriver? Their sake bites." },
			{ "A", "A cup to warm you, a cup to talk, a third to forget the tax." },
			{ "B", "And a fourth to forget the walk home. One cup, then." },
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
		Lines = {
			{ "A", "They say {Someone} found a gold coin in the river." },
			{ "B", "A gold coin? Nonsense. Probably a shiny pebble." },
			{ "A", "He's been buying sake for everyone at the inn." },
			{ "B", "...Which part of the river, did he say?" },
		},
	},
	{
		Lines = {
			{ "A", "The fishermen pulled a carp this long out of the river!" },
			{ "B", "Liar. No carp grows that big." },
			{ "A", "I saw it with my own eyes. {Okami} cooked it at the teahouse." },
			{ "B", "Then why didn't you bring me a piece?" },
		},
	},
	{
		Lines = {
			{ "A", "A dōshin from the magistrate's office was asking questions at the teahouse." },
			{ "B", "A dōshin? With the iron truncheon at his belt?" },
			{ "A", "And his informer, that weasel from the post town. Asking who comes and goes." },
			{ "B", "Then mind your tongue for a week. Those two hear through walls." },
		},
	},
	{
		Lines = {
			{ "A", "The dōshin's informer gave {Okami} twenty Tetsu to talk about strangers." },
			{ "B", "Did she take it?" },
			{ "A", "She took it, poured him watered sake, and told him nothing." },
			{ "B", "Ha! That woman could out-bargain the magistrate himself." },
		},
	},

	-- Danger and the roads
	{
		Lines = {
			{ "A", "Be careful on the mountain road, {B}. Bandits were seen near the pass." },
			{ "B", "Again? The Doshin should do something." },
			{ "A", "The Doshin only walks the village. Out there, you're on your own." },
			{ "B", "Then I'll wait for a pack-horse train and walk with them." },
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
			{ "A", "The ronin at the river bend have been camped there six days now." },
			{ "B", "Waiting for something. Or someone." },
			{ "A", "One of them paid for rice with the guard off his own sword." },
			{ "B", "A samurai selling his fittings... He's starving. That makes a man dangerous." },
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
			{ "A", "A samurai rode through this morning, on his way to the castle." },
			{ "B", "I saw. Everyone on the road went down on their knees." },
			{ "A", "{Someone}'s boy didn't bow fast enough. The retainer's hand went to his sword." },
			{ "B", "Kami preserve us. They can cut down a commoner for less. Did the boy live?" },
			{ "A", "His father shoved him into the ditch and bowed for both. They rode on." },
		},
	},
	{
		Lines = {
			{ "A", "Did you lock up last night? There was another fire in the next village." },
			{ "B", "Another one? That's the third this season." },
			{ "A", "They say it started in a lantern shop." },
			{ "B", "Fire and quarrels are the flowers of Kyoto, they say. Not of {Village}, I hope." },
		},
	},

	-- Night
	{
		When = { Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Bar your door tonight, {B}. Ronin are camped near the river bend." },
			{ "B", "How many?" },
			{ "A", "Three, maybe four. They came asking for rice at {Someone}'s gate." },
			{ "B", "Did he give it?" },
			{ "A", "What else could he do? They had swords and he had a hoe." },
		},
	},
	{
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "Don't take the path by the old graveyard tonight." },
			{ "B", "Why? The dead don't trouble anyone who leaves them be." },
			{ "A", "{Someone} saw a pale woman under the willow. With no feet." },
			{ "B", "He saw the bottom of a sake jar, more likely. Still... I'll go around." },
		},
	},
	{
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "Did you hear drumming from the woods last night?" },
			{ "B", "Tanuki beating their bellies. They do it on bright nights." },
			{ "A", "My grandmother says they fool travellers with leaves turned into coins." },
			{ "B", "Then take no money after dark. Look at it again by daylight." },
		},
	},
	{
		When = { Time = { "Night" }, Season = { "Spring", "Summer", "Autumn" } },
		Lines = {
			{ "A", "Lights are moving in the rice fields again." },
			{ "B", "Fox fire. The foxes of the Inari shrine are holding a wedding." },
			{ "A", "Isn't a fox wedding when it rains while the sun shines?" },
			{ "B", "That too. Leave some fried tofu at the shrine tomorrow, just to be safe." },
		},
	},
	{
		When = { Time = { "Night" }, Season = { "Spring", "Summer" } },
		Lines = {
			{ "A", "Something splashed by the river bend as I came home." },
			{ "B", "A carp. Or a kappa. Did you bow?" },
			{ "A", "Bow? I ran!" },
			{ "B", "Next time bow. A kappa bows back, and the water spills out of his head." },
		},
	},
	{
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "There go the clappers. The fire watch is making its rounds." },
			{ "B", "Good. In a village of thatch, one spark is enough." },
			{ "A", "Bank your hearth before you sleep, {B}." },
			{ "B", "Always. My grandfather lost everything to a single stray ember." },
		},
	},

	-- Spirits and superstition
	{
		Lines = {
			{ "A", "I left fried tofu at the Inari shrine this morning." },
			{ "B", "For what? For a good harvest?" },
			{ "A", "For the harvest, and so the foxes don't lead me astray again." },
			{ "B", "Ah, the night you came home through the paddies at dawn." },
			{ "A", "The fox led me in circles!" },
			{ "B", "The fox, or {Okami}'s sake?" },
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
			{ "A", "Some say they're spies for Lord Oda." },
			{ "B", "Some say everything. Did you give him rice?" },
			{ "A", "Of course. Spy or saint, a full bowl never hurts." },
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
			{ "B", "Up before the roosters. {B.Son}'s little one cried all night." },
			{ "A", "Children are treasure, they say. Treasure that screams." },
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
		When = { Time = { "Morning" } },
		Lines = {
			{ "A", "Good day, watchman. Quiet morning?" },
			{ "B", "So far, {A}. Let us keep it so." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Watchman, any word on those bandits by the pass?" },
			{ "B", "They haven't come down yet. Keep your doors barred at night anyway." },
			{ "A", "{A.Spouse} hasn't slept properly in days." },
			{ "B", "Tell {A.Spouse.Him} the Doshin is awake so {A.Spouse.He} doesn't have to be." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "{B}, my neighbour's chickens keep wandering into my garden." },
			{ "B", "And you want the Doshin to arrest chickens?" },
			{ "A", "...When you put it like that." },
			{ "B", "Talk to him, {A}. Or build a fence." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Long watch, {B}?" },
			{ "B", "Since dawn. My feet have forgotten what sitting feels like." },
			{ "A", "Come by {A.Workplace} later. I'll find you something to drink." },
			{ "B", "Careful, {A}. That sounds like bribing the Doshin." },
			{ "A", "Ha! Only with tea." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		When = { Weather = { "Rain", "Snow" } },
		Lines = {
			{ "A", "Standing out in this weather, watchman? You'll catch your death." },
			{ "B", "The magistrate doesn't pay me to stay dry, {A}." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Is it true Magistrate {Magistrate} wants more men in the Doshin?" },
			{ "B", "He wants more men. He doesn't want to pay them. You see the trouble." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Watchman, any news of {Someone}'s boy?" },
			{ "B", "We dragged the river bend with poles at dawn. Nothing." },
			{ "A", "The old women say a kappa took him." },
			{ "B", "Maybe. Or he ran off to the post town. We keep looking either way." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		When = { Time = { "Evening", "Night" } },
		Lines = {
			{ "A", "Evening, {B}. Closing the gate already?" },
			{ "B", "Magistrate's orders. Nobody in or out after the hour of the boar." },
			{ "A", "My brother's still on the road back from market." },
			{ "B", "Then he sleeps at the post town. A cold night there beats trouble here." },
		},
	},

	-- Ronin living in the village
	{
		Roles = { "Villager", "Ronin" },
		Lines = {
			{ "A", "Will you be staying long, {B}?" },
			{ "B", "Until the coin runs out." },
			{ "A", "And when is that?" },
			{ "B", "Last week." },
		},
	},
	{
		Roles = { "Villager", "Ronin" },
		Lines = {
			{ "A", "Could you stand near my stall today? Just stand there." },
			{ "B", "And do what?" },
			{ "A", "Look like that." },
			{ "B", "...I can do that." },
		},
	},
	{
		Roles = { "Ronin", "Villager" },
		Lines = {
			{ "A", "Is there work here for a man with a sword?" },
			{ "B", "Can you cut radishes?" },
			{ "A", "I once cut a banner pole in half." },
			{ "B", "So, no." },
		},
	},
	{
		Roles = { "Ronin", "Villager" },
		Lines = {
			{ "A", "Your children keep following me." },
			{ "B", "They want to see the sword." },
			{ "A", "I showed them. Now they want to see me use it." },
			{ "B", "Then don't." },
		},
	},
	{
		Roles = { "Ronin", "Ronin" },
		Lines = {
			{ "A", "I know that stance. North?" },
			{ "B", "North. You?" },
			{ "A", "The other side of the same war." },
			{ "B", "Then I owe you a scar. Or a drink." },
		},
	},
	{
		Roles = { "Ronin", "Ronin" },
		Lines = {
			{ "A", "Did the Doshin take you?" },
			{ "B", "They asked if I follow orders." },
			{ "A", "And?" },
			{ "B", "I'm here, aren't I?" },
		},
	},
	{
		Roles = { "Ronin", "Guard" },
		Lines = {
			{ "A", "Your men follow me every time I pass this post." },
			{ "B", "You carry two swords and pay no rent." },
			{ "A", "I pay for my sake." },
			{ "B", "We know. That's why it's only two men." },
		},
	},

	-- Two guards
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Anything?" },
			{ "B", "A drunk asleep by the well. Nothing else." },
			{ "A", "Good. May every day be that dull." },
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
			{ "A", "My watch ends at the hour of the rooster. Yours?" },
			{ "B", "Not until the temple bell. Then sake, then sleep." },
			{ "A", "In that order?" },
			{ "B", "Always in that order." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "Quiet tonight." },
			{ "B", "Quiet nights make me uneasy. It was quiet before the storehouse fire, too." },
			{ "A", "Then we walk past the storehouses once more." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "New orders from Magistrate {Magistrate}'s office." },
			{ "B", "Read them out. My eyes are tired." },
			{ "A", "Curfew at the hour of the boar. Nobody on the road without a lantern and a reason." },
			{ "B", "A lantern and a reason. Half the drunks in {Village} have neither." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "The curfew bell has rung. Anyone still out?" },
			{ "B", "Two porters at {Okami}'s, arguing over a debt." },
			{ "A", "Send them home. If they argue, send them home faster." },
			{ "B", "With the staff, or with words?" },
			{ "A", "Words first. The staff waits behind them." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "I walked past the river bend. The ronin camp has grown to five." },
			{ "B", "Five swords and empty bellies. The magistrate must hear of it." },
			{ "A", "He'll tell us to watch them. Watch them with what?" },
			{ "B", "With our eyes, {A}. From a long way off." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "{Someone} was drunk again last night. Tried to fight the well bucket." },
			{ "B", "Did the bucket win?" },
			{ "A", "It did. We carried him home and his wife barred the door on all of us." },
			{ "B", "Leave him be today. His head will punish him better than we could." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "A stranger came through the gate with a long sword. No papers I could see." },
			{ "B", "Samurai?" },
			{ "A", "Dressed like one. Walked like a hungry dog." },
			{ "B", "Remember his face and don't question him alone. We tell the headman by dusk." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "Your turn with the clappers. Round the storehouses and back." },
			{ "B", "Two strikes at every corner. 'Mind the fire.' I know." },
			{ "A", "And try the headman's storehouse lock twice. The tax rice is in there." },
			{ "B", "If anything happens to that rice, our heads go before the thieves'." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "The dōshin came by asking for a list of who crosses the bridge after dark." },
			{ "B", "A list? We can barely write our own names." },
			{ "A", "Then make marks. His informer will be checking them." },
			{ "B", "Everyone crosses. To the privy, to the teahouse, to their sweethearts." },
			{ "A", "Leave out the sweethearts. We'd be writing till New Year." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Did the headman pay the Doshin's rice this month?" },
			{ "B", "Half. The rest after the harvest, he says." },
			{ "A", "The bandits won't wait for the harvest." },
			{ "B", "Then let's pray they haven't heard we're only half paid." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		When = { Weather = { "Rain" } },
		Lines = {
			{ "A", "Rain on the night watch. My straw coat is soaked through." },
			{ "B", "Thieves hate the rain too. Small mercies." },
			{ "A", "And no fire spreads in it. Two mercies, then." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		When = { Time = { "Night" } },
		Lines = {
			{ "A", "Lights moving in the fields by the Inari shrine. Do we look?" },
			{ "B", "Fox fire or torches. Either way, I'm not going alone." },
			{ "A", "Then we go together, spears first." },
			{ "B", "And if it's foxes, we bow and walk back slowly." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "If a samurai cuts down a villager in the street, what do we do?" },
			{ "B", "Bow, report it, and live. We're Doshin, not his lord." },
			{ "A", "That sits badly with me." },
			{ "B", "With me too. But a spear against two swords sits even worse." },
		},
	},

	-- What worries the Doshin: the sect, the yokai, the corrupted, Lord Oda and Date Masamune
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "The forest patrol met them again. The Sect of Discernment." },
			{ "B", "What did they say this time?" },
			{ "A", "That we need to listen more." },
			{ "B", "I'd listen from very far away." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Did you see the Shinsengumi at the last hyakki yagyo?" },
			{ "B", "I saw three yokai fall before I had drawn." },
			{ "A", "As if the wolves weren't even of this time." },
			{ "B", "As long as they're on our side of it." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Do you miss it? Lord Oda, out among the people?" },
			{ "B", "Every day. But he must be ill, since... that." },
			{ "A", "Yes. Since that." },
			{ "B", "...Let's go and check the gate." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "I hear Date has been strange lately." },
			{ "B", "After so many losses, who wouldn't be?" },
			{ "A", "At least he has Katakura." },
			{ "B", "Yes. Thank the kami for Katakura." },
		},
	},
	{
		Roles = { "Guard", "Guard" },
		Lines = {
			{ "A", "Three more yokai reports this week." },
			{ "B", "It isn't even the season for them." },
			{ "A", "There's no season any more. Only more reports." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Watchman, someone in the woods told me I need to 'listen more'." },
			{ "B", "Did you go near them?" },
			{ "A", "No. They smiled too much." },
			{ "B", "Good. Keep away from that sect, {A}. They're not right." },
		},
	},
	{
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "How do I tell a corrupted, {B}?" },
			{ "B", "The eye. The right hand, the right arm. Anything strange there." },
			{ "A", "And if I see it?" },
			{ "B", "Don't wait. Call us, or find one of the Shinsengumi." },
		},
	},

	-- News of something that really happened, told by A, who knows, to B, who doesn't yet
	-- Quarrels and robberies in the street (VillageEventService)
	{
		News = "Brawl",
		Seen = true,
		Lines = {
			{ "A", "I saw {Culprit} kick {Victim}! Mid-sentence!" },
			{ "B", "Whose sentence?" },
			{ "A", "{Victim}'s. It never got finished." },
		},
	},
	{
		News = "Brawl",
		Lines = {
			{ "A", "{Culprit} and {Victim} had a fight." },
			{ "B", "With words?" },
			{ "A", "It started with words. It ended with feet." },
			{ "B", "It usually does, with those two." },
		},
	},
	{
		News = "Brawl",
		Own = true,
		Lines = {
			{ "A", "Never lend anything to {Culprit}, {B}. Not even your time." },
			{ "B", "Why are you standing like that?" },
			{ "A", "Because sitting hurts. Ask {Culprit} why." },
		},
	},
	{
		News = "Robbery",
		Seen = true,
		Lines = {
			{ "A", "{B}, I saw {Culprit} rob {Victim}. With his blade out." },
			{ "B", "And what did you do?" },
			{ "A", "I looked at my sandals. I'm not proud of it." },
			{ "B", "You're alive. {Victim} is alive. Leave it at that." },
		},
	},
	{
		News = "Robbery",
		Lines = {
			{ "A", "Keep your coins in your sock, {B}. {Victim} was robbed." },
			{ "B", "By whom?" },
			{ "A", "{Culprit}. The ronin." },
			{ "B", "He nodded at me this morning! I nodded back!" },
		},
	},
	{
		News = "Robbery",
		Own = true,
		Lines = {
			{ "A", "He took everything, {B}. {Culprit}. Everything I had on me." },
			{ "B", "Did he hurt you?" },
			{ "A", "Only my pride. And my supper." },
			{ "B", "Supper I can mend. Come." },
		},
	},
	{
		News = "RobberKilled",
		Lines = {
			{ "A", "The guards killed {Culprit}. He'd put a blade to {Victim}." },
			{ "B", "Dead? Over a purse?" },
			{ "A", "He could have run. He wanted to fight." },
			{ "B", "Hungry men make poor choices." },
		},
	},
	{
		News = "RobberKilled",
		Own = true,
		Lines = {
			{ "A", "I had to cut a man down today, {B}. {Culprit}." },
			{ "B", "The one who robbed {Victim}?" },
			{ "A", "That one. He laughed the whole time." },
		},
	},
	{
		News = "RobberCaught",
		Lines = {
			{ "A", "{Culprit} got what he deserved for robbing {Victim}." },
			{ "B", "Prison?" },
			{ "A", "A beating, and the road out of town." },
			{ "B", "The next town won't thank us." },
		},
	},
	{
		News = "RobberCaught",
		Own = true,
		Lines = {
			{ "A", "I put {Culprit} on the ground today and told him to leave." },
			{ "B", "And if he comes back?" },
			{ "A", "Then I won't tell him twice." },
		},
	},
	{
		News = "Rescue",
		Seen = true,
		Lines = {
			{ "A", "{B}! {Name} fought a robber! I saw it!" },
			{ "B", "For money?" },
			{ "A", "For {Victim}!" },
			{ "B", "Well. Now I feel bad about what I said last week." },
		},
	},
	{
		News = "Rescue",
		Lines = {
			{ "A", "{Culprit} tried to rob {Victim}, and {Name} stopped him." },
			{ "B", "Not the guards?" },
			{ "A", "The guards arrived in time to take notes." },
		},
	},
	{
		News = "Rescue",
		Own = true,
		Lines = {
			{ "A", "I'd have lost everything if not for {Name}, {B}." },
			{ "B", "Is it true about {Culprit}?" },
			{ "A", "Flat on his back. I stepped over him to say thank you." },
		},
	},
	{
		News = "Murder",
		Seen = true,
		Lines = {
			{ "A", "{B}. I saw it. {Culprit} killed {Victim}." },
			{ "B", "Killed? {Victim}? You're sure?" },
			{ "A", "I was close enough to hear {Victim} fall. I can't stop hearing it." },
			{ "B", "Come inside, {A}. And don't walk home alone." },
		},
	},
	{
		News = "Murder",
		Seen = false,
		Lines = {
			{ "A", "Have you heard about {Victim}?" },
			{ "B", "No. What about {Victim.Him}?" },
			{ "A", "Dead. {Culprit} did it, they say." },
			{ "B", "I spoke to {Victim.Him} only the other day... Kami." },
		},
	},
	{
		News = "Murder",
		Lines = {
			{ "A", "Bar your door tonight, {B}. {Victim} was killed." },
			{ "B", "By a yokai?" },
			{ "A", "By {Culprit}. A yokai I could have understood." },
		},
	},
	{
		News = "Assault",
		Seen = true,
		Lines = {
			{ "A", "I just saw {Culprit} strike {Victim}. In the open street!" },
			{ "B", "What for?" },
			{ "A", "I didn't stay to ask." },
			{ "B", "Wise. I'll cross the road when I see that one." },
		},
	},
	{
		News = "Assault",
		Seen = false,
		Lines = {
			{ "A", "They say {Culprit} beat {Victim}." },
			{ "B", "Beat {Victim}? Badly?" },
			{ "A", "It gets worse each time I hear it. So, somewhere between a slap and a funeral." },
		},
	},
	{
		News = "Assault",
		Own = true,
		Lines = {
			{ "A", "{Culprit} hit me, {B}. Me!" },
			{ "B", "Let me see. Oh, that will be purple by tomorrow." },
			{ "A", "Tell everyone. I want people to know who did it." },
		},
	},
	{
		News = "Kick",
		Seen = true,
		Lines = {
			{ "A", "{Culprit} just kicked {Victim}. I saw the whole thing." },
			{ "B", "Kicked? Like a door?" },
			{ "A", "Like a door that owed money." },
		},
	},
	{
		News = "Kick",
		Seen = false,
		Lines = {
			{ "A", "Did you hear who got kicked? {Victim}." },
			{ "B", "No! By a horse?" },
			{ "A", "By {Culprit}. The horse has better manners." },
		},
	},
	{
		News = "Kick",
		Own = true,
		Lines = {
			{ "A", "Do I walk strangely, {B}?" },
			{ "B", "A little. What happened?" },
			{ "A", "{Culprit} happened. A kick, right in front of everyone." },
			{ "B", "Tell the Doshin. And sit on something soft." },
		},
	},
	{
		News = "Duel",
		Seen = true,
		Lines = {
			{ "A", "{B}! I saw a duel! {Winner} against {Loser}!" },
			{ "B", "And I was here counting radishes. Who won?" },
			{ "A", "{Winner}. {Loser} went down hard." },
			{ "B", "I miss everything." },
		},
	},
	{
		News = "Duel",
		Seen = false,
		Lines = {
			{ "A", "They say {Winner} beat {Loser} in a duel." },
			{ "B", "Says who?" },
			{ "A", "Someone who heard it from someone who was there." },
			{ "B", "Then it must be half true. Good enough." },
		},
	},
	{
		News = "Duel",
		Own = true,
		Lines = {
			{ "A", "You may hear talk about me and a duel, {B}." },
			{ "B", "What talk?" },
			{ "A", "{Winner} beat {Loser}. Fairly. That's all there is to say." },
		},
	},
	{
		News = "Arrest",
		Seen = true,
		Lines = {
			{ "A", "I saw {Name} bring in {Culprit}!" },
			{ "B", "At last. Did it take long?" },
			{ "A", "Long enough for a crowd. Not long enough for a snack." },
		},
	},
	{
		News = "Arrest",
		Seen = false,
		Lines = {
			{ "A", "{Culprit} is locked up, I hear." },
			{ "B", "Who managed that?" },
			{ "A", "{Name}. We'll all sleep better." },
		},
	},
	{
		News = "Bounty",
		Lines = {
			{ "A", "There's a price on {Name}, {B}. {Amount} Tetsu." },
			{ "B", "{Amount}! I could fix my roof." },
			{ "A", "You'd need a head left to keep dry." },
		},
	},
	{
		News = "Bounty",
		Lines = {
			{ "A", "If you see {Name}, say nothing and walk away." },
			{ "B", "Why? What did {Name} do?" },
			{ "A", "Enough for a reward of {Amount} Tetsu." },
		},
	},
	{
		News = "Favor",
		Lines = {
			{ "A", "{Name} helped {Target}, you know. Asked for nothing much." },
			{ "B", "A swordsman running errands? What next?" },
			{ "A", "I hope next is my fence." },
		},
	},
	{
		News = "Favor",
		Own = true,
		Lines = {
			{ "A", "That {Name} did me a good turn, {B}." },
			{ "B", "The one with the sword?" },
			{ "A", "The very one. Not everyone with a sword is trouble." },
			{ "B", "I'll remember that name." },
		},
	},
	{
		News = "Gift",
		Lines = {
			{ "A", "{Name} gave {Target} some coin. Just like that." },
			{ "B", "Just like that? Where was I standing?" },
			{ "A", "In the wrong place, {B}. As usual." },
		},
	},
	{
		News = "Gift",
		Own = true,
		Lines = {
			{ "A", "{Name} gave me coin, {B}. I hadn't even asked." },
			{ "B", "And what did {Name} want for it?" },
			{ "A", "Nothing. I keep checking if the coins are real." },
		},
	},

	-- Gossip about a player close by
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "{B}, see that one? Don't look now." },
			{ "B", "Who? Oh... {P}? What of it?" },
			{ "A", "Trouble walks wherever that one walks. Keep your distance." },
			{ "B", "I will. Thanks for the warning." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "There goes {P} again. I don't like it." },
			{ "B", "What has that one done?" },
			{ "A", "Nothing good. Ask anyone at the market." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "{P} is about. Hold on to your purse." },
			{ "B", "Kami preserve us. I'll keep my hand on it." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "Keep your daughter inside tonight, {B}. Look at {P}'s sleeve." },
			{ "B", "Is that... blood?" },
			{ "A", "Fresh, too. And not a word about where it came from." },
			{ "B", "I'll bar the door early. Thank you, {A}." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "{P} is the one the dōshin was asking about. I'm sure of it." },
			{ "B", "Then don't stare. Being seen near trouble is trouble enough." },
		},
	},
	{
		Gossip = "Bad",
		Lines = {
			{ "A", "{P} drank at {Okami}'s and walked out without paying." },
			{ "B", "Without paying {Okami}? Nobody does that twice." },
			{ "A", "That one might. Did you see the sword?" },
			{ "B", "I saw. Let the Doshin deal with it. Not us." },
		},
	},
	{
		Gossip = "Bad",
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Watchman, a word. Keep an eye on {P} over there." },
			{ "B", "Why? Has something happened?" },
			{ "A", "Let's say I wouldn't turn my back." },
			{ "B", "Understood. I'll be watching." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "{B}, see {P} there? A good sort." },
			{ "B", "A stranger? I don't trust anyone from outside {Village}." },
			{ "A", "Nor did I. Then that one carried my rice bale up the hill without a word." },
			{ "B", "Hm. A strong back and a quiet mouth. I'll remember." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "If you ever need help, ask {P}. Honest as a temple bell." },
			{ "B", "That's high praise, coming from you, {A}." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "{P} helped old {Someone} haul his nets out of the river yesterday." },
			{ "B", "A sword at the hip and hands on the nets? I'd have paid to see that." },
			{ "A", "Didn't ask a single Tetsu for it, either." },
			{ "B", "Then that one has better manners than most who carry steel." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "See {P}? Chased off the ronin who were pestering {Woman} at the well." },
			{ "B", "Truly? Then the village owes a debt." },
			{ "A", "A cup at {Okami}'s, at least. Kindness should be repaid in kind." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "{P} paid {Okami} double for a bowl of rice. Said the rest was for the children." },
			{ "B", "Double? Either a fool or a good heart." },
			{ "A", "A good heart. I watched the face." },
			{ "B", "Then may the kami keep that one safe on the road." },
		},
	},
	{
		Gossip = "Good",
		Lines = {
			{ "A", "{P} carried water up the temple steps for Priest {Priest} this morning." },
			{ "B", "Without being asked?" },
			{ "A", "Without being asked. Then bowed at the gate like a proper pilgrim." },
			{ "B", "Hm. Maybe not every sword at the hip belongs to a wolf." },
		},
	},
	{
		Gossip = "Good",
		Roles = { "Villager", "Guard" },
		Lines = {
			{ "A", "Watchman, {P} over there is a decent sort. Don't go hard on them." },
			{ "B", "If they're as good as you say, there's nothing to fear from me." },
		},
	},
}

return Conversations
