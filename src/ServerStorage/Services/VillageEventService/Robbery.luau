local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)
local Cast = require(ServerStorage.Services.Services.VillageEventService.Cast)

-- A ronin of the village robs a villager. It mostly picks someone with no guard around, takes the purse
-- and slips away; now and then it doesn't care who is watching. From the moment it draws it is an outlaw
-- (CrimeService): a guard who sees it, or hears of it from someone who ran, goes after it, and it runs or
-- fights them. Beaten by the guards it is killed or thrown out of the village. A player who strikes it
-- commits no crime: bringing it down earns the villager's thanks and a reward.
local Robbery = {}

type Values = { [string]: string }

type Case = {
	Village: string,
	Thief: Model,
	Victim: Model,
	Values: Values,
	-- It robs in plain sight and stands up to the guards, instead of running from them.
	Brazen: boolean,
	Took: boolean,
	-- It took the purse with nobody after it: to anyone it passes now it is just another ronin.
	Clean: boolean,
	Escaping: boolean,
	-- When it was last fighting, or seen by someone after it.
	LastTrouble: number,
	-- Guards it already turned on, and villagers who already looked (each only gets one look).
	Faced: { [Model]: boolean },
	Looked: { [Model]: boolean },
	Warned: boolean,
	-- The last one to strike the thief, and the last player who did.
	Striker: Model?,
	Rescuer: Player?,
	-- The player the thief is fighting, and when they last struck it.
	Opponent: Player?,
	LastStruck: number,
}

local SearchRadius = 150
-- How far from it a ronin looks for a victim, at first and when a guard watches the one it follows.
local StalkRadius = 90
-- A guard this close would hear it, even without seeing it.
local CloseRadius = 25
local BrazenChance = 0.22
local StalkReach = 35
-- How long it follows the villager around, waiting for the guards to be out of the way.
local StalkSeconds = 90
local HoldupReach = 5
local TickSeconds = 0.4
local MaxSeconds = 210
local GuardSight = 60
local VillagerSight = 35
-- How likely a villager who sees it runs to raise the alarm, rather than look the other way.
local AlarmChance = 0.1
local FaceRadius = 24
local StruggleChance = 0.6
local WarnRadius = 16
local VictimGap = 22
local EscapeDistance = 200
-- Nobody after it for this long and the thief got away.
local LostSeconds = 25
-- How long the villager it robbed unseen stays quiet, unless the thief is that far away already.
local ShockSeconds = 12
local SafeDistance = 90
local OpponentLoseRadius = 80
-- A player this far away, sword sheathed, who hasn't struck for this long is no longer in the fight.
local BackOffRadius = 14
local BackOffSeconds = 3
-- How likely guards kill the thief they brought down, and how long they get to do it.
local KillChance = 0.55
local KillSeconds = 15
local ThanksRadius = 90
local ThanksReach = 6
local RescueTrust = 25
local Reward = NumberRange.new(90, 160)
local HoldBeatenSeconds = 15
local BanishSeconds = 90
local BanishDistance = 160
local UnseenRadius = 110
local KickSeconds = KickConfig.HitDelay + KickConfig.Duration

local Cases: { [Model]: Case } = {}
local Rolls = Random.new()

local CrimeService
local DamageService
local NpcChatterService
local NpcMemoryService
local NpcRewardLimitService
local NpcSpeechService
local NpcTemperService
local TetsuService
local VillageStandingService
local WanderingNpcService
local WeaponService

-- Whether a guard could see something happen to the NPC.
local function IsWatched(Village: string, Npc: Model): boolean
	for _, Guard in NpcChatterService:GetMembers(Village, "Guard") do
		if Cast.CanAct(Guard) and (Cast.Distance(Guard, Npc) <= CloseRadius or CrimeService:CanSee(Guard, Npc, GuardSight)) then
			return true
		end
	end
	return false
end

-- The closest villager to Center with a guard watching when the thief is Brazen, with none otherwise.
local function FindVictim(Village: string, Center: Model, Radius: number, Brazen: boolean): Model?
	for _, Npc in Cast.FindFree(Village, "Villager", Center, Radius) do
		if IsWatched(Village, Npc) == Brazen then
			return Npc
		end
	end
	return nil
end

