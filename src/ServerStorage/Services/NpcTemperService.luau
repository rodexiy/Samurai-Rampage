local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)

-- How each village NPC feels about each player, and what it does about it. Every NPC has a temper:
-- a hothead loses patience fast, a patient one slowly, and a slow burner takes a while and then
-- snaps. Staring at an NPC, following it around or insulting it builds up stress; past a point it
-- warns, and past another it acts: a guard kicks, a villager kicks or runs to tell a guard, who then
-- comes over to warn the player. A guard who sees a villager kick a player comes over to break it up
-- (NpcJusticeService). Drawing a sword on an NPC that just kicked you starts a real
-- fight. NPCs also remark on players running past them. How much an NPC trusts the player
-- (NpcMemoryService) makes it more or less patient with them.
local NpcTemperService = Knit.CreateService({
	Name = "NpcTemperService",
	Client = {},
})

export type Temper = "Hothead" | "Patient" | "Slowburn"
-- How an NPC meets a threat, after the fight / flight / freeze / fawn responses, plus a few social
-- types. Coward: runs to a guard. Timid: freezes, then tells a guard once the player is gone. Meek:
-- placates the player and slips away, telling a guard if it happens again. Gossip: tells everyone
-- around, then a guard. Stoic: hard to rattle, reports calmly when pushed. Proud: talks back and
-- kicks once pushed too far. Brave: kicks back at the first threat.
export type Nature = "Coward" | "Timid" | "Meek" | "Gossip" | "Stoic" | "Proud" | "Brave"
export type Attitude = "Friendly" | "Neutral" | "Annoyed" | "Angry"
export type Reason = "Stare" | "Follow" | "Insult" | "Threaten" | "Kick"
type Relation = {
	Stress: number,
	Mood: number,
	-- 0 calm, 1 noticed (first line said), 2 warned.
	Stage: number,
	StareTime: number,
	FollowTime: number,
	Questioned: boolean,
	LastProvoked: number,
	KickedAt: number?,
	-- When the NPC dared the player to draw ("Try it"); drawing soon after starts a duel.
	DaredAt: number?,
	LastReason: Reason?,
	-- Times a meek NPC placated the player instead of telling on them.
	Appeased: number,
}

type Record = {
	Role: string,
	Temper: Temper,
	Nature: Nature,
	Relations: { [Player]: Relation },
	Acting: boolean,
}

local TickSeconds = 0.25
local AwareRadius = 22
local RunRemarkRadius = 12
local RunRemarkSpeed = 14
local StareRadius = 12
local StareDot = 0.93
local StillSpeed = 3
local FollowRange = NumberRange.new(3, 16)
local FollowLostDistance = 30
local FollowerSpeed = 2
local WalkingSpeed = 2
local FollowQuestionSeconds = 14
local FollowActSeconds = 32
local FollowQuestionStress = 25
local WarnStress = 35
local AngryStress = 65
local ActStress = 100
local MaxStress = 120
local StressAfterAct = 55
local CalmDelay = 6
local CalmRate = 5
local MoodLimit = 100
local KickReach = 3.5
local ConfrontReach = 6
local ReportReach = 5
local ChaseDistance = 35
local ChaseAttempts = 4
local NoticeSeconds = 5
local ChallengeSeconds = 25
local ChallengeRadius = 40
local DareSeconds = 30
-- A villager looks for a guard anywhere in its village (villages span a few hundred studs).
local ReportGuardRadius = 450
-- A fighter that goes for a guard anyway, and a gentle one that lashes out instead (see React).
local CorneredReportChance = 0.15
local CorneredKickChance = 0.08
local FreezeSeconds = 15
local FreezeLeaveRadius = 24
local GossipRadius = 30
-- How far villagers and guards notice a player drawing a blade, and how soon another draw alarms them.
local SwordSeeRadius = 40
local SwordAlertCooldown = 20
-- With a robber this close, the player has every reason to draw.
local OutlawRadius = 60
-- With other players this close, a drawn blade is their business (sparring, a duel): nobody minds.
local CompanyRadius = 35
-- So many kicks at village NPCs this soon is no scuffle any more: a crime, like any other attack.
local KickSpree = 8
local KickSpreeSeconds = 60
-- How far bystanders notice a kick, how long a kicked NPC can take to get up, and how often a brave
-- one kicks back instead of going to a guard.
local KickWitnessRadius = 28
local KickRecoverSeconds = 5
-- The kick's knockdown starts a moment after the blow lands (KnockbackService), so the NPC waits that
-- long before checking whether it is down.
local KnockdownDelay = 0.35
local KickBackChance = 0.5
local ConfrontStress = 70
-- A guard this close to a villager the player provokes saw it all and steps in itself.
local NearGuardRadius = 28
-- Bystanders this close to an NPC the player insults or threatens hear it.
local OverhearRadius = 22
local OverhearStress = { Guard = 20, Villager = 0 }
local BraveOverhearStress = 25
local FleeDistance = 45

