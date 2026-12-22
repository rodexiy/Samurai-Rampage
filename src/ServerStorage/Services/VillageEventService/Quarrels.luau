-- What two villagers shout at each other before it comes to kicks (Quarrel). A is the one who will kick,
-- B the other; each entry is { Speaker, Text }. {A} and {B} are their names, with {A.He}, {B.His}...
export type Line = { string }

local Quarrels: { { Line } } = {
	{
		{ "A", "Three weeks, {B}. Three weeks you've had my ladder." },
		{ "B", "Your ladder? It was my uncle's ladder!" },
		{ "A", "Your uncle fell off it because it was MINE and he was stealing it!" },
		{ "B", "He limps to this day, and you talk about ladders!" },
	},
	{
		{ "A", "You sold me a hen that doesn't lay!" },
		{ "B", "I sold you a hen. I never said what kind." },
		{ "A", "It's a rooster, {B}!" },
		{ "B", "Then you got a bargain! Listen to it sing!" },
	},
	{
		{ "A", "Tell me again how my fence ended up on your side." },
		{ "B", "The wind moved it." },
		{ "A", "The wind dug nine holes, did it?" },
		{ "B", "It was a strong wind!" },
	},
	{
		{ "A", "You've been telling people my miso smells of feet." },
		{ "B", "I said it smells of old feet. Get it right." },
		{ "A", "My grandmother made that recipe!" },
		{ "B", "And how were her feet?" },
	},
	{
		{ "A", "The tax man came to MY door asking about YOUR rice, {B}." },
		{ "B", "And what did you tell him?" },
		{ "A", "The truth! I won't lie to the castle for you!" },
		{ "B", "You sold your own neighbour for a pat on the head!" },
	},
	{
		{ "A", "You left the gate open last night. The gate, {B}! At night!" },
		{ "B", "Nothing came in." },
		{ "A", "Something COULD have! My children sleep ten steps from there!" },
		{ "B", "Then close it yourself, if you're so afraid of the dark!" },
	},
	{
		{ "A", "You owe me for the sake, {B}." },
		{ "B", "What sake?" },
		{ "A", "The sake you don't remember because you drank all of it!" },
		{ "B", "Then it can't have been very good sake." },
	},
}

return Quarrels
