local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Rumors = require(ServerStorage.Services.Services.NpcSocialService.Rumors)
local Deeds = require(ServerStorage.Services.Services.NpcSocialService.Deeds)

-- What village NPCs tell players about what goes on: first what it saw or was told
-- really happened lately (NpcNewsService: a murder, a duel, a favor done...), then the village's
-- usual talk for the season, weather and hour, and when there is nothing new, that it's been quiet.
-- Each NPC tells each player a story only once. It also says what an NPC greets a player with when
-- it knows what they did, or what it makes of them from all it heard.
local NpcRumorService = Knit.CreateService({
	Name = "NpcRumorService",
	Client = {},
})

export type Rumor = Rumors.Rumor
type Values = { [string]: string }

-- What villagers still talk about, and still bring up to the one who did it.
local RumorSeconds = 40 * 60
local DeedGreetSeconds = 12 * 60
local ReputeGreetChance = 0.35

-- A subject wears out: the chance that an NPC brings it up to the player halves with every
-- FadeSeconds since it happened, drops with each NPC that already did, and ends after MaxMentions of
-- them. Whatever the subject, the player is left alone for MentionGap seconds in between.
local FadeSeconds = 4 * 60
local MentionFade = 0.45
local MaxMentions = 3
local MentionGap = 60
-- How likely an NPC is to bring up a fresh deed to the one who did it, by greeting kind.
local GreetChances: { [string]: number } = {
	Murder = 0.9,
	Assault = 0.7,
	DuelWon = 0.7,
	DuelLost = 0.6,
	Arrest = 0.6,
	Rescue = 0.75,
	Kick = 0.45,
	Favor = 0.4,
	Gift = 0.35,
	Apology = 0.35,
}

-- The rumor and greeting kinds of each kind of deed.
local RumorKinds: { [string]: string } = {
	Murder = "Murder",
	Assault = "Assault",
	Kick = "Kick",
	DuelWon = "Duel",
	DuelLost = "Duel",
	Arrest = "Arrest",
	Favor = "Favor",
	Deliver = "Favor",
	Gift = "Gift",
	Bounty = "Bounty",
	Brawl = "Brawl",
	Robbery = "Robbery",
	RobberKilled = "RobberKilled",
	RobberCaught = "RobberCaught",
	Rescue = "Rescue",
}
local GreetKinds: { [string]: string } = {
	Murder = "Murder",
	Assault = "Assault",
	Kick = "Kick",
	DuelWon = "DuelWon",
	DuelLost = "DuelLost",
	Arrest = "Arrest",
	Favor = "Favor",
	Deliver = "Favor",
	Gift = "Gift",
	Rescue = "Rescue",
	Apology = "Apology",
}

local Picker = Random.new()

-- How many NPCs brought each subject up to each player, and when any last did.
type Mentions = { Counts: { [string]: number }, Last: number }
local Mentioned: { [Player]: Mentions } = {}

local NpcChatterService
local NpcMemoryService
local NpcNewsService
local NpcSpeechService
local NpcTemperService

local function GetMentions(Player: Player): Mentions
	local Mentions = Mentioned[Player]
	if not Mentions then
		Mentions = { Counts = {}, Last = -math.huge }
		Mentioned[Player] = Mentions
	end
	return Mentions
end

local function AddMention(Player: Player, Subject: string)
	local Mentions = GetMentions(Player)
	Mentions.Counts[Subject] = (Mentions.Counts[Subject] or 0) + 1
	Mentions.Last = os.clock()
end

local function IsWornOut(Player: Player, Subject: string): boolean
	return (GetMentions(Player).Counts[Subject] or 0) >= MaxMentions
end

local function Allows(List: { string }?, Value: string?): boolean
	return List == nil or (Value ~= nil and table.find(List, Value) ~= nil)
end

local function FitsRumor(Npc: Model, Rumor: Rumor): boolean
	local When = Rumor.When
	if not When then
		return true
	end
	if not Allows(When.Role, NpcChatterService:GetRole(Npc)) or not Allows(When.Nature, NpcTemperService:GetNature(Npc)) then
		return false
	end
	return NpcSpeechService:Fits(When :: any, NpcSpeechService:GetContext())
end

local function PickRumor(Npc: Model, Pool: { Rumor }?): Rumor?
	if not Pool then
		return nil
	end

	local Fitting: { Rumor } = {}
	for _, Rumor in Pool do
		if FitsRumor(Npc, Rumor) then
			table.insert(Fitting, Rumor)
		end
	end
	return if #Fitting > 0 then Fitting[Picker:NextInteger(1, #Fitting)] else nil
end

-- Something that really happened, that the NPC knows of and hasn't told the player yet.
-- The third value is the deed's kind when the rumor is about the listener, so they can answer it.
local function PickLive(Npc: Model, Player: Player): (Rumor?, Values?, string?)
	for _, News in NpcNewsService:GetNews(Npc, RumorSeconds) do
		local Deed = News.Deed
		-- What was done to itself is no rumor.
		local Kind = if Deed.Npc ~= Npc and not NpcNewsService:IsMentioned(Npc, Deed) then RumorKinds[Deed.Kind] else nil
		local Key = "Deed" .. Deed.Id
		if Kind and not IsWornOut(Player, Key) and NpcMemoryService:WasTold(Npc, Player, Key) == 0 then
			local AboutListener = Deed.UserId == Player.UserId
			local Rumor = PickRumor(Npc, if AboutListener then Rumors.AboutListener[Kind] else Rumors.Live[Kind])
			if Rumor then
				NpcMemoryService:MarkTold(Npc, Player, Key)
				AddMention(Player, Key)
				return Rumor, Deed.Values, if AboutListener then GreetKinds[Deed.Kind] else nil
			end
		end
	end
	return nil, nil, nil