-- The ronin and the villager to play it, near the player: those who have the shortest way to each other,
-- since a guard may turn up while the ronin walks.
local function FindPair(Village: string, Center: Model, Brazen: boolean): (Model?, Model?)
	local Thief: Model?, Victim: Model?
	local Shortest = math.huge
	for _, Ronin in Cast.FindFree(Village, "Ronin", Center, SearchRadius) do
		local Villager = FindVictim(Village, Ronin, StalkRadius, Brazen)
		local Way = if Villager then Cast.Distance(Ronin, Villager) else math.huge
		if Way < Shortest then
			Thief, Victim, Shortest = Ronin, Villager, Way
		end
	end
	return Thief, Victim
end

local function IsArmed(Character: Model): boolean
	return Character:GetAttribute("WeaponEquipped") == true or Character:GetAttribute("BowEquipped") == true
end

-- Whether someone after the thief is still a danger to it.
local function IsPursued(Case: Case): boolean
	for _, Guard in NpcChatterService:GetMembers(Case.Village, "Guard") do
		if Cast.CanAct(Guard) and CrimeService:Knows(Guard, Case.Thief)
			and CrimeService:CanSee(Guard, Case.Thief, GuardSight) then
			return true
		end
	end
	return false
end

-- Sheathes the sword and has the thief run for it, until something else holds it.
local function Escape(Case: Case)
	local Thief = Case.Thief
	Cast.StopFighting(Thief)
	if Case.Escaping or not (Cast.IsHeld(Thief) or Cast.Hold(Thief)) then
		return
	end

	Case.Escaping = true
	NpcChatterService:SetFocus(Thief, nil)
	task.spawn(function()
		WeaponService:Equip(Thief, false, 0.5)
	end)
	task.spawn(function()
		Cast.GoFar(Thief, EscapeDistance, true)
		Case.Escaping = false
	end)
end

-- Guards who see the robber go after it; some of the villagers who do run for help.
local function LookAround(Case: Case)
	local Thief = Case.Thief
	for _, Npc in NpcChatterService:GetMembers(Case.Village) do
		local Role = NpcChatterService:GetRole(Npc)
		if Npc == Thief or Npc == Case.Victim or Role == "Ronin" or Case.Looked[Npc] or not Cast.CanAct(Npc)
			or CrimeService:Knows(Npc, Thief)
			or not CrimeService:CanSee(Npc, Thief, if Role == "Guard" then GuardSight else VillagerSight) then
			continue
		end

		if Role == "Guard" then
			NpcSpeechService:SayLine(Npc, "GuardStopsRobber", Case.Values)
			CrimeService:Accuse(Npc, Thief)
		else
			Case.Looked[Npc] = true
			if Rolls:NextNumber() < AlarmChance then
				CrimeService:Accuse(Npc, Thief)
			end
		end
	end
end

-- A brazen robber turns on the guards who come for it; a careful one only once cornered (it strikes back
-- when struck, see CrimeService:Report).
local function FaceGuards(Case: Case)
	local Thief = Case.Thief
	for _, Guard in NpcChatterService:GetMembers(Case.Village, "Guard") do
		if not CrimeService:Knows(Guard, Thief) then
			continue
		end

		if Guard:GetAttribute("Downed") or not Cast.IsAlive(Guard) then
			-- It leaves the ones on the ground alone.
			CrimeService:Forget(Thief, Guard)
			Case.Faced[Guard] = nil
		elseif Case.Brazen and not Case.Faced[Guard] and Cast.Distance(Guard, Thief) <= FaceRadius then
			Case.Faced[Guard] = true
			NpcSpeechService:SayLine(Thief, "RobberFacesGuard", Case.Values)
			CrimeService:Challenge(Thief, Guard)
		end
	end
end

-- Tells a player coming at it sword in hand to stay out of it.
local function WarnPlayers(Case: Case)
	if Case.Warned or not Cast.IsHeld(Case.Thief) then
		return
	end
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Cast.CanAct(Character) and IsArmed(Character :: Model) and Cast.Distance(Character :: Model, Case.Thief) <= WarnRadius then
			Case.Warned = true
			NpcSpeechService:SayLine(Case.Thief, "RobberWarnsPlayer", Case.Values, { Case.Victim })
			return
		end
	end
end

-- The player put the sword away and stepped back: they are leaving the fight.
local function HasBackedOff(Case: Case, Character: Model): boolean
	return not IsArmed(Character) and Cast.Distance(Character, Case.Thief) > BackOffRadius
		and os.clock() - Case.LastStruck > BackOffSeconds
end