local Natures: { [string]: { { Nature: Nature, Weight: number } } } = {
	Villager = {
		{ Nature = "Coward", Weight = 18 },
		{ Nature = "Timid", Weight = 12 },
		{ Nature = "Meek", Weight = 14 },
		{ Nature = "Gossip", Weight = 14 },
		{ Nature = "Stoic", Weight = 12 },
		{ Nature = "Proud", Weight = 14 },
		{ Nature = "Brave", Weight = 16 },
	},
	Guard = {
		{ Nature = "Stoic", Weight = 35 },
		{ Nature = "Proud", Weight = 35 },
		{ Nature = "Brave", Weight = 30 },
	},
	Ronin = {
		{ Nature = "Stoic", Weight = 30 },
		{ Nature = "Proud", Weight = 35 },
		{ Nature = "Brave", Weight = 35 },
	},
}
local NatureTempers: { [Nature]: Temper } = {
	Coward = "Patient",
	Timid = "Patient",
	Meek = "Patient",
	Gossip = "Slowburn",
	Stoic = "Patient",
	Proud = "Slowburn",
	Brave = "Hothead",
}
-- Natures that stand up to the player rather than going for help.
local Fighters: { [Nature]: boolean } = { Proud = true, Brave = true }
-- Stoic NPCs take everything a little less to heart.
local StoicFactor = 0.7
-- How far a villager will go to find a guard to tell.
local ReportTripDistance = 450
local ReportTripAttempts = 14
-- A timid villager's moment of shock before it bolts for a guard.
local TimidShockSeconds = 0.7
local StareGrace = { Villager = 5, Guard = 3 }
local StareRate = { Villager = 9, Guard = 12 }
local RoleFactor = { Villager = 1, Guard = 1.2 }
local TemperGrace = { Hothead = 0.6, Patient = 1.6, Slowburn = 1.2 }
local StageLines = {
	Stare = {
		Villager = { "VillagerStare", "VillagerStareWarn" },
		Guard = { "GuardStare", "GuardStareWarn" },
		Ronin = { "RoninStare", "RoninStareWarn" },
	},
	Follow = {
		Villager = { "VillagerFollowed", "VillagerStareWarn" },
		Guard = { "GuardStare", "GuardStareWarn" },
		Ronin = { "RoninStare", "RoninStareWarn" },
	},
}

local Records: { [Model]: Record } = {}
local SwordAlerts: { [Player]: number } = {}
-- When each player last kicked a village NPC, for telling a scuffle from a rampage.
local KickTimes: { [Player]: { number } } = {}
local Focused: { [Player]: Model } = {}
local Talking: { [Player]: Model } = {}
local Rolls = Random.new()

local CrimeService
local KickService
local LayerService
local NpcChatterService
local NpcJusticeService
local NpcMemoryService
local NpcNewsService
local NpcPathService
local NpcRideService
local NpcRoninService
local NpcSpeechService
local VillageStandingService

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function IsAlive(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function PickNature(Role: string): Nature
	local Options = Natures[Role] or Natures.Villager
	local Total = 0
	for _, Option in Options do
		Total += Option.Weight
	end

	local Roll = Rolls:NextNumber(0, Total)
	for _, Option in Options do
		Roll -= Option.Weight
		if Roll <= 0 then
			return Option.Nature
		end
	end
	return Options[1].Nature
end

local function GetRecord(Npc: Model): Record?
	local Existing = Records[Npc]
	if Existing then
		return Existing
	end

	local Role = NpcChatterService:GetRole(Npc)
	if not Role then
		return nil
	end

	local Nature = PickNature(Role)
	Npc:SetAttribute("Nature", Nature)
	local Created: Record = {
		Role = Role,
		Temper = NatureTempers[Nature],
		Nature = Nature,
		Relations = {},
		Acting = false,
	}
	Records[Npc] = Created
	Npc.Destroying:Connect(function()
		Records[Npc] = nil
	end)

	return Created
end

local function GetRelation(Record: Record, Player: Player): Relation
	local Existing = Record.Relations[Player]
	if Existing then
		return Existing
	end

	local Created: Relation = {
		Stress = 0,
		Mood = 0,
		Stage = 0,
		StareTime = 0,
		FollowTime = 0,
		Questioned = false,
		LastProvoked = 0,
		KickedAt = nil,
		LastReason = nil,
		Appeased = 0,
	}
	Record.Relations[Player] = Created
	return Created
end

-- How much more patient (below 1) or touchy (above 1) trust makes the NPC with the player.
local function GetTrustFactor(Npc: Model, Player: Player): number
	local Trust = NpcMemoryService:GetTrust(Npc, Player)
	return if Trust >= 0 then 1 - math.min(Trust, 80) / 160 else 1 + math.min(-Trust, 60) / 100
end

-- How much a provocation weighs for this NPC: guards are touchier, and a slow burner barely reacts
-- until it is already upset.
local function GetFactor(Record: Record, Relation: Relation, Npc: Model, Player: Player): number
	local Factor = (RoleFactor[Record.Role] or 1) * GetTrustFactor(Npc, Player)
		* (if Record.Nature == "Stoic" then StoicFactor else 1)
	if Record.Temper == "Hothead" then
		return Factor * 1.6
	elseif Record.Temper == "Patient" then
		return Factor * 0.6
	end

	return Factor * (if Relation.Stress < 40 then 0.45 else 1.9)
end

local function Distance(First: Model, Second: Model): number
	return Flat(First:GetPivot().Position - Second:GetPivot().Position).Magnitude
end

-- Walks Npc up to Target, following it as it moves, until it is within Reach. False when Target got
-- too far away, the NPC was released or it never made it.
-- MaxDistance lets a villager walk farther than a chase would go (to fetch a guard, say).
local function WalkUpTo(Npc: Model, Target: Model, Reach: number, Run: boolean?, MaxDistance: number?): boolean
	for _ = 1, if MaxDistance then ReportTripAttempts else ChaseAttempts do
		if not NpcChatterService:IsEngaged(Npc) or not IsAlive(Target) or not IsAlive(Npc) then
			return false
		end

		local Gap = Distance(Npc, Target)
		if Gap <= Reach then
			return true
		end
		if Gap > (MaxDistance or ChaseDistance) then
			return false
		end

		local Offset = Flat(Npc:GetPivot().Position - Target:GetPivot().Position)
		local Side = if Offset.Magnitude > 0.1 then Offset.Unit else Flat(Target:GetPivot().LookVector).Unit
		local Goal = Target:GetPivot().Position + Side * (Reach * 0.7)
		NpcPathService:WalkToPosition(Npc, Goal, function(): boolean
			return NpcChatterService:IsEngaged(Npc)
		end, Run)
	end

	return IsAlive(Target) and Distance(Npc, Target) <= Reach
end

-- NPCs have no stamina of their own; a kick costs some, so it is lent just for the kick. The kick is
-- a warning: it puts nobody in combat (see KickService), drawing a sword afterwards does.
local function Kick(Npc: Model)
	local Stamina = Npc:GetAttribute("Stamina")
	local MaxStamina = Npc:GetAttribute("MaxStamina")
	Npc:SetAttribute("MaxStamina", 100)
	Npc:SetAttribute("Stamina", 100)
	Npc:SetAttribute("WarningKick", true)

	KickService:Kick(Npc)

	Npc:SetAttribute("Stamina", Stamina)
	Npc:SetAttribute("MaxStamina", MaxStamina)
	task.delay(KickConfig.HitDelay + KickConfig.Duration + 0.2, function()
		Npc:SetAttribute("WarningKick", nil)
	end)
end

-- True when the kick went out.
local function KickPlayer(Npc: Model, Record: Record, Player: Player, Line: string): boolean
	local Character = Player.Character
	if not Character or not NpcChatterService:Engage(Npc, Character) then
		return false
	end

	local Kicked = false
	if WalkUpTo(Npc, Character, KickReach) then
		NpcSpeechService:SayLine(Npc, Line)
		task.wait(0.35)
		if NpcChatterService:IsEngaged(Npc) and Distance(Npc, Character) <= KickReach + 1 then
			Kick(Npc)
			Kicked = true
			GetRelation(Record, Player).KickedAt = os.clock()
			local Memory = NpcMemoryService:Get(Npc, Player)
			Memory.Kicked += 1
			NpcMemoryService:AddTrust(Npc, Player, -10)
			task.wait(KickConfig.HitDelay + KickConfig.Duration + 0.5)
		end
	end

	-- A guard who saw it may come over; the villager then stays to tell its side.
	local Reason = GetRelation(Record, Player).LastReason
	if not (Kicked and Record.Role == "Villager" and Reason and NpcJusticeService:StartDispute(Npc, Player, Reason)) then
		NpcChatterService:Disengage(Npc)
	end

	return Kicked
end

local function Confront(Guard: Model, Player: Player)
	local Record = GetRecord(Guard)
	local Character = Player.Character
	if not Record or Record.Acting or not Character or not NpcChatterService:Engage(Guard, Character) then
		return
	end
	Record.Acting = true

	if WalkUpTo(Guard, Character, ConfrontReach) then
		NpcSpeechService:SayLine(Guard, "GuardConfront")
		local Relation = GetRelation(Record, Player)
		Relation.Stress = math.max(Relation.Stress, ConfrontStress)
		Relation.Stage = 2
		Relation.LastProvoked = os.clock()
		task.wait(2.5)
	end

	NpcChatterService:Disengage(Guard)
	Record.Acting = false
end

local function FindGuard(Npc: Model): Model?
	local Closest: Model? = nil
	local ClosestDistance = ReportGuardRadius
	for _, Guard in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Npc), "Guard") do
		local GuardRecord = Records[Guard]
		if IsAlive(Guard) and not Guard:GetAttribute("InCombat") and not (GuardRecord and GuardRecord.Acting) then
			local Gap = Distance(Npc, Guard)
			if Gap < ClosestDistance then
				Closest, ClosestDistance = Guard, Gap
			end
		end
	end

	return Closest