end

-- The village's usual talk, one the NPC hasn't told the player yet.
local function PickStatic(Npc: Model, Player: Player): Rumor?
	local Fresh: { number } = {}
	for Index, Rumor in Rumors.Static do
		if FitsRumor(Npc, Rumor) and NpcMemoryService:WasTold(Npc, Player, "Rumor" .. Index) == 0 then
			table.insert(Fresh, Index)
		end
	end
	if #Fresh == 0 then
		return nil
	end

	local Index = Fresh[Picker:NextInteger(1, #Fresh)]
	NpcMemoryService:MarkTold(Npc, Player, "Rumor" .. Index)
	return Rumors.Static[Index]
end

-- A rumor for the NPC to tell the player, with what its text mentions, and the kind of deed when
-- it is about the player themselves. Nil only when the NPC has nothing at all.
function NpcRumorService:Pick(Npc: Model, Player: Player): (Rumor?, Values, string?)
	local Live, Values, Kind = PickLive(Npc, Player)
	if Live then
		return Live, Values or {}, Kind
	end

	local Static = PickStatic(Npc, Player)
	if Static then
		return Static, {}
	end
	return PickRumor(Npc, Rumors.Fallback), {}
end

local function PickLine(Npc: Model, Pool: { Deeds.Line }?, Witnessed: boolean?): Deeds.Line?
	if not Pool then
		return nil
	end

	local Role = NpcChatterService:GetRole(Npc)
	local Nature = NpcTemperService:GetNature(Npc)
	local Fitting: { Deeds.Line } = {}
	for _, Line in Pool do
		local Seen = Line.Witnessed == nil or Line.Witnessed == Witnessed
		if Seen and Allows(Line.Role, Role) and Allows(Line.Nature, Nature) then
			table.insert(Fitting, Line)
		end
	end
	return if #Fitting > 0 then Fitting[Picker:NextInteger(1, #Fitting)] else nil
end

-- Whether an NPC brings Subject up to the player now, with Chance when it is fresh and nobody has yet;
-- Age is how many seconds ago it happened. Counts as brought up when it does.
function NpcRumorService:TryBringUp(Player: Player, Subject: string, Chance: number, Age: number?): boolean
	local Mentions = GetMentions(Player)
	if IsWornOut(Player, Subject) or os.clock() - Mentions.Last < MentionGap then
		return false
	end

	local Faded = Chance * MentionFade ^ (Mentions.Counts[Subject] or 0) * 0.5 ^ ((Age or 0) / FadeSeconds)
	if Picker:NextNumber() > Faded then
		return false
	end
	AddMention(Player, Subject)
	return true
end

-- The latest deed of the player that the NPC knows of and never had the chance to bring up. It gets
-- only that one chance: if it lets it pass, it won't come back to it, nor to older ones.
local function TakeDeed(Npc: Model, Player: Player): (any, string?)
	local Latest = nil
	local LatestKind: string? = nil
	for _, News in NpcNewsService:GetNews(Npc, DeedGreetSeconds) do
		local Deed = News.Deed
		local Kind = if Deed.Npc ~= Npc then GreetKinds[Deed.Kind] else nil
		local Flag = "Greeted" .. Deed.Id
		if Deed.UserId == Player.UserId and Kind and not NpcMemoryService:HasFlag(Npc, Player, Flag) then
			NpcMemoryService:SetFlag(Npc, Player, Flag, DeedGreetSeconds)
			if not Latest then
				Latest, LatestKind = News, Kind
			end
		end
	end
	return Latest, LatestKind
end

-- What the NPC opens with when the player walks up to it, knowing what they did lately, or
-- from what it makes of them. Nil when it has nothing to bring up. The third value
-- says what it brought up ("DuelWon", "ReputeInfamous"...), so the player can answer it.
function NpcRumorService:GetGreeting(Npc: Model, Player: Player): (string?, Values?, string?, { string }?)
	local News, Kind = TakeDeed(Npc, Player)
	if News and Kind then
		local Deed = News.Deed
		local Line = PickLine(Npc, Deeds.Deeds[Kind], News.Witnessed)
		local Age = os.time() - Deed.Time
		if Line and NpcRumorService:TryBringUp(Player, "Deed" .. Deed.Id, GreetChances[Kind] or 0.4, Age) then
			return Line.Text, Deed.Values, Kind, Line.Answers
		end
	end

	local Standing = NpcNewsService:GetStanding(Npc, Player)
	if Standing == "Unknown" or NpcMemoryService:HasFlag(Npc, Player, "ReputeGreeted") then
		return nil, nil, nil, nil
	end
	NpcMemoryService:SetFlag(Npc, Player, "ReputeGreeted", 20 * 60)
	if not NpcRumorService:TryBringUp(Player, "Repute" .. Standing, ReputeGreetChance) then
		return nil, nil, nil, nil
	end

	local Line = PickLine(Npc, Deeds.Repute[Standing], nil)
	if not Line then
		return nil, nil, nil, nil
	end
	return Line.Text, nil, "Repute" .. Standing, Line.Answers
end

function NpcRumorService.KnitInit()
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcNewsService = Knit.GetService("NpcNewsService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
end

function NpcRumorService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		Mentioned[Player] = nil
	end)
end

return NpcRumorService
