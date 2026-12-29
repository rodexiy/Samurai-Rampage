-- The life of a village NPC: what it tells the player about its household, its worries, its secrets,
-- what it thinks of the people who rule its days, and how its work is going.
--
-- At spawn each NPC rolls ONE Family fact, ONE Worry whose Needs are all among its Family's Tags, ONE
-- Secret (same rule) and ONE fact per Opinions key, so it never contradicts itself. Work is not fixed:
-- it is picked each time the player asks, by trade and season, avoiding the last one said.
--
-- A fact only fits an NPC whose Role, Job and Nature are in its lists (a missing list fits anyone), and
-- whose Gender matches the fact's Gender ("Male" or "Female"; a missing Gender fits both).
-- Lines are said the first time the player hears the fact (one bubble each); Recall when asked again.
-- Hook names the favor the fact can lead to ("Medicine", "Fox", "Ronin", "LostItem", "Fish",
-- "Wood").
--
-- Text can use {N}, {N.Job}, {N.Workplace}, {N.Father}, {N.Mother}, {N.Spouse}, {N.SpouseWord}, {N.Son},
-- {N.Daughter}, {N.Brother}, {N.Sister}, {Headman}, {Priest}, {Doctor}, {Magistrate}, {Lender}, {Okami},
-- {Someone}, {Woman}, {Village} and {Sir}. Any person key takes pronouns: {X.He} {X.Him} {X.His}
-- {X.HeCap} {X.HisCap} {X.Man} (e.g. {N.Spouse.He} is "she" for a man's wife, "he" for a woman's husband).
-- A fact naming a relative must be tagged (Family) or need (Worry, Secret) that relative. Tags in use:
-- Married, Widowed, Unmarried, Son, Daughter, Parents, Father, Mother, Brother, Sister, NewBaby,
-- Expecting, Childless, Pilgrim, InLaws (a wife living under her husband's parents), Away (a husband
-- working far from home).
export type Fact = {
	Role: { string }?,
	Job: { string }?,
	Nature: { string }?,
	Gender: string?,
	Season: { string }?,
	Tags: { string }?,
	Needs: { string }?,
	Lines: { string },
	Recall: string,
	Hook: string?,
}

export type Facts = {
	Family: { Fact },
	Worry: { Fact },
	Secret: { Fact },
	Opinions: { [string]: { Fact } },
	Work: { Fact },
}

local Guard = { "Guard" }
local Villager = { "Villager" }
local Bold = { "Proud", "Brave", "Stoic" }
local Shy = { "Coward", "Timid", "Meek" }

