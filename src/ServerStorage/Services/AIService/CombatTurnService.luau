local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local PressureConfigs = require(ServerStorage.Services.Services.AIService.PressureConfigs)
local Validate = require(ReplicatedStorage.Shared.Validate)

-- Whose turn it is to strike a player, shared by the Runners. Each player has a ticket: of everyone on
-- them a couple press in and the others wait farther out, they strike one at a time, and the whole group
-- holds back for a moment when the player is hit or parries. One enemy alone fights at its own pace.
-- Every blow the player blocks or parries raises the group's pressure (PressureConfigs), and the damage it
-- deals them raises it even more: the strikes come faster, until two overlap. Only getting out of reach
-- brings it down again.
-- Whoever is striking carries the Striking tag, so the player's client can turn the guard to it, and the
-- player's character has UnderAttack set for as long as anyone standing is on them.
local CombatTurnService = Knit.CreateService({
	Name = "CombatTurnService",
	Client = {},
})

type Engagement = {
	SeenAt: number,
	ReadyAt: number,
	RoleAt: number?,
	WaitingSince: number,
	HasStruck: boolean,
	EndedAt: number,
	Pressure: string,
}
type Turn = { Preparing: boolean, HeldUntil: number, Connections: { RBXScriptConnection } }
type ParryCounter = { Defender: Model, ReadyAt: number, ExpiresAt: number }
type Ticket = {
	Engaged: { [Model]: Engagement },
	Turns: { [Model]: Turn },
	NextAt: number,
	Last: Model?,
	ParryCounter: ParryCounter?,
	-- From 0, calm, to 1, the fastest pace.
	Heat: number,
	Pressure: string,
	PressedAt: number,
	CooledAt: number,
	Watched: boolean,
}
type Stun = { Attacker: Model, Until: number }
type CombatConfig = { AttackDistance: number, Pressure: string?, ContinuousAttacks: boolean? }

-- Someone farther than this from the player, or not heard from for this long, is not in the group.
local EngageDistance = 20
local EngageSeconds = 1.5

-- How many press in at once, calm and under pressure, and how long one does it before another takes over.
local CalmAggressive = 2
local HotAggressive = 3
local RoleSeconds = 4
local IdleRoleSeconds = 6

-- Seconds between the starts of two strikes: for a group, for a crowd, and for either at full pressure.
local GroupGap = NumberRange.new(1.8, 2.4)
local CrowdGap = NumberRange.new(1.6, 2.2)
local PeakGap = NumberRange.new(0.7, 0.95)
local CrowdSize = 4

-- From this much pressure on, a strike may start before the last one is over.
local HotHeat = 0.6
local HotStrikers = 2

-- The player gives ground with nobody this close to them, and the pressure falls after a short grace.
local PressDistance = 12
local PressGrace = 0.75
local DefaultPressure = "Ronin"

-- How long the whole group holds back after each of these happens to the player: Min at full pressure,
-- Max while calm.
local HitPause = NumberRange.new(1.1, 1.5)
local DeflectedPause = NumberRange.new(0.85, 1.05)
local ParryPause = NumberRange.new(0.1, 1)
local RecoverPause = 0.8
local ParryCounterDelay = 0.5
local ParryCounterWindow = 0.9

-- A turn that somehow never ended is taken back after this long.
local MaxHoldSeconds = 4
local ReadySeconds = 0.3

-- A blow that lands as the swing ends is still that striker's.
local LateBlowSeconds = 0.4
local StunSeconds = 1

local WatchSeconds = 0.5
local StrikingTag = "Striking"
local StrikingAttributes = { "Attack", "StrongAttack", "DashSlashing", "Rolling", "UsingSkillCantAttack" }
local HelplessAttributes = { "PostureBreak", "Ragdoll", "HeavyDeflect" }

local Tickets: { [Model]: Ticket } = {}
local Holders: { [Model]: Ticket } = {}
local Stuns: { [Model]: Stun } = {}
local Rolls = Random.new()

local DamageService
local HitService
local NpcPathService
local WeaponService

local function HasAny(Character: Model, Attributes: { string }): boolean
	for _, Attribute in Attributes do
		if Character:GetAttribute(Attribute) == true then
			return true
		end
	end
	return false
end

local function GetDistance(Character: Model, Target: Model): number
	return (Character:GetPivot().Position - Target:GetPivot().Position).Magnitude
end

local function Mark(Character: Model, Player: Player)
	Character:SetAttribute("StrikeTarget", Player.UserId)
	Character:SetAttribute("StrikeAt", workspace:GetServerTimeNow())
	CollectionService:AddTag(Character, StrikingTag)
end

