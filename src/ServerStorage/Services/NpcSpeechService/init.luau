local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BubbleConfig = require(ReplicatedStorage.Shared.BubbleConfig)
local Localization = require(ReplicatedStorage.Shared.Localization)
local Gestures = require(ServerStorage.Services.Services.NpcSpeechService.Gestures)
local Lines = require(ServerStorage.Services.Services.NpcSpeechService.Lines)
local Villages = require(ServerStorage.Services.Services.WanderingNpcService.Villages)

-- The single place NPC speech bubbles come from. Every NPC keeps a short gap between any two
-- things it says and a cooldown per category. A line is drawn among those that fit the weather,
-- season and time of day, leaving out the ones the category used most recently. People in a
-- conversation take turns: see WaitTurn and the To of Say.
local NpcSpeechService = Knit.CreateService({
	Name = "NpcSpeechService",
	Client = {
		Speak = Knit.CreateSignal(),
		-- Someone does an emote while they speak (EmoteController).
		Gesture = Knit.CreateSignal(),
	},
})

export type Values = { [string]: string }
export type Letter = { Recipient: string, Message: string, Signature: string }
export type Condition = Lines.Condition
export type Context = {
	Weather: string,
	Season: string,
	Time: string,
}

local MinimumGap = 2.5
local DefaultRadius = 80

local LastSpoken: { [Model]: number } = {}
-- When the line each speaker is on will be written to the end.
local WrittenAt: { [Model]: number } = {}
local CategoryTimes: { [Model]: { [string]: number } } = {}
local CrowdTimes: { [string]: number } = {}
local RecentPicks: { [string]: { number } } = {}
local Picker = Random.new()

local DayNightCycleService
local LayerService
local LocalizationService
local NpcMemoryService
local WeatherService

local function Forget(Npc: Model)
	LastSpoken[Npc] = nil
	WrittenAt[Npc] = nil
	CategoryTimes[Npc] = nil
end

local function Track(Npc: Model)
	if LastSpoken[Npc] ~= nil then
		return
	end

	LastSpoken[Npc] = -math.huge
	CategoryTimes[Npc] = {}
	Npc.Destroying:Connect(function()
		Forget(Npc)
	end)
end

-- The hour of the game's clock. Lighting only moves on the clients.
local function GetHour(): number
	local Minutes = DayNightCycleService:GetMinutesAfterMidnight()
	return if Minutes then Minutes / 60 else Lighting.ClockTime
end

local function GetTimeOfDay(): string
	local Hour = GetHour()
	if Hour >= 5 and Hour < 11 then
		return "Morning"
	elseif Hour >= 11 and Hour < 17 then
		return "Day"
	elseif Hour >= 17 and Hour < 20 then
		return "Evening"
	end
	return "Night"
end

-- What {GoodDay} stands for: the greeting of the hour.
local function GetGreeting(): string
	local Hour = GetHour()
	if Hour >= 5 and Hour < 12 then
		return "Good morning"
	end
	return if Hour >= 12 and Hour < 18 then "Good day" else "Good evening"
end

local function Allows(Options: { string }?, Value: string): boolean
	return Options == nil or table.find(Options, Value) ~= nil
end

local function GetEntry(Entry: Lines.Entry): (string, Condition?)
	if typeof(Entry) == "string" then
		return Entry, nil
	end
	return Entry.Text, Entry.When
end