end

-- A villager runs to a guard and points the player out; the guard then comes to deal with them.
-- A guard close by that has the villager in sight: it saw what the player did.
local function FindNearGuard(Npc: Model): Model?
	local Guard = FindGuard(Npc)
	if Guard and Distance(Npc, Guard) <= NearGuardRadius and CrimeService:CanSee(Guard, Npc, NearGuardRadius) then
		return Guard
	end
	return nil
end

-- With no guard to run to, the villager just runs away from the player.
local function Flee(Npc: Model, Player: Player, Line: string?, Run: boolean?)
	local Character = Player.Character
	if not Character or not NpcChatterService:Engage(Npc) then
		return
	end

	local Away = Flat(Npc:GetPivot().Position - Character:GetPivot().Position)
	local Side = if Away.Magnitude > 0.1 then Away.Unit else Vector3.xAxis
	Npc:SetAttribute("NpcRetreating", true)
	NpcSpeechService:SayLine(Npc, Line or "VillagerFlees")
	NpcPathService:WalkToPosition(Npc, Npc:GetPivot().Position + Side * FleeDistance, function(): boolean
		return NpcChatterService:IsEngaged(Npc)
	end, Run ~= false)
	if not Npc:GetAttribute("Downed") then
		Npc:SetAttribute("NpcRetreating", nil)
	elseif not Npc:GetAttribute("Died") then
		Npc:GetAttributeChangedSignal("Downed"):Once(function()
			Npc:SetAttribute("NpcRetreating", nil)
		end)
	end
	NpcChatterService:Disengage(Npc)
end

-- Runs to Guard (or, with Near, just turns to the guard standing by) and tells on the player. The
-- guard then comes to hear the player's side while the villager waits by to be apologized to.
local function Report(Villager: Model, Guard: Model, Player: Player, Near: boolean?, Run: boolean?)
	if not NpcChatterService:Engage(Villager, Guard) then
		return
	end

	local Reason = GetRelation(GetRecord(Villager) :: Record, Player).LastReason or "Insult"
	local Reached = Near or WalkUpTo(Villager, Guard, ReportReach, Run ~= false, ReportTripDistance)
	if Reached then
		NpcChatterService:SetFocus(Villager, Guard)
		NpcSpeechService:SayLine(Villager, (if Near then "VillagerCallsGuard" else "VillagerReport") .. Reason)
		NpcNewsService:Alert(Villager, Guard, Player)
		task.wait(if Near then 1 else 1.5)
	end

	if Reached and NpcJusticeService:StartReport(Villager, Guard, Player, Reason, Near) then
		return
	end

	NpcChatterService:Disengage(Villager)
	if Reached then
		Confront(Guard, Player)
	end
end

-- Goes for help: calls the guard standing by, or goes to the nearest one, or with none around just
-- gets away from the player.
local function Seek(Npc: Model, Player: Player, Run: boolean)
	local Near = FindNearGuard(Npc)
	local Guard = Near or FindGuard(Npc)
	if Near then
		Report(Npc, Near, Player, true)
	elseif Guard then
		Report(Npc, Guard, Player, false, Run)
	else
		Flee(Npc, Player, nil, Run)
	end
