local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local Localization = require(ReplicatedStorage.Shared.Localization)
local Compass = require(ReplicatedStorage.Shared.Utils.Compass)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)
local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)
local NpcRumorService = require(ServerStorage.Services.Services.NpcRumorService)
local ReceivedLetters = require(ServerStorage.Services.Services.NpcSocialService.ReceivedLetters)

-- More of the dialogue, written apart by theme (NpcSocialService/Scenes), merged into Dialogue below.
local ScenePacks: { Dialogue.Pack } = {
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.VillageLife),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Watch),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Dilemmas),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.LifeStories),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Trades),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.SmallTalk),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Strangers),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Lore),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Camp),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Ride),
	require(ServerStorage.Services.Services.NpcSocialService.Scenes.Fishing),
}

-- Talking to village NPCs. An unarmed player focuses on an NPC (holding the block input), which stops
-- it and turns it to the player, and gets the options of the dialogue in Dialogue; each choice is said
-- out loud by both. Letting go only pauses the talk: focusing on the same NPC again soon after picks
-- it up where it was. What the NPC answers depends on who it is, the moment, how it feels right now
-- (NpcTemperService) and what it remembers of the player (NpcMemoryService); what the player can say
-- next follows from what the NPC just said. A guard or an NPC the watch has the player face
-- (NpcJusticeService) has its own conversation, and so does anyone lying beaten on the ground.
-- Every conversation ends: some choices end it, and an NPC wraps up a talk that goes on too long.
--
-- A calm talk has four ways to go, one per button: Talk, Gesture (bow, kneel, give coin, share sake,
-- a hand on the hilt), Press (demand, insult, threaten) and Leave. Menus with more choices than buttons
-- are paged with "More...". Opening a menu, paging and going back cost no turn of the talk. The NPC
-- has fixed facts about its life (NpcFactService) that it tells once and only recalls afterwards,
-- passes on what goes on in the village (NpcRumorService), opens with what it knows the player did
-- there, asks the player about themselves now and then, and avoids repeating what it said lately.
-- It addresses the player as {Sir}: "sir", "my lord", "honored sir", "swordsman" or their name, from
-- who it is and what it thinks of them.
--
-- A ronin met on the road has a talk of its own (RoninTalkService): it goes through here like any other, but
-- is RoninService's to run.
local NpcSocialService = Knit.CreateService({
	Name = "NpcSocialService",
	Client = {
		Ended = Knit.CreateSignal(),
		-- Someone waits for the player to talk to them (a guard asking for their side, say).
		Summoned = Knit.CreateSignal(),
	},
})

export type OptionInfo = { Id: string, Label: string }
export type FocusInfo = { Name: string, Title: string, Options: { OptionInfo }, Busy: boolean }
-- Letter is one the NPC just handed over: the player reads it before going on.
export type LetterInfo = { Recipient: string, Message: string, Signature: string }
export type ChoiceResult = { Name: string, Title: string, Options: { OptionInfo }, Letter: LetterInfo? }

type Values = { [string]: string }

-- An errand the NPC proposed and the player has not answered yet: carrying a message (Target and
-- Message), or one of NpcFavorService's favors (Favor).
type Offer = { Target: Model?, Message: number?, Favor: any? }

