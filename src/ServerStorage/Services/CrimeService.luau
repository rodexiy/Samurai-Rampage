local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- A crime in a village is never known at once. A village NPC has to see the attack (or hear it up
-- close), and the news then spreads by word of mouth: villagers who know shout to anyone around
-- them while they flee, and guards who know whistle to the guards around them. A guard only goes
-- after the attackers it has heard about.
local CrimeService = Knit.CreateService({
	Name = "CrimeService",
	Client = {},
})

export type Kind = "Villager" | "Guard"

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
}

type Relay = {
	Radius: number,
	Interval: number,
	Duration: number,
	GuardsOnly: boolean,
	Shout: string,
}

local WitnessRadius = 70
local HearRadius = 18
local ScanCooldown = 1
local MemorySeconds = 90
local WantedCheckSeconds = 10
local ShareInterval = 2
local BubbleRadius = 150
local EyeHeight = 1.5
local ReactionSeconds = NumberRange.new(0.4, 1.2)

local Relays: { [Kind]: Relay } = {
	Villager = { Radius = 45, Interval = 1.5, Duration = 10, GuardsOnly = false, Shout = "Help! Guards!" },
	Guard = { Radius = 110, Interval = 2, Duration = 6, GuardsOnly = true, Shout = "Over here!" },
}

local Members: { [Model]: Member } = {}
local LastScans: { [Model]: number } = {}
local TrackedAttackers: { [Model]: boolean } = {}
local WantedChecks: { [Model]: boolean } = {}
local Reactions = Random.new()

local BubbleEvent: RemoteEvent
local LayerService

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

local function Shout(Npc: Model, Message: string)
	local Root = Npc.PrimaryPart
	if not Root then
		return
	end

	for _, Player in LayerService:GetObservers(Npc) do
		local Character = Player.Character
		if Character and (Character:GetPivot().Position - Root.Position).Magnitude <= BubbleRadius then
			BubbleEvent:FireClient(Player, Message, Root.Position)
		end
	end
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
local function SpreadWord(Npc: Model, Member: Member, Attacker: Model, Until: number)
	local Report = Member.Knowledge[Attacker]
	local Root = Npc.PrimaryPart
	if Members[Npc] ~= Member or not IsAlive(Npc) or os.clock() > Until or not Report or not Root then
		return
	end

	local Relay = Relays[Member.Kind]
	Shout(Npc, Relay.Shout)

	for Listener, Other in Members do
		if Listener == Npc or (Relay.GuardsOnly and Other.Kind ~= "Guard") or IsFresh(Other.Knowledge[Attacker]) then
			continue
		end

		if IsWithin(Listener, Root.Position, Relay.Radius) then
			Learn(Listener, Attacker, Report.Position, false)
		end
	end

	task.delay(Relay.Interval, SpreadWord, Npc, Member, Attacker, Until)
end

-- Single entry point of every piece of news, so a crime never reaches an NPC of another Layer.
function Learn(Npc: Model, Attacker: Model, Position: Vector3, Witnessed: boolean)
	local Member = Members[Npc]
	if not Member or not IsAlive(Npc) or not LayerService:CanSee(Npc, Attacker) then
		return
	end

	local AlreadyKnew = IsFresh(Member.Knowledge[Attacker])
	Member.Knowledge[Attacker] = { Position = Position, Time = os.clock() }
	TrackAttacker(Attacker)
	if Member.Kind == "Guard" then
		MarkWanted(Attacker)
	end
	if AlreadyKnew then
		return
	end

	task.spawn(Member.OnAlarm, { Attacker = Attacker, Position = Position, Witnessed = Witnessed })

	-- Each NPC takes a moment to react, so the news travels hop by hop instead of all at once.
	local Relay = Relays[Member.Kind]
	local Reaction = Reactions:NextNumber(ReactionSeconds.Min, ReactionSeconds.Max)
	task.delay(Reaction, SpreadWord, Npc, Member, Attacker, os.clock() + Reaction + Relay.Duration)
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
	end)
end

-- Called when a village NPC is attacked. False when it is not a crime: the attacker is a village
-- NPC itself, or not a living character.
function CrimeService:Report(Victim: Model, Attacker: Model): boolean
	local AttackerRoot = Attacker.PrimaryPart
	if not Members[Victim] or Members[Attacker] or not AttackerRoot or not IsAlive(Attacker)
		or not LayerService:CanSee(Victim, Attacker) then
		return false
	end

	local Position = AttackerRoot.Position
	Learn(Victim, Attacker, Position, true)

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

-- An NPC that still has the attacker in sight keeps its memory fresh and tells the guards around it
-- where the attacker is now.
function CrimeService:Spot(Npc: Model, Attacker: Model)
	local Member = Members[Npc]
	local AttackerRoot = Attacker.PrimaryPart
	local Root = Npc.PrimaryPart
	if not Member or not AttackerRoot or not Root then
		return
	end

	Member.Knowledge[Attacker] = { Position = AttackerRoot.Position, Time = os.clock() }
	if Member.Kind == "Guard" then
		MarkWanted(Attacker)
	end

	local Now = os.clock()
	if Now - Member.LastShared < ShareInterval then
		return
	end
	Member.LastShared = Now

	for Listener, Other in Members do
		if Listener ~= Npc and Other.Kind == "Guard" and IsWithin(Listener, Root.Position, Relays.Guard.Radius) then
			Learn(Listener, Attacker, AttackerRoot.Position, false)
		end
	end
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
	BubbleEvent = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Public"):WaitForChild("BubbleEvent") :: RemoteEvent
end

return CrimeService