end

-- True while the NPC is back on its feet (a kick may knock it over), waiting up to Seconds.
local function WaitUntilStanding(Npc: Model, Seconds: number): boolean
	task.wait(KnockdownDelay)
	local Deadline = os.clock() + Seconds
	while Npc:GetAttribute("Ragdoll") and os.clock() < Deadline do
		task.wait(0.2)
	end
	return IsAlive(Npc) and not Npc:GetAttribute("Ragdoll") and not Npc:GetAttribute("Downed")
end

-- The ones who saw the kick tut at the player; none of them runs, it's no crime.
local function WitnessKick(Victim: Model, Character: Model, Player: Player)
	for _, Other in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Victim)) do
		local OtherRecord = Records[Other]
		if Other == Victim or not IsAlive(Other) or (OtherRecord and OtherRecord.Acting)
			or Distance(Other, Character) > KickWitnessRadius
			or not CrimeService:CanSee(Other, Character, KickWitnessRadius) then
			continue
		end

		NpcMemoryService:AddTrust(Other, Player, -3)
		local Role = NpcChatterService:GetRole(Other) or "Villager"
		if Role == "Villager" then
			NpcSpeechService:SayLine(Other, "VillagerWitnessKick", {
				V = NpcChatterService:GetName(Victim) or "him",
				["V.Gender"] = NpcChatterService:GetGender(Victim),
			})
		end
	end
end

-- Frozen to the spot until the player is gone; then it goes to tell a guard.
local function Freeze(Npc: Model, Player: Player)
	if not NpcChatterService:Engage(Npc, Player.Character) then
		return
	end

	local Started = os.clock()
	while os.clock() - Started < FreezeSeconds and IsAlive(Npc) and NpcChatterService:IsEngaged(Npc) do
		local Character = Player.Character
		if not Character or Distance(Npc, Character) > FreezeLeaveRadius then
			break
		end
		task.wait(0.5)
	end
	if not NpcChatterService:IsEngaged(Npc) then
		return
	end

	NpcChatterService:Disengage(Npc)
	NpcSpeechService:SayLine(Npc, "VillagerUnfreezes")
	task.wait(1.5)
	Seek(Npc, Player, false)
end

-- Tells whoever is around what the player did, souring them on the player too, then a guard.
local function Gossip(Npc: Model, Player: Player, Run: boolean)
	NpcSpeechService:SayLine(Npc, "VillagerSpreadsWord")
	for _, Other in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Npc), "Villager") do
		if Other ~= Npc and IsAlive(Other) and Distance(Npc, Other) <= GossipRadius then
			NpcMemoryService:AddTrust(Other, Player, -5)
			NpcNewsService:Alert(Npc, Other, Player)
		end
	end
	-- Threatened, it shouts as it runs; merely offended, it takes a moment to make a scene first.
	if not Run then
		task.wait(2)
	end
	Seek(Npc, Player, Run)
end

-- A kicked villager takes it to the watch: a guard who saw comes over at once (a dispute), otherwise
-- it runs to the nearest guard and tells. A brave one may kick back first.
local function KickedVillager(Npc: Model, Record: Record, Player: Player)
	NpcSpeechService:SayLine(Npc, "VillagerKicked")
	VillageStandingService:RecordAt("Kick", Npc, Player, {
		Culprit = VillageStandingService:GetName(Player),
		Victim = NpcChatterService:GetName(Npc) or "a villager",
		["Victim.Gender"] = NpcChatterService:GetGender(Npc),
	})
	task.wait(0.8)
	if Record.Nature == "Brave" and Rolls:NextNumber() < KickBackChance then
		-- KickPlayer opens a dispute with any guard who saw it; with none, it still goes to tell one.
		KickPlayer(Npc, Record, Player, "VillagerKickBack")
		if NpcJusticeService:GetKind(Player) == nil then
			Seek(Npc, Player, true)
		end
		return
	end

	-- It may have been knocked over again in the meantime (a second kick, a shove).
	if not WaitUntilStanding(Npc, KickRecoverSeconds) then
		return
	end

	local Character = Player.Character
	if Character and NpcChatterService:Engage(Npc, Character) then
		if NpcJusticeService:StartDispute(Npc, Player, "Kick") then
			return
		end
		NpcChatterService:Disengage(Npc)
	end
	Seek(Npc, Player, true)
end

-- A kicked guard warns the player off with a kick of its own; drawing a blade on it next is a duel.
local function KickedGuard(Npc: Model, Record: Record, Player: Player)
	NpcSpeechService:SayLine(Npc, "GuardKicked")
	task.wait(0.6)
	KickPlayer(Npc, Record, Player, "GuardKickBack")
end

local function OnKicked(Npc: Model, Player: Player)
	local Record = GetRecord(Npc)
	local Character = Player.Character
	if not Record or not Character then
		return
	end

	local Relation = GetRelation(Record, Player)
	Relation.LastReason = "Kick"
	Relation.LastProvoked = os.clock()
	Relation.Mood -= 20
	NpcMemoryService:AddTrust(Npc, Player, -15)
	WitnessKick(Npc, Character, Player)
	if Record.Acting then
		return
	end

	Record.Acting = true
	-- Whatever held it (a talk with the player, a chat) gives way.
	NpcChatterService:Leave(Npc)
	if WaitUntilStanding(Npc, KickRecoverSeconds) then
		if Record.Role == "Guard" then
			KickedGuard(Npc, Record, Player)
		elseif Record.Role == "Ronin" then
			NpcRoninService:Attack(Npc, Player, "RoninKicked")
		else
			KickedVillager(Npc, Record, Player)
		end
	end
	Relation.Stress = StressAfterAct
	Relation.Stage = 1
	Record.Acting = false
end

-- Counts the kick, and tells whether the player is on a kicking spree.
local function IsKickSpree(Player: Player): boolean
	local Now = os.clock()
	local Times = KickTimes[Player] or {}
	KickTimes[Player] = Times
	for Index = #Times, 1, -1 do
		if Now - Times[Index] > KickSpreeSeconds then
			table.remove(Times, Index)
		end
	end
	table.insert(Times, Now)
	return #Times >= KickSpree