-- The thief beat the player who stood up to it, or lost them, or they gave up the fight: it leaves them be (see Pursue).
local function CheckOpponent(Case: Case)
	local Opponent = Case.Opponent
	if not Opponent then
		return
	end

	local Character = Opponent.Character
	local Beaten = not Cast.CanAct(Character)
	if not Beaten and Cast.Distance(Character :: Model, Case.Thief) <= OpponentLoseRadius
		and not HasBackedOff(Case, Character :: Model) then
		return
	end

	Case.Opponent = nil
	if Character then
		CrimeService:Forget(Case.Thief, Character)
	end
	if Beaten then
		NpcSpeechService:SayLine(Case.Thief, "RobberBeatsPlayer", Case.Values)
	end
end

local function Watch(Case: Case)
	while Cases[Case.Thief] == Case and Cast.CanAct(Case.Thief) do
		if not Case.Clean then
			LookAround(Case)
		end
		FaceGuards(Case)
		WarnPlayers(Case)
		CheckOpponent(Case)
		if IsPursued(Case) or Case.Opponent then
			Case.LastTrouble = os.clock()
		end
		task.wait(TickSeconds)
	end
end

-- The villager struggles, is kicked for it and gives in.
local function Struggle(Case: Case, Group: { Model }): boolean
	local Thief, Victim = Case.Thief, Case.Victim
	if not Cast.Speak(Victim, "RobberyRefuse", Case.Values, Group) or not Cast.Speak(Thief, "RobberyKick", Case.Values, Group) then
		return false
	end

	if Cast.WalkUp(Thief, Victim, 3.5) then
		NpcTemperService:WarningKick(Thief)
		task.wait(KickSeconds)
	end
	return Cast.WaitUntilStanding(Victim, 5)
end

-- False when something cut it short before the purse changed hands.
local function HoldUp(Case: Case): boolean
	local Thief, Victim = Case.Thief, Case.Victim
	local Group = { Thief, Victim }
	NpcSpeechService:SayLine(Thief, "RobberyDemand", Case.Values, Group)
	WeaponService:Equip(Thief, true)

	local Nature = NpcTemperService:GetNature(Victim)
	if (Nature == "Brave" or Nature == "Proud") and Rolls:NextNumber() < StruggleChance then
		if not Struggle(Case, Group) then
			return false
		end
	elseif not Cast.Speak(Victim, "RobberyPlead", Case.Values, Group) then
		return false
	end

	if not Cast.Speak(Thief, "RobberyPress", Case.Values, Group) or not Cast.Speak(Victim, "RobberyPay", Case.Values, Group) then
		return false
	end
	NpcSpeechService:WaitTurn(Group)
	return Cast.IsHeld(Thief) and Cast.IsHeld(Victim)
end

-- Whether anyone but the victim knows what the thief is up to.
local function IsFoundOut(Case: Case): boolean
	for _, Npc in NpcChatterService:GetMembers(Case.Village) do
		if CrimeService:Knows(Npc, Case.Thief) then
			return true
		end
	end
	return Case.Opponent ~= nil
end

-- The purse is gone and the thief makes off. If someone is on to it the villager runs for the guards at
-- once; otherwise it only dares to shout once the thief is far, and it gets around by gossip.
local function TakePurse(Case: Case)
	local Thief, Victim = Case.Thief, Case.Victim
	Case.Took = true
	Case.Clean = not IsFoundOut(Case)
	VillageStandingService:RecordAt("Robbery", Victim, nil, Case.Values)
	NpcSpeechService:SayLine(Thief, "RobberyLeave", Case.Values, { Victim })
	Escape(Case)

	local Deadline = os.clock() + (if Case.Clean then ShockSeconds else 3)
	while os.clock() < Deadline and Cast.IsHeld(Victim) and Cast.Distance(Victim, Thief) < SafeDistance do
		task.wait(TickSeconds)
	end
	if not Cast.IsHeld(Victim) then
		return
	end

	Cast.Release(Victim)
	if Case.Clean then
		NpcSpeechService:SayLine(Victim, "VillagerWitnessRobbery")
	else
		CrimeService:Accuse(Victim, Thief)
	end
end

-- Someone took the thief on before it had the purse: the villager gets out of the way.
local function StandAside(Case: Case)
	if Cast.IsHeld(Case.Victim) then
		NpcSpeechService:SayLine(Case.Victim, "RobberyStandsAside", Case.Values)
		Cast.BackOff(Case.Victim, Case.Thief, VictimGap)
	end
end

local function Thank(Case: Case, Player: Player, Line: string)
	local Victim, Character = Case.Victim, Player.Character
	if not Character or not Cast.CanAct(Victim) or Cast.Distance(Victim, Character) > ThanksRadius then
		return
	end

	NpcChatterService:Leave(Victim)
	if Cast.Hold(Victim, Character) then
		if Cast.WalkUp(Victim, Character, ThanksReach, true) then
			Cast.Speak(Victim, Line, Case.Values, { Victim })
		end
		Cast.Release(Victim, 6)
	end