local Facts: Facts = {
	Family = {
		{
			Tags = { "Married", "Son", "Daughter" },
			Lines = {
				"My {N.SpouseWord} {N.Spouse} and I keep a full house, {Sir}. Our boy {N.Son} is nine and eats like an ox.",
				"And little {N.Daughter} follows her brother everywhere, even to the well. Two mouths, but good ones.",
			},
			Recall = "As I said, {Sir}, {N.Spouse}, the boy {N.Son} and little {N.Daughter}. A full house.",
		},
		{
			Tags = { "Widowed", "Daughter" },
			Lines = {
				"My {N.SpouseWord} died the winter before last, {Sir}. A fever, and three days later {N.Spouse.He} was gone.",
				"Now it is only {N.Daughter} and me. She cooks better than either of us ever did. Do not tell anyone.",
			},
			Recall = "Only {N.Daughter} and me since the fever took {N.Spouse.Him}, {Sir}.",
		},
		{
			Gender = "Male",
			Tags = { "Unmarried", "Parents", "Father", "Mother" },
			Lines = {
				"No wife yet, {Sir}. I live with my father {N.Father} and my mother {N.Mother}.",
				"Mother asks the matchmaker every Bon. Father says no girl wants a man who snores like a boar.",
			},
			Recall = "Still under my parents' roof, {Sir}. {N.Mother} is still asking the matchmaker.",
		},
		{
			Gender = "Female",
			Tags = { "Unmarried", "Parents", "Father", "Mother" },
			Lines = {
				"Not married yet, {Sir}. I live with my father {N.Father} and my mother {N.Mother}.",
				"Mother asks the matchmaker every Bon. Father says no man wants a wife with a tongue like mine.",
			},
			Recall = "Still under my parents' roof, {Sir}. {N.Mother} is still asking the matchmaker.",
		},
		{
			Tags = { "Married", "NewBaby" },
			Lines = {
				"We had a son this spring, {Sir}! The first after two that did not live.",
				"{N.Spouse} barely lets him out of {N.Spouse.His} sight. I wake every night just to hear him breathe.",
			},
			Recall = "The baby is still well, {Sir}. {N.Spouse} barely sleeps, and neither do I.",
		},
		{
			Tags = { "Married", "Childless" },
			Lines = {
				"It is {N.Spouse} and me, {Sir}. Eleven years married and no child.",
				"We go to the Kannon hall every month with an offering. {N.Spouse} tells everyone the fault is {N.Spouse.His}.",
			},
			Recall = "Just {N.Spouse} and me, {Sir}. Still praying at the Kannon hall.",
		},
		{
			Tags = { "Unmarried", "Mother" },
			Lines = {
				"I look after my mother, {N.Mother}. Her eyes are going, so I am her eyes now.",
				"She still knows every hen by its voice, though. She scolds me when one goes missing.",
			},
			Recall = "As I told you, {Sir}, my mother {N.Mother} and me. She hears more than she sees.",
		},
		{
			Gender = "Male",
			Tags = { "Married", "Son", "Parents", "Father", "Mother" },
			Lines = {
				"Three generations under one roof, {Sir}. My father {N.Father}, my mother, my wife, our son {N.Son}.",
				"{N.Mother} and {N.Spouse} have argued over the rice pot for twelve years. Neither has won.",
			},
			Recall = "Our house is crowded, {Sir}. {N.Mother} and {N.Spouse} still fight over the pot.",
		},
		{
			Gender = "Male",
			Tags = { "Widowed", "Son" },
			Lines = {
				"I raise my son {N.Son} alone, {Sir}. His mother died bearing him.",
				"He asks about her sometimes. I tell him she sang while she planted. That much is true.",
			},
			Recall = "It is only {N.Son} and me, {Sir}, as it has been since he was born.",
		},
		{
			Tags = { "Unmarried", "Brother" },
			Lines = {
				"My brother {N.Brother} and I share a house, {Sir}. Our parents went in the same famine year.",
				"He cooks, I mend. We quarrel like an old married couple, the neighbours say.",
			},
			Recall = "Just {N.Brother} and me in the house, {Sir}. Still quarrelling over chores.",
		},
		{
			Tags = { "Married", "Daughter" },
			Lines = {
				"My {N.SpouseWord} and I have one daughter, {N.Daughter}. She is in service at a merchant house in town.",
				"She sends a letter at New Year. {N.Spouse} cannot read, so I read it to {N.Spouse.Him} three times over.",
			},
			Recall = "{N.Daughter} is still in service in town, {Sir}. We wait for her New Year letter.",
		},
		{
			Gender = "Male",
			Tags = { "Married", "Parents", "Father", "Mother" },
			Lines = {
				"I married into my wife's family, {Sir}. Took their name, as the second son of nobody does.",
				"{N.Father} has never let me forget it. {N.Spouse} says he will soften when we give him a grandson.",
			},
			Recall = "I am the adopted son-in-law, {Sir}. {N.Father} still watches me like a hawk.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Parents", "Father", "Mother" },
			Lines = {
				"My husband {N.Spouse} married into our house and took our name, {Sir}. Father had no sons.",
				"{N.Father} treats him like a hired hand. {N.Spouse} bears it better than I would.",
			},
			Recall = "{N.Father} still works {N.Spouse} like a hired hand, {Sir}. He bears it.",
		},
		{
			Gender = "Male",
			Tags = { "Unmarried", "Sister" },
			Lines = {
				"My sister {N.Sister} keeps house for me, {Sir}. Her husband died at sea, so she came home.",
				"She says I am the second husband she must feed. She is not wrong.",
			},
			Recall = "{N.Sister} still runs my house, {Sir}. I only live in it.",
		},
		{
			Tags = { "Married", "Son", "Daughter", "Brother" },
			Lines = {
				"Five children, {Sir}, and my brother {N.Brother} eats with us too. The pot is never full.",
				"The eldest, {N.Son}, already does a grown man's work. {N.Daughter} minds the little ones.",
			},
			Recall = "Five children and my brother at the table, {Sir}. The pot is never full.",
		},
		{
			Tags = { "Married", "Son", "Pilgrim" },
			Lines = {
				"My son {N.Son} left on the Ise pilgrimage with the village group, {Sir}. Two months now.",
				"{N.Spouse} sets a bowl out for him every night. I say the road to Ise is long.",
			},
			Recall = "{N.Son} is still on the road to Ise, {Sir}. {N.Spouse} still sets his bowl.",
		},
		{
			Gender = "Male",
			Tags = { "Married", "Father" },
			Lines = {
				"My father {N.Father} has not left his bed since the frost, {Sir}. His legs went first.",
				"{N.Spouse} feeds him with a spoon. He apologizes to her every time. It breaks my heart.",
			},
			Recall = "Father is still abed, {Sir}. {N.Spouse} tends him like her own.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Father" },
			Lines = {
				"{N.Spouse}'s father has not left his bed since the frost, {Sir}. I feed him with a spoon.",
				"He apologizes to me every time. {N.Spouse} cannot bear to watch, so it falls to me.",
			},
			Recall = "My husband's father is still abed, {Sir}. I tend him like my own.",
		},
		{
			Gender = "Male",
			Tags = { "Unmarried" },
			Lines = {
				"I had a wife once, {Sir}. She went back to her parents' village with a letter of divorce.",
				"Three and a half lines, that is all it takes. I wrote them myself. Best not to ask more.",
			},
			Recall = "I live alone since my wife went home, {Sir}. That is all.",
		},
		{
			Gender = "Female",
			Tags = { "Unmarried", "Parents", "Father", "Mother" },
			Lines = {
				"I was married once, {Sir}, over the pass. My husband wrote three and a half lines and sent me home.",
				"Now I live with {N.Father} and {N.Mother} again. Mother says it was the mother-in-law. It was.",
			},
			Recall = "Back under my parents' roof, {Sir}, with my letter of divorce. Best not to ask more.",
		},
		{
			Tags = { "Unmarried" },
			Lines = {
				"No one at home, {Sir}. I was a foundling at the temple gate. {Priest} raised me on gruel.",
				"The whole village is my family, I suppose. That means everyone feels free to scold me.",
			},
			Recall = "As I said, {Sir}, the temple raised me. The village is my family.",
		},
		{
			Tags = { "Married", "Son", "NewBaby" },
			Lines = {
				"Twins, {Sir}! Born at the new moon. The old women say it is bad luck, but look at them.",
				"{N.Spouse} and I have our hands full, and our older boy {N.Son} rocks the cradle when we sleep.",
			},
			Recall = "The twins are well, {Sir}, whatever the old women say.",
		},
		{
			Role = Guard,
			Tags = { "Unmarried", "Mother" },
			Lines = {
				"I sleep at the guardhouse, {Sir}. My mother {N.Mother} lives in Kyoto.",
				"My stipend goes half to her. A guard does not need much. Rice, a straw mat, and his duty.",
			},
			Recall = "My mother is in Kyoto, {Sir}. Half my stipend goes to her.",
		},
		{
			Role = Guard,
			Tags = { "Married", "Son" },
			Lines = {
				"My wife and son live by the east gate, {Sir}. {N.Son} practices with a wooden sword every dawn.",
				"He wants to serve in the Doshin like his father. {N.Spouse} wants him to be a clerk. She is wiser.",
			},
			Recall = "My boy {N.Son} still swings his wooden sword, {Sir}. {N.Spouse} still frowns at it.",
		},
		{
			Role = Guard,
			Tags = { "Widowed", "Daughter" },
			Lines = {
				"My wife is gone, {Sir}. My daughter {N.Daughter} keeps my house while I keep the road.",
				"She is of age. I must find her a good match before I find my grave.",
			},
			Recall = "Only {N.Daughter} at home, {Sir}. I must see her married.",
		},
		{
			Gender = "Male",
			Tags = { "Unmarried", "Brother", "Parents", "Father", "Mother" },
			Lines = {
				"I am the second son, {Sir}. My elder brother {N.Brother} will have the house and the land.",
				"I live under his roof by his kindness. A second son is a spare sandal, they say.",
			},
			Recall = "As the second son, {Sir}, I live by {N.Brother}'s kindness.",
		},
		{
			Gender = "Male",
			Tags = { "Married", "Expecting" },
			Lines = {
				"{N.Spouse} is with child, {Sir}. Due before the first snow, the midwife says.",
				"I have already carved a little Inari charm for the cradle. Too early, she tells me.",
			},
			Recall = "{N.Spouse}'s time is near, {Sir}. The charm is ready, at least.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Expecting" },
			Lines = {
				"I am with child, {Sir}. Due before the first snow, the midwife says.",
				"{N.Spouse} has already carved a little Inari charm for the cradle. Too early, I tell him.",
			},
			Recall = "My time is near, {Sir}. {N.Spouse}'s charm is ready, at least.",
		},
		{
			Tags = { "Married", "Daughter" },
			Lines = {
				"Our daughter {N.Daughter} is to be married after the harvest, {Sir}! A cooper's son upriver.",
				"The bridal kimono has taken a year of sewing. The sake has taken a year of saving.",
			},
			Recall = "{N.Daughter} marries after the harvest, {Sir}. The kimono is nearly done.",
		},
		{
			Tags = { "Married", "Sister" },
			Lines = {
				"My {N.SpouseWord} and I, and my sister {N.Sister}, who never married. She weaves for the whole street.",
				"{N.Spouse} and {N.Sister} get along better than either of them gets along with me.",
			},
			Recall = "{N.Spouse} and {N.Sister} still plot against me, {Sir}, in the kindest way.",
		},
		{
			Tags = { "Married", "Son" },
			Lines = {
				"My son {N.Son} is married now, {Sir}, and his wife has given us a grandson.",
				"{N.Spouse} spoils the child shamelessly. I pretend to disapprove, then carry him on my back.",
			},
			Recall = "My grandson grows fat, {Sir}. {N.Spouse} sees to that.",
		},
		{
			Gender = "Female",
			Tags = { "Widowed", "Son" },
			Lines = {
				"My husband died three winters ago, {Sir}. I kept on at {N.Workplace} so {N.Son} would not go hungry.",
				"The men said a widow could not do it alone. I do it alone, and they still say it.",
			},
			Recall = "Still working for two since my husband died, {Sir}. {N.Son} grows tall.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Son", "Daughter", "Away" },
			Lines = {
				"My husband {N.Spouse} carries loads on the highway, {Sir}. He is home ten days a season, if that.",
				"I keep the house, the field and the children, {N.Son} and {N.Daughter}. He keeps the road.",
			},
			Recall = "{N.Spouse} is still out on the highway, {Sir}. I keep everything else.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Son", "InLaws" },
			Lines = {
				"I married into {N.Spouse}'s house four years ago, {Sir}. His mother still calls me the new bride.",
				"She counts the pickles I use and the hours I sleep. When {N.Son} was born, she smiled. Once.",
			},
			Recall = "My mother-in-law still counts my pickles, {Sir}. I am still the new bride.",
		},
		{
			Gender = "Female",
			Tags = { "Unmarried", "Parents", "Father", "Mother" },
			Lines = {
				"I never married, {Sir}. Someone had to care for my father {N.Father} and my mother {N.Mother}.",
				"My sisters married away, one by one. I stayed. Now the matchmakers have stopped asking.",
			},
			Recall = "Still caring for {N.Father} and {N.Mother}, {Sir}. The matchmakers have stopped asking.",
		},
		{
			Gender = "Female",
			Tags = { "Widowed", "Daughter" },
			Lines = {
				"The river took my husband in the flood year, {Sir}. They never found him.",
				"{N.Daughter} and I set out his bowl at Bon anyway. A soul needs a place to come home to.",
			},
			Recall = "{N.Daughter} and I still set his bowl at Bon, {Sir}.",
		},
		{
			Gender = "Female",
			Tags = { "Married" },
			Lines = {
				"I came from a village over the pass to marry {N.Spouse}, {Sir}. I had seen him once, at the betrothal.",
				"He is kind. He snores. I miss my mother's cooking more than I can say.",
			},
			Recall = "{N.Spouse} is still kind, {Sir}, and still snores. I still miss home.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Son", "Daughter", "NewBaby" },
			Lines = {
				"Six children, {Sir}, the newest born at the equinox. {N.Son} is the eldest, {N.Daughter} my right hand.",
				"{N.Spouse} says six is a blessing from the gods. {N.Spouse} does not do the washing.",
			},
			Recall = "Six children, {Sir}. {N.Spouse} still calls it a blessing, and I still wash.",
		},
		{
			Gender = "Female",
			Tags = { "Unmarried", "Brother" },
			Lines = {
				"I keep house for my brother {N.Brother}, {Sir}. Our parents are gone, and he has no wife yet.",
				"He says he will find me a husband. I say I will find him a wife first. We shall see who wins.",
			},
			Recall = "{N.Brother} and I still race to marry each other off, {Sir}.",
		},
		{
			Gender = "Female",
			Tags = { "Unmarried", "Mother" },
			Lines = {
				"I was in service at a samurai house in Kyoto for seven years, {Sir}.",
				"Now I am home with my mother {N.Mother}. She says I came back with fine manners and no husband.",
			},
			Recall = "Fine manners and no husband, {Sir}, as {N.Mother} likes to say.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Childless", "InLaws" },
			Lines = {
				"Nine years married to {N.Spouse}, {Sir}, and no child. His mother no longer speaks to me at meals.",
				"{N.Spouse} says he will adopt his cousin's boy before he sends me away. I believe him. Most days.",
			},
			Recall = "Still no child, {Sir}, and still silence at meals. {N.Spouse} stands by me.",
		},
		{
			Gender = "Female",
			Tags = { "Widowed", "Son", "InLaws" },
			Lines = {
				"My husband is dead, but I stayed in his house, {Sir}, with his old mother and our boy {N.Son}.",
				"Some widows go home to their parents. I could not take {N.Son} from his father's grave.",
			},
			Recall = "I am still in my husband's house, {Sir}, with his mother and {N.Son}.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Daughter" },
			Lines = {
				"My daughter {N.Daughter} married into a house upriver, {Sir}. I am a grandmother three times over.",
				"{N.Spouse} and I have the house to ourselves again. It is too quiet. I talk to the hens.",
			},
			Recall = "The house is still too quiet, {Sir}. The hens hear all my news.",
		},
		{
			Gender = "Female",
			Tags = { "Married", "Son", "Away" },
			Lines = {
				"{N.Spouse} went to Kyoto for the winter, {Sir}, to stoke the fires at a bathhouse. Many men go.",
				"He sends money at New Year. {N.Son} asks every day when Father comes home.",
			},
			Recall = "{N.Spouse} is still in Kyoto, {Sir}. {N.Son} still asks every day.",
		},
	},

	Worry = {
		{
			Needs = { "Daughter" },
			Hook = "Medicine",
			Lines = {
				"{N.Daughter} has had a fever for four days, {Sir}. She does not even want rice gruel.",
				"{Doctor} has a powder for it, but he asks more than I earn in a month.",
			},
			Recall = "{N.Daughter}'s fever has not broken, {Sir}. I still cannot pay {Doctor}.",
		},
		{
			Needs = { "Son" },
			Hook = "Medicine",
			Lines = {
				"{N.Son} coughs all night, {Sir}. A deep cough, from the chest. I have heard that cough before.",
				"{Doctor} would know what to give him. If only medicine grew in the paddies like weeds.",
			},
			Recall = "{N.Son} still coughs at night, {Sir}. I would give anything for medicine.",
		},
		{
			Needs = { "Mother" },
			Hook = "Medicine",
			Lines = {
				"My mother's joints swell when the rain comes, {Sir}. Some nights she cannot hold her bowl.",
				"There is a salve {Doctor} makes from mugwort. She says it is a waste of money on an old woman.",
			},
			Recall = "Mother's hands are bad again, {Sir}. She still refuses the salve.",
		},
		{
			Needs = { "Father" },
			Hook = "Medicine",
			Lines = {
				"Father's sores are getting worse from lying in bed, {Sir}. He hides the pain from us.",
				"{Doctor} has an ointment. I have sold the good kettle already. There is little left to sell.",
			},
			Recall = "Father's sores have not healed, {Sir}. The ointment costs too much.",
		},
		{
			Gender = "Male",
			Needs = { "NewBaby", "Married" },
			Hook = "Medicine",
			Lines = {
				"The baby will not feed, {Sir}, and {N.Spouse} has grown so thin since the birth.",
				"The midwife says a tonic from {Doctor} would bring her milk back. I count the coins every night.",
			},
			Recall = "The baby still feeds poorly, {Sir}. I pray for that tonic.",
		},
		{
			Gender = "Female",
			Needs = { "NewBaby", "Married" },
			Hook = "Medicine",
			Lines = {
				"The baby will not feed, {Sir}, and my milk has dried since the birth.",
				"The midwife says a tonic from {Doctor} would bring it back. {N.Spouse} counts the coins every night.",
			},
			Recall = "The baby still feeds poorly, {Sir}. I pray for that tonic.",
		},
		{
			Hook = "Fox",
			Lines = {
				"Something takes my hens, {Sir}. One each night, and no feathers left behind.",
				"My neighbour says it is an Inari fox, angry that we stopped leaving fried tofu at the shrine.",
			},
			Recall = "Another hen gone, {Sir}. The fox is still at it.",
		},
		{
			Needs = { "Married" },
			Hook = "Fox",
			Lines = {
				"{N.Spouse} laughs in {N.Spouse.His} sleep, {Sir}. Not {N.Spouse.His} own laugh. High, like a vixen barking.",
				"{Priest} says {N.Spouse.He} may be fox-possessed. He says it softly, as if the fox might hear.",
			},
			Recall = "{N.Spouse} still laughs in the night, {Sir}. Not {N.Spouse.His} own laugh.",
		},
		{
			Role = Villager,
			Hook = "Fox",
			Lines = {
				"I saw fox fires by the old cedar, {Sir}. Blue lights in a row, like a wedding procession.",
				"Since then my rice seedlings wilt one by one. Someone must calm that fox, and it will not be me.",
			},
			Recall = "The fox fires came back, {Sir}, and my seedlings still wilt.",
		},
		{
			Role = Villager,
			Hook = "Ronin",
			Lines = {
				"The ronin from the camp came to my door, {Sir}. They took two bales and called it a loan.",
				"They will be back. A man with a sword can borrow whatever he likes from a farmer with a hoe.",
			},
			Recall = "The ronin have not repaid their loan, {Sir}. Nor will they.",
		},
		{
			Needs = { "Daughter" },
			Hook = "Ronin",
			Lines = {
				"One of the ronin keeps watching {N.Daughter} at the well, {Sir}. He smiles with half his teeth.",
				"I keep her inside now. But she must fetch water, and I must work.",
			},
			Recall = "That ronin still watches {N.Daughter}, {Sir}. I hardly sleep for it.",
		},
		{
			Role = Villager,
			Hook = "LostItem",
			Lines = {
				"I lost the tax receipt the headman gave me, {Sir}. Wrapped in oiled paper. It must be on the road.",
				"Without it the inspector may say we never paid. Then we pay twice, or worse.",
			},
			Recall = "I still have not found that receipt, {Sir}. The inspector comes soon.",
		},
		{
			Gender = "Male",
			Needs = { "Married" },
			Hook = "LostItem",
			Lines = {
				"I lost {N.Spouse}'s tortoiseshell comb, {Sir}. Her mother's. I borrowed it to sell, then lost my nerve.",
				"Now it is gone, and she has not noticed yet. When she does, I will wish the kappa had me.",
			},
			Recall = "The comb is still lost, {Sir}. {N.Spouse} has not noticed. Yet.",
		},
		{
			Role = Villager,
			Lines = {
				"The rice jar is near empty, {Sir}, and the harvest is two months away.",
				"We eat millet and radish leaves now. The children do not complain, and that is worse.",
			},
			Recall = "The rice jar is still near empty, {Sir}. Millet again tonight.",
		},
		{
			Hook = "Fish",
			Lines = {
				"Father's memorial day is soon, {Sir}. He loved river trout more than anything.",
				"I should offer one at the altar. But the river does not give fish to clumsy hands like mine.",
			},
			Recall = "I still have no trout for Father's altar, {Sir}.",
		},
		{
			Hook = "Wood",
			Lines = {
				"My back gave out hauling wood, {Sir}. And the winter will not wait for my back to heal.",
				"Without firewood the old ones in my house will freeze. I lie awake listening to the wind.",
			},
			Recall = "My back is no better, {Sir}, and the woodpile no bigger.",
		},
		{
			Needs = { "Brother" },
			Lines = {
				"I sent my brother {N.Brother} a letter with the peddler, {Sir}, and no answer has come.",
				"It is about our mother's grave. He must know before the equinox visit.",
			},
			Recall = "Still no answer from {N.Brother}, {Sir}. The equinox is coming.",
		},
		{
			Needs = { "Sister" },
			Lines = {
				"No word from my sister {N.Sister} since the spring, {Sir}. Not even at Bon.",
				"I have a parcel of dried persimmons for her. If someone would take it, I would know she lives.",
			},
			Recall = "Still no word from {N.Sister}, {Sir}. The persimmons wait.",
		},
		{
			Role = Villager,
			Lines = {
				"The yield looks short, {Sir}. If the village falls behind on the nengu, the headman pays first.",
				"Then he comes to us, house by house. We give half our rice already. What is left to give?",
			},
			Recall = "The yield is still short, {Sir}. The nengu is not.",
		},
		{
			Lines = {
				"I owe {Lender} three bales of rice, {Sir}. At year end it becomes four. Then five.",
				"My father borrowed it. Now it is my debt, and someday my son's, if I have one.",
			},
			Recall = "The debt to {Lender} keeps growing, {Sir}. Like a weed you cannot pull.",
		},
		{
			Needs = { "Daughter" },
			Lines = {
				"{Lender} says if I cannot pay by New Year, {N.Daughter} goes into service to pay it off.",
				"Ten years' contract, {Sir}. She would be a woman when she came back. If she came back.",
			},
			Recall = "New Year comes, {Sir}, and with it {Lender}. I think of {N.Daughter} every day.",
		},
		{
			Needs = { "Son" },
			Lines = {
				"{N.Son} wants to go to the ronin camp, {Sir}. He says he will learn the sword and become somebody.",
				"Farmers' sons who carry swords end on a pike at the crossroads. He will not listen.",
			},
			Recall = "{N.Son} still talks of the ronin camp, {Sir}. I hid his straw sandals.",
		},
		{
			Role = Villager,
			Lines = {
				"The two hundred and tenth day is near, {Sir}. Last year the wind took the roof off the storehouse.",
				"If the typhoon comes before the harvest, we lose everything. All we can do is pray.",
			},
			Recall = "The typhoon season is near, {Sir}. I check the sky every morning.",
		},
		{
			Role = Villager,
			Lines = {
				"The harvest inspector comes from the castle soon, {Sir}. He cuts a sample from the best corner.",
				"Then he taxes the whole field as if it all grew like that corner. Nobody dares to argue.",
			},
			Recall = "The inspector comes soon, {Sir}. He always cuts the best corner.",
		},
		{
			Role = Villager,
			Lines = {
				"{Someone} is in my five-family group, {Sir}, and he drinks more than he works.",
				"If he cannot pay his share, all five houses pay for him. If he breaks the law, all five are punished.",
			},
			Recall = "{Someone} is drinking again, {Sir}. His trouble is my trouble.",
		},
		{
			Needs = { "Childless", "Married" },
			Lines = {
				"If we have no child, {Sir}, who will tend our graves? Who will carry the house name?",
				"{N.Spouse} says we could adopt. {N.Spouse.HisCap} pride is softer than mine. I am ashamed of that.",
			},
			Recall = "Still no child, {Sir}. Still no one to carry the name.",
		},
		{
			Gender = "Male",
			Needs = { "Expecting", "Married" },
			Lines = {
				"{N.Spouse}'s last birth nearly killed her, {Sir}. Now she is with child again.",
				"I bought a safe-birth charm from the shrine. I hold it every night like a fool.",
			},
			Recall = "{N.Spouse}'s time is near, {Sir}. I still hold that charm every night.",
		},
		{
			Gender = "Female",
			Needs = { "Expecting", "Married" },
			Lines = {
				"My last birth nearly killed me, {Sir}. Now I am with child again.",
				"{N.Spouse} bought a safe-birth charm from the shrine. I hold it every night and pray to Kannon.",
			},
			Recall = "My time is near, {Sir}. I still hold that charm every night.",
		},
		{
			Needs = { "Widowed" },
			Lines = {
				"A child needs two parents, {Sir}. The neighbours say I should marry again.",
				"But I still set out two bowls some mornings, before I remember.",
			},
			Recall = "The neighbours still say I should remarry, {Sir}.",
		},
		{
			Gender = "Male",
			Needs = { "Unmarried" },
			Lines = {
				"No land, no wife, {Sir}. No matchmaker will knock on a door with nothing behind it.",
				"Some nights I think of the road to Kyoto. Many go. Few write back.",
			},
			Recall = "Still no matchmaker at my door, {Sir}. Kyoto still calls.",
		},
		{
			Role = Villager,
			Lines = {
				"On the highway I brushed a samurai's scabbard with my load, {Sir}. Only brushed it.",
				"He looked at me a long time. Since then I cannot pass a sword without my knees going weak.",
			},
			Recall = "I still dream of that samurai's look, {Sir}. Forgive me if I flinch.",
		},
		{
			Lines = {
				"Someone has been talking to the doshin about me, {Sir}. An informer. I do not know who.",
				"I have done nothing. But in this village, nothing can be made into something.",
			},
			Recall = "The doshin still watches my house, {Sir}. I keep my head low.",
		},
		{
			Needs = { "Son" },
			Lines = {
				"The kappa took a boy at the river bend last summer, {Sir}. Now {N.Son} goes swimming there.",
				"I made him eat a cucumber with his name carved on it and throw it in. He laughed at me.",
			},
			Recall = "{N.Son} still swims at the bend, {Sir}. I watch the water.",
		},
		{
			Needs = { "Brother" },
			Lines = {
				"My brother {N.Brother} plays dice behind the teahouse, {Sir}. He loses, then borrows, then plays more.",
				"If {Lender} comes for his debt, he comes to the family. That means me.",
			},
			Recall = "{N.Brother} is at the dice again, {Sir}. I fear for both of us.",
		},
		{
			Needs = { "Pilgrim", "Son" },
			Lines = {
				"The Ise group should have returned by now, {Sir}. Bandits work the mountain passes.",
				"{N.Son} has never been farther than the market town. What does he know of the world?",
			},
			Recall = "Still no sign of the Ise group, {Sir}. Still no {N.Son}.",
		},
		{
			Role = Guard,
			Lines = {
				"The captain counts every mistake, {Sir}. Three more and my rice stipend is cut by a fifth.",
				"My mother depends on that rice. I cannot afford a single sleepy night.",
			},
			Recall = "The captain is still counting, {Sir}. I keep my eyes open.",
		},
		{
			Role = Guard,
			Hook = "Ronin",
			Lines = {
				"The ronin camp grows by two or three each month, {Sir}. The Doshin does not grow at all.",
				"One night they will come down together, and we will be six men with spears against them.",
			},
			Recall = "More ronin at the camp again, {Sir}. Still six of us.",
		},
		{
			Role = Guard,
			Lines = {
				"On night watch by the river bend I heard splashing where no fish could be, {Sir}.",
				"A guard does not believe in kappa. I tell myself that every night now.",
			},
			Recall = "I heard the splashing again, {Sir}. I do not believe in kappa. I do not.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Hook = "Medicine",
			Lines = {
				"{N.Spouse} has coughed blood since the autumn, {Sir}. I do his work and mine now.",
				"{Doctor} has a decoction for the lungs. I sold my wedding comb, and it was still not enough.",
			},
			Recall = "{N.Spouse} still coughs blood, {Sir}. I still cannot pay {Doctor}.",
		},
		{
			Gender = "Female",
			Needs = { "Away" },
			Lines = {
				"{N.Spouse} is far off on the road, {Sir}, and the cold came early this year.",
				"I sewed him a padded coat. If someone would carry it to the post town, I could sleep again.",
			},
			Recall = "{N.Spouse}'s padded coat still waits by the door, {Sir}.",
		},
		{
			Gender = "Female",
			Hook = "LostItem",
			Lines = {
				"I lost my hairpin on the road, {Sir}. Silver, with a plum blossom. My mother gave it to me.",
				"It is the only fine thing I own. Without it my hair falls loose like a madwoman's.",
			},
			Recall = "My plum blossom hairpin is still lost, {Sir}. I tie my hair with straw.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Hook = "Fox",
			Lines = {
				"A woman I do not know waits by the old cedar at dusk, {Sir}, and calls {N.Spouse} by name.",
				"Her shadow has a tail. {N.Spouse} laughs at me, but he walks home the long way now.",
			},
			Recall = "The fox woman still waits by the cedar, {Sir}. She still calls {N.Spouse}.",
		},
		{
			Gender = "Female",
			Hook = "Ronin",
			Lines = {
				"The ronin call out to me when I pass the camp road, {Sir}. Every day, worse words.",
				"I go round by the paddies now, and the paddies are an hour longer.",
			},
			Recall = "The ronin still call out on the camp road, {Sir}. I go the long way.",
		},
		{
			Gender = "Female",
			Needs = { "Widowed" },
			Lines = {
				"Since my husband died the rice comes in thinner every month, {Sir}.",
				"I eat after the children, and there is little left after the children.",
			},
			Recall = "The rice is still thin, {Sir}. I eat last, and little.",
		},
		{
			Gender = "Female",
			Needs = { "Widowed" },
			Hook = "Wood",
			Lines = {
				"With my husband gone there is no one to haul wood, {Sir}. I gather dead branches by the shrine.",
				"{Priest} pretends not to see. But a few sticks will not last the winter.",
			},
			Recall = "Still only dead branches for the hearth, {Sir}. The winter is long.",
		},
		{
			Gender = "Female",
			Needs = { "Widowed" },
			Hook = "Fish",
			Lines = {
				"My husband's memorial day is soon, {Sir}. He loved grilled sweetfish more than sake.",
				"I should offer one at the altar, but no fisherman sells to a widow on credit.",
			},
			Recall = "Still no sweetfish for my husband's altar, {Sir}.",
		},
		{
			Gender = "Female",
			Needs = { "InLaws" },
			Lines = {
				"My mother-in-law found my savings jar, {Sir}. A wife's coins belong to the house, she says.",
				"It was for my mother's gravestone. Now I must start again, one Tetsu at a time.",
			},
			Recall = "My savings jar is empty again, {Sir}. One Tetsu at a time.",
		},
		{
			Gender = "Female",
			Needs = { "Unmarried" },
			Lines = {
				"I am past twenty-five, {Sir}. The matchmaker brings me widowers with five children now.",
				"I am told to be grateful. I would rather stay as I am than raise another woman's brood.",
			},
			Recall = "Another widower from the matchmaker, {Sir}. I said no again.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Lines = {
				"{N.Spouse} drinks at the teahouse until the lanterns go out, {Sir}.",
				"Sober he is gentle. With sake he shouts at the walls. I hide the house coins in the rice jar.",
			},
			Recall = "{N.Spouse} was at the teahouse again last night, {Sir}. The coins stay hidden.",
		},
		{
			Gender = "Female",
			Lines = {
				"Lamp oil costs dear, {Sir}, so I sew by the hearth fire after dark. My eyes are going.",
				"Some nights I thread the needle by feel. One day I will not find the eye at all.",
			},
			Recall = "My eyes are no better, {Sir}. I thread by feel now.",
		},
	},

	Secret = {
		{
			Role = Villager,
			Lines = {
				"Behind the bamboo there is a little paddy, {Sir}. It is not on the survey register.",
				"No tax on it. It feeds us through the hungry months. If the inspector knew, I would be finished.",
			},
			Recall = "You remember the paddy behind the bamboo, {Sir}. Please, not a word.",
		},
		{
			Lines = {
				"I borrowed from {Lender} under {Someone}'s seal, {Sir}. I took it while he was drunk.",
				"I mean to pay it back before anyone learns. I swear I do.",
			},
			Recall = "That loan under {Someone}'s seal, {Sir}. I will pay it. I will.",
		},
		{
			Role = Villager,
			Lines = {
				"In the famine year I took rice from the village storehouse, {Sir}. Two measures, at night.",
				"{Headman} blamed the rats and had the walls plastered. I helped plaster them.",
			},
			Recall = "The storehouse rice, {Sir}. Let the rats keep the blame.",
		},
		{
			Gender = "Male",
			Needs = { "Married" },
			Lines = {
				"I meet {Woman} at the shrine of the mountain god, {Sir}. After dark, when {N.Spouse} sleeps.",
				"If her husband learns, there will be blood. If {N.Spouse} learns, worse than blood.",
			},
			Recall = "The shrine at night, {Sir}. You know. Please forget that you know.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Lines = {
				"I meet {Someone} at the shrine of the mountain god, {Sir}. After dark, when {N.Spouse} sleeps.",
				"If {N.Spouse} learns, the law lets him cut us both down. Some nights I think it would be worth it.",
			},
			Recall = "The shrine at night, {Sir}. You know. Please forget that you know.",
		},
		{
			Needs = { "Brother" },
			Lines = {
				"My brother {N.Brother} is not away working, {Sir}. He is one of the ronin up at the camp.",
				"He served a lord who fell. I bring him rice when no one sees. If the Doshin learns, they hang us both.",
			},
			Recall = "{N.Brother} is still up at the camp, {Sir}. I still bring him rice.",
		},
		{
			Role = Villager,
			Lines = {
				"The doshin pays me a few Tetsu to tell him who says what at the teahouse, {Sir}.",
				"I tell him small things. Never anything that would hang someone. Mostly.",
			},
			Recall = "The doshin and his few Tetsu, {Sir}. Keep that between us.",
		},
		{
			Gender = "Male",
			Needs = { "Married", "Son" },
			Lines = {
				"{N.Son} has his mother's face, {Sir}. Not mine. I worked a year in Kyoto when he was made.",
				"I love him all the same. But I count the months sometimes, and I hate myself for counting.",
			},
			Recall = "{N.Son} is my son, {Sir}. Whatever the months say.",
		},
		{
			Gender = "Female",
			Needs = { "Married", "Son" },
			Lines = {
				"{N.Spouse} was away at the post town the spring {N.Son} was made, {Sir}. He never counts the months.",
				"The boy's true father passed through with a peddler's pack. I pray he never passes again.",
			},
			Recall = "{N.Son} is {N.Spouse}'s son, {Sir}. That is all anyone needs to know.",
		},
		{
			Job = { "sake brewer" },
			Lines = {
				"The sake we send to the magistrate's house, {Sir}, I water it by a tenth.",
				"The difference goes to the teahouse, and the teahouse pays well. Nobody at the castle has noticed.",
			},
			Recall = "The magistrate's sake, {Sir}. One tenth. Nobody has noticed.",
		},
		{
			Job = { "fisherman", "ferryman" },
			Lines = {
				"The deep pool below the falls is the lord's, {Sir}. No net may touch it.",
				"I fish it at night with no lantern. That is where the fat carp come from.",
			},
			Recall = "The lord's pool, {Sir}. The carp are still fat.",
		},
		{
			Job = { "woodcutter", "charcoal burner", "carpenter" },
			Lines = {
				"The best cedar grows on the closed mountain, {Sir}, the lord's own forest.",
				"I cut there. One tree a month, and I cover the stump with moss. A head for a tree, the law says.",
			},
			Recall = "The closed mountain, {Sir}. The moss still covers the stumps.",
		},
		{
			Lines = {
				"I was born in another domain, {Sir}. I ran from my village the year the tax went to six parts.",
				"I came here with a borrowed name. If they send me back, they will make an example of me.",
			},
			Recall = "My borrowed name, {Sir}. It is the only one I have now.",
		},
		{
			Lines = {
				"There is a Kannon statue in my house, {Sir}. If you turn it over, there is a cross on the back.",
				"My grandmother was a Christian. I do not know the prayers. I only cannot throw it away.",
			},
			Recall = "The Kannon with the cross, {Sir}. Do not tell anyone. They burn people for less.",
		},
		{
			Gender = "Male",
			Lines = {
				"I owe {Someone} forty Tetsu from dice, {Sir}. My family thinks I go to the temple to study.",
				"I have not opened a book since I was ten.",
			},
			Recall = "My temple study, {Sir}. You know where I really go.",
		},
		{
			Role = Villager,
			Lines = {
				"The night the granary burned, {Sir}, I saw the headman's son run out with a torch.",
				"They hanged a tramp for it. I said nothing. What is a farmer's word against the headman's?",
			},
			Recall = "The granary fire, {Sir}. I still see that torch.",
		},
		{
			Lines = {
				"I took coins from the temple offering box once, {Sir}. Three Tetsu, in the hungry winter.",
				"I put back six since then. {Priest} says the box is blessed. I think it is just patient.",
			},
			Recall = "The offering box, {Sir}. I have put back six since then.",
		},
		{
			Role = Villager,
			Lines = {
				"If the harvest fails again, {Sir}, I will take my family and leave by night. Over the pass.",
				"I have a bundle hidden under the floor. Absconding is a crime, I know. So is starving.",
			},
			Recall = "My bundle is still under the floor, {Sir}. Just in case.",
		},
		{
			Role = Villager,
			Gender = "Male",
			Lines = {
				"I signed the umbrella petition, {Sir}. Names in a circle, so no one is the leader.",
				"It asks the lord to lower the nengu. If it fails, every name in that circle may be punished.",
			},
			Recall = "My name is in that circle, {Sir}. Remember, no one is the leader.",
		},
		{
			Job = { "blacksmith" },
			Lines = {
				"The ronin bring me their blades to sharpen, {Sir}. At night, through the back.",
				"They pay well. The Doshin would call it arming bandits. I call it feeding my children.",
			},
			Recall = "The ronin blades, {Sir}. Through the back, at night.",
		},
		{
			Job = { "peddler", "porter" },
			Lines = {
				"I carry letters in my pack, {Sir}, sewn into the lining. For the ronin, to men in other villages.",
				"I do not read them. I would rather not know what is in them.",
			},
			Recall = "The letters in the lining, {Sir}. I still do not read them.",
		},
		{
			Job = { "ferryman" },
			Lines = {
				"Some travelers have no pass, {Sir}. For a price I take them across downstream, around the barrier.",
				"Breaking the barrier is death for them and for me. But a mother with a sick child, how do I say no?",
			},
			Recall = "The crossing downstream, {Sir}. Not a word to the Doshin.",
		},
		{
			Lines = {
				"I found a dead traveler in the ditch last autumn, {Sir}. No mark on him. He had a full purse.",
				"I buried him and kept the purse. I should have told the magistrate. I know that.",
			},
			Recall = "The traveler in the ditch, {Sir}. I light incense for him still.",
		},
		{
			Job = { "tofu maker", "cook" },
			Lines = {
				"The ronin camp buys from me, {Sir}. Every third day, at the back door.",
				"The Doshin says nobody may feed them. But their coin is good and their swords are sharp.",
			},
			Recall = "The back door, every third day, {Sir}. You understand.",
		},
		{
			Lines = {
				"My father was beheaded for theft in another province, {Sir}. Here they think he died of fever.",
				"If it came out, no one would marry into my house. Ever.",
			},
			Recall = "My father died of fever, {Sir}. That is what we say.",
		},
		{
			Needs = { "Daughter" },
			Lines = {
				"{N.Daughter} is not a maid in a merchant house, {Sir}. Her contract was sold to the pleasure quarter.",
				"We tell everyone she sweeps floors for a rice dealer. The letters I read aloud, I write myself.",
			},
			Recall = "{N.Daughter} sweeps floors for a rice dealer, {Sir}. That is what we say.",
		},
		{
			Role = Guard,
			Lines = {
				"The dice house behind the teahouse pays the Doshin to look away, {Sir}. I take my share.",
				"Everyone in the Doshin does. The captain too. The one who refuses is the one who gets watched.",
			},
			Recall = "The dice house, {Sir}. Everyone takes a share.",
		},
		{
			Role = Guard,
			Lines = {
				"Last winter I caught a thief in the storehouse, {Sir}. He was my cousin. I let him run.",
				"I wrote that the thief escaped in the snow. The captain praised my honesty.",
			},
			Recall = "The thief in the snow, {Sir}. I still have the report.",
		},
		{
			Role = Guard,
			Nature = Shy,
			Lines = {
				"I have never drawn my sword in earnest, {Sir}. Blood makes me faint. I fainted at a pig slaughter.",
				"If a real fight comes, the others will see what I am.",
			},
			Recall = "My sword stays sheathed, {Sir}. Please never tell the Doshin why.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Lines = {
				"I keep coins sewn into the hem of my sleeping robe, {Sir}. Every Tetsu I can spare from the market.",
				"{N.Spouse} does not know. If he ever sends me home, I will not go home with empty hands.",
			},
			Recall = "The coins in my hem, {Sir}. A little heavier each month.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Lines = {
				"If things grow worse at home, {Sir}, I will run to the temple at Kamakura. Tokeiji takes such wives.",
				"Three years serving the nuns, and a husband must let you go. I know every step of the road.",
			},
			Recall = "The road to Kamakura, {Sir}. I still know every step.",
		},
		{
			Gender = "Female",
			Needs = { "Unmarried" },
			Lines = {
				"I have a sweetheart, {Sir}. {Someone}'s younger son. We meet behind the mill on Bon nights.",
				"A younger son with no land. My family would sooner see me shave my head as a nun.",
			},
			Recall = "Behind the mill on Bon nights, {Sir}. Not a word, I beg you.",
		},
		{
			Gender = "Female",
			Lines = {
				"I can read and write better than {Headman}, {Sir}. I write letters for half the wives in {Village}.",
				"If the men knew who wrote their wives' letters, they would read them more closely.",
			},
			Recall = "The wives' letters, {Sir}. Let the men think a monk writes them.",
		},
		{
			Gender = "Female",
			Lines = {
				"One of the ronin at the camp was promised to me, {Sir}, before his lord fell. I mend his clothes still.",
				"{Woman} carries them up with her washing. If my family knew, they would lock me in the storehouse.",
			},
			Recall = "The mending for the camp, {Sir}. {Woman} still carries it up.",
		},
		{
			Gender = "Female",
			Needs = { "Married" },
			Lines = {
				"I put a love charm from the Inari priestess in {N.Spouse}'s miso, {Sir}. Every day, for a year.",
				"It may be working. Or he may just like the miso.",
			},
			Recall = "The charm in the miso, {Sir}. He still asks for a second bowl.",
		},
		{
			Gender = "Female",
			Needs = { "InLaws" },
			Lines = {
				"When my mother-in-law scolds me, {Sir}, I salt her soup a little more. Only a little.",
				"She says her tongue is going with her age. I agree with her, very politely.",
			},
			Recall = "Her soup is a little saltier today, {Sir}. She scolded me this morning.",
		},
		{
			Gender = "Female",
			Needs = { "Widowed" },
			Lines = {
				"My husband's debts died with him, {Sir}, or so I told {Lender}. I burned his receipts that night.",
				"{Lender} has no paper to show. He knows it. I know it. We smile at each other on the road.",
			},
			Recall = "The burned receipts, {Sir}. {Lender} and I still smile on the road.",
		},
	},

	Opinions = {
		Headman = {
			{
				Lines = { "{Headman} carries the whole village on his back, {Sir}. When the tax is short, he pays first." },
				Recall = "As I said, {Sir}, {Headman} carries us all.",
			},
			{
				Role = Villager,
				Lines = {
					"{Headman}? His storehouse is always full, {Sir}, even in years when ours are empty.",
					"He shares the burden of the nengu, they say. I have never seen his share.",
				},
				Recall = "{Headman}'s storehouse is still full, {Sir}. Funny, that.",
			},
			{
				Role = Villager,
				Lines = { "{Headman} settled my boundary dispute fairly, {Sir}. I lost, but fairly. I can live with that." },
				Recall = "{Headman} was fair to me, {Sir}, even when I lost.",
			},
			{
				Nature = { "Gossip" },
				Lines = {
					"{Headman} visits the widow by the mill rather often, {Sir}. To discuss her tax, he says.",
					"Her tax must be very complicated.",
				},
				Recall = "{Headman}'s tax visits to the mill, {Sir}. Very complicated.",
			},
			{
				Role = Villager,
				Nature = Shy,
				Lines = { "I would never say a word against {Headman}, {Sir}. Never. He decides whose field floods first." },
				Recall = "Not a word against {Headman}, {Sir}. You understand.",
			},
			{
				Nature = Bold,
				Lines = {
					"{Headman} bows to the magistrate so low his nose scrapes the mats, {Sir}.",
					"Then he comes home and wants us to bow even lower to him.",
				},
				Recall = "{Headman} bows down and is bowed to, {Sir}. That is his whole art.",
			},
			{
				Role = Guard,
				Lines = { "{Headman} keeps the village registers in order, {Sir}. That makes the Doshin's work easier." },
				Recall = "{Headman}'s registers are in order, {Sir}. Good for the Doshin.",
			},
		},
		Priest = {
			{
				Lines = { "{Priest} taught me my letters at the temple school, {Sir}. And whacked my hand when I slept." },
				Recall = "{Priest} taught me to read, {Sir}, one whack at a time.",
			},
			{
				Lines = {
					"{Priest} sits with the dying at any hour, {Sir}. He walked through snow for my grandmother.",
				},
				Recall = "{Priest} came through the snow for us, {Sir}. I do not forget that.",
			},
			{
				Lines = {
					"{Priest} asks a donation for every funeral, every memorial, every name for the dead, {Sir}.",
					"Even the dead are in debt in this village.",
				},
				Recall = "Even the dead pay {Priest}, {Sir}.",
			},
			{
				Nature = { "Gossip" },
				Lines = { "{Priest} drinks sake with {Okami} after the evening bell, {Sir}. Medicine for the soul, he says." },
				Recall = "{Priest}'s soul medicine at the teahouse, {Sir}. Every evening.",
			},
			{
				Nature = { "Stoic", "Meek" },
				Lines = { "{Priest} says suffering passes like clouds, {Sir}. I find that a comfort on hard days." },
				Recall = "Clouds pass, {Sir}, as {Priest} says.",
			},
			{
				Role = Guard,
				Lines = {
					"{Priest} keeps the temple registers, {Sir}. Every soul here must be on them, to prove no Christians.",
					"He is careful. I respect a careful man.",
				},
				Recall = "{Priest}'s registers are careful, {Sir}. As they must be.",
			},
		},
		Doctor = {
			{
				Lines = { "{Doctor} set my broken arm, {Sir}, and asked only a basket of eggs. A good man." },
				Recall = "{Doctor} took only eggs for my arm, {Sir}.",
			},
			{
				Lines = {
					"{Doctor} learned medicine from Dutch books in Nagasaki, {Sir}. Or so he claims.",
					"His powders taste like ash and cost like silver.",
				},
				Recall = "{Doctor}'s powders, {Sir}. Ash that costs silver.",
			},
			{
				Lines = { "When {Doctor} shakes his head, {Sir}, you send for {Priest}. That is how we know." },
				Recall = "When {Doctor} shakes his head, {Sir}, we call {Priest}.",
			},
			{
				Nature = { "Gossip" },
				Lines = { "{Doctor} treats the headman first and the rest of us when he remembers, {Sir}." },
				Recall = "{Doctor} still treats the headman first, {Sir}.",
			},
			{
				Nature = Shy,
				Lines = { "{Doctor}'s needles frighten me more than ronin, {Sir}. I would rather keep my fever." },
				Recall = "I still fear {Doctor}'s needles, {Sir}.",
			},
			{
				Role = Guard,
				Lines = { "{Doctor} stitches up the Doshin without asking how we got hurt, {Sir}. A wise man." },
				Recall = "{Doctor} stitches and asks nothing, {Sir}. Wise.",
			},
		},
		Magistrate = {
			{
				Role = Villager,
				Lines = { "{Magistrate} rides through twice a year, {Sir}. We sweep the road, and he does not look at us." },
				Recall = "{Magistrate} does not look at us, {Sir}. That is the best kind of visit.",
			},
			{
				Lines = {
					"{Magistrate} raised the tax by a tenth after the flood, {Sir}. To repair the dikes, he said.",
					"The dikes are as broken as they were.",
				},
				Recall = "The dike tax, {Sir}. The dikes are still broken.",
			},
			{
				Lines = { "{Magistrate} hanged the bandits on the pass last year, {Sir}. Since then the road is safer." },
				Recall = "The road is safer since {Magistrate}'s hangings, {Sir}.",
			},
			{
				Nature = Shy,
				Lines = { "I do not speak of {Magistrate}, {Sir}. Even the wind carries words to the castle." },
				Recall = "The wind carries words, {Sir}. I said nothing.",
			},
			{
				Role = Villager,
				Nature = Bold,
				Lines = { "{Magistrate} has never planted a seedling, {Sir}, yet he knows exactly how much our rice is worth." },
				Recall = "{Magistrate} counts rice he never planted, {Sir}.",
			},
			{
				Role = Guard,
				Lines = { "{Magistrate} is the lord's hand here, {Sir}. The Doshin answers to him, and I do not question it." },
				Recall = "The Doshin answers to {Magistrate}, {Sir}. That is all.",
			},
		},
		Lender = {
			{
				Lines = { "{Lender} smiles when he lends, {Sir}. He smiles wider when he collects." },
				Recall = "{Lender}'s smile, {Sir}. Wider each year end.",
			},
			{
				Role = Villager,
				Lines = {
					"Half the paddies in {Village} are pledged to {Lender}, {Sir}. We plant, he harvests.",
				},
				Recall = "Half the paddies are {Lender}'s, {Sir}, in all but name.",
			},
			{
				Lines = { "Without {Lender}, many of us would have starved in the bad year, {Sir}. Say what they will." },
				Recall = "{Lender} kept us alive that year, {Sir}. That is true too.",
			},
			{
				Nature = { "Gossip" },
				Lines = { "{Lender} keeps his money in a pot under the kitchen floor, {Sir}. Everybody knows. Nobody dares." },
				Recall = "The pot under {Lender}'s floor, {Sir}. Everyone knows.",
			},
			{
				Nature = Shy,
				Lines = { "I bow to {Lender} on the road like he is a lord, {Sir}. I owe him, you see." },
				Recall = "I still bow low to {Lender}, {Sir}. Debts bend the back.",
			},
			{
				Role = Guard,
				Lines = { "{Lender} complains to the Doshin about every late payer, {Sir}. We are not his debt collectors." },
				Recall = "We are not {Lender}'s collectors, {Sir}.",
			},
		},
		Teahouse = {
			{
				Lines = { "{Okami} at the teahouse pours a generous cup, {Sir}. And she remembers what you owe." },
				Recall = "{Okami} pours well and remembers well, {Sir}.",
			},
			{
				Lines = {
					"The teahouse is where news goes in one ear and out of every mouth, {Sir}.",
					"If you want the whole village to know a thing, tell {Okami}.",
				},
				Recall = "Tell {Okami}, and the village knows, {Sir}.",
			},
			{
				Lines = { "{Okami} gave my family rice on credit when the harvest failed, {Sir}. I will not forget it." },
				Recall = "{Okami}'s rice on credit, {Sir}. I remember.",
			},
			{
				Nature = { "Gossip" },
				Lines = { "{Okami} was a geisha in Kyoto once, {Sir}. Or a fox in disguise. People disagree." },
				Recall = "{Okami}, geisha or fox, {Sir}. The debate goes on.",
			},
			{
				Nature = { "Stoic", "Meek" },
				Lines = { "I do not go to the teahouse, {Sir}. A cup leads to two, and two to the dice house behind it." },
				Recall = "I stay away from the teahouse, {Sir}. One cup leads to two.",
			},
			{
				Role = Guard,
				Lines = { "The teahouse is where trouble starts, {Sir}. Ronin, drunk porters, and dice behind the screen." },
				Recall = "Trouble starts at the teahouse, {Sir}. Always.",
			},
		},
		Guards = {
			{
				Role = Villager,
				Lines = { "The Doshin keeps the ronin off our doors, {Sir}. Mostly. When they are awake." },
				Recall = "The Doshin keeps us safe, {Sir}. When awake.",
			},
			{
				Role = Villager,
				Lines = {
					"The guards eat our rice and call it protection, {Sir}.",
					"When the ronin took my bales, they were drinking at the teahouse.",
				},
				Recall = "Where were the guards when I was robbed, {Sir}? Drinking.",
			},
			{
				Role = Villager,
				Nature = Shy,
				Lines = { "I step off the road when the guards pass, {Sir}. It is safer to be small." },
				Recall = "I still step aside for the guards, {Sir}.",
			},
			{
				Role = Villager,
				Nature = { "Gossip" },
				Lines = { "One of the guards takes money from the dice house, {Sir}. I will not say which. You can guess." },
				Recall = "The guard and the dice house, {Sir}. I named no one.",
			},
			{
				Role = Guard,
				Lines = {
					"Our captain held the south gate one hyakki yagyo, {Sir}. He has a scar from ear to chin.",
					"He is hard, but no man in the Doshin has died under him.",
				},
				Recall = "Our captain is hard, {Sir}, but he keeps us alive.",
			},
			{
				Role = Guard,
				Lines = { "The captain sleeps through the night watch and blames us in the morning, {Sir}." },
				Recall = "The captain sleeps, {Sir}, and we answer for it.",
			},
			{
				Role = Guard,
				Nature = Bold,
				Lines = { "Six men to guard a whole village, {Sir}. We do it, because we must. The Doshin does not complain." },
				Recall = "Six men, {Sir}. We do not complain.",
			},
		},
		Ronin = {
			{
				Lines = { "The ronin at the camp are men whose lords fell, {Sir}. Hungry men with swords. That is all." },
				Recall = "Hungry men with swords, {Sir}. That is all they are.",
			},
			{
				Role = Villager,
				Lines = {
					"One of the ronin helped me pull my ox from the mud, {Sir}. He would not take a single Tetsu.",
					"Not all of them are wolves.",
				},
				Recall = "That ronin and my ox, {Sir}. Not all are wolves.",
			},
			{
				Lines = { "The ronin drink, gamble, and take what they want, {Sir}. They are bandits with family crests." },
				Recall = "Bandits with crests, {Sir}, nothing more.",
			},
			{
				Nature = Shy,
				Lines = { "I go the long way round to avoid the ronin camp, {Sir}. Even if it costs me half a day." },
				Recall = "I still take the long way, {Sir}.",
			},
			{
				Role = Villager,
				Nature = { "Brave", "Proud" },
				Lines = { "Let the ronin come down, {Sir}. Every house has a hoe and a bamboo spear." },
				Recall = "Hoes and bamboo spears, {Sir}. Let them come.",
			},
			{
				Role = Guard,
				Lines = { "The ronin camp is a fire waiting for wind, {Sir}. The Doshin keeps count of every man in it." },
				Recall = "We count them every day, {Sir}. Every one.",
			},
		},
		-- Lord Oda Nobunaga, unseen since 1592: grateful, loyal, angry, worried or uneasy.
		Lord = {
			{
				Role = Villager,
				Nature = { "Proud", "Brave" },
				Lines = {
					"There has never been a better man to rule us, {Sir}.",
					"He won every war, walked out of a betrayal and made one country of a hundred.",
				},
				Recall = "The best man to rule us, {Sir}. I haven't changed my mind.",
			},
			{
				Role = Villager,
				Nature = { "Stoic", "Meek" },
				Lines = {
					"He ended the wars, {Sir}. My father buried two brothers before Lord Oda.",
					"I have buried none. That's my opinion of him.",
				},
				Recall = "No more wars, {Sir}. That's enough for me.",
			},
			{
				Role = Villager,
				Nature = { "Meek", "Gossip", "Timid", "Proud" },
				Lines = {
					"Of all the places in the land, he built his castle here!",
					"We had one street and a sick ox, {Sir}. Now look. I thank him every morning.",
				},
				Recall = "He chose Mibu, {Sir}. I still can't believe it.",
			},
			{
				Role = Villager,
				Nature = { "Brave", "Proud" },
				Lines = {
					"I'm angry, {Sir}. There, I said it.",
					"He used to walk among us. Now we get a closed gate and a 'he's tired today'.",
				},
				Recall = "A closed gate, {Sir}. I'm still angry.",
			},
			{
				Role = Villager,
				Nature = { "Coward", "Timid", "Meek" },
				Lines = {
					"I worry for him, {Sir}. He hasn't come out since 1592.",
					"A man doesn't stay ill that long. Or if he does... it isn't a small illness.",
				},
				Recall = "I still worry for him, {Sir}. No news is not good news.",
			},
			{
				Role = Villager,
				Nature = { "Gossip", "Stoic", "Coward" },
				Lines = {
					"Doesn't it strike you as odd, {Sir}? All these years, and always him.",
					"My grandmother grew old. The headman grew old. Lord Oda just goes on.",
				},
				Recall = "Always him, {Sir}. Year after year. Odd, isn't it?",
			},
			{
				Role = Villager,
				Lines = {
					"He built the castle, and the market came, and the road, and the lamps.",
					"I eat better than my father did, {Sir}. I won't speak against the man.",
				},
				Recall = "I eat well, {Sir}. I won't speak against him.",
			},
			{
				Role = Guard,
				Lines = {
					"Lord Oda united this land. I would give my life at his word, {Sir}.",
					"It's only that he hasn't given us a word in a long time.",
				},
				Recall = "My life at his word, {Sir}. Whenever it comes.",
			},
			{
				Role = Guard,
				Lines = {
					"Lord Oda is tired today, {Sir}. That is all I can say.",
				},
				Recall = "Tired today as well, {Sir}.",
			},
			{
				Role = Guard,
				Nature = { "Gossip", "Timid", "Coward" },
				Lines = {
					"I guarded his gate one winter. I heard him walk at night, up and down.",
					"I never once saw his face. I was told not to mention it. So I haven't.",
				},
				Recall = "I haven't mentioned it, {Sir}. And neither have you.",
			},
			{
				Role = Guard,
				Lines = {
					"Before Lord Oda came, Mibu was mud and a few huts, {Sir}. He changed life for all of us.",
					"Work, markets, full bowls. The children here don't know what hunger is.",
				},
				Recall = "He changed life for all of us, {Sir}. I don't forget it.",
			},
			{
				Role = Guard,
				Lines = {
					"I'm grateful to him for the Shinsengumi, {Sir}. That idea was his.",
					"Without them, the hyakki yagyo would have emptied this town years ago.",
				},
				Recall = "The Shinsengumi were his idea, {Sir}. I'm still grateful.",
			},
		},
		-- Date Masamune, shut away in the castle.
		Masamune = {
			{
				Role = Villager,
				Lines = {
					"The greatest warrior Lord Oda has, {Sir}. Nobody argues about that.",
					"He came to town all the time. Bought clothes, drank at the bar. Now, never.",
				},
				Recall = "He still hasn't come down from the castle, {Sir}.",
			},
			{
				Role = Villager,
				Nature = { "Timid", "Meek", "Gossip" },
				Lines = {
					"I poured his sake once. He thanked me by name. By name, {Sir}!",
					"I don't know what they did to him up there, but I miss him.",
				},
				Recall = "I keep his cup clean, {Sir}. In case.",
			},
			{
				Role = Villager,
				Nature = { "Gossip", "Meek", "Proud" },
				Lines = {
					"He'd stop to look at new cloth like a child at a sweet stall.",
					"Now his orders stopped, and so did his laugh.",
				},
				Recall = "No orders, no laugh, {Sir}. Only the castle.",
			},
			{
				Role = Villager,
				Nature = { "Brave", "Stoic" },
				Lines = {
					"A man like that doesn't hide, {Sir}. If he's shut in, there's a reason.",
				},
				Recall = "There's a reason, {Sir}. I'd like to know it.",
			},
			{
				Role = Villager,
				Nature = { "Coward", "Timid" },
				Lines = {
					"They say he paces the walls at night. I don't look up to check.",
				},
				Recall = "I still don't look up, {Sir}.",
			},
			{
				Role = Guard,
				Lines = {
					"He trained half of us, {Sir}. Broke my nose twice. Best days of my life.",
					"Now only Katakura gets past his door.",
				},
				Recall = "Only Katakura gets past his door, {Sir}.",
			},
			{
				Role = Guard,
				Nature = { "Proud", "Brave", "Stoic" },
				Lines = {
					"I'd follow him into hell itself. One night a year that's nearly the job.",
					"But he doesn't come out, not even then.",
				},
				Recall = "I'd still follow him, {Sir}. If he came out.",
			},
			{
				Role = Guard,
				Lines = {
					"The strongest warrior Lord Oda has, {Sir}. But I hear he's been strange lately.",
					"After all he has lost these last years, who wouldn't be?",
				},
				Recall = "Still strange, from what I hear, {Sir}. He has lost too much.",
			},
			{
				Role = Guard,
				Lines = {
					"If you want a great duel, {Sir}, there's no better opponent than Date Masamune.",
					"He has lost a great deal these last years. At least his best friend still takes care of him.",
				},
				Recall = "For a great duel, {Sir}, it's still Date.",
			},
		},
		-- The dosojin stones. Most think nothing of them; a few hint that they know more, and never say what.
		Stones = {
			{
				Lines = {
					"Those? Old road stones. To bless travellers, I think.",
					"I hang my wet hat on one.",
				},
				Recall = "My hat is still on one, {Sir}. It dries well there.",
			},
			{
				Lines = {
					"They've always been there, {Sir}. Since before my great-grandfather.",
					"Strange letters and the name of Dosojin. Somebody's prayer.",
				},
				Recall = "Still there, {Sir}. Still can't read them.",
			},
			{
				Nature = { "Meek", "Timid", "Proud" },
				Lines = {
					"They bless the road. That's what everyone says, so that's what they do.",
				},
				Recall = "They bless the road, {Sir}. Everyone says so.",
			},
			{
				Nature = { "Stoic", "Brave" },
				Lines = {
					"Rocks, {Sir}. With scratches.",
				},
				Recall = "Still rocks, {Sir}.",
			},
			{
				Nature = { "Gossip", "Brave", "Meek" },
				Lines = {
					"The children play tag around them. Best use they've ever had.",
				},
				Recall = "Tag, {Sir}. The children use them for tag.",
			},
			{
				Role = Villager,
				Nature = { "Stoic", "Meek", "Timid" },
				Lines = {
					"My grandmother never walked past one without stopping. She'd read with her finger.",
					"I asked what it said. She said: 'Ask me when you're old.' Then she died.",
				},
				Recall = "I'm nearly old enough now, {Sir}. And no one left to ask.",
			},
			{
				Role = Villager,
				Nature = { "Stoic", "Proud" },
				Lines = {
					"They're not only for blessing roads, {Sir}. The oldest families know that.",
					"And the oldest families don't talk about it to travellers. No offense.",
				},
				Recall = "I've said more than I should about those stones, {Sir}.",
			},
			{
				Role = Villager,
				Nature = { "Coward", "Timid", "Gossip" },
				Lines = {
					"I touched one on the night of the hyakki yagyo, running home. It was warm.",
					"A stone. In the cold. I've never told anyone that.",
				},
				Recall = "It was warm, {Sir}. I know what I felt.",
			},
		},
		-- Whether every yokai is evil.
		Yokai = {
			{
				Lines = {
					"Not all of them, {Sir}. Some you can trust more than your own cousin.",
				},
				Recall = "I stand by it, {Sir}. Some can be trusted.",
			},
			{
				Role = Villager,
				Nature = { "Meek", "Stoic", "Timid" },
				Lines = {
					"My father was lost in the snow once. A white fox walked him to his own door.",
					"Say what you like about yokai. I leave out fried tofu every winter.",
				},
				Recall = "The tofu is always gone by morning, {Sir}.",
			},
			{
				Nature = { "Coward", "Timid" },
				Lines = {
					"Good ones? They say so. I'm not going to stop one and ask, {Sir}!",
				},
				Recall = "I still haven't asked one, {Sir}!",
			},
			{
				Role = Villager,
				Nature = { "Gossip" },
				Lines = {
					"Oh, there are good ones! {Woman} plays go with one, they say. It cheats.",
					"But a cheat isn't a killer, is it?",
				},
				Recall = "It still cheats, I hear, {Sir}.",
			},
			{
				Role = Villager,
				Nature = { "Proud", "Brave" },
				Lines = {
					"Trust one? I'd rather trust the weather.",
					"But I've heard sensible people swear by theirs. So who knows.",
				},
				Recall = "I'd rather trust the weather, {Sir}. Still.",
			},
			{
				Role = Guard,
				Lines = {
					"Some of them live quietly and harm nobody. We know who they are. We leave them be.",
				},
				Recall = "We leave the quiet ones be, {Sir}.",
			},
			{
				Role = Guard,
				Nature = { "Brave", "Stoic", "Timid" },
				Lines = {
					"One pulled me out of the river last hyakki yagyo. Then it bowed and left.",
					"I didn't put that in the report, {Sir}.",
				},
				Recall = "It's still not in the report, {Sir}.",
			},
		},
	},

	Work = {
		-- rice farmer
		{
			Job = { "rice farmer" },
			Season = { "Spring" },
			Lines = {
				"Planting time, {Sir}. Bent double from dawn, mud to the knee, leeches on every leg.",
				"The whole village plants together, field by field. We sing so we do not cry.",
			},
			Recall = "Still planting, {Sir}. Still singing.",
		},
		{
			Job = { "rice farmer" },
			Season = { "Summer" },
			Lines = {
				"Weeding, {Sir}. Three times through the paddies before the ears come. My back is a bow.",
				"And the water must be watched day and night. {Someone} steals it from the channel when I sleep.",
			},
			Recall = "Weeding and guarding my water, {Sir}. Same as before.",
		},
		{
			Job = { "rice farmer" },
			Season = { "Autumn" },
			Lines = {
				"Harvest, {Sir}! The ears hang heavy. Now we cut, dry them on the racks, and thresh.",
				"Then half goes to the lord's storehouse. But for a few days, it all looks like ours.",
			},
			Recall = "The harvest is still on, {Sir}. For a few days it all looks like ours.",
		},
		{
			Job = { "rice farmer" },
			Season = { "Winter" },
			Lines = {
				"The fields sleep, {Sir}. I weave straw rope and rice bags by the hearth for the nengu bales.",
				"Forty bags this winter. My fingers bleed, but idle hands are hungry hands.",
			},
			Recall = "Still weaving straw by the fire, {Sir}.",
		},
		{
			Job = { "rice farmer" },
			Lines = { "The paddies give, {Sir}, if the sky is kind and the inspector is blind. Neither is likely." },
			Recall = "The paddies, {Sir}. Same as ever.",
		},
		{
			Job = { "rice farmer" },
			Lines = {
				"A heron took a liking to my paddy, {Sir}. It eats my loaches and stares at me like a tax clerk.",
			},
			Recall = "The heron is still there, {Sir}, still staring.",
		},
		{
			Job = { "rice farmer" },
			Season = { "Summer", "Autumn" },
			Lines = { "The sparrows are thick this year, {Sir}. My son spends all day clapping wooden boards at them." },
			Recall = "The sparrows have not given up, {Sir}. Neither has my son.",
		},
		-- carpenter
		{
			Job = { "carpenter" },
			Lines = {
				"We are replacing the temple roof beams, {Sir}. Zelkova wood, no nails. Every joint cut by hand.",
				"My master says a good joint lasts three hundred years. A bad one lasts until the master sees it.",
			},
			Recall = "The temple roof is coming along, {Sir}. No nails.",
		},
		{
			Job = { "carpenter" },
			Season = { "Autumn", "Summer" },
			Lines = { "After the typhoon everyone wants a carpenter, {Sir}. I could be in four places at once." },
			Recall = "Still too many roofs to mend, {Sir}.",
		},
		{
			Job = { "carpenter" },
			Season = { "Winter" },
			Lines = { "In winter I make rice chests and shelves by the fire, {Sir}. Slow work, but warm work." },
			Recall = "Chests by the fire, {Sir}. Slow and warm.",
		},
		{
			Job = { "carpenter" },
			Season = { "Spring" },
			Lines = { "A new house for the brewer's son, {Sir}. We raise the ridgepole next week, with sake and rice cakes." },
			Recall = "The ridgepole goes up soon, {Sir}.",
		},
		-- fisherman
		{
			Job = { "fisherman" },
			Season = { "Spring" },
			Lines = { "The sweetfish come upriver now, {Sir}. Small, but they smell of cucumber. Grill them with salt." },
			Recall = "The sweetfish are still running, {Sir}.",
		},
		{
			Job = { "fisherman" },
			Season = { "Summer" },
			Lines = {
				"I fish at night with a torch and my cormorants, {Sir}. A ring on their necks so they cannot swallow.",
				"Poor birds. I give them the small ones afterwards. They have earned it more than I have.",
			},
			Recall = "Night fishing with the cormorants, {Sir}. They do the real work.",
		},
		{
			Job = { "fisherman" },
			Season = { "Autumn" },
			Lines = { "The salmon come home to the river to die, {Sir}. We take some before they do. The rest feed the bears." },
			Recall = "The salmon are running, {Sir}.",
		},
		{
			Job = { "fisherman" },
			Season = { "Winter" },
			Lines = {
				"The river is half ice, {Sir}. I break a hole and wait. My hands stop feeling, then my feet.",
			},
			Recall = "Still the ice hole, {Sir}. Still cold.",
		},
		{
			Job = { "fisherman" },
			Lines = {
				"The nets came up torn this morning, {Sir}. Something big, or something with claws.",
				"The old men say kappa. I say otter. I hope I am right.",
			},
			Recall = "The torn nets, {Sir}. Otter, I still say.",
		},
		{
			Job = { "fisherman" },
			Lines = {
				"I sell my catch to {Okami} at the teahouse, {Sir}. She pays fair, but she pinches every fish first.",
			},
			Recall = "{Okami} still pinches every fish, {Sir}.",
		},
		{
			Job = { "fisherman" },
			Season = { "Summer", "Autumn" },
			Lines = { "Rain upriver turns the water to tea, {Sir}. The fish hide, and I mend nets instead." },
			Recall = "Mending nets again, {Sir}. The fish are hiding.",
		},
		-- blacksmith
		{
			Job = { "blacksmith" },
			Lines = { "Hoes and sickles, {Sir}. Every farmer wants his edge back before the season. The forge never cools." },
			Recall = "Still hoes and sickles, {Sir}.",
		},
		{
			Job = { "blacksmith" },
			Season = { "Summer" },
			Lines = { "The forge in summer is the hell of fire, {Sir}. I drink a bucket of water by noon." },
			Recall = "The forge is still hellish, {Sir}.",
		},
		{
			Job = { "blacksmith" },
			Season = { "Winter" },
			Lines = { "In winter everyone visits the forge, {Sir}. Not to buy. To warm their hands and gossip." },
			Recall = "The forge is the warmest gossip in winter, {Sir}.",
		},
		{
			Job = { "blacksmith" },
			Season = { "Spring", "Autumn" },
			Lines = { "Before planting and harvest the whole village needs edges at once, {Sir}. I sleep beside the anvil." },
			Recall = "I still sleep by the anvil, {Sir}.",
		},
		-- tofu maker
		{
			Job = { "tofu maker" },
			Lines = {
				"I rise before the cock, {Sir}. Soak the beans, grind them, boil, press. By dawn it must be ready.",
			},
			Recall = "Up before the cock, as always, {Sir}.",
		},
		{
			Job = { "tofu maker" },
			Season = { "Winter" },
			Lines = { "In winter I freeze tofu on the roof overnight, {Sir}. It keeps for months, and travelers love it." },
			Recall = "Frozen tofu on the roof, {Sir}. It sells well.",
		},
		{
			Job = { "tofu maker" },
			Season = { "Summer" },
			Lines = { "Summer tofu sours by noon, {Sir}. I sell it cold in well water, and fast." },
			Recall = "Selling fast before it sours, {Sir}.",
		},
		{
			Job = { "tofu maker" },
			Lines = { "Fried tofu for the Inari shrine every week, {Sir}. The foxes are my most loyal customers." },
			Recall = "The foxes still get their fried tofu, {Sir}.",
		},
		-- silk farmer
		{
			Job = { "silk farmer" },
			Season = { "Spring" },
			Lines = {
				"The silkworms hatched, {Sir}. Now they eat mulberry day and night. I hear them chewing in my dreams.",
			},
			Recall = "The silkworms are still chewing, {Sir}.",
		},
		{
			Job = { "silk farmer" },
			Season = { "Summer" },
			Lines = { "The worms are spinning, {Sir}. If a rat gets in now, a season's work is gone in one night." },
			Recall = "The worms are spinning, {Sir}. I watch for rats.",
		},
		{
			Job = { "silk farmer" },
			Season = { "Autumn", "Winter" },
			Lines = { "We boil the cocoons and reel the thread now, {Sir}. The whole house smells of it." },
			Recall = "Reeling thread still, {Sir}. The smell never leaves.",
		},
		{
			Job = { "silk farmer" },
			Lines = { "Silk is worth more than rice, {Sir}, but not one thread of it is mine to wear." },
			Recall = "Not a thread to wear, {Sir}.",
		},
		-- sake brewer
		{
			Job = { "sake brewer" },
			Season = { "Winter" },
			Lines = {
				"Brewing season, {Sir}. Cold is good for sake. We stir the tanks at midnight and sing to keep time.",
			},
			Recall = "Still brewing, {Sir}. Midnight stirring.",
		},
		{
			Job = { "sake brewer" },
			Season = { "Spring" },
			Lines = { "We press the new sake now, {Sir}. The cedar ball over the door turns green. That means it is fresh." },
			Recall = "The cedar ball is still green, {Sir}.",
		},
		{
			Job = { "sake brewer" },
			Season = { "Summer", "Autumn" },
			Lines = { "The brewery rests, {Sir}. I mend the tubs and wait for the new rice. And taste, of course." },
			Recall = "Mending tubs, {Sir}. And tasting.",
		},
		-- charcoal burner
		{
			Job = { "charcoal burner" },
			Lines = { "A kiln burns three days and nights, {Sir}. Too much air and you get ash. Too little and wet wood." },
			Recall = "Still watching the kilns, {Sir}.",
		},
		{
			Job = { "charcoal burner" },
			Season = { "Winter" },
			Lines = { "Everyone needs charcoal in winter, {Sir}. I am black to the elbows and never warm." },
			Recall = "Black to the elbows still, {Sir}.",
		},
		{
			Job = { "charcoal burner" },
			Season = { "Summer", "Spring" },
			Lines = { "Up the hill alone with the kilns, {Sir}. I hear tanuki drumming their bellies at night." },
			Recall = "The tanuki still drum, {Sir}.",
		},
		-- peddler
		{
			Job = { "peddler" },
			Lines = { "Needles, combs, medicine, paper charms, {Sir}. I carry the whole town on my back." },
			Recall = "Still carrying the town on my back, {Sir}.",
		},
		{
			Job = { "peddler" },
			Season = { "Winter" },
			Lines = { "Snow on the pass, {Sir}. No peddling until the thaw. I sell what I have to the neighbours, cheap." },
			Recall = "Snowed in, {Sir}. Selling cheap.",
		},
		{
			Job = { "peddler" },
			Season = { "Summer" },
			Lines = { "Before Bon everyone wants new lanterns and incense, {Sir}. Best weeks of my year." },
			Recall = "The Bon trade is good, {Sir}.",
		},
		-- cooper
		{
			Job = { "cooper" },
			Lines = { "Hoops of split bamboo, staves of cedar, {Sir}. A good barrel holds water without a drop lost." },
			Recall = "Barrels, {Sir}. Not a drop lost.",
		},
		{
			Job = { "cooper" },
			Season = { "Autumn", "Winter" },
			Lines = { "The brewery orders tubs before the brewing season, {Sir}. And the farmers want pickling barrels." },
			Recall = "Tubs and pickling barrels, {Sir}.",
		},
		{
			Job = { "cooper" },
			Season = { "Spring", "Summer" },
			Lines = { "Mostly mending now, {Sir}. Buckets for the paddies, a split bath tub for {Headman}." },
			Recall = "Mending buckets, {Sir}.",
		},
		-- sandal maker
		{
			Job = { "sandal maker" },
			Lines = { "Straw sandals last a traveler three days, {Sir}. Good for me, bad for the traveler." },
			Recall = "Sandals wear out, {Sir}. Good for me.",
		},
		{
			Job = { "sandal maker" },
			Season = { "Winter" },
			Lines = { "Snow boots of straw now, {Sir}. Deep ones, to the knee. Everyone wants them at once." },
			Recall = "Straw snow boots still, {Sir}.",
		},
		{
			Job = { "sandal maker" },
			Season = { "Spring", "Summer" },
			Lines = { "Pilgrims for Ise pass in spring, {Sir}. Each one buys two pairs. I braid until my palms are raw." },
			Recall = "Braiding for the pilgrims, {Sir}.",
		},
		-- ferryman
		{
			Job = { "ferryman" },
			Lines = { "Back and forth all day, {Sir}. Three Tetsu a head, a samurai rides free and does not thank you." },
			Recall = "Back and forth, {Sir}. Three Tetsu a head.",
		},
		{
			Job = { "ferryman" },
			Season = { "Summer", "Autumn" },
			Lines = { "After rain the river rises, {Sir}. No crossing. Travelers wait at the inn, and the inn thanks me." },
			Recall = "The river is high again, {Sir}.",
		},
		{
			Job = { "ferryman" },
			Season = { "Winter", "Spring" },
			Lines = { "The water is cold and low, {Sir}. I pole more than I row. Rocks wait under the surface." },
			Recall = "Low water, {Sir}. Watching for rocks.",
		},
		-- porter
		{
			Job = { "porter" },
			Lines = { "I carry loads to the post town and back, {Sir}. Two days each way, and my shoulders know every step." },
			Recall = "To the post town and back, {Sir}.",
		},
		{
			Job = { "porter" },
			Season = { "Spring", "Summer" },
			Lines = { "A lord's procession passes soon, {Sir}. Every porter in the district will be called up. Unpaid." },
			Recall = "The procession duty, {Sir}. Still unpaid.",
		},
		{
			Job = { "porter" },
			Season = { "Winter" },
			Lines = { "The pass is snow to the waist, {Sir}. Some porters do not come back. I carry a talisman." },
			Recall = "Snow on the pass, {Sir}. I keep my talisman.",
		},
		-- woodcutter
		{
			Job = { "woodcutter" },
			Lines = { "Cedar for beams, oak for charcoal, {Sir}. I sing to the mountain god before each tree. Just in case." },
			Recall = "Still felling, {Sir}. Still singing to the mountain god.",
		},
		{
			Job = { "woodcutter" },
			Season = { "Winter" },
			Lines = { "Winter is best for cutting, {Sir}. The sap sleeps and the wood dries clean." },
			Recall = "Good cutting weather, {Sir}.",
		},
		{
			Job = { "woodcutter" },
			Season = { "Summer", "Spring" },
			Lines = { "Snakes in the grove this time of year, {Sir}. And wild boar. I carry a bell to warn them off." },
			Recall = "Snakes and boar, {Sir}. I keep my bell.",
		},
		-- potter
		{
			Job = { "potter" },
			Lines = { "Rice bowls, sake bottles, {Sir}. The wheel turns, the clay rises. Some days it obeys." },
			Recall = "The wheel turns, {Sir}. Some days it obeys.",
		},
		{
			Job = { "potter" },
			Season = { "Autumn", "Spring" },
			Lines = { "We fire the climbing kiln soon, {Sir}. Three days of feeding the fire. Half the pots may crack." },
			Recall = "The kiln firing, {Sir}. Praying for few cracks.",
		},
		{
			Job = { "potter" },
			Season = { "Winter" },
			Lines = { "The clay freezes in winter, {Sir}. I keep it by the fire like a sick child." },
			Recall = "The clay by the fire, {Sir}.",
		},
		-- umbrella maker
		{
			Job = { "umbrella maker" },
			Lines = { "Forty bamboo ribs, oiled paper, {Sir}. One umbrella takes three days. Rain takes one second." },
			Recall = "Ribs and oiled paper, {Sir}.",
		},
		{
			Job = { "umbrella maker" },
			Season = { "Summer" },
			Lines = { "The rainy season is my harvest, {Sir}. Everyone remembers they need an umbrella when it pours." },
			Recall = "The rains bring buyers, {Sir}.",
		},
		{
			Job = { "umbrella maker" },
			Season = { "Winter", "Autumn" },
			Lines = { "I dry paper in the sun while there is sun, {Sir}. Damp paper makes an umbrella that weeps." },
			Recall = "Drying paper, {Sir}, while the sun lasts.",
		},
		-- lantern maker
		{
			Job = { "lantern maker" },
			Lines = { "Paper lanterns for the teahouse, the temple, the road, {Sir}. The village glows by my hands." },
			Recall = "Lanterns, {Sir}. The village glows.",
		},
		{
			Job = { "lantern maker" },
			Season = { "Summer" },
			Lines = { "Bon is coming, {Sir}. Lanterns for the dead to find their way home. I paint names until dawn." },
			Recall = "Bon lanterns, {Sir}. Names until dawn.",
		},
		{
			Job = { "lantern maker" },
			Season = { "Winter", "Spring" },
			Lines = { "The wind tears the road lanterns every winter, {Sir}. I mend them faster than it can rip them." },
			Recall = "Mending torn lanterns, {Sir}.",
		},
		-- cook
		{
			Job = { "cook" },
			Lines = { "Rice, miso soup, pickles, grilled fish for those who pay more, {Sir}. {Okami} counts every grain." },
			Recall = "The kitchen, {Sir}. {Okami} counts every grain.",
		},
		{
			Job = { "cook" },
			Season = { "Autumn" },
			Lines = { "Matsutake season, {Sir}! Grilled with a drop of soy, and travelers pay double." },
			Recall = "Matsutake still, {Sir}. Travelers pay double.",
		},
		{
			Job = { "cook" },
			Season = { "Winter" },
			Lines = { "Hot pots all winter, {Sir}. Radish, tofu, a little boar if the hunters come down." },
			Recall = "Hot pots, {Sir}. Boar if we are lucky.",
		},
		-- weaver
		{
			Job = { "weaver" },
			Lines = { "Clack, clack from dawn to dusk, {Sir}. Cotton for the village, silk when the merchant orders." },
			Recall = "The loom never stops, {Sir}. Clack, clack.",
		},
		{
			Job = { "weaver" },
			Lines = {
				"The merchant from Kyoto pays by the bolt, {Sir}. One bolt takes me ten days.",
				"He haggles over every one, then sells it in Kyoto for five times the price.",
			},
			Recall = "Ten days a bolt, {Sir}, and the merchant still haggles.",
		},
		{
			Job = { "weaver" },
			Season = { "Winter" },
			Lines = { "Winter is weaving season, {Sir}. The fields sleep, so half the women in {Village} come to the looms." },
			Recall = "The loom house is full all winter, {Sir}.",
		},
		{
			Job = { "weaver" },
			Season = { "Autumn" },
			Lines = { "The silk farmers bring the new thread now, {Sir}. Silk tangles if you so much as sigh near it." },
			Recall = "New silk on the loom, {Sir}. I try not to sigh.",
		},
		{
			Job = { "weaver" },
			Season = { "Summer", "Spring" },
			Lines = { "The loom house is hot as a bath, {Sir}. Sweat spoils the cloth, so I weave with a towel on my brow." },
			Recall = "Still weaving in the heat, {Sir}. Towel on my brow.",
		},
		-- seamstress
		{
			Job = { "seamstress" },
			Lines = { "Hems, seams, patches on patches, {Sir}. Nothing in {Village} is thrown away while I have a needle." },
			Recall = "Patches on patches, {Sir}. Nothing is thrown away.",
		},
		{
			Job = { "seamstress" },
			Season = { "Winter" },
			Lines = { "Padded coats now, {Sir}. Cotton wadding between the layers, stitched tight so it does not drift." },
			Recall = "Still stitching padded coats, {Sir}.",
		},
		{
			Job = { "seamstress" },
			Season = { "Spring" },
			Lines = {
				"We laid our broken needles in a block of tofu at the temple, {Sir}, to thank them for their work.",
				"A needle gives its life to the cloth. It should rest somewhere soft.",
			},
			Recall = "The needle memorial, {Sir}. Old needles rest in tofu.",
		},
		{
			Job = { "seamstress" },
			Season = { "Summer" },
			Lines = { "Before Bon everyone wants a new cotton robe, {Sir}. Indigo, light and cool. My fingers are blue." },
			Recall = "Summer robes for Bon, {Sir}. My fingers are still blue.",
		},
		{
			Job = { "seamstress" },
			Season = { "Autumn" },
			Lines = { "Weddings after the harvest, {Sir}. A mother's kimono taken in for her daughter. I weep at every one." },
			Recall = "Wedding kimono to alter, {Sir}. I still weep at every one.",
		},
		-- teahouse maid
		{
			Job = { "teahouse maid" },
			Lines = { "Tea, dumplings, sake for those who ask, {Sir}. {Okami} says a smile is half the bill." },
			Recall = "Tea and dumplings, {Sir}. And a smile, for half the bill.",
		},
		{
			Job = { "teahouse maid" },
			Lines = {
				"The ronin drink here and pay when they please, {Sir}. {Okami} writes every cup on the wall.",
				"They pretend not to see it. She pretends not to see their swords.",
			},
			Recall = "The ronin's cups are still on the wall, {Sir}. Unpaid.",
		},
		{
			Job = { "teahouse maid" },
			Season = { "Spring" },
			Lines = { "Cherry blossom season, {Sir}! Everyone wants dumplings under the trees, and I carry the trays uphill." },
			Recall = "Trays up the hill to the blossoms, {Sir}.",
		},
		{
			Job = { "teahouse maid" },
			Season = { "Summer" },
			Lines = { "Bon brings travelers by the dozen, {Sir}. My feet do not touch the floor until the lanterns go out." },
			Recall = "Bon travelers, {Sir}. My feet still ache.",
		},
		{
			Job = { "teahouse maid" },
			Season = { "Winter", "Autumn" },
			Lines = { "The seat by the hearth is never empty now, {Sir}. Porters thaw their hands and their tongues together." },
			Recall = "The hearth seat is still full, {Sir}. Tongues still loose.",
		},
		-- herb seller
		{
			Job = { "herb seller" },
			Lines = { "Mugwort for the joints, dokudami for the blood, {Sir}. Half of what {Doctor} sells, I sell cheaper." },
			Recall = "Mugwort and dokudami, {Sir}. Cheaper than {Doctor}.",
		},
		{
			Job = { "herb seller" },
			Season = { "Spring" },
			Lines = { "Spring herbs, {Sir}! Seven kinds for the New Year gruel, and fresh shoots from the hills." },
			Recall = "Spring herbs still, {Sir}. Fresh from the hills.",
		},
		{
			Job = { "herb seller" },
			Season = { "Summer" },
			Lines = { "Summer brings fevers and bellyaches, {Sir}. I sell gentian root faster than I can dig it." },
			Recall = "Gentian for the bellyaches, {Sir}. I cannot dig fast enough.",
		},
		{
			Job = { "herb seller" },
			Season = { "Autumn" },
			Lines = { "I go up the hills for roots before the frost, {Sir}. Kudzu and bellflower. The boars dig there too." },
			Recall = "Digging roots before the frost, {Sir}. Beside the boars.",
		},
		{
			Job = { "herb seller" },
			Season = { "Winter" },
			Lines = { "Little grows in winter, {Sir}. I sell what I dried in summer, and ginger for cold feet." },
			Recall = "Dried herbs and ginger, {Sir}, until the thaw.",
		},
		-- guard
		{
			Job = { "guard" },
			Lines = { "Patrols at dawn and dusk, {Sir}, the gate by night. The Doshin does not rest, only changes faces." },
			Recall = "The watch continues, {Sir}.",
		},
		{
			Job = { "guard" },
			Lines = { "Travelers must show passes at the gate, {Sir}. Most have them. The ones without run." },
			Recall = "Passes at the gate, {Sir}. As always.",
		},
		{
			Job = { "guard" },
			Season = { "Winter" },
			Lines = { "Night watch in winter, {Sir}. I stamp my feet to keep them, and count the stars to keep awake." },
			Recall = "Winter watch, {Sir}. Counting stars.",
		},
		{
			Job = { "guard" },
			Season = { "Summer" },
			Lines = { "Bon brings drink and quarrels, {Sir}. Every year someone draws a blade over a dance partner." },
			Recall = "Bon quarrels, {Sir}. We are ready.",
		},
		{
			Job = { "guard" },
			Season = { "Autumn" },
			Lines = { "Harvest season, {Sir}. We guard the tax rice at the storehouse until the castle carts arrive." },
			Recall = "Guarding the tax rice, {Sir}.",
		},
		{
			Job = { "guard" },
			Season = { "Spring" },
			Lines = { "In spring the ronin grow bold, {Sir}. Hungry winters make for desperate men. We double the patrols." },
			Recall = "Double patrols, {Sir}, until the ronin calm.",
		},
		{
			Job = { "guard" },
			Lines = { "The captain drills us with spears every third morning, {Sir}. My arms remember it for a day after." },
			Recall = "Spear drill, {Sir}. My arms remember.",
		},
	},
}

return Facts
