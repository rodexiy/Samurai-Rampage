local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Every trade of the village feels like itself: the NPC talks about what it is working on, teaches
-- the player the craft in a few steps (real details of the trade, told in the NPC's own voice), lets
-- them lend a hand (carefully, quickly or showing off) for a gift that fits the trade, and remembers
-- how it went. NPCs at work also start scenes of their own (a smith asking the player to judge a blade,
-- a weaver unsure between two colors, the teahouse maid offering tea...), which they bring up again later.
--
-- Most lines are built from two parts: a lead in the NPC's own nature ("Watch." for a stoic one, "M-me,
-- teach?" for a timid one) and what its trade has to say (Crafts below), one bubble each.
--
-- Flags it leaves (per NPC and player):
--   TR_Taught         it taught the player the basics: a second lesson opens, lending a hand goes "as I
--                     showed you", and it may later ask the player to recite the lesson.
--   TR_LessonRecent   a lesson just ended: the next one waits.
--   TR_Mocked         the player mocked the trade: the next lesson starts grudgingly.
--   TR_Helped         the player lent a hand lately: no more help (and gifts) for a while.
--   TR_Tried          the player lent a hand once; then TR_Knack (did well: "you've got the knack now",
--                     it asks for help again) or TR_Clumsy (made a mess: it teases them about it).
--   TR_Callback       one of its own scenes left something to bring up ("the indigo you chose sold!"),
--                     with the flag of what the player chose; told once when asked about its trade.

type Craft = { [string]: any }
type Leads = { [string]: { Dialogue.Entry } }
-- One to three bubbles, said only when When fits (a season, the weather...).
type Variant = { Lines: { string }, When: Dialogue.Condition }

local Natures = { "Coward", "Timid", "Meek", "Gossip", "Stoic", "Proud", "Brave" }
local Civil = { "Stranger", "Acquaintance", "Friend", "Confidant" }
local Calm = { "Friendly", "Neutral" }
local Shy = { "Coward", "Timid", "Meek" }

local function During(When: Dialogue.Condition, ...: string): Variant
	return { Lines = { ... }, When = When }
end

-- What each trade has to say. Each field is a list of variants, each variant one to three bubbles (or
-- a Variant, for some moment only). Gift is what it gives for careful help.
local Crafts: { Craft } = {
	{
		Jobs = { "rice farmer" },
		Gift = "Rice",
		Now = {
			During({ Season = { "Spring" } }, "Soaking the seed rice in the stream. It has to drink before it sprouts."),
			During({ Season = { "Spring", "Summer" } }, "Transplanting. Bent double from dawn, row after row, singing so we don't weep."),
			During({ Season = { "Summer" } }, "Weeding the paddy. Third time this summer, and the weeds are winning."),
			During({ Season = { "Autumn" } }, "Cutting and binding sheaves. Then they hang on the racks to dry, ears down."),
			During({ Season = { "Winter" } }, "Twisting straw rope and mending baskets. Winter is for the indoor work."),
			{ "Watching the water. Too high and the seedlings drown; too low and they burn." },
		},
		Lesson = {
			{ "First the seed: soak it, sprout it, sow it thick in a nursery bed.", "A hand tall, we pull the seedlings and carry them to the flooded paddy." },
			{ "It starts with water. The paddy is flooded, then churned to mud with the ox and the rake.", "Mud soft as tofu. That's what the seedlings want." },
		},
		Ask = { "Why not sow straight into the paddy?", "Why grow them apart first?" },
		Answer = {
			{ "In a nursery bed they're easy to guard from birds and cold nights.", "Then we plant in rows, a fist apart, so the weeding goes faster." },
		},
		Deeper = {
			{ "Transplanting: three seedlings a bunch, the thumb pushes them in, straight rows.", "The whole village plants together, singing, so no one's field is left behind." },
			{ "Then weeding, on your knees in warm water, all summer.", "Let the water out to toughen the roots, let it back in before the ears come." },
		},
		Retort = {
			{ "Bent double in cold mud from dawn, leeches on your calves. Simple.", "And half of it goes to the lord's storehouse. Simplest thing in the world." },
			{ "Your rice bowl doesn't fill itself, {Sir}." },
		},
		Secret = {
			{ "Listen to the frogs. When they sing loud at night, the water's warm enough to plant.", "And always leave a sheaf for the field kami at harvest. Always." },
		},
		Try = {
			{ "Push them in with the thumb... they floated back up. Deeper, {Sir}. Deeper." },
			{ "A row! Crooked as a dog's hind leg. But they'll grow. Rice forgives." },
		},
		Praise = { { "Patience and the right moment. Same as your sword, I'd wager.", "Only, if I miss my moment, the whole village goes hungry." } },
		Master = {
			{ "My grandfather lived through the famine years. The rice rotted standing in a cold summer.", "He said: never trust one good year. Keep seed rice back, even if the children cry for it." },
		},
		Recall = { "Soak the seed, sow a nursery bed, then transplant in rows.", "Listen to the frogs before planting." },
		Task = {
			{ "Help me carry these seedling bundles to the far paddy. Mind the dikes, they're slick." },
			{ "The water gate is choked with weeds. Help me clear it before the paddy dries." },
		},
		Careful = { { "Every bundle there and not a seedling bruised. You walked the dike like a heron." } },
		Quick = { { "You ran the dikes! Two bundles fell in the mud, but the rest got there. Here, for your trouble." } },
		Mess = { { "You slipped off the dike flat into the paddy. The frogs are still laughing.", "And you flattened a row. I'll replant it. ...Go and wash, {Sir}." } },
		Again = { { "The water gate's choked again. Same as before?" } },
		Tease = { { "The swordsman who fell in my paddy! The frogs still ask after you." } },
	},
	{
		Jobs = { "carpenter" },
		Gift = "Wood",
		Now = {
			{ "Fitting a new beam on the temple roof. Not one nail in it." },
			{ "Planing cypress. Smell that? Hinoki. Better than incense." },
			During({ Season = { "Summer", "Autumn" } }, "Cutting joints for a storehouse. The magistrate wants it before the tax rice comes."),
		},
		Lesson = {
			{ "We join wood to wood, no nails. A mortise here, a tenon there, cut so tight it holds itself.", "Nails rust. A good joint lasts as long as the temple." },
			{ "First the ink line: a cord soaked in the ink pot, stretched and snapped. Then you cut to it.", "Cut a hair wide and the beam is ruined. That cypress came from three valleys away." },
		},
		Ask = { "Why no nails at all?", "How does it hold without nails?" },
		Answer = {
			{ "Wood breathes. It swells in the rainy season and shrinks in winter. Joints move with it.", "Nails split it. A joint grows tighter with the years." },
		},
		Deeper = {
			{ "Then the plane. We pull it toward us, never push. One stroke, a shaving thin as paper.", "If the shaving tears, your blade is dull or your heart is hurried." },
		},
		Retort = {
			{ "Then lift a roof beam forty feet up on bamboo scaffolding, {Sir}.", "If my joint slips, the temple bell lands on someone's head." },
		},
		Secret = {
			{ "Know which way the tree grew. North side to the north, south side to the sun.", "Set a beam backward to how it stood and it twists for a hundred years." },
		},
		Try = {
			{ "Pull, don't push... a shaving! Thick as a rice cracker, but a shaving." },
			{ "Tap it home... it went in crooked. Out it comes. Again." },
		},
		Praise = { { "A blade that's cared for, a steady hand, no wasted stroke. Yes, it's alike.", "Only my mistakes become firewood. Yours become graves." } },
		Master = {
			{ "My master rebuilt the shrine after the great fire. Took him six years.", "He made me sharpen chisels a whole year before I touched wood. I hated him. Now I thank him." },
		},
		Recall = { "Snap the ink line, cut to it, no nails.", "The north side of the tree faces north." },
		Task = { { "Hold this beam steady while I tap the joint home. Don't let it drift." } },
		Careful = { { "Didn't move a hair. Clean fit. You've the patience for this work." } },
		Quick = { { "You shoved it in before I'd lined it up! ...It went, though. Lucky. Here." } },
		Mess = { { "You swung the mallet like a sword. Split the tenon clean in two.", "That was a good piece of cypress, {Sir}. Was." } },
		Again = { { "Beam needs holding again. You've a steady grip, as I recall." } },
		Tease = { { "Ah, the one who split my tenon! I kept the halves. Made a fine stool." } },
	},
	{
		Jobs = { "fisherman" },
		Gift = "Fish",
		Now = {
			{ "Mending nets. The river eats them faster than I can tie them." },
			{ "Setting eel traps along the bank. Bamboo tubes. The eels think they're a home." },
			During({ Season = { "Summer" } }, "Readying the cormorants. They fish tonight, by the fire basket."),
			During({ Weather = { "Rain" } }, "Waiting for the water to clear. Nobody catches anything in a muddy river."),
		},
		Lesson = {
			{ "A net is knots, nothing more. Thousands of them, each the same size.", "One knot loose and the fish find it. They always find it." },
			{ "Read the water. Slow, dark pools: the big carp rest there.", "Fast shallows: sweetfish. Fresh ones smell of melon, did you know?" },
		},
		Ask = { "Why fish at night?", "What's the fire on the boats for?" },
		Answer = {
			{ "At night we hang a fire basket over the bow. The fish come up to the light.", "And the cormorants dive. A ring on the neck, so they can't swallow the big ones." },
		},
		Deeper = {
			{ "Cast from the hip, not the shoulder. The net must open like a flower before it hits water.", "Weights on the edge pull it shut. Haul slow, or they slip out under." },
		},
		Retort = {
			{ "Stand in the river at dawn in winter, {Sir}. Then tell me it's simple.", "Three men from this village went out, and the river kept them. Simple." },
		},
		Secret = {
			{ "Never say 'monkey' on the boat. The river takes it as an insult.", "And spit on your first catch before you sell it. My father did, and his father." },
		},
		Try = {
			{ "Throw! ...It landed like a wet futon. One minnow. Well, it's a start." },
			{ "Tie it like this... hm! Small and tight. Not bad for sword hands." },
		},
		Praise = { { "Hm. The water is like an opponent, I suppose. Patient, and it strikes when you're careless." } },
		Master = {
			{ "My uncle taught me the river. One spring the snowmelt came all at once.", "He pushed me onto the bank and the water took his boat. I still fish his pools." },
		},
		Recall = { "Same size knots, cast from the hip.", "The big carp rest in the slow, dark pools." },
		Task = { { "Hold the other end of this net while I find the tear. Taut, not too tight." } },
		Careful = { { "Taut as a koto string. Found three tears, thanks to you." } },
		Quick = { { "You yanked it so hard you found the tears for me. Made two new ones too. Here." } },
		Mess = { { "You tangled yourself in it like a carp. I had to cut you out.", "That's an evening of knots you owe me, {Sir}." } },
		Again = { { "Another torn net. You held it well last time. Same again?" } },
		Tease = { { "Ha! The biggest carp I ever netted. Two swords and all." } },
	},
	{
		Jobs = { "blacksmith" },
		Gift = "Coin",
		Now = {
			{ "Drawing out a hoe blade. Farm tools pay for the rice; swords pay for the pride." },
			{ "Folding steel. Heat, hammer, fold, again. Till my arms forget they're arms." },
			During({ Season = { "Autumn" } }, "Sharpening sickles. Every farmer at once, every harvest."),
		},
		Lesson = {
			{ "Iron sand and charcoal, smelted in the clay furnace three days and nights. That gives the steel.", "Break it, sort it by how it shines: hard pieces for the edge, soft for the spine." },
			{ "Heat it to the color of the morning sun. Not white. White burns the steel.", "That's why I work in the dark corner. You judge heat by eye, and daylight lies." },
		},
		Ask = { "Why fold the steel so many times?", "What's the folding for?" },
		Answer = {
			{ "Folding beats out the slag and spreads the carbon even. Fifteen folds, thousands of layers.", "Too few and it's weak. Too many and the steel goes soft and tired." },
		},
		Deeper = {
			{ "Then the clay: thick on the spine, thin on the edge. Then into the water.", "The edge cools fast and goes hard; the spine stays soft and bends. That gives the curve." },
		},
		Retort = {
			{ "Swing a hammer at the anvil from cockcrow to dusk, then say so.", "The sword at your hip was simple too, I suppose, {Sir}." },
		},
		Secret = {
			{ "The quench water. Every smith keeps its warmth secret. Mine is the warmth of a spring stream.", "A smith who told it once lost his hand for it. Or so the story goes." },
		},
		Try = {
			{ "Swing! ...The sparks went everywhere but where I wanted. Again, slower." },
			{ "Strike with me. One, two... hm! You've an ear for it. Smiths strike to a beat." },
		},
		Praise = { { "Every sword starts at an anvil, {Sir}. You carry my trade on your hip, more or less." } },
		Master = {
			{ "My master forged for a lord's house before it fell. Then he made plough blades till he died.", "He said the plough was the better work. It feeds people. I didn't understand then." },
		},
		Recall = { "Fold to drive out the slag; clay thick on the spine.", "Judge the heat by eye, in the dark." },
		Task = { { "Work the bellows for me. Steady push, steady pull. The fire must breathe evenly." } },
		Careful = { { "Even as a sleeping ox. The color held the whole time. Good." } },
		Quick = { { "You pumped it like a madman! Nearly burned the steel, but it came out. Take this." } },
		Mess = { { "You blew sparks into my eyebrows and the charcoal across the floor.", "I smell burnt hair, {Sir}. Mine." } },
		Again = { { "The bellows want a steady arm again. You've done it before." } },
		Tease = { { "My eyebrows grew back, {Sir}. No thanks to you." } },
	},
	{
		Jobs = { "tofu maker" },
		Gift = "Rice",
		Now = {
			{ "Grinding soybeans. Up before the rooster, like every day of my life." },
			{ "Pressing tofu. Gently, or it weeps." },
			{ "Frying thin tofu for the fox shrine. Inari loves it, they say." },
		},
		Lesson = {
			{ "Soak the beans overnight, grind them with water on the stone, boil the mash.", "Strain it through cloth. The milk becomes tofu; the pulp is okara. Nothing's wasted." },
			{ "The milk sets with nigari, the bitter brine left from making salt.", "Too much and it's hard and bitter. Too little and it's soup." },
		},
		Ask = { "What makes the milk set?", "How does milk turn solid?" },
		Answer = { { "A few drops of nigari, stir once, then leave it alone.", "Stir twice and it breaks. Tofu hates to be fussed over." } },
		Deeper = {
			{ "Ladle the curds into a box lined with cloth, set a weight on it, and wait.", "Then cut it under water. Never in the air. It breaks like a promise." },
		},
		Retort = {
			{ "Then get up in the dark every day of your life and grind beans by hand.", "Even the monks buy my tofu. Ask them if it's simple." },
		},
		Secret = {
			{ "The water. I draw it from the old well by the shrine, never the river.", "Soft water, soft tofu. That's all there is to it, and don't you dare tell anyone." },
		},
		Try = {
			{ "Cut it under the water... clean edges! You've a sword hand after all." },
			{ "Lift it gently... it broke in half. Never mind. That one's my supper." },
		},
		Praise = { { "A clean cut, under water, no hesitation... yes. I suppose there's something in that." } },
		Master = {
			{ "My mother made tofu here before me. She'd hum to the curds. Said they set better.", "I laughed at her. Now I hum too. ...Don't tell anyone that either." },
		},
		Recall = { "Grind, boil, strain, a few drops of nigari.", "Cut it under water, never in the air." },
		Task = { { "Turn the millstone for me. Slow and even, and keep the water trickling in." } },
		Careful = { { "Smooth as silk, that mash. My arms thank you, {Sir}." } },
		Quick = { { "You spun it so fast the mash came out lumpy. It'll do for okara. Here." } },
		Mess = { { "You knocked the whole box into the water tub. Tofu everywhere.", "The neighborhood cats will love you, {Sir}." } },
		Again = { { "The millstone again, if you're willing. You turned it well last time." } },
		Tease = { { "The cats still wait by my door for you, {Sir}. You fed them so well." } },
	},
	{
		Jobs = { "silk farmer" },
		Gift = "Berry",
		Now = {
			{ "Picking mulberry leaves. The worms eat day and night. You can hear them chewing." },
			{ "Sorting cocoons. The white ones fetch the best price." },
			{ "Reeling silk off the cocoons in hot water. My fingers are boiled pink." },
		},
		Lesson = {
			{ "Silkworms eat only mulberry. Fresh leaves, dry, chopped fine while they're small.", "Feed them five times a day. They chew so loud it sounds like rain on the roof." },
			{ "After four sleeps they climb the straw frames and spin. One thread, as long as a village road.", "Then the cocoons go into hot water so we can find the end and reel it." },
		},
		Ask = { "Why the honorific for worms?", "Why call them 'honorable silkworm'?" },
		Answer = {
			{ "They pay our taxes and buy the children's winter clothes.", "You speak kindly of what feeds you. The worms hear it, my grandmother said." },
		},
		Deeper = {
			{ "Keep the sheds warm and quiet. No smoke, no smell of fish, no loud voices. They sulk.", "A cold spring night can kill a whole tray. Some nights we sleep beside them." },
		},
		Retort = {
			{ "Feed a thousand mouths five times a day and night. Then call it simple.", "One sick tray and the whole shed dies. I've cried over worms, {Sir}." },
		},
		Secret = {
			{ "Never sweep the shed while they spin. And keep a cat in it, for the rats.", "The cat's the real silk farmer here. I'm only its servant." },
		},
		Try = {
			{ "Lay the leaves gently... yes. They're eating already. They like you." },
			{ "Find the thread's end in the water... lost it. That takes years, don't worry." },
		},
		Praise = { { "Patience and quiet, maybe. But nobody bows to me for my silk. They bow to whoever wears it." } },
		Master = {
			{ "Two years ago a sickness went through the sheds. White, hard worms. All dead.", "Mother burned the trays and prayed at the shrine for a month. Then we began again." },
		},
		Recall = { "Fresh mulberry, five times a day, and keep it quiet.", "Four sleeps, then they spin." },
		Task = { { "Help me carry mulberry branches to the shed. Shake the dew off first. Wet leaves sicken them." } },
		Careful = { { "Every leaf dry, not one bruised. The worms are singing for you." } },
		Quick = { { "Fast! A few wet ones, but I'll dry them by the brazier. Here." } },
		Mess = { { "You marched into the shed shouting about how quiet it was.", "Half a tray stopped eating. They're sulking at you, {Sir}." } },
		Again = { { "Mulberry branches again. The worms remember you, I swear." } },
		Tease = { { "The worms still sulk when they hear a sword rattle, {Sir}." } },
	},
	{
		Jobs = { "sake brewer" },
		Gift = "Rice",
		Now = {
			{ "Washing polished rice. Every grain, till the water runs clear." },
			During({ Season = { "Autumn", "Winter" } }, "Stirring the starter tank. Winter is for brewing; in summer the rice spoils."),
			{ "Hanging a fresh cedar ball over the door. When it browns, the new sake is ready." },
		},
		Lesson = {
			{ "First koji: steamed rice dusted with mold spores, kept warm in a cedar room two days.", "The mold turns the rice sweet. Then yeast turns sweet into sake." },
			{ "Brewing is a winter trade. Cold keeps the wild molds out.", "The master brewer and his men come down from the mountain villages and stay till spring." },
		},
		Ask = { "Why brew only in winter?", "Why not brew all year?" },
		Answer = {
			{ "In the warm months the wrong things grow. Sour sake, spoiled casks.", "Winter cold is clean. The kami of brewing likes it cold, they say." },
		},
		Deeper = {
			{ "Then the mash, built in three steps over four days: rice, koji, water, each added in thirds.", "Too fast and the yeast drowns. Then a month of bubbling. It smells of pears." },
		},
		Retort = {
			{ "Then stir a tank at the hour of the ox, every night, all winter.", "If a batch goes sour, the whole house eats nothing till spring. Simple." },
		},
		Secret = {
			{ "Sing while you stir. The songs keep the rhythm, and the time. No water clock needed.", "And no natto in the brewery. Its mold kills koji. A brewer won't even eat it." },
		},
		Try = {
			{ "Slow, from the bottom... yes. The paddle's heavier than a sword, eh?" },
			{ "Taste the mash... ha, that face! Too young. Give it three weeks." },
		},
		Praise = { { "A brewer waits longer than a swordsman, {Sir}. Swords don't wait three months." } },
		Master = {
			{ "Our old master brewer could taste which well the water came from.", "When he died we found a batch he'd set aside for his own funeral. Best sake I ever drank." },
		},
		Recall = { "Koji first, then the mash in three steps.", "Brew in winter, and no natto in the brewery." },
		Task = { { "Help me haul these sacks of polished rice in. Off the floor, keep them dry." } },
		Careful = { { "Not a grain spilled, and dry as a temple bell. Good hands." } },
		Quick = { { "You hauled it in at a run! A sack split, but the sparrows needed feeding. Here." } },
		Mess = { { "You knocked the koji tray off the shelf. Spores everywhere.", "If my next batch tastes of your sandals, {Sir}, I'll know why." } },
		Again = { { "More rice to haul, if your back's willing." } },
		Tease = { { "The batch after you spilled the koji? Tasted of feet. I named it after you." } },
	},
	{
		Jobs = { "charcoal burner" },
		Gift = "Wood",
		Now = {
			{ "Stacking oak for the kiln. Charcoal for the smith, the teahouse, the lord's braziers." },
			{ "Watching the smoke. White means wet wood, blue means close, clear means seal it." },
			{ "Waiting. A kiln burns three days. I sleep beside it." },
		},
		Lesson = {
			{ "The wood goes into the earth kiln, packed tight. Light the mouth and let it burn slow, starved of air.", "The wood doesn't burn up. It burns down, into charcoal." },
			{ "Oak gives hard charcoal. It rings like a bell when you strike it. Smiths want that.", "Pine gives quick heat. Teahouses want something that doesn't smoke." },
		},
		Ask = { "How do you know when it's done?", "How can you tell it's ready?" },
		Answer = {
			{ "The smoke tells you. White steam, then yellow, then thin and blue, then nearly clear.", "Clear: seal every hole with clay. Miss it by an hour and you've a kiln of ash." },
		},
		Deeper = {
			{ "Sealed, it cools two days. Open it too soon and the air sets it all ablaze.", "I've lost a whole kiln to impatience. My eyebrows too." },
		},
		Retort = {
			{ "Live alone on a hill, three days awake, breathing smoke. Simple.", "Your teahouse brazier doesn't fill itself, {Sir}." },
		},
		Secret = {
			{ "Talk to the mountain kami before you cut. Ask, don't take.", "And never fell the old trees by the shrine path. A burner who did coughed himself to death." },
		},
		Try = {
			{ "Stack it... too loose. Fire runs through gaps. Tighter, like rice in a bale." },
			{ "Seal that hole with clay... good, good. You don't fear the heat." },
		},
		Praise = { { "Patience, and knowing the moment to strike... ha. I strike with a lump of clay." } },
		Master = {
			{ "My father died up here. Fell asleep with the kiln open, and the smoke took him.", "I never sleep with my back to the kiln. Never." },
		},
		Recall = { "A slow burn, starved of air; read the smoke.", "Seal it when the smoke runs clear." },
		Task = { { "Help me carry charcoal down to the cart. It's light, but it breaks if you drop it." } },
		Careful = { { "Not a piece cracked. The smith pays for whole pieces. You've earned something." } },
		Quick = { { "Down the hill like a boar! Half of it broken. Well, the teahouse takes small pieces. Here." } },
		Mess = { { "You juggled them. Charcoal does not juggle, {Sir}.", "You're blacker than my kiln. The village children will run." } },
		Again = { { "Charcoal for the cart again, if your back's up to it." } },
		Tease = { { "The charcoal juggler! Your face stayed black for three days, they say." } },
	},
	{
		Jobs = { "peddler" },
		Gift = "Apple",
		Now = {
			{ "Restocking my box: needles, combs, hairpins, charms, and medicine from the north." },
			{ "Counting Tetsu. The road is long and the margins are thin." },
			During({ Season = { "Summer" } }, "Selling charms and paper fans for the Obon dances. Everyone wants one."),
		},
		Lesson = {
			{ "A peddler sells the road. News from three villages comes with every comb.", "People buy from someone they've talked to. So you talk. And you remember names." },
			{ "Carry light, carry what's rare. Needles from the city, not rice. Every village has rice." },
		},
		Ask = { "How do you know what will sell?", "What sells best?" },
		Answer = {
			{ "Charms before festivals, medicine before the rains, combs before New Year.", "And anything the next village doesn't have yet. That's the whole trade." },
		},
		Deeper = {
			{ "Never haggle with the headman's wife. Give her the price and add a ribbon free.", "She'll send every woman in the village to you." },
		},
		Retort = {
			{ "Walk thirty ri with a box on your back through bandit hills. Simple.", "I sleep in barns and smile at people who cheat me. Try that, {Sir}." },
		},
		Secret = {
			{ "Always leave a village with one thing unsold. Then they're waiting for you next time.", "And keep your real coin in your sandal. Bandits search the purse." },
		},
		Try = {
			{ "Sell her the comb... she walked off. You looked at her like she owed you money." },
			{ "Praise the carving... oh, nicely done! You could sell sand to the dunes." },
		},
		Praise = { { "Reading people and striking first? Ha! Maybe I'd have made a swordsman." } },
		Master = {
			{ "I started as a carrier for an old medicine seller. He knew every village on three roads.", "He died in a snowed-in pass. I walk his route now, with his box." },
		},
		Recall = { "Sell the road, and remember every name.", "Leave one thing unsold." },
		Task = { { "Help me repack my box. Heavy things low, breakables wrapped, charms on top for show." } },
		Careful = { { "Neat as a shrine offering! Nothing will rattle for a week." } },
		Quick = { { "Thrown in like a thief's loot! But it shuts. I'll sort it on the road. Here." } },
		Mess = { { "You dropped the box. Hairpins in the ditch, and a charm against foxes... in a fox hole.", "That's bad luck, {Sir}. For the fox, I hope." } },
		Again = { { "My box needs packing again. Your hands were tidy last time." } },
		Tease = { { "I'm still finding hairpins in that ditch, {Sir}." } },
	},
	{
		Jobs = { "cooper" },
		Gift = "Wood",
		Now = {
			{ "Shaving cedar staves for a sake cask. The brewery wants twenty by winter." },
			{ "Plaiting bamboo hoops. They hold the barrel together, not glue." },
			{ "Mending the bathhouse tub. It weeps at every seam." },
		},
		Lesson = {
			{ "Cedar staves, each shaved curved, stood up in a ring.", "Then bamboo hoops, plaited and driven down tight. No glue, no nails." },
			{ "A tub must hold water before it holds anything. Fill it and watch the seams.", "If it weeps, the staves weren't true. Back to the plane." },
		},
		Ask = { "How does it hold water without glue?", "Why doesn't it leak?" },
		Answer = {
			{ "The wood swells when wet and locks itself tight. The hoops keep it squeezed.", "A new tub leaks for a day, then it seals. Like a stubborn old man." },
		},
		Deeper = {
			{ "The hoop's the hard part: split bamboo, plaited on a frame, driven down with mallet and drift.", "Too tight and the stave cracks. Too loose and it falls apart in the sun." },
		},
		Retort = {
			{ "Then fill a cask with sake and pray it doesn't leak in the lord's cellar.", "If it does, it's my head, {Sir}, not yours." },
		},
		Secret = {
			{ "Cedar from the north slope only. The grain's tighter, and it gives the sake its scent.", "The brewer says it's his rice. It's my cedar." },
		},
		Try = {
			{ "Set the stave... wrong way round. The curve goes out, {Sir}. Out." },
			{ "Drive the hoop down... hm! It sat. First try. That's luck or talent." },
		},
		Praise = { { "Holding things together under pressure? Ha. I suppose a sword doesn't do that." } },
		Master = {
			{ "My master made the tubs for the temple's sacred water. Not a drop lost in forty years.", "I made one for the shrine last spring. It leaked on the altar. I'll fix it if it kills me." },
		},
		Recall = { "Cedar staves, bamboo hoops, no glue.", "The wood swells and seals itself." },
		Task = { { "Hold the staves in a ring while I slip the hoop over. All at once. Don't let one fall." } },
		Careful = { { "Not one fell! A barrel on the first try. That's rare, {Sir}." } },
		Quick = { { "You squeezed so hard it sprang together. And apart. Then together. Here." } },
		Mess = { { "The staves burst out like a firework. One hit {Someone}'s dog.", "The dog's fine. My pride is not." } },
		Again = { { "Staves need holding again, if your arms are free." } },
		Tease = { { "{Someone}'s dog still runs when it sees you, {Sir}." } },
	},
	{
		Jobs = { "sandal maker" },
		Gift = "Coin",
		Now = {
			{ "Twisting straw for travel sandals. A traveler wears out a pair in three days." },
			{ "Plaiting sandal thongs. A pair by lunch, if nobody talks to me." },
			During({ Season = { "Winter" } }, "Weaving straw snow boots. Nobody wants sandals in this."),
		},
		Lesson = {
			{ "Rice straw, beaten soft with a mallet, then twisted into cord.", "Four cords on the toe hook, weave across, back and forth, tight." },
			{ "Travel sandals tie at the ankle. House sandals slip on.", "Travelers need the ankle ties, or the mud keeps their sandals." },
		},
		Ask = { "Why don't they last longer?", "Why do sandals wear out so fast?" },
		Answer = {
			{ "Straw is cheap and the road is hard. You leave the old pair at a roadside shrine.", "Better a sandal that's cheap to replace than a foot that's broken." },
		},
		Deeper = {
			{ "Beat the straw wet, so it doesn't snap. Wet straw is willing.", "Then plait thick under the toes. That's where the road bites." },
		},
		Retort = {
			{ "Walk to the capital barefoot, {Sir}. Then come back and thank me.", "Every foot in this village stands on my work. Including yours." },
		},
		Secret = {
			{ "A twist of cloth woven into the toe stops blisters. Travelers pay double for it.", "I learned it from a pilgrim who'd walked to all eighty-eight temples." },
		},
		Try = {
			{ "Twist the straw... it unraveled. Roll it against your palm, not your fingers." },
			{ "Weave a few rows... not bad! Lopsided, but a horse could wear that." },
		},
		Praise = { { "A swordsman's feet matter more than the sword, they say. Without good footing, you're dead." } },
		Master = {
			{ "My grandmother made sandals blind, by touch, till she was eighty.", "She said the straw tells you. I still don't hear it the way she did." },
		},
		Recall = { "Beat the straw wet, plait thick under the toes.", "Ankle ties for the road." },
		Task = { { "Beat this straw for me. Wet it, lay it on the stone, mallet, turn, mallet." } },
		Careful = { { "Soft as a cat's ear. That'll make sandals for a lord." } },
		Quick = { { "You pounded it to bits! Enough left for a child's pair. Here." } },
		Mess = { { "You beat the straw... and my toe. With the mallet.", "I'll be limping in my own sandals for a week, {Sir}." } },
		Again = { { "Straw needs beating again. You did it soft as silk last time." } },
		Tease = { { "My toe forgives you, {Sir}. My toenail doesn't." } },
	},
	{
		Jobs = { "ferryman" },
		Gift = "Fish",
		Now = {
			{ "Poling travelers across. The river changes its mood by the hour." },
			{ "Caulking the boat with cedar bark and oil. She leaks like a basket." },
			During({ Weather = { "Rain" } }, "Waiting for the river to drop. Nobody crosses in this flood."),
		},
		Lesson = {
			{ "You don't row this river. You pole: push off the bottom, walk the length of the boat.", "The current wants the boat downstream. You lean upstream and argue with it." },
			{ "Read the color. Brown water is fast and full of logs. Green is deep and safe.", "White means rocks. Stay off the white." },
		},
		Ask = { "Do you cross in floods?", "What happens when the river floods?" },
		Answer = {
			{ "When the water reaches the mark on that post, the crossing closes. Lord's order.", "Travelers pile up at the inns for days. The innkeepers love floods. I don't." },
		},
		Deeper = {
			{ "Heavy loads in the middle, people at the ends, horses never. Horses panic.", "And take the fare before you cross. On the far bank, they forget." },
		},
		Retort = {
			{ "Pole a boat full of drunk pilgrims across in the spring flood. Then laugh.", "I've pulled bodies out of this river, {Sir}. Not one was laughing." },
		},
		Secret = {
			{ "Toss a coin to the river god on the first crossing each day.", "The kappa likes cucumbers better, though. I keep one in the boat. Just in case." },
		},
		Try = {
			{ "Push the pole... the boat spun in a circle. The river is laughing at you." },
			{ "Push, walk, push... not bad! You lean into it like you've done this before." },
		},
		Praise = { { "Balance and timing, yes. And knowing when not to fight." } },
		Master = {
			{ "My father ferried here, and his father. A lord's procession once crossed with us.", "Fourteen trips, all day, nobody allowed to look up. My father swore the lord sneezed." },
		},
		Recall = { "Pole off the bottom, lean upstream.", "Stay off the white water." },
		Task = { { "Help me bail the boat. Scoop fast, she fills while we talk." } },
		Careful = { { "Dry as a temple floor. She'll float a week now." } },
		Quick = { { "You threw half the river over my head! Boat's empty, though. Here." } },
		Mess = { { "You tipped her over. With you in her. And the bucket floated off.", "I fished you out first, then the bucket. Don't ask which was quicker." } },
		Again = { { "She's filled up again. You bailed her well last time." } },
		Tease = { { "The river remembers you, {Sir}. So does my bucket." } },
	},
	{
		Jobs = { "porter" },
		Gift = "Coin",
		Now = {
			{ "Resting between loads. Two baskets on a pole, the highway all day." },
			{ "Waiting at the post station for the next load. And for my knees to stop shouting." },
		},
		Lesson = {
			{ "Two baskets, one pole. Balance it on the shoulder bone, not the neck.", "Walk with a little bounce, with the pole. Fight the bounce and your back breaks." },
			{ "Porters chant on the hills. It keeps the step together.", "Without it, two men carrying a palanquin tread on each other's heels." },
		},
		Ask = { "How far do you walk in a day?", "How far can you carry a load?" },
		Answer = {
			{ "Ten ri on the flat, on a good day. Five on the passes.", "Post station to post station, then another porter takes it on. Like a bucket chain." },
		},
		Deeper = {
			{ "Wrap your calves tight so the blood doesn't pool. Change shoulders without stopping.", "And never set a load down in a puddle. The merchant docks your pay." },
		},
		Retort = {
			{ "Carry a merchant's chest over the pass in snow. Then call it simple.", "My shoulders are rope and my knees are gravel, {Sir}." },
		},
		Secret = {
			{ "Moxa on the knee point, three fingers below the kneecap. The old porters swear by it.", "Burn it and you walk another ten years. I'm on my fourth burn." },
		},
		Try = {
			{ "Lift the pole... you staggered like a drunk at Obon. Again. Find the middle." },
			{ "A few steps, bounce with it... yes, yes! There." },
		},
		Praise = { { "A strong back and an even breath. Maybe I'd have made a fine samurai, eh?" } },
		Master = {
			{ "My brother carried with me. He fell on the ice at the pass three winters ago.", "I carry his share of loads to feed his children. So no, I don't rest much." },
		},
		Recall = { "The pole on the shoulder bone; bounce with it.", "Chant on the hills, change shoulders walking." },
		Task = { { "Carry this basket to the end of the road for me. My shoulder's raw." } },
		Careful = { { "Nothing broken, and you didn't even sweat. Here's your fair cut." } },
		Quick = { { "Ran it there! A few eggs broke, but the merchant never counts. Here." } },
		Mess = { { "You balanced it on one finger to show off. It went in the ditch.", "Those were the merchant's pickled plums, {Sir}. Were." } },
		Again = { { "Another basket waiting. Are your shoulders up to it?" } },
		Tease = { { "The ditch still smells of pickled plums, {Sir}. Everyone knows why." } },
	},
	{
		Jobs = { "woodcutter" },
		Gift = "Wood",
		Now = {
			{ "Felling cedar. The lord marks which trees we may cut; the rest are his." },
			During({ Season = { "Autumn", "Winter" } }, "Splitting firewood for winter. Everyone wants it at once."),
			{ "Sharpening the axe. A dull axe is how woodcutters lose feet." },
		},
		Lesson = {
			{ "Look where it wants to fall first: the lean, the heavy branches, the wind.", "Cut a notch on that side, then cut from behind. It falls where you told it." },
			{ "Split along the grain, never against it. Find the crack, set the wedge, let the wood do it." },
		},
		Ask = { "Why does the lord mark the trees?", "Can't you cut any tree you like?" },
		Answer = {
			{ "The forests are the lord's. Cedar and cypress are counted, like rice.", "Cut an unmarked one and it's a fine. Cut a sacred one and it's worse." },
		},
		Deeper = {
			{ "Cut in winter, when the sap is low. The wood dries clean. Summer wood rots and splits.", "And leave the young ones. Cut them all and your grandchildren starve." },
		},
		Retort = {
			{ "A falling cedar doesn't care about your sword, {Sir}. It flattens you all the same.", "Swing an axe from dawn, then tell me how your arms feel." },
		},
		Secret = {
			{ "Before I fell an old one, I bow and pour sake at the roots.", "Trees with straw rope around them belong to the kami. Touch one and the forest turns on you." },
		},
		Try = {
			{ "Swing... thunk. Stuck. It's not a sword, {Sir}. Don't slice. Chop." },
			{ "Split it... clean in two! Ha, you've a woodcutter's eye." },
		},
		Praise = { { "An axe and a sword both want the right angle. Only my enemy doesn't strike back." } },
		Master = {
			{ "A cedar fell wrong once and pinned my uncle. Twelve of us lifted it with ropes.", "He walks with a stick now and tells everyone it was a bear." },
		},
		Recall = { "A notch on the side it falls, then cut from behind.", "Split along the grain and let the wedge work." },
		Task = { { "Stack this split wood under the eaves. Bark up, so the rain runs off." } },
		Careful = { { "Neat as a temple wall. It'll dry clean by the first snow." } },
		Quick = { { "Thrown in a heap! It'll dry. Mostly. Here." } },
		Mess = { { "You knocked the whole stack down on my axe handle. Snapped it.", "Now I need to carve a new handle. With what, {Sir}?" } },
		Again = { { "More wood to stack. You built it neat as a wall last time." } },
		Tease = { { "My new axe handle's fine, {Sir}. I carved your name in it. As a warning." } },
	},
	{
		Jobs = { "potter" },
		Gift = "Coin",
		Now = {
			{ "Throwing bowls on the wheel. Kick it with the foot, shape with the hands." },
			{ "Waiting on the kiln. The firing takes two days, and I can't sleep through it." },
		},
		Lesson = {
			{ "First the clay: wedge it, fold and press, a hundred times, till there's no air in it.", "One bubble and the pot bursts in the kiln. It takes its neighbors with it." },
			{ "On the wheel you center the clay before anything else.", "If it's off center, everything after is off. Like a life, my teacher said." },
		},
		Ask = { "Why are some bowls rough on purpose?", "Why make crooked bowls?" },
		Answer = {
			{ "The tea masters like them rough, crooked, one of a kind. Quiet beauty, they call it.", "I made a perfect bowl once and they wouldn't buy it. So now I make crooked ones." },
		},
		Deeper = {
			{ "Ash glaze: wood ash from the kiln, washed and mixed with clay.", "The fire decides the color. You open the kiln and see what the gods made of your work." },
		},
		Retort = {
			{ "Then sit at the wheel. I'll watch the clay fly across the room.", "Your rice bowl came from somewhere, {Sir}." },
		},
		Secret = {
			{ "A cracked bowl isn't finished. Mend it with lacquer and gold and it's worth more than new.", "The mend shows. That's the point. Where it broke is part of it now." },
		},
		Try = {
			{ "Touch the spinning clay... it flew into the wall. Now you know about centering." },
			{ "Shape a little cup... lopsided! The tea masters will fight over it." },
		},
		Praise = { { "A still center and everything moving around it. Yes, maybe there's a Way in it." } },
		Master = {
			{ "My teacher threw his pots in the river when they weren't good enough. Most of them.", "I fished one out once. It's my best bowl, and he never knew." },
		},
		Recall = { "Wedge out the air, center before anything.", "Mend the crack with gold." },
		Task = { { "Help me carry these unfired bowls to the kiln. They're dry, but fragile as eggshells." } },
		Careful = { { "All of them, and not a crack. The kiln gods will be kind." } },
		Quick = { { "You ran with them! Two cracked. I'll mend them with gold and charge double. Here." } },
		Mess = { { "You stacked them in a tower to save trips. The tower fell.", "That was a week's work, {Sir}. Now it's shards for the garden path." } },
		Again = { { "Bowls for the kiln again. Your hands were gentle as a nun's last time." } },
		Tease = { { "My garden path is lovely now, {Sir}. Paved with my best bowls." } },
	},
	{
		Jobs = { "umbrella maker" },
		Gift = "Coin",
		Now = {
			{ "Gluing paper to bamboo ribs. Fifty ribs on a good umbrella." },
			{ "Oiling umbrella paper. Persimmon juice, then oil, so the rain runs off." },
			During({ Weather = { "Rain" } }, "Selling more than I can make. The rain kami is my best customer."),
		},
		Lesson = {
			{ "Split one bamboo pole into all the ribs, so they fit back together as they grew.", "Then washi paper glued on with starch, folded with the ribs." },
			{ "The paper's oiled, then dried in the sun, open in rows. Like a field of flowers." },
		},
		Ask = { "Why must the ribs come from one pole?", "Why split one pole for all the ribs?" },
		Answer = {
			{ "Ribs from one pole close neatly; they grew together. Mix them and it won't fold.", "Like a family. Mix in strangers and it never quite closes." },
		},
		Deeper = {
			{ "Persimmon tannin makes the paper tough. Then oil, then many days of sun.", "A good umbrella outlasts its owner's sandals ten times over." },
		},
		Retort = {
			{ "Then stand in the rain without one, {Sir}. I'll wait under mine.", "Fifty ribs, each split by hand. Simple, yes." },
		},
		Secret = {
			{ "An umbrella that lives a hundred years grows one eye and hops about at night.", "So I burn the old ones at the temple. Better safe." },
		},
		Try = {
			{ "Split the bamboo... crooked. That rib goes in the fire." },
			{ "Fold it closed... it closed! Like a flower at dusk. Lovely." },
		},
		Praise = { { "Paper and bamboo that hold back the sky? Yes, there's something to it." } },
		Master = {
			{ "My master made the long red umbrellas for a lord's procession.", "One blew away on the highway. He chased it a whole ri, and caught it. He still tells it." },
		},
		Recall = { "All the ribs from one pole; persimmon and oil on the paper.", "Burn the old umbrellas before they hop." },
		Task = { { "Help me spread these umbrellas in the sun to dry. Open, in rows, careful with the paper." } },
		Careful = { { "Not a single tear. Like a flower field! Good work." } },
		Quick = { { "Fast! One got a thumb through it. I'll patch it. Here." } },
		Mess = { { "You opened one with a flourish, like a fan dance. The wind took it.", "It's in the river now. Probably growing an eye as we speak." } },
		Again = { { "Umbrellas to dry again. You laid them out like flowers last time." } },
		Tease = { { "Seen a one-eyed umbrella hopping by the river, {Sir}? It's looking for you." } },
	},
	{
		Jobs = { "lantern maker" },
		Gift = "Coin",
		Now = {
			During({ Season = { "Summer" } }, "Pasting paper on lantern frames. Obon is near and every house wants new ones."),
			{ "Painting the shrine's name on a lantern. One stroke at a time." },
			{ "Bending bamboo strips for a frame. Gently, or they snap." },
		},
		Lesson = {
			{ "A thin bamboo strip, spiraled round a wooden form. Paste washi over it, strip by strip.", "Dry, you pull the form out in pieces. The lantern folds flat, like a bellows." },
			{ "Paper lanterns for the street, stone ones for the shrine, floating ones for Obon.", "The floating ones carry the dead back over the river. I make those with care." },
		},
		Ask = { "Why paint characters on them?", "What do the characters mean?" },
		Answer = {
			{ "A lantern is a sign: the shop's name, the shrine's, a family crest.", "At night people know you by your lantern. The teahouse's says 'Sake'. It sells." },
		},
		Deeper = {
			{ "The ink must be bold. Thin ink looks weak with the light behind it.", "One stroke, no going back. Like a sword, I've heard." },
		},
		Retort = {
			{ "Walk the road at night without one, {Sir}, and see what finds you.", "Paper and light. Simple. Everything beautiful is simple." },
		},
		Secret = {
			{ "Never light an Obon lantern from another lantern. The spirits get confused.", "And paint the last stroke after sunset. That's when a lantern wakes up." },
		},
		Try = {
			{ "Paste the paper... wrinkled. It'll look like an old man's face when it's lit." },
			{ "Paint the character... bold! A bit wobbly, like a drunk monk, but bold." },
		},
		Praise = { { "One stroke, no turning back. Ha, yes. We both live by that." } },
		Master = {
			{ "My mother made the floating lanterns. The year she died, I made hers myself.", "It drifted out farther than all the others. I like to think she was showing off." },
		},
		Recall = { "Spiral the bamboo, paste the washi, pull the form.", "Bold ink, one stroke." },
		Task = { { "Hold the frame steady while I paste the paper on. Turn it slowly when I nod." } },
		Careful = { { "Turned just right. Not one wrinkle. That's a lantern for the shrine." } },
		Quick = { { "You spun it like a top! Some wrinkles. It'll do for a back alley. Here." } },
		Mess = { { "You squeezed it flat. And then you sat on it.", "It's a lantern for a very thin ghost now, {Sir}." } },
		Again = { { "The frame needs holding again. You turned it smooth last time." } },
		Tease = { { "I hung the one you sat on by my door. The ghosts complain, {Sir}." } },
	},
	{
		Jobs = { "cook" },
		Gift = "Meat",
		Now = {
			{ "Simmering dashi. Kelp and dried bonito, and never let it boil." },
			{ "Making soba for the evening. Flour, water, and the knife." },
			During({ Time = { "Evening", "Night" } }, "Grilling skewers. The smell brings guests better than any lantern."),
		},
		Lesson = {
			{ "Everything starts with dashi. Kelp soaked cold, warmed, taken out before the water boils.", "Then shaved bonito, a moment, strain. Boil the kelp and it turns slimy and bitter." },
			{ "Soba: buckwheat flour, a little wheat to bind, cold water. Knead, roll thin, fold, cut.", "Every strand the same width, or they cook unevenly." },
		},
		Ask = { "Why not just boil it all together?", "Why so many steps for a broth?" },
		Answer = {
			{ "Each thing gives its best at its own heat. The kelp wants it gentle; the bonito, a moment.", "Rush it and the soup tastes of hurry." },
		},
		Deeper = {
			{ "The knife: pull it, don't press. A cook sharpens every morning before the rice.", "Fish is cut in one stroke. Saw at it and the flesh weeps." },
		},
		Retort = {
			{ "Feed forty porters at once on a festival day. Then say simple.", "Cook your own supper, then, {Sir}. I'll watch the fire take the teahouse." },
		},
		Secret = {
			{ "A pinch of salt in the sweet bean paste. Sweet wants salt.", "And the rice is everything. Wash it till the water's clear, soak it, never lift the lid." },
		},
		Try = {
			{ "Cut the soba... thick as udon. Actually, that's udon. You made udon." },
			{ "Shave the bonito... fine shavings! They curl like they're dancing. Good." },
		},
		Praise = { { "Sharp blade, clean cut, one stroke. My knife and your sword are cousins." } },
		Master = {
			{ "I learned in an inn kitchen on the highway, scrubbing pots for three years.", "The head cook beat me with a ladle. On my last day, he gave me his knife." },
		},
		Recall = { "Kelp out before the water boils.", "Pull the knife, don't press." },
		Task = { { "Wash this rice for me. Swirl, drain, again, till the water runs clear." } },
		Careful = { { "Clear as spring water. That rice will shine. Here, eat something." } },
		Quick = { { "You swished half of it down the drain! The rest is clean. Here." } },
		Mess = { { "You washed it with soapberry. Soap. In the rice.", "Tonight's rice will bubble, {Sir}. {Okami} will hear of it." } },
		Again = { { "Rice to wash again. You washed it clear last time." } },
		Tease = { { "The guests still talk about the bubbling rice, {Sir}. Thanks to you." } },
	},
	{
		Jobs = { "weaver" },
		Gift = "Bandage",
		Now = {
			{ "At the loom. Clack, clack. Ten feet a day, if no one interrupts." },
			{ "Spinning thread. Hemp for summer, cotton for the rest of the year." },
			{ "Dyeing in the indigo vat. My hands are blue to the wrist." },
		},
		Lesson = {
			{ "The warp goes on first: hundreds of threads, each tied, each at the same tension.", "Then the shuttle carries the weft across and the beater pushes it home. Clack." },
			{ "The indigo vat is alive. It ferments, it stinks, you feed it lime and bran.", "Dip the cloth, pull it out green, and watch it turn blue in the air." },
		},
		Ask = { "How long does one kimono take?", "How long to weave a bolt?" },
		Answer = {
			{ "One bolt makes one kimono. Two weeks, if the children let me.", "With the pattern dyed into the thread first, two months." },
		},
		Deeper = {
			{ "For a pattern, you bind the thread before dyeing, so the pattern hides in it.", "Then you weave, and it appears row by row, like a face out of the fog." },
		},
		Retort = {
			{ "Then sit at the loom till your back's a hook, {Sir}. Then we'll talk.", "The silk you wear on festival days. Simple." },
		},
		Secret = {
			{ "At Tanabata the Weaver Princess crosses the sky to meet her love. I leave her a thread.", "My weaving is always best the week after. She takes care of her own." },
		},
		Try = {
			{ "Throw the shuttle... it flew off the loom and hit the cat. Gently, gently." },
			{ "Push the beater... even! Clack. Now do it a thousand more times." },
		},
		Praise = { { "A rhythm in the body and no wasted motion... maybe. But my loom never killed anyone." } },
		Master = {
			{ "My grandmother wove her own burial kimono. It took her a whole winter.", "When she died, we found my name woven into the hem. I keep it folded, unused." },
		},
		Recall = { "Even tension on the warp, beat the weft home.", "Indigo turns blue in the air." },
		Task = { { "Hold this skein while I wind it. Arms out, keep them still, don't let it tangle." } },
		Careful = { { "Not a tangle! Patient arms. Here, take this. You'll need it on the road." } },
		Quick = { { "Fast, but you let it tangle at the end. I'll pick it out. Here." } },
		Mess = { { "You tried to wind it yourself. Now you're wrapped like a cocoon.", "I'll cut you out, {Sir}. But that thread goes on your bill." } },
		Again = { { "Another skein to hold. You've the patience for it." } },
		Tease = { { "My little silk moth! Come to be wrapped up again, {Sir}?" } },
	},
	{
		Jobs = { "seamstress" },
		Gift = "Bandage",
		Now = {
			{ "Unpicking a kimono to wash it. Every seam out, then sewn back in." },
			During({ Season = { "Autumn", "Winter" } }, "Sewing a padded winter jacket. Cotton batting between the layers."),
			{ "Patching a farmer's jacket with running stitches, to make it last another year." },
		},
		Lesson = {
			{ "A kimono is cut from one bolt, in straight lines, with no waste. Seven pieces.", "We sew it loosely, with running stitches, so it can be unpicked and washed." },
			{ "Running stitches in rows, white on indigo. It makes old cloth strong.", "Farmers' wives sew patterns into it, waves or hemp leaves, for luck." },
		},
		Ask = { "Why take it apart to wash it?", "Why unpick a kimono to wash it?" },
		Answer = {
			{ "Silk can't be washed whole. Unpick it, wash each panel, stretch it on boards to dry.", "Then sew it back. Every year. A good kimono outlives the woman who wears it." },
		},
		Deeper = {
			{ "Hold the needle still and move the cloth onto it. Many stitches at once.", "My stitches are the length of a grain of rice. Each one." },
		},
		Retort = {
			{ "Then mend your own clothes, {Sir}. They need it.", "Sew a wedding kimono by candlelight the night before the procession. Simple." },
		},
		Secret = {
			{ "On a baby's kimono, sew a special stitch on the back. It keeps evil from creeping up behind.", "Grown-ups have eyes in the backs of their heads. Babies need help." },
		},
		Try = {
			{ "A few stitches... like a drunk centipede walked across it. Again, smaller." },
			{ "Careful, now... hm, even! Your hands are steadier than they look." },
		},
		Praise = { { "A thousand small stitches make something strong. A thousand small cuts... no, I'd rather not." } },
		Master = {
			{ "I sewed my sister's wedding kimono when I was fourteen. My first.", "The sleeve came off during the ceremony. She still laughs about it. I don't." },
		},
		Recall = { "Straight cuts, loose stitches, unpick to wash.", "A stitch on a baby's back, against evil." },
		Task = { { "Thread these needles for me. My eyes aren't what they were." } },
		Careful = { { "All threaded! Sharp eyes, steady hands. Take these strips, for wounds on the road." } },
		Quick = { { "Fast fingers! Two you threaded twice. Never mind. Here." } },
		Mess = { { "You stabbed yourself. Three times. And bled on the white silk.", "Well, now it's a red and white kimono. Festive." } },
		Again = { { "Needles to thread again? Your eyes were sharp last time." } },
		Tease = { { "The red and white kimono sold, {Sir}! The buyer said it had a story." } },
	},
	{
		Jobs = { "teahouse maid" },
		Gift = "Apple",
		Now = {
			{ "Serving tea and dango to travelers. And listening, and smiling." },
			{ "Sweeping the doorstep. A clean doorway brings guests in." },
			During({ Time = { "Evening", "Night" } }, "Warming sake for the porters. They tip better when it's hot."),
		},
		Lesson = {
			{ "Serve with both hands, the cup turned so the guest sees its best face.", "Bow, set it down, don't stand over them. Then remember how they take it." },
			{ "Remember names, and what each guest likes. A porter wants it quick, a pilgrim wants it quiet.", "A ronin wants you not to ask questions." },
		},
		Ask = { "Why turn the cup before serving?", "Why do you turn the cup?" },
		Answer = {
			{ "So the guest sees the cup's best face. And the guest turns it away again, out of modesty.", "Two people being polite to a cup. That's tea." },
		},
		Deeper = {
			{ "Water just off the boil for coarse tea, cooler for the good leaves. Too hot turns it bitter.", "And never fill a cup to the brim. A full cup means: drink and leave." },
		},
		Retort = {
			{ "Smile at a drunk samurai for an hour while he tugs at your sleeve. Simple.", "{Okami} would like a word with you, {Sir}. So would my tray." },
		},
		Secret = {
			{ "The teahouse's secret is the sweets, not the tea. Sweet first, and the bitter tastes better.", "And when a guest says 'just one more', bring the bill with it." },
		},
		Try = {
			{ "Pour... to the brim! The guest just got up and left. Ha!" },
			{ "Set it down, turned... lovely! A guest would think you'd done it for years." },
		},
		Praise = { { "Grace, watching people, knowing when to step in... yes! Just like a swordsman." } },
		Master = {
			{ "{Okami} took me in when I was twelve, after my parents died of the fever.", "She taught me to bow so nobody sees you cry. I'm very good at bowing." },
		},
		Recall = { "Turn the cup so the guest sees its best face.", "Never fill a cup to the brim." },
		Task = { { "Help me carry these trays out. Tea on the left, sake on the right. Don't mix them up." } },
		Careful = { { "Not a drop spilled, and every guest got the right cup. Here, a little something." } },
		Quick = { { "So fast! Only one porter got tea instead of sake. He nearly cried. Here." } },
		Mess = { { "You served the monk sake and the drunk tea. The drunk sobered up and wants his coin back.", "The monk asked for seconds, though." } },
		Again = { { "The trays are piling up again! You carried them so nicely last time." } },
		Tease = { { "The monk still asks after you, {Sir}. He says you have a gift." } },
	},
	{
		Jobs = { "herb seller" },
		Gift = "Bandage",
		Now = {
			{ "Drying mugwort for moxa. The doctor buys it by the bundle." },
			{ "Sorting roots. Ginseng, fishwort, and a few I shouldn't sell." },
			{ "Grinding medicines. Bitter, all of them. That's how you know they work." },
		},
		Lesson = {
			{ "Mugwort: the underside of the leaf is soft wool. Dry it, rub it, and that's moxa for the doctor.", "Fishwort, the one that stinks of fish, for boils. The cure for ten ills, they call it." },
			{ "Pick in the morning, after the dew, before the sun. The leaves are strongest then.", "And never take every plant from one spot. Leave the mother plants." },
		},
		Ask = { "Do you sell poisons?", "Which ones are poison?" },
		Answer = {
			{ "Aconite. Purple hooded flowers, very pretty. Hunters put it on arrows.", "I don't sell it. But I know where it grows. Everyone should know that." },
		},
		Deeper = {
			{ "Fresh herbs go on wounds; dried ones go in the pot. Boil some, steep others.", "And ask the doctor before mixing. Two good herbs can make one bad drink." },
		},
		Retort = {
			{ "Then when your wound festers, {Sir}, don't come to me.", "Doctor {Doctor} learned half of what he knows from my grandmother. Simple." },
		},
		Secret = {
			{ "Chew a plantain leaf and press it on a cut. It stops the bleeding till you reach help.", "A swordsman should know that. Most don't. They know how to make cuts, not close them." },
		},
		Try = {
			{ "Smell the root... that's not ginseng, {Sir}. That's a radish. Keep trying." },
			{ "Pick out the mugwort... right! The soft underside. You've a nose for it." },
		},
		Praise = { { "Knowing the body, where it breaks... ha. I mend what swordsmen break, {Sir}." } },
		Master = {
			{ "My grandmother was called a witch once. Then a lord's son fell sick and she cured him.", "After that they called her a saint. Same woman, same herbs. People are funny." },
		},
		Recall = { "Pick after the dew and leave the mother plants.", "A plantain leaf on a cut." },
		Task = { { "Help me tie these bundles to dry. Stems up, heads down, not too tight or they mold." } },
		Careful = { { "Neat bundles, good air between them. Here, wrappings for wounds. You'll need them." } },
		Quick = { { "Tied in a hurry, some too tight. They'll mold a little. Here." } },
		Mess = { { "You mixed the fishwort in with the mint. The tea will taste of fish.", "Doctor {Doctor} will be thrilled, {Sir}." } },
		Again = { { "Bundles to tie again? You've the hands for it." } },
		Tease = { { "The fish-mint tea, {Sir}! Doctor {Doctor} still asks who invented it." } },
	},
	{
		Jobs = { "guard" },
		Gift = "Meat",
		Now = {
			{ "Watching the road. Counting who comes, who goes, and who doesn't come back." },
			During({ Time = { "Evening", "Night" } }, "Checking the clappers and the night lantern. Fire watch tonight."),
			{ "Taking down a notice from the magistrate. Someone drew a pig on it." },
		},
		Lesson = {
			{ "The Shinsengumi carries the jitte, not the sword. An iron rod with a hook. It catches a blade and breaks a wrist.", "We take them alive. The magistrate wants a confession, not a corpse." },
			{ "Night patrol: two wooden clappers, struck at every corner. 'Mind the fire!'", "A fire in a village of straw roofs takes everything. Thieves come second." },
		},
		Ask = { "Why not carry a real sword?", "Why the iron rod instead of a blade?" },
		Answer = {
			{ "A watchman who kills is a murderer with a badge. We bring them in.", "The hook catches the blade. Twist, and the sword goes flying. Then the rope." },
		},
		Deeper = {
			{ "The rope: tie them so they can walk but not run. Even the knots show rank.", "It takes a year to learn the knots. I still get the rank wrong sometimes." },
		},
		Retort = {
			{ "Stand all night in the rain while drunk ronin call you a dog. Simple.", "I've caught people like you, {Sir}. That part's simple." },
		},
		Secret = {
			{ "Watch the hands, not the eyes. Eyes lie. Hands go to the hilt first.", "And never stand under the eaves at night. Someone always throws something from upstairs." },
		},
		Try = {
			{ "Catch the staff with the hook... caught! Now twist... and you dropped it." },
			{ "Tie the knot... that's a knot for a lord. This one's a chicken thief." },
		},
		Praise = { { "The sword's for killing, the jitte's for keeping the peace. Different Ways, {Sir}." } },
		Master = {
			{ "My captain once took a ronin alive with a jitte against a drawn sword. Three cuts on him.", "He said the cuts were worth it. The ronin had killed a family. He hanged." },
		},
		Recall = { "Catch the blade with the hook, twist, then the rope.", "Watch the hands, not the eyes." },
		Task = { { "Hold the lantern while I check the storehouse locks. High, so I can see the keyholes." } },
		Careful = { { "Steady light, and you kept quiet. You'd make a decent watchman." } },
		Quick = { { "You swung that lantern around like a festival dancer. The locks are fine, though. Here." } },
		Mess = { { "You set the eaves on fire. A little. We put it out.", "'Mind the fire.' That's the one thing we shout all night, {Sir}." } },
		Again = { { "Lantern duty again? You held it steady last time." } },
		Tease = { { "The eaves still have a black spot, {Sir}. The captain calls it your mark." } },
	},
}

-- The nature leads put before what the trade says. "Any" ones go to every nature, with their own When.
local NowLeads: Leads = {
	Coward = { "Oh! {Sir}, you startled me. My trade?", "M-my work? Nothing that would trouble anyone, {Sir}." },
	Timid = { "Oh... um, my work? Well...", "It's... it's not very interesting, {Sir}, but..." },
	Meek = { "Only my humble work, {Sir}.", "Nothing grand, {Sir}. Just this." },
	Gossip = { "My trade? Gladly! Then you tell me something.", "Oh, you want to know? Nobody ever asks!" },
	Stoic = { "Work.", "Mm." },
	Proud = { "You're looking at the finest {N.Job} for three valleys.", "Few do it as well as I do, {Sir}." },
	Brave = { "Come, see for yourself!", "Ha! Glad you asked." },
}

local TeachLeads: Leads = {
	Coward = { "Y-you want to learn it? You won't laugh? ...All right.", "Me, teach a swordsman? If you insist, {Sir}..." },
	Timid = { "M-me, teach? I've never... well. If you truly want.", "Oh! Um... I'll try to explain it properly..." },
	Meek = { "My poor skill, worth learning? You're too kind. Well...", "I'm no master, {Sir}, but what little I know is yours." },
	Gossip = { "A swordsman learning my trade! Wait till they hear. Listen...", "Nobody ever asks! Sit, sit. Now..." },
	Stoic = { "Watch.", "Mm. Look here." },
	Proud = { "Few have the patience. We'll see if you do.", "Learn from the best, then. Watch closely." },
	Brave = { "Ha! Roll up your sleeves, {Sir}.", "Good! A sword arm can learn more than one thing." },
	Any = { { Text = "A stranger, asking about my work? Well. Since you ask...", When = { Standing = { "Stranger" } } } },
}

local MockedLeads: Leads = {
	Any = { "Now you want to learn? After laughing at it? ...Fine. Listen properly.", "Oh, so now it's worth learning? Hm. Pay attention this time." },
	Proud = { "You mocked my trade. Now you want it? Prove you're serious." },
	Timid = { "You... you laughed, before. But... all right." },
}

local InterestLeads: Leads = {
	Coward = { "You're really listening? Oh. Good. Then..." },
	Timid = { "Y-you want more? All right..." },
	Meek = { "You honor my little trade. So, next..." },
	Gossip = { "Oh, you're a good listener! Not like {Someone}. So..." },
	Stoic = { "Mm. Next." },
	Proud = { "You've the patience, at least. Now the harder part." },
	Brave = { "That's the spirit! Now the part that takes nerve." },
}

local WhyLeads: Leads = {
	Coward = { "Why? Oh... because, well..." },
	Timid = { "Oh, that's... a good question, actually..." },
	Meek = { "I only know what I was taught, {Sir}, but..." },
	Gossip = { "Ooh, a clever one! Everyone asks the wrong thing. You asked right." },
	Stoic = { "Good question." },
	Proud = { "Not a stupid question. Rare." },
	Brave = { "Ha! Sharp. Here's why." },
}

local RetortLeads: Leads = {
	Coward = { "*flinches* S-simple. Yes. As you say, {Sir}... only..." },
	Timid = { "Oh... I suppose it looks that way, from outside..." },
	Meek = { "Simple work for simple folk, yes, {Sir}. Only..." },
	Gossip = { "Simple! Oh, wait till I tell {Woman} what you said." },
	Stoic = { "...Hm." },
	Proud = { "Simple? You'd last one morning, {Sir}." },
	Brave = { "Simple, is it? Then do it yourself, swordsman!" },
}

local SecretLeads: Leads = {
	Coward = { "*glances around* Don't tell anyone I told you..." },
	Timid = { "There is one thing... I've never told anyone..." },
	Meek = { "It's nothing special, but my teacher always said..." },
	Gossip = { "A secret? Oh, I love secrets. Here's mine..." },
	Stoic = { "...One thing." },
	Proud = { "My family's secret. Remember who told you." },
	Brave = { "The secret? Ha! Lean close." },
}

local TryLeads: Leads = {
	Coward = { "Careful! Careful... go on." },
	Timid = { "G-go on, then. Gently..." },
	Meek = { "Please, take my place, {Sir}..." },
	Gossip = { "Ooh, let's see it, then!" },
	Stoic = { "Go." },
	Proud = { "Hm. Show me." },
	Brave = { "Go on, don't be shy!" },
}

local PraiseLeads: Leads = {
	Coward = { "A swordsman says so? Then it must be true..." },
	Timid = { "You think so? Oh... thank you." },
	Meek = { "You flatter a humble {N.Job}, {Sir}." },
	Gossip = { "Ha! I'll tell everyone a swordsman said that." },
	Stoic = { "Mm. Maybe so." },
	Proud = { "Of course. Every true craft is a Way." },
	Brave = { "Ha! Now you understand." },
}

local MasterLeads: Leads = {
	Coward = { "The hard part? ...The part that scares me, you mean." },
	Timid = { "There's... a story behind it. If you want it." },
	Meek = { "I learned from someone far better than me..." },
	Gossip = { "Oh, that's a long story! You'll love it." },
	Stoic = { "Sit. This takes time." },
	Proud = { "Few earn this. You have, I suppose." },
	Brave = { "You came back! Good. Now the real thing." },
}

local TaskLeads: Leads = {
	Coward = { "You'd help? Thank the kami. Only... gently, please." },
	Timid = { "Y-you'd really? Then... could you..." },
	Meek = { "I couldn't ask it, {Sir}... but since you offer..." },
	Gossip = { "A swordsman lending a hand! Quick, before anyone sees. Or after." },
	Stoic = { "Mm. Here." },
	Proud = { "Help? ...Very well. Don't spoil anything." },
	Brave = { "Ha! Good. Grab hold." },
	Any = { { Text = "From a stranger? That's kind. Well, if you mean it...", When = { Standing = { "Stranger" } } } },
}

local KnackLeads: Leads = {
	Any = { "You've got the knack now, {Sir}. Here.", "Back again? Good. You've got the knack now." },
	Proud = { "You again. Well, you've the knack for it now, I'll admit." },
	Gossip = { "The swordsman with the knack! I've told everyone about you." },
	Timid = { "Oh, it's you! You've... you've got the knack now." },
	Stoic = { "You know the way. Go on." },
}

local ClumsyLeads: Leads = {
	Any = { "Again? After last time? ...Fine. But gently.", "Hm. I remember last time. Slowly, please." },
	Coward = { "Y-you again? Oh dear. Please... carefully this time." },
	Proud = { "After the mess you made? ...One chance." },
	Brave = { "Ha! Back for revenge on my work? Fine. Go on." },
	Gossip = { "Oh, the whole village still laughs! Go on, give them a new story." },
}

local CarefulLeads: Leads = {
	Coward = { "Slowly, yes, good... nothing broke! Nothing broke!" },
	Timid = { "That's... that's very good, {Sir}." },
	Meek = { "You've done it better than I would have, {Sir}." },
	Gossip = { "Slow as a temple procession, but look at it!" },
	Stoic = { "*nods* Good work." },
	Proud = { "Hm. Acceptable. More than acceptable." },
	Brave = { "Slow, but sure. I'll take it!" },
}

local TaughtLeads: Leads = {
	Any = { "Just as I showed you! You were listening.", "You remembered the lesson. Good, good." },
	Proud = { "My teaching, your hands. Of course it came out well." },
	Timid = { "You... you did it just how I told you!" },
}

local QuickLeads: Leads = {
	Coward = { "So fast! I can't look... oh. It's done?" },
	Timid = { "Oh! That was... quick." },
	Meek = { "Done already? I'd never manage it so fast." },
	Gossip = { "Ha! Like a fox in a henhouse! Wait till {Woman} hears." },
	Stoic = { "Fast. Sloppy. ...Done, though." },
	Proud = { "Haste. My father would have wept. Still..." },
	Brave = { "Ha! That's the way! Fast and fearless!" },
}

local MessLeads: Leads = {
	Coward = { "Aaah! Stop, stop, please!" },
	Timid = { "Oh no... oh no, no, no..." },
	Meek = { "It's... it's no trouble, {Sir}. I'll fix it. Somehow." },
	Gossip = { "Ha! Oh, everyone will hear about THIS." },
	Stoic = { "...*a long silence*" },
	Proud = { "Enough! Hands off my work." },
	Brave = { "Ha! Bold, I'll give you that. Hopeless, but bold!" },
}

local NeedLeads: Leads = {
	Any = { "{Sir}! You've got the knack now. Could you lend a hand again?", "Just who I needed! You've the knack for this, {Sir}." },
	Coward = { "Oh, {Sir}! Thank the kami it's you. Would you help again?" },
	Proud = { "You. You did decent work last time. Again?" },
	Brave = { "Ha! My best helper! Come, come." },
}

local function Combine(A: Dialogue.Condition?, B: Dialogue.Condition?): Dialogue.Condition
	local Result = table.clone((A or {}) :: any)
	for Key, Value in (B or {}) :: any do
		Result[Key] = Value
	end
	return Result :: any
end

local function Join(...: { Dialogue.Entry }): { Dialogue.Entry }
	local Result: { Dialogue.Entry } = {}
	for _, List in { ... } do
		table.move(List, 1, #List, #Result + 1, Result)
	end
	return Result
end

local function LeadsFor(Leads: Leads, Nature: string): { Dialogue.Entry }
	local Pool = table.clone(Leads[Nature] or {})
	table.move(Leads.Any or {}, 1, #(Leads.Any or {}), #Pool + 1, Pool)
	return Pool
end

-- What each trade says for Beat, one entry per variant (and per nature lead when given). Extra is
-- added to every entry's When, and NextOf picks where each trade's lines lead.
local function Speak(Beat: string, Leads: Leads?, Extra: Dialogue.Condition?, NextOf: ((Craft) -> string)?): { Dialogue.Entry }
	local Entries: { Dialogue.Entry } = {}
	for _, Craft in Crafts do
		local Next = if NextOf then NextOf(Craft) else nil
		for _, Variant in Craft[Beat] or {} do
			local Lines = Variant.Lines or Variant
			local Base = Combine(Combine({ Job = Craft.Jobs }, Variant.When), Extra)
			if not Leads then
				local More = table.move(Lines, 2, #Lines, 1, {})
				table.insert(Entries, { Text = Lines[1], More = More, When = Base, Next = Next })
				continue
			end

			for _, Nature in Natures do
				for _, Lead in LeadsFor(Leads, Nature) do
					local Text = if typeof(Lead) == "string" then Lead else (Lead :: any).Text
					local When = Combine(Base, if typeof(Lead) == "string" then nil else (Lead :: any).When)
					When.Nature = { Nature }
					table.insert(Entries, { Text = Text, More = Lines, When = When, Next = Next })
				end
			end
		end
	end
	return Entries
end

-- The player's lines for Field of each trade (questions, recited lessons), after the generic ones.
local function Say(Field: string, Generic: { Dialogue.Entry }): { Dialogue.Entry }
	local Entries = table.clone(Generic)
	for _, Craft in Crafts do
		for _, Text in Craft[Field] or {} do
			table.insert(Entries, { Text = Text, When = { Job = Craft.Jobs } })
		end
	end
	return Entries
end

local function GiftNode(Craft: Craft): string
	return "TR_Gift" .. Craft.Gift
end

-- An NPC at its work, with a scene to start: anyone not set against the player.
local function AtWork(Jobs: { string }, Extra: Dialogue.Condition?): Dialogue.Condition
	return Combine({ Job = Jobs, Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false }, Extra)
end

-- What the NPC's own scenes left to bring up the next time the player asks about its trade; asking
-- clears them, so each is told once.
local CallbackFlags = {
	"TR_Callback", "TR_BladeJudged", "TR_BladeHonest", "TR_Indigo", "TR_Red", "TR_Both", "TR_TeaGuest",
	"TR_SakeSweet", "TR_SakeDry", "TR_SakeSour", "TR_Steadied", "TR_Carried", "TR_NetHelp", "TR_Fortune",
	"TR_Peace", "TR_SwordChar", "TR_NewSandals", "TR_Charm", "TR_Tasted", "TR_TastedHonest", "TR_Tool",
	"TR_HerbKnew", "TR_HerbWary", "TR_Bowl", "TR_PaddyHelped", "TR_Stance",
}

local TradeCallbacks: { Dialogue.Entry } = {
	{ Text = "The one with the eye for steel! I kept the blade you chose. Come see it finished.", When = { Flag = "TR_BladeJudged" } },
	{ Text = "You were right about those soft tips. I re-forged both. Better now, thanks to you.", When = { Flag = "TR_BladeHonest" } },
	{ Text = "The indigo you chose sold before noon! To a merchant from the post town.", When = { Flag = "TR_Indigo" } },
	{ Text = "Nobody bought the indigo. Everyone wanted persimmon. Thank you so much, {Sir}.", When = { Flag = "TR_Indigo" } },
	{ Text = "The persimmon went to a bride's mother. She wept. Good tears, I think.", When = { Flag = "TR_Red" } },
	{ Text = "The persimmon faded in the sun in two days. Next time I'm asking a priest.", When = { Flag = "TR_Red" } },
	{ Text = "Indigo with a persimmon line! The headman's wife ordered a whole bolt.", When = { Flag = "TR_Both" } },
	{ Text = "Back for another cup? Strong, with the sweets first, as I remember.", When = { Flag = "TR_TeaGuest" } },
	{ Text = "I sweetened the next batch, as you liked it. The townsfolk bought every jug.", When = { Flag = "TR_SakeSweet" } },
	{ Text = "The dry one went to the shrine as an offering. Your tongue is lucky, {Sir}.", When = { Flag = "TR_SakeDry" } },
	{ Text = "You were right. Sour. A rat had drowned in the koji room. Lost the rat, saved the tank.", When = { Flag = "TR_SakeSour" } },
	{ Text = "My back still remembers you, {Sir}. Hardly anyone stops to help.", When = { Flag = "TR_Steadied" } },
	{ Text = "The swordsman who carried my load! I told everyone at the post station.", When = { Flag = "TR_Carried" } },
	{ Text = "That net you held? I caught a carp as long as my arm with it. I owe you, {Sir}.", When = { Job = { "fisherman" }, Flag = "TR_NetHelp" } },
	{ Text = "The rope you pulled free hasn't snagged since. Lucky hands, {Sir}.", When = { Job = { "ferryman" }, Flag = "TR_NetHelp" } },
	{ Text = "Your 'fortune' lantern sold to a gambler. He won twice, then lost his house. Fortune is fickle.", When = { Job = { "lantern maker" }, Flag = "TR_Fortune" } },
	{ Text = "Your 'fortune' umbrella sold to a merchant. Rained all the way home, he said. Still lucky.", When = { Job = { "umbrella maker" }, Flag = "TR_Fortune" } },
	{ Text = "Your 'peace' lantern hangs at the shrine gate now. The priest asks who wrote it.", When = { Job = { "lantern maker" }, Flag = "TR_Peace" } },
	{ Text = "The 'peace' umbrella went to an old monk. He says it's the only thing he owns.", When = { Job = { "umbrella maker" }, Flag = "TR_Peace" } },
	{ Text = "The Shinsengumi bought your 'sword' lantern for the guard post. Burglars keep away from it.", When = { Job = { "lantern maker" }, Flag = "TR_SwordChar" } },
	{ Text = "The 'sword' umbrella sold to a boy who wants to be a samurai. He fights the rain with it.", When = { Job = { "umbrella maker" }, Flag = "TR_SwordChar" } },
	{ Text = "How are the sandals holding? ...Good, good. Straw likes you, {Sir}.", When = { Flag = "TR_NewSandals" } },
	{ Text = "Did the charm work, {Sir}? You're alive. So it worked.", When = { Flag = "TR_Charm" } },
	{ Text = "You liked the broth so much I've made it every day since. The porters fight over it.", When = { Job = { "cook" }, Flag = "TR_Tasted" } },
	{ Text = "The tofu you liked? I've pressed it the same way every morning since.", When = { Job = { "tofu maker" }, Flag = "TR_Tasted" } },
	{ Text = "I added your pinch of salt. {Okami} says it's the best broth in years.", When = { Job = { "cook" }, Flag = "TR_TastedHonest" } },
	{ Text = "Less weight on the press, like you said. Even the monks noticed.", When = { Job = { "tofu maker" }, Flag = "TR_TastedHonest" } },
	{ Text = "Back to hand me tools? I could use a good listener, {Sir}.", When = { Flag = "TR_Tool" } },
	{ Text = "The one who knew mugwort! I'll have a harder one for you next time.", When = { Flag = "TR_HerbKnew" } },
	{ Text = "Still sniffing for poison, {Sir}? Good habit. Keep it.", When = { Flag = "TR_HerbWary" } },
	{ Text = "Eating from my cracked bowl, {Sir}? Every crack is a story. Tell it well.", When = { Flag = "TR_Bowl" } },
	{ Text = "Thanks to you, the work got done in time. The field kami saw that, {Sir}.", When = { Flag = "TR_PaddyHelped" } },
	{ Text = "Your back foot, swordsman. Still lazy? Ha, I'm only joking.", When = { Flag = "TR_Stance" } },
}

-- Lines several options share
local Thanks: { Dialogue.Entry } = { "*bows* Gratefully accepted.", "Thank you. That's generous.", "My thanks." }
local StayCalm = { Standing = Civil, Attitude = Calm }
local LessonDone = { "TR_Taught", "TR_LessonRecent@900" }
local Helped = { "TR_Helped@1200", "TR_Tried", "TR_Knack" }
local Tagged = "TR_Callback@7200"

local Pack: Dialogue.Pack = {
	Nodes = {
		-- The trade: learn it, help with it
		TR_Craft = { "TR_Teach", "TR_TeachMore", "TR_Lend", "TR_CraftBack" },
		TR_Lesson = { "TR_LsMore", "TR_LsWhy", "TR_LsMock", "TR_LsStop" },
		TR_Lesson2 = { "TR_LsSecret", "TR_LsTry", "TR_LsPraise", "TR_LsStop" },
		TR_Master = { "TR_MsBow", "TR_MsHeir", "TR_LsStop" },
		TR_LendHow = { "TR_LendCareful", "TR_LendQuick", "TR_LendShowOff", "TR_LendQuit" },
		TR_GiftRice = { "TR_TakeRice", "TR_GiftRefuse" },
		TR_GiftWood = { "TR_TakeWood", "TR_GiftRefuse" },
		TR_GiftFish = { "TR_TakeFish", "TR_GiftRefuse" },
		TR_GiftMeat = { "TR_TakeMeat", "TR_GiftRefuse" },
		TR_GiftBandage = { "TR_TakeBandage", "TR_GiftRefuse" },
		TR_GiftApple = { "TR_TakeApple", "TR_GiftRefuse" },
		TR_GiftBerry = { "TR_TakeBerry", "TR_GiftRefuse" },
		TR_GiftCoin = { "TR_TakeCoin", "TR_GiftRefuse" },
		TR_Tease = { "TR_TeaseLaugh", "TR_TeaseRetry", "TR_TeaseDeny", "TR_TeaseBye" },
		TR_Recall = { "TR_RecallSay", "TR_RecallForgot", "TR_RecallBye" },

		-- Scenes an NPC at work starts
		TR_BladeJudge = { "TR_BladeLeft", "TR_BladeRight", "TR_BladeNeither", "TR_BladeDecline" },
		TR_ColorPick = { "TR_ColorIndigo", "TR_ColorRed", "TR_ColorBoth", "TR_ColorDecline" },
		TR_TeaServe = { "TR_TeaBuy", "TR_TeaSit", "TR_TeaPass" },
		TR_TeaTalk = { "TR_TeaRumor", "TR_TeaPraise", "TR_TeaTip", "TR_TeaDone" },
		TR_SakeTaste = { "TR_SakeSweet", "TR_SakeDry", "TR_SakeSour", "TR_SakeRefuse" },
		TR_LoadHelp = { "TR_LoadSteady", "TR_LoadCarry", "TR_LoadPass" },
		TR_NetPull = { "TR_NetHold", "TR_NetWhy", "TR_NetNo" },
		TR_BrushPick = { "TR_BrushFortune", "TR_BrushPeace", "TR_BrushSword", "TR_BrushNo" },
		TR_SandalOffer = { "TR_SandalBuy", "TR_SandalHaggle", "TR_SandalNo" },
		TR_SandalDeal = { "TR_SandalCheap", "TR_SandalBuy", "TR_SandalNo" },
		TR_CharmSale = { "TR_CharmBuy", "TR_CharmNews", "TR_CharmDoubt", "TR_CharmNo" },
		TR_TasteTry = { "TR_TastePerfect", "TR_TasteHonest", "TR_TasteRude", "TR_TasteNo" },
		TR_ToolPass = { "TR_ToolRight", "TR_ToolWrong", "TR_ToolAsk", "TR_ToolNo" },
		TR_HerbSniff = { "TR_HerbMugwort", "TR_HerbPoison", "TR_HerbTell", "TR_HerbNo" },
		TR_BowlSale = { "TR_BowlBuy", "TR_BowlGold", "TR_BowlNo" },
		TR_PaddyAsk = { "TR_PaddyHelp", "TR_PaddySorry", "TR_PaddyNo" },
		TR_StanceAsk = { "TR_StanceShow", "TR_StanceFirst", "TR_StanceNo" },
	},

	Options = {
		-- What the NPC is working on, and the way into its trade
		TR_Trade = {
			Label = "Your trade",
			Show = StayCalm,
			Trust = 1,
			Next = "TR_Craft",
			Clears = CallbackFlags,
			Player = {
				"Tell me about your trade.",
				"What keeps you busy these days?",
				"What are you working on?",
				{ Text = "What does the Shinsengumi do all day?", When = { Job = { "guard" } } },
				{ Text = "What keeps the Shinsengumi busy?", When = { Job = { "guard" } } },
			},
			Replies = Join(TradeCallbacks, Speak("Now", NowLeads, { NoFlag = "TR_Callback" }), {
				"Same work as ever, {Sir}. It never ends.",
			}),
		},

		TR_CraftBack = { Label = "Back", Menu = true, Next = "Talk", NextWhenUpset = "Tense", Player = {}, Replies = {} },

		-- Learning the trade: a lesson, a follow-up, and how the player takes it
		TR_Teach = {
			Label = "Teach me your craft",
			Show = { Standing = Civil, Attitude = Calm, NoFlag = "TR_Taught" },
			Trust = 1,
			Next = "TR_Lesson",
			Clears = { "TR_Mocked" },
			Player = {
				"Would you teach me something of your craft?",
				"How is it done, your work? Show me.",
				"I'd like to learn how you do it.",
				{ Text = "Teach me how the Shinsengumi works.", When = { Job = { "guard" } } },
			},
			Replies = Join(Speak("Lesson", TeachLeads, { NoFlag = "TR_Mocked" }), Speak("Lesson", MockedLeads, { Flag = "TR_Mocked" }), {
				"It's not much to learn, {Sir}. You watch, and you do it for twenty years.",
			}),
		},

		TR_LsMore = {
			Label = "Go on, please",
			Trust = 2,
			Next = "TR_Lesson2",
			Player = { "Fascinating. Go on.", "And then?", "I'm listening. What comes next?" },
			Replies = Join(Speak("Deeper", InterestLeads), { "Then you do it again, every day, till your hands know it." }),
		},

		TR_LsWhy = {
			Label = "Why that way?",
			Trust = 2,
			Next = "TR_Lesson2",
			Player = Say("Ask", { "Why is it done that way?" }),
			Replies = Join(Speak("Answer", WhyLeads), { "Because that's how it's always been done, {Sir}. And it works." }),
		},

		TR_LsMock = {
			Label = "Seems simple enough",
			Trust = -3,
			Mood = -6,
			Stress = 6,
			Reason = "Insult",
			Sets = { "TR_Mocked@1800" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "That's all? Seems simple enough.", "A child could do that.", "And people pay for this?" },
			Replies = Join(Speak("Retort", RetortLeads), { "Simple. Yes. Try it sometime, {Sir}." }),
		},

		TR_LsStop = {
			Label = "Thank you, enough",
			Trust = 1,
			Next = "Chat",
			Player = { "Thank you. That's enough for today.", "I'll let you get back to work." },
			Replies = {
				"Come back when you want the rest, {Sir}.",
				{ Text = "Hm. Few have the patience.", When = { Nature = { "Proud" } } },
				{ Text = "Already? I was just getting to the good part!", When = { Nature = { "Gossip" } } },
				{ Text = "Mm.", When = { Nature = { "Stoic" } } },
				{ Text = "Oh... all right. Thank you for listening.", When = { Nature = { "Timid", "Meek" } } },
				{ Text = "Ha! Next time, then.", When = { Nature = { "Brave" } } },
				{ Text = "Yes, of course. I talk too much, I know.", When = { Nature = { "Coward" } } },
			},
		},

		TR_LsSecret = {
			Label = "What's the real secret?",
			Bond = 4,
			Sets = LessonDone,
			Next = "TR_Craft",
			Player = { "And the real secret? The thing only masters know?", "There must be a trick to it. What is it?" },
			Replies = Join(Speak("Secret", SecretLeads), { "No secret, {Sir}. Just years." }),
		},

		TR_LsTry = {
			Label = "Let me try",
			Bond = 3,
			Mood = 4,
			Sets = LessonDone,
			Next = "TR_Craft",
			Player = { "Let me try my hand.", "May I try?", "*rolls up sleeves* Let me have a go." },
			Replies = Join(Speak("Try", TryLeads), { "Not bad. Not good either. Not bad." }),
		},

		TR_LsPraise = {
			Label = "It's like the sword",
			Trust = 2,
			Bond = 2,
			Mood = 3,
			Sets = LessonDone,
			Next = "TR_Craft",
			Player = { "It's not so different from the way of the sword.", "Your craft has a discipline, like swordwork." },
			Replies = Join(Speak("Praise", PraiseLeads), { "Every craft is a Way, if you walk it long enough." }),
		},

		TR_TeachMore = {
			Label = "Teach me more",
			Show = { Standing = Civil, Attitude = Calm, Flag = "TR_Taught", NoFlag = "TR_LessonRecent" },
			Once = "TR_Master",
			Trust = 1,
			Next = "TR_Master",
			Player = { "I remember your lesson. Is there more to it?", "Teach me the hard part, this time." },
			Replies = Join(Speak("Master", MasterLeads), { "The hard part is the years, {Sir}. Nobody can teach those." }),
		},

		TR_MsBow = {
			Label = "Bow to the craft",
			Bond = 5,
			Mood = 5,
			Next = "Chat",
			Player = { "*bows deeply* Thank you for telling me this.", "*bows* Your teacher would be proud of you." },
			Replies = {
				"*bows back* ...Thank you, {Sir}. I don't tell that to many.",
				{ Text = "*returns the bow, slower* ...You understand more than I thought.", When = { Nature = { "Proud" } } },
				{ Text = "*bows back, flustered* Oh... I... thank you.", When = { Nature = { "Timid" } } },
				{ Text = "Oh, now I'll cry. Don't tell anyone I cried.", When = { Nature = { "Gossip" } } },
				{ Text = "*bows, and says nothing for a long moment*", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Stop, you'll make me weep. *bows back*", When = { Nature = { "Brave" } } },
				{ Text = "*bows* Thank you for listening. Most people don't.", When = { Nature = { "Coward", "Meek" } } },
			},
		},

		TR_MsHeir = {
			Label = "Who'll carry it on?",
			Trust = 2,
			Bond = 2,
			Next = "Chat",
			Player = { "Who will carry this on after you?", "Do you have an apprentice?" },
			Replies = {
				"Nobody yet. The young ones run off to the post town. Maybe you, ha!",
				"My children, if the kami are kind. If not, whoever wants it.",
				{ Text = "Someone worthy. I haven't met them yet.", When = { Nature = { "Proud" } } },
				{ Text = "Oh, there's a story! {Someone}'s boy wanted to, but he's lazy as a cat.", When = { Nature = { "Gossip" } } },
				{ Text = "...Someone will come.", When = { Nature = { "Stoic" } } },
				{ Text = "I... don't know. I'm not good enough to teach anyone properly.", When = { Nature = { "Timid", "Meek", "Coward" } } },
				{ Text = "Whoever has the nerve. Could be you, {Sir}!", When = { Nature = { "Brave" } } },
			},
		},

		-- Lending a hand: how the player helps decides how it goes
		TR_Lend = {
			Label = "Lend a hand",
			Show = { Standing = Civil, Attitude = Calm, NoFlag = "TR_Helped" },
			Next = "TR_LendHow",
			Player = { "Let me help with that.", "Put me to work. I mean it.", "I've two hands and nothing to do. Use them." },
			Replies = Join(
				Speak("Task", TaskLeads, { NoFlag = "TR_Tried" }),
				Speak("Again", KnackLeads, { Flag = "TR_Knack" }),
				Speak("Task", ClumsyLeads, { Flag = "TR_Clumsy" }),
				{ "Then hold this, and don't let go." }
			),
		},

		TR_LendCareful = {
			Label = "Slow and careful",
			Bond = 6,
			Mood = 5,
			Sets = Helped,
			Clears = { "TR_Clumsy" },
			Next = "Chat",
			Player = { "I'll take it slow.", "Carefully, then.", { Text = "Just as you taught me.", When = { Flag = "TR_Taught" } } },
			Replies = Join(
				Speak("Careful", CarefulLeads, { NoFlag = "TR_Taught" }, GiftNode),
				Speak("Careful", TaughtLeads, { Flag = "TR_Taught" }, GiftNode),
				{ "Good work, {Sir}. Thank you." }
			),
		},

		TR_LendQuick = {
			Label = "Fast as I can",
			Bond = 4,
			Mood = 2,
			Pay = 8,
			Sets = Helped,
			Clears = { "TR_Clumsy" },
			Next = "Chat",
			Player = { "Leave it to me. Quick as I can.", "*sets to work at a run*" },
			Replies = Join(Speak("Quick", QuickLeads), { "Fast! Not pretty, but done. Here." }),
		},

		TR_LendShowOff = {
			Label = "Show off a little",
			Bond = 1,
			Mood = -2,
			Sets = { "TR_Helped@1200", "TR_Tried", "TR_Clumsy" },
			Clears = { "TR_Knack" },
			Next = "Chat",
			Player = { "Watch this. A swordsman's hands are quick.", "*flourishes like it's a duel*", "Stand back. Let me show you how it's done." },
			Replies = Join(Speak("Mess", MessLeads), { "...Please never help me again, {Sir}." }),
		},

		TR_LendQuit = {
			Label = "Leave it to you",
			Next = "Chat",
			Player = { "Better leave it to you.", "On second thought, I'd only be in the way." },
			Replies = {
				"Hm. Suit yourself.",
				{ Text = "Shy all of a sudden!", When = { Nature = { "Gossip", "Brave" } } },
				{ Text = "Wise. It's skilled work.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Oh... that's fine. Fine.", When = { Nature = Shy } },
			},
		},

		-- The gift for careful help, fitting the trade
		TR_TakeRice = {
			Label = "Take the rice",
			Give = { Item = "Rice", Count = 2 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "From my own paddy. Cook it slowly, and thank the frogs.", When = { Job = { "rice farmer" } } },
				{ Text = "Polished rice, the brewing kind. Almost too fine to eat.", When = { Job = { "sake brewer" } } },
				{ Text = "Rice to go with tofu. One without the other is sad.", When = { Job = { "tofu maker" } } },
				"Eat well, {Sir}.",
			},
		},

		TR_TakeWood = {
			Label = "Take the wood",
			Give = { Item = "WoodLog", Count = 2 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "Good dry cedar. It'll burn clean at your camp.", When = { Job = { "woodcutter" } } },
				{ Text = "Cypress offcuts. Too good for firewood, but burn them if you must.", When = { Job = { "carpenter" } } },
				{ Text = "Cedar ends. Too short for staves, just right for a fire.", When = { Job = { "cooper" } } },
				{ Text = "Oak. Burns long and hot. Nearly as good as my charcoal.", When = { Job = { "charcoal burner" } } },
				"For your fire, {Sir}.",
			},
		},

		TR_TakeFish = {
			Label = "Take the fish",
			Give = { Item = "Fish Coocked Meat", Count = 1 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "Grilled on my own fire, with salt. Eat it while it's warm.", When = { Job = { "fisherman" } } },
				{ Text = "Caught off the boat this morning. Grilled, with salt.", When = { Job = { "ferryman" } } },
				"Eat it warm, {Sir}.",
			},
		},

		TR_TakeMeat = {
			Label = "Take the food",
			Give = { Item = "Medium Cooked Meat", Count = 1 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "Off the teahouse grill. Don't tell {Okami}.", When = { Job = { "cook" } } },
				{ Text = "A skewer from the night stall. The Shinsengumi eats well, at least.", When = { Job = { "guard" } } },
				"Eat, {Sir}. You earned it.",
			},
		},

		TR_TakeBandage = {
			Label = "Take the wrappings",
			Give = { Item = "Bandage", Count = 2 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "Strips of good cotton. For wounds, on the road.", When = { Job = { "weaver" } } },
				{ Text = "Clean hemmed strips. Wrap them tight and change them daily.", When = { Job = { "seamstress" } } },
				{ Text = "Clean wrappings with mugwort inside. For the next cut.", When = { Job = { "herb seller" } } },
				"For the next cut, {Sir}. There's always a next one.",
			},
		},

		TR_TakeApple = {
			Label = "Take the apples",
			Give = { Item = "Apple", Count = 2 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "Apples from the north road. The sweetest I've carried.", When = { Job = { "peddler" } } },
				{ Text = "From {Okami}'s basket. She won't miss two. Probably.", When = { Job = { "teahouse maid" } } },
				"For the road, {Sir}.",
			},
		},

		TR_TakeBerry = {
			Label = "Take the berries",
			Give = { Item = "Blueberry", Count = 3 },
			Next = "Chat",
			Player = Thanks,
			Replies = {
				{ Text = "Berries off the mulberry hedge. The worms get the leaves; we get these.", When = { Job = { "silk farmer" } } },
				"For the road, {Sir}.",
			},
		},

		TR_TakeCoin = {
			Label = "Take the coin",
			Pay = 12,
			Next = "Chat",
			Player = Thanks,
			Replies = {
				"Fair work, fair pay, {Sir}.",
				{ Text = "For your arm. The forge pays its helpers.", When = { Job = { "blacksmith" } } },
				{ Text = "Your cut of the load. Porters share.", When = { Job = { "porter" } } },
				{ Text = "Don't spend it all at the teahouse. ...Or do.", When = { Nature = { "Gossip", "Brave" } } },
			},
		},

		TR_GiftRefuse = {
			Label = "Keep it, please",
			Bond = 3,
			Mood = 5,
			Next = "Chat",
			Player = { "Keep it. I didn't do it for pay.", "No, no. Keep it." },
			Replies = {
				"You're sure? ...Then I owe you, {Sir}. I won't forget.",
				{ Text = "Refuse my gift? ...Hm. Then I'm in your debt. I dislike that.", When = { Nature = { "Proud" } } },
				{ Text = "But... you're too kind, {Sir}. Truly.", When = { Nature = { "Meek" } } },
				{ Text = "Refusing! Wait till I tell everyone how modest you are.", When = { Nature = { "Gossip" } } },
				{ Text = "*bows* ...Thank you.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Then the next drink's on me.", When = { Nature = { "Brave" } } },
				{ Text = "Oh... are you sure? Thank you... thank you.", When = { Nature = { "Timid", "Coward" } } },
			},
		},

		-- Teased about the mess the player made
		TR_TeaseLaugh = {
			Label = "Laugh along",
			Trust = 2,
			Bond = 2,
			Mood = 6,
			Next = "Chat",
			Player = { "Ha! I deserved that.", "*laughs* Fair. I was a disaster." },
			Replies = {
				"Ha! Good. Most swordsmen can't laugh at their own mess.",
				{ Text = "Hm. At least you admit it.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! I'll tell them you laughed. They'll like you more.", When = { Nature = { "Gossip" } } },
				{ Text = "*giggles* S-sorry. It was funny.", When = { Nature = { "Timid" } } },
				{ Text = "*the corner of the mouth twitches*", When = { Nature = { "Stoic" } } },
			},
		},

		TR_TeaseRetry = {
			Label = "Let me try again",
			Show = { NoFlag = "TR_Helped" },
			Next = "TR_LendHow",
			Player = { "Give me another chance.", "Let me make it right." },
			Replies = {
				"...Fine. One more chance. Gently.",
				{ Text = "One chance. One.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Ha! That's the spirit. Come on.", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "Oh dear... all right. Slowly, please.", When = { Nature = Shy } },
			},
		},

		TR_TeaseDeny = {
			Label = "That never happened",
			Trust = -1,
			Next = "Chat",
			Player = { "I don't know what you mean.", "That wasn't me." },
			Replies = {
				"Ha! The whole village saw, {Sir}.",
				{ Text = "Not you? Oh, it was you. I told everyone it was you.", When = { Nature = { "Gossip" } } },
				{ Text = "...It was you.", When = { Nature = { "Stoic" } } },
				{ Text = "O-of course. My mistake. It was someone else. With your face.", When = { Nature = Shy } },
			},
		},

		TR_TeaseBye = {
			Label = "Leave with dignity",
			Player = { "*walks off with great dignity*", "I'll be going." },
			Replies = { "Ha! Go on, then.", { Text = "*watches you go, shaking with laughter*", When = { Nature = { "Gossip", "Brave" } } } },
		},

		-- Reciting the lesson
		TR_RecallSay = {
			Label = "Recite the lesson",
			Trust = 2,
			Bond = 3,
			Mood = 5,
			Next = "Chat",
			Player = Say("Recall", { "Every word you taught me. I remember." }),
			Replies = {
				"Ha! You were listening. Good.",
				{ Text = "Word for word. Perhaps I'm a better teacher than I knew.", When = { Nature = { "Proud" } } },
				{ Text = "You remembered! Oh, that makes me so happy...", When = { Nature = { "Timid" } } },
				{ Text = "Perfect! I'll tell everyone my student is a genius.", When = { Nature = { "Gossip" } } },
				{ Text = "*nods* Good.", When = { Nature = { "Stoic" } } },
				{ Text = "You remembered! Then I didn't explain it badly. Oh, good.", When = { Nature = { "Coward" } } },
				{ Text = "You remembered my poor words? You honor me, {Sir}.", When = { Nature = { "Meek" } } },
			},
		},

		TR_RecallForgot = {
			Label = "I forgot, sorry",
			Mood = -3,
			Clears = { "TR_Taught" },
			Next = "Chat",
			Player = { "I... forgot. Forgive me.", "Remind me?" },
			Replies = {
				"Forgot! Swordsmen. Come back for another lesson, then.",
				{ Text = "Forgot. My lesson. ...We start over. From the beginning.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Then we do it again. Properly this time.", When = { Nature = { "Brave" } } },
				{ Text = "My fault, surely. I explained it badly.", When = { Nature = { "Meek", "Timid" } } },
			},
		},

		TR_RecallBye = {
			Label = "Another time",
			Player = { "Another time. I'm in a hurry.", "Ask me later." },
			Replies = { "Hm. Slippery. Another time, then.", { Text = "You've forgotten, haven't you!", When = { Nature = { "Gossip", "Brave" } } } },
		},

		-- The blacksmith's two blades
		TR_BladeLeft = {
			Label = "The left one",
			Trust = 2,
			Bond = 3,
			Sets = { Tagged, "TR_BladeJudged@7200" },
			Next = "Chat",
			Player = { "The left. The temper line runs clean.", "*sights down the edge* The left one." },
			Replies = {
				"Ha! The left is mine. You've an eye, {Sir}.",
				"The left? That's my apprentice's. ...Don't tell him.",
				{ Text = "Mine, of course. At least your eye is honest.", When = { Nature = { "Proud" } } },
				{ Text = "*nods slowly* Mine.", When = { Nature = { "Stoic" } } },
				{ Text = "M-mine? Truly? I thought it was the worse one...", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Ha! I win the bet! {Someone} owes me a jug of sake.", When = { Nature = { "Gossip" } } },
			},
		},

		TR_BladeRight = {
			Label = "The right one",
			Trust = 2,
			Bond = 3,
			Sets = { Tagged, "TR_BladeJudged@7200" },
			Next = "Chat",
			Player = { "The right. It's balanced truer.", "*weighs each* The right one." },
			Replies = {
				"The right? The apprentice's. The boy's better than I thought.",
				"The right. Mine. Thirty years at the anvil, and you saw it in a breath.",
				{ Text = "The apprentice's? ...Hm. Well. He had a good teacher.", When = { Nature = { "Proud" } } },
				{ Text = "The apprentice's! I lose the bet. {Someone} will never let me forget.", When = { Nature = { "Gossip" } } },
				{ Text = "Oh... his, not mine. I-I'll work harder.", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		TR_BladeNeither = {
			Label = "Neither is ready",
			Bond = 5,
			Mood = -3,
			Sets = { Tagged, "TR_BladeHonest@7200" },
			Next = "Chat",
			Player = { "Neither. Both edges go soft near the tip.", "Forgive me, neither. The tips are soft." },
			Replies = {
				"Soft at the tip? ...*looks closer* You're right. Back into the fire, both.",
				{ Text = "Soft?! ...*squints* ...Curse your eyes, {Sir}. You're right.", When = { Nature = { "Proud" } } },
				{ Text = "*a long look* ...Yes. Thank you.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Honest and sharp-eyed. Back in the fire they go!", When = { Nature = { "Brave" } } },
				{ Text = "Oh no... you're right. I'd have sold them like that...", When = { Nature = Shy } },
			},
		},

		TR_BladeDecline = {
			Label = "I'm no judge",
			Next = "Chat",
			Player = { "I carry one. I don't judge them.", "Forgive me, I couldn't say." },
			Replies = {
				"Two swords and no eye for steel? Hm. As you like.",
				{ Text = "Pity! I'll have to ask {Someone}, and he knows nothing.", When = { Nature = { "Gossip" } } },
				{ Text = "Then why carry one? ...Never mind.", When = { Nature = { "Proud" } } },
			},
		},

		-- Two colors
		TR_ColorIndigo = {
			Label = "The indigo",
			Trust = 2,
			Mood = 4,
			Sets = { Tagged, "TR_Indigo@7200" },
			Next = "Chat",
			Player = { "The indigo. Deep as the night sea.", "Indigo. It never goes out of fashion." },
			Replies = {
				"Indigo it is! You've a calm taste, {Sir}.",
				{ Text = "Indigo! Ha, I knew {Woman} was wrong.", When = { Nature = { "Gossip" } } },
				{ Text = "Indigo. The obvious choice. ...But correct.", When = { Nature = { "Proud" } } },
				{ Text = "Indigo... yes. I thought so too. I just didn't dare.", When = { Nature = Shy } },
			},
		},

		TR_ColorRed = {
			Label = "The persimmon",
			Trust = 2,
			Mood = 4,
			Sets = { Tagged, "TR_Red@7200" },
			Next = "Chat",
			Player = { "The persimmon. Like autumn on the hills.", "Persimmon. It's warmer." },
			Replies = {
				"Persimmon! Bold. The young brides will love it.",
				{ Text = "Persimmon?! Oh no, {Woman} will be impossible now.", When = { Nature = { "Gossip" } } },
				{ Text = "Persimmon. Hm. A brave choice. We'll see.", When = { Nature = { "Proud" } } },
				{ Text = "Mm. Persimmon.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_ColorBoth = {
			Label = "Weave them together",
			Bond = 3,
			Mood = 5,
			Sets = { Tagged, "TR_Both@7200" },
			Next = "Chat",
			Player = { "Why not both? Indigo, with a line of persimmon.", "Both. Indigo, persimmon at the hem." },
			Replies = {
				"Both...! A persimmon line in the indigo. Oh, that's lovely.",
				{ Text = "Both? That's... actually not foolish.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Why choose? I like the way you think.", When = { Nature = { "Brave" } } },
				{ Text = "*pauses* ...Yes.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_ColorDecline = {
			Label = "I know nothing of cloth",
			Next = "Chat",
			Player = { "I know nothing of cloth, forgive me.", "Ask someone with better eyes." },
			Replies = {
				"Nobody does. That's why I asked a stranger.",
				{ Text = "Pity. I'll ask the next one who passes. And the next.", When = { Nature = { "Gossip" } } },
			},
		},

		-- Tea at the teahouse
		TR_TeaBuy = {
			Label = "Buy tea (5 Tetsu)",
			Spend = 5,
			Mood = 6,
			Bond = 3,
			Sets = { Tagged, "TR_TeaGuest@7200" },
			Next = "TR_TeaTalk",
			Player = { "Tea, please. And the dango.", "*sits on the bench* One tea, please." },
			Replies = {
				"*sets the cup down, turned* Your tea, {Sir}. Rest as long as you like.",
				{ Text = "*sets it down* There! Now, where are you from? Leave nothing out.", When = { Nature = { "Gossip" } } },
				{ Text = "*sets it down carefully* T-the cup's hot, {Sir}. Please...", When = { Nature = { "Timid" } } },
				{ Text = "The best leaves in the house. Drink slowly. They deserve it.", When = { Nature = { "Proud" } } },
				{ Text = "*bows, sets the cup down* Tea.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! A guest who pays first. Sit, sit!", When = { Nature = { "Brave" } } },
				{ Text = "*the cup rattles a little* F-forgive me. Your tea, {Sir}.", When = { Nature = { "Coward" } } },
				{ Text = "*kneels to set it down* I hope it's to your taste, {Sir}.", When = { Nature = { "Meek" } } },
			},
		},

		TR_TeaSit = {
			Label = "Only rest a moment",
			Trust = 1,
			Next = "Chat",
			Player = { "No tea, thanks. Just resting my feet.", "Only a moment's rest, if you don't mind." },
			Replies = {
				"The bench is free, {Sir}. The tea isn't.",
				{ Text = "Rest, rest! And talk. Talking's free.", When = { Nature = { "Gossip" } } },
				{ Text = "The bench is for paying guests. ...Oh, sit, then.", When = { Nature = { "Proud" } } },
			},
		},

		TR_TeaPass = {
			Label = "Not today",
			Player = { "Not today, thank you.", "Another time." },
			Replies = { "Another time, {Sir}. The kettle's always on.", { Text = "Oh! Well, come back with news.", When = { Nature = { "Gossip" } } } },
		},

		TR_TeaRumor = {
			Label = "What do guests say?",
			Action = "Rumor",
			Next = "NewsFollow",
			Player = { "You must hear everything here. What do the guests say?", "Heard anything interesting lately?" },
			Replies = { "Guests talk, I pour. Nothing worth repeating today." },
			Branches = {
				Enough = { "I've said too much already, {Sir}. The okami would scold me.", "That's all I've heard, truly." },
			},
		},

		TR_TeaPraise = {
			Label = "This tea is fine",
			Trust = 2,
			Mood = 3,
			Next = "Chat",
			Player = { "This is good tea.", "Fine leaves. My thanks." },
			Replies = {
				"{Okami} will be glad. She chooses the leaves herself.",
				{ Text = "Of course it is. Nothing poor is served here.", When = { Nature = { "Proud" } } },
				{ Text = "Oh! I'll... I'll tell {Okami}. She'll be pleased.", When = { Nature = { "Timid", "Meek" } } },
				{ Text = "Isn't it? {Okami} buys it from a peddler she swears isn't a thief.", When = { Nature = { "Gossip" } } },
			},
		},

		TR_TeaTip = {
			Label = "Leave a tip (5 Tetsu)",
			Spend = 5,
			Bond = 4,
			Mood = 6,
			Next = "Chat",
			Player = { "*leaves a few coins by the cup* For you, not the okami.", "Keep this for yourself." },
			Replies = {
				"For me? ...Thank you, {Sir}. I'll hide it in my sleeve.",
				{ Text = "Oh! I... no one ever... thank you.", When = { Nature = { "Timid", "Coward" } } },
				{ Text = "I don't need... well. Thank you.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Ha! {Okami} will never know. Unless I tell her. I won't!", When = { Nature = { "Gossip" } } },
				{ Text = "I don't deserve it, {Sir}. But thank you, truly.", When = { Nature = { "Meek" } } },
			},
		},

		TR_TeaDone = {
			Label = "I must be going",
			Player = { "Thank you. I must be on my way.", "*stands* My thanks for the tea." },
			Replies = {
				"Safe roads, {Sir}. Come again.",
				{ Text = "Come back with stories!", When = { Nature = { "Gossip" } } },
				{ Text = "*bows*", When = { Nature = { "Stoic" } } },
			},
		},

		-- A taste of the new sake
		TR_SakeSweet = {
			Label = "Sweet, like blossoms",
			Trust = 2,
			Mood = 3,
			Sets = { Tagged, "TR_SakeSweet@7200" },
			Next = "Chat",
			Player = { "*sips* Soft and sweet. Like plum blossom.", "Sweet. Round. Easy to drink." },
			Replies = {
				"Sweet! Good. The townsfolk like it sweet.",
				{ Text = "Sweet? It's meant to be dry. ...Hm. Your tongue is young.", When = { Nature = { "Proud" } } },
				{ Text = "Mm. Sweeter than I wanted.", When = { Nature = { "Stoic" } } },
				{ Text = "Sweet... is that good? I think that's good.", When = { Nature = Shy } },
			},
		},

		TR_SakeDry = {
			Label = "Dry and sharp",
			Bond = 3,
			Mood = 4,
			Sets = { Tagged, "TR_SakeDry@7200" },
			Next = "Chat",
			Player = { "*sips* Dry. It cuts clean, like a good blade.", "Dry, with a sharp finish." },
			Replies = {
				"Dry! Just what I aimed for. You've a tongue, {Sir}.",
				{ Text = "Of course it is. The finest in the province. Now you know.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Like a blade! I'll tell the master you said so.", When = { Nature = { "Brave" } } },
				{ Text = "Dry as the headman's jokes! Ha, don't repeat that.", When = { Nature = { "Gossip" } } },
			},
		},

		TR_SakeSour = {
			Label = "Forgive me... sour",
			Bond = 4,
			Mood = -4,
			Sets = { Tagged, "TR_SakeSour@7200" },
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "*sips* Forgive me. It's gone sour.", "I'm sorry. There's a sourness in it." },
			Replies = {
				"Sour? ...*tastes* ...You're right. Something's in the tank. Thank you.",
				{ Text = "Sour?! ...*tastes again* ...Curse it all. Not a word to anyone.", When = { Nature = { "Proud" } } },
				{ Text = "Sour?! The whole tank? The master will kill me...", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Sour! Better to hear it from you than from the lord's steward.", When = { Nature = { "Brave" } } },
				{ Text = "*tastes* ...Yes. Thank you.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_SakeRefuse = {
			Label = "I don't drink",
			Next = "Chat",
			Player = { "I don't drink, forgive me.", "Not while I wear a sword." },
			Replies = {
				"More for me, then.",
				{ Text = "Refusing my sake? Hm. Your loss.", When = { Nature = { "Proud" } } },
				{ Text = "Not drink? A swordsman? I'll tell no one. Much.", When = { Nature = { "Gossip" } } },
			},
		},

		-- A slipping load
		TR_LoadSteady = {
			Label = "Steady it",
			Bond = 4,
			Mood = 4,
			Sets = { Tagged, "TR_Steadied@7200" },
			Next = "Chat",
			Player = { "*grabs the load* Got it. Tie it off.", "*braces the load* Go on, I have it." },
			Replies = {
				"*ties it off* There. Thank you, {Sir}. My back thanks you too.",
				{ Text = "*tightens the strap* ...Thank you. It slipped. It doesn't usually.", When = { Nature = { "Proud" } } },
				{ Text = "Oh, thank you, thank you! I thought it was going in the ditch.", When = { Nature = Shy } },
				{ Text = "Ha! Strong grip. Thanks, {Sir}!", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "*nods* Thanks.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_LoadCarry = {
			Label = "I'll carry it a while",
			Bond = 6,
			Mood = 6,
			Sets = { Tagged, "TR_Carried@7200" },
			Next = "Chat",
			Player = { "Give it here. I'll carry it to the crossroads.", "Let me take it. You rest." },
			Replies = {
				"You'd carry it? A swordsman? *hands it over* Heavier than it looks, eh?",
				{ Text = "I don't need... *sighs* ...Fine. Only to the crossroads.", When = { Nature = { "Proud" } } },
				{ Text = "A swordsman carrying my load! Nobody will believe this.", When = { Nature = { "Gossip" } } },
				{ Text = "I couldn't... oh, you already have it. Thank you, {Sir}.", When = { Nature = { "Meek", "Timid" } } },
				{ Text = "*a long look* ...Thank you.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_LoadPass = {
			Label = "Walk on",
			Trust = -1,
			Mood = -4,
			Player = { "*walks on*", "Not my load." },
			Replies = {
				"...Right. Of course. *the load thuds into the mud*",
				{ Text = "Hmph. Didn't need you anyway.", When = { Nature = { "Proud" } } },
				{ Text = "Swords and no hands, eh? Fine.", When = { Nature = { "Brave" } } },
			},
		},

		-- A net or a rope to hold
		TR_NetHold = {
			Label = "Grab hold",
			Trust = 1,
			Bond = 3,
			Give = { Item = "Fish Coocked Meat", Count = 1 },
			Sets = { Tagged, "TR_NetHelp@7200" },
			Next = "Chat",
			Player = { "*grabs the end* Like this?", "Here. I've got it." },
			Replies = {
				{ Text = "There! The tear. An otter, by the bite. Take a fish for your trouble.", When = { Job = { "fisherman" } } },
				{ Text = "Taut, good... found it. Take this fish, grilled this morning.", When = { Job = { "fisherman" } } },
				{ Text = "*heave* Free! Thank you. Here, a grilled fish from the boat.", When = { Job = { "ferryman" } } },
				{ Text = "There she comes! Strong arm. Take this. I caught it off the stern.", When = { Job = { "ferryman" } } },
				"Thank you, {Sir}. Here, for your trouble.",
			},
		},

		TR_NetWhy = {
			Label = "What happened to it?",
			Once = "TR_NetStory",
			Trust = 1,
			Next = "TR_NetPull",
			Player = { "What tore it?", "How did it get caught?" },
			Replies = {
				{ Text = "A kappa, my wife says. An otter, I say. The kappa is more fun at the teahouse.", When = { Job = { "fisherman" } } },
				{ Text = "A snag on a sunken log. The river hides things. Like old men hide debts.", When = { Job = { "fisherman" } } },
				{ Text = "An old pine root under the water. Catches my rope every flood, like it wants to cross too.", When = { Job = { "ferryman" } } },
				"The river, {Sir}. It's always the river.",
			},
		},

		TR_NetNo = {
			Label = "Not my trade",
			Player = { "Not my trade, sorry.", "Find someone else." },
			Replies = { "Hm. Swords don't fish, I suppose.", { Text = "Fine. I'll do it myself, like always.", When = { Nature = { "Proud" } } } },
		},

		-- A character to brush
		TR_BrushFortune = {
			Label = "Brush 'Fortune'",
			Trust = 2,
			Bond = 3,
			Sets = { Tagged, "TR_Fortune@7200" },
			Next = "Chat",
			Player = { "*brushes the character for fortune*", "Fortune. Everyone wants fortune." },
			Replies = {
				"Fortune! Bold strokes. That'll sell by nightfall.",
				{ Text = "Hm. Heavy on the last stroke. ...It has character, I'll give you that.", When = { Nature = { "Proud" } } },
				{ Text = "Fortune! A gambler will buy that, mark my words.", When = { Nature = { "Gossip" } } },
				{ Text = "Oh... it's lovely. Better than mine...", When = { Nature = { "Timid", "Meek" } } },
			},
		},

		TR_BrushPeace = {
			Label = "Brush 'Peace'",
			Trust = 2,
			Bond = 3,
			Sets = { Tagged, "TR_Peace@7200" },
			Next = "Chat",
			Player = { "*brushes the character for peace*", "Peace. We could all use it." },
			Replies = {
				"Peace. From a swordsman's hand. The priest will want that one.",
				{ Text = "*looks at it a long time* ...Good.", When = { Nature = { "Stoic" } } },
				{ Text = "Ha! Peace, from you? I like it.", When = { Nature = { "Brave" } } },
				{ Text = "Peace... yes. We need that here.", When = { Nature = { "Coward" } } },
			},
		},

		TR_BrushSword = {
			Label = "Brush 'Sword'",
			Trust = 1,
			Bond = 2,
			Sets = { Tagged, "TR_SwordChar@7200" },
			Next = "Chat",
			Player = { "*brushes the character for sword*", "Sword. What else would I write?" },
			Replies = {
				"Sword! Sharp strokes. Of course.",
				{ Text = "S-sword? On my work? Well... someone will buy it. I hope.", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Ha! A sword! The Shinsengumi will want it for the guard post.", When = { Nature = { "Brave", "Gossip" } } },
				{ Text = "Crude. Honest, but crude.", When = { Nature = { "Proud" } } },
			},
		},

		TR_BrushNo = {
			Label = "My hand is poor",
			Next = "Chat",
			Player = { "My brush hand is poor. Forgive me.", "I'd only ruin it." },
			Replies = { "Pity. Swords and brushes, they're meant to go together.", { Text = "Shy! A shy swordsman! Ha!", When = { Nature = { "Gossip" } } } },
		},

		-- New sandals
		TR_SandalBuy = {
			Label = "Buy a pair (4 Tetsu)",
			Spend = 4,
			Bond = 3,
			Mood = 4,
			Sets = { Tagged, "TR_NewSandals@7200" },
			Next = "Chat",
			Player = { "Deal. Four Tetsu.", "My feet thank you. Here." },
			Replies = {
				"Tie them snug at the ankle. You'll walk to the capital in those.",
				{ Text = "The best pair you'll ever wear. Don't wear them in the river.", When = { Nature = { "Proud" } } },
				{ Text = "Wait till they see you in these! Like a new person.", When = { Nature = { "Gossip" } } },
			},
		},

		TR_SandalHaggle = {
			Label = "Three Tetsu?",
			Mood = -1,
			Next = "TR_SandalDeal",
			Player = { "Three Tetsu, and I'll tell everyone where I got them.", "Would you take three?" },
			Replies = {
				"Three... hm. Very well, three.",
				{ Text = "Four. The straw doesn't haggle, and neither do I.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Three...? Oh... well... for you, three.", When = { Nature = Shy } },
				{ Text = "Three, and you tell everyone! Deal!", When = { Nature = { "Gossip" } } },
				{ Text = "Ha! Three, then, for the nerve of asking.", When = { Nature = { "Brave" } } },
			},
		},

		TR_SandalCheap = {
			Label = "Pay three Tetsu",
			Show = { Nature = { "Coward", "Timid", "Meek", "Gossip", "Brave" } },
			Spend = 3,
			Bond = 2,
			Sets = { Tagged, "TR_NewSandals@7200" },
			Next = "Chat",
			Player = { "Three it is. Thank you.", "*counts out three coins*" },
			Replies = { "*hands them over* Snug at the ankle, {Sir}.", { Text = "Remember: tell everyone!", When = { Nature = { "Gossip" } } } },
		},

		TR_SandalNo = {
			Label = "My feet are fine",
			Player = { "My feet are fine, thanks.", "They have a few ri left in them." },
			Replies = { "Fine until the next hill, {Sir}.", { Text = "Limp on, then.", When = { Nature = { "Proud" } } } },
		},

		-- The peddler's charms
		TR_CharmBuy = {
			Label = "Buy a charm (6 Tetsu)",
			Spend = 6,
			Bond = 2,
			Mood = 4,
			Sets = { Tagged, "TR_Charm@7200" },
			Next = "Chat",
			Player = { "One charm. I could use the luck.", "Here. Keep me alive." },
			Replies = {
				"Hang it from your sash. Never open it. Opening it lets the luck out.",
				{ Text = "From the great shrine itself! Well. From near it. Near enough.", When = { Nature = { "Gossip" } } },
				{ Text = "Ha! Luck for the bold. Not that you need it.", When = { Nature = { "Brave" } } },
			},
		},

		TR_CharmNews = {
			Label = "Any news from the road?",
			Action = "Rumor",
			Next = "NewsFollow",
			Player = { "What news from the road?", "Heard anything on your travels?" },
			Replies = { "Nothing worth a charm, {Sir}." },
			Branches = { Enough = { "That's all the road gave me this week.", "Buy a charm and I might remember more. Ha!" } },
		},

		TR_CharmDoubt = {
			Label = "Is that charm real?",
			Once = "TR_CharmDoubted",
			Trust = 1,
			Next = "TR_CharmSale",
			Player = { "Is that charm real?", "Fox spirits? Really?" },
			Replies = {
				"As real as your coin, {Sir}! ...You do have coin?",
				{ Text = "Real? I don't sell fakes. Others do. Not me.", When = { Nature = { "Proud" } } },
				{ Text = "Y-yes! ...Probably. A priest said so. Some priest.", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Real enough that {Someone} hasn't seen a fox since he bought one!", When = { Nature = { "Gossip" } } },
				{ Text = "Real enough.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_CharmNo = {
			Label = "Nothing today",
			Player = { "Nothing today, thank you.", "Not today." },
			Replies = { "Next time, {Sir}! I'm back in a month.", { Text = "Oh, but you'll miss the news!", When = { Nature = { "Gossip" } } } },
		},

		-- A taste from the pot or the press
		TR_TastePerfect = {
			Label = "It's perfect",
			Trust = 2,
			Mood = 4,
			Sets = { Tagged, "TR_Tasted@7200" },
			Next = "Chat",
			Player = { "*tastes* Perfect. Don't change a thing.", "*tastes* Delicious." },
			Replies = {
				"Perfect! Ha, then I'll stop fussing.",
				{ Text = "I know. I wanted to hear you say it.", When = { Nature = { "Proud" } } },
				{ Text = "Truly? Oh... thank you, {Sir}.", When = { Nature = Shy } },
				{ Text = "*nods* Good.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_TasteHonest = {
			Label = "Not quite there",
			Bond = 3,
			Sets = { Tagged, "TR_TastedHonest@7200" },
			Next = "Chat",
			Player = {
				"*tastes* Good. Not quite there, though.",
				{ Text = "*tastes* Good. A pinch more salt, maybe.", When = { Job = { "cook" } } },
				{ Text = "*tastes* Good. A little too firm, maybe.", When = { Job = { "tofu maker" } } },
			},
			Replies = {
				{ Text = "*tastes* ...A pinch. You're right.", When = { Job = { "cook" } } },
				{ Text = "Too firm... less weight on the press. You're right.", When = { Job = { "tofu maker" } } },
				{ Text = "Hm. ...*tastes* ...Fine. You're right. Don't look so pleased.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Honest! I like that.", When = { Nature = { "Brave" } } },
				{ Text = "Oh no, is it bad? Not bad? Just a little? Oh, good.", When = { Nature = { "Coward" } } },
				"Hm. I'll fix it. Thank you, {Sir}.",
			},
		},

		TR_TasteRude = {
			Label = "Tastes like dishwater",
			Trust = -4,
			Mood = -8,
			Stress = 8,
			Reason = "Insult",
			Next = "Chat",
			NextWhenUpset = "Tense",
			Player = { "Tastes like dishwater.", "Is this meant for pigs?" },
			Replies = {
				"Dishwater?! Then go and drink from the river, {Sir}.",
				{ Text = "Out. Off my bench. Now.", When = { Nature = { "Proud" } } },
				{ Text = "Oh... I'm sorry... I'll throw it out...", When = { Nature = Shy } },
				{ Text = "Say that again and you'll wear it, {Sir}.", When = { Nature = { "Brave" } } },
				{ Text = "Dishwater! Oh, I'll remember that. So will everyone.", When = { Nature = { "Gossip" } } },
				{ Text = "*takes the bowl back without a word*", When = { Nature = { "Stoic" } } },
			},
		},

		TR_TasteNo = {
			Label = "I'm not hungry",
			Player = { "I'm not hungry, thank you.", "Another time." },
			Replies = { "More for the next guest, then." },
		},

		-- Handing over a tool
		TR_ToolRight = {
			Label = "Hand the right one",
			Trust = 2,
			Bond = 2,
			Sets = { Tagged, "TR_Tool@7200" },
			Next = "Chat",
			Player = {
				"Here.",
				{ Text = "*hands over the narrow chisel*", When = { Job = { "carpenter" } } },
				{ Text = "*hands over the curved knife*", When = { Job = { "cooper" } } },
			},
			Replies = {
				"That's it. You listen. Rare, in a swordsman.",
				{ Text = "Hm. At least you know narrow from wide.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Better than my apprentice. Don't tell him.", When = { Nature = { "Gossip" } } },
				{ Text = "*nods*", When = { Nature = { "Stoic" } } },
			},
		},

		TR_ToolWrong = {
			Label = "Hand whichever",
			Trust = 1,
			Next = "Chat",
			Player = {
				"This one?",
				{ Text = "*hands over a wide chisel*", When = { Job = { "carpenter" } } },
				{ Text = "*hands over a straight knife*", When = { Job = { "cooper" } } },
			},
			Replies = {
				"That's the wrong one. ...I'll use it anyway. Somehow.",
				{ Text = "Wrong. Of course. Give it here.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Wrong one. Close enough, I'll make it work.", When = { Nature = { "Brave" } } },
			},
		},

		TR_ToolAsk = {
			Label = "Why so many tools?",
			Once = "TR_ToolStory",
			Trust = 1,
			Next = "TR_ToolPass",
			Player = { "Why so many of them?", "Do you really need all these?" },
			Replies = {
				{ Text = "Forty chisels, each for one cut. A carpenter's chest is a whole life, {Sir}.", When = { Job = { "carpenter" } } },
				{ Text = "Each curve of stave wants its own knife. Like each sword wants its own hand.", When = { Job = { "cooper" } } },
				"Every cut wants its own blade, {Sir}.",
			},
		},

		TR_ToolNo = {
			Label = "Get it yourself",
			Mood = -4,
			Player = { "Get it yourself.", "I'm not your apprentice." },
			Replies = { "Hm. Thanks for nothing, {Sir}.", { Text = "Swords make people lazy.", When = { Nature = { "Proud", "Brave" } } } },
		},

		-- Smell this
		TR_HerbMugwort = {
			Label = "Mugwort?",
			Trust = 2,
			Bond = 2,
			Sets = { Tagged, "TR_HerbKnew@7200" },
			Next = "Chat",
			Player = { "*sniffs* Mugwort?", "That's mugwort, isn't it?" },
			Replies = {
				"Yes! For moxa, and to slow bleeding. You'd be surprised how few know.",
				{ Text = "Correct. Perhaps you'll live long.", When = { Nature = { "Proud", "Stoic" } } },
				{ Text = "Yes! {Someone} thought it was tea. He drank it.", When = { Nature = { "Gossip" } } },
			},
		},

		TR_HerbPoison = {
			Label = "Smells like poison",
			Trust = 1,
			Sets = { Tagged, "TR_HerbWary@7200" },
			Next = "Chat",
			Player = { "Smells like poison.", "Something deadly?" },
			Replies = {
				"Ha! Not this one. But you're right to be careful.",
				{ Text = "Poison? It's mugwort. Swordsmen.", When = { Nature = { "Proud" } } },
				{ Text = "P-poison? No! Oh, you scared me. It's mugwort.", When = { Nature = { "Coward", "Timid" } } },
			},
		},

		TR_HerbTell = {
			Label = "Tell me, please",
			Once = "TR_HerbLesson",
			Bond = 3,
			Give = { Item = "Bandage", Count = 1 },
			Next = "Chat",
			Player = { "I don't know it. Teach me?", "I've no idea. What is it?" },
			Replies = {
				"Mugwort. Rub it on a cut and it slows the bleeding. Here, a clean wrap with some inside.",
				{ Text = "Mugwort. For cuts. *presses a wrapping into your hand*", When = { Nature = { "Stoic" } } },
				{ Text = "Mugwort! Take a wrap with some inside. You'll thank me in a fight.", When = { Nature = { "Gossip", "Brave" } } },
			},
		},

		TR_HerbNo = {
			Label = "Not now",
			Player = { "Not now.", "I'll pass." },
			Replies = { "When you're bleeding, {Sir}, remember the smell." },
		},

		-- A cracked bowl
		TR_BowlBuy = {
			Label = "Buy it (8 Tetsu)",
			Spend = 8,
			Bond = 4,
			Mood = 5,
			Sets = { Tagged, "TR_Bowl@7200" },
			Next = "Chat",
			Player = { "I'll take it. Cracks and all.", "Here. It has character." },
			Replies = {
				"Mend it with gold lacquer and it's worth more than whole. Thank you, {Sir}.",
				{ Text = "You have taste. More than the tea masters, some days.", When = { Nature = { "Proud" } } },
				{ Text = "Oh! You... you really want it? Thank you...", When = { Nature = Shy } },
			},
		},

		TR_BowlGold = {
			Label = "Mend it with gold",
			Trust = 2,
			Bond = 2,
			Next = "Chat",
			Player = { "Mend it with gold lacquer. Keep it.", "Don't sell it. Mend the crack with gold." },
			Replies = {
				"A swordsman who knows about mended bowls. You surprise me.",
				{ Text = "I know how to mend a bowl. ...But you're right. I'll keep it.", When = { Nature = { "Proud" } } },
				{ Text = "...Yes. I'll keep it.", When = { Nature = { "Stoic" } } },
			},
		},

		TR_BowlNo = {
			Label = "Not for me",
			Player = { "Not for me, thank you.", "I've nowhere to carry it." },
			Replies = { "Someone will love it. Cracked things find their people." },
		},

		-- The paddy, by season
		TR_PaddyHelp = {
			Label = "Gladly",
			Bond = 4,
			Mood = 4,
			Give = { Item = "Rice", Count = 1 },
			Sets = { Tagged, "TR_PaddyHelped@7200" },
			Next = "Chat",
			Player = { "Gladly. Show me.", "*rolls up sleeves* Where do I start?" },
			Replies = {
				{ Text = "Hand me seedlings as I plant. Three at a time... there. Take some rice for the help.", When = { Season = { "Spring", "Summer" } } },
				{ Text = "Just in time! Not one sheaf got wet. Here, rice from last year's crop.", When = { Season = { "Autumn" } } },
				{ Text = "Tight, twist, tight... there! A rope fit for the kami. Take some rice.", When = { Season = { "Winter" } } },
				"Thank you, {Sir}. Take some rice.",
			},
		},

		TR_PaddySorry = {
			Label = "Sorry, I'll step back",
			Trust = 1,
			Next = "Chat",
			Player = { "Forgive me. I'll step back.", "Sorry. I'll keep out of the way." },
			Replies = { "No harm. Rice forgives. Usually.", { Text = "Hm. Watch where you walk next time.", When = { Nature = { "Proud" } } } },
		},

		TR_PaddyNo = {
			Label = "Not now",
			Player = { "Not now.", "I'm in a hurry." },
			Replies = { "Hm. The rice won't wait for you either, {Sir}." },
		},

		-- A guard's curiosity
		TR_StanceShow = {
			Label = "Show my stance",
			Trust = 2,
			Bond = 3,
			Sets = { Tagged, "TR_Stance@7200" },
			Next = "Chat",
			Player = { "*settles into a stance, hand on the hilt*", "*shows a guard stance, blade undrawn*" },
			Replies = {
				"Hm. Low, balanced. Your back foot's a little lazy.",
				{ Text = "Not bad. Not good. Your weight's too far forward.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Solid. I wouldn't want to meet that on a dark road.", When = { Nature = { "Brave" } } },
				{ Text = "*nods* Good.", When = { Nature = { "Stoic" } } },
				{ Text = "That's... very frightening. Good, I mean.", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Ha! I win the bet. Wait till the others hear.", When = { Nature = { "Gossip" } } },
			},
		},

		TR_StanceFirst = {
			Label = "Show me yours first",
			Trust = 2,
			Next = "Chat",
			Player = { "You first.", "Show me how the Shinsengumi stands." },
			Replies = {
				"*raises the jitte* Like this. Catch, twist, take them alive. Different work.",
				{ Text = "*plants the staff* Like this. I learned it from a master. You'd not get it.", When = { Nature = { "Proud" } } },
				{ Text = "Ha! Fair. *swings the staff into guard* There. Your turn next time.", When = { Nature = { "Brave" } } },
			},
		},

		TR_StanceNo = {
			Label = "Not in the street",
			Trust = 1,
			Next = "Chat",
			Player = { "Not in the street.", "A blade isn't for show." },
			Replies = { "Wise. The street's for walking.", { Text = "Hm. Or you've something to hide.", When = { Nature = { "Proud" } } } },
		},
	},

	Openers = {
		-- Callbacks: how lending a hand went, and the lesson
		{
			Id = "TR_NeedHands",
			When = { Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false, Flag = "TR_Knack", NoFlag = "TR_Helped" },
			Lines = Speak("Again", NeedLeads),
			Node = "TR_LendHow",
		},
		{
			Id = "TR_Teased",
			When = { Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false, Flag = "TR_Clumsy" },
			Lines = Speak("Tease"),
			Node = "TR_Tease",
		},
		{
			Id = "TR_StudentBack",
			When = { Standing = Civil, Attitude = Calm, Hurt = false, Wanted = false, Flag = "TR_Taught" },
			Lines = {
				"My student! Do you remember what I taught you?",
				{ Text = "Ah, my pupil. Well? Recite the lesson.", When = { Nature = { "Proud" } } },
				{ Text = "Oh, it's you! Do you... remember the lesson?", When = { Nature = { "Timid", "Meek" } } },
				{ Text = "My student! I told everyone I taught a swordsman. Prove it: what did I teach you?", When = { Nature = { "Gossip" } } },
				{ Text = "Student. The lesson?", When = { Nature = { "Stoic" } } },
			},
			Node = "TR_Recall",
		},

		-- NPCs at work
		{
			Id = "TR_Blade",
			When = AtWork({ "blacksmith" }),
			Lines = {
				"You there, you carry a sword. Settle something: which of these two edges is truer?",
				{ Text = "Swordsman. One of these is mine, one my apprentice's. Which is better? Be honest.", When = { Nature = { "Proud", "Stoic", "Brave" } } },
				{ Text = "Oh, a real swordsman! Judge these two blades, quick. I've a bet with {Someone}.", When = { Nature = { "Gossip" } } },
				{ Text = "Um, {Sir}... would you look at these two blades? I can't tell anymore which is better.", When = { Nature = Shy } },
			},
			Node = "TR_BladeJudge",
		},
		{
			Id = "TR_Colors",
			When = AtWork({ "weaver", "seamstress" }),
			Lines = {
				"Oh, {Sir}! Which do you like better, the indigo or the persimmon? I can't decide.",
				{ Text = "Quick, {Sir}, settle it: indigo or persimmon? {Woman} says persimmon, but she's wrong.", When = { Nature = { "Gossip" } } },
				{ Text = "Um... {Sir}? If it's no bother... which color do you like? This one, or this?", When = { Nature = Shy } },
				{ Text = "You. You've eyes. Indigo or persimmon, for a festival kimono? Choose well.", When = { Nature = { "Proud" } } },
				{ Text = "*holds up two cloths* Which?", When = { Nature = { "Stoic" } } },
				{ Text = "Ha, a fresh eye! Indigo or persimmon? Don't think, just say.", When = { Nature = { "Brave" } } },
			},
			Node = "TR_ColorPick",
		},
		{
			Id = "TR_Tea",
			When = AtWork({ "teahouse maid" }),
			Lines = {
				"Welcome, {Sir}! Sit, rest your feet. Tea? Five Tetsu, and the dango's fresh.",
				{ Text = "Come in out of the rain, {Sir}! Hot tea, five Tetsu. You look half drowned.", When = { Weather = { "Rain" } } },
				{ Text = "{Sir}, you're blue with cold! Sit by the brazier. Tea, five Tetsu?", When = { Weather = { "Snow" } } },
				{ Text = "Still serving, {Sir}. Tea or warm sake, five Tetsu. The fire's still in.", When = { Time = { "Evening", "Night" } } },
			},
			Node = "TR_TeaServe",
		},
		{
			Id = "TR_Sake",
			When = AtWork({ "sake brewer" }),
			Lines = {
				"You, {Sir}. Taste this, from the new tank. Honest opinion: too sweet?",
				{ Text = "Swordsman. Taste this. Then tell me it isn't the finest in the province.", When = { Nature = { "Proud" } } },
				{ Text = "Taste this! Don't tell the master brewer I'm sharing the new batch.", When = { Nature = { "Gossip" } } },
				{ Text = "Um... {Sir}, would you taste this? I'm not sure it's right...", When = { Nature = Shy } },
			},
			Node = "TR_SakeTaste",
		},
		{
			Id = "TR_Load",
			When = AtWork({ "porter", "woodcutter", "charcoal burner" }),
			Lines = {
				"Hup... {Sir}, could you steady this a moment? The strap's slipping.",
				{ Text = "Careful, {Sir}! Steady my basket? If the charcoal falls, it's dust.", When = { Job = { "charcoal burner" } } },
				{ Text = "Hold there, {Sir}! The rope on this bundle's going. Grab the end?", When = { Job = { "woodcutter" } } },
				{ Text = "{Sir}! The pole's sliding off my shoulder... could you take one end?", When = { Job = { "porter" } } },
			},
			Node = "TR_LoadHelp",
		},
		{
			Id = "TR_Net",
			When = AtWork({ "fisherman", "ferryman" }),
			Lines = {
				{ Text = "Hold that end, would you, {Sir}? There's a tear somewhere, and my hands are full.", When = { Job = { "fisherman" } } },
				{ Text = "Crossing, {Sir}? No? Then lend an arm. The tow rope's caught on a snag.", When = { Job = { "ferryman" } } },
			},
			Node = "TR_NetPull",
		},
		{
			Id = "TR_Brush",
			When = AtWork({ "lantern maker", "umbrella maker" }),
			Lines = {
				{ Text = "{Sir}, they say a swordsman's hand is a calligrapher's. Paint a character on this lantern?", When = { Job = { "lantern maker" } } },
				{ Text = "{Sir}! Would you brush a character on this umbrella? A customer wants something bold.", When = { Job = { "umbrella maker" } } },
			},
			Node = "TR_BrushPick",
		},
		{
			Id = "TR_Sandals",
			When = AtWork({ "sandal maker" }),
			Lines = {
				"{Sir}, look at your sandals! The straw's through at the heel. A fresh pair, four Tetsu?",
				{ Text = "Oh, those sandals! Everyone's been staring. A new pair for four Tetsu, and they'll stop.", When = { Nature = { "Gossip" } } },
				{ Text = "Those sandals shame you, {Sir}. Mine are the best for three valleys. Four Tetsu.", When = { Nature = { "Proud" } } },
				{ Text = "Um, {Sir}... your sandals... I could make you a pair. Four Tetsu. If you like.", When = { Nature = Shy } },
			},
			Node = "TR_SandalOffer",
		},
		{
			Id = "TR_Charm",
			When = AtWork({ "peddler" }),
			Lines = {
				"Combs! Needles! Charms against fox spirits! And for a swordsman, luck in battle. Six Tetsu!",
				{ Text = "Fresh from the post town, {Sir}! Combs, needles, news. The news is free with a charm.", When = { Nature = { "Gossip" } } },
				{ Text = "Oh, um... {Sir}? I have charms... good ones. For the road. Six Tetsu...", When = { Nature = Shy } },
				{ Text = "A charm from the great shrine, {Sir}. Not the cheap kind the last peddler sold. Six Tetsu.", When = { Nature = { "Proud" } } },
			},
			Node = "TR_CharmSale",
		},
		{
			Id = "TR_Taste",
			When = AtWork({ "cook", "tofu maker" }),
			Lines = {
				{ Text = "{Sir}! Taste this broth for me. Does it want more salt? My tongue's tired.", When = { Job = { "cook" } } },
				{ Text = "{Sir}, taste this. Still warm from the press. Too firm?", When = { Job = { "tofu maker" } } },
				{ Text = "Taste this. Then tell me you've had better on the highway.", When = { Job = { "cook" }, Nature = { "Proud" } } },
			},
			Node = "TR_TasteTry",
		},
		{
			Id = "TR_Tool",
			When = AtWork({ "carpenter", "cooper" }),
			Lines = {
				{ Text = "Hand me that chisel, {Sir}? No, the other one. The narrow one.", When = { Job = { "carpenter" } } },
				{ Text = "{Sir}, pass me the drawknife? The curved one, by your foot.", When = { Job = { "cooper" } } },
			},
			Node = "TR_ToolPass",
		},
		{
			Id = "TR_Herb",
			When = AtWork({ "herb seller" }),
			Lines = {
				"{Sir}, smell this. Do you know it? Every swordsman should.",
				{ Text = "Oh, {Sir}, smell this! Go on. Half the village doesn't know it, and they should.", When = { Nature = { "Gossip" } } },
				{ Text = "Um... {Sir}? Would you smell this? Do you... know it?", When = { Nature = Shy } },
				{ Text = "Smell this. A swordsman who doesn't know it bleeds to death.", When = { Nature = { "Proud" } } },
			},
			Node = "TR_HerbSniff",
		},
		{
			Id = "TR_Bowl",
			When = AtWork({ "potter" }),
			Lines = {
				"{Sir}! This bowl cracked in the kiln. My best, too. Half price, eight Tetsu?",
				{ Text = "Cracked in the kiln, {Sir}, but still finer than anything in the post town. Eight Tetsu.", When = { Nature = { "Proud" } } },
				{ Text = "Um... it cracked in the firing... but it holds rice. Eight Tetsu? Or less...", When = { Nature = Shy } },
			},
			Node = "TR_BowlSale",
		},
		{
			Id = "TR_Paddy",
			When = AtWork({ "rice farmer" }),
			Lines = {
				{ Text = "Mind your feet, {Sir}! The seedlings are new. Walk on the dike, not the mud.", When = { Season = { "Spring", "Summer" } } },
				{ Text = "{Sir}, rain's coming over the hill. Would you help me get the sheaves under cover?", When = { Season = { "Autumn" } } },
				{ Text = "{Sir}, the New Year rope for the shrine. Would you hold the end while I twist?", When = { Season = { "Winter" } } },
			},
			Node = "TR_PaddyAsk",
		},
		{
			Id = "TR_Stance",
			When = AtWork({ "guard" }),
			Lines = {
				"You. Swordsman. Show me your stance. I'm curious how they teach it where you're from.",
				{ Text = "Swordsman. Let's see your stance. Most wanderers stand like scarecrows.", When = { Nature = { "Proud" } } },
				{ Text = "Um... swordsman? Would you show me your stance? I only know the staff...", When = { Nature = { "Coward", "Timid" } } },
				{ Text = "Show me how you stand! The others bet you're all show. I said no.", When = { Nature = { "Gossip" } } },
			},
			Node = "TR_StanceAsk",
		},
	},

	Inject = {
		VillagerTalk = { "TR_Trade" },
		GuardTalk = { "TR_Trade" },
		WorkFollow = { "TR_Teach", "TR_TeachMore" },
	},
}

return Pack