end

local function OnRescued(Case: Case, Player: Player)
	Case.Values.Name = VillageStandingService:GetName(Player)

	-- A player who did plenty for the village lately gets thanks and nothing else.
	local Unrewarded = NpcRewardLimitService:IsReached(Player)
	VillageStandingService:RecordAt("Rescue", Case.Victim, Player, Case.Values, Unrewarded)
	if Unrewarded then
		Thank(Case, Player, "RobberyThanksOnly")
		return
	end

	TetsuService:AddTetsu(Player, Rolls:NextInteger(Reward.Min, Reward.Max))
	NpcMemoryService:AddTrust(Case.Victim, Player, RescueTrust)
	Thank(Case, Player, if Case.Took then "RobberyThanksPurse" else "RobberyThanks")
end

-- The guards have the thief on the ground. True once it is dead.
local function FinishOff(Case: Case): boolean
	local Deadline = os.clock() + KillSeconds
	while os.clock() < Deadline and Cast.IsAlive(Case.Thief) and Case.Thief:GetAttribute("Downed") do
		task.wait(TickSeconds)
	end
	return not Cast.IsAlive(Case.Thief)
end

local function IsUnseen(Npc: Model): boolean
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and Cast.Distance(Character, Npc) < UnseenRadius then
			return false
		end
	end
	return true
end

-- Takes the thief out of the fight, trying again while the last blows still land on it.
local function HoldBeaten(Thief: Model): boolean
	local Deadline = os.clock() + HoldBeatenSeconds
	while Cast.CanAct(Thief) and os.clock() < Deadline do
		CrimeService:Calm(Thief)
		Cast.StopFighting(Thief)
		if Cast.WaitUntilStanding(Thief, 5) and Cast.Hold(Thief) then
			return true
		end
		task.wait(TickSeconds)
	end
	return false
end

-- Beaten and let live, the ronin walks out of the village and does not come back; another takes its
-- place in time.
local function Banish(Thief: Model, Values: Values)
	while Cast.IsAlive(Thief) and Thief:GetAttribute("Downed") do
		task.wait(1)
	end
	if not HoldBeaten(Thief) then
		return
	end

	NpcSpeechService:SayLine(Thief, "RobberBanished", Values)
	WeaponService:Equip(Thief, false, 1)
	local Deadline = os.clock() + BanishSeconds
	while Cast.IsHeld(Thief) and os.clock() < Deadline do
		if IsUnseen(Thief) then
			WanderingNpcService:Retire(Thief)
			return
		end
		Cast.GoFar(Thief, BanishDistance, false)
		task.wait(1)
	end
	Cast.Release(Thief)
end

-- The thief went down, to a player or to the guards.
local function OnBeaten(Case: Case)
	local Thief = Case.Thief
	local Rescuer = Case.Rescuer
	local Striker = Case.Striker
	local Guard = if Striker and NpcChatterService:GetRole(Striker) == "Guard" then Striker else nil
	if Guard then
		Case.Values.Guard = NpcChatterService:GetName(Guard) or "a guard"
	end

	if not Rescuer and Guard and Rolls:NextNumber() < KillChance and FinishOff(Case) then
		VillageStandingService:RecordAt("RobberKilled", Guard, nil, Case.Values)
		NpcSpeechService:SayLine(Guard, "GuardKilledRobber", Case.Values)
		return
	end

	-- Nobody goes on striking it, nor it them.
	CrimeService:Pardon(Thief)
	CrimeService:Calm(Thief)
	if Rescuer and Rescuer.Parent == Players then
		OnRescued(Case, Rescuer)
	elseif Guard then
		VillageStandingService:RecordAt("RobberCaught", Guard, nil, Case.Values)
		NpcSpeechService:SayLine(Guard, "GuardCaughtRobber", Case.Values)
	end
	Banish(Thief, Case.Values)
end

-- Follows the thief until it is beaten, dead or away.
local function Pursue(Case: Case)
	local Thief = Case.Thief
	local Deadline = os.clock() + MaxSeconds
	Case.LastTrouble = os.clock()
	while Cast.CanAct(Thief) and os.clock() < Deadline and os.clock() - Case.LastTrouble < LostSeconds do
		-- Out of the fight with nobody left to face, it runs.
		local Fighting = CrimeService:GetFreshestAttacker(Thief) ~= nil
		if not Fighting and not Case.Escaping then
			Escape(Case)
		end
		task.wait(TickSeconds)
	end
