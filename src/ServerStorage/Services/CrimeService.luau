local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- A crime in a village is never known at once. A village NPC has to see the attack (or hear it up
-- close), and only those who saw it raise the alarm: villagers shout to anyone around them while
-- they flee, and guards whistle to the guards around them. Someone who only heard the alarm runs or
-- comes, but a villager then warns no one but the guards it meets. A guard only goes after the attackers
-- it has heard about. The rest of the village hears of it later, in conversation (NpcNewsService).
local CrimeService = Knit.CreateService({
	Name = "CrimeService",
	Client = {},
})

-- A ronin minds its own business: crimes against others are none of its concern, it warns nobody, and
-- whoever strikes it has a fight on their hands (see Challenge).
export type Kind = "Villager" | "Guard" | "Ronin"

export type Alarm = {
	Attacker: Model,
	Position: Vector3,
	Witnessed: boolean,
}

type Report = {
	Position: Vector3,
	Time: number,
}

type Member = {
	Kind: Kind,
	OnAlarm: (Alarm) -> (),
	Knowledge: { [Model]: Report },
	LastShared: number,
	-- Someone the NPC is settling a quarrel with (see Challenge): a fight between the two of them only.
	Duel: Model?,
}

type Relay = {
	Radius: number,
	Interval: number,
	Duration: number,
	GuardsOnly: boolean,
	-- NpcSpeechService line categories, for an NPC that saw the crime and one that only heard of it.
	WitnessLines: string,
	RumorLines: string,
}

local WitnessRadius = 70
local HearRadius = 18
local ScanCooldown = 1
local MemorySeconds = 90
local WantedCheckSeconds = 10
local ShareInterval = 2
local TrespassRetrySeconds = 2
local EyeHeight = 1.5
local ReactionSeconds = NumberRange.new(0.4, 1.2)

local Relays: { [Kind]: Relay } = {
	Villager = {
		Radius = 45,
		Interval = 1.5,
		Duration = 10,
		GuardsOnly = false,
		WitnessLines = "VillagerWitness",
		RumorLines = "VillagerRumor",
	},
	Guard = {
		Radius = 110,
		Interval = 2,
		Duration = 6,
		GuardsOnly = true,
		WitnessLines = "GuardAlarm",
		RumorLines = "GuardAlarm",
	},
}

local Members: { [Model]: Member } = {}
local LastScans: { [Model]: number } = {}
local TrackedAttackers: { [Model]: boolean } = {}
local WantedChecks: { [Model]: boolean } = {}
-- The last village NPC each attacker struck, for a guard who wants the attacker to make amends.
local LastVictims: { [Model]: Model } = {}
-- Village NPCs caught breaking the law themselves (a ronin robbing someone, VillageEventService): they
-- are gone after like any criminal, and striking them is no crime.
local Outlaws: { [Model]: boolean } = {}
local ChallengeCallbacks: { (Model, Model) -> () } = {}
-- Bounty a player earns for killing a village NPC: a guard far more than a villager.
local MurderBounty: { [string]: number } = { Guard = 50, Villager = 25 }
local Reactions = Random.new()

local BountyService
local NpcChatterService
local VillageStandingService
local ExecutionService
local LayerService
local NpcMemoryService
local NpcNewsService
local NpcShotService
local NpcSpeechService

local function IsAlive(Character: Model): boolean
	return Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function IsFresh(Report: Report?): boolean
	return Report ~= nil and os.clock() - Report.Time <= MemorySeconds
end

-- Bodies never block the view, only the world does.
local function GetSightParams(): RaycastParams
	local Ignored: { Instance } = { workspace.Entity }
	for _, Player in Players:GetPlayers() do
		if Player.Character then
			table.insert(Ignored, Player.Character)
		end
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Ignored
	Params.IgnoreWater = true

	return Params
end

-- Horses and objects of a Layer the observer cannot perceive do not block its view either.
local function IsSightClear(Observer: Model, Eye: Vector3, Offset: Vector3): boolean
	local Params = GetSightParams()
	local Hit = workspace:Raycast(Eye, Offset, Params)
	while Hit and not LayerService:CanSee(Observer, Hit.Instance) do
		Params:AddToFilter(LayerService:GetEntity(Hit.Instance) or Hit.Instance)
		Hit = workspace:Raycast(Eye, Offset, Params)
	end

	return Hit == nil