local function Unmark(Character: Model)
	CollectionService:RemoveTag(Character, StrikingTag)
	Character:SetAttribute("StrikeTarget", nil)
	Character:SetAttribute("StrikeAt", nil)
end

local function Release(Ticket: Ticket, Character: Model)
	local Turn = Ticket.Turns[Character]
	if not Turn then
		return
	end

	for _, Connection in Turn.Connections do
		Connection:Disconnect()
	end
	Ticket.Turns[Character] = nil
	Holders[Character] = nil

	local Engagement = Ticket.Engaged[Character]
	if Engagement then
		Engagement.EndedAt = os.clock()
	end
	Unmark(Character)
end

local function GetTicket(Target: Model): Ticket
	local Ticket = Tickets[Target]
	if Ticket then
		return Ticket
	end

	local New: Ticket = {
		Engaged = {},
		Turns = {},
		NextAt = 0,
		Last = nil,
		Heat = 0,
		Pressure = DefaultPressure,
		PressedAt = 0,
		CooledAt = os.clock(),
		Watched = false,
	}
	Tickets[Target] = New
	Target.Destroying:Connect(function()
		for Character in New.Turns do
			Release(New, Character)
		end
		Tickets[Target] = nil
		Stuns[Target] = nil
	end)
	return New
end

-- Lets the pressure fall for the time the player has spent out of reach.
local function Cool(Ticket: Ticket)
	local Now = os.clock()
	local Resting = Now - math.max(Ticket.CooledAt, Ticket.PressedAt + PressGrace)
	if Resting > 0 then
		Ticket.Heat = math.max(0, Ticket.Heat - Resting / PressureConfigs[Ticket.Pressure].CoolSeconds)
	end
	Ticket.CooledAt = Now
end

local function HeatUp(Ticket: Ticket, Pressure: string, Amount: number)
	Cool(Ticket)
	Ticket.Pressure = Pressure
	Ticket.Heat = math.min(1, Ticket.Heat + Amount)
end

local function GetPause(Ticket: Ticket, Pause: NumberRange): number
	return Pause.Max + (Pause.Min - Pause.Max) * Ticket.Heat
end

local function RollGap(Ticket: Ticket, Count: number): number
	local Calm = if Count >= CrowdSize then CrowdGap else GroupGap
	local Slow, Fast = Rolls:NextNumber(Calm.Min, Calm.Max), Rolls:NextNumber(PeakGap.Min, PeakGap.Max)
	return Slow + (Fast - Slow) * Ticket.Heat
end

local function Settle(Ticket: Ticket, Character: Model)
	local Turn = Ticket.Turns[Character]
	if Turn and not Turn.Preparing and not HasAny(Character, StrikingAttributes) then
		Release(Ticket, Character)
	end
end

local function Hold(Ticket: Ticket, Character: Model, Player: Player): Turn
	local HeldUntil = os.clock() + MaxHoldSeconds
	Mark(Character, Player)

	local Current = Ticket.Turns[Character]
	if Current then
		Current.HeldUntil = HeldUntil
		return Current
	end

	local Previous = Holders[Character]
	if Previous then
		Release(Previous, Character)
		Mark(Character, Player)
	end

	local Turn: Turn = { Preparing = false, HeldUntil = HeldUntil, Connections = {} }
	Ticket.Turns[Character] = Turn
	Ticket.Last = Character
	Holders[Character] = Ticket

	table.insert(Turn.Connections, Character.AttributeChanged:Connect(function()
		Settle(Ticket, Character)
	end))
	table.insert(Turn.Connections, Character.Destroying:Connect(function()
		Release(Ticket, Character)
		Ticket.Engaged[Character] = nil
	end))
	return Turn
end

local function CountTurns(Ticket: Ticket): number
	local Count = 0
	for Character, Turn in Ticket.Turns do
		if os.clock() > Turn.HeldUntil then
			Release(Ticket, Character)
		else
			Count += 1
		end
	end
	return Count
end

-- Drops whoever left the fight, and tells how many are still in it.
local function CountEngaged(Ticket: Ticket, Target: Model): number
	local Now = os.clock()
	local Count = 0
	for Character, Engagement in Ticket.Engaged do
		local Seen = Now - Engagement.SeenAt <= EngageSeconds or Ticket.Turns[Character] ~= nil
		if not Seen or not Character:IsDescendantOf(workspace) or Character:GetAttribute("Died")
			or Character:GetAttribute("Downed") or GetDistance(Character, Target) > EngageDistance then
			Ticket.Engaged[Character] = nil
		else
			Count += 1
		end
	end
	return Count
end