end

local function Close(Case: Case)
	local Thief = Case.Thief
	Cases[Thief] = nil
	CrimeService:SetOutlaw(Thief, false)
	Cast.Release(Thief)
	Cast.Release(Case.Victim)
	if Cast.CanAct(Thief) then
		WeaponService:Equip(Thief, false, 0.5)
	end
end

local function SetVictim(Case: Case, Victim: Model)
	Case.Victim = Victim
	Cast.AddPerson(Case.Values, "Victim", Victim)
end

-- The victim stops for a moment and the thief walks up to it. False, letting it go, when it got away or
-- a guard turned up (a brazen thief doesn't care).
local function Corner(Case: Case): boolean
	local Thief, Victim = Case.Thief, Case.Victim
	if not Cast.IsFree(Victim) or not Cast.Hold(Victim) then
		return false
	end
	if Cast.WalkUp(Thief, Victim, HoldupReach) and Cast.IsHeld(Victim)
		and (Case.Brazen or not IsWatched(Case.Village, Victim)) then
		NpcChatterService:SetFocus(Victim, Thief)
		return true
	end

	Cast.Release(Victim)
	return false
end

-- Goes after the victim, who goes about its day, until the thief has it to itself; with a guard watching
-- it tries someone else. False when the moment never comes.
local function Stalk(Case: Case): boolean
	local Thief = Case.Thief
	local Deadline = os.clock() + StalkSeconds
	while os.clock() < Deadline and Cast.IsHeld(Thief) do
		if Cast.WalkUp(Thief, Case.Victim, StalkReach, true)
			and (Case.Brazen or not IsWatched(Case.Village, Case.Victim)) and Corner(Case) then
			return true
		end

		local Better = FindVictim(Case.Village, Thief, StalkRadius, Case.Brazen)
		if Better then
			SetVictim(Case, Better)
		end
		task.wait(1)
	end
	return false
end

local function Run(Case: Case)
	local Thief = Case.Thief
	if not Stalk(Case) then
		Cast.Release(Thief)
		return
	end

	NpcChatterService:SetFocus(Thief, Case.Victim)
	Cases[Thief] = Case
	CrimeService:SetOutlaw(Thief, true)
	task.spawn(Watch, Case)
	if HoldUp(Case) then
		TakePurse(Case)
	else
		StandAside(Case)
	end

	Pursue(Case)
	if Cast.IsAlive(Thief) and Thief:GetAttribute("Downed") then
		OnBeaten(Case)
	end
	Close(Case)
end

function Robbery.Start(Village: string, Player: Player): (() -> ())?
	local Character = Player.Character
	if not Character then
		return nil
	end

	local Brazen = Rolls:NextNumber() < BrazenChance
	local Thief, Victim = FindPair(Village, Character, Brazen)
	if not Victim or not Thief or not Cast.Hold(Thief) then
		return nil
	end

	local Values: Values = {}
	Cast.AddPerson(Values, "Culprit", Thief)
	Cast.AddPerson(Values, "Victim", Victim)
	local Case: Case = {
		Village = Village,
		Thief = Thief,
		Victim = Victim,
		Values = Values,
		Brazen = Brazen,
		Took = false,
		Clean = false,
		Escaping = false,
		LastTrouble = 0,
		Faced = {},
		Looked = {},
		Warned = false,
		Striker = nil,
		Rescuer = nil,
		Opponent = nil,
		LastStruck = 0,
	}
	return function()
		Run(Case)
	end
end

local function OnDamaged(Character: Model, Attacker: Model?)
	local Case = Cases[Character]
	if not Case or not Attacker then
		return
	end

	Case.Striker = Attacker
	local Player = Players:GetPlayerFromCharacter(Attacker)
	if Player then
		Case.Rescuer = Player
		Case.Opponent = Player
		Case.LastStruck = os.clock()
	end
end

function Robbery.Init()
	CrimeService = Knit.GetService("CrimeService")
	DamageService = Knit.GetService("DamageService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcRewardLimitService = Knit.GetService("NpcRewardLimitService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	TetsuService = Knit.GetService("TetsuService")
	VillageStandingService = Knit.GetService("VillageStandingService")
	WanderingNpcService = Knit.GetService("WanderingNpcService")
	WeaponService = Knit.GetService("WeaponService")

	DamageService:ObserveDamage(OnDamaged)
end

return Robbery