end

local function InDuel(Member: Member, Opponent: Model): boolean
	return Member.Duel == Opponent and IsFresh(Member.Knowledge[Opponent])
end

local function IsWantedByAnyGuard(Attacker: Model): boolean
	for _, Member in Members do
		if Member.Kind == "Guard" and IsFresh(Member.Knowledge[Attacker]) then
			return true
		end
	end

	return false
end

local function CheckWanted(Attacker: Model)
	if IsWantedByAnyGuard(Attacker) then
		task.delay(WantedCheckSeconds, CheckWanted, Attacker)
		return
	end

	WantedChecks[Attacker] = nil
	Attacker:SetAttribute("Bounted", nil)
end

-- Bounted stays on the attacker while any guard still remembers the crime.
local function MarkWanted(Attacker: Model)
	Attacker:SetAttribute("Bounted", true)
	if WantedChecks[Attacker] then
		return
	end

	WantedChecks[Attacker] = true
	task.delay(WantedCheckSeconds, CheckWanted, Attacker)
end

local function TrackAttacker(Attacker: Model)
	if TrackedAttackers[Attacker] then
		return
	end
	TrackedAttackers[Attacker] = true

	Attacker.Destroying:Connect(function()
		TrackedAttackers[Attacker] = nil
		LastScans[Attacker] = nil
		LastVictims[Attacker] = nil
		for _, Member in Members do
			Member.Knowledge[Attacker] = nil
		end
	end)
end

local Learn: (Npc: Model, Attacker: Model, Position: Vector3, Witnessed: boolean) -> ()

local function IsWithin(Listener: Model, Origin: Vector3, Radius: number): boolean
	local Root = Listener.PrimaryPart
	return Root ~= nil and (Root.Position - Origin).Magnitude <= Radius
end

-- Repeats the news every Interval until Until, to whoever is in earshot and has not heard it yet.
-- The shouting itself is rarer: NpcSpeechService keeps each NPC to one line per cooldown.
local function SpreadWord(Npc: Model, Member: Member, Attacker: Model, Until: number, Witnessed: boolean)
	local Report = Member.Knowledge[Attacker]
	local Root = Npc.PrimaryPart
	if Members[Npc] ~= Member or not IsAlive(Npc) or os.clock() > Until or not Report or not Root then
		return
	end

	local Relay = Relays[Member.Kind]
	local Lines = if Witnessed then Relay.WitnessLines else Relay.RumorLines
	if Outlaws[Attacker] and Member.Kind == "Villager" then
		Lines ..= "Robbery"
	end
	NpcSpeechService:SayLine(Npc, Lines)

	local GuardsOnly = Relay.GuardsOnly or not Witnessed
	local Criminal = Players:GetPlayerFromCharacter(Attacker)
	for Listener, Other in Members do
		if Listener == Npc or (GuardsOnly and Other.Kind ~= "Guard") or IsFresh(Other.Knowledge[Attacker]) then
			continue
		end

		if IsWithin(Listener, Root.Position, Relay.Radius) then
			Learn(Listener, Attacker, Report.Position, false)
			if Criminal then
				NpcNewsService:Alert(Npc, Listener, Criminal)
			end
		end
	end

	task.delay(Relay.Interval, SpreadWord, Npc, Member, Attacker, Until, Witnessed)
end

