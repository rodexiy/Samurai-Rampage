local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Compass = require(ReplicatedStorage.Shared.Utils.Compass)
local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- Talking to village NPCs. An unarmed player focuses on an NPC (holding the block input), which stops
-- it and turns it to the player, and gets the options of the dialogue in Dialogue; each choice is said
-- out loud by both. Letting go only pauses the talk: focusing on the same NPC again soon after picks
-- it up where it was. What the NPC answers depends on who it is, the moment, how it feels right now
-- (NpcTemperService) and what it remembers of the player (NpcMemoryService); what the player can say
-- next follows from what the NPC just said. A guard or an NPC the watch has the player face
-- (NpcJusticeService) has its own conversation, and so does anyone lying beaten on the ground.
-- Every conversation ends: some choices end it, and an NPC wraps up a talk that goes on too long.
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
export type ChoiceResult = { Name: string, Title: string, Options: { OptionInfo } }

type Values = { [string]: string }

-- An errand the NPC proposed and the player has not answered yet.
type Offer = { Target: Model, Message: number }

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
}

-- What an action changes in the exchange; anything left out is done as Dialogue says.
type ActionResult = { PlayerLine: string?, Reply: string?, Next: string?, End: boolean? }
type ActionContext = { Player: Player, Session: Session, Npc: Model, Values: Values, Option: Dialogue.Option }
type Picked = { Text: string, Next: string?, Opens: string?, Then: string? }

local FocusRange = 18
local LineRadius = 50
local ReplyDelay = 1
local AfterReplyDelay = 1.6
-- How long an NPC that ends the talk to act (a reply with Then) lingers on its line first.
local ThenDelay = 0.8
local EndDelay = 2
local MaxOptions = 4
local MaxTurns = 10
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
-- Conditions that make a line or option specific; such lines win over generic ones.
local SpecificKeys = { "Job", "Wanted", "Heard", "Hurt", "Beaten", "Case", "Nature" }

local Sessions: { [Player]: Session } = {}
local Picker = Random.new()

local LayerService
local NpcChatterService
local NpcJusticeService
local NpcMemoryService
local NpcSpeechService
local NpcTemperService
local ReputationService

local function IsUnarmed(Character: Model): boolean
	return not Character:GetAttribute("WeaponEquipped") and not Character:GetAttribute("BowEquipped")
		and Character:FindFirstChildWhichIsA("Tool") == nil
end

-- "Villager" or "Guard" for village NPCs, "Player" for another player, "Fighter" for anyone else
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
-- there; anyone else only by someone unarmed.
local function CanTalk(Player: Player, Target: Model): boolean
	local Character = Player.Character
	local Downed = Target:GetAttribute("Downed") == true
	if not Character or Character == Target or Character:GetAttribute("Died") or not (Downed or IsUnarmed(Character))
		or not Target:IsDescendantOf(workspace) or Target:GetAttribute("Died") or not LayerService:CanSee(Target, Character)
		or (Target:GetPivot().Position - Character:GetPivot().Position).Magnitude > FocusRange then
		return false
	end

	if Target:GetAttribute("Downed") then
		return GetRole(Target) ~= nil
	end
	if not NpcChatterService:IsMember(Target) or Target:GetAttribute("InCombat") then
		return false
	end

	return not NpcTemperService:IsActing(Target) or NpcJusticeService:GetNode(Target, Player) ~= nil
end

local function GetFavorState(Npc: Model, Player: Player): string
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Favor = Memory and Memory.Favor
	return if Favor then Favor.State else "None"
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

local function Fits(When: Dialogue.Condition?, Npc: Model, Player: Player): boolean
	if not When then
		return true
	end

	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Character = Player.Character
	local Wanted = Character ~= nil and Character:GetAttribute("Bounted") == true
	if not Lists(When.Role, GetRole(Npc) or "Villager")
		or not Lists(When.Job, NpcChatterService:GetJob(Npc) or "")
		or not Lists(When.Attitude, NpcTemperService:GetAttitude(Npc, Player))
		or not Lists(When.Standing, NpcMemoryService:GetStanding(Npc, Player))
		or not Lists(When.Favor, GetFavorState(Npc, Player))
		or not Lists(When.Case, NpcJusticeService:GetKind(Player) or "None")
		or not Lists(When.Prompt, NpcJusticeService:GetPrompt(Player) or "None")
		or not Lists(When.Nature, NpcTemperService:GetNature(Npc) or "None") then
		return false
	end
	if (When.Met ~= nil and When.Met ~= (Memory ~= nil and Memory.Met))
		or (When.Hurt ~= nil and When.Hurt ~= (Memory ~= nil and Memory.Hurt > 0))
		or (When.Heard ~= nil and When.Heard ~= GetHeard(Npc, Player))
		or (When.Carrying ~= nil and When.Carrying ~= IsCarrying(Npc, Player))
		or (When.Beaten ~= nil and When.Beaten ~= (NpcJusticeService:GetDownedBy(Npc) == Player))
		or (When.Wanted ~= nil and When.Wanted ~= Wanted) then
		return false
	end

	return NpcSpeechService:Fits(When :: any, NpcSpeechService:GetContext())
