-- How NPC speech bubbles (NpcBubbleController) look and pace their text. Text is drawn with the
-- HyperText library (ReplicatedStorage.Shared.Vendor.HyperText); Open and Close wrap a line in its
-- markup tags (see the library's README for every tag).
export type Tone = {
	-- Tags opened before the line and closed after it.
	Open: string,
	Close: string,
	-- Seconds between two letters as the line is written.
	Interval: number,
	Panel: Color3,
	Stroke: Color3,
	-- Whether words of KeywordGroups take their color in this tone.
	Keywords: boolean,
}
export type KeywordGroup = { Color: Color3, Words: { string } }

local BubbleConfig = {}

BubbleConfig.FontFamily = "rbxassetid://12187366657"
BubbleConfig.TextSize = 17
BubbleConfig.TextColor = Color3.fromRGB(238, 228, 208)
-- The widest the text runs before it wraps, in pixels.
BubbleConfig.MaxWidth = 260
BubbleConfig.DefaultTone = "Calm"

-- How long a bubble stays after its line is written: a base plus a little per letter.
BubbleConfig.HoldBase = 2.2
BubbleConfig.HoldPerLetter = 0.05
BubbleConfig.HoldMax = 8
BubbleConfig.FadeInSeconds = 0.15
BubbleConfig.FadeOutSeconds = 0.35
BubbleConfig.RiseOffset = 10

-- In a conversation, how long after a line is fully written the next person starts theirs.
BubbleConfig.TurnGap = 1
-- What it takes for a line to reach the player and its bubble to open, before the first letter.
BubbleConfig.StartSeconds = 0.2
-- Letters are written at most one per frame, so an interval lasts a whole number of frames.
BubbleConfig.FrameSeconds = 1 / 60

-- While the player talks to someone, everyone else's bubbles fade to this.
BubbleConfig.BackgroundTransparency = 0.5
BubbleConfig.FocusFadeSeconds = 0.2
-- The bubbles of the one the player talks to stand out with this edge.
BubbleConfig.FocusStroke = Color3.fromRGB(246, 214, 140)

BubbleConfig.NameColors = {
	Guard = Color3.fromRGB(150, 182, 226),
	Villager = Color3.fromRGB(214, 176, 104),
	Player = Color3.fromRGB(180, 205, 235),
}

local Ink = Color3.fromRGB(26, 21, 18)
local Gold = Color3.fromRGB(201, 164, 98)

BubbleConfig.Tones = {
	Calm = {
		Open = "<anim=slide dir=up dur=.25 offset=.35 rot=0>",
		Close = "</anim>",
		Interval = 0.018,
		Panel = Ink,
		Stroke = Gold,
		Keywords = true,
	},
	-- Pain and alarm: big, red and shaking.
	Shout = {
		Open = "<size=20><weight=bold><color=255,128,104><shake=true maxOffset=.05 maxRot=5 loop=true freq=24>",
		Close = "</shake></color></weight></size>",
		Interval = 0.01,
		Panel = Color3.fromRGB(42, 14, 12),
		Stroke = Color3.fromRGB(214, 66, 52),
		Keywords = false,
	},
	-- Threats and anger: a jolt as the words land.
	Angry = {
		Open = "<color=244,170,128><weight=bold><shake=true maxOffset=.04 maxRot=3 dur=.5 fade=true>",
		Close = "</shake></weight></color>",
		Interval = 0.014,
		Panel = Color3.fromRGB(36, 18, 14),
		Stroke = Color3.fromRGB(196, 92, 60),
		Keywords = true,
	},
	-- Fear: pale, trembling letters.
	Scared = {
		Open = "<italic=true><color=200,208,220><anim=wiggle loop=true freq=7 amp=.06 offset=.2 rot=false>",
		Close = "</anim></color></italic>",
		Interval = 0.03,
		Panel = Color3.fromRGB(20, 22, 28),
		Stroke = Color3.fromRGB(128, 140, 164),
		Keywords = true,
	},
	-- Gossip and asides: small, grey and slanted.
	Whisper = {
		Open = "<size=15><italic=true><color=178,170,158><anim=slide dir=up dur=.3 offset=.2 rot=0>",
		Close = "</anim></color></italic></size>",
		Interval = 0.03,
		Panel = Color3.fromRGB(24, 22, 20),
		Stroke = Color3.fromRGB(110, 102, 92),
		Keywords = true,
	},
	-- Awe: gold letters that sparkle.
	Awe = {
		Open = "<color=250,226,160><shiny=true><anim=bounce dir=up dur=.4 offset=.4>",
		Close = "</anim></shiny></color>",
		Interval = 0.024,
		Panel = Color3.fromRGB(32, 26, 14),
		Stroke = Color3.fromRGB(236, 196, 92),
		Keywords = true,
	},
	-- What the player says.
	Player = {
		Open = "<color=226,234,246><anim=slide dir=up dur=.2 offset=.3 rot=0>",
		Close = "</anim></color>",
		Interval = 0.012,
		Panel = Color3.fromRGB(18, 22, 34),
		Stroke = Color3.fromRGB(116, 146, 196),
		Keywords = true,
	},
} :: { [string]: Tone }

-- Words that take their own color wherever they appear (lowercase; plurals listed apart), in English
-- and Portuguese. Japanese has no spaces to tell words apart by, so its lines keep one color.
BubbleConfig.KeywordGroups = {
	{
		Color = Color3.fromRGB(232, 84, 70),
		Words = {
			"blade", "blades", "sword", "swords", "steel", "kill", "killed", "killer", "murder", "murderer",
			"die", "dead", "death", "blood", "madman", "attack", "attacked", "cut", "weapon",
			"lâmina", "lâminas", "espada", "espadas", "aço", "matar", "matou", "assassino", "assassinato",
			"morrer", "morto", "morta", "mortos", "morte", "sangue", "louco", "ataque", "atacou", "arma",
		},
	},
	{
		Color = Color3.fromRGB(128, 172, 232),
		Words = { "guard", "guards", "magistrate", "watch", "law", "lord", "captain", "guarda", "guardas", "magistrado", "lei", "senhor", "capitão", "doshin", "shinsengumi", "oda", "nobunaga", "lorde" },
	},
	{
		Color = Color3.fromRGB(132, 206, 150),
		Words = {
			"sorry", "apologize", "apology", "forgive", "forgiven", "mercy", "peace", "thank", "thanks",
			"desculpa", "desculpe", "perdão", "perdoar", "misericórdia", "paz", "obrigado", "obrigada",
		},
	},
	{
		Color = Color3.fromRGB(236, 198, 96),
		Words = { "tetsu", "coin", "coins", "gold", "money", "debt", "moeda", "moedas", "ouro", "dinheiro", "dívida" },
	},
	{
		Color = Color3.fromRGB(190, 132, 232),
		Words = {
			"yokai", "yokais", "hyakki", "yagyo", "demon", "demons", "corrupted", "hell", "sect",
			"demônio", "demônios", "corrompido", "corrompidos", "inferno", "seita",
		},
	},
} :: { KeywordGroup }

-- Who speaks, for an NPC the player was never introduced to.
BubbleConfig.UnknownName = "???"

-- The color of people's names: the player's and every village NPC's.
BubbleConfig.NameHighlight = Color3.fromRGB(246, 208, 122)

-- How long the bubble of Message takes to be written to the end.
function BubbleConfig.GetWriteSeconds(Message: string, ToneName: string?): number
	local Tone = BubbleConfig.Tones[ToneName or BubbleConfig.DefaultTone] or BubbleConfig.Tones[BubbleConfig.DefaultTone]
	local Letters = utf8.len(Message) or #Message
	local PerLetter = math.ceil(Tone.Interval / BubbleConfig.FrameSeconds) * BubbleConfig.FrameSeconds
	return BubbleConfig.StartSeconds + Letters * PerLetter
end

return BubbleConfig