-- What the talk is about at the moment: a rumor just told or a fact of the NPC's life, so a follow-up
-- (tell me more, where, who, I'll help) is about the same thing.
type Topic = {
	Rumor: NpcRumorService.Rumor?,
	Hook: string?,
	Values: Values,
	Asked: { [string]: boolean },
}

type Session = {
	Npc: Model,
	Node: string,
	Engaged: boolean,
	Busy: boolean,
	-- When the player let go; the talk ends unless they focus on the NPC again in time.
	Paused: number?,
	Offer: Offer?,
	-- Exchanges so far; small talk past MaxTurns gets wrapped up.
	Turns: number,
	-- The node was set by NpcJusticeService, or the NPC lies on the ground.
	Forced: boolean,
	Downed: boolean,
	-- Someone else in the group: the NPC it was chatting with when the player walked up, who stayed.
	-- The player can turn to them.
	Companion: Model?,
	-- The page of the node's options shown, when they don't fit on the buttons.
	Page: number,
	Topic: Topic?,
	-- Rumors told and questions asked this talk.
	Rumors: number,
	Asked: boolean,
	-- What the NPC brought up about the player that they can still answer ("DuelWon", "Lie"...).
	Reaction: string?,
	-- The answers to the very line it brought it up with; without them, those for the subject.
	Answers: { string }?,
	-- Another villager it may mention as {Neighbor}, the same one for the whole talk.
	Neighbor: Model?,
	-- The letter it gave the player to read, and what it says once they put it down.
	Letter: LetterInfo?,
	LetterAsks: { string }?,
}

-- What an action changes in the exchange; anything left out is done as Dialogue says. Replies are
-- said one after another; Branch picks the option's Branches entry to reply with; Values adds to what
-- the lines may mention.
type ActionResult = {
	PlayerLine: string?,
	Reply: string?,
	Replies: { string }?,
	-- Said after whatever it replies.
	After: { string }?,
	Branch: string?,
	Values: Values?,
	Next: string?,
	End: boolean?,
	-- Coin changes hands: "ToNpc" as the player speaks, "ToPlayer" once the NPC answered.
	Coin: string?,
}
type ActionContext = { Player: Player, Session: Session, Npc: Model, Values: Values, Option: Dialogue.Option }
type Picked = { Text: string, Next: string?, Opens: string?, Then: string?, More: { string }?, Sets: { string }? }

local FocusRange = 18
local LineRadius = 50
-- How long an NPC that ends the talk to act (a reply with Then) lingers on its line first.
local ThenDelay = 0.8
local EndDelay = 2
-- How a reply's bubble looks when the NPC is about to act on it (BubbleConfig.Tones).
local ReplyTones: { [string]: string } = { Threatened = "Scared", Dare = "Angry", Attacks = "Angry" }
local MaxOptions = 4
local MoreId = "More"
local MoreLabel = "More..."
local MaxTurns = 14
-- A ronin with less of its health than this turns a duel down.
local DuelHealth = 0.5
-- How the lines write the NPC's name.
local NamePlaceholder = "{N}"
-- How many exchanges learning a name counts for in how well the NPC remembers the player.
local NameExchanges = 2
-- How long to let a bubble be read before the next one of the same reply.
local BubbleSeconds = NumberRange.new(2.2, 5.5)
local BubblePerLetter = 0.045
-- What an NPC says before repeating itself, when it has nothing new to say.
-- Where the talk with a ronin camped by the village starts (Scenes/Camp).
local CampNode = "CampStart"
local RepeatLeads = { "As I said before... ", "Like I told you... ", "We spoke of this already. ", "Again? Well... " }
-- How many rumors an NPC tells a player in one talk, by how well it knows them.
local RumorsPerTalk = { Stranger = 1, Acquaintance = 2, Friend = 3, Confidant = 3 }
-- Chance an NPC asks the player about themselves after an exchange, once per talk.
local QuestionChance = 0.35
local GuardQuestionChance = 0.6
-- Gifts: what they cost and how often they earn trust.
local CoinGift = 10
local SakeCost = 5
local CoinTrust = 6
local SakeTrust = 4
local CoinCooldown = 10 * 60
local SakeCooldown = 15 * 60
local DogezaTrust = 15
local LieTrust = -10
local LieGreetChance = 0.8
local DemandTrust = -8
-- How long an NPC keeps standing there, facing the player, once the talk is over.
local LingerSeconds = 5
-- Stress an NPC gets from being interrupted, when it minds.
local InterruptStress = 12
-- How long a paused talk waits for the player to focus on the NPC again.
local ResumeSeconds = 8
-- Trust a finished errand earns with the one who asked, and with the one who got the message.
local FavorTrust = 20
local DeliverTrust = 5
local FavorAskCooldown = 120
-- What an NPC says when it has nothing to ask of the player right now.
local NoFavorLines = {
	"Nothing just now, {Sir}. But I'll remember you offered.",
	"Not today. Come by again another time, {Sir}.",
	"I can't think of anything yet. Ask me again later.",
}
-- What it says instead while the player still owes a favor to someone: they carry one at a time.
local BusyFavorLines = {
	"You already owe someone a favor, {Sir}. Finish that one first.",
	"One promise at a time, {Sir}. Come back when your hands are free.",
}
local TooLateLine = "Never mind. It's too late now."
-- Where the one a message is for was last seen.
local WhereLine = "Last I saw, {T} was {Direction} of here. The {T.Job}, remember?"
-- The objective of a message errand.
local ErrandObjective = "NpcErrand"
-- How far from a guard the one its message is for has to be, in studs: nobody sends a stranger to the
-- next post over.
local GuardErrandDistance = 250
-- The node where the NPC that asked a favor asks how it is going, and the flag that keeps it from
-- asking again right after the player took the favor or answered.
local FavorCheckNode = "FavorCheckIn"
local FavorCheckedFlag = "FavorChecked"
local FavorCheckSeconds = 30
-- Conditions that make a line or option specific; such lines win over generic ones.
local SpecificKeys = { "Job", "Wanted", "Heard", "Hurt", "Beaten", "Case", "Nature", "Flag" }

-- Something the NPC says about the player (a deed, their repute, a lie) opens this node, whose
-- options answer it: each shows while the NPC's flag "React<Kind>" lasts.
local ReactNode = "React"
local ReactSeconds = 600
-- How likely an NPC sees through the player denying what they did; the rest believe it, or pretend.
local DenyDoubt: { [string]: number } = {
	Gossip = 0.8,
	Stoic = 0.7,
	Brave = 0.6,
	Proud = 0.6,
	Meek = 0.3,
	Timid = 0.25,
	Coward = 0.2,
}
local DenyDoubtDefault = 0.5
local DoubtedTrust = -4

-- The nodes the Scenes added: a scene isn't cut short by MaxTurns.
local SceneNodes: { [string]: boolean } = {}
-- What the NPC says when a talk starts on one of them.
local NodeGreetings: { [string]: { Dialogue.Entry } } = {}
-- How likely an NPC with nothing else to bring up starts one of the Openers, and how long it waits
-- before starting another with the same player.
local OpenerChance = 0.5
local OpenerSeconds = 240

local Sessions: { [Player]: Session } = {}
-- The title of the target each player's message errand shows.
local ErrandTargets: { [Player]: string } = {}

-- The villager each NPC talks about as {Neighbor}: the same one every time, while it lives.
local Neighbors: { [Model]: Model } = setmetatable({}, { __mode = "k" }) :: any

local function AddPack(Pack: Dialogue.Pack)
	for Name, Ids in Pack.Nodes or {} do
		assert(Dialogue.Nodes[Name] == nil, "Scene node already exists: " .. Name)
		Dialogue.Nodes[Name] = Ids
		SceneNodes[Name] = true
	end
	for Id, Option in Pack.Options or {} do
		assert(Dialogue.Options[Id] == nil, "Scene option already exists: " .. Id)
		Dialogue.Options[Id] = Option
	end
	for Name, Lines in Pack.Greetings or {} do
		NodeGreetings[Name] = Lines
	end
	for _, Opener in Pack.Openers or {} do
		table.insert(Dialogue.Openers, Opener)
	end
end

-- Inject comes last, once every pack's options exist: each id goes before the node's way out.
local function InjectPack(Pack: Dialogue.Pack)
	for Name, Ids in Pack.Inject or {} do
		local Node = Dialogue.Nodes[Name]
		assert(Node ~= nil, "Inject into a node that doesn't exist: " .. Name)
		for _, Id in Ids do
			assert(Dialogue.Options[Id] ~= nil, "Inject of an option that doesn't exist: " .. Id)
			table.insert(Node, math.max(1, #Node), Id)
		end
	end
end

for _, Pack in ScenePacks do
	AddPack(Pack)
end
for _, Pack in ScenePacks do
	InjectPack(Pack)
end
local Picker = Random.new()

-- Fires with the NPC and the player whenever a talk between them is over, however it ended.
local TalkEndedEvent = Instance.new("BindableEvent")

NpcSocialService.TalkEnded = TalkEndedEvent.Event

-- And whenever one starts.
local TalkStartedEvent = Instance.new("BindableEvent")

NpcSocialService.TalkStarted = TalkStartedEvent.Event

local LayerService
local LocalizationService
local NpcChatterService
local NpcFactService
local NpcFavorService
local NpcFishingTripService
local NpcRideHomeService
local NpcRideService
local ObjectiveService
local QuestService
local NpcRewardLimitService
local NpcJusticeService
local NpcMemoryService
local NpcNewsService
local NpcRoninService
local RoninCampService
local RoninService
local NpcSpeechService
local NpcTemperService
local ReputationService
local TetsuService
local InventoryService
local ItemService
local VillageStandingService

-- To the one fishing with the player, a fishing rod in hand is no trouble.
local function IsUnarmed(Player: Player, Character: Model, Target: Model): boolean
	local Tool = Character:FindFirstChildWhichIsA("Tool")
	local IsRod = Tool ~= nil and Tool.Name == FishingConfig.ToolName and Target:GetAttribute("CompanionUserId") == Player.UserId
	return not Character:GetAttribute("WeaponEquipped") and not Character:GetAttribute("BowEquipped") and (Tool == nil or IsRod)
end

-- "Villager", "Guard" or "Ronin" for village NPCs, "Player" for another player, "Fighter" for anyone else
-- that fights; nil for what can't be talked to.
local function GetRole(Target: Model): string?
	local Role = NpcChatterService:GetRole(Target)
	if Role then
		return Role
	elseif Players:GetPlayerFromCharacter(Target) then
		return "Player"
	end
	return if Target:GetAttribute("IsAI") then "Fighter" else nil
end

-- Anyone on the ground can be talked to even sword in hand, straight out of the fight that put them
-- there, once nobody else is still on the player; anyone else only by someone unarmed.
-- So can a guard asking about the bow in their hands be answered with it still there.
local function CanTalk(Player: Player, Target: Model): boolean
	local Character = Player.Character
	local Downed = Target:GetAttribute("Downed") == true
	local Asked = NpcJusticeService:GetKind(Player) == "Archer" and NpcJusticeService:GetNode(Target, Player) ~= nil
	if not Character or Character == Target or Character:GetAttribute("Died")
		or not (Downed or IsUnarmed(Player, Character, Target) or (Asked and not Character:GetAttribute("WeaponEquipped")))
		or not Target:IsDescendantOf(workspace) or Target:GetAttribute("Died") or not LayerService:CanSee(Target, Character)
		or (Target:GetPivot().Position - Character:GetPivot().Position).Magnitude > FocusRange then
		return false
	end

	if Downed then
		return GetRole(Target) ~= nil and not Character:GetAttribute("UnderAttack")
	end
	if not NpcChatterService:IsMember(Target) or Target:GetAttribute("InCombat") then
		return false
	end

	return not NpcTemperService:IsActing(Target) or NpcJusticeService:GetNode(Target, Player) ~= nil
end

-- "None"; a message errand's "Active", "Delivered" or "Failed"; or for one of NpcFavorService's
-- favors "Task" (under way), "Ready" (done, to be reported) or "TaskFailed".
local FavorStates: { [string]: string } = { Active = "Task", Ready = "Ready", Failed = "TaskFailed" }

local function GetFavorState(Npc: Model, Player: Player): string
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Favor = Memory and Memory.Favor
	if Favor then
		return Favor.State
	end
	return FavorStates[NpcFavorService:GetState(Npc, Player)] or "None"
end

-- What the NPC makes of the player from what it knows they did in the village.
local function GetRepute(Npc: Model, Player: Player): string
	return NpcNewsService:GetStanding(Npc, Player)
end

local function IsUpset(Npc: Model, Player: Player): boolean
	local Attitude = NpcTemperService:GetAttitude(Npc, Player)
	return Attitude == "Annoyed" or Attitude == "Angry"
end

-- How the NPC addresses the player: by name once friends, "swordsman" when it dislikes them, and
-- otherwise as its place and nature make it ("my lord" from the fearful, "honored sir" to someone the
-- village respects).
local function GetAddress(Npc: Model, Player: Player): string
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	local Village = GetRepute(Npc, Player)
	local Memory = NpcMemoryService:Peek(Npc, Player)
	if IsUpset(Npc, Player) or Standing == "Disliked" or Standing == "Hated" or Village == "Infamous" then
		return "swordsman"
	elseif Memory and Memory.Met and (Standing == "Friend" or Standing == "Confidant") then
		return VillageStandingService:GetName(Player)
	end

	local Honored = Village == "Revered" or Village == "Respected"
	if GetRole(Npc) == "Guard" then
		if Memory and Memory.Answers.Lord == "Ronin" then
			return "ronin"
		end
		return if Honored then "honored sir" else "sir"
	end

	local Nature = NpcTemperService:GetNature(Npc)
	if Village == "Revered" then
		return "honored sir"
	elseif Nature == "Coward" or Nature == "Timid" then
		return "my lord"
	elseif Nature == "Gossip" then
		return "master samurai"
	end
	return if Honored then "honored sir" else "sir"
end

local function IsCarrying(Npc: Model, Player: Player): boolean
	return next(NpcMemoryService:GetErrandsTo(Npc, Player)) ~= nil
end

local function GetHeard(Npc: Model, Player: Player): string?
	local Memory = NpcMemoryService:Peek(Npc, Player)
	if not Memory or Memory.Heard == 0 then
		return nil
	end
	return if Memory.Heard > 0 then "Good" else "Bad"
end

local function Lists(List: { string }?, Value: string): boolean
	return List == nil or table.find(List, Value) ~= nil
end

-- As stands in for the NPC's role (see PickLine).
local function Fits(When: Dialogue.Condition?, Npc: Model, Player: Player, As: string?): boolean
	if not When then
		return true
	end

	-- Who the NPC is rules out most lines (the trades write one per job): checked first, cheaply.
	if (When.Job and not Lists(When.Job, NpcChatterService:GetJob(Npc) or ""))
		or (When.Nature and not Lists(When.Nature, NpcTemperService:GetNature(Npc) or "None"))
		or (When.Role and not Lists(When.Role, As or GetRole(Npc) or "Villager"))
		or (When.Gender and not Lists(When.Gender, NpcChatterService:GetGender(Npc))) then
		return false
	end

	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Character = Player.Character
	local Wanted = Character ~= nil and Character:GetAttribute("Bounted") == true
	if not Lists(When.Attitude, NpcTemperService:GetAttitude(Npc, Player))
		or not Lists(When.Standing, NpcMemoryService:GetStanding(Npc, Player))
		or not Lists(When.Favor, GetFavorState(Npc, Player))
		or not Lists(When.Case, NpcJusticeService:GetKind(Player) or "None")
		or not Lists(When.Prompt, NpcJusticeService:GetPrompt(Player) or "None") then
		return false
	end
	if (When.Met ~= nil and When.Met ~= (Memory ~= nil and Memory.Met))
		or (When.Recall and not Lists(When.Recall, NpcMemoryService:GetRecall(Npc, Player)))
		or (When.Hurt ~= nil and When.Hurt ~= (Memory ~= nil and Memory.Hurt > 0))
		or (When.Heard ~= nil and When.Heard ~= GetHeard(Npc, Player))
		or (When.Carrying ~= nil and When.Carrying ~= IsCarrying(Npc, Player))
		or (When.Beaten ~= nil and When.Beaten ~= (NpcJusticeService:GetDownedBy(Npc) == Player))
		or (When.Wanted ~= nil and When.Wanted ~= Wanted) then
		return false
	end
	if (When.Flag and not NpcMemoryService:HasFlag(Npc, Player, When.Flag))
		or (When.NoFlag and NpcMemoryService:HasFlag(Npc, Player, When.NoFlag))
		or (When.Told and NpcMemoryService:WasTold(Npc, Player, When.Told) == 0)
		or (When.Untold and NpcMemoryService:WasTold(Npc, Player, When.Untold) > 0)
		or not Lists(When.Repute, GetRepute(Npc, Player)) then
		return false
	end

	return NpcSpeechService:Fits(When :: any, NpcSpeechService:GetContext())
end

local function GetEntry(Entry: Dialogue.Entry): (Picked, Dialogue.Condition?)
	if typeof(Entry) == "string" then
		return { Text = Entry }, nil
	end
	return {
		Text = Entry.Text,
		Next = Entry.Next,
		Opens = Entry.Opens,
		Then = Entry.Then,
		More = Entry.More,
		Sets = Entry.Sets,
	}, Entry.When
end

local function IsSpecific(When: Dialogue.Condition?): boolean
	if not When then
		return false
	end
	for _, Key in SpecificKeys do
		if (When :: any)[Key] ~= nil then
			return true
		end
	end
	return false
end

-- The lines of the pool the NPC hasn't said to the player lately.
local function Unsaid(Pool: { Picked }, Npc: Model, Player: Player): { Picked }
	local Fresh: { Picked } = {}
	for _, Picked in Pool do
		if not NpcMemoryService:SaidRecently(Npc, Player, Picked.Text) then
			table.insert(Fresh, Picked)
		end
	end
	return Fresh
end

-- The entries that fit: those written for this exact case (or for ronin) if any, else the generic ones.
local function GetFitting(Entries: { Dialogue.Entry }, Npc: Model, Player: Player, As: string?): { Picked }
	local Specific: { Picked } = {}
	local Generic: { Picked } = {}
	for _, Entry in Entries do
		local Picked, When = GetEntry(Entry)
		if Fits(When, Npc, Player, As) then
			local ForRonin = When ~= nil and When.Role ~= nil and table.find(When.Role, "Ronin") ~= nil
			table.insert(if ForRonin or IsSpecific(When) then Specific else Generic, Picked)
		end
	end
	return if #Specific > 0 then Specific else Generic
end

-- One of the entries that fit, preferring those written for this exact case over generic ones.
-- For what the NPC says (Avoid), lines it said lately are left out while there are others; Repeated
-- tells when it has nothing new to say.
local function PickLine(Entries: { Dialogue.Entry }, Npc: Model, Player: Player, Avoid: boolean?): (Picked?, boolean)
	local Pool = GetFitting(Entries, Npc, Player)
	-- What nobody wrote for a ronin, it says as a villager would.
	if #Pool == 0 and GetRole(Npc) == "Ronin" then
		Pool = GetFitting(Entries, Npc, Player, "Villager")
	end
	if #Pool == 0 then
		return nil, false
	end

	local Fresh = if Avoid then Unsaid(Pool, Npc, Player) else Pool
	local Repeated = #Fresh == 0
	local From = if Repeated then Pool else Fresh
	return From[Picker:NextInteger(1, #From)], Repeated
end

local function AddErrandValues(Values: Values, Npc: Model, Target: Model)
	Values.T = NpcChatterService:GetName(Target) or "him"
	Values["T.Gender"] = NpcChatterService:GetGender(Target)
	Values["T.Job"] = NpcChatterService:GetJob(Target) or "villager"
	Values.Direction = Compass.GetDirection(Npc:GetPivot().Position, Target:GetPivot().Position)
end

-- Everything a line of this conversation may mention.
local function BuildValues(Session: Session, Player: Player): Values
	local Npc = Session.Npc
	local Values = NpcChatterService:GetValues(Npc)
	Values.P = VillageStandingService:GetName(Player)
	-- The player's own lines speak of the NPC's village too.
	Values.Village = NpcSpeechService:Fill(Npc, "{Village}")
	if NpcChatterService:IsMember(Npc) then
		Values.Sir = GetAddress(Npc, Player)
	end
	if Session.Topic then
		for Key, Value in Session.Topic.Values do
			Values[Key] = Value
		end
	end

	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Favor = Memory and Memory.Favor
	if Favor then
		Values.T = Favor.TargetName
		Values["T.Job"] = Favor.TargetJob
		Values["T.Gender"] = NpcChatterService:GetGender(Favor.Target)
		if Favor.Target.Parent then
			Values.Direction = Compass.GetDirection(Npc:GetPivot().Position, Favor.Target:GetPivot().Position)
		end
	end

	local Neighbor = Session.Neighbor
	if Neighbor then
		Values.Neighbor = NpcChatterService:GetName(Neighbor) or "a neighbour"
		Values["Neighbor.Gender"] = NpcChatterService:GetGender(Neighbor)
		Values["Neighbor.Job"] = NpcChatterService:GetJob(Neighbor) or "villager"
	else
		Values.Neighbor = Values.Someone or "a neighbour"
		Values["Neighbor.Gender"] = "Male"
		Values["Neighbor.Job"] = "villager"
	end

	local Giver = next(NpcMemoryService:GetErrandsTo(Npc, Player))
	if Giver then
		Values.Giver = NpcChatterService:GetName(Giver) or "a friend"
		Values["Giver.Gender"] = NpcChatterService:GetGender(Giver)
	end

	return Values
end

local function ResolveNode(Npc: Model, Name: string): string?
	local Role = GetRole(Npc) or "Villager"
	if Dialogue.Nodes[Role .. Name] then
		return Role .. Name
	end
	if Role == "Ronin" and Dialogue.Nodes["Villager" .. Name] then
		return "Villager" .. Name
	end
	return if Dialogue.Nodes[Name] then Name else nil
end

-- What the option takes from the player. Things sold to it cost some races more.
local function GetSpend(Player: Player, Option: Dialogue.Option): number?
	local Spend = Option.Spend
	return if Spend and Option.Purchase then RaceTraits.GetServicePrice(Player.Character, Spend) else Spend
end

local function GetSakeCost(Player: Player): number
	return RaceTraits.GetServicePrice(Player.Character, SakeCost)
end

-- Whether what the option needs is there: what it is about, coin for a gift, a story not yet told.
local function IsAvailable(Session: Session, Player: Player, Option: Dialogue.Option): boolean
	if Option.Action == "RoninDuel" and NpcMemoryService:HasFlag(Session.Npc, Player, "Dueled") then
		return false
	end
	if Option.Once and NpcMemoryService:WasTold(Session.Npc, Player, Option.Once) > 0 then
		return false
	end
	local Spend = GetSpend(Player, Option)
	if Spend and not TetsuService:HaveTetsu(Player, Spend) then
		return false
	end

	local Needs = Option.Needs
	if not Needs then
		return true
	elseif Needs == "Coin" then
		return TetsuService:HaveTetsu(Player, if Option.Action == "ShareSake" then GetSakeCost(Player) else Option.Cost or 0)
	end

	local Topic = Session.Topic
	if not Topic then
		return false
	elseif Needs == "TopicHook" then
		return Topic.Hook ~= nil and not Topic.Asked.Hook and GetFavorState(Session.Npc, Player) == "None"
	end
	local Field = Needs:match("^Topic(%a+)$")
	local Rumor = Topic.Rumor
	return Field ~= nil and Rumor ~= nil and (Rumor :: any)[Field] ~= nil and not Topic.Asked[Field]
end

-- The options that go on the buttons now. When more fit than there are buttons, they are paged: three
-- per page and "More...", the way out of the node (its last option) on the last page.
local function GetPage(Fitting: { string }, Session: Session): { string }
	if #Fitting <= MaxOptions then
		Session.Page = 1
		return Fitting
	end

	local Exit = Fitting[#Fitting]
	local Pages: { { string } } = {}
	local Index = 1
	local Content = #Fitting - 1
	while Content - Index + 1 > MaxOptions - 1 do
		table.insert(Pages, { Fitting[Index], Fitting[Index + 1], Fitting[Index + 2], MoreId })
		Index += MaxOptions - 1
	end

	local Last = table.move(Fitting, Index, Content, 1, {})
	table.insert(Last, Exit)
	if #Last < MaxOptions then
		table.insert(Last, MoreId)
	end
	table.insert(Pages, Last)

	Session.Page = (Session.Page - 1) % #Pages + 1
	return Pages[Session.Page]
end

-- The options of the node that fit, as they go on the buttons now.
local function GetOptions(Session: Session, Player: Player): { OptionInfo }
	local Values = BuildValues(Session, Player)
	local Language = LocalizationService:GetLanguage(Player)
	local Fitting: { string } = {}
	local Answers = if Session.Node == ReactNode then Session.Answers else nil
	for _, Id in Answers or Dialogue.Nodes[Session.Node] or {} do
		local Option = Dialogue.Options[Id]
		if Option and Fits(Option.Show, Session.Npc, Player) and IsAvailable(Session, Player, Option) then
			table.insert(Fitting, Id)
		end
	end

	local Options: { OptionInfo } = {}
	for _, Id in GetPage(Fitting, Session) do
		local Option = if Id == MoreId then nil else Dialogue.Options[Id]
		local Label = NpcSpeechService:Fill(Session.Npc, if Option then Option.Label else MoreLabel, Values, Language)
		local Spend = Option and GetSpend(Player, Option)
		if Spend and Spend ~= Option.Spend then
			Label = Label:gsub("%d+", tostring(Spend))
		end
		table.insert(Options, { Id = Id, Label = Label })
	end
	return Options
end

local function IsOffered(Session: Session, Player: Player, Id: string): boolean
	for _, Option in GetOptions(Session, Player) do
		if Option.Id == Id then
			return true
		end
	end
	return false
end

-- The guards of the village are the Doshin.
local GuardTitle = "Doshin"
-- The name of an NPC the player was never introduced to.
local UnknownName = "???"

-- How the player knows who they talk to: by name and trade once they heard its name, as
-- "???" before; another player by name.
local function GetHeader(Npc: Model, Player: Player): (string, string)
	local Role = GetRole(Npc) or "Villager"
	local Other = Players:GetPlayerFromCharacter(Npc)
	if Other then
		return Other.DisplayName, ""
	elseif Role == "Fighter" then
		return Npc.Name, ""
	end

	local Language = LocalizationService:GetLanguage(Player)
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local IsGuard = Role == "Guard"
	if not (Memory and Memory.NameKnown) then
		return UnknownName, if IsGuard then GuardTitle else ""
	end
	local Job = if IsGuard then GuardTitle else NpcChatterService:GetJob(Npc) or "villager"
	return NpcChatterService:GetName(Npc) or Npc.Name, Localization.Capitalize(LocalizationService:Word(Language, Job, NpcChatterService:GetGender(Npc)))
end

-- Ends the player's conversation. Notify tells the client, for endings it did not ask for.
local function EndSession(Player: Player, Notify: boolean)
	local Session = Sessions[Player]
	if not Session then
		return
	end

	Sessions[Player] = nil
	NpcTemperService:SetFocused(Player, nil)
	NpcTemperService:SetTalking(Player, nil)
	if Session.Engaged then
		NpcChatterService:Disengage(Session.Npc, LingerSeconds)
	end
	if Session.Companion then
		NpcChatterService:Disengage(Session.Companion, LingerSeconds)
	end
	if Notify then
		NpcSocialService.Client.Ended:Fire(Player, Session.Npc)
	end
	TalkEndedEvent:Fire(Session.Npc, Player)
end

local function IsCurrent(Player: Player, Session: Session): boolean
	return Sessions[Player] == Session
end

-- Moves the talk to another node, back to its first page; leaving the topic forgets it.
local function SetNode(Session: Session, Node: string)
	if Session.Node ~= Node then
		Session.Page = 1
	end
	Session.Node = Node
end

local function IsAlive(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and not Npc:GetAttribute("Died")
end

-- The neighbour an NPC mentions as {Neighbor}: a villager of its village (a guard if there is none),
-- kept for as long as it lives.
local function GetNeighbor(Npc: Model): Model?
	if not NpcChatterService:IsMember(Npc) then
		return nil
	end
	local Known = Neighbors[Npc]
	if Known and IsAlive(Known) then
		return Known
	end

	local Village = NpcChatterService:GetVillage(Npc)
	local Candidates: { Model } = {}
	for _, Role in { "Villager", "Guard" } do
		for _, Other in NpcChatterService:GetMembers(Village, Role :: any) do
			if Other ~= Npc and IsAlive(Other) then
				table.insert(Candidates, Other)
			end
		end
		if #Candidates > 0 then
			break
		end
	end
	local Picked = if #Candidates > 0 then Candidates[Picker:NextInteger(1, #Candidates)] else nil
	Neighbors[Npc] = Picked
	return Picked
end

-- Another village NPC the errand can be for: alive, of the same village, not the giver, and far off if
-- the giver is a guard.
local function PickErrandTarget(Giver: Model): Model?
	local Origin = Giver:GetPivot().Position
	local MinDistance = if GetRole(Giver) == "Guard" then GuardErrandDistance else 0
	local Candidates: { Model } = {}
	for _, Npc in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Giver)) do
		if Npc ~= Giver and IsAlive(Npc) and (Npc:GetPivot().Position - Origin).Magnitude >= MinDistance then
			table.insert(Candidates, Npc)
		end
	end

	return if #Candidates > 0 then Candidates[Picker:NextInteger(1, #Candidates)] else nil
end

-- What the player says: they don't use a name they never learned, if there is another way to put it.
local function PickPlayerLine(Entries: { Dialogue.Entry }, Npc: Model, Player: Player): Picked?
	local Sayable = Entries
	if not NpcMemoryService:KnowsName(Npc, Player) then
		Sayable = {}
		for _, Entry in Entries do
			local Picked = GetEntry(Entry)
			if not string.find(Picked.Text, NamePlaceholder, 1, true) then
				table.insert(Sayable, Entry)
			end
		end
	end

	local Line = PickLine(Sayable, Npc, Player)
	return Line or (PickLine(Entries, Npc, Player))
end

local Actions: { [string]: (ActionContext) -> ActionResult? } = {}

function Actions.Introduce(Context: ActionContext): ActionResult?
	local Attitude = NpcTemperService:GetAttitude(Context.Npc, Context.Player)
	if Attitude ~= "Annoyed" and Attitude ~= "Angry" then
		NpcMemoryService:Get(Context.Npc, Context.Player).Met = true
		NpcMemoryService:AddExchange(Context.Npc, Context.Player, NameExchanges)
	end
	return nil
end

-- Someone it talked with before gets greeted by how well it remembers them, unless something more
-- pressing comes first (a blow, an errand...). Friends have greetings of their own.
function Actions.Greet(Context: ActionContext): ActionResult?
	local Npc, Player = Context.Npc, Context.Player
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Character = Player.Character
	local Pressing = IsUpset(Npc, Player) or IsCarrying(Npc, Player) or GetFavorState(Npc, Player) ~= "None"
		or (Memory ~= nil and Memory.Hurt > 0) or (Character ~= nil and Character:GetAttribute("Bounted") == true)
	if Pressing then
		return nil
	end

	local Recall = NpcMemoryService:GetRecall(Npc, Player)
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	if Recall == "None" then
		return if Standing ~= "Stranger" then { Branch = "HeardOf" } else nil
	end
	return if Standing == "Stranger" then { Branch = Recall } else nil
end

-- The player reminds an NPC that had half forgotten them of their name.
function Actions.Remind(Context: ActionContext): ActionResult?
	NpcMemoryService:AddExchange(Context.Npc, Context.Player, NameExchanges)
	return nil
end

-- Asking a favor of someone it was never introduced to, it gives its name and asks for theirs.
local function SwapNames(Context: ActionContext): { string }?
	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	if Memory.Met then
		return nil
	end

	Memory.Met = true
	NpcMemoryService:AddExchange(Context.Npc, Context.Player, NameExchanges)
	local Line = PickLine(Dialogue.Greetings.Swap, Context.Npc, Context.Player)
	return if Line then { Line.Text } else nil
end

-- Turns an NpcFavorService text into a line and adds what it mentions to the talk's values.
local function TakeText(Context: ActionContext, Text: any): string?
	if not Text then
		return nil
	end
	for Key, Value in Text.Values or {} do
		Context.Values[Key] = Value
	end
	return Text.Text
end

-- What doing the NPC a favor is worth, besides the pay.
local function Rewarded(Npc: Model, Player: Player)
	local Memory = NpcMemoryService:Get(Npc, Player)
	Memory.Favors += 1
	NpcRewardLimitService:AddFavor(Player)
	NpcMemoryService:AddTrust(Npc, Player, FavorTrust)
	ReputationService:RecordAction(Player, "FavorCompleted")
	VillageStandingService:RecordAt("Favor", Npc, Player, {
		Name = VillageStandingService:GetName(Player),
		Target = NpcChatterService:GetName(Npc) or "a neighbour",
		["Target.Gender"] = NpcChatterService:GetGender(Npc),
	})
end

-- Whether the player already does a favor for someone, whatever its kind.
local function IsCarryingFavor(Player: Player): boolean
	return not NpcFavorService:HasRoom(Player) or NpcMemoryService:HasErrand(Player)
end

local function RemoveErrandTarget(Player: Player)
	local Title = ErrandTargets[Player]
	if Title then
		ErrandTargets[Player] = nil
		QuestService:RemoveTarget(Player, Title)
	end
end

-- Shows what a message errand asks for next, and who to go to.
local function ShowErrand(Player: Player, Text: string, Title: string, Npc: Model)
	RemoveErrandTarget(Player)
	ErrandTargets[Player] = Title
	ObjectiveService:AddObjective(Player, ErrandObjective, { { Name = Text, TargetAmount = 1, CurrentAmount = 0 } }, "Favor", false)
	QuestService:FollowTarget(Player, Title, Npc)
end

local function ClearErrand(Player: Player, Completed: boolean)
	RemoveErrandTarget(Player)
	ObjectiveService:ClearObjective(Player, ErrandObjective, Completed)
end

-- The NPC asks for help: one of NpcFavorService's favors, preferably the one the talk was about
-- (Hook), or carrying a message to someone else of the village.
local function AskFavor(Context: ActionContext, Hook: string?): ActionResult?
	if IsCarryingFavor(Context.Player) then
		return { Reply = BusyFavorLines[Picker:NextInteger(1, #BusyFavorLines)], Next = "Chat" }
	end

	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	if os.clock() - Memory.LastFavorAsk < FavorAskCooldown or NpcRewardLimitService:IsReached(Context.Player) then
		return { Reply = NoFavorLines[Picker:NextInteger(1, #NoFavorLines)], Next = "Chat" }
	end

	local Favor = if Hook or Picker:NextNumber() < 0.65 then NpcFavorService:MakeOffer(Context.Npc, Context.Player, Hook) else nil
	if Favor then
		Memory.LastFavorAsk = os.clock()
		Context.Session.Offer = { Favor = Favor }
		local Lines: { string } = {}
		for _, Text in Favor.Ask do
			table.insert(Lines, TakeText(Context, Text) :: string)
		end
		return { Replies = Lines, Next = "FavorOffer" }
	end

	local Target = PickErrandTarget(Context.Npc)
	if not Target then
		return { Reply = NoFavorLines[Picker:NextInteger(1, #NoFavorLines)], Next = "Chat" }
	end

	Memory.LastFavorAsk = os.clock()
	local Message = Picker:NextInteger(1, #Dialogue.Errands)
	Context.Session.Offer = { Target = Target, Message = Message }
	AddErrandValues(Context.Values, Context.Npc, Target)

	return { Reply = Dialogue.Errands[Message].Ask, Next = "FavorOffer" }
end

function Actions.AskFavor(Context: ActionContext): ActionResult?
	return AskFavor(Context, nil)
end

-- Offering to help with what the NPC just told about.
function Actions.HelpWithTopic(Context: ActionContext): ActionResult?
	local Topic = Context.Session.Topic
	if Topic then
		Topic.Asked.Hook = true
	end
	return AskFavor(Context, Topic and Topic.Hook)
end

function Actions.AcceptFavor(Context: ActionContext): ActionResult?
	local Offer = Context.Session.Offer
	Context.Session.Offer = nil
	-- They may have taken another one on since it asked.
	if IsCarryingFavor(Context.Player) then
		return { Reply = BusyFavorLines[Picker:NextInteger(1, #BusyFavorLines)], Next = "Chat" }
	end

	if Offer and Offer.Favor then
		local Reply = TakeText(Context, NpcFavorService:Accept(Context.Npc, Context.Player, Offer.Favor))
		if not Reply then
			return { Reply = TooLateLine, Next = "Chat" }
		end
		NpcMemoryService:SetFlag(Context.Npc, Context.Player, FavorCheckedFlag, FavorCheckSeconds)
		-- They set out together as soon as the talk is over (NpcRideService).
		return { Reply = Reply, After = SwapNames(Context), End = Offer.Favor.Kind == "Ride" }
	end

	local Target = Offer and Offer.Target
	if not Offer or not Target or not Target.Parent then
		return { Reply = TooLateLine, Next = "Chat" }
	end

	local TargetName = NpcChatterService:GetName(Target) or "him"
	NpcMemoryService:LearnName(Target, Context.Player)
	NpcMemoryService:Get(Context.Npc, Context.Player).Favor = {
		Target = Target,
		TargetName = TargetName,
		TargetJob = NpcChatterService:GetJob(Target) or "villager",
		Message = Offer.Message :: number,
		State = "Active",
	}
	NpcMemoryService:SetFlag(Context.Npc, Context.Player, FavorCheckedFlag, FavorCheckSeconds)
	ShowErrand(Context.Player, `Take the message to {TargetName}`, `Message for {TargetName}`, Target)

	return { After = SwapNames(Context) }
end

-- The player forgot what the NPC asked for: it says so again, and where or how to go about it.
function Actions.FavorRecall(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Peek(Context.Npc, Context.Player)
	local Errand = Memory and Memory.Favor
	if Errand then
		local Line = PickLine(Dialogue.Greetings.ErrandRecall, Context.Npc, Context.Player)
		local Replies = { if Line then Line.Text else "..." }
		if Errand.Target.Parent then
			AddErrandValues(Context.Values, Context.Npc, Errand.Target)
			table.insert(Replies, WhereLine)
		end
		return { Replies = Replies }
	end

	local Recall = TakeText(Context, NpcFavorService:Recall(Context.Npc, Context.Player))
	local Hint = TakeText(Context, NpcFavorService:Hint(Context.Npc, Context.Player))
	return if Recall then { Replies = { Recall, Hint } } else nil
end

function Actions.FavorWhere(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Peek(Context.Npc, Context.Player)
	local Favor = Memory and Memory.Favor
	if not Favor or not Favor.Target.Parent then
		return nil
	end

	AddErrandValues(Context.Values, Context.Npc, Favor.Target)
	return { Reply = WhereLine }
end

-- Asking about one of NpcFavorService's favors: done if the player brings what it needs, else a hint.
function Actions.FavorCheck(Context: ActionContext): ActionResult?
	local Thanks = TakeText(Context, NpcFavorService:Complete(Context.Npc, Context.Player))
	if Thanks then
		return { Reply = Thanks, Branch = "Done", Next = "Talk", Coin = "ToPlayer" }
	end

	local Hint = TakeText(Context, NpcFavorService:Hint(Context.Npc, Context.Player))
	return if Hint then { Reply = Hint } else nil
end

function Actions.CompleteFavor(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	if Memory.Favor then
		if Memory.Favor.State ~= "Delivered" then
			return nil
		end

		Memory.Favor = nil
		ClearErrand(Context.Player, true)
		Rewarded(Context.Npc, Context.Player)
		return nil
	end

	local Thanks = TakeText(Context, NpcFavorService:Complete(Context.Npc, Context.Player))
	if not Thanks then
		return nil
	end
	return { Reply = Thanks, Coin = "ToPlayer" }
end

-- The player tells it the favor failed, or gives it up.
function Actions.FavorFailed(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	if Memory.Favor then
		Memory.Favor = nil
		ClearErrand(Context.Player, false)
		return nil
	end

	local Reply = TakeText(Context, NpcFavorService:Dismiss(Context.Npc, Context.Player))
	return if Reply then { Reply = Reply } else nil
end

function Actions.Deliver(Context: ActionContext): ActionResult?
	local Giver, Favor = next(NpcMemoryService:GetErrandsTo(Context.Npc, Context.Player))
	if not Giver or not Favor then
		return { Reply = "A message? For me? I don't think so." }
	end

	Favor.State = "Delivered"
	NpcMemoryService:AddTrust(Context.Npc, Context.Player, DeliverTrust)
	local GiverName = NpcChatterService:GetName(Giver) or "a friend"
	Context.Values.Giver = GiverName
	Context.Values["Giver.Gender"] = NpcChatterService:GetGender(Giver)
	ShowErrand(Context.Player, `Return to {GiverName}`, GiverName, Giver)
	local Errand = Dialogue.Errands[Favor.Message]

	return { PlayerLine = Errand.Tell, Reply = Errand.Answer }
end

-- Something of the NPC's life (Facts): told in full the first time, only recalled after that.
local function TellFact(Context: ActionContext, Key: string, Fact: any): ActionResult?
	if not Fact then
		return nil
	end

	local Before = NpcMemoryService:MarkTold(Context.Npc, Context.Player, Key)
	Context.Session.Topic = { Hook = Fact.Hook, Values = {}, Asked = {} }
	return { Replies = if Before == 0 then Fact.Lines else { Fact.Recall } }
end

-- Its household, worry or secret (the option's Fact).
function Actions.Fact(Context: ActionContext): ActionResult?
	local Category = Context.Option.Fact
	if not Category then
		return nil
	end
	return TellFact(Context, "Fact" .. Category, NpcFactService:GetFact(Context.Npc, Category))
end

-- What it thinks of someone of the village (the option's Topic).
function Actions.Opinion(Context: ActionContext): ActionResult?
	local Topic = Context.Option.Topic
	if not Topic then
		return nil
	end
	return TellFact(Context, "Opinion" .. Topic, NpcFactService:GetOpinion(Context.Npc, Topic))
end

function Actions.Work(Context: ActionContext): ActionResult?
	local Fact = NpcFactService:PickWork(Context.Npc, Context.Player)
	if not Fact then
		return nil
	end
	Context.Session.Topic = { Hook = Fact.Hook, Values = {}, Asked = {} }
	return { Replies = Fact.Lines }
end

-- Something that goes on in the village, as many times a talk as the NPC is willing.
local function HasReaction(Kind: string): boolean
	local Flag = "React" .. Kind
	for _, Id in Dialogue.Nodes[ReactNode] or {} do
		local Option = Dialogue.Options[Id]
		if Option and Option.Show and Option.Show.Flag == Flag then
			return true
		end
	end
	return false
end

-- Lets the player answer what the NPC just said about them. Values are what that line mentioned
-- (the guard they beat, the villager they struck), so the answers can mention it too. Answers are the
-- options that fit that line; an empty list means there is nothing to answer.
local function OpenReaction(Session: Session, Player: Player, Kind: string?, Values: Values?, Answers: { string }?): boolean
	if not Kind or not HasReaction(Kind) or (Answers and #Answers == 0) then
		return false
	end

	NpcMemoryService:SetFlag(Session.Npc, Player, "React" .. Kind, ReactSeconds)
	Session.Reaction = Kind
	Session.Answers = Answers
	Session.Topic = { Values = Values or {}, Asked = {} }
	return true
end

local function CloseReaction(Context: ActionContext)
	local Kind = Context.Session.Reaction
	if Kind then
		NpcMemoryService:ClearFlag(Context.Npc, Context.Player, "React" .. Kind)
		Context.Session.Reaction = nil
		Context.Session.Answers = nil
	end
end

-- An answer to what the NPC brought up; Dialogue says how it takes it.
function Actions.React(Context: ActionContext): ActionResult?
	CloseReaction(Context)
	return nil
end

-- The player denies it: replies with the Believed or the Doubted branch, by the NPC's nature.
function Actions.ReactDeny(Context: ActionContext): ActionResult?
	CloseReaction(Context)
	local Nature = NpcTemperService:GetNature(Context.Npc)
	local Doubt = if Nature and DenyDoubt[Nature] then DenyDoubt[Nature] else DenyDoubtDefault
	if Picker:NextNumber() < Doubt then
		NpcMemoryService:AddTrust(Context.Npc, Context.Player, DoubtedTrust)
		return { Branch = "Doubted" }
	end
	return { Branch = "Believed" }
end

-- "Who told you that?": the NPC names whoever told it as {Teller}, or says it saw it itself.
function Actions.ReactSource(Context: ActionContext): ActionResult?
	local Topic = Context.Session.Topic
	local News = if Topic then NpcNewsService:FindByValues(Context.Npc, Topic.Values) else nil
	CloseReaction(Context)
	if News and News.Witnessed then
		local Line = PickLine(Dialogue.Greetings.SawIt, Context.Npc, Context.Player)
		return if Line then { Reply = Line.Text } else nil
	end

	local Teller = News and News.From
	if not Teller or not NpcChatterService:IsMember(Teller) then
		Teller = GetNeighbor(Context.Npc)
	end
	local Values: Values = {
		Teller = if Teller then NpcChatterService:GetName(Teller) or "someone" else "someone",
		["Teller.Gender"] = if Teller then NpcChatterService:GetGender(Teller) else "Male",
	}
	return { Values = Values }
end

function Actions.Rumor(Context: ActionContext): ActionResult?
	local Session = Context.Session
	local Npc = Context.Npc
	local Standing = NpcMemoryService:GetStanding(Npc, Context.Player)
	local Allowed = RumorsPerTalk[Standing] or 0
	if NpcTemperService:GetNature(Npc) == "Gossip" or NpcMemoryService:HasFlag(Npc, Context.Player, "Sake") then
		Allowed += 2
	end
	if Session.Rumors >= Allowed then
		return { Branch = "Enough", Next = "Talk" }
	end

	local Rumor, Values, Kind = NpcRumorService:Pick(Npc, Context.Player)
	if not Rumor then
		return { Branch = "Enough", Next = "Talk" }
	end

	Session.Rumors += 1
	for Key, Value in Values do
		Context.Values[Key] = Value
	end
	-- Gossip about the player themselves: they get to answer it.
	if OpenReaction(Session, Context.Player, Kind, Values) then
		return { Reply = Rumor.Text, Next = ReactNode }
	end

	Session.Topic = { Rumor = Rumor, Hook = Rumor.Hook, Values = Values, Asked = {} }
	return { Reply = Rumor.Text }
end

-- More about the rumor just told: the option's Needs says which ("TopicMore", "TopicWhere"...).
function Actions.RumorDetail(Context: ActionContext): ActionResult?
	local Topic = Context.Session.Topic
	local Field = (Context.Option.Needs or ""):match("^Topic(%a+)$")
	local Rumor = Topic and Topic.Rumor
	local Text = Field and Rumor and (Rumor :: any)[Field]
	if not Topic or not Field or not Text then
		return nil
	end

	Topic.Asked[Field] = true
	return { Reply = Text }
end

-- The player's answer to a question of the NPC (the option's Claim, "Key=Value"): remembered by it,
-- and by whoever it tells.
function Actions.Answer(Context: ActionContext): ActionResult?
	local Key, Value = (Context.Option.Claim or ""):match("^(%a+)=(%a+)$")
	if not Key or not Value then
		return nil
	end

	NpcMemoryService:Get(Context.Npc, Context.Player).Answers[Key] = Value
	if Value ~= "Refused" then
		NpcNewsService:SetClaim(Context.Npc, Context.Player, Key, Value)
	end
	return nil
end

-- Kneeling with the forehead to the ground. For a real wrong it is the deepest apology there is and
-- nearly always forgiven; for nothing at all it only embarrasses the NPC.
function Actions.Dogeza(Context: ActionContext): ActionResult?
	local Npc = Context.Npc
	local Player = Context.Player
	local Memory = NpcMemoryService:Get(Npc, Player)
	local Wronged = IsUpset(Npc, Player) or Memory.Hurt > 0 or Memory.Kicked > 0 or Memory.Insults > 0
		or NpcMemoryService:GetStanding(Npc, Player) == "Disliked"
	if not Wronged then
		return { Branch = "Puzzled" }
	end

	NpcJusticeService:Forgive(Npc, Player)
	NpcTemperService:AddMood(Npc, Player, 30)
	if not NpcMemoryService:HasFlag(Npc, Player, "Dogeza") then
		NpcMemoryService:SetFlag(Npc, Player, "Dogeza", 24 * 60 * 60)
		NpcMemoryService:AddTrust(Npc, Player, DogezaTrust)
		VillageStandingService:RecordAt("Apology", Npc, Player, {
			Victim = NpcChatterService:GetName(Npc) or "a villager",
			["Victim.Gender"] = NpcChatterService:GetGender(Npc),
		})
	end
	return { Branch = "Forgiven" }
end

-- A gift of coin. A proud stranger won't take charity; anyone takes it only so often.
function Actions.GiveCoin(Context: ActionContext): ActionResult?
	local Npc = Context.Npc
	local Player = Context.Player
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	if NpcTemperService:GetNature(Npc) == "Proud" and Standing ~= "Friend" and Standing ~= "Confidant" then
		NpcTemperService:AddMood(Npc, Player, -5)
		return { Branch = "Refused" }
	elseif NpcMemoryService:HasFlag(Npc, Player, "Coin") then
		return { Branch = "Enough" }
	elseif not TetsuService:RemoveTetsu(Player, CoinGift) then
		return { Branch = "Enough" }
	end

	NpcMemoryService:SetFlag(Npc, Player, "Coin", CoinCooldown)
	NpcMemoryService:AddTrust(Npc, Player, CoinTrust)
	VillageStandingService:RecordAt("Gift", Npc, Player, {
		Name = VillageStandingService:GetName(Player),
		Target = NpcChatterService:GetName(Npc) or "a villager",
		["Target.Gender"] = NpcChatterService:GetGender(Npc),
	})
	return { Branch = "Accepted", Coin = "ToNpc" }
end

-- Buying the NPC a cup of sake. A guard won't drink on watch unless it's a friend; one who drinks
-- talks more freely for a while.
function Actions.ShareSake(Context: ActionContext): ActionResult?
	local Npc = Context.Npc
	local Player = Context.Player
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	if GetRole(Npc) == "Guard" and Standing ~= "Friend" and Standing ~= "Confidant" then
		return { Branch = "OnDuty" }
	elseif NpcMemoryService:HasFlag(Npc, Player, "Sake") then
		return { Branch = "Enough" }
	elseif not TetsuService:RemoveTetsu(Player, GetSakeCost(Player)) then
		return { Branch = "Enough" }
	end

	NpcMemoryService:SetFlag(Npc, Player, "Sake", SakeCooldown)
	NpcMemoryService:AddTrust(Npc, Player, SakeTrust)
	NpcTemperService:AddMood(Npc, Player, 15)
	return { Branch = "Accepted" }
end

-- A ronin accepts a first challenge if it is fit to fight.
function Actions.RoninDuel(Context: ActionContext): ActionResult?
	local Npc = Context.Npc
	local Health = Npc:GetAttribute("Health") or 100
	if Health < (Npc:GetAttribute("MaxHealth") or 100) * DuelHealth then
		return { Branch = "Wounded" }
	elseif NpcMemoryService:HasFlag(Npc, Context.Player, "Dueled") then
		return { Branch = "Rest" }
	end
	return nil
end

-- Something put to the ronin camped by the village, to have it leave (Scenes/Camp).
function Actions.CampPlea(Context: ActionContext): ActionResult?
	local Option = Context.Option
	local Answer: string = RoninCampService:Plead(Context.Npc, Option.Plea :: any)
	if Answer ~= "Agrees" or Option.Plea ~= "Pay" then
		return { Branch = Answer }
	elseif not TetsuService:RemoveTetsu(Context.Player, Option.Cost or 0) then
		return { Branch = "Refuses" }
	end
	return { Branch = Answer, Coin = "ToNpc" }
end

-- A hand on the hilt: the fearful remember it for a while, and answer what they are asked.
function Actions.HandOnHilt(Context: ActionContext): ActionResult?
	NpcMemoryService:SetFlag(Context.Npc, Context.Player, "Hilt", 120)
	return nil
end

-- Demanding answers. The fearful (or anyone the player just showed steel to) spill a secret they
-- haven't told, or a rumor; the rest refuse, and nobody likes being pushed.
function Actions.Demand(Context: ActionContext): ActionResult?
	local Npc = Context.Npc
	local Player = Context.Player
	local Nature = NpcTemperService:GetNature(Npc)
	local Fearful = Nature == "Coward" or Nature == "Timid" or Nature == "Meek" or Nature == "Gossip"
	local Steel = NpcMemoryService:HasFlag(Npc, Player, "Hilt")
	if GetRole(Npc) == "Guard" or Nature == "Brave" or Nature == "Proud" or not (Fearful or Steel) then
		return { Branch = "Refuses" }
	end

	NpcMemoryService:AddTrust(Npc, Player, DemandTrust)
	local Secret = NpcFactService:GetFact(Npc, "Secret")
	if Secret and NpcMemoryService:WasTold(Npc, Player, "FactSecret") == 0 and (Steel or Nature == "Coward") then
		NpcMemoryService:MarkTold(Npc, Player, "FactSecret")
		NpcMemoryService:SetFlag(Npc, Player, "Forced")
		return { Replies = Secret.Lines, Branch = "Talks" }
	end

	local Rumor, Values = NpcRumorService:Pick(Npc, Player)
	if not Rumor then
		return { Branch = "Refuses" }
	end
	Context.Session.Topic = { Rumor = Rumor, Hook = Rumor.Hook, Values = Values, Asked = {} }
	for Key, Value in Values do
		Context.Values[Key] = Value
	end
	return { Reply = Rumor.Text, Branch = "Talks" }
end

-- The player's answer to whoever the watch has them face; the case goes on by itself.
function Actions.Justice(Context: ActionContext): ActionResult?
	local Answer = Context.Option.Answer
	if not Answer then
		return { End = true }
	end

	local Reply, Values = NpcJusticeService:Answer(Context.Npc, Context.Player, Answer :: any)
	return { Reply = Reply, Values = Values, End = true }
end

function Actions.Gloat(Context: ActionContext): ActionResult?
	NpcJusticeService:Humiliate(Context.Npc, Context.Player, false)
	return { End = true }
end

function Actions.Humiliate(Context: ActionContext): ActionResult?
	NpcJusticeService:Humiliate(Context.Npc, Context.Player, true)
	return { End = true }
end

function Actions.SorryDowned(Context: ActionContext): ActionResult?
	NpcJusticeService:ApologizeDowned(Context.Npc, Context.Player)
	return { End = true }
end

-- Sets a flag the NPC holds about the player: "Name", or "Name@Seconds" for a while.
local function SetFlags(Npc: Model, Player: Player, Flags: { string }?)
	for _, Flag in Flags or {} do
		local Name, Seconds = Flag:match("^(.-)@(%d+)$")
		NpcMemoryService:SetFlag(Npc, Player, Name or Flag, if Seconds then tonumber(Seconds) else nil)
	end
end

-- One of the letters of that kind that someone like the NPC could get.
local function PickLetter(Kind: string, Npc: Model, Player: Player): ReceivedLetters.Letter?
	local Fitting: { ReceivedLetters.Letter } = {}
	for _, Letter in ReceivedLetters[Kind] or {} do
		if Fits(Letter.When, Npc, Player) then
			table.insert(Fitting, Letter)
		end
	end
	return if #Fitting > 0 then Fitting[Picker:NextInteger(1, #Fitting)] else nil
end

-- The NPC hands the player one of its letters, which says who it is for: that is how they learn its name.
function Actions.ReadLetter(Context: ActionContext): ActionResult?
	local Kinds: { string } = {}
	for Kind in Context.Option.Letters or {} do
		table.insert(Kinds, Kind)
	end
	local Kind = Kinds[Picker:NextInteger(1, #Kinds)]
	local Letter = PickLetter(Kind, Context.Npc, Context.Player)
	if not Letter then
		return { End = true }
	end

	local Values = table.clone(Context.Values)
	Values.Recipient = NpcChatterService:GetName(Context.Npc) or Context.Npc.Name
	local Parts = { Recipient = "To {Recipient}", Message = Letter.Message, Signature = Letter.Signature }
	Context.Session.Letter = NpcSpeechService:WriteLetter(Context.Npc, Context.Player, Parts, Values)
	Context.Session.LetterAsks = Letter.Asks
	NpcMemoryService:LearnName(Context.Npc, Context.Player)

	return { Next = (Context.Option.Letters :: any)[Kind] }
end

-- What the option does beyond words, once the NPC answered: flags, trust that counts in full, coin
-- and gifts.
local function ApplyEffects(Npc: Model, Player: Player, Option: Dialogue.Option, Reply: Picked?)
	if not NpcChatterService:IsMember(Npc) then
		return
	end

	for _, Flag in Option.Clears or {} do
		NpcMemoryService:ClearFlag(Npc, Player, Flag)
	end
	SetFlags(Npc, Player, Option.Sets)
	SetFlags(Npc, Player, Reply and Reply.Sets)

	-- An apology that calmed it down settles the matter, unless its answer asks for more.
	if Option.Mends and not (Reply and Reply.Next) and not IsUpset(Npc, Player) then
		NpcJusticeService:Forgive(Npc, Player)
	end

	if Option.Bond then
		NpcMemoryService:AddTrust(Npc, Player, Option.Bond)
	end
	if Option.Pay and Option.Pay > 0 then
		TetsuService:AddTetsu(Player, Option.Pay)
	end
	local Gift = Option.Give
	local Item = Gift and ItemService:CreateItem(Gift.Item, Gift.Count)
	if Item then
		InventoryService:GiveItemToPlayer(Player, Item)
	end
end

local function ApplyReaction(Npc: Model, Player: Player, Option: Dialogue.Option)
	if not NpcChatterService:IsMember(Npc) then
		return
	end

	if Option.Trust then
		NpcMemoryService:AddTrust(Npc, Player, Option.Trust, true)
	end
	if Option.Mood then
		NpcTemperService:AddMood(Npc, Player, Option.Mood)
	end
	if Option.Stress and Option.Stress > 0 then
		local Reason = (Option.Reason or "Insult") :: any
		NpcTemperService:Overhear(Npc, Player, Reason)
		NpcTemperService:Provoke(Npc, Player, Option.Stress, Reason)
	elseif Option.Stress then
		NpcTemperService:Soothe(Npc, Player, -Option.Stress)
	end
end

-- Where the talk goes after the reply: what the action decided, then the reply itself (a question
-- leads to its answers), then the option.
local function GetNext(Session: Session, Player: Player, Option: Dialogue.Option, Result: ActionResult?, Reply: Picked?): string?
	if Result and Result.End then
		return nil
	end

	local Npc = Session.Npc
	local Attitude = NpcTemperService:GetAttitude(Npc, Player)
	local Upset = Attitude == "Annoyed" or Attitude == "Angry"
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Unmet = not (Memory and Memory.Met)
	local Name = (Result and Result.Next)
		or (Reply and Reply.Next)
		or (if Upset and Option.NextWhenUpset then Option.NextWhenUpset elseif Unmet and Option.NextUnmet then Option.NextUnmet else Option.Next)
	if not Name or Name == "End" then
		return nil
	end
	return ResolveNode(Npc, Name)
end

-- A reply may open a case (a guard asking whether the player is wanted): the case takes the NPC over
-- and the talk moves to the case's node.
local function OpenCase(Session: Session, Player: Player, Reply: Picked?): string?
	if not Reply or not Reply.Opens or not NpcJusticeService:Open(Session.Npc, Player, Reply.Opens :: any) then
		return nil
	end

	Session.Engaged = false
	Session.Forced = true
	return NpcJusticeService:GetNode(Session.Npc, Player)
end

local function Finish(Player: Player, Session: Session)
	task.delay(EndDelay, function()
		if IsCurrent(Player, Session) then
			EndSession(Player, true)
		end
	end)
end

-- Asked to go fishing: only friends go, one trip at a time on the server (NpcFishingTripService). While
-- there is another one it finds an excuse, the same way it would any other day.
function Actions.GoFishing(Context: ActionContext): ActionResult
	local Npc, Player = Context.Npc, Context.Player
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	if Standing ~= "Friend" and Standing ~= "Confidant" then
		return { Branch = "NotYet" }
	elseif NpcMemoryService:HasFlag(Npc, Player, "FishedLately") then
		return { Branch = "Recent" }
	elseif not NpcFishingTripService:TryReserve(Npc, Player) then
		return { Branch = "Busy" }
	end
	return { Branch = "Accepts" }
end

-- Offered a ride back home from where it went (NpcRideHomeService).
function Actions.OfferRideHome(Context: ActionContext): ActionResult
	local Npc = Context.Npc
	local Answer = NpcRideHomeService:Ask(Npc, Context.Player)
	if Answer ~= "Yes" then
		return { Branch = Answer, Next = Context.Session.Node }
	end
	return { Branch = if NpcRideService:IsVisiting(Npc) then "Accepts" else "OnTheWay" }
end

-- The player won't take it home after all.
function Actions.LeaveCompanion(Context: ActionContext): ActionResult?
	NpcRideHomeService:Stop(Context.Npc, Context.Player)
	return nil
end

-- About the visit it is on, or comes from; without anything to tell, one of the option's replies.
function Actions.VisitTalk(Context: ActionContext): ActionResult
	return {
		Reply = NpcRideService:GetVisitLine(Context.Npc, Context.Option.Topic or "News"),
		Next = Context.Session.Node,
	}
end

-- What a reply's Then has the NPC and the player set out to do once the talk is over.
local Departures: { [string]: (Model, Player) -> () } = {
	GoesFishing = function(Npc: Model, Player: Player)
		NpcFishingTripService:Start(Npc, Player)
	end,
	StopsFishing = function(Npc: Model, Player: Player)
		NpcFishingTripService:Leave(Npc, Player)
	end,
	GoesHome = function(Npc: Model, Player: Player)
		NpcRideHomeService:Start(Npc, Player)
	end,
}

-- What the NPC answers: what the action decided, else the option's branch the action chose, else one
-- of its replies; then whether it is repeating itself.
local function GetReplies(Npc: Model, Player: Player, Option: Dialogue.Option, Result: ActionResult?): ({ string }, Picked?)
	if Result and Result.Replies and #Result.Replies > 0 then
		return Result.Replies, { Text = Result.Replies[1] }
	elseif Result and Result.Reply then
		return { Result.Reply }, { Text = Result.Reply }
	end

	local Branch = Result and Result.Branch and Option.Branches and Option.Branches[Result.Branch]
	local Reply, Repeated = PickLine(Branch or Option.Replies, Npc, Player, true)
	if not Reply then
		return { "..." }, nil
	end
	-- Only something it tells (not a "Go on" or a menu's opening) needs the reminder that it said so.
	local Telling = Repeated and Option.Action ~= nil and Option.Action ~= "Greet"
	local Text = if Telling then RepeatLeads[Picker:NextInteger(1, #RepeatLeads)] .. LocalizationService.Joint .. Reply.Text else Reply.Text
	local Lines = { Text }
	for _, Line in Reply.More or {} do
		table.insert(Lines, Line)
	end
	return Lines, Reply
end

local function GetBubbleSeconds(Text: string): number
	return math.clamp(BubbleSeconds.Min + #Text * BubblePerLetter, BubbleSeconds.Min, BubbleSeconds.Max)
end

-- A line of the talk that says the NPC's name tells it to the player.
local function HearName(Npc: Model, Player: Player, Line: string)
	if NpcChatterService:IsMember(Npc) and string.find(Line, NamePlaceholder, 1, true) then
		NpcMemoryService:LearnName(Npc, Player)
	end
end

-- Everyone in the talk, who speak one at a time.
local function GetGroup(Session: Session, Player: Player): { Model }
	local Group = { Session.Npc }
	if Player.Character then
		table.insert(Group, Player.Character)
	end
	if Session.Companion then
		table.insert(Group, Session.Companion)
	end
	return Group
end

-- Has the NPC say its reply, one bubble after the other; false if the talk ended meanwhile. What it
-- says on its own (Greeting) stops as soon as the player speaks.
local function SayReplies(Player: Player, Session: Session, Lines: { string }, Values: Values, Tone: string?, Greeting: boolean?): boolean
	local Npc = Session.Npc
	for Index, Line in Lines do
		if Index > 1 then
			task.wait(GetBubbleSeconds(Lines[Index - 1]))
			if not IsCurrent(Player, Session) or (Greeting and Session.Busy) then
				return false
			end
		end
		HearName(Npc, Player, Line)
		NpcSpeechService:Say(Npc, Line, LineRadius, nil, Tone, Values, GetGroup(Session, Player))
		if NpcChatterService:IsMember(Npc) then
			NpcMemoryService:Said(Npc, Player, Line)
		end
	end
	return true
end

local function IsChatNode(Npc: Model, Node: string): boolean
	return Node == ResolveNode(Npc, "Chat")
end

-- A question the NPC may ask the player about themselves now: one it never asked, and whose
-- answer nobody told it.
local function PickQuestion(Session: Session, Player: Player): Dialogue.Question?
	local Npc = Session.Npc
	local Role = GetRole(Npc)
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	if Session.Asked or Session.Forced or Session.Turns < 2 or IsUpset(Npc, Player)
		or Standing == "Disliked" or Standing == "Hated" then
		return nil
	end
	if Picker:NextNumber() > (if Role == "Guard" then GuardQuestionChance else QuestionChance) then
		return nil
	end

	local Memory = NpcMemoryService:Get(Npc, Player)
	for _, Question in Dialogue.Questions do
		local Known = NpcNewsService:GetClaim(Npc, Player, Question.Key)
		if not Memory.Answers[Question.Key] and not Known and (Question.Role == nil or Question.Role == Role) then
			return Question
		end
	end
	return nil
end

-- One hands coin over and the other takes it.
local function HandCoin(Giver: Model, Taker: Model)
	NpcSpeechService:Gesture(Giver, "GiveCoin", LineRadius)
	NpcSpeechService:Gesture(Taker, "GetCoin", LineRadius)
end

-- Has the player say the option and the NPC answer it; returns what comes next, or nil once the
-- conversation is over.
local function Choose(Player: Player, Session: Session, Option: Dialogue.Option): ChoiceResult?
	local Npc = Session.Npc
	local Character = Player.Character :: Model
	local Values = BuildValues(Session, Player)
	local Spend = GetSpend(Player, Option)
	if Spend and not TetsuService:RemoveTetsu(Player, Spend) then
		local Name, Title = GetHeader(Npc, Player)
		return { Name = Name, Title = Title, Options = GetOptions(Session, Player) }
	end
	local Action = Option.Action and Actions[Option.Action]
	local Result = if Action
		then Action({ Player = Player, Session = Session, Npc = Npc, Values = Values, Option = Option })
		else nil
	if Result and Result.Values then
		for Key, Value in Result.Values do
			Values[Key] = Value
		end
	end

	local PlayerPick = PickPlayerLine(Option.Player, Npc, Player)
	local PlayerLine = (Result and Result.PlayerLine) or (PlayerPick and PlayerPick.Text)
	if PlayerLine then
		HearName(Npc, Player, PlayerLine)
		-- The line's own stage direction, if it has one, takes over from the option's gesture.
		if Option.Gesture then
			NpcSpeechService:Gesture(Character, Option.Gesture, LineRadius)
		end
		NpcSpeechService:Say(Character, PlayerLine, LineRadius, nil, "Player", Values, GetGroup(Session, Player))
	end
	local Coin = Result and Result.Coin
	if Option.Spend or Coin == "ToNpc" then
		HandCoin(Character, Npc)
	end
	-- The NPC lets the player finish.
	NpcSpeechService:WaitTurn(GetGroup(Session, Player))
	if not IsCurrent(Player, Session) then
		return nil
	end

	ApplyReaction(Npc, Player, Option)
	-- Pushed too far, the NPC stops talking and acts; NpcTemperService has already taken it over.
	local Ending = Result ~= nil and Result.End == true
	if not IsCurrent(Player, Session) or (not Session.Forced and not Ending and NpcTemperService:IsActing(Npc)) then
		return nil
	end

	-- Another player lying there can't answer. An NPC that spoke a moment ago finishes first.
	local Reply: Picked? = nil
	if GetRole(Npc) ~= "Player" then
		NpcSpeechService:WaitTurn(GetGroup(Session, Player))
		if not IsCurrent(Player, Session) then
			return nil
		end
		local Lines, Picked = GetReplies(Npc, Player, Option, Result)
		Reply = Picked
		for _, Line in Result and Result.After or {} do
			table.insert(Lines, Line)
		end
		local Tone = if Reply and Reply.Then then ReplyTones[Reply.Then] else nil
		if not SayReplies(Player, Session, Lines, Values, Tone) then
			return nil
		end
	end
	ApplyEffects(Npc, Player, Option, Reply)
	if Option.Pay or Coin == "ToPlayer" then
		HandCoin(Npc, Character)
	end

	-- The NPC is done talking and goes off to do something about the player; leaving the talk lets the
	-- player's focus go.
	if Reply and Reply.Then == "Threatened" then
		task.wait(ThenDelay)
		if IsCurrent(Player, Session) then
			EndSession(Player, true)
			NpcTemperService:Threatened(Npc, Player)
		end
		return nil
	end

	-- A duel agreed on: the talk is over, and the ronin waits for the player to draw.
	if Reply and Reply.Then == "Duel" then
		task.wait(ThenDelay)
		if IsCurrent(Player, Session) then
			EndSession(Player, true)
			NpcRoninService:Challenge(Npc, Player, nil, false)
		end
		return nil
	end

	-- Words are over: the ronin draws first, once it has said its piece.
	if Reply and Reply.Then == "Attacks" then
		task.wait(NpcSpeechService:GetWriteWait({ Npc }) + ThenDelay)
		if IsCurrent(Player, Session) then
			EndSession(Player, true)
			NpcRoninService:Attack(Npc, Player)
		end
		return nil
	end

	-- The ronin camped by the village gives in, and goes.
	if Reply and Reply.Then == "Leaves" then
		task.wait(NpcSpeechService:GetWriteWait({ Npc }) + ThenDelay)
		if IsCurrent(Player, Session) then
			EndSession(Player, true)
			task.spawn(RoninCampService.GiveWay, RoninCampService, Npc)
		end
		return nil
	end

	-- Off somewhere together, or home from there.
	local Departure = if Reply and Reply.Then then Departures[Reply.Then] else nil
	if Departure then
		task.wait(NpcSpeechService:GetWriteWait({ Npc }) + ThenDelay)
		if IsCurrent(Player, Session) then
			EndSession(Player, true)
			task.spawn(Departure, Npc, Player)
		end
		return nil
	end

	-- "Try it": drawing a blade on the NPC now is taken up as a duel (NpcTemperService).
	if Reply and Reply.Then == "Dare" then
		NpcTemperService:Dare(Npc, Player)
	end

	if Option.Once and NpcChatterService:IsMember(Npc) then
		NpcMemoryService:MarkTold(Npc, Player, Option.Once)
	end

	Session.Turns += 1
	if NpcChatterService:IsMember(Npc) then
		NpcMemoryService:AddExchange(Npc, Player)
	end
	local Next = OpenCase(Session, Player, Reply) or GetNext(Session, Player, Option, Result, Reply)
	if not Next then
		Finish(Player, Session)
		return nil
	end

	-- The player may answer once the reply is written.
	task.wait(NpcSpeechService:GetWriteWait({ Npc }))
	if not IsCurrent(Player, Session) then
		return nil
	end

	-- Enough small talk: the NPC has things to do.
	if Session.Turns >= MaxTurns and not Session.Forced and not SceneNodes[Next] then
		NpcSpeechService:WaitTurn({ Npc })
		NpcSpeechService:SayLine(Npc, (GetRole(Npc) or "Villager") .. "WrapUp", Values, GetGroup(Session, Player))
		Finish(Player, Session)
		return nil
	end

	-- Back to small talk, the NPC may ask the player something about themselves.
	local Question = if IsChatNode(Npc, Next) then PickQuestion(Session, Player) else nil
	local Asked = Question and PickLine(Question.Ask, Npc, Player)
	if Question and Asked then
		Session.Asked = true
		NpcSpeechService:WaitTurn({ Npc })
		if not IsCurrent(Player, Session) then
			return nil
		end
		NpcSpeechService:Say(Npc, Asked.Text, LineRadius, nil, nil, BuildValues(Session, Player), GetGroup(Session, Player))
		task.wait(NpcSpeechService:GetWriteWait({ Npc }))
		if not IsCurrent(Player, Session) then
			return nil
		end
		Next = ResolveNode(Npc, Question.Node) or Next
	end

	SetNode(Session, Next)
	local Name, Title = GetHeader(Npc, Player)
	return {
		Name = Name,
		Title = Title,
		Options = GetOptions(Session, Player),
		Letter = if Option.Action == "ReadLetter" then Session.Letter else nil,
	}
end

-- Opening a menu, paging it, going back or reading a letter again: nothing is said and it costs no turn.
local function Browse(Player: Player, Session: Session, Id: string): ChoiceResult
	local Letter: LetterInfo? = nil
	if Id == MoreId then
		Session.Page += 1
	else
		local Option = Dialogue.Options[Id]
		Letter = if Option.Rereads then Session.Letter else nil
		local Next = if IsUpset(Session.Npc, Player) and Option.NextWhenUpset then Option.NextWhenUpset else Option.Next
		local Node = Next and ResolveNode(Session.Npc, Next)
		if Node then
			SetNode(Session, Node)
		end
	end

	local Name, Title = GetHeader(Session.Npc, Player)
	return { Name = Name, Title = Title, Options = GetOptions(Session, Player), Letter = Letter }
end

local function MakeFocusInfo(Session: Session, Player: Player): FocusInfo
	local Name, Title = GetHeader(Session.Npc, Player)
	return {
		Name = Name,
		Title = Title,
		Options = if Session.Busy then {} else GetOptions(Session, Player),
		Busy = Session.Busy,
	}
end

-- What the conversation with Target starts with, and whether it was set from outside.
local function GetStart(Target: Model, Player: Player): (string?, boolean, boolean)
	if Target:GetAttribute("Downed") then
		return ResolveNode(Target, "Downed"), true, true
	end

	local Forced = NpcJusticeService:GetNode(Target, Player)
	if Forced then
		return ResolveNode(Target, Forced), true, false
	end

	-- One the player was sent to drive off, however it feels about them.
	if RoninCampService:IsWaitingFor(Target, Player) then
		return CampNode, false, false
	end

	local Trip = NpcFishingTripService:GetNode(Target, Player) or NpcRideHomeService:GetNode(Target, Player)
		or NpcRideService:GetNode(Target, Player)
	if Trip then
		return ResolveNode(Target, Trip), false, false
	end

	-- An NPC already upset with the player has no small talk for them: it is tense from the start.
	local Attitude = NpcTemperService:GetAttitude(Target, Player)
	if Attitude == "Annoyed" or Attitude == "Angry" then
		return ResolveNode(Target, "Tense"), false, false
	end
	-- Away from the village it talks about where it is, not about the street it lives on.
	return ResolveNode(Target, NpcRideService:GetHomeNode(Target) or Dialogue.Start), false, false
end

type Interruption = "Welcome" | "Polite" | "Annoyed" | "Curious" | "Hushed" | "Cold" | "Guards"

-- How two NPCs chatting take the player walking up to them, from how they feel about the player.
local function PickInterruption(Npc: Model, Partner: Model, Player: Player): Interruption
	local Character = Player.Character
	local Standing = NpcMemoryService:GetStanding(Npc, Player)
	local Attitude = NpcTemperService:GetAttitude(Npc, Player)
	if Character and Character:GetAttribute("Bounted") or Standing == "Hated" then
		return "Hushed"
	elseif Standing == "Disliked" or Attitude == "Annoyed" or Attitude == "Angry" then
		return "Cold"
	elseif GetRole(Npc) == "Guard" and GetRole(Partner) == "Guard" then
		return "Guards"
	elseif Standing == "Friend" or Standing == "Confidant" then
		return "Welcome"
	elseif NpcTemperService:GetTemper(Npc) == "Hothead" then
		return "Annoyed"
	end

	local Roll = Picker:NextNumber()
	return if Roll < 0.4 then "Polite" elseif Roll < 0.7 then "Curious" else "Annoyed"
end

-- Whether the partner stays to listen, then what each of them says.
local InterruptionLines: { [Interruption]: { Stays: boolean, Npc: string, Partner: string } } = {
	Welcome = { Stays = true, Npc = "InterruptWelcome", Partner = "InterruptWelcomePartner" },
	Polite = { Stays = false, Npc = "InterruptPolite", Partner = "InterruptPartnerLeaves" },
	Curious = { Stays = true, Npc = "InterruptCurious", Partner = "InterruptCuriousPartner" },
	Annoyed = { Stays = true, Npc = "InterruptAnnoyed", Partner = "InterruptAnnoyedPartner" },
	Hushed = { Stays = false, Npc = "InterruptHushed", Partner = "InterruptPartnerNervous" },
	Cold = { Stays = false, Npc = "InterruptCold", Partner = "InterruptPartnerLeaves" },
	Guards = { Stays = true, Npc = "InterruptGuard", Partner = "InterruptGuardPartner" },
}

-- The player walked up on two NPCs chatting: their talk stops and each reacts. One who stays turns to
-- the player and joins the group.
local function Interrupt(Session: Session, Player: Player, Partner: Model)
	local Npc = Session.Npc
	local Character = Player.Character :: Model
	local Kind = PickInterruption(Npc, Partner, Player)
	local Lines = InterruptionLines[Kind]
	local Values = { P = Player.DisplayName, N = NpcChatterService:GetName(Npc) or "friend" }

	if Lines.Stays and NpcChatterService:Engage(Partner, Character) then
		Session.Companion = Partner
	end
	if Kind == "Annoyed" then
		NpcTemperService:Provoke(Npc, Player, InterruptStress, "Insult")
	end

	local Group = { Npc, Partner, Character }
	NpcSpeechService:SayLine(Npc, Lines.Npc, Values, Group)
	task.spawn(function()
		NpcSpeechService:WaitTurn(Group)
		-- By then the player may be the one talking.
		if not Session.Busy and Partner:IsDescendantOf(workspace) and not Partner:GetAttribute("Died") then
			NpcSpeechService:SayLine(Partner, Lines.Partner, Values, Group)
		end
	end)
end

-- What the NPC opens with as the player walks up: that it caught them in a lie, what it knows they
-- did in the village lately, or what the village thinks of them. Often nothing.
-- Something the NPC starts on its own (Dialogue.Openers): what it says, and the node the talk opens on.
local function PickOpener(Session: Session, Player: Player): ({ string }?, string?)
	local Npc = Session.Npc
	-- It has to place the player first; greeting it does that (Actions.Greet).
	if NpcMemoryService:GetRecall(Npc, Player) == "Vague" then
		return nil, nil
	end
	if NpcMemoryService:HasFlag(Npc, Player, "Opened") or Picker:NextNumber() > OpenerChance then
		return nil, nil
	end

	local Fitting: { Dialogue.Opener } = {}
	for _, Opener in Dialogue.Openers do
		local Fresh = NpcMemoryService:WasTold(Npc, Player, "Opener" .. Opener.Id) == 0
		if Fresh and Fits(Opener.When, Npc, Player) and ResolveNode(Npc, Opener.Node) then
			table.insert(Fitting, Opener)
		end
	end
	local Opener = if #Fitting > 0 then Fitting[Picker:NextInteger(1, #Fitting)] else nil
	if not Opener or Picker:NextNumber() > (Opener.Chance or 1) then
		return nil, nil
	end
	local Line = PickLine(Opener.Lines, Npc, Player)
	if not Line then
		return nil, nil
	end

	NpcMemoryService:MarkTold(Npc, Player, "Opener" .. Opener.Id)
	NpcMemoryService:SetFlag(Npc, Player, "Opened", OpenerSeconds)
	SetFlags(Npc, Player, Line.Sets)
	local Lines = { Line.Text }
	for _, More in Line.More or {} do
		table.insert(Lines, More)
	end
	return Lines, Opener.Node
end

-- What the NPC opens with: calling out a lie, bringing up what the player did or what the village
-- thinks of them, or starting something of its own. The third value is what it brought up, for the
-- player to answer; the fourth the node an opener starts the talk on.
local function PickGreeting(Session: Session, Player: Player): ({ string }?, Values?, string?, string?, { string }?)
	local Npc = Session.Npc
	if Session.Node == CampNode then
		local Line = PickLine(Dialogue.Greetings.Camp, Npc, Player, true)
		return if Line then { Line.Text } else nil, nil, nil, nil, nil
	end
	if not NpcChatterService:IsMember(Npc) or Session.Forced or IsUpset(Npc, Player) then
		return nil, nil, nil, nil, nil
	end

	if NpcNewsService:IsLying(Npc, Player) and not NpcMemoryService:HasFlag(Npc, Player, "LieNoticed") then
		NpcMemoryService:SetFlag(Npc, Player, "LieNoticed")
		NpcMemoryService:AddTrust(Npc, Player, LieTrust)
		local Line = PickLine(Dialogue.Greetings.Lie, Npc, Player)
		if Line and NpcRumorService:TryBringUp(Player, "Lie", LieGreetChance) then
			return { Line.Text }, nil, "Lie", nil, nil
		end
	end

	local Text, Extra, Kind, Answers = NpcRumorService:GetGreeting(Npc, Player)
	if Text then
		return { Text }, Extra, Kind, nil, Answers
	end
	local Lines, Node = PickOpener(Session, Player)
	return Lines, nil, nil, Node, nil
end

-- The NPC the player owes a favor asks how it went as soon as they come back; the answers to it open the
-- talk. Nothing while it is upset with them, or when it asked a moment ago and nothing changed.
local function PickFavorCheck(Session: Session, Player: Player): (string?, Values?)
	local Npc = Session.Npc
	local State = GetFavorState(Npc, Player)
	if State == "None" or Session.Forced or IsUpset(Npc, Player) then
		return nil, nil
	end
	if (State == "Active" or State == "Task") and NpcMemoryService:HasFlag(Npc, Player, FavorCheckedFlag) then
		return nil, nil
	end

	local Check = NpcFavorService:Check(Npc, Player)
	if Check then
		return Check.Text, Check.Values
	end
	local Line = PickLine(Dialogue.Greetings.ErrandCheck, Npc, Player)
	return if Line then Line.Text else nil, nil
end

local function Greet(Session: Session, Player: Player, Lines: { string }, Extra: Values?)
	task.wait(0.35)
	if not IsCurrent(Player, Session) or Session.Busy then
		return
	end
	local Values = BuildValues(Session, Player)
	for Key, Value in Extra or {} do
		Values[Key] = Value
	end
	SayReplies(Player, Session, Lines, Values, nil, true)
end

function NpcSocialService.Client:Focus(Player: Player, Target: Model?): FocusInfo?
	if typeof(Target) ~= "Instance" or not Target:IsA("Model") then
		return nil
	end
	if RoninService:IsTraveling(Target) then
		EndSession(Player, false)
		return RoninService:Focus(Player, Target)
	end
	if not CanTalk(Player, Target) then
		return nil
	end

	local Start, Forced, Downed = GetStart(Target, Player)
	local Existing = Sessions[Player]
	if Existing and Existing.Npc == Target and Existing.Downed == Downed then
		Existing.Paused = nil
		-- Someone took the talk somewhere else since (the guard now asks for the player's side).
		if Forced and not Downed and Start and Existing.Node ~= Start and not Existing.Busy then
			SetNode(Existing, Start)
			Existing.Forced = true
		end
		NpcTemperService:SetFocused(Player, Target)
		return MakeFocusInfo(Existing, Player)
	end

	-- Turning to someone else in the group keeps the one before in it.
	local Previous = if Existing and Existing.Companion == Target then Existing.Npc else nil
	if Existing then
		EndSession(Player, false)
	end
	if not Start then
		return nil
	end
	local Partner = NpcChatterService:GetPartner(Target)

	-- Being singled out stops the NPC where it is, turned to the player. One the watch holds is
	-- already turned to them, and one on the ground goes nowhere.
	local Character = Player.Character :: Model
	local Engaged = not Forced and NpcChatterService:Engage(Target, Character)
	local Session: Session = {
		Npc = Target,
		Node = Start,
		Engaged = Engaged,
		Busy = false,
		Paused = nil,
		Offer = nil,
		Turns = 0,
		Forced = Forced,
		Downed = Downed,
		Companion = nil,
		Page = 1,
		Topic = nil,
		Rumors = 0,
		Asked = false,
		Neighbor = GetNeighbor(Target),
	}
	Sessions[Player] = Session
	NpcTemperService:SetFocused(Player, Target)
	if not Forced then
		NpcMemoryService:BeginTalk(Target, Player)
	end

	TalkStartedEvent:Fire(Target, Player)
	local Welcome = NodeGreetings[Start] and PickLine(NodeGreetings[Start], Target, Player, true)
	if Welcome then
		task.spawn(Greet, Session, Player, { Welcome.Text })
		return MakeFocusInfo(Session, Player)
	end

	local FavorCheck, FavorValues = nil, nil
	if Engaged then
		FavorCheck, FavorValues = PickFavorCheck(Session, Player)
	end

	if FavorCheck then
		if Previous and NpcChatterService:Engage(Previous, Character) then
			Session.Companion = Previous
		end
		SetNode(Session, FavorCheckNode)
		task.spawn(Greet, Session, Player, { FavorCheck }, FavorValues)
	elseif Previous and NpcChatterService:Engage(Previous, Character) then
		Session.Companion = Previous
	elseif Engaged and Partner then
		Interrupt(Session, Player, Partner)
	elseif Engaged and NpcMemoryService:HasFlag(Target, Player, "HelpRequest") then
		NpcMemoryService:ClearFlag(Target, Player, "HelpRequest")
		SetNode(Session, "HelpRequest")
	elseif Engaged then
		-- Decided now, so the player's first buttons can already answer it.
		local Lines, Extra, Kind, Node, Answers = PickGreeting(Session, Player)
		if Lines then
			if OpenReaction(Session, Player, Kind, Extra, Answers) then
				SetNode(Session, ResolveNode(Target, ReactNode) or Session.Node)
			elseif Node then
				SetNode(Session, ResolveNode(Target, Node) or Session.Node)
			end
			task.spawn(Greet, Session, Player, Lines, Extra)
		end
	end

	return MakeFocusInfo(Session, Player)
end

function NpcSocialService.Client:Unfocus(Player: Player)
	RoninService:LeaveTalk(Player)
	EndSession(Player, false)
end

-- The player let go of the NPC: the NPC waits a little in case they come back to it.
function NpcSocialService.Client:Pause(Player: Player)
	RoninService:LeaveTalk(Player)
	local Session = Sessions[Player]
	if not Session or Session.Paused then
		return
	end

	local Token = os.clock()
	Session.Paused = Token
	NpcTemperService:SetFocused(Player, nil)
	task.delay(ResumeSeconds, function()
		if Sessions[Player] == Session and Session.Paused == Token then
			EndSession(Player, true)
		end
	end)
end

function NpcSocialService.Client:Choose(Player: Player, Target: Model?, Id: string?): ChoiceResult?
	if typeof(Target) == "Instance" and Target:IsA("Model") and typeof(Id) == "string" and RoninService:IsTraveling(Target) then
		return RoninService:Answer(Player, Target, Id)
	end

	local Session = Sessions[Player]
	if not Session or Session.Npc ~= Target or Session.Busy or Session.Paused or typeof(Id) ~= "string" then
		return nil
	end
	local StillDown = Session.Npc:GetAttribute("Downed") == true
	if not CanTalk(Player, Session.Npc) or StillDown ~= Session.Downed or not IsOffered(Session, Player, Id) then
		EndSession(Player, true)
		return nil
	end

	-- Opening a menu or turning its page says nothing.
	local Option = Dialogue.Options[Id]
	if Id == MoreId or (Option and (Option.Menu or Option.Rereads)) then
		return Browse(Player, Session, Id)
	end

	-- The NPC stops for the talk, unless something else already holds it turned to the player.
	local Character = Player.Character :: Model
	local Held = Session.Forced or NpcChatterService:GetFocus(Session.Npc) == Character
	if not Session.Engaged and not Held then
		if not NpcChatterService:Engage(Session.Npc, Character) then
			EndSession(Player, true)
			return nil
		end
		Session.Engaged = true
	end
	NpcTemperService:SetTalking(Player, Session.Npc)

	Session.Busy = true
	local Result = Choose(Player, Session, Option)
	Session.Busy = false

	return Result
end

-- The player put down the letter the NPC gave them: it asks what the letter says, once.
function NpcSocialService.Client:PutDownLetter(Player: Player)
	local Session = Sessions[Player]
	local Asks = Session and Session.LetterAsks
	if not Session or not Asks or Session.Busy then
		return
	end

	Session.LetterAsks = nil
	local Ask = Asks[Picker:NextInteger(1, #Asks)]
	NpcSpeechService:Say(Session.Npc, Ask, LineRadius, nil, nil, BuildValues(Session, Player), GetGroup(Session, Player))
end

-- Who the player is talking to, and the NPC standing in on the talk.
function NpcSocialService:GetTalk(Player: Player): (Model?, Model?)
	local Session = Sessions[Player]
	if not Session then
		return nil, nil
	end
	return Session.Npc, Session.Companion
end

-- Whether any player is talking to the NPC.
function NpcSocialService:IsTalkedTo(Npc: Model): boolean
	for _, Session in Sessions do
		if Session.Npc == Npc or Session.Companion == Npc then
			return true
		end
	end
	return false
end

-- Whether the NPC hasn't just asked the player for a favor, and the player does none for anyone and
-- hasn't done enough of them lately.
function NpcSocialService:CanAskFavor(Npc: Model, Player: Player): boolean
	local Memory = NpcMemoryService:Peek(Npc, Player)
	return GetFavorState(Npc, Player) == "None" and not IsCarryingFavor(Player) and not NpcRewardLimitService:IsReached(Player)
		and (Memory == nil or os.clock() - Memory.LastFavorAsk >= FavorAskCooldown)
end

-- The NPC came to the player for help: for that many Seconds, talking to it is about that.
function NpcSocialService:AskForHelp(Player: Player, Npc: Model, Seconds: number)
	NpcMemoryService:SetFlag(Npc, Player, "HelpRequest", Seconds)
	NpcSocialService:Summon(Player, Npc)
end

-- Points the player at someone who waits for them to talk.
function NpcSocialService:Summon(Player: Player, Npc: Model)
	NpcSocialService.Client.Summoned:Fire(Player, Npc)
end

-- Closes the talk with the NPC on the player's screen, for talks run elsewhere (RoninService).
function NpcSocialService:Dismiss(Player: Player, Npc: Model)
	NpcSocialService.Client.Ended:Fire(Player, Npc)
end

-- Ends the player's talk, telling their client.
function NpcSocialService:EndTalk(Player: Player)
	EndSession(Player, true)
end

function NpcSocialService.KnitInit()
	ReputationService = Knit.GetService("ReputationService")
	LayerService = Knit.GetService("LayerService")
	LocalizationService = Knit.GetService("LocalizationService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcFactService = Knit.GetService("NpcFactService")
	NpcFavorService = Knit.GetService("NpcFavorService")
	NpcFishingTripService = Knit.GetService("NpcFishingTripService")
	NpcRideHomeService = Knit.GetService("NpcRideHomeService")
	NpcRideService = Knit.GetService("NpcRideService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	QuestService = Knit.GetService("QuestService")
	NpcRewardLimitService = Knit.GetService("NpcRewardLimitService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcNewsService = Knit.GetService("NpcNewsService")
	NpcRoninService = Knit.GetService("NpcRoninService")
	RoninCampService = Knit.GetService("RoninCampService")
	RoninService = Knit.GetService("RoninService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	TetsuService = Knit.GetService("TetsuService")
	VillageStandingService = Knit.GetService("VillageStandingService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
end

function NpcSocialService.KnitStart()
	NpcFavorService.Completed:Connect(function(Npc: Model, Player: Player, Kind: string)
		Rewarded(Npc, Player)
		-- Paid on the road, without a talk that shows it.
		if Kind == "Ride" and Player.Character then
			HandCoin(Npc, Player.Character)
		end
	end)

	NpcMemoryService.ErrandLost:Connect(function(Player: Player)
		ClearErrand(Player, false)
	end)
	-- Whatever took the NPC away (an alarm, a fight, its patience running out) ends the talk.
	NpcChatterService:OnLeave(function(Npc: Model)
		for Player, Session in Sessions do
			if Session.Npc == Npc then
				Session.Engaged = false
				EndSession(Player, true)
			end
		end
	end)

	NpcJusticeService:OnSummon(function(Player: Player, Npc: Model)
		NpcSocialService.Client.Summoned:Fire(Player, Npc)
	end)
	-- The watch moved on (a chase, a walk): the talk it had going ends.
	NpcJusticeService:OnRelease(function(Player: Player, Npc: Model)
		local Session = Sessions[Player]
		if Session and Session.Npc == Npc and Session.Forced and not Session.Busy then
			EndSession(Player, true)
		end
	end)

	Players.PlayerRemoving:Connect(function(Player: Player)
		EndSession(Player, false)
		ErrandTargets[Player] = nil
		NpcMemoryService:DropErrands(Player)
	end)
end

return NpcSocialService