end

local function OnKickLanded(Attacker: Model, Target: Model, Result: string)
	local Player = Players:GetPlayerFromCharacter(Attacker)
	if not Player or Result ~= "Hit" or not NpcTemperService:IsScuffle(Target, Attacker) then
		return
	end

	-- One kick too many and it's an attack like any other: CrimeService takes it from here.
	if IsKickSpree(Player) then
		CrimeService:Report(Target, Attacker)
		return
	end
	task.spawn(OnKicked, Target, Player)
end

-- A villager pushed past its limit, or threatened, does what its nature says.
local function React(Npc: Model, Record: Record, Player: Player, Relation: Relation)
	local Nature = Record.Nature
	local Threatened = Relation.LastReason == "Threaten"
	if Fighters[Nature] and Rolls:NextNumber() > CorneredReportChance then
		KickPlayer(Npc, Record, Player, if Threatened then "VillagerBraveKick" else "VillagerKick")
	elseif not Fighters[Nature] and not Threatened and Rolls:NextNumber() < CorneredKickChance then
		-- Even the gentlest lash out sometimes, though never at someone who just threatened them.
		KickPlayer(Npc, Record, Player, "VillagerKick")
	elseif Threatened then
		-- A threat sends everyone who won't fight running for the nearest guard at once.
		if Nature == "Timid" then
			task.wait(TimidShockSeconds)
		end
		if Nature == "Gossip" then
			Gossip(Npc, Player, true)
		else
			Seek(Npc, Player, true)
		end
	elseif Nature == "Timid" then
		Freeze(Npc, Player)
	elseif Nature == "Meek" and Relation.Appeased < 1 then
		Relation.Appeased += 1
		Flee(Npc, Player, "VillagerAppeases", false)
	elseif Nature == "Gossip" then
		Gossip(Npc, Player, false)
	else
		Seek(Npc, Player, Nature == "Coward")
	end
end

local function Act(Npc: Model, Record: Record, Player: Player, Relation: Relation)
	if Record.Acting then
		return
	end
	Record.Acting = true
	-- Whatever held the NPC (a talk with the player, a remark) gives way.
	NpcChatterService:Leave(Npc)

	if Record.Role == "Guard" then
		KickPlayer(Npc, Record, Player, "GuardKick")
	elseif Record.Role == "Ronin" then
		NpcRoninService:Settle(Npc, Player, Relation.LastReason)
	else
		React(Npc, Record, Player, Relation)
	end

	Relation.Stress = StressAfterAct
	Relation.Stage = 1
	Relation.StareTime = 0
	Relation.FollowTime = 0
	Relation.LastProvoked = os.clock()
	Record.Acting = false
end

-- The NPC stops for a moment, turns to the player and says Line.
local function Notice(Npc: Model, Player: Player, Line: string)
	local Character = Player.Character
	if not Character or Talking[Player] == Npc then
		NpcSpeechService:SayLine(Npc, Line)
		return
	end

	-- Held as a linger, so the player can still start talking to it while it stands there.
	if NpcChatterService:Engage(Npc, Character) then
		NpcChatterService:Disengage(Npc, NoticeSeconds)
	end
	NpcSpeechService:SayLine(Npc, Line)
end

local function CheckStages(Npc: Model, Record: Record, Player: Player, Relation: Relation, Reason: Reason)
	if Relation.Stress >= ActStress then
		task.spawn(Act, Npc, Record, Player, Relation)
		return
	end

	local Lines = StageLines[Reason] and StageLines[Reason][Record.Role]
	if Relation.Stress >= AngryStress and Relation.Stage < 2 then
		Relation.Stage = 2
		if Lines then
			Notice(Npc, Player, Lines[2])
		end
	elseif Relation.Stress >= WarnStress and Relation.Stage < 1 then
		Relation.Stage = 1
		if Lines then
			Notice(Npc, Player, Lines[1])
		end
	end
end

-- Adds stress for something the player did; the NPC warns or acts once it is upset enough. Insults
-- come from dialogue, which answers them itself.
function NpcTemperService:Provoke(Npc: Model, Player: Player, Amount: number, Reason: Reason)
	local Record = GetRecord(Npc)
	if not Record then
		return
	end

	local Relation = GetRelation(Record, Player)
	Relation.Stress = math.clamp(Relation.Stress + Amount * GetFactor(Record, Relation, Npc, Player), 0, MaxStress)
	Relation.LastProvoked = os.clock()
	Relation.LastReason = Reason
	CheckStages(Npc, Record, Player, Relation, Reason)
end

-- Takes stress away, as an apology does.
-- The villager has had enough of the player's threats: it stops talking and goes for the guards (or
-- runs, or kicks, see Act) right away, however much stress it had built up.
function NpcTemperService:Threatened(Npc: Model, Player: Player)
	local Record = GetRecord(Npc)
	if not Record or Record.Acting or Record.Role == "Guard" then
		return
	end

	local Relation = GetRelation(Record, Player)
	Relation.LastReason = "Threaten"
	task.spawn(Act, Npc, Record, Player, Relation)
end