-- A line of the category that fits the moment, avoiding the last half of the lines it fits.
local function Draw(Name: string, Category: Lines.Category, Context: Context): string?
	local Fitting: { number } = {}
	for Index, Entry in Category.Lines do
		local _, When = GetEntry(Entry)
		if NpcSpeechService:Fits(When, Context) then
			table.insert(Fitting, Index)
		end
	end
	if #Fitting == 0 then
		return nil
	end

	local Recent = RecentPicks[Name] or {}
	RecentPicks[Name] = Recent

	local Fresh: { number } = {}
	for _, Index in Fitting do
		if not table.find(Recent, Index) then
			table.insert(Fresh, Index)
		end
	end

	local Pool = if #Fresh > 0 then Fresh else Fitting
	local Index = Pool[Picker:NextInteger(1, #Pool)]
	table.insert(Recent, Index)
	while #Recent > math.max(1, math.floor(#Fitting / 2)) do
		table.remove(Recent, 1)
	end

	return (GetEntry(Category.Lines[Index]))
end

local function GetVillageName(Npc: Model): string
	local Village = Villages[Npc:GetAttribute("NodeLocation") :: string]
	return if Village then Village.DisplayName else "the village"
end

-- The weather, season and time of day NPC lines are chosen for.
function NpcSpeechService:GetContext(): Context
	return {
		Weather = WeatherService:GetWeather(),
		Season = workspace:GetAttribute("Season") or "Spring",
		Time = GetTimeOfDay(),
	}
end

-- True when a line or conversation that asks for When fits Context; no When fits everything.
function NpcSpeechService:Fits(When: Condition?, Context: Context): boolean
	if not When then
		return true
	end

	return Allows(When.Weather, Context.Weather) and Allows(When.Season, Context.Season)
		and Allows(When.Time, Context.Time)
end

-- The words that stand for a person of each gender, asked for as {Person.He}, {Person.His} and so on.
local Pronouns: { [string]: { [string]: string } } = {
	Male = { He = "he", Him = "him", His = "his", HeCap = "He", HisCap = "His", Man = "man" },
	Female = { He = "she", Him = "her", His = "her", HeCap = "She", HisCap = "Her", Man = "woman" },
}

-- {Person.He} and the like: the gender comes from {Person.Gender}, and anyone of unknown gender is a man.
local function GetPronoun(Key: string, Values: Values?): string?
	local Person, Word = Key:match("^(.+)%.(%a+)$")
	if not Person or not Pronouns.Male[Word] then
		return nil
	end

	local Gender = Values and Values[Person .. ".Gender"]
	return (Pronouns[Gender or "Male"] or Pronouns.Male)[Word]
end

function NpcSpeechService:GetPronouns(Gender: string?): { [string]: string }
	return Pronouns[Gender or "Male"] or Pronouns.Male
end

local function GetValue(Npc: Model, Key: string, Values: Values?): string?
	if Values and Values[Key] then
		return Values[Key]
	end
	if Key == "Village" then
		return GetVillageName(Npc)
	elseif Key == "GoodDay" then
		return GetGreeting()
	end
	return GetPronoun(Key, Values)
end

-- Adds who is speaking, for the words that change with their gender in other languages ({Me?...}).
local function WithSpeaker(Speaker: Model, Values: Values?): Values
	local Copy = if Values then table.clone(Values) else {}
	local Gender = Speaker:GetAttribute("Gender")
	Copy["Me.Gender"] = if typeof(Gender) == "string" then Gender else "Male"
	return Copy
end

-- Text in Language (English by default) with every {Key} replaced by its value; {Village} defaults to
-- the NPC's own village, {GoodDay} is the greeting of the hour, and {Sir} takes a capital at the start of a sentence.
function NpcSpeechService:Fill(Npc: Model, Text: string, Values: Values?, Language: string?): string
	local Spoken = Language or Localization.Source
	local Template = LocalizationService:Template(Spoken, Text, Values)
	local Marked = Template:gsub("^{Sir}", "{SirCap}"):gsub("([%.!%?]%s+){Sir}", "%1{SirCap}")

	local function Say(Key: string): string?
		if Key == "SirCap" then
			local Sir = GetValue(Npc, "Sir", Values)
			return if Sir then Localization.Capitalize(LocalizationService:Word(Spoken, Sir)) else nil
		end

		local Value = GetValue(Npc, Key, Values)
		local Person = Key:match("^(.+)%.%a+$")
		local Gender = if Values and Person then Values[Person .. ".Gender"] else nil
		return if Value then LocalizationService:Word(Spoken, Value, Gender) else nil
	end

	local Joined = Marked:gsub("(%a+) {([%w%.]+)}", function(Preposition: string, Key: string): string?
		local Value = Say(Key)
		return if Value then LocalizationService:Join(Spoken, Preposition, Value) else nil
	end)
	return (Joined:gsub("{([%w%.]+)}", Say))
end

-- A letter of the NPC's, its three parts templates about Values, as Player reads it: in their language.
function NpcSpeechService:WriteLetter(Npc: Model, Player: Player, Letter: Letter, Values: Values): Letter
	local Language = LocalizationService:GetLanguage(Player)
	return {
		Recipient = self:Fill(Npc, Letter.Recipient, Values, Language),
		Message = self:Fill(Npc, Letter.Message, Values, Language),
		Signature = self:Fill(Npc, Letter.Signature, Values, Language),
	}
end

-- The tone a category's bubble takes when it names none: guessed from what the category is about.
local ToneGuesses: { { Tone: string, Patterns: { string } } } = {
	{ Tone = "Scared", Patterns = { "Cower", "Freeze", "Terrified", "Shaken", "Scared", "Overhears", "Flee", "Plead" } },
	{ Tone = "Shout", Patterns = { "Hurt", "Alarm", "Witness", "Kicked$", "Help", "Murder" } },
	{
		Tone = "Angry",
		Patterns = {
			"Angry", "Mock", "KickBack", "Challenge", "DrawsOnYou", "LowerWeapon", "FinalWarning", "Insult",
			"Threat", "Accuse", "Defiance", "Stop$", "Caught", "Punish",
		},
	},
	{ Tone = "Whisper", Patterns = { "Gossip", "SpreadsWord", "Whisper", "Rumor" } },
	{ Tone = "Awe", Patterns = { "Impressed", "Awe", "Bow" } },
}
local ToneCache: { [string]: string } = {}

local function GetTone(Name: string, Category: Lines.Category): string
	if Category.Tone then
		return Category.Tone
	end
	if ToneCache[Name] then
		return ToneCache[Name]
	end

	local Tone = if Category.Urgent then "Shout" else "Calm"
	for _, Guess in ToneGuesses do
		for _, Pattern in Guess.Patterns do
			if string.find(Name, Pattern) then
				Tone = Guess.Tone
				break
			end
		end
		if Tone == Guess.Tone then
			break
		end
	end
	ToneCache[Name] = Tone
	return Tone
end

-- Has Character (an NPC, or a player in a conversation) do an emote, for every player near enough who can
-- see it. It is up to their clients to play it, and one who is busy with something else doesn't do it.
function NpcSpeechService:Gesture(Character: Model, Name: string, Radius: number?)
	local Root = Character.PrimaryPart
	if not Root then
		return
	end

	for _, Player in LayerService:GetObservers(Character) do
		local Watching = Player.Character
		if Watching and (Watching:GetPivot().Position - Root.Position).Magnitude <= (Radius or DefaultRadius) then
			self.Client.Gesture:Fire(Player, Character, Name)
		end
	end
end

-- Shows Text above the NPC to every player near enough who can see it, each in their own language and
-- with its {Keys} replaced by Values. False when the NPC spoke
-- less than MinimumGap ago, unless Urgent (a cry of pain or alarm cuts whatever it was saying).
-- Tone is how the bubble shows it (BubbleConfig.Tones); the bubble guesses one when it is left out.
-- To is who else is in the conversation: their bubbles give way to this one, and MinimumGap does not
-- apply, since whoever drives the conversation waits for its turn (WaitTurn).
-- A stage direction in Text ("*bows*") is also acted out (Gestures).
function NpcSpeechService:Say(Npc: Model, Text: string, Radius: number?, Urgent: boolean?, Tone: string?, Values: Values?, To: { Model }?): boolean
	local Root = Npc.PrimaryPart
	if not Root or not Npc:IsDescendantOf(workspace) or Npc:GetAttribute("Died") then
		return false
	end

	Track(Npc)
	local Now = os.clock()
	if not Urgent and not To and Now - LastSpoken[Npc] < MinimumGap then
		return false
	end
	LastSpoken[Npc] = Now

	local Range = Radius or DefaultRadius
	local Spoken = WithSpeaker(Npc, Values)
	local Written: { [string]: string } = {}
	local WriteSeconds = BubbleConfig.GetWriteSeconds(Text, Tone)
	for _, Player in LayerService:GetObservers(Npc) do
		local Character = Player.Character
		if Character and (Character:GetPivot().Position - Root.Position).Magnitude <= Range then
			local Language = LocalizationService:GetLanguage(Player)
			Written[Language] = Written[Language] or self:Fill(Npc, Text, Spoken, Language)
			WriteSeconds = math.max(WriteSeconds, BubbleConfig.GetWriteSeconds(Written[Language], Tone))
			-- A villager whose name the player never learned speaks as "???".
			local Unknown = Npc:GetAttribute("NpcName") ~= nil and not NpcMemoryService:KnowsName(Npc, Player)
			self.Client.Speak:Fire(Player, Npc, Written[Language], Tone, Unknown, To)
		end
	end

	for _, Other in To or {} do
		WrittenAt[Other] = nil
	end
	WrittenAt[Npc] = Now + WriteSeconds

	local Gesture = Gestures.FromText(Text)
	if Gesture then
		self:Gesture(Npc, Gesture, Range)
	end
	return true
end

-- Seconds until what everyone in Group is saying is written to the end.
function NpcSpeechService:GetWriteWait(Group: { Model }): number
	local Last = 0
	for _, Speaker in Group do
		Last = math.max(Last, WrittenAt[Speaker] or 0)
	end
	return math.max(0, Last - os.clock())
end

-- Seconds until someone in Group may take their turn: the last line is written, plus a short pause.
function NpcSpeechService:GetTurnWait(Group: { Model }): number
	local Last = 0
	for _, Speaker in Group do
		Last = math.max(Last, WrittenAt[Speaker] or 0)
	end
	return math.max(0, Last + BubbleConfig.TurnGap - os.clock())
end

-- Yields until it is someone else's turn to speak in Group.
function NpcSpeechService:WaitTurn(Group: { Model })
	local Wait = self:GetTurnWait(Group)
	while Wait > 0 do
		task.wait(Wait)
		-- Someone may have spoken meanwhile.
		Wait = self:GetTurnWait(Group)
	end
end

-- A line of the category, not filled in nor said, for callers that say it themselves. Ignores the
-- category's cooldowns.
function NpcSpeechService:DrawLine(Name: string): string?
	local Category = Lines[Name]
	return if Category then Draw(Name, Category, self:GetContext()) else nil
end

-- Says a line of the category unless the NPC, or anyone on the server, said one too recently. To is
-- who else is in the conversation (see Say).
function NpcSpeechService:SayLine(Npc: Model, Name: string, Values: Values?, To: { Model }?): boolean
	local Category = Lines[Name]
	if not Category then
		warn(string.format("[NpcSpeechService] Unknown line category %s", Name))
		return false
	end

	Track(Npc)
	local Now = os.clock()
	local Times = CategoryTimes[Npc]
	if Now - (Times[Name] or -math.huge) < Category.Cooldown
		or Now - (CrowdTimes[Name] or -math.huge) < Category.CrowdGap then
		return false
	end

	local Text = Draw(Name, Category, self:GetContext())
	if not Text or not self:Say(Npc, Text, Category.Radius, Category.Urgent, GetTone(Name, Category), Values, To) then
		return false
	end

	Times[Name] = Now
	CrowdTimes[Name] = Now
	return true
end

function NpcSpeechService.KnitInit()
	DayNightCycleService = Knit.GetService("DayNightCycleService")
	LayerService = Knit.GetService("LayerService")
	LocalizationService = Knit.GetService("LocalizationService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	WeatherService = Knit.GetService("WeatherService")
end

return NpcSpeechService
