local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local NameGenerator = require(ReplicatedStorage.Shared.Utils.NameGenerator)
local Conversations = require(ServerStorage.Services.Services.NpcChatterService.Conversations)
local Folk = require(ServerStorage.Services.Services.NpcChatterService.Folk)

-- Small talk in the villages. Every village NPC gets a name, a trade and a family. While a player is
-- around, a villager may stop another villager or a guard nearby, resting or walking past, and start
-- a conversation: it walks up to the other, they face each other and take turns speaking. Guards
-- standing near each other chat too. When one of them has a strong opinion of a player close by,
-- they may gossip about them instead, and the other believes some of it (NpcMemoryService). Village
-- NPCs also greet players who pass close by, by name once they know them. A runner marks its NPC as resting, waits while it is Chatting, and calls Leave when
-- something more important happens. Other services hold an NPC the same way with Engage, to have
-- it talk to a player or react to one.
local NpcChatterService = Knit.CreateService({
	Name = "NpcChatterService",
	Client = {},
})

export type Role = "Villager" | "Guard"

type Identity = { [string]: string }

type Member = {
	Role: Role,
	Village: string,
	Identity: Identity,
	Resting: boolean,
	Partner: Model?,
	Engaged: boolean,
	Focus: Model?,
	-- Set while an engaged NPC lingers before going back to what it was doing (see Disengage).
	Lingering: number?,
	NextChat: number,
	Recent: { number },
}

local TickSeconds = 2
local PairRadius = 30
local GuardPairRadius = 14
local GuardChatChance = 0.12
local GossipChance = 0.6
local GossipRadius = 70
local TalkDistance = 4.5
local ListenRadius = 90
local ChatChance = 0.5
local ChatCooldown = NumberRange.new(30, 70)
local FirstChatDelay = NumberRange.new(5, 30)
local RecentMemory = 8
local LineRadius = 60
local LineSeconds = NumberRange.new(2.8, 6)
local SecondsPerCharacter = 0.05
local GreetRadius = 12
local GreetChance = 0.3
local FaceSeconds = 0.2
local AfterEngageChatDelay = 15
local Blockers = { "Died", "Ragdoll", "Downed", "InCombat", "Running" }

local Members: { [Model]: Member } = {}
local Figures: { [string]: { [string]: string } } = {}
local LeaveCallbacks: { (Model) -> () } = {}
local Rolls = Random.new()
-- An NPC's power level (the "Level" attribute EgoService reads), unless set in Studio. A guard's is the
-- average of two rolls, so most sit mid-range and few are very weak or very strong.
local NpcLevels: { [string]: NumberRange } = {
	Villager = NumberRange.new(0, 8),
	Guard = NumberRange.new(12, 54),
}

local LayerService
local NpcCrowdService
local NpcMemoryService
local NpcPathService
local NpcSpeechService