-- Whoever stands near Npc hears the player insult or threaten it: a villager mutters about it and
-- likes the player less, a guard warns the player off and starts losing patience with them. A guard
-- near a threatened villager is left out, since it takes the matter up itself (see Act), and near a
-- threatened ronin too: the two of them settle that.
function NpcTemperService:Overhear(Npc: Model, Player: Player, Reason: Reason)
	local Character = Player.Character
	local Role = NpcChatterService:GetRole(Npc)
	if not Character or not Role then
		return
	end

	local Heard = { Guard = false, Villager = false }
	for _, Other in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Npc)) do
		local OtherRole = NpcChatterService:GetRole(Other)
		local OtherRecord = Records[Other]
		if Other == Npc or not OtherRole or Heard[OtherRole] ~= false or not IsAlive(Other)
			or NpcChatterService:IsEngaged(Other) or (OtherRecord and OtherRecord.Acting)
			or Other:GetAttribute("InCombat") or Distance(Npc, Other) > OverhearRadius
			or (OtherRole == "Guard" and Role ~= "Guard" and Reason == "Threaten") then
			continue
		end

		Heard[OtherRole] = true
		local Nature = OtherRecord and OtherRecord.Nature or (GetRecord(Other) :: Record).Nature
		local Line = OtherRole .. "Overhears" .. Reason .. (if Role == "Guard" then "Guard" else "")
		local Stress = OverhearStress[OtherRole]
		-- A brave villager speaks up for one of its own; a coward wants no part of it.
		if OtherRole == "Villager" and Role == "Villager" and Nature == "Brave" then
			Line, Stress = "VillagerDefends", BraveOverhearStress
		elseif OtherRole == "Villager" and Nature == "Coward" then
			Line = "VillagerOverhearsScared"
		end
		NpcSpeechService:SayLine(Other, Line, {
			V = NpcChatterService:GetName(Npc) or "him",
			["V.Gender"] = NpcChatterService:GetGender(Npc),
		})
		NpcMemoryService:AddTrust(Other, Player, -2)
		if Stress > 0 then
			NpcTemperService:Provoke(Other, Player, Stress, "Insult")
		end
	end
end

function NpcTemperService:Soothe(Npc: Model, Player: Player, Amount: number)
	local Record = GetRecord(Npc)
	if not Record then
		return
	end

	local Relation = GetRelation(Record, Player)
	Relation.Stress = math.max(0, Relation.Stress - Amount)
	if Relation.Stress < WarnStress then
		Relation.Stage = 0
	elseif Relation.Stress < AngryStress then
		Relation.Stage = math.min(Relation.Stage, 1)
	end
end

function NpcTemperService:AddMood(Npc: Model, Player: Player, Amount: number)
	local Record = GetRecord(Npc)
	if Record then
		local Relation = GetRelation(Record, Player)
		Relation.Mood = math.clamp(Relation.Mood + Amount, -MoodLimit, MoodLimit)
	end
end

-- The NPC accepted the player's apology: it is no longer upset with them (see GetAttitude).
function NpcTemperService:Forgive(Npc: Model, Player: Player)
	NpcMemoryService:Forgive(Npc, Player)

	local Record = GetRecord(Npc)
	if Record then
		local Relation = GetRelation(Record, Player)
		Relation.Stress = 0
		Relation.Stage = 0
		Relation.Mood = math.max(Relation.Mood, 0)
		Relation.DaredAt = nil
	end
end

-- How the NPC feels about the player right now: what they just did weighs in, and so does how much it
-- trusts them.
function NpcTemperService:GetAttitude(Npc: Model, Player: Player): Attitude
	local Record = GetRecord(Npc)
	local Relation = Record and Record.Relations[Player]
	local Stress = if Relation then Relation.Stress else 0
	local Mood = if Relation then Relation.Mood else 0
	local Trust = NpcMemoryService:GetTrust(Npc, Player)
	if Stress >= AngryStress or Trust <= -50 then
		return "Angry"
	elseif Stress >= WarnStress or Mood <= -30 or Trust <= -15 then
		return "Annoyed"
	elseif Trust >= 40 or (Mood >= 30 and Trust >= 0) then
		return "Friendly"
	end

	return "Neutral"
end

-- The NPC dared the player to draw on it: doing so soon after is taken up as a duel.
function NpcTemperService:Dare(Npc: Model, Player: Player)
	local Record = GetRecord(Npc)
	if Record then
		GetRelation(Record, Player).DaredAt = os.clock()
	end
end

-- Whether the NPC is still waiting for the player to draw (see Dare).
function NpcTemperService:IsDared(Npc: Model, Player: Player): boolean
	local Record = Records[Npc]
	local Relation = Record and Record.Relations[Player]
	return Relation ~= nil and Relation.DaredAt ~= nil and os.clock() - Relation.DaredAt <= DareSeconds
end

function NpcTemperService:ClearDare(Npc: Model, Player: Player)
	local Record = Records[Npc]
	if Record and Record.Relations[Player] then
		Record.Relations[Player].DaredAt = nil
	end
end

-- Backs the NPC away from the player (running if Run), saying Line first.
function NpcTemperService:Retreat(Npc: Model, Player: Player, Line: string?, Run: boolean?)
	local Record = GetRecord(Npc)
	if not Record or Record.Acting then
		return
	end

	Record.Acting = true
	NpcChatterService:Leave(Npc)
	Flee(Npc, Player, Line, Run)
	Record.Acting = false
end

-- A player's kick at this village NPC is a scuffle (a minor offence the watch settles with an
-- apology), not a crime: the NPC isn't fighting, isn't dueling the player and doesn't already hold
-- them for a criminal.
function NpcTemperService:IsScuffle(Npc: Model, Attacker: Model): boolean
	-- One villager kicking another (WarningKick) never goes further than that.
	if Attacker:GetAttribute("WarningKick") and NpcChatterService:IsMember(Attacker) then
		return true
	elseif CrimeService:IsOutlaw(Npc) then
		return false
	end

	return Players:GetPlayerFromCharacter(Attacker) ~= nil and NpcChatterService:GetRole(Npc) ~= nil
		and not Npc:GetAttribute("InCombat") and not CrimeService:Knows(Npc, Attacker)
		and not CrimeService:IsDueling(Npc, Attacker)
end

function NpcTemperService:GetNature(Npc: Model): Nature?
	local Record = GetRecord(Npc)
	return if Record then Record.Nature else nil
end

function NpcTemperService:GetTemper(Npc: Model): Temper?
	local Record = GetRecord(Npc)
	return if Record then Record.Temper else nil
end

-- Kicks whatever is in front of the NPC, as a warning that puts nobody in combat.
function NpcTemperService:WarningKick(Npc: Model)
	Kick(Npc)
end