-- Single entry point of every piece of news, so a crime never reaches an NPC of another Layer.
function Learn(Npc: Model, Attacker: Model, Position: Vector3, Witnessed: boolean, RepeatAlarm: boolean?)
	local Member = Members[Npc]
	if not Member or Member.Kind == "Ronin" or not IsAlive(Npc) or not LayerService:CanSee(Npc, Attacker) then
		return
	end

	-- A real crime by the NPC's duel opponent turns the duel into a manhunt.
	if Member.Duel == Attacker then
		Member.Duel = nil
	end

	local AlreadyKnew = IsFresh(Member.Knowledge[Attacker])
	local Criminal = Players:GetPlayerFromCharacter(Attacker)
	if Criminal and not AlreadyKnew then
		NpcMemoryService:Witness(Npc, Criminal, Witnessed)
	end
	Member.Knowledge[Attacker] = { Position = Position, Time = os.clock() }
	TrackAttacker(Attacker)
	if Member.Kind == "Guard" then
		MarkWanted(Attacker)
	end
	if not AlreadyKnew or RepeatAlarm then
		task.spawn(Member.OnAlarm, { Attacker = Attacker, Position = Position, Witnessed = Witnessed })
	end
	if AlreadyKnew then
		return
	end

	-- A guard called by a whistle whistles only once it sees the attacker itself (Spot).
	if Member.Kind == "Guard" and not Witnessed then
		return
	end

	-- Each NPC takes a moment to react, so the news travels hop by hop instead of all at once.
	local Relay = Relays[Member.Kind]
	local Reaction = Reactions:NextNumber(ReactionSeconds.Min, ReactionSeconds.Max)
	task.delay(Reaction, SpreadWord, Npc, Member, Attacker, os.clock() + Reaction + Relay.Duration, Witnessed)
end

local function SawOrHeard(Witness: Model, Attacker: Model, Position: Vector3): boolean
	return IsWithin(Witness, Position, HearRadius) or CrimeService:CanSee(Witness, Attacker, WitnessRadius)
end

-- Whoever changes Layer leaves the crimes of the old one behind: an attacker is forgotten by the
-- NPCs that knew it, and an NPC forgets everyone it was after.
local function ForgetLayerSubject(Subject: Instance)
	local Character = if Subject:IsA("Player") then Subject.Character else Subject
	if not Character or not Character:IsA("Model") then
		return
	end

	local Member = Members[Character]
	if Member then
		table.clear(Member.Knowledge)
	end

	if TrackedAttackers[Character] then
		LastScans[Character] = nil
		for _, Other in Members do
			Other.Knowledge[Character] = nil
		end
	end
end

function CrimeService:Register(Npc: Model, Kind: Kind, OnAlarm: (Alarm) -> ())
	Members[Npc] = { Kind = Kind, OnAlarm = OnAlarm, Knowledge = {}, LastShared = 0 }

	Npc.Destroying:Connect(function()
		Members[Npc] = nil
		Outlaws[Npc] = nil
	end)
end

-- An outlaw is struck: it fights back, and nobody holds it against whoever did it.
local function StrikeOutlaw(Outlaw: Model, Attacker: Model)
	local Member = Members[Attacker]
	if not Member or Member.Kind ~= "Villager" then
		CrimeService:Challenge(Outlaw, Attacker)
	end
end

-- Called when a village NPC is attacked. False when it is not a crime: the attacker is a village
-- NPC itself (and no outlaw), or not a living character. Witnesses are the only ones who know who did
-- it, when seeing it happen is not enough to tell (a shot, NpcShotService); the victim may not be one.
function CrimeService:Report(Victim: Model, Attacker: Model, Witnesses: { Model }?): boolean
	if Members[Victim] and Outlaws[Victim] and IsAlive(Attacker) then
		StrikeOutlaw(Victim, Attacker)
		return true
	end

	local AttackerRoot = Attacker.PrimaryPart
	if not Members[Victim] or (Members[Attacker] and not Outlaws[Attacker]) or not AttackerRoot or not IsAlive(Attacker)
		or not LayerService:CanSee(Victim, Attacker) then
		return false
	end

	local Position = AttackerRoot.Position
	local Member = Members[Victim]
	local VictimKnows = Witnesses == nil or table.find(Witnesses, Victim) ~= nil
	LastVictims[Attacker] = Victim
	if VictimKnows then
		NpcSpeechService:SayLine(Victim, Member.Kind .. "Hurt")
	end
	local Culprit = Players:GetPlayerFromCharacter(Attacker)
	-- A ronin holds no blow of a fair fight against its opponent.
	if Culprit and VictimKnows and not (Member.Kind == "Ronin" and InDuel(Member, Attacker)) then
		NpcMemoryService:Hurt(Victim, Culprit)
	end

	-- Blows traded in a duel stay between the two of them.
	if InDuel(Member, Attacker) then
		Member.Knowledge[Attacker] = { Position = Position, Time = os.clock() }
		return true
	end

	if Culprit then
		VillageStandingService:RecordAt("Assault", Victim, Culprit, {
			Culprit = VillageStandingService:GetName(Culprit),
			Victim = NpcChatterService:GetName(Victim) or "a villager",
			["Victim.Gender"] = NpcChatterService:GetGender(Victim),
		}, nil, Witnesses)
	end

	if VictimKnows and Member.Kind == "Ronin" then
		CrimeService:Challenge(Victim, Attacker)
	elseif VictimKnows then
		Learn(Victim, Attacker, Position, true)
	end

	if Witnesses then
		for _, Witness in Witnesses do
			if Witness ~= Victim and IsAlive(Witness) then
				Learn(Witness, Attacker, Position, true)
			end
		end
		return true
	end

	local Now = os.clock()
	local LastScan = LastScans[Attacker]
	if LastScan and Now - LastScan < ScanCooldown then
		return true
	end
	LastScans[Attacker] = Now

	for Witness in Members do
		if Witness ~= Victim and IsAlive(Witness) and SawOrHeard(Witness, Attacker, Position) then
			Learn(Witness, Attacker, Position, true)
		end
	end

	return true