-- Keeps UnderAttack on Target until nobody is left in the fight.
local function WatchFight(Ticket: Ticket, Target: Model)
	if Ticket.Watched then
		return
	end

	Ticket.Watched = true
	Target:SetAttribute("UnderAttack", true)

	local function Check()
		if Tickets[Target] ~= Ticket then
			return
		end
		if CountEngaged(Ticket, Target) > 0 then
			task.delay(WatchSeconds, Check)
			return
		end

		Ticket.Watched = false
		Target:SetAttribute("UnderAttack", false)
	end
	task.delay(WatchSeconds, Check)
end

local function GiveRole(Engagement: Engagement)
	Engagement.RoleAt = os.clock()
	Engagement.HasStruck = false
end

local function TakeRole(Engagement: Engagement)
	Engagement.RoleAt = nil
	Engagement.WaitingSince = os.clock()
end

local function GetLongestWaiting(Ticket: Ticket): Engagement?
	local Longest: Engagement? = nil
	for _, Engagement in Ticket.Engaged do
		if not Engagement.RoleAt and (not Longest or Engagement.WaitingSince < Longest.WaitingSince) then
			Longest = Engagement
		end
	end
	return Longest
end

-- The one that has pressed in the longest, but never the one in the middle of a strike.
local function GetOldestRole(Ticket: Ticket): Engagement?
	local Oldest: Engagement? = nil
	for Character, Engagement in Ticket.Engaged do
		if Engagement.RoleAt and not Ticket.Turns[Character]
			and (not Oldest or Engagement.RoleAt < (Oldest.RoleAt :: number)) then
			Oldest = Engagement
		end
	end
	return Oldest
end

local function UpdateRoles(Ticket: Ticket)
	local Pressing = 0
	for _, Engagement in Ticket.Engaged do
		if Engagement.RoleAt then
			Pressing += 1
		end
	end

	local MaxAggressive = if Ticket.Heat >= HotHeat then HotAggressive else CalmAggressive
	while Pressing > MaxAggressive do
		local Oldest = GetOldestRole(Ticket)
		if not Oldest then
			return
		end
		TakeRole(Oldest)
		Pressing -= 1
	end

	while Pressing < MaxAggressive do
		local Waiting = GetLongestWaiting(Ticket)
		if not Waiting then
			return
		end
		GiveRole(Waiting)
		Pressing += 1
	end

	local Waiting = GetLongestWaiting(Ticket)
	local Oldest = Waiting and GetOldestRole(Ticket)
	if not Waiting or not Oldest then
		return
	end

	local Held = os.clock() - (Oldest.RoleAt :: number)
	if Held >= (if Oldest.HasStruck then RoleSeconds else IdleRoleSeconds) then
		TakeRole(Oldest)
		GiveRole(Waiting)
	end
end

local function Engage(Ticket: Ticket, Character: Model, Ready: boolean, Pressure: string): Engagement
	local Now = os.clock()
	local Engagement = Ticket.Engaged[Character]
	if not Engagement then
		Engagement = {
			SeenAt = Now,
			ReadyAt = 0,
			RoleAt = nil,
			WaitingSince = Now,
			HasStruck = false,
			EndedAt = 0,
			Pressure = Pressure,
		}
		Ticket.Engaged[Character] = Engagement
	end

	Engagement.SeenAt = Now
	if Ready then
		Engagement.ReadyAt = Now
	end
	return Engagement
end

-- Another one pressing in could strike right now, so the last one to strike lets it.
local function IsAnotherReady(Ticket: Ticket, Character: Model): boolean
	local Now = os.clock()
	for Other, Engagement in Ticket.Engaged do
		if Other ~= Character and Engagement.RoleAt and Now - Engagement.ReadyAt <= ReadySeconds then
			return true
		end
	end
	return false
end

local function CanTakeTurn(Ticket: Ticket, Character: Model, Target: Model, Engagement: Engagement): boolean
	local Now = os.clock()
	if HasAny(Target, HelplessAttributes) then
		Ticket.NextAt = math.max(Ticket.NextAt, Now + RecoverPause)
		return false
	end

	local MaxStrikers = if Ticket.Heat >= HotHeat then HotStrikers else 1
	return not Ticket.Turns[Character] and CountTurns(Ticket) < MaxStrikers
		and Now >= Ticket.NextAt and Engagement.RoleAt ~= nil and Validate:CanAttack(Character)
		and (Ticket.Last ~= Character or not IsAnotherReady(Ticket, Character))
end