-- While acting, the NPC is busy with something of its own (NpcJusticeService) and its temper waits.
function NpcTemperService:SetActing(Npc: Model, Acting: boolean)
	local Record = GetRecord(Npc)
	if Record then
		Record.Acting = Acting
	end
end

function NpcTemperService:IsActing(Npc: Model): boolean
	local Record = Records[Npc]
	return Record ~= nil and Record.Acting
end

-- The NPC the player has the talk focus on, or nil. Nobody minds being looked at meanwhile.
function NpcTemperService:SetFocused(Player: Player, Npc: Model?)
	Focused[Player] = Npc
end

-- The NPC the player is in a conversation with: looking at it then is only polite.
function NpcTemperService:SetTalking(Player: Player, Npc: Model?)
	Talking[Player] = Npc
end

local function IsStaring(Player: Player, Character: Model, Root: BasePart, Npc: Model, Gap: number, Speed: number): boolean
	-- The talk focus turns the player to someone by itself, toward whoever stands behind them too. And
	-- one that is asking the player for help wants to be looked at.
	if Focused[Player] or Talking[Player] == Npc or NpcMemoryService:HasFlag(Npc, Player, "HelpRequest") then
		return false
	end
	if Gap > StareRadius or Speed > StillSpeed then
		return false
	end

	local Direction = Flat(Npc:GetPivot().Position - Root.Position)
	local Look = Flat(Root.CFrame.LookVector)
	return Direction.Magnitude > 0.1 and Look.Magnitude > 0.1 and Look.Unit:Dot(Direction.Unit) >= StareDot
		and CrimeService:CanSee(Npc, Character, StareRadius)
end

local function WatchStare(Npc: Model, Record: Record, Player: Player, Staring: boolean)
	local Relation = Record.Relations[Player]
	if not Staring then
		if Relation then
			Relation.StareTime = math.max(0, Relation.StareTime - TickSeconds * 2)
		end
		return
	end

	Relation = Relation or GetRelation(Record, Player)
	Relation.StareTime += TickSeconds
	local Patience = 1 + math.max(NpcMemoryService:GetTrust(Npc, Player), 0) / 40
	local Grace = (StareGrace[Record.Role] or 5) * TemperGrace[Record.Temper] * Patience
	if Relation.StareTime > Grace then
		NpcTemperService:Provoke(Npc, Player, (StareRate[Record.Role] or 9) * TickSeconds, "Stare")
	end
end

-- A villager walking somewhere with the same player right behind it for a long while.
local function WatchFollow(Npc: Model, Record: Record, Player: Player, Gap: number, Speed: number)
	local Relation = Record.Relations[Player]
	local NpcRoot = Npc.PrimaryPart
	local NpcWalking = NpcRoot ~= nil and Flat(NpcRoot.AssemblyLinearVelocity).Magnitude > WalkingSpeed
		and not NpcChatterService:IsEngaged(Npc)
	local Following = NpcWalking and Speed > FollowerSpeed and Gap >= FollowRange.Min and Gap <= FollowRange.Max

	if not Following then
		if Relation then
			if Gap > FollowLostDistance then
				Relation.FollowTime = 0
				Relation.Questioned = false
			else
				Relation.FollowTime = math.max(0, Relation.FollowTime - TickSeconds * 0.5)
			end
		end
		return
	end

	-- A friend walking along is company, not a stalker; it takes much longer to bother it.
	Relation = Relation or GetRelation(Record, Player)
	Relation.FollowTime += TickSeconds / (1 + math.max(NpcMemoryService:GetTrust(Npc, Player), 0) / 20)
	if Relation.FollowTime >= FollowActSeconds then
		NpcTemperService:Provoke(Npc, Player, ActStress, "Follow")
	elseif Relation.FollowTime >= FollowQuestionSeconds and not Relation.Questioned then
		Relation.Questioned = true
		Relation.Stage = math.max(Relation.Stage, 1)
		Relation.Stress = math.max(Relation.Stress, FollowQuestionStress)
		Relation.LastProvoked = os.clock()
		Notice(Npc, Player, "VillagerFollowed")
	end
end

local function WatchRunning(Npc: Model, Record: Record, Character: Model, Gap: number, Speed: number)
	if Gap <= RunRemarkRadius and Speed >= RunRemarkSpeed and Character:GetAttribute("Running")
		and CrimeService:CanSee(Npc, Character, RunRemarkRadius) then
		NpcSpeechService:SayLine(Npc, Record.Role .. "Running")
	end
end

local function Observe(Player: Player, Character: Model, Root: BasePart)
	local Speed = Flat(Root.AssemblyLinearVelocity).Magnitude
	for _, Npc in NpcChatterService:GetMembers() do
		if not IsAlive(Npc) or Npc:GetAttribute("InCombat") or not LayerService:CanSee(Npc, Character) then
			continue
		end
		-- One who came along with the player (NpcFollowService) is in their company.
		-- So is one the player brought to visit someone, while they wait for it.
		if Npc:GetAttribute("CompanionUserId") == Player.UserId or NpcRideService:IsGuestOf(Npc, Player) then
			continue
		end

		local Gap = Distance(Npc, Character)
		if Gap > AwareRadius and not (Records[Npc] and Records[Npc].Relations[Player]) then
			continue
		end

		local Record = GetRecord(Npc)
		if not Record or Record.Acting or CrimeService:IsDueling(Npc, Character) then
			continue
		end

		WatchRunning(Npc, Record, Character, Gap, Speed)
		WatchStare(Npc, Record, Player, IsStaring(Player, Character, Root, Npc, Gap, Speed))
		if Record.Role == "Villager" then
			WatchFollow(Npc, Record, Player, Gap, Speed)
		end
	end
end

-- Stress fades once the player stops provoking; a relation with nothing left in it is dropped.
local function CalmDown(Now: number)
	for _, Record in Records do
		for Player, Relation in Record.Relations do
			if Player.Parent ~= Players then
				Record.Relations[Player] = nil
				continue
			end
			if Now - Relation.LastProvoked < CalmDelay then
				continue
			end

			Relation.Stress = math.max(0, Relation.Stress - CalmRate * TickSeconds)
			if Relation.Stress < WarnStress * 0.5 then
				Relation.Stage = 0
			end
		end
	end
