local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Compass = require(ReplicatedStorage.Shared.Utils.Compass)

-- Shots at the people of a village (BowService). An arrow is not a sword: who loosed it is known only
-- to those who stood right by the shooter or had them in sight (Shot.Witnesses). They deal with it as
-- with any crime they saw (CrimeService:Report).
--
-- Everyone else only knows that someone is shooting (an Incident of the village): villagers run for
-- cover and shout, guards call each other and search where the shot came from, and a ronin goes looking
-- for whoever shot it. For a while after, a guard who sees anyone with a bow or a gun has questions
-- (NpcJusticeService:StartArcher). Still in hand soon after the shot, no excuse will do; on the back,
-- the guard hears them out. A shooter who puts the weapon away and walks off may never be found.
local NpcShotService = Knit.CreateService({
	Name = "NpcShotService",
	Client = {},
})

export type Shot = {
	Victim: Model,
	Shooter: Model,
	Origin: Vector3,
	Firearm: boolean,
	Time: number,
	-- The village's people who know who shot.
	Witnesses: { Model },
}

type Incident = {
	Village: string,
	-- The one last hit; nil when the shots only came close.
	Victim: Model?,
	Position: Vector3,
	-- Where the shots seem to come from.
	Source: Vector3,
	Firearm: boolean,
	Time: number,
	-- Who reacted to the last shot, and everyone on the lookout over this one or those before it.
	Aware: { [Model]: boolean },
	Watchers: { [Model]: boolean },
	Searchers: number,
	-- Players a villager pointed out, weapon in hand, and when.
	Pointed: { [Player]: number },
	-- Players the watch already heard out: Back only settles a weapon carried on the back.
	Settled: { [Player]: "Back" | "Full" },
}

local TickSeconds = 0.5
-- Standing this close to the shooter, there is no doubt who it was; farther away they must be seen.
local PointBlankRadius = 22
local ShooterSightRadius = 60
local VictimSightRadius = 45
local KnownSightRadius = 120
-- How far away others notice someone being hit, and hear a gun go off.
local VictimSightNotice = 60
local HearRadius = 25
local GunHearRadius = 110
-- A shot landing this close to someone was meant for them, as far as they know.
local NearMissRadius = 8
-- How long a weapon in hand gives the shooter away, and how long the village stays on the lookout.
local FreshSeconds = 150
local AlertSeconds = 420
local PointedSeconds = 45
-- How far a guard notices a weapon in someone's hand and on their back, and a villager one in hand.
local DrawnRadius = 55
local CarriedRadius = 26
local VillagerRadius = 35
local PointedRadius = 110
-- Turned away from someone farther than this, an NPC doesn't notice them.
local BehindRadius = 10
local BehindDot = -0.1
-- Shouting the news, as in CrimeService.
local ShoutRadius = 45
local WhistleRadius = 110
local SpreadSeconds = 8
local SpreadInterval = 1.5
local ReactionSeconds = NumberRange.new(0.3, 1.1)
-- The search: how many go, how far, and how many spots each looks at.
local MaxSearchers = 4
local MaxSearchDistance = 130
local SourceError = 14
local SearchStops = 3
local SearchSpread = 24
local SearchPause = NumberRange.new(1.4, 2.6)
local WoundSeconds = 40
local ShotMemorySeconds = 1
local WarnChance = 0.02

local Incidents: { [string]: Incident } = {}
local LastShots: { [Model]: Shot } = setmetatable({}, { __mode = "k" }) :: any
-- NPCs out searching, by a token the search checks.
local Searching: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local Wounds: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local Rolls = Random.new()

local CrimeService
local LayerService
local NpcChatterService
local NpcJusticeService
local NpcPathService
local NpcSpeechService
local NpcTemperService
local VillageStandingService

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function Distance(Npc: Model, Position: Vector3): number
	return (Npc:GetPivot().Position - Position).Magnitude
end