end

local function GetEntry(Entry: Dialogue.Entry): (Picked, Dialogue.Condition?)
	if typeof(Entry) == "string" then
		return { Text = Entry }, nil
	end
	return { Text = Entry.Text, Next = Entry.Next, Opens = Entry.Opens, Then = Entry.Then }, Entry.When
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

-- One of the entries that fit, preferring those written for this exact case over generic ones.
local function PickLine(Entries: { Dialogue.Entry }, Npc: Model, Player: Player): Picked?
	local Specific: { Picked } = {}
	local Generic: { Picked } = {}
	for _, Entry in Entries do
		local Picked, When = GetEntry(Entry)
		if Fits(When, Npc, Player) then
			table.insert(if IsSpecific(When) then Specific else Generic, Picked)
		end
	end

	local Pool = if #Specific > 0 then Specific else Generic
	return if #Pool > 0 then Pool[Picker:NextInteger(1, #Pool)] else nil
end

local function AddErrandValues(Values: Values, Npc: Model, Target: Model)
	Values.T = NpcChatterService:GetName(Target) or "him"
	Values["T.Job"] = NpcChatterService:GetJob(Target) or "villager"
	Values.Direction = Compass.GetDirection(Npc:GetPivot().Position, Target:GetPivot().Position)
end

-- Everything a line of this conversation may mention.
local function BuildValues(Session: Session, Player: Player): Values
	local Npc = Session.Npc
	local Values = NpcChatterService:GetValues(Npc)
	Values.P = Player.DisplayName

	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Favor = Memory and Memory.Favor
	if Favor then
		Values.T = Favor.TargetName
		Values["T.Job"] = Favor.TargetJob
		if Favor.Target.Parent then
			Values.Direction = Compass.GetDirection(Npc:GetPivot().Position, Favor.Target:GetPivot().Position)
		end
	end

	local Giver = next(NpcMemoryService:GetErrandsTo(Npc, Player))
	if Giver then
		Values.Giver = NpcChatterService:GetName(Giver) or "a friend"
	end

	return Values
end

local function ResolveNode(Npc: Model, Name: string): string?
	local Role = GetRole(Npc) or "Villager"
	if Dialogue.Nodes[Role .. Name] then
		return Role .. Name
	end
	return if Dialogue.Nodes[Name] then Name else nil
end

-- The options of the node that fit, at most one per button. The last one that fits is a way out of
-- the conversation (Goodbye, Back...) and is always kept.
local function GetOptions(Session: Session, Player: Player): { OptionInfo }
	local Values = BuildValues(Session, Player)
	local Fitting: { string } = {}
	for _, Id in Dialogue.Nodes[Session.Node] or {} do
		local Option = Dialogue.Options[Id]
		if Option and Fits(Option.Show, Session.Npc, Player) then
			table.insert(Fitting, Id)
		end
	end
	if #Fitting > MaxOptions then
		local Last = Fitting[#Fitting]
		Fitting = table.move(Fitting, 1, MaxOptions - 1, 1, {})
		table.insert(Fitting, Last)
	end

	local Options: { OptionInfo } = {}
	for _, Id in Fitting do
		table.insert(Options, { Id = Id, Label = NpcSpeechService:Fill(Session.Npc, Dialogue.Options[Id].Label, Values) })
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

local function Capitalize(Text: string): string
	return Text:sub(1, 1):upper() .. Text:sub(2)
end

-- How the player knows who they talk to: a villager by name and trade once introduced, by what it
-- looks like before; another player by name.
local function GetHeader(Npc: Model, Player: Player): (string, string)
	local Role = GetRole(Npc) or "Villager"
	local Other = Players:GetPlayerFromCharacter(Npc)
	if Other then
		return Other.DisplayName, ""
	elseif Role == "Fighter" then
		return Npc.Name, ""
	end

	local Memory = NpcMemoryService:Peek(Npc, Player)
	if not (Memory and Memory.Met) then
		return Role, ""
	end
	local Job = if Role == "Guard" then "Guard" else Capitalize(NpcChatterService:GetJob(Npc) or "villager")
	return NpcChatterService:GetName(Npc) or Npc.Name, Job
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
end

local function IsCurrent(Player: Player, Session: Session): boolean
	return Sessions[Player] == Session
end

-- Another village NPC the errand can be for: alive, of the same village, not the giver.
local function PickErrandTarget(Giver: Model): Model?
	local Candidates: { Model } = {}
	for _, Npc in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Giver)) do
		if Npc ~= Giver and Npc:IsDescendantOf(workspace) and not Npc:GetAttribute("Died") then
			table.insert(Candidates, Npc)
		end
	end

	return if #Candidates > 0 then Candidates[Picker:NextInteger(1, #Candidates)] else nil
