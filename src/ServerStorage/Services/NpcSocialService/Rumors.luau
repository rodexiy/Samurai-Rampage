-- What a village NPC answers when the player asks for news.
--
-- Live rumors are about things that really happened in the village (a murder, a duel, a favor...),
-- one list per kind of event; AboutListener holds the same kinds for when the player listening is
-- the very one the rumor is about, and the NPC hints at it awkwardly. When nothing happened, a
-- Static rumor is told (village talk, folklore, prices), or a Fallback line if none fits.
--
-- A rumor is only used when its When fits: Season ("Spring", "Summer", "Autumn", "Winter"),
-- Weather ("Clear", "Rain", "Snow"), Time ("Morning", "Day", "Evening", "Night"), Role ("Villager",
-- "Guard") and Nature (Coward, Timid, Meek, Gossip, Stoic, Proud, Brave). More, Where and Who answer
-- "Tell me more", "Where?" and "Who says so?". Hook names the favor the rumor can lead to, as in Facts.
--
-- Text can use {N}, {N.Job}, {N.Workplace}, its relatives, {Headman}, {Priest}, {Doctor},
-- {Magistrate}, {Lender}, {Okami}, {Someone}, {Woman}, {Village} and {Sir}. Live and AboutListener
-- rumors can also use, by kind: Murder {Culprit}, {Victim}, {Place}; Assault and Kick {Culprit},
-- {Victim}; Duel {Winner}, {Loser}; Bounty {Name}, {Amount} (in Tetsu); Arrest {Name} (who made the
-- arrest), {Culprit}; Favor and Gift {Name}, {Target}; Brawl, Robbery, RobberKilled, RobberCaught (both
-- with {Guard}) and Rescue ({Name} did it) {Culprit}, {Victim}. Victims and targets are villagers, and many are
-- women: refer to them by name or with their pronouns ({Victim.He}, {Target.Him}, {Victim.HisCap}...),
-- never with a plain "he" or "him". {Someone} is always a man and {Woman} always a woman.
export type When = {
	Season: { string }?,
	Weather: { string }?,
	Time: { string }?,
	Role: { string }?,
	Nature: { string }?,
}

export type Rumor = {
	When: When?,
	Text: string,
	More: string?,
	Where: string?,
	Who: string?,
	Hook: string?,
}

export type Rumors = {
	Static: { Rumor },
	Live: { [string]: { Rumor } },
	AboutListener: { [string]: { Rumor } },
	Fallback: { Rumor },
}