local function IsAlive(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

-- Alive, on its feet and not fighting anyone.
local function IsAble(Npc: Model): boolean
	return IsAlive(Npc) and not Npc:GetAttribute("Downed") and not Npc:GetAttribute("InCombat")
end

local function IsFacing(Npc: Model, Position: Vector3): boolean
	local Offset = Flat(Position - Npc:GetPivot().Position)
	return Offset.Magnitude <= BehindRadius or Flat(Npc:GetPivot().LookVector):Dot(Offset.Unit) >= BehindDot
end

local function Notices(Npc: Model, Character: Model, Radius: number): boolean
	local Position = Character:GetPivot().Position
	return Distance(Npc, Position) <= Radius and IsFacing(Npc, Position) and CrimeService:CanSee(Npc, Character, Radius)
end

-- Whether Npc knows who fired the shot that just left Shooter's hands.
local function Identifies(Npc: Model, Victim: Model?, Shooter: Model): boolean
	if not IsAlive(Npc) or not LayerService:CanSee(Npc, Shooter) then
		return false
	end

	if Distance(Npc, Shooter:GetPivot().Position) <= PointBlankRadius then
		return true
	elseif CrimeService:Knows(Npc, Shooter) then
		return CrimeService:CanSee(Npc, Shooter, KnownSightRadius)
	elseif Npc == Victim then
		-- It turns to where the shot came from.
		return CrimeService:CanSee(Npc, Shooter, VictimSightRadius)
	end
	return Notices(Npc, Shooter, ShooterSightRadius)
end

local function FindWitnesses(Village: string?, Victim: Model?, Shooter: Model): { Model }
	local Witnesses: { Model } = {}
	for _, Npc in NpcChatterService:GetMembers(Village) do
		if Identifies(Npc, Victim, Shooter) then
			table.insert(Witnesses, Npc)
		end
	end
	return Witnesses
end

local function GetWeaponName(Firearm: boolean): string
	return if Firearm then "matchlock" else "bow"
end

local function GetLine(Name: string, Firearm: boolean): string
	return if Firearm then Name .. "Gun" else Name
end

local function GetValues(Npc: Model, Incident: Incident): { [string]: string }
	local Values = NpcChatterService:GetValues(Npc)
	Values.Direction = Compass.GetDirection(Incident.Position, Incident.Source)
	return Values
end

-- The village's incident, while anyone is still on the lookout over it.
local function GetIncident(Village: string?): Incident?
	local Incident = if Village then Incidents[Village] else nil
	return if Incident and os.clock() - Incident.Time <= AlertSeconds then Incident else nil
end

-- Another shot goes on with the incident the village already knows of.
local function OpenIncident(Village: string, Victim: Model?, Position: Vector3, Origin: Vector3, Firearm: boolean): Incident
	local Known = GetIncident(Village)
	local Offset = Flat(Origin - Position)
	local Guess = if Offset.Magnitude > MaxSearchDistance then Position + Offset.Unit * MaxSearchDistance else Origin
	local Incident: Incident = {
		Village = Village,
		Victim = Victim or (Known and Known.Victim),
		Position = Position,
		Source = Guess + Vector3.new(Rolls:NextNumber(-SourceError, SourceError), 0, Rolls:NextNumber(-SourceError, SourceError)),
		Firearm = Firearm,
		Time = os.clock(),
		Aware = {},
		Watchers = if Known then Known.Watchers else {},
		Searchers = 0,
		Pointed = {},
		Settled = {},
	}
	Incidents[Village] = Incident
	return Incident
end

-- Walks to Goal, or as close to it as the streets go.
local function GoTo(Npc: Model, Incident: Incident, Goal: Vector3, Continue: () -> boolean, Run: boolean)
	if NpcPathService:WalkToPosition(Npc, Goal, Continue, Run) or not Continue() then
		return
	end

	local Folder = NpcPathService:GetPathsFolder()
	local Streets = Folder and Folder:FindFirstChild(Incident.Village)
	local Street = if Streets and Streets:IsA("Folder") then NpcPathService:GetNearestAreaPoint(Streets, Goal) else nil
	if Street then
		NpcPathService:WalkToPosition(Npc, Street, Continue, Run)
	end
end

local function StopSearch(Npc: Model)
	if not Searching[Npc] then
		return
	end

	Searching[Npc] = nil
	NpcPathService:Cancel(Npc)
	NpcTemperService:SetActing(Npc, false)
	NpcChatterService:Disengage(Npc)
end

-- Runs to where the shot came from and looks around there; seeing someone suspicious ends it (Watch).
local function Search(Npc: Model, Incident: Incident)
	if Searching[Npc] or NpcTemperService:IsActing(Npc) or not NpcChatterService:Engage(Npc) then
		return
	end

	local Token = os.clock()
	Searching[Npc] = Token
	Incident.Searchers += 1
	NpcTemperService:SetActing(Npc, true)
	local function Going(): boolean
		return Searching[Npc] == Token and IsAble(Npc) and NpcChatterService:IsEngaged(Npc)
	end

	local Role = NpcChatterService:GetRole(Npc)
	for Stop = 1, SearchStops do
		local Spread = if Stop == 1 then 0 else SearchSpread
		local Goal = Incident.Source + Vector3.new(Rolls:NextNumber(-Spread, Spread), 0, Rolls:NextNumber(-Spread, Spread))
		GoTo(Npc, Incident, Goal, Going, Stop == 1)
		if not Going() then
			break
		end
		if Stop == 1 and Role == "Guard" then
			NpcSpeechService:SayLine(Npc, "GuardShotSearch")
		end
		task.wait(Rolls:NextNumber(SearchPause.Min, SearchPause.Max))
	end

	Incident.Searchers -= 1
	if Going() then
		NpcSpeechService:SayLine(Npc, (Role or "Guard") .. "ShotGiveUp")
	end
	if Searching[Npc] == Token then
		StopSearch(Npc)
	end
end

local Alert: (Npc: Model, Incident: Incident, Witnessed: boolean) -> ()

-- Those who saw it happen keep shouting it to whoever is in earshot; a guard only calls other guards.
local function Spread(Npc: Model, Incident: Incident, Until: number)
	if os.clock() > Until or not IsAlive(Npc) or Npc:GetAttribute("Downed") or Incidents[Incident.Village] ~= Incident then
		return
	end

	local IsGuard = NpcChatterService:GetRole(Npc) == "Guard"
	local Radius = if IsGuard then WhistleRadius else ShoutRadius
	local Position = Npc:GetPivot().Position
	for _, Other in NpcChatterService:GetMembers(Incident.Village, if IsGuard then "Guard" else nil) do
		if not Incident.Aware[Other] and Distance(Other, Position) <= Radius then
			Alert(Other, Incident, false)
		end
	end

	task.delay(SpreadInterval, Spread, Npc, Incident, Until)
end

local function React(Npc: Model, Incident: Incident, Witnessed: boolean)
	if not IsAlive(Npc) then
		return
	end

	local Role = NpcChatterService:GetRole(Npc)
	local IsVictim = Npc == Incident.Victim
	if Role == "Villager" then
		if not IsVictim and not Npc:GetAttribute("Downed") then
			NpcSpeechService:SayLine(Npc, if Witnessed then GetLine("VillagerSeesShot", Incident.Firearm) else "VillagerRumor")
		end
		CrimeService:Frighten(Npc, Incident.Position:Lerp(Incident.Source, 0.5))
	elseif IsAble(Npc) and (Role == "Guard" or IsVictim) and Incident.Searchers < MaxSearchers then
		if not IsVictim then
			NpcSpeechService:SayLine(Npc, "GuardShotAlarm", GetValues(Npc, Incident))
		end
		task.spawn(Search, Npc, Incident)
	end

	-- A ronin settles its own scores and calls nobody.
	if Witnessed and Role ~= "Ronin" then
		Spread(Npc, Incident, os.clock() + SpreadSeconds)
	end
end

-- Npc learns that someone is shooting, but not who.
function Alert(Npc: Model, Incident: Incident, Witnessed: boolean)
	Incident.Aware[Npc] = true
	Incident.Watchers[Npc] = true
	task.delay(Rolls:NextNumber(ReactionSeconds.Min, ReactionSeconds.Max), React, Npc, Incident, Witnessed)
end

local function Heard(Npc: Model, Incident: Incident, Origin: Vector3): boolean
	return Distance(Npc, Incident.Position) <= HearRadius
		or (Incident.Firearm and Distance(Npc, Origin) <= GunHearRadius)
end

-- Everyone who noticed the shot without knowing who fired it.
local function AlertBystanders(Incident: Incident, Origin: Vector3, Witnesses: { Model })
	local Victim = Incident.Victim
	for _, Npc in NpcChatterService:GetMembers(Incident.Village) do
		if table.find(Witnesses, Npc) or not IsAlive(Npc) then
			continue
		end

		local Saw = Npc == Victim or Heard(Npc, Incident, Origin)
			or (Victim ~= nil and Notices(Npc, Victim, VictimSightNotice))
		if Saw then
			Alert(Npc, Incident, true)
		end
	end
end

-- The hit one holds its shoulder for a while (NpcWoundController).
local function Wound(Npc: Model)
	local Token = os.clock()
	Wounds[Npc] = Token
	Npc:AddTag("Wounded")
	task.delay(WoundSeconds, function()
		if Wounds[Npc] == Token then
			Wounds[Npc] = nil
			Npc:RemoveTag("Wounded")
		end
	end)
end

-- A shot is about to land on a village NPC: who knows whose it is has to be settled before the damage
-- is done. Nil when it is no business of a village.
function NpcShotService:Begin(Victim: Model, Shooter: Model, Origin: Vector3, Firearm: boolean): Shot?
	if not Players:GetPlayerFromCharacter(Shooter) or not NpcChatterService:IsMember(Victim) or not IsAlive(Victim) then
		return nil
	end

	local Shot: Shot = {
		Victim = Victim,
		Shooter = Shooter,
		Origin = Origin,
		Firearm = Firearm,
		Time = os.clock(),
		Witnesses = FindWitnesses(NpcChatterService:GetVillage(Victim), Victim, Shooter),
	}
	LastShots[Victim] = Shot
	return Shot
end

-- The shot landed (Outcome as in HitService): those who know the shooter act on it, the rest look for them.
function NpcShotService:Land(Shot: Shot, Outcome: string)
	local Victim, Shooter = Shot.Victim, Shot.Shooter
	local Village = NpcChatterService:GetVillage(Victim)
	if Outcome == "Hit" and IsAlive(Victim) then
		Wound(Victim)
	end
	if #Shot.Witnesses > 0 or CrimeService:IsOutlaw(Victim) then
		CrimeService:Report(Victim, Shooter, Shot.Witnesses)
	end
	-- Shooting an outlaw is no crime, and a duel is between the two of them.
	if not Village or CrimeService:IsOutlaw(Victim) or CrimeService:IsDueling(Victim, Shooter) then
		return
	end

	local Incident = OpenIncident(Village, Victim, Victim:GetPivot().Position, Shot.Origin, Shot.Firearm)
	if not table.find(Shot.Witnesses, Victim) then
		local Role = NpcChatterService:GetRole(Victim) or "Villager"
		NpcSpeechService:SayLine(Victim, if Role == "Villager" then GetLine("VillagerShot", Shot.Firearm) else Role .. "Shot")
		if #Shot.Witnesses == 0 and IsAlive(Victim) then
			VillageStandingService:RecordAt("Assault", Victim, nil, {
				Culprit = "an unseen shooter",
				Victim = NpcChatterService:GetName(Victim) or "a villager",
				["Victim.Gender"] = NpcChatterService:GetGender(Victim),
			})
		end
	end
	AlertBystanders(Incident, Shot.Origin, Shot.Witnesses)
end

-- A shot that hit nobody but landed right by someone. Nobody was hurt: those who saw who it was point
-- them out to the guards.
function NpcShotService:Miss(Shooter: Model, Origin: Vector3, Position: Vector3, Firearm: boolean)
	local Player = Players:GetPlayerFromCharacter(Shooter)
	local Target: Model? = nil
	for _, Npc in NpcChatterService:GetMembers() do
		if IsAlive(Npc) and Distance(Npc, Position) <= NearMissRadius and LayerService:CanSee(Npc, Shooter)
			and not CrimeService:IsOutlaw(Npc) and not CrimeService:Knows(Npc, Shooter) then
			Target = Npc
			break
		end
	end
	local Village = Target and NpcChatterService:GetVillage(Target)
	if not Player or not Village then
		return
	end

	local Incident = OpenIncident(Village, nil, Position, Origin, Firearm)
	if #FindWitnesses(Village, Target, Shooter) > 0 then
		Incident.Pointed[Player] = os.clock()
	end
	AlertBystanders(Incident, Origin, {})
end

local function GetLastShot(Victim: Model, Attacker: Model): Shot?
	local Shot = LastShots[Victim]
	return if Shot and Shot.Shooter == Attacker and os.clock() - Shot.Time <= ShotMemorySeconds then Shot else nil
end

-- Those who know that Attacker just shot Victim; nil when no shot of theirs just hit it.
function NpcShotService:GetWitnesses(Victim: Model, Attacker: Model): { Model }?
	local Shot = GetLastShot(Victim, Attacker)
	return if Shot then Shot.Witnesses else nil
end

-- Attacker just shot Victim, and Victim has no idea who it was.
function NpcShotService:IsUnseen(Victim: Model, Attacker: Model): boolean
	local Shot = GetLastShot(Victim, Attacker)
	return Shot ~= nil and table.find(Shot.Witnesses, Victim) == nil
end

-- The watch is done with the player over the village's incident. Full when they answered for it, and
-- not just for the weapon they carry.
function NpcShotService:Settle(Npc: Model, Player: Player, Full: boolean)
	local Incident = GetIncident(NpcChatterService:GetVillage(Npc))
	if Incident then
		Incident.Settled[Player] = if Full then "Full" else "Back"
		Incident.Pointed[Player] = nil
	end
end

local function IsFresh(Incident: Incident): boolean
	return os.clock() - Incident.Time <= FreshSeconds
end

-- "Drawn" for a weapon in hand soon after the shot, "Carried" for one that only raises questions, nil
-- for nothing to ask about.
local function GetSuspicion(Incident: Incident, Player: Player, Character: Model): string?
	local Settled = Incident.Settled[Player]
	if Settled == "Full" or Character:GetAttribute("Bow") == nil then
		return nil
	end

	local Pointed = os.clock() - (Incident.Pointed[Player] or -math.huge) <= PointedSeconds
	if Pointed or (Character:GetAttribute("BowEquipped") and IsFresh(Incident)) then
		return "Drawn"
	end
	return if Settled then nil else "Carried"
end

local function IsFirearm(Character: Model): boolean
	return Character:GetAttribute("Bow") == "Tanegashima"
end

-- A guard (or the ronin that was shot) goes up to the player about it.
local function Confront(Npc: Model, Incident: Incident, Player: Player, Character: Model, Drawn: boolean)
	StopSearch(Npc)
	NpcJusticeService:StartArcher(Npc, Player, Incident.Victim, Drawn, GetWeaponName(IsFirearm(Character)))
end

-- What Npc makes of the player now that it is on the lookout. True when it went for them.
local function Inspect(Npc: Model, Role: string, Incident: Incident, Player: Player, Character: Model): boolean
	local Suspicion = GetSuspicion(Incident, Player, Character)
	if Role == "Villager" then
		if Suspicion == "Drawn" and not Incident.Pointed[Player] and Notices(Npc, Character, VillagerRadius) then
			Incident.Pointed[Player] = os.clock()
			NpcSpeechService:SayLine(Npc, "VillagerPointsShooter")
		end
		return false
	end
	-- A ronin only cares about who shot it.
	if Role == "Ronin" and Npc ~= Incident.Victim then
		return false
	end

	if not Suspicion then
		if Role == "Guard" and Character:GetAttribute("Bow") == nil and Rolls:NextNumber() < WarnChance
			and not Searching[Npc] and Notices(Npc, Character, CarriedRadius) then
			NpcSpeechService:SayLine(Npc, "GuardWarnsShooter")
		end
		return false
	end

	local Drawn = Suspicion == "Drawn"
	local Told = Role == "Guard" and Incident.Pointed[Player] ~= nil
		and Distance(Npc, Character:GetPivot().Position) <= PointedRadius
	if not Told and not Notices(Npc, Character, if Drawn then DrawnRadius else CarriedRadius) then
		return false
	end
	Confront(Npc, Incident, Player, Character, Drawn)
	return true
end

local function CanBeAsked(Player: Player, Character: Model?): boolean
	return IsAlive(Character) and not (Character :: Model):GetAttribute("Downed")
		and not (Character :: Model):GetAttribute("Bounted") and NpcJusticeService:GetKind(Player) == nil
end

-- Those who know of the incident look at every player around, the closest NPC first.
local function WatchPlayer(Incident: Incident, Player: Player, Character: Model)
	local Position = Character:GetPivot().Position
	local Near: { Model } = {}
	for Npc in Incident.Watchers do
		local Busy = NpcChatterService:IsEngaged(Npc) or NpcTemperService:IsActing(Npc)
		if IsAble(Npc) and (Searching[Npc] or not Busy) and Distance(Npc, Position) <= PointedRadius
			and not CrimeService:Knows(Npc, Character) then
			table.insert(Near, Npc)
		end
	end
	table.sort(Near, function(First: Model, Second: Model): boolean
		return Distance(First, Position) < Distance(Second, Position)
	end)

	for _, Npc in Near do
		if Inspect(Npc, NpcChatterService:GetRole(Npc) or "Villager", Incident, Player, Character) then
			return
		end
	end
end

local function Watch()
	for Village, Incident in Incidents do
		if os.clock() - Incident.Time > AlertSeconds then
			Incidents[Village] = nil
			continue
		end

		for _, Player in Players:GetPlayers() do
			local Character = Player.Character
			if CanBeAsked(Player, Character) then
				WatchPlayer(Incident, Player, Character :: Model)
			end
		end
	end

	task.delay(TickSeconds, Watch)
end

function NpcShotService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	LayerService = Knit.GetService("LayerService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function NpcShotService.KnitStart()
	-- An alarm or a fight took the NPC off its search.
	NpcChatterService:OnLeave(function(Npc: Model)
		if Searching[Npc] then
			Searching[Npc] = nil
			NpcTemperService:SetActing(Npc, false)
		end
	end)

	Players.PlayerRemoving:Connect(function(Player: Player)
		for _, Incident in Incidents do
			Incident.Pointed[Player] = nil
			Incident.Settled[Player] = nil
		end
	end)

	task.delay(TickSeconds, Watch)
end

return NpcShotService