-- Runs Strike, which may yield before the blow, and keeps the turn until the swing is over. A turn in
-- which nothing was swung costs the group nothing.
local function RunTurn(Ticket: Ticket, Character: Model, Player: Player, Ready: boolean, Gap: number, Strike: () -> ())
	local Previous = Ticket.NextAt
	local Next = math.max(Previous, os.clock() + Gap)
	if Ready then
		Hold(Ticket, Character, Player).Preparing = true
		Ticket.NextAt = Next
	end

	Strike()

	if not Character:IsDescendantOf(workspace) then
		return
	end

	-- A dash starts from beyond reach, so only now is it known to be a strike.
	local Swinging = HasAny(Character, StrikingAttributes)
	if Swinging then
		Ticket.NextAt = math.max(Ticket.NextAt, Next)
	elseif Ticket.NextAt == Next then
		Ticket.NextAt = Previous
	end

	local Turn = Ticket.Turns[Character]
	if Swinging and not Turn then
		Turn = Hold(Ticket, Character, Player)
	end
	if not Turn then
		return
	end

	Turn.Preparing = false
	if Swinging then
		local Engagement = Ticket.Engaged[Character]
		if Engagement then
			Engagement.HasStruck = true
		end
	end
	Settle(Ticket, Character)
end

-- Nil means no counter is pending. False leaves the opportunity open until the defender can swing.
function CombatTurnService:TryParryCounter(Character: Model, Target: Model, AttackDistance: number): boolean?
	local Ticket = Tickets[Target]
	local Counter = Ticket and Ticket.ParryCounter
	if not Ticket or not Counter then
		return nil
	end

	local Now = os.clock()
	if Now >= Counter.ExpiresAt or Counter.Defender:GetAttribute("Died")
		or not Counter.Defender:IsDescendantOf(workspace) then
		Ticket.ParryCounter = nil
		return nil
	end
	if Counter.Defender ~= Character then
		return nil
	end

	local Player = Players:GetPlayerFromCharacter(Target)
	if not Player or Target:GetAttribute("Downed") or not DamageService:CanDamage(Target, Character) then
		Ticket.ParryCounter = nil
		return nil
	end
	if Now < Counter.ReadyAt or GetDistance(Character, Target) > AttackDistance
		or HasAny(Target, HelplessAttributes) or HasAny(Character, StrikingAttributes)
		or not Validate:CanAttack(Character) or CountTurns(Ticket) > 0
		or NpcPathService:GetObstruction(Character, Target:GetPivot().Position) then
		return false
	end

	Ticket.ParryCounter = nil
	RunTurn(Ticket, Character, Player, true, RollGap(Ticket, CountEngaged(Ticket, Target)), function()
		WeaponService:WeaponInput(Character, "Attack", { RootCFrame = Character:GetPivot() })
	end)
	return HasAny(Character, StrikingAttributes)
end

-- Runs Strike if it is Character's turn on Target. Config is the AI's own: how far its blows get and which
-- kind of pressure it puts on. Runners call it on every tick while they fight, in a thread of its own, as
-- Strike may yield.
function CombatTurnService:Take(Character: Model, Target: Model, Config: CombatConfig, Strike: () -> ())
	local Player = Players:GetPlayerFromCharacter(Target)
	local Distance = GetDistance(Character, Target)
	if not Player or Distance > EngageDistance or Target:GetAttribute("Downed") or Target:GetAttribute("Died") then
		Strike()
		return
	end

	local Ticket = GetTicket(Target)
	Cool(Ticket)
	if Distance <= PressDistance then
		Ticket.PressedAt = os.clock()
	end

	local Ready = Distance <= Config.AttackDistance and Validate:CanAttack(Character)
	local Engagement = Engage(Ticket, Character, Ready, Config.Pressure or DefaultPressure)
	local Count = CountEngaged(Ticket, Target)
	UpdateRoles(Ticket)
	WatchFight(Ticket, Target)

	if self:TryParryCounter(Character, Target, Config.AttackDistance) ~= nil then
		return
	end
	if Config.ContinuousAttacks then
		if Ready then
			RunTurn(Ticket, Character, Player, true, 0, Strike)
		end
		return
	end
	if Count > 1 and not CanTakeTurn(Ticket, Character, Target, Engagement) then
		return
	end
	RunTurn(Ticket, Character, Player, Ready, RollGap(Ticket, Count), Strike)
end

-- How hard the enemies on Target are pressing it right now, from 0 to 1.
function CombatTurnService:GetPressure(Target: Model): number
	local Ticket = Tickets[Target]
	if not Ticket then
		return 0
	end

	Cool(Ticket)
	return Ticket.Heat
end

-- Whether Character should keep its distance from Target, for others are pressing in.
function CombatTurnService:IsWaiting(Character: Model, Target: Model): boolean
	local Ticket = Tickets[Target]
	local Engagement = Ticket and Ticket.Engaged[Character]
	return Engagement ~= nil and Engagement.RoleAt == nil