local function Pick<T>(List: { T }): T
	return List[Rolls:NextInteger(1, #List)]
end

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function CreateIdentity(Role: Role): Identity
	local Job = if Role == "Guard" then Folk.GuardJob else Pick(Folk.Jobs)

	return {
		Name = NameGenerator:Male(false),
		Job = Job.Title,
		Workplace = Job.Workplace,
		Father = NameGenerator:Male(false),
		Mother = NameGenerator:Female(false),
		Wife = NameGenerator:Female(false),
		Son = NameGenerator:Male(false),
		Daughter = NameGenerator:Female(false),
		Brother = NameGenerator:Male(false),
		Sister = NameGenerator:Female(false),
	}
end

-- The people the whole village knows, rolled once per village so every conversation agrees.
local function GetFigures(Village: string): { [string]: string }
	local Existing = Figures[Village]
	if Existing then
		return Existing
	end

	local Created = {
		Headman = Pick(Folk.Headmen),
		Priest = Pick(Folk.Priests),
		Doctor = Pick(Folk.Doctors),
		Magistrate = Pick(Folk.Magistrates),
		Lender = Pick(Folk.Lenders),
		Okami = NameGenerator:Female(false),
	}
	Figures[Village] = Created
	return Created
end

-- A neighbour's name that is not one of the two speakers.
local function PickNeighbour(Taken: { string }): string
	local Name = NameGenerator:Male(false)
	for _ = 1, 5 do
		if not table.find(Taken, Name) then
			break
		end
		Name = NameGenerator:Male(false)
	end
	return Name
end

-- Adds Member's identity to Values as Prefix and Prefix.Job, Prefix.Father and so on.
local function AddIdentity(Values: { [string]: string }, Prefix: string, Member: Member)
	Values[Prefix] = Member.Identity.Name
	for Key, Value in Member.Identity do
		Values[Prefix .. "." .. Key] = Value
	end
end

local function BuildValues(First: Member, Second: Member): { [string]: string }
	local Values = table.clone(GetFigures(First.Village))
	AddIdentity(Values, "A", First)
	AddIdentity(Values, "B", Second)
	Values.Someone = PickNeighbour({ Values.A, Values.B })
	Values.Woman = NameGenerator:Female(false)

	return Values
end

local DefaultRoles = { "Villager", "Villager" }

-- Whether the conversation is written for these two speakers, and about a player when Gossip asks.
local function IsFor(Conversation: Conversations.Conversation, First: Member, Second: Member, Gossip: string?): boolean
	local Roles = Conversation.Roles or DefaultRoles
	return Roles[1] == First.Role and Roles[2] == Second.Role and Conversation.Gossip == Gossip
end

-- A conversation that fits the speakers, the weather, season and time of day, preferring one neither
-- speaker has had recently. Gossip ("Good" or "Bad") asks for one about a player.
local function PickConversation(First: Member, Second: Member, Gossip: string?): number?
	local Context = NpcSpeechService:GetContext()
	local Fitting: { number } = {}
	local Fresh: { number } = {}
	for Index, Conversation in Conversations do
		if IsFor(Conversation, First, Second, Gossip) and NpcSpeechService:Fits(Conversation.When, Context) then
			table.insert(Fitting, Index)
			if not table.find(First.Recent, Index) and not table.find(Second.Recent, Index) then
				table.insert(Fresh, Index)
			end
		end
	end

	local Pool = if #Fresh > 0 then Fresh else Fitting
	if #Pool == 0 then
		return nil
	end

	local Index = Pick(Pool)
	for _, Member in { First, Second } do
		table.insert(Member.Recent, Index)
		if #Member.Recent > RecentMemory then
			table.remove(Member.Recent, 1)
		end
	end

	return Index
end

local function IsFree(Npc: Model): boolean
	if not Npc:IsDescendantOf(workspace) or not Npc.PrimaryPart then
		return false
	end

	for _, Attribute in Blockers do
		if Npc:GetAttribute(Attribute) then
			return false
		end
	end

	return true
end

local function CanChat(Npc: Model, Member: Member, Now: number): boolean
	return Member.Partner == nil and not Member.Engaged and Now >= Member.NextChat and IsFree(Npc)
end

-- True when a player who can see the NPC is close enough to hear it.
local function HasListener(Npc: Model, Radius: number): Player?
	local Position = Npc:GetPivot().Position
	for _, Player in LayerService:GetObservers(Npc) do
		local Character = Player.Character
		if Character and (Character:GetPivot().Position - Position).Magnitude <= Radius then
			return Player
		end
	end

	return nil
end

local function GetAlign(Npc: Model): AlignOrientation?
	local Root = Npc.PrimaryPart
	local Align = Root and Root:FindFirstChild("LookPlayer")
	return if Align and Align:IsA("AlignOrientation") then Align else nil
end

local function Face(Npc: Model, Position: Vector3)
	local Align = GetAlign(Npc)
	local Root = Npc.PrimaryPart
	if not Align or not Root then
		return
	end

	Align.LookAtPosition = Vector3.new(Position.X, Root.Position.Y, Position.Z)
	Align.Enabled = true
end

local function StopFacing(Npc: Model)
	local Align = GetAlign(Npc)
	if Align then
		Align.Enabled = false
	end
end

local function IsPaired(First: Model, Second: Model): boolean
	local FirstMember = Members[First]
	local SecondMember = Members[Second]
	return FirstMember ~= nil and SecondMember ~= nil and FirstMember.Partner == Second
		and SecondMember.Partner == First and IsFree(First) and IsFree(Second)
end

local function Release(Npc: Model)
	local Member = Members[Npc]
	if Member then
		Member.Partner = nil
		Member.NextChat = os.clock() + Rolls:NextNumber(ChatCooldown.Min, ChatCooldown.Max)
	end

	StopFacing(Npc)
	Npc:SetAttribute("Chatting", nil)
end

local function EndConversation(First: Model, Second: Model)
	local FirstMember = Members[First]
	if FirstMember and FirstMember.Partner ~= Second then
		return
	end

	Release(First)
	Release(Second)
end

local function GetLineSeconds(Text: string): number
	return math.clamp(1.6 + #Text * SecondsPerCharacter, LineSeconds.Min, LineSeconds.Max)
end

-- First walks up to Second, unless it is already close.
local function Approach(First: Model, Second: Model): boolean
	local FirstRoot = First.PrimaryPart :: BasePart
	local SecondRoot = Second.PrimaryPart :: BasePart
	local Offset = Flat(FirstRoot.Position - SecondRoot.Position)
	local BothGuards = Members[First].Role == "Guard" and Members[Second].Role == "Guard"
	if BothGuards or Offset.Magnitude <= TalkDistance + 1.5 or Offset.Magnitude < 0.1 then
		return true
	end

	Face(Second, FirstRoot.Position)
	return NpcPathService:WalkToPosition(First, SecondRoot.Position + Offset.Unit * TalkDistance, function(): boolean
		return IsPaired(First, Second)
	end)
end

local function Converse(First: Model, Second: Model)
	if not Approach(First, Second) or not IsPaired(First, Second) then
		EndConversation(First, Second)
		return
	end

	local FirstMember = Members[First]
	local SecondMember = Members[Second]
	local Values = BuildValues(FirstMember, SecondMember)

	-- Gossip about a player close by that the first speaker has strong feelings about.
	local Subject, Opinion = NpcMemoryService:FindGossip(First, GossipRadius)
	local Index: number? = nil
	if Subject and Rolls:NextNumber() < GossipChance then
		Index = PickConversation(FirstMember, SecondMember, if Opinion > 0 then "Good" else "Bad")
		local Memory = NpcMemoryService:Peek(First, Subject)
		Values.P = if Memory and Memory.Met then Subject.DisplayName else "that stranger"
	end
	if not Index then
		Subject = nil
		Index = PickConversation(FirstMember, SecondMember)
	end
	if not Index then
		EndConversation(First, Second)
		return
	end

	for _, Line in Conversations[Index].Lines do
		if not IsPaired(First, Second) then
			break
		end

		local Speaker = if Line[1] == "A" then First else Second
		Face(First, Second:GetPivot().Position)
		Face(Second, First:GetPivot().Position)

		local Text = NpcSpeechService:Fill(Speaker, Line[2], Values)
		NpcSpeechService:Say(Speaker, Text, LineRadius)
		task.wait(GetLineSeconds(Text))
	end

	if Subject and IsPaired(First, Second) then
		NpcMemoryService:Tell(First, Second, Subject)
	end
	EndConversation(First, Second)
end

local function StartConversation(First: Model, Second: Model)
	local FirstMember = Members[First]
	local SecondMember = Members[Second]
	FirstMember.Partner = Second
	SecondMember.Partner = First
	First:SetAttribute("Chatting", true)
	Second:SetAttribute("Chatting", true)

	-- Both stop where they are, even halfway through a walk; their runners wait on Chatting.
	for _, Npc in { First, Second } do
		NpcCrowdService:Cancel(Npc)
		NpcPathService:Cancel(Npc)
	end

	task.spawn(Converse, First, Second)
end

-- A villager may talk to a villager or a guard; a guard only chats with another guard close by.
local function FindPartner(Npc: Model, Member: Member, Now: number): Model?
	local Position = Npc:GetPivot().Position
	local Closest: Model? = nil
	local ClosestDistance = if Member.Role == "Guard" then GuardPairRadius else PairRadius

	for Other, OtherMember in Members do
		if Other == Npc or OtherMember.Village ~= Member.Village or not CanChat(Other, OtherMember, Now)
			or (Member.Role == "Guard" and OtherMember.Role ~= "Guard") then
			continue
		end

		local Distance = (Other:GetPivot().Position - Position).Magnitude
		if Distance <= ClosestDistance then
			Closest, ClosestDistance = Other, Distance
		end
	end

	return Closest
end

-- VillagerMorning, VillagerDay, VillagerEvening or VillagerNight for villagers.
local function GetGreetingCategory(Role: Role): string
	if Role == "Guard" then
		return "GuardGreeting"
	end

	return "Villager" .. NpcSpeechService:GetContext().Time
end

local function TryGreet(Npc: Model, Member: Member)
	if Member.Partner or Member.Engaged or not IsFree(Npc) or Rolls:NextNumber() > GreetChance then
		return
	end

	local Player = HasListener(Npc, GreetRadius)
	local Character = Player and Player.Character
	if not Player or not Character then
		return
	end

	-- Someone it knows gets a greeting by name; someone it dislikes, a cold shoulder.
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Trust = if Memory then Memory.Trust else 0
	local Known = Memory ~= nil and Memory.Met
	local Values = { P = Player.DisplayName }
	if Trust <= -15 then
		NpcSpeechService:SayLine(Npc, Member.Role .. "GreetCold", Values)
	elseif Known and Trust >= 40 then
		NpcSpeechService:SayLine(Npc, Member.Role .. "GreetFriend", Values)
	elseif Known and Trust >= 15 and Member.Role == "Villager" then
		NpcSpeechService:SayLine(Npc, "VillagerGreetKnown", Values)
	elseif not Character:GetAttribute("Bounted") then
		NpcSpeechService:SayLine(Npc, GetGreetingCategory(Member.Role))
	end
end

local function TryChat(Npc: Model, Member: Member, Now: number)
	local Chance = if Member.Role == "Guard" then GuardChatChance else ChatChance
	if not CanChat(Npc, Member, Now) or Rolls:NextNumber() > Chance or not HasListener(Npc, ListenRadius) then
		return
	end

	local Partner = FindPartner(Npc, Member, Now)
	if Partner then
		StartConversation(Npc, Partner)
	end
end

local function Tick()
	local Now = os.clock()
	for Npc, Member in Members do
		TryGreet(Npc, Member)
		TryChat(Npc, Member, Now)
	end

	task.delay(TickSeconds, Tick)
end

-- Keeps every engaged NPC turned toward its focus as it moves.
local function FaceTick()
	for Npc, Member in Members do
		if Member.Engaged and Member.Focus and Member.Focus.Parent then
			Face(Npc, Member.Focus:GetPivot().Position)
		end
	end

	task.delay(FaceSeconds, FaceTick)
end

local function AssignLevel(Npc: Model, Role: Role)
	local Range = NpcLevels[Role]
	if not Range or Npc:GetAttribute("Level") ~= nil then
		return
	end

	local First = Rolls:NextNumber(Range.Min, Range.Max)
	local Second = if Role == "Guard" then Rolls:NextNumber(Range.Min, Range.Max) else First
	Npc:SetAttribute("Level", math.round((First + Second) / 2))
end

function NpcChatterService:Register(Npc: Model, Village: string, Role: Role)
	AssignLevel(Npc, Role)
	-- Marks it as one of the village's people for other systems (KickService's scuffles).
	Npc:SetAttribute("VillageNpc", true)
	Members[Npc] = {
		Role = Role,
		Village = Village,
		Identity = CreateIdentity(Role),
		Resting = false,
		Partner = nil,
		Engaged = false,
		Focus = nil,
		Lingering = nil,
		NextChat = os.clock() + Rolls:NextNumber(FirstChatDelay.Min, FirstChatDelay.Max),
		Recent = {},
	}

	Npc.Destroying:Connect(function()
		NpcChatterService:Leave(Npc)
		Members[Npc] = nil
	end)
end

-- A resting villager may be picked for a conversation; a walking one never is.
function NpcChatterService:SetResting(Npc: Model, Resting: boolean)
	local Member = Members[Npc]
	if Member then
		Member.Resting = Resting
	end
end

-- Ends whatever holds the NPC at once: a conversation with another villager (for both of them,
-- stopping a walk up to the other one) or an Engage, whose owner hears of it through OnLeave.
function NpcChatterService:Leave(Npc: Model)
	local Member = Members[Npc]
	if not Member then
		return
	end

	if Member.Engaged then
		self:Disengage(Npc)
		NpcPathService:Cancel(Npc)
		for _, Callback in LeaveCallbacks do
			task.spawn(Callback, Npc)
		end
	end

	local Partner = Member.Partner
	if Partner then
		Release(Npc)
		Release(Partner)
		NpcPathService:Cancel(Npc)
		NpcPathService:Cancel(Partner)
	end
end

-- Holds the NPC for something else than small talk: it stops walking, its runner waits while it
-- is Chatting, and it keeps facing Focus when one is given. False when it cannot be held now.
function NpcChatterService:Engage(Npc: Model, Focus: Model?): boolean
	local Member = Members[Npc]
	if not Member or (Member.Engaged and not Member.Lingering) or not IsFree(Npc) then
		return false
	end

	if Member.Partner then
		self:Leave(Npc)
	end

	Member.Engaged = true
	Member.Lingering = nil
	Member.Focus = Focus
	Npc:SetAttribute("Chatting", true)
	NpcCrowdService:Cancel(Npc)
	NpcPathService:Cancel(Npc)
	if Focus then
		Face(Npc, Focus:GetPivot().Position)
	end

	return true
end

-- Turns an engaged NPC toward Focus, or stops it facing anything with nil.
function NpcChatterService:SetFocus(Npc: Model, Focus: Model?)
	local Member = Members[Npc]
	if not Member or not Member.Engaged then
		return
	end

	Member.Focus = Focus
	if Focus then
		Face(Npc, Focus:GetPivot().Position)
	else
		StopFacing(Npc)
	end
end

-- Lets an engaged NPC go back to what it was doing. With Linger, it first stays where it is, still
-- facing its focus, for that many seconds; anyone may Engage it again in the meantime.
function NpcChatterService:Disengage(Npc: Model, Linger: number?)
	local Member = Members[Npc]
	if not Member or not Member.Engaged then
		return
	end

	if Linger and Linger > 0 then
		local Token = os.clock()
		Member.Lingering = Token
		task.delay(Linger, function()
			if Members[Npc] == Member and Member.Lingering == Token then
				self:Disengage(Npc)
			end
		end)
		return
	end

	Member.Engaged = false
	Member.Lingering = nil
	Member.Focus = nil
	Member.NextChat = math.max(Member.NextChat, os.clock() + AfterEngageChatDelay)
	StopFacing(Npc)
	Npc:SetAttribute("Chatting", nil)
end

-- What an engaged NPC is turned to, if anything.
-- The NPC this one is chatting with right now, if any.
function NpcChatterService:GetPartner(Npc: Model): Model?
	local Member = Members[Npc]
	return if Member then Member.Partner else nil
end

function NpcChatterService:GetFocus(Npc: Model): Model?
	local Member = Members[Npc]
	return if Member and Member.Engaged then Member.Focus else nil
end

function NpcChatterService:IsEngaged(Npc: Model): boolean
	local Member = Members[Npc]
	return Member ~= nil and Member.Engaged
end

-- Called with the NPC whenever Leave cuts an Engage short.
function NpcChatterService:OnLeave(Callback: (Model) -> ())
	table.insert(LeaveCallbacks, Callback)
end

function NpcChatterService:IsMember(Npc: Model): boolean
	return Members[Npc] ~= nil
end

function NpcChatterService:GetRole(Npc: Model): Role?
	local Member = Members[Npc]
	return if Member then Member.Role else nil
end

function NpcChatterService:GetName(Npc: Model): string?
	local Member = Members[Npc]
	return if Member then Member.Identity.Name else nil
end

function NpcChatterService:GetJob(Npc: Model): string?
	local Member = Members[Npc]
	return if Member then Member.Identity.Job else nil
end

-- Everything a line about the NPC can mention: its identity as N, N.Job, N.Father and so on, the
-- people of its village, and a neighbour (Someone, Woman) that is not the NPC.
function NpcChatterService:GetValues(Npc: Model): { [string]: string }
	local Member = Members[Npc]
	if not Member then
		return {}
	end

	local Values = table.clone(GetFigures(Member.Village))
	AddIdentity(Values, "N", Member)
	Values.Someone = PickNeighbour({ Values.N })
	Values.Woman = NameGenerator:Female(false)

	return Values
end

-- Every village NPC of the given village and role.
function NpcChatterService:GetMembers(Village: string?, Role: Role?): { Model }
	local Found: { Model } = {}
	for Npc, Member in Members do
		if (Village == nil or Member.Village == Village) and (Role == nil or Member.Role == Role) then
			table.insert(Found, Npc)
		end
	end
	return Found
end

function NpcChatterService:GetVillage(Npc: Model): string?
	local Member = Members[Npc]
	return if Member then Member.Village else nil
end

function NpcChatterService.KnitInit()
	LayerService = Knit.GetService("LayerService")
	NpcCrowdService = Knit.GetService("NpcCrowdService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
end

function NpcChatterService.KnitStart()
	task.delay(TickSeconds, Tick)
	task.delay(FaceSeconds, FaceTick)
end

return NpcChatterService