local Rumors: Rumors = {
	Static = {
		-- What Mibu whispers about: Lord Oda, the missing, the corrupted, yokai and its famous people
		{
			Text = "Another one gone, {Sir}. A field hand, out on the west path. Only the hoe came back.",
			More = "That makes more this year than last, and last year was the worst yet.",
			Where = "The west path, where the bamboo gets thick.",
			Who = "His brother found the hoe standing upright in the mud.",
		},
		{
			Text = "A man turned at the market, {Sir}. In plain daylight. A demon where a person had been.",
			More = "The Doshin ended it in three breaths. The turnips are still where he dropped them.",
			Where = "By the vegetable stalls. People walk round the spot now.",
			Who = "Half the market saw it. The other half was already running.",
		},
		{
			Text = "The nobles say Lord Oda is tired and can't receive anyone, {Sir}. Again.",
			More = "A petition has waited at the gate since spring. The man who wrote it moved away.",
			Where = "At the castle gate. You'll be told the same if you ask.",
			Who = "The guards at the gate. They say it without blinking.",
		},
		{
			Text = "Katakura went up to see Date Masamune again, {Sir}. And came down alone.",
			More = "The Naginata still keeps a stool for Masamune. Nobody sits on it.",
			Where = "Up at the castle. Masamune never leaves it now.",
			Who = "The bar owner. Katakura drinks there afterwards, without a word.",
		},
		{
			Text = "They saw a yokai by the bridge, {Sir}, and it isn't even the night for it.",
			More = "It used to be one night a year. Now I hear of one every month.",
			Where = "The old bridge, at dusk. I take the long way round.",
			Who = "{Someone}, sober. That's what worries me.",
		},
		-- What the Doshin warn travellers about
		{
			When = { Role = { "Guard" } },
			Text = "Be careful with the Sect of Discernment, {Sir}. That's what they call themselves.",
			More = "They believe in a being that 'lets you see beyond'. And they say we must 'listen more'.",
			Where = "They wander the forests. But there are some of them everywhere, {Sir}.",
			Who = "Every patrol back from the woods. That's all we know, and it's enough to stay away.",
		},
		{
			When = { Role = { "Guard" } },
			Text = "Another yokai sighting, {Sir}. There are more and more of them every year.",
			More = "It used to be one night a year. Now the report book never closes.",
			Where = "The bridge, the wells, the edge of the woods. Pick one.",
			Who = "Honest people, and sober. I write down every word.",
		},
		{
			When = { Role = { "Guard" } },
			Text = "If you see something strange in someone's eye, {Sir}, or in the right hand or arm, tell us.",
			More = "It may be a corrupted. They can become creatures at any moment.",
			Where = "It could be anywhere. The market, the temple, the house next door.",
			Who = "Those are our orders. Call us, or tell one of the Shinsengumi. At once.",
		},
		{
			When = { Role = { "Guard" } },
			Text = "They say Date Masamune has been strange lately, {Sir}.",
			More = "He has lost so much these last years. At least his best friend still looks after him.",
			Where = "Up at the castle. We only hear what comes down.",
			Who = "The men at the castle gate. They speak of it quietly.",
		},
		{
			When = { Season = { "Autumn" } },
			Text = "The hyakki yagyo is coming, {Sir}. People are already mending their masks.",
			More = "The Doshin has doubled its arrows. Last year they ran out before midnight.",
			Where = "Everywhere. When hell opens, there's no good street to be on.",
			Who = "The mask maker. He's asked for more clay twice.",
		},
		{
			When = { Season = { "Winter" } },
			Text = "They're still repairing roofs from the hyakki yagyo, {Sir}. Claws go through straw like water.",
			More = "Eleven houses this time. The year before it was seven.",
			Where = "The houses by the south gate had the worst of it.",
			Who = "The carpenters. They're the only ones who sleep well.",
		},
		{
			Text = "The painter Hokusai's room at the inn is still empty, {Sir}. His brushes are still in it.",
			More = "Went back to his home town, they say. Without his brushes. Odd for a painter.",
			Where = "The inn. The owner won't let anyone tidy the room.",
			Who = "The maid who cleans there. She says the ink never dried.",
		},
		{
			Text = "They say the ronin with two swords passed through the region again, {Sir}.",
			More = "And that a man with a sword bigger than himself came asking the same day.",
			Where = "A crossroads up north. The grass there was cut in a perfect circle.",
			Who = "A peddler who hid in a ditch until it was quiet.",
		},
		{
			Text = "Ittosai cut a falling leaf in four, {Sir}. Someone asked him why. He said it was in the way.",
			More = "The Doshin's own captains come to watch him practise. They leave looking thoughtful.",
			Where = "Go early and stand well back.",
			Who = "Every boy in Mibu. They've all been cutting leaves since. And fingers.",
		},
		{
			Text = "Warashibe's moustache caught on a drawer, {Sir}. He finished the sale before he shouted.",
			More = "He still paid a fair price for the jewel. The moustache is recovering.",
			Where = "His trinket shop. Try to look at his eyes.",
			Who = "The customer. She had to sit down from laughing.",
		},
		{
			Text = "Okita carried old {Woman}'s water all the way up the hill, {Sir}. In full uniform.",
			More = "Then went straight to cut down a corrupted. And came back to ask if she needed more.",
			Where = "All over town. You'll meet Okita sooner or later.",
			Who = "{Woman}, to anyone who stands still long enough.",
		},
		{
			Text = "Kaigan sold a sea bream as long as my arm, {Sir}. The whole street smelled of the sea.",
			More = "His father Kawashiri taught him well. A good man, that one, and a better fisherman.",
			Where = "Kaigan's stall. Be there early.",
			Who = "My nose, {Sir}. Then everyone else.",
		},
		{
			Text = "The children found moss scraped off one of the dosojin stones, {Sir}. Someone's been reading it.",
			More = "Nobody I know can read that writing. So who scraped it?",
			Where = "The stone at the fork in the road.",
			Who = "The children. They thought it was a treasure map.",
		},
		{
			Text = "A boy went missing at the river bend last summer, {Sir}. They found only one sandal.",
			More = "The old women say a kappa pulled him under. Parents throw cucumbers in the water now.",
			Where = "The bend below the ferry, where the water turns dark and slow.",
			Who = "Everyone. His mother still walks the bank at dusk.",
		},
		{
			When = { Time = { "Evening", "Night" } },
			Text = "Fox fires were seen by the old cedar again, {Sir}. A row of blue lights, moving slow.",
			More = "A fox wedding, they say. If you see one, you must not follow, or you never come back.",
			Where = "On the hill path, past the Inari shrine.",
			Who = "{Someone} swears he saw them on his way home. He had been drinking, mind you.",
			Hook = "Fox",
		},
		{
			Text = "The ronin camp on the ridge has grown, {Sir}. Twenty men now, some say thirty.",
			More = "They came after their lord's house was abolished. No master, no stipend, only swords.",
			Where = "Up the logging road, where the charcoal kilns used to be.",
			Who = "The charcoal burners. They had to move their kilns because of it.",
			Hook = "Ronin",
		},
		{
			Text = "Rice went up again at the market town, {Sir}. Two hundred Tetsu a bale, they say.",
			More = "The merchants buy it all cheap at harvest and sell it back to us dear in spring.",
			Where = "The rice dealers by the bridge in the market town.",
			Who = "The peddler who comes through every ten days.",
		},
		{
			Text = "{Headman}'s eldest son is to marry the brewer's daughter, {Sir}. A rich match.",
			More = "The girl cried for a week. She wanted the ferryman's boy. Nobody asked her, of course.",
			Where = "The wedding will be at the headman's house after the harvest.",
			Who = "{Okami} at the teahouse. She knows every match before the matchmaker does.",
		},
		{
			Text = "The harvest inspector will come early this year, {Sir}. Before the rice is even dry.",
			More = "Early means wetter rice, and wetter rice weighs more. More weight, more tax.",
			Where = "He will start at the upper paddies, as always.",
			Who = "{Headman} told the five-family heads last night.",
		},
		{
			Text = "A tanuki has been stealing sake from the brewery, {Sir}. Leaves the cups neatly stacked.",
			More = "The brewer set a trap. In the morning the trap was stacked with the cups.",
			Where = "The brewery, behind the cedar ball sign.",
			Who = "The brewer's apprentice, who may be the tanuki, if you ask me.",
		},
		{
			When = { Season = { "Summer" } },
			Text = "Bon is coming, {Sir}. The young ones are practicing the dance at the temple every night.",
			More = "Last year two boys fought over a girl and both fell in the lotus pond. She married neither.",
			Where = "In the temple yard, around the drum tower.",
			Who = "You can hear the drums yourself, {Sir}.",
		},
		{
			When = { Season = { "Autumn" } },
			Text = "The two hundred and tenth day is near, {Sir}. Everyone is tying down their roofs.",
			More = "Last time the typhoon took the storehouse roof and three boats. And old Gensuke's goat.",
			Where = "Everywhere. Look at the stones on every roof.",
			Who = "The old men read it in the clouds. They are right more often than not.",
		},
		{
			When = { Season = { "Winter" } },
			Text = "Wolves came down to the village edge last night, {Sir}. Tracks all around the well.",
			More = "Hungry winter. The hunters want to go after them, but the Doshin says no one leaves at night.",
			Where = "The north edge, by the woodcutters' houses.",
			Who = "The woodcutter's wife. She heard them breathing at the door.",
		},
		{
			When = { Season = { "Spring" } },
			Text = "A group is gathering for the Ise pilgrimage, {Sir}. The village pays for two to go.",
			More = "They draw lots at the shrine. Those who go pray for the whole village and bring back charms.",
			Where = "The lottery is at the village shrine, after the planting.",
			Who = "{Headman} keeps the pilgrimage fund. Every house gives a little each month.",
		},
		{
			Text = "{Lender} called in his debts early this year, {Sir}. Three families are ruined already.",
			More = "One sold their paddy. One sent a daughter into service. One left by night.",
			Where = "His storehouse by the crossroads. Note the new lock on it.",
			Who = "Nobody says it loudly. {Lender} has long ears.",
		},
		{
			Text = "They say a doshin is in the village in disguise, {Sir}, dressed as a medicine seller.",
			More = "Looking for someone who ran from another domain. Mind what you say near strangers.",
			Where = "He sleeps at the inn by the highway, or so they say.",
			Who = "The innkeeper's wife told {Okami}. And so now everyone knows.",
		},
		{
			Text = "{Priest} says the temple bell has cracked, {Sir}. It needs recasting. He wants donations.",
			More = "Every house must give, or their names will be read out at the memorial. Nobody wants that.",
			Where = "The temple on the hill. The bell sounds like a sick crow now.",
			Who = "{Priest} himself, at every funeral since.",
		},
		{
			Text = "Someone has been leaving rice at the Jizo statues by the road, {Sir}. Every night.",
			More = "Some say it is a mother who lost a child. Some say a ronin who feels guilty.",
			Where = "The six Jizo at the village entrance, with the red bibs.",
			Who = "The children noticed first. They watch for whoever it is.",
		},
		{
			When = { Weather = { "Rain" } },
			Text = "This rain will flood the lower paddies, {Sir}. The dike by the mill is weak again.",
			More = "The magistrate collected money for repairs last year. Nobody has seen a single stone moved.",
			Where = "The dike by the old mill, downstream.",
			Who = "The farmers who own the lower fields. They are out there now with sandbags.",
		},
		{
			When = { Weather = { "Snow" } },
			Text = "The pass is closed with snow, {Sir}. No peddlers, no letters, no news until the thaw.",
			More = "Last winter a porter tried to cross anyway. They found him in spring, still holding his load.",
			Where = "The mountain pass to the post town.",
			Who = "The porters. None of them will go now.",
		},
		{
			When = { Weather = { "Clear" }, Time = { "Morning", "Day" } },
			Text = "The lamps in Lord Oda's castle burned until dawn again, {Sir}. Yet nobody came out.",
			More = "The nobles say he was only tired. They said the same last month, and the month before.",
			Where = "Up at the castle. You can see its windows from half the village.",
			Who = "Anyone who can't sleep, {Sir}. There are more of us every year.",
		},
		{
			Text = "{Woman} has a new comb of real tortoiseshell, {Sir}. Where would she get the money?",
			More = "Her husband is a farmer with half a paddy. Some say a secret admirer. Some say worse.",
			Where = "You will see it on her at the well tomorrow morning.",
			Who = "Every woman at the well noticed at once.",
		},
		{
			Text = "{Someone} found an old coin while digging his field, {Sir}. Chinese, from long ago.",
			More = "Now he digs every night. His wife says he dug up the turnips too.",
			Where = "His field by the bamboo grove.",
			Who = "He told everyone himself. He is not good at secrets.",
		},
		{
			Text = "A traveling storyteller is coming to the teahouse, {Sir}. He tells of the fall of the Heike.",
			More = "Last time the guards made him stop at the part about the drowned child emperor. Too gloomy, they said.",
			Where = "The teahouse, when the evening lanterns are lit.",
			Who = "{Okami} put up the notice herself.",
		},
		{
			Text = "They say the old well behind the temple is haunted, {Sir}. A maid counting plates.",
			More = "She counts to nine, then screams. One plate is always missing. They threw her in for losing it.",
			Where = "Behind the temple, under the willow. Nobody draws water there now.",
			Who = "The temple acolytes. Though they may say it to keep children away.",
		},
		{
			When = { Time = { "Night" } },
			Text = "Do not whistle at night, {Sir}. It calls snakes, and worse than snakes.",
			More = "Old Mother Kiku whistled once. Next morning her cow was gone. Just a rope, still tied.",
			Where = "Anywhere. Especially near the cedar grove.",
			Who = "Every grandmother in {Village}.",
		},
		{
			Text = "The ferryman's boat sank, {Sir}, with two travelers aboard. Both pulled out alive.",
			More = "He says a log hit it. The travelers said it was something with hands.",
			Where = "At the crossing, in the middle of the river.",
			Who = "The travelers told it at the inn before they left.",
		},
		{
			Text = "The blacksmith is making something at night with the shutters closed, {Sir}.",
			More = "Some say blades for the ronin. Some say a lock for {Lender}. He says nothing.",
			Where = "The forge, after dark. You can see the sparks through the cracks.",
			Who = "His neighbours, who cannot sleep for the hammering.",
		},
		{
			Text = "The headman's wife lost a hairpin at the shrine festival, {Sir}. Silver, with a crane.",
			More = "She offers a reward. Two hundred Tetsu, they say, though she will haggle you down.",
			Where = "Somewhere between the shrine stairs and the dance ground.",
			Who = "She has asked every woman in the village.",
			Hook = "LostItem",
		},
		{
			Text = "The old widow by the mill has been sick for weeks, {Sir}. No one to fetch her medicine.",
			More = "Her son went to Kyoto and never wrote. The neighbours bring her gruel, but she needs more.",
			Where = "The last house by the mill, with the broken gate.",
			Who = "{Doctor} looked in on her. He says she needs his fever powder.",
			Hook = "Medicine",
		},
		{
			Text = "The teahouse is short of fish, {Sir}. {Okami} pays good coin for river trout this week.",
			More = "A party from the castle is coming. She wants to impress them.",
			Where = "The teahouse kitchen, at the back door.",
			Who = "The cook, complaining to anyone who will listen.",
			Hook = "Fish",
		},
		{
			When = { Season = { "Autumn", "Winter" } },
			Text = "The temple needs firewood for the winter, {Sir}. {Priest} cannot cut it at his age.",
			More = "The acolytes are lazy. He would bless whoever brings him a good load.",
			Where = "The woodshed behind the temple.",
			Who = "{Priest} mentioned it at the last sermon. Twice.",
			Hook = "Wood",
		},
		{
			Text = "A letter came for the potter from his son in Kyoto, {Sir}. He has had it read to him three times.",
			More = "The peddler took it to his door. The potter cannot walk far with his leg.",
			Where = "At the potter's house. He keeps it by the kiln.",
			Who = "{Okami} herself, who reads everyone's letters, I suspect.",
		},
		{
			Text = "The children of the charcoal burners are hungry, {Sir}. The ronin took their winter rice.",
			More = "The Doshin says it cannot prove who took it. Everyone knows who took it.",
			Where = "Up the hill, at the kiln huts.",
			Who = "The charcoal burner's wife, weeping at the well.",
		},
		{
			Text = "They say a masterless swordsman cut down three bandits on the pass last month, {Sir}.",
			More = "He did not take their purses. He left them for the families of those they robbed.",
			Where = "On the highway pass, near the stone lanterns.",
			Who = "The porters. They tell it differently each time.",
		},
		{
			Text = "The headman was summoned to the magistrate's office, {Sir}. He came back pale.",
			More = "Some say the nengu will rise. Some say someone in the village was informed on.",
			Where = "The magistrate's office in the market town.",
			Who = "His servant, who walked with him.",
		},
		{
			When = { Nature = { "Gossip" } },
			Text = "{Okami} and {Priest} were seen leaving the teahouse together after midnight, {Sir}.",
			More = "He said he was blessing the kitchen. At midnight. For two hours.",
			Where = "The back door of the teahouse.",
			Who = "I will not say who. But I saw it with my own eyes.",
		},
		{
			When = { Nature = { "Gossip" } },
			Text = "The brewer's wife went back to her parents, {Sir}. Took her kimonos and the good kettle.",
			More = "He says she is visiting. Nobody visits with every kimono they own.",
			Where = "Her parents live two villages over, past the river.",
			Who = "The porter who carried her chest. He talks for a cup of sake.",
		},
		{
			When = { Role = { "Guard" } },
			Text = "A thief is working the highway inns, {Sir}. Takes purses from sleeping travelers.",
			More = "Small, quick, leaves no tracks. The captain thinks he is hiding in the village.",
			Where = "The inns along the highway, north and south of here.",
			Who = "The innkeepers have complained to the Doshin three times this month.",
		},
		{
			When = { Role = { "Guard" } },
			Text = "The captain has word that ronin will come down for the harvest rice, {Sir}.",
			More = "We do not know when. Every man in the Doshin sleeps in his armor now.",
			Where = "The village storehouse, where the tax rice waits.",
			Who = "An informer at the camp. I can say no more.",
			Hook = "Ronin",
		},
		{
			When = { Nature = { "Coward", "Timid" } },
			Text = "Something big walks around the village at night, {Sir}. I hear it from my bed.",
			More = "Heavy steps, and then nothing. Then heavy steps again. I pull the quilt over my head.",
			Where = "Near the river path. It always comes from the river.",
			Who = "Nobody else hears it. Or nobody else will admit it.",
		},
		{
			When = { Time = { "Morning" } },
			Text = "The first cock crowed at midnight last night, {Sir}. A bad omen, the old ones say.",
			More = "Its owner wrung its neck at once. Some say the omen is already gone. Some say not.",
			Where = "The farmer by the shrine. You may have heard it yourself.",
			Who = "Half the village woke at it.",
		},
		{
			When = { Season = { "Spring" } },
			Text = "The cherry by the shrine bloomed three days early, {Sir}. Good luck for the planting, they say.",
			More = "Last time it bloomed early, the harvest was the best in ten years.",
			Where = "The great cherry at the village shrine.",
			Who = "{Priest} keeps a record of the blossom every year.",
		},
		{
			When = { Season = { "Summer" }, Time = { "Evening", "Night" } },
			Text = "Fireflies swarm at the paddies this year, {Sir}. The souls of the dead, visiting before Bon.",
			More = "The children catch them in paper lanterns. Their grandmothers make them let them go.",
			Where = "Over the lower paddies, by the water channel.",
			Who = "Everyone with eyes. Go and look tonight.",
		},
		{
			When = { Season = { "Autumn" } },
			Text = "The persimmons are heavy this year, {Sir}. The old say a heavy year means a cold winter.",
			More = "Everyone is hanging them to dry on the eaves. Look at the houses, all orange.",
			Where = "Every house in {Village}.",
			Who = "The old ones. They have said it every year I have lived.",
		},
		{
			Text = "A young woman with no pass was turned back at the barrier, {Sir}. She is in the village now.",
			More = "She says she is going to her dying father. The Doshin keeps an eye on her.",
			Where = "She sleeps in the shed behind the teahouse.",
			Who = "The guards brought her in themselves.",
		},
		{
			Text = "The headman's grandfather's sword hangs in his house, {Sir}. He was a samurai once, they say.",
			More = "His family gave up the sword for land after the wars. He still polishes it every New Year.",
			Where = "In the alcove of his main room, above the scroll.",
			Who = "Anyone who has been inside his house.",
		},
	},

	Live = {
		Brawl = {
			{
				Text = "{Culprit} and {Victim} came to blows in the road, {Sir}. {Culprit} kicked first.",
				More = "Nobody even remembers what it was about. They will, though. They'll remember for years.",
				Where = "Right in the middle of the road. A cart had to wait.",
				Who = "Everyone who was there, and several who weren't.",
			},
			{
				Text = "Don't seat {Culprit} next to {Victim} for a while, {Sir}. There was kicking.",
				More = "Grown people. My goat behaves better, and she eats laundry.",
				Where = "Here in {Village}, in the open street.",
				Who = "I got it from {Someone}, who got it from {Victim}. So hear both sides.",
			},
		},
		Robbery = {
			{
				Text = "{Victim} was robbed, {Sir}. That ronin, {Culprit}, took the purse and walked away.",
				More = "A month's work, gone. He picked a spot with no guard in sight.",
				Where = "On one of the quiet stretches. Stay near the guards, that's my advice.",
				Who = "{Victim} told whoever would stop and listen.",
			},
			{
				Text = "Hide your purse if {Culprit} is about, {Sir}. Ask {Victim} why.",
				More = "Not all ronin are thieves. But that one is.",
				Where = "In {Village} itself. Not on some dark mountain road. Here.",
				Who = "People who heard {Victim} shouting.",
			},
		},
		RobberKilled = {
			{
				Text = "{Culprit} tried to rob {Victim}, {Sir}. The Doshin cut him down for it.",
				More = "{Guard} struck the last blow. {Culprit} never even asked for mercy.",
				Where = "In the street. They've washed the stones, but I still walk around them.",
				Who = "The guards say it themselves. They want the other ronin to hear.",
			},
			{
				Text = "One ronin less in {Village}, {Sir}. {Culprit}. He died over someone else's purse.",
				More = "I didn't like him. I still don't like how it ended.",
				Where = "Near where he robbed {Victim}. He didn't get far.",
				Who = "I heard the shouting. Then I heard it stop.",
			},
		},
		RobberCaught = {
			{
				Text = "The guards caught {Culprit} robbing {Victim}, {Sir}. They beat him and threw him out of town.",
				More = "{Guard} let him live. I wonder if {Culprit} will thank him or come back for him.",
				Where = "Right here in {Village}. He limped off toward the road.",
				Who = "Half the street followed to watch him go.",
			},
		},
		Rescue = {
			{
				Text = "{Name} saved {Victim} from a robber, {Sir}! Stood right up to {Culprit}!",
				More = "{Culprit} ended up on the ground. {Victim} kept the purse.",
				Where = "Here in {Village}. And not a guard in the story until the end.",
				Who = "{Victim}, mostly. Loudly.",
			},
			{
				Text = "Not every sword in {Village} is for sale, {Sir}. {Name} beat {Culprit} to help {Victim}.",
				More = "And asked for nothing first. That's the part people repeat.",
				Where = "In the street, in front of whoever hadn't run.",
				Who = "Everyone who likes a good ending.",
			},
		},
		Murder = {
			{
				Text = "Did you hear, {Sir}? {Victim} was cut down at {Place}. By {Culprit}, they say.",
				More = "In broad daylight. The Doshin found the blood still warm on the ground.",
				Where = "At {Place}. Nobody walks past it now without a prayer.",
				Who = "Those who saw it ran to the guards. The whole village knows by now.",
			},
			{
				Text = "{Victim} is dead, {Sir}. {Culprit} did it, at {Place}. Without even a word first.",
				More = "{Priest} is preparing the body. The family wails so loudly you can hear it from the road.",
				Where = "{Place}. They washed the ground, but the stain is still there.",
				Who = "The guards are asking everyone. So everyone is talking.",
			},
			{
				Text = "There was a killing at {Place}, {Sir}. {Victim}. {Culprit} is the name on every tongue.",
				More = "Some say it was over a debt. Some say over a woman. Some say for no reason at all.",
				Where = "{Place}. I will not go near it until {Priest} has purified it.",
				Who = "{Okami} at the teahouse had it from a witness.",
			},
			{
				When = { Role = { "Guard" } },
				Text = "A murder at {Place}, {Sir}. {Victim}. The Doshin is seeking {Culprit}.",
				More = "Anyone who shelters {Culprit} will share the punishment. The five-family law applies.",
				Where = "{Place}. We have posted a man there.",
				Who = "Witnesses gave the name. The captain has written it down.",
			},
			{
				When = { Nature = { "Coward", "Timid" } },
				Text = "{Victim} was killed, {Sir}! {Culprit} did it! At {Place}! I bar my door at night now.",
				More = "What if {Culprit} comes for those who talk? Oh, I should not have said the name.",
				Where = "{Place}, {Sir}. Please do not ask me to show you.",
				Who = "Everyone. Not only me. Please remember that it was everyone.",
			},
		},
		Assault = {
			{
				Text = "{Culprit} struck {Victim} in the street, {Sir}. Knocked {Victim} flat, like a sack of rice.",
				More = "{Victim} is in bed now. {Doctor} says nothing broken, only {Victim.His} pride.",
				Where = "In the middle of the village road, in front of everyone.",
				Who = "Half the village saw it. The other half heard about it by noon.",
			},
			{
				Text = "There was a beating, {Sir}. {Culprit} laid hands on {Victim}. Over nothing, they say.",
				More = "{Victim}'s family wants the Doshin to act. The Doshin says it is looking into it.",
				Where = "Near the well. The women saw it all.",
				Who = "The women at the well, {Sir}. Nothing escapes them.",
			},
			{
				When = { Role = { "Guard" } },
				Text = "{Culprit} assaulted {Victim}, {Sir}. The Doshin has taken note.",
				More = "A man who raises his hand in this village answers to the captain.",
				Where = "In the village. The exact place is in the report.",
				Who = "{Victim} complained to the Doshin. Witnesses confirmed it.",
			},
			{
				When = { Nature = { "Gossip" } },
				Text = "Have you heard? {Culprit} beat {Victim} black and blue, {Sir}! Right in the street!",
				More = "And {Victim} owes {Culprit} nothing, as far as I know. Unless it is about a woman.",
				Where = "In the road. I saw the dust still settling.",
				Who = "I saw the end of it myself. And I heard the start from {Okami}.",
			},
		},
		Kick = {
			{
				Text = "{Culprit} kicked {Victim} in the street, {Sir}. Like a stray dog.",
				More = "{Victim} limped home. The shame hurts worse than the bruise, I think.",
				Where = "On the village road, in front of the shops.",
				Who = "Several people saw it. Nobody stepped in, of course.",
			},
			{
				Text = "Did you see? {Culprit} kicked {Victim}, {Sir}. Over a few words, they say.",
				More = "Hot heads, both of them. But a kick is a kick.",
				Where = "Near the teahouse.",
				Who = "{Okami} saw it from her window.",
			},
			{
				When = { Nature = { "Proud", "Brave" } },
				Text = "{Culprit} kicked {Victim}, {Sir}. If it had been me, I would not have stayed down.",
				More = "One must stand up. Even a farmer has a spine.",
				Where = "In the road. Everyone was watching.",
				Who = "I heard it from three people. They all agree.",
			},
			{
				When = { Nature = { "Meek", "Timid" } },
				Text = "Poor {Victim}, {Sir}. {Culprit} kicked {Victim.Him} for no reason. Some days I fear to leave the house.",
				More = "{Victim} did nothing. {Victim.HeCap} only stood in the way.",
				Where = "In the road. I could not watch.",
				Who = "My neighbour told me. She was shaking when she said it.",
			},
		},
		Duel = {
			{
				Text = "There was a duel, {Sir}! {Winner} against {Loser}. {Winner} won.",
				More = "It was over in moments. One stroke, they say, and {Loser} was on the ground.",
				Where = "In the open ground by the village. Everyone came to watch.",
				Who = "Half the village saw it. The children are already playing at it with sticks.",
			},
			{
				Text = "{Winner} beat {Loser} in a duel, {Sir}. People are still talking about it.",
				More = "{Loser} fought well, they say. Just not well enough.",
				Where = "Out in the open, where everyone could see.",
				Who = "The ones who watched. The story grows with each telling.",
			},
			{
				When = { Role = { "Guard" } },
				Text = "A duel, {Sir}. {Winner} over {Loser}. The Doshin observed it.",
				More = "Fair fights are not forbidden here. But the captain watches what comes after.",
				Where = "In the village. The Doshin stood by.",
				Who = "I saw it myself, {Sir}.",
			},
			{
				When = { Nature = { "Gossip" } },
				Text = "You missed it, {Sir}! {Winner} and {Loser}, swords out! {Winner} won!",
				More = "Some say {Loser} slipped. Some say {Winner} was never in danger. I say both.",
				Where = "Right by the village, in plain view.",
				Who = "I was there! Well, near enough. I heard the shouting.",
			},
		},
		Bounty = {
			{
				Text = "There is a price on {Name}, {Sir}. {Amount} Tetsu, they say. A fortune.",
				More = "Wanted by the Doshin. Anyone who brings {Name} in gets the reward.",
				Where = "The notice is posted at the guardhouse.",
				Who = "The Doshin put it up. Everyone has read it, even those who cannot read.",
			},
			{
				Text = "{Amount} Tetsu for {Name}, {Sir}. I have never seen so much money in my life.",
				More = "Some of the young men talk of hunting {Name} themselves. Fools.",
				Where = "Ask at the guardhouse. The notice is on the gate.",
				Who = "The guards. They say it loudly, to make sure all hear.",
			},
			{
				When = { Role = { "Guard" } },
				Text = "{Name} is wanted, {Sir}. {Amount} Tetsu to whoever brings them to the Doshin.",
				More = "Dead or alive is not our way. Alive, to stand before the magistrate.",
				Where = "The notice hangs at the guardhouse.",
				Who = "By order of the captain, {Sir}.",
			},
			{
				When = { Nature = { "Coward", "Timid", "Meek" } },
				Text = "They want {Name}, {Sir}. {Amount} Tetsu. Whoever is that dangerous, I hope never to meet.",
				More = "When a price is that high, the person must have done terrible things.",
				Where = "The notice at the guardhouse. I looked quickly and walked away.",
				Who = "Everyone is whispering it.",
			},
		},
		Arrest = {
			{
				Text = "{Name} caught {Culprit}, {Sir}! Dragged to the Doshin, they say.",
				More = "{Culprit} put up a struggle, but {Name} would not let go.",
				Where = "In the village. Then on to the guardhouse.",
				Who = "Everyone saw {Culprit} being taken. Hard to miss.",
			},
			{
				Text = "{Culprit} has been taken in, {Sir}. {Name} did it.",
				More = "Now the magistrate will decide. A beating, a fine, or worse.",
				Where = "The guardhouse. You can hear the shouting from the road.",
				Who = "The guards confirmed it themselves.",
			},
			{
				When = { Role = { "Guard" } },
				Text = "{Culprit} is in custody, {Sir}. {Name} made the arrest. Well done, I say.",
				More = "The magistrate will hear the case. Until then {Culprit} stays with us.",
				Where = "In the guardhouse, under watch.",
				Who = "I wrote the report, {Sir}.",
			},
			{
				When = { Nature = { "Gossip" } },
				Text = "They got {Culprit}, {Sir}! {Name} brought them in! I always knew {Culprit} was trouble.",
				More = "I said so at the teahouse just last week. Ask anyone. Well, ask {Okami}.",
				Where = "The guardhouse, where else?",
				Who = "I saw it with my own eyes. Almost.",
			},
		},
		Favor = {
			{
				Text = "{Name} helped {Target}, {Sir}. Did the errand and asked nothing for it.",
				More = "{Target} has been telling everyone. Good deeds travel almost as fast as bad ones.",
				Where = "Here in the village. {Target.HeCap} lives not far.",
				Who = "{Target}, to anyone who will listen.",
			},
			{
				Text = "It seems {Name} did {Target} a kindness, {Sir}. A rare thing these days.",
				More = "{Target} was in real need. Now things are a little better.",
				Where = "In {Village}. Ask {Target}.",
				Who = "The neighbours. They were surprised.",
			},
			{
				When = { Nature = { "Stoic", "Meek" } },
				Text = "{Name} helped {Target}, {Sir}. That is how the world should be.",
				More = "One helps, then another. That is how a village survives.",
				Where = "Here, in the village.",
				Who = "{Target}, close to tears.",
			},
			{
				When = { Nature = { "Gossip" } },
				Text = "{Name} helped {Target}, {Sir}! I wonder what {Name} wants in return.",
				More = "Nobody helps for nothing. Well, almost nobody. I will find out.",
				Where = "In the village, out in the open.",
				Who = "{Target} told {Okami}, and {Okami} told me.",
			},
		},
		Gift = {
			{
				Text = "{Name} gave {Target} a gift, {Sir}. Something fine, they say.",
				More = "{Target} has been smiling since. Unusual for {Target}.",
				Where = "Here in the village.",
				Who = "{Target}, showing it to everyone.",
			},
			{
				Text = "{Target} received a present from {Name}, {Sir}. Out of nowhere.",
				More = "Some say it was kindness. Some say {Name} wants something.",
				Where = "In the village, in front of the neighbours.",
				Who = "The neighbours saw it handed over.",
			},
			{
				When = { Nature = { "Gossip" } },
				Text = "{Name} gave {Target} a gift, {Sir}! Do you think there is something between them?",
				More = "First a gift, then a visit, then a matchmaker. I have seen it a hundred times.",
				Where = "In plain sight. That is what makes it interesting.",
				Who = "I saw it. And so did everyone at the well.",
			},
			{
				When = { Nature = { "Proud" } },
				Text = "{Name} gave {Target} a gift, {Sir}. Trying to buy friends, if you ask me.",
				More = "A true friend does not need gifts. But {Target} seemed pleased enough.",
				Where = "Right here in the village.",
				Who = "{Target}. Will not stop talking about it.",
			},
		},
	},

	AboutListener = {
		Rescue = {
			{
				Text = "Someone saved {Victim} from a robber, {Sir}. Someone who looks a lot like you.",
				More = "They say {Culprit} hit the ground so hard the dogs barked.",
				Where = "You would know, {Sir}. You were standing there.",
				Who = "{Victim}. Every day. Twice.",
			},
		},
		Murder = {
			{
				Text = "Someone was killed at {Place}, {Sir}. {Victim}. They say... they say the killer looked like... no.",
				More = "Forgive me. I should not speak of it. Not to anyone. Least of all to... forgive me.",
				Where = "At {Place}. You would know better than I, perhaps. I mean, nobody knows.",
				Who = "I do not remember who said it. I remember nothing, {Sir}.",
			},
			{
				Text = "{Victim} was cut down, {Sir}. People say a swordsman did it. A swordsman with your... build.",
				More = "I am sure it is a mistake. Many swordsmen pass through. Many.",
				Where = "{Place}. But you did not hear that from me.",
				Who = "Just talk, {Sir}. Foolish village talk. I believe none of it.",
			},
			{
				Text = "There was a death at {Place}. {Victim}. I... I would rather talk of the weather, {Sir}.",
				More = "Please, {Sir}. I have a family. I have seen nothing. Nothing at all.",
				Where = "I do not know. I was not there. I swear on my mother.",
				Who = "No one. No one says anything.",
			},
		},
		Assault = {
			{
				Text = "Someone struck {Victim} in the street, {Sir}. They say it was... a stranger. A tall one.",
				More = "I am sure {Victim} gave offense. People do. I would never give offense.",
				Where = "Near here. Very near. Perhaps you passed by it.",
				Who = "Only gossip, {Sir}. I pay it no mind.",
			},
			{
				Text = "{Victim} was beaten, {Sir}. And the one who did it... is said to carry a sword. Like you.",
				More = "Not that I mean anything by it. Many carry swords. Not many, actually. But some.",
				Where = "In the road. I was not looking. I never look.",
				Who = "{Victim} says so. But {Victim} took a blow to the head, you understand.",
			},
			{
				Text = "There was trouble with {Victim}, {Sir}. Is your hand hurt? No, of course not. Forgive me.",
				More = "Nothing, nothing. Just a scuffle. These things happen.",
				Where = "Somewhere in the village. I forget exactly.",
				Who = "Who says what? I do not know what I am saying, {Sir}.",
			},
		},
		Kick = {
			{
				Text = "Someone kicked {Victim} in the road, {Sir}. Someone with fine sandals. Like yours.",
				More = "I am sure there was a reason. There is always a reason.",
				Where = "In the road. Right about... well, nearby.",
				Who = "People. Just people. Idle mouths.",
			},
			{
				Text = "{Victim} got a kick, they say, {Sir}. From a... visitor. A visitor much like yourself.",
				More = "I hope {Victim} learned manners from it. Yes. That must be it.",
				Where = "Near the shops. Not that I saw.",
				Who = "{Victim} complains to anyone. Pay it no mind.",
			},
			{
				Text = "There was a kick, {Sir}. {Victim}. I am standing well out of kicking distance. Out of habit.",
				More = "Only a joke, {Sir}. Please do not take offense. Please.",
				Where = "The road. Everyone uses the road.",
				Who = "The whole street saw. I mean, nobody saw. Nobody at all.",
			},
		},
		Duel = {
			{
				Text = "There was a duel, {Sir}. {Winner} and {Loser}. But you were there, were you not?",
				More = "Forgive me. You would know far better than I how it went.",
				Where = "You know where, {Sir}. Better than anyone.",
				Who = "The whole village. They speak of nothing else.",
			},
			{
				Text = "Everyone speaks of {Winner} and {Loser}, {Sir}. And here you stand. I feel foolish telling you.",
				More = "Perhaps you should tell me how it went, {Sir}. If it pleases you.",
				Where = "Out by the village. You must remember.",
				Who = "The children are already acting it out. Badly, I think.",
			},
			{
				Text = "A duel, they say. {Winner} won and {Loser} lost. And one of them is... talking to me now.",
				More = "Should I congratulate you or console you, {Sir}? I am not sure which is safer.",
				Where = "You were there, {Sir}. I was not.",
				Who = "Everyone. Truly everyone.",
			},
		},
		Bounty = {
			{
				Text = "There is a price of {Amount} Tetsu on someone, {Sir}. The name is... I forget the name.",
				More = "I have no wish to earn it, {Sir}. None at all. I am only a humble person.",
				Where = "The notice is at the guardhouse. Not that you should go there.",
				Who = "The Doshin. They are looking everywhere. Perhaps they will not look here.",
			},
			{
				Text = "{Amount} Tetsu for {Name}, {Sir}. I would never... I mean, I am not that sort of person.",
				More = "Please. I have children. I did not see you. I will not see you.",
				Where = "The guardhouse gate. I would avoid it, if I were... anyone.",
				Who = "The guards, {Sir}. Not me. Never me.",
			},
			{
				Text = "There is a notice at the guardhouse, {Sir}. A face drawn on it. A poor likeness, I think.",
				More = "Very poor. Nothing like you. I mean, nothing like anyone.",
				Where = "On the gate. Someone should tear it down. Not me, of course.",
				Who = "The captain had it posted. {Amount} Tetsu, they say.",
			},
		},
		Arrest = {
			{
				Text = "{Name} brought in {Culprit}, {Sir}. Some say it was you who... well. Strong arms.",
				More = "The village sleeps better now. Thanks to someone. Thanks to you, perhaps.",
				Where = "The guardhouse. You must know the way by now.",
				Who = "The guards themselves are telling it, {Sir}.",
			},
			{
				Text = "They say {Culprit} was dragged to the Doshin, {Sir}. By {Name}. That is you, is it not?",
				More = "I would not want to be on the wrong side of you, {Sir}. I mean that kindly.",
				Where = "Through the village, to the guardhouse. Everyone watched.",
				Who = "Everyone. You are much talked about now.",
			},
			{
				Text = "Is it true you caught {Culprit}, {Sir}? Everyone says {Name} did, and... forgive me.",
				More = "I only mean to say thank you. Or should I not? I never know with these things.",
				Where = "In the village, in front of everyone.",
				Who = "The whole village, {Sir}.",
			},
		},
		Favor = {
			{
				Text = "Someone helped {Target}, they say, {Sir}. A kind stranger. With a face rather like yours.",
				More = "Not that I mean to embarrass you. But {Target} has not stopped talking.",
				Where = "Here in the village. You would know.",
				Who = "{Target}. With great feeling.",
			},
			{
				Text = "{Target} speaks of {Name}'s kindness to everyone, {Sir}. That would be... you, I think.",
				More = "Forgive me for saying it to your face. It is just good to hear good news.",
				Where = "Here, in {Village}.",
				Who = "{Target}, and then everyone else.",
			},
			{
				Text = "A swordsman helped {Target}, {Sir}. I wonder who. I may be looking at that swordsman now.",
				More = "You need not answer. A good deed does not need its name said.",
				Where = "In the village. You know the place.",
				Who = "{Target}. Glowing like a lantern to tell it.",
			},
		},
		Gift = {
			{
				Text = "{Target} got a gift from {Name}, {Sir}. Which is to say from you, I think? How kind.",
				More = "Everyone is wondering what you might give next. Not that I am hinting.",
				Where = "Here in the village.",
				Who = "{Target}, showing it off.",
			},
			{
				Text = "A generous swordsman has been giving gifts, {Sir}. To {Target}. Very generous. Very... familiar.",
				More = "Some think you want something. I do not think so. Probably.",
				Where = "In front of half the village.",
				Who = "Those who saw. Which is to say, everyone.",
			},
			{
				Text = "They say {Name} gave {Target} a present, {Sir}. Oh. That is you. How awkward of me.",
				More = "It was a good thing to do. I should stop talking now.",
				Where = "Right here, more or less.",
				Who = "{Target} told everyone. Then {Okami} told the rest.",
			},
		},
	},

	Fallback = {
		{ Text = "Nothing much, {Sir}. The rice grows, the river flows, the tax comes. Same as always." },
		{ Text = "All is quiet, {Sir}. Quiet is good. Quiet means no one is being hanged." },
		{ Text = "No news, {Sir}. Unless you count {Someone}'s goat eating his neighbour's sandals again." },
		{ Text = "I have heard nothing, {Sir}. Ask {Okami} at the teahouse. She hears everything first." },
		{ Text = "A quiet time, {Sir}. The village holds its breath between one trouble and the next." },
		{ Text = "Nothing worth your ear, {Sir}. Just farmers' talk. Weather, weeds, and debts." },
		{ Text = "Not a thing, {Sir}. If something happens, the whole village will know by sundown." },
		{ Text = "No news is the best news, {Sir}. My grandmother used to say so, and she lived to eighty." },
		{
			When = { Role = { "Guard" } },
			Text = "Nothing to report, {Sir}. The Doshin keeps the peace, and the peace keeps itself today.",
		},
		{
			When = { Weather = { "Rain" } },
			Text = "Nothing, {Sir}. Everyone is indoors in this rain. Even the gossip is damp.",
		},
	},
}

return Rumors