end

-- The player's guard turns by itself to whoever is striking, wherever the character faces right now.
function CombatTurnService:IsGuardFacing(Character: Model, Attacker: Model): boolean
	local Ticket = Tickets[Character]
	if not Ticket then
		return false
	end

	local Engagement = Ticket.Engaged[Attacker]
	return Ticket.Turns[Attacker] ~= nil
		or (Engagement ~= nil and os.clock() - Engagement.EndedAt <= LateBlowSeconds)
end

-- Blows of different AIs must not chain into one endless stagger: the second still hurts, but only the
-- first one's stagger counts.
function CombatTurnService:CanStun(Character: Model, Attacker: Model): boolean
	if not Attacker:GetAttribute("IsAI") or not Players:GetPlayerFromCharacter(Character) then
		return true
	end

	local Now = os.clock()
	local Stun = Stuns[Character]
	if Stun and Stun.Attacker ~= Attacker and Now < Stun.Until and Character:GetAttribute("BeenHitted") then
		return false
	end

	GetTicket(Character)
	Stuns[Character] = { Attacker = Attacker, Until = Now + StunSeconds }
	return true
end

local function Pause(Target: Model, Seconds: NumberRange)
	local Ticket = Tickets[Target]
	if Ticket then
		Ticket.NextAt = math.max(Ticket.NextAt, os.clock() + GetPause(Ticket, Seconds))
	end
end

-- Whoever the player goes after stops waiting and fights back.
local function Provoke(Attacker: Model, Character: Model)
	local Ticket = Tickets[Attacker]
	local Engagement = Ticket and Ticket.Engaged[Character]
	if not Ticket or not Engagement or Engagement.RoleAt then
		return
	end

	local Oldest = GetOldestRole(Ticket)
	if Oldest then
		TakeRole(Oldest)
	end
	GiveRole(Engagement)
end

-- The blow is dealt with: the guard is free to turn to the next striker, and a defended one adds pressure.
local function OnStrikeResolved(Target: Model, Attacker: Model, Result: string)
	local Ticket = Tickets[Target]
	local Engagement = Ticket and Ticket.Engaged[Attacker]
	if not Ticket or not Engagement then
		return
	end

	if Ticket.Turns[Attacker] then
		Unmark(Attacker)
	end
	if Result == "Block" or Result == "Deflect" then
		HeatUp(Ticket, Engagement.Pressure, 1 / PressureConfigs[Engagement.Pressure].DefensesToPeak)
	end
end

local function OnHitResolved(Character: Model, Attacker: Model, Result: string, Data: { Ranged: boolean?, By: string? })
	if Attacker:GetAttribute("IsAI") then
		OnStrikeResolved(Character, Attacker, Result)
		if Result == "Hit" then
			local Ticket = Tickets[Character]
			if Ticket then
				Ticket.ParryCounter = nil
			end
			Pause(Character, HitPause)
		elseif Result == "Deflect" then
			Pause(Character, ParryPause)
		end
		return
	end

	if Result == "Deflect" then
		if Character:GetAttribute("IsAI") and Players:GetPlayerFromCharacter(Attacker)
			and not Data.Ranged and Data.By ~= "Kick" and not Character:GetAttribute("IntroTutorialProtected") then
			local Now = os.clock()
			GetTicket(Attacker).ParryCounter = {
				Defender = Character,
				ReadyAt = Now + ParryCounterDelay,
				ExpiresAt = Now + ParryCounterWindow,
			}
		end
		Pause(Attacker, DeflectedPause)
	end
	Provoke(Attacker, Character)
end

local function OnDamaged(Character: Model, Attacker: Model?, Amount: number)
	local Ticket = Attacker and Tickets[Attacker]
	local Engagement = Ticket and Ticket.Engaged[Character]
	if not Ticket or not Engagement then
		return
	end

	local Share = Amount / math.max(1, Character:GetAttribute("MaxHealth") or 100)
	HeatUp(Ticket, Engagement.Pressure, Share / PressureConfigs[Engagement.Pressure].HealthToPeak)
end

function CombatTurnService.KnitInit()
	DamageService = Knit.GetService("DamageService")
	HitService = Knit.GetService("HitService")
	NpcPathService = Knit.GetService("NpcPathService")
	WeaponService = Knit.GetService("WeaponService")
end

function CombatTurnService.KnitStart()
	DamageService:ObserveDamage(OnDamaged)
	HitService.HitResolved.Event:Connect(OnHitResolved)
end

return CombatTurnService