end

local function Tick()
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		local Root = Character and Character.PrimaryPart
		if Character and Root and IsAlive(Character) then
			Observe(Player, Character, Root)
		end
	end
	CalmDown(os.clock())

	task.delay(TickSeconds, Tick)
end

-- Drawing a sword on an NPC that just kicked you, or on a guard already about to lose it, is a fight:
-- the guard draws too, a villager runs.
-- A villager who saw a blade drawn runs to the nearest guard, whatever its nature, and sends it
-- over (NpcJusticeService:StartArmed). With no guard around it just runs.
local function RunForGuard(Npc: Model, Player: Player)
	local Record = GetRecord(Npc)
	if not Record or Record.Acting then
		return
	end

	Record.Acting = true
	NpcChatterService:Leave(Npc)
	NpcSpeechService:SayLine(Npc, "VillagerSeesSword")
	local Guard = FindGuard(Npc)
	if not Guard then
		Flee(Npc, Player, "VillagerFlees", true)
		Record.Acting = false
		return
	end

	if NpcChatterService:Engage(Npc, Guard) then
		local Near = Distance(Npc, Guard) <= NearGuardRadius
		if Near or WalkUpTo(Npc, Guard, ReportReach, true, ReportTripDistance) then
			NpcChatterService:SetFocus(Npc, Guard)
			NpcSpeechService:SayLine(Npc, "VillagerReportSword")
			task.wait(1.2)
			NpcJusticeService:StartArmed(Guard, Player)
		end
		NpcChatterService:Disengage(Npc, 2)
	end
	Record.Acting = false
end

-- A blade out in the village: guards who see it go to the player themselves, villagers who see it
-- fetch the nearest guard.
local function HasCompany(Player: Player, Character: Model): boolean
	for _, Other in Players:GetPlayers() do
		local OtherCharacter = Other.Character
		if Other ~= Player and OtherCharacter and not OtherCharacter:GetAttribute("Died")
			and Distance(OtherCharacter, Character) <= CompanyRadius then
			return true
		end
	end
	return false
end

local function AlarmSword(Player: Player, Character: Model)
	local Now = os.clock()
	if Character:GetAttribute("InCombat") or HasCompany(Player, Character)
		or CrimeService:IsOutlawNear(Character:GetPivot().Position, OutlawRadius)
		or Now - (SwordAlerts[Player] or -math.huge) < SwordAlertCooldown then
		return
	end

	for _, Npc in NpcChatterService:GetMembers() do
		local Record = GetRecord(Npc)
		-- A drawn sword is nothing to a ronin.
		if not Record or Record.Role == "Ronin" or Record.Acting or not IsAlive(Npc) or Npc:GetAttribute("Downed") or Npc:GetAttribute("InCombat")
			or CrimeService:Knows(Npc, Character)
			or Distance(Npc, Character) > SwordSeeRadius or not CrimeService:CanSee(Npc, Character, SwordSeeRadius) then
			continue
		end

		-- Only once someone actually noticed does the blade stop being news for a while.
		SwordAlerts[Player] = Now
		if Record.Role == "Guard" then
			NpcJusticeService:StartArmed(Npc, Player)
		else
			task.spawn(RunForGuard, Npc, Player)
		end
	end
end

local function OnSwordDrawn(Player: Player, Character: Model)
	local Now = os.clock()
	local Challenged = false
	for Npc, Record in Records do
		local Relation = Record.Relations[Player]
		if not Relation or not IsAlive(Npc) or Distance(Npc, Character) > ChallengeRadius then
			continue
		end

		local RecentlyKicked = Relation.KickedAt ~= nil and Now - Relation.KickedAt <= ChallengeSeconds
		local Dared = Record.Role ~= "Villager" and Relation.DaredAt ~= nil and Now - Relation.DaredAt <= DareSeconds
		if not RecentlyKicked and not Dared and not (Record.Role ~= "Villager" and Relation.Stress >= AngryStress) then
			continue
		end

		Relation.KickedAt = nil
		Relation.DaredAt = nil
		Relation.Stress = 0
		Relation.Stage = 0
		NpcChatterService:Leave(Npc)
		local Line = if Record.Role == "Ronin" then "RoninDrawn" elseif Dared then "GuardDareAccepted" elseif Record.Role == "Guard" then "GuardChallenge" else "VillagerScared"
		NpcSpeechService:SayLine(Npc, Line)
		CrimeService:Challenge(Npc, Character)
		Challenged = true
	end

	-- Drawn on someone who just kicked the player, it's their quarrel; otherwise it alarms everyone.
	if not Challenged then
		AlarmSword(Player, Character)
	end
end

local function WatchCharacter(Player: Player, Character: Model)
	Character:GetAttributeChangedSignal("WeaponEquipped"):Connect(function()
		if Character:GetAttribute("WeaponEquipped") then
			OnSwordDrawn(Player, Character)
		end
	end)
end

local function WatchPlayer(Player: Player)
	Player.CharacterAdded:Connect(function(Character: Model)
		WatchCharacter(Player, Character)
	end)
	if Player.Character then
		WatchCharacter(Player, Player.Character)
	end
end

function NpcTemperService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	KickService = Knit.GetService("KickService")
	LayerService = Knit.GetService("LayerService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcNewsService = Knit.GetService("NpcNewsService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcRideService = Knit.GetService("NpcRideService")
	NpcRoninService = Knit.GetService("NpcRoninService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function NpcTemperService.KnitStart()
	Players.PlayerAdded:Connect(WatchPlayer)
	for _, Player in Players:GetPlayers() do
		WatchPlayer(Player)
	end
	Players.PlayerRemoving:Connect(function(Player: Player)
		Focused[Player] = nil
		Talking[Player] = nil
		SwordAlerts[Player] = nil
		KickTimes[Player] = nil
	end)
	KickService:OnKickLanded(OnKickLanded)

	task.delay(TickSeconds, Tick)
end

return NpcTemperService