end

local Actions: { [string]: (ActionContext) -> ActionResult? } = {}

function Actions.Introduce(Context: ActionContext): ActionResult?
	local Attitude = NpcTemperService:GetAttitude(Context.Npc, Context.Player)
	if Attitude ~= "Annoyed" and Attitude ~= "Angry" then
		NpcMemoryService:Get(Context.Npc, Context.Player).Met = true
	end
	return nil
end

function Actions.AskFavor(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	local Target = if os.clock() - Memory.LastFavorAsk >= FavorAskCooldown then PickErrandTarget(Context.Npc) else nil
	if not Target then
		return { Next = "Chat" }
	end

	Memory.LastFavorAsk = os.clock()
	local Message = Picker:NextInteger(1, #Dialogue.Errands)
	Context.Session.Offer = { Target = Target, Message = Message }
	AddErrandValues(Context.Values, Context.Npc, Target)

	return { Reply = Dialogue.Errands[Message].Ask, Next = "FavorOffer" }
end

function Actions.AcceptFavor(Context: ActionContext): ActionResult?
	local Offer = Context.Session.Offer
	Context.Session.Offer = nil
	if not Offer or not Offer.Target.Parent then
		return { Reply = "Never mind. It's too late now.", Next = "Chat" }
	end

	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	Memory.Met = true
	Memory.Favor = {
		Target = Offer.Target,
		TargetName = NpcChatterService:GetName(Offer.Target) or "him",
		TargetJob = NpcChatterService:GetJob(Offer.Target) or "villager",
		Message = Offer.Message,
		State = "Active",
	}

	return nil
end

function Actions.FavorWhere(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Peek(Context.Npc, Context.Player)
	local Favor = Memory and Memory.Favor
	if not Favor or not Favor.Target.Parent then
		return nil
	end

	AddErrandValues(Context.Values, Context.Npc, Favor.Target)
	return { Reply = "Last I saw, {T} was {Direction} of here. The {T.Job}, remember?" }
end

function Actions.CompleteFavor(Context: ActionContext): ActionResult?
	local Memory = NpcMemoryService:Get(Context.Npc, Context.Player)
	if not Memory.Favor or Memory.Favor.State ~= "Delivered" then
		return nil
	end

	Memory.Favor = nil
	Memory.Favors += 1
	NpcMemoryService:AddTrust(Context.Npc, Context.Player, FavorTrust)
	ReputationService:RecordAction(Context.Player, "FavorCompleted")
	return nil
end

function Actions.FavorFailed(Context: ActionContext): ActionResult?
	NpcMemoryService:Get(Context.Npc, Context.Player).Favor = nil
	return nil
end

function Actions.Deliver(Context: ActionContext): ActionResult?
	local Giver, Favor = next(NpcMemoryService:GetErrandsTo(Context.Npc, Context.Player))
	if not Giver or not Favor then
		return { Reply = "A message? For me? I don't think so." }
	end

	Favor.State = "Delivered"
	NpcMemoryService:AddTrust(Context.Npc, Context.Player, DeliverTrust)
	Context.Values.Giver = NpcChatterService:GetName(Giver) or "a friend"
	local Errand = Dialogue.Errands[Favor.Message]

	return { PlayerLine = Errand.Tell, Reply = Errand.Answer }
end

-- The player's answer to whoever the watch has them face; the case goes on by itself.
function Actions.Justice(Context: ActionContext): ActionResult?
	local Answer = Context.Option.Answer
	if not Answer then
		return { End = true }
	end

	local Reply = NpcJusticeService:Answer(Context.Npc, Context.Player, Answer :: any)
	return { Reply = Reply, End = true }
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
	local Name = (Result and Result.Next)
		or (Reply and Reply.Next)
		or (if Upset and Option.NextWhenUpset then Option.NextWhenUpset else Option.Next)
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

-- Has the player say the option and the NPC answer it; returns what comes next, or nil once the
-- conversation is over.
local function Choose(Player: Player, Session: Session, Option: Dialogue.Option): ChoiceResult?
	local Npc = Session.Npc
	local Character = Player.Character :: Model
	local Values = BuildValues(Session, Player)
	local Action = Option.Action and Actions[Option.Action]
	local Result = if Action
		then Action({ Player = Player, Session = Session, Npc = Npc, Values = Values, Option = Option })
		else nil

	local PlayerPick = PickLine(Option.Player, Npc, Player)
	local PlayerLine = (Result and Result.PlayerLine) or (PlayerPick and PlayerPick.Text)
	if PlayerLine then
		NpcSpeechService:Say(Character, NpcSpeechService:Fill(Npc, PlayerLine, Values), LineRadius)
	end
	task.wait(ReplyDelay)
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
		local Wait = NpcSpeechService:GetWait(Npc)
		if Wait > 0 then
			task.wait(Wait + 0.05)
		end
		Reply = if Result and Result.Reply then { Text = Result.Reply } else PickLine(Option.Replies, Npc, Player)
		NpcSpeechService:Say(Npc, NpcSpeechService:Fill(Npc, if Reply then Reply.Text else "...", Values), LineRadius)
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

	-- "Try it": drawing a blade on the NPC now is taken up as a duel (NpcTemperService).
	if Reply and Reply.Then == "Dare" then
		NpcTemperService:Dare(Npc, Player)
	end

	Session.Turns += 1
	local Next = OpenCase(Session, Player, Reply) or GetNext(Session, Player, Option, Result, Reply)
	if not Next then
		Finish(Player, Session)
		return nil
	end

	task.wait(AfterReplyDelay)
	if not IsCurrent(Player, Session) then
		return nil
	end

	-- Enough small talk: the NPC has things to do.
	if Session.Turns >= MaxTurns and not Session.Forced then
		task.wait(NpcSpeechService:GetWait(Npc) + 0.05)
		NpcSpeechService:SayLine(Npc, (GetRole(Npc) or "Villager") .. "WrapUp", Values)
		Finish(Player, Session)
		return nil
	end

	Session.Node = Next
	local Name, Title = GetHeader(Npc, Player)
	return { Name = Name, Title = Title, Options = GetOptions(Session, Player) }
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

	-- An NPC already upset with the player has no small talk for them: it is tense from the start.
	local Attitude = NpcTemperService:GetAttitude(Target, Player)
	if Attitude == "Annoyed" or Attitude == "Angry" then
		return ResolveNode(Target, "Tense"), false, false
	end
	return ResolveNode(Target, Dialogue.Start), false, false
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

	NpcSpeechService:SayLine(Npc, Lines.Npc, Values)
	task.delay(1.6, function()
		if Partner:IsDescendantOf(workspace) and not Partner:GetAttribute("Died") then
			NpcSpeechService:SayLine(Partner, Lines.Partner, Values)
		end
	end)
end

function NpcSocialService.Client:Focus(Player: Player, Target: Model?): FocusInfo?
	if typeof(Target) ~= "Instance" or not Target:IsA("Model") or not CanTalk(Player, Target) then
		return nil
	end

	local Start, Forced, Downed = GetStart(Target, Player)
	local Existing = Sessions[Player]
	if Existing and Existing.Npc == Target and Existing.Downed == Downed then
		Existing.Paused = nil
		-- Someone took the talk somewhere else since (the guard now asks for the player's side).
		if Forced and not Downed and Start and Existing.Node ~= Start and not Existing.Busy then
			Existing.Node = Start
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
	}
	Sessions[Player] = Session
	NpcTemperService:SetFocused(Player, Target)
	if not Forced then
		NpcMemoryService:BeginTalk(Target, Player)
	end

	if Previous and NpcChatterService:Engage(Previous, Character) then
		Session.Companion = Previous
	elseif Engaged and Partner then
		Interrupt(Session, Player, Partner)
	end

	return MakeFocusInfo(Session, Player)
end

function NpcSocialService.Client:Unfocus(Player: Player)
	EndSession(Player, false)
end

-- The player let go of the NPC: the NPC waits a little in case they come back to it.
function NpcSocialService.Client:Pause(Player: Player)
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
	local Session = Sessions[Player]
	if not Session or Session.Npc ~= Target or Session.Busy or Session.Paused or typeof(Id) ~= "string" then
		return nil
	end
	local StillDown = Session.Npc:GetAttribute("Downed") == true
	if not CanTalk(Player, Session.Npc) or StillDown ~= Session.Downed or not IsOffered(Session, Player, Id) then
		EndSession(Player, true)
		return nil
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
	local Result = Choose(Player, Session, Dialogue.Options[Id])
	Session.Busy = false

	return Result
end

-- Who the player is talking to, and the NPC standing in on the talk.
function NpcSocialService:GetTalk(Player: Player): (Model?, Model?)
	local Session = Sessions[Player]
	if not Session then
		return nil, nil
	end
	return Session.Npc, Session.Companion
end

-- Ends the player's talk, telling their client.
function NpcSocialService:EndTalk(Player: Player)
	EndSession(Player, true)
end

function NpcSocialService.KnitInit()
	ReputationService = Knit.GetService("ReputationService")
	LayerService = Knit.GetService("LayerService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
end

function NpcSocialService.KnitStart()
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
	end)
end

return NpcSocialService