end

-- A quarrel between one NPC and someone, not a crime: the NPC alone knows of it (a guard goes after
-- them, a villager runs away), nobody else is told and nobody is marked as wanted. Striking the NPC
-- afterwards is a crime like any other.
function CrimeService:Challenge(Npc: Model, Opponent: Model)
	local Member = Members[Npc]
	local OpponentRoot = Opponent.PrimaryPart
	if not Member or not OpponentRoot or not IsAlive(Npc) or not IsAlive(Opponent)
		or not LayerService:CanSee(Npc, Opponent) then
		return
	end

	Member.Knowledge[Opponent] = { Position = OpponentRoot.Position, Time = os.clock() }
	Member.Duel = Opponent
	TrackAttacker(Opponent)
	task.spawn(Member.OnAlarm, { Attacker = Opponent, Position = OpponentRoot.Position, Witnessed = true })
	for _, Callback in ChallengeCallbacks do
		task.spawn(Callback, Npc, Opponent)
	end
end

-- Called with the NPC and its opponent whenever a quarrel turns into a fight (see Challenge).
function CrimeService:OnChallenge(Callback: (Model, Model) -> ())
	table.insert(ChallengeCallbacks, Callback)
end

function CrimeService:IsDueling(Npc: Model, Opponent: Model): boolean
	local Member = Members[Npc]
	return Member ~= nil and InDuel(Member, Opponent)
end

-- The fight is settled: the NPC lets its opponent be.
function CrimeService:EndDuel(Npc: Model, Opponent: Model)
	local Member = Members[Npc]
	if Member and Member.Duel == Opponent then
		Member.Duel = nil
		Member.Knowledge[Opponent] = nil
	end
end

-- A village NPC was killed. That is a crime even in a duel: whoever saw or heard it knows, and the
-- word spreads as for any other crime.
function CrimeService:ReportMurder(Victim: Model, Attacker: Model)
	local AttackerRoot = Attacker.PrimaryPart
	if not Members[Victim] or Outlaws[Victim] or Members[Attacker] or not AttackerRoot or not IsAlive(Attacker) then
		return
	end

	local Kind = Members[Victim].Kind
	local Position = AttackerRoot.Position
	local Victims: { [string]: string } = {
		Victim = NpcChatterService:GetName(Victim) or "a villager",
		["Victim.Gender"] = NpcChatterService:GetGender(Victim),
		Place = NpcSpeechService:Fill(Victim, "{Village}"),
	}

	-- Shot from where nobody saw: the village only knows that someone was killed.
	local Witnesses = NpcShotService:GetWitnesses(Victim, Attacker)
	if Witnesses and #Witnesses == 0 then
		Victims.Culprit = "an unseen shooter"
		VillageStandingService:RecordAt("Murder", Victim, nil, Victims)
		return
	end

	for Witness, Member in Members do
		if Member.Duel == Attacker and Member.Kind ~= "Ronin" then
			Member.Duel = nil
		end
		if Witness ~= Victim and IsAlive(Witness) and LayerService:CanSee(Witness, Attacker)
			and (if Witnesses then table.find(Witnesses, Witness) ~= nil else SawOrHeard(Witness, Attacker, Position)) then
			Learn(Witness, Attacker, Position, true)
		end
	end

	local Murderer = Players:GetPlayerFromCharacter(Attacker)
	if Murderer then
		Victims.Culprit = VillageStandingService:GetName(Murderer)
		VillageStandingService:RecordAt("Murder", Victim, Murderer, Victims, nil, Witnesses)
		BountyService:AddBounty(Murderer, MurderBounty[Kind] or MurderBounty.Villager)
	end
