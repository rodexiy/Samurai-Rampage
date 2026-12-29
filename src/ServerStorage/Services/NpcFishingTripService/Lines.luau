-- What an NPC says on a fishing trip with a player (NpcFishingTripService). {P} is the player, {N...} the
-- NPC and its family, {Fish} the fish the player just caught.
export type Pool = { string }

local Lines = {}

-- Off they go.
Lines.Leaving = {
	"Lead the way, {P}. I'm right behind you.",
	"After you, {P}. The pier is down by the water.",
	"Let's go, before someone finds me work to do.",
}

-- The player gets too far ahead.
Lines.Lagging = {
	"Wait for me, {P}!",
	"Slow down! The fish aren't going anywhere!",
	"These legs are not as young as yours, {P}!",
}

-- At the pier, but on a horse too fast to get off.
Lines.Passing = {
	"Slow down, {P}! The pier is right here!",
	"This is it! Stop the horse and I'll get off.",
}

-- Close to the pier, it goes on ahead.
Lines.Near = {
	"There it is! I'll go ahead and take my spot.",
	"I can smell the water already. Come, I'll be at the end of the pier.",
	"Here we are. Let me get my line wet, come and join me.",
}

Lines.Arrived = {
	"Ahh. This is the spot. Take out your rod, {P}, there's room for two.",
	"Quiet, isn't it? Cast your line, {P}. No hurry.",
	"My favorite place in the world. Sit, stand, fish, whatever you like.",
}

-- Things it talks about while they fish, one bubble after another.
Lines.Topics = {
	{ "My father {N.Father} taught me here.", "He never said much. He said the fish did the talking." },
	{ "Do you know what I like about fishing?", "Nobody asks you to hurry." },
	{ "{N.Spouse} says I come here to run from work.", "...{N.Spouse} is right." },
	{ "When I was a child I fell off this very pier.", "{N.Brother} laughed so hard he fell in after me." },
	{ "The water was full of boats once.", "These days most mornings it's only the birds and me." },
	{ "You carry that sword everywhere, {P}.", "Here, at least, you can let it rest a while." },
	{ "They say an old carp lives under these planks, as long as a man.", "I've never seen it. But something steals my bait." },
	{ "I bring {N.Son} here sometimes.", "Talks the whole time. We never catch a thing. Best days of my life." },
	{ "Some nights you see lanterns out on the water, and no boat under them.", "I go home early on those nights." },
	{ "Rice, taxes, the roof that leaks...", "You sit here a while and it all gets smaller." },
	{ "A traveler once told me the sea has no other side.", "I told him he hadn't rowed far enough." },
	{ "I don't bring just anyone here, you know.", "I'm glad you came, {P}." },
} :: { Pool }

-- Something bites on its own line, and how it ends.
Lines.Bite = {
	"Oh! Oh, I've got one!",
	"There! It's pulling!",
	"Shh... shh... now!",
}

Lines.Landed = {
	"Ha! Look at that! Dinner is settled.",
	"Got you! {N.Spouse} won't believe it.",
	"A small one, but it counts. It counts!",
}

Lines.Escaped = {
	"Ah! It got away... it was this big, I swear.",
	"Gone. And my bait with it.",
	"Next time, you slippery thing.",
}

-- The player catches something.
Lines.Praise = {
	"Well done, {P}! That's a fine {Fish}!",
	"A {Fish}! And here I thought I was the fisherman.",
	"Look at that {Fish}! You have the hands for it, {P}.",
	"Ha! Save some for the rest of us, {P}!",
}

-- It is time to go home.
Lines.Done = {
	"Well, that's enough for one day. Thank you for the company, {P}. I needed this.",
	"I should head back before they come looking for me. We'll do this again, {P}.",
	"The day got away from us. It was good, {P}. Truly.",
}

-- The player says goodbye first.
Lines.Goodbye = {
	"I'll walk back too. Take care on the road, {P}.",
	"Then I'll pack up as well. Until next time, {P}.",
}

-- The player left it alone, on the way or at the pier.
Lines.Left = {
	"...Gone. Well. The road home it is, then.",
	"Did {P} forget me? ...I'll head back.",
}

return Lines