end

-- An NPC that still has the attacker in sight keeps its memory fresh and tells the guards around it
-- where the attacker is now.
function CrimeService:Spot(Npc: Model, Attacker: Model)
	local Member = Members[Npc]
	local AttackerRoot = Attacker.PrimaryPart
	local Root = Npc.PrimaryPart
	if not Member or not AttackerRoot or not Root then
		return
	end

	local Dueling = InDuel(Member, Attacker)
	Member.Knowledge[Attacker] = { Position = AttackerRoot.Position, Time = os.clock() }
	if Dueling or Member.Kind == "Ronin" then
		return
	end
	if Member.Kind == "Guard" then
		MarkWanted(Attacker)
	end

	local Now = os.clock()
	if Now - Member.LastShared < ShareInterval then
		return
	end
	Member.LastShared = Now
	if Member.Kind == "Guard" then
		NpcSpeechService:SayLine(Npc, "GuardChase")
	end

	for Listener, Other in Members do
		if Listener ~= Npc and Other.Kind == "Guard" and IsWithin(Listener, Root.Position, Relays.Guard.Radius) then
			Learn(Listener, Attacker, AttackerRoot.Position, false)
		end
	end
end

-- The NPC now knows the attacker for what it is (a guard that saw through a lie, say) and acts on it
-- as on any crime it witnessed.
function CrimeService:Accuse(Npc: Model, Attacker: Model)
	local AttackerRoot = Attacker.PrimaryPart
	if AttackerRoot and IsAlive(Attacker) then
		Learn(Npc, Attacker, AttackerRoot.Position, true)
	end
end

-- A guard can start a new pursuit when it sees a trespasser it remembers from an earlier alarm.
function CrimeService:ReportTrespass(Guard: Model, Intruder: Model)
	local Member = Members[Guard]
	local Root = Intruder.PrimaryPart
	if not Member or Member.Kind ~= "Guard" or not Root or not IsAlive(Intruder) then
		return
	end

	local LastSeen = Member.Knowledge[Intruder]
	if not LastSeen or os.clock() - LastSeen.Time >= TrespassRetrySeconds then
		Learn(Guard, Intruder, Root.Position, true, true)
	end
end

-- A villager runs from danger at Position, without knowing whose doing it is.
function CrimeService:Frighten(Npc: Model, Position: Vector3)
	local Member = Members[Npc]
	if Member and Member.Kind == "Villager" and IsAlive(Npc) then
		task.spawn(Member.OnAlarm, { Attacker = Npc, Position = Position, Witnessed = false })
	end
end

-- The NPC alone forgets the attacker, whatever was between them.
function CrimeService:Forget(Npc: Model, Attacker: Model)
	local Member = Members[Npc]
	if Member then
		Member.Knowledge[Attacker] = nil
		Member.Duel = if Member.Duel == Attacker then nil else Member.Duel
	end
end

-- The NPC drops whatever it had against anyone: it stops hunting and fighting.
function CrimeService:Calm(Npc: Model)
	local Member = Members[Npc]
	if Member then
		table.clear(Member.Knowledge)
		Member.Duel = nil
	end
end

-- Marks a village NPC as an outlaw, or makes everyone forget that it was one, and it whoever it fought.
function CrimeService:SetOutlaw(Npc: Model, Outlaw: boolean)
	if Outlaw and Members[Npc] then
		Outlaws[Npc] = true
	elseif Outlaws[Npc] then
		Outlaws[Npc] = nil
		CrimeService:Pardon(Npc)
		CrimeService:Calm(Npc)
	end
end

function CrimeService:IsOutlaw(Npc: Model): boolean
	return Outlaws[Npc] == true
end

function CrimeService:IsOutlawNear(Position: Vector3, Radius: number): boolean
	for Npc in Outlaws do
		if IsAlive(Npc) and IsWithin(Npc, Position, Radius) then
			return true
		end
	end
	return false
end

-- NPCs never hurt each other, except an outlaw and those fighting it.
function CrimeService:AreFoes(First: Model, Second: Model): boolean
	local Outlaw, Other = First, Second
	if not Outlaws[Outlaw] then
		Outlaw, Other = Second, First
	end

	local Member = Members[Other]
	return Outlaws[Outlaw] == true and Member ~= nil and Member.Kind ~= "Villager"
		and (CrimeService:Knows(Other, Outlaw) or CrimeService:Knows(Outlaw, Other))
end

-- Every village NPC forgets the attacker's crimes, and the wanted mark goes with them.
function CrimeService:Pardon(Attacker: Model)
	for _, Member in Members do
		Member.Knowledge[Attacker] = nil
		if Member.Duel == Attacker then
			Member.Duel = nil
		end
	end
	LastVictims[Attacker] = nil
	WantedChecks[Attacker] = nil
	Attacker:SetAttribute("Bounted", nil)
end

-- Remembers Victim as the one the attacker struck last, when someone else worked out who it was.
function CrimeService:SetVictim(Attacker: Model, Victim: Model)
	LastVictims[Attacker] = Victim
end

-- The village NPC the attacker struck last, if it still lives.
function CrimeService:GetVictim(Attacker: Model): Model?
	local Victim = LastVictims[Attacker]
	return if Victim and IsAlive(Victim) then Victim else nil
end

function CrimeService:CanSee(Observer: Model, Target: Model, Radius: number): boolean
	local ObserverRoot = Observer.PrimaryPart
	local TargetRoot = Target.PrimaryPart
	if not ObserverRoot or not TargetRoot then
		return false
	end

	local Eye = ObserverRoot.Position + Vector3.yAxis * EyeHeight
	local Offset = TargetRoot.Position - Eye
	if Offset.Magnitude > Radius or not LayerService:CanSee(Observer, Target) then
		return false
	end

	return IsSightClear(Observer, Eye, Offset)
end

function CrimeService:Knows(Npc: Model, Attacker: Model): boolean
	local Member = Members[Npc]
	return Member ~= nil and IsFresh(Member.Knowledge[Attacker])
end

function CrimeService:GetLastKnown(Npc: Model, Attacker: Model): Vector3?
	local Member = Members[Npc]
	local Report = Member and Member.Knowledge[Attacker]
	return if Report and IsFresh(Report) then Report.Position else nil
end

-- The living attackers the NPC knows of.
function CrimeService:GetAttackers(Npc: Model): { Model }
	local Attackers: { Model } = {}
	local Member = Members[Npc]
	for Attacker, Report in if Member then Member.Knowledge else {} do
		if IsFresh(Report) and IsAlive(Attacker) then
			table.insert(Attackers, Attacker)
		end
	end
	return Attackers
end

-- The living attacker the NPC heard about most recently, other than Except.
function CrimeService:GetFreshestAttacker(Npc: Model, Except: Model?): Model?
	local Member = Members[Npc]
	if not Member then
		return nil
	end

	local Freshest: Model? = nil
	local FreshestTime = -math.huge
	for Attacker, Report in Member.Knowledge do
		if Attacker ~= Except and IsFresh(Report) and IsAlive(Attacker) and Report.Time > FreshestTime then
			Freshest, FreshestTime = Attacker, Report.Time
		end
	end

	return Freshest
end

function CrimeService.KnitInit()
	LayerService = Knit.GetService("LayerService")
	LayerService:OnLayerChanged(ForgetLayerSubject)
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcNewsService = Knit.GetService("NpcNewsService")
	NpcShotService = Knit.GetService("NpcShotService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	ExecutionService = Knit.GetService("ExecutionService")
	BountyService = Knit.GetService("BountyService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function CrimeService.KnitStart()
	ExecutionService.Executed.Event:Connect(function(Attacker: Model, Victim: Model)
		CrimeService:ReportMurder(Victim, Attacker)
	end)
end

return CrimeService
