local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local HitService = Knit.CreateService({
	Name = "HitService",
	Client = {},
})

HitService.HitResolved = Instance.new("BindableEvent")

local PostureService
local DebounceService
local DamageService
local RenderService
local WeaponService
local AnimationService
local BloodService
local BuffService
local SkillService
local InCombatService
local IntroCutsceneService
local IntroCombatTutorialService
local HorseService
local LagCompensationService
local DashSlashService
local LayerService
local CombatTurnService
local RaceTraitService

local CLASH_WINDOW = 0.05
local SHOCK_EFFECT_SECONDS = 0.6
local ESCAPE_ROLL_DELAY = 0.25

type PlayerStun = {
	FirstAttackerId: number,
	ReadyAt: number,
	EndsAt: number,
	MultipleAttackers: boolean,
	Release: () -> (),
}

local PlayerStuns: { [Model]: PlayerStun } = setmetatable({}, { __mode = "k" }) :: any

type PendingMeleeHit = {
	ContactTime: number,
	Clashed: boolean,
	ResolveClash: () -> (),
}

local PendingMeleeHits: { [Model]: { [Model]: PendingMeleeHit } } = {}
local Counters: { [Model]: (Model) -> boolean } = {}

function HitService:RegisterCounter(Character: Model, OnHit: (Model) -> boolean): () -> ()
	Counters[Character] = OnHit
	return function()
		if Counters[Character] == OnHit then
			Counters[Character] = nil
		end
	end
end

local function UnregisterMeleeHit(Character: Model, Attacker: Model, Hit: PendingMeleeHit)
	local Targets = PendingMeleeHits[Attacker]
	if Targets and Targets[Character] == Hit then
		Targets[Character] = nil
		if next(Targets) == nil then
			PendingMeleeHits[Attacker] = nil
		end
	end
end

local function CanClash(Character: Model): boolean
	return Character.PrimaryPart ~= nil and Character:IsDescendantOf(workspace)
		and Character.Parent ~= workspace.NPCs and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("CounterLocked")
		and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Mounted")
		and not Character:GetAttribute("Clashed") and not Character:GetAttribute("HeavyDeflect")
		and not Character:GetAttribute("InCell") and not Character:GetAttribute("InLabor")
		and Character:GetAttribute("IntroHealthFloor") == nil
end

-- Keep one cancellable player stun for the entire uninterrupted sequence.
-- NPC stuns and other movement locks have their own debounce entries.
local function TrackPlayerStun(Character: Model, Attacker: Model, Duration: number, Release: () -> ())
	local Player = Players:GetPlayerFromCharacter(Attacker)
	if not Player or Character == Attacker or not Players:GetPlayerFromCharacter(Character) then
		return
	end

	local Now = os.clock()
	local Stun = PlayerStuns[Character]
	if Stun and Now < Stun.EndsAt then
		if Player.UserId ~= Stun.FirstAttackerId then
			Stun.MultipleAttackers = true
		end

		-- The new debounce is already active. Retain the longer of the two.
		if Stun.EndsAt >= Now + Duration then
			Release()
			return
		end

		Stun.Release()
		Stun.EndsAt = Now + Duration
		Stun.Release = Release
	else
		Stun = {
			FirstAttackerId = Player.UserId,
			ReadyAt = Now + ESCAPE_ROLL_DELAY,
			EndsAt = Now + Duration,
			MultipleAttackers = false,
			Release = Release,
		}
		PlayerStuns[Character] = Stun
	end

	task.delay(Duration, function()
		if PlayerStuns[Character] == Stun and Stun.Release == Release then
			PlayerStuns[Character] = nil
		end
	end)
end

function HitService:TryEscapeRoll(Character: Model): boolean
	local Stun = PlayerStuns[Character]
	local Now = os.clock()
	if not Stun or not Stun.MultipleAttackers or Now < Stun.ReadyAt or Now >= Stun.EndsAt
		or not Character:GetAttribute("BeenHitted") then
		return false
	end

	PlayerStuns[Character] = nil
	Stun.Release()
	return true
end

function HitService:IsInFront(Attacker: Model, Character: Model)
	local amountForward = Character:GetPivot().LookVector
		:Dot(Attacker:GetPivot().Position - Character:GetPivot().Position)
	return amountForward > 0
end

-- A raised guard covers the front, and also whoever's turn it is to strike: the player's character
-- turns to it by itself.
function HitService:IsGuardedFrom(Attacker: Model, Character: Model): boolean
	return self:IsInFront(Attacker, Character) or CombatTurnService:IsGuardFacing(Character, Attacker)
end

-- The shell blocks weapon blows and shots from behind, taking reduced posture damage.
function HitService:IsShieldedFrom(Attacker: Model, Character: Model): boolean
	return RaceTraitService:GuardsBack(Character) and not self:IsInFront(Attacker, Character)
end

-- Kicks and storm skills go through a shell.
local function CanShellStop(Data: { By: string?, Ranged: boolean? }): boolean
	return Data.By == "Weapon" or Data.Ranged == true
end

local function IsDoubleParry(Character: Model, Attacker: Model): boolean
	return PostureService:CanDoubleParry(Character, Attacker) and HitService:IsInFront(Attacker, Character)
end

local function CanLandMeleeHit(Character: Model, Attacker: Model): boolean
	if not CanClash(Character) or not DamageService:CanDamage(Character, Attacker) or Character:GetAttribute("RollIFrame")
		or HitService:IsShieldedFrom(Attacker, Character) then
		return false
	end

	local Guarding = Character:GetAttribute("DeflectTime") or Character:GetAttribute("Blocking")
	return not (Guarding and HitService:IsGuardedFrom(Attacker, Character)) and not IsDoubleParry(Character, Attacker)
end

function HitService:ResolveHitResult(Character: Model, Attacker: Model, Damage: number, Data: { any }, Result: string?)
	if Result then
		HitService.HitResolved:Fire(Character, Attacker, Result, Data or {}, Damage)
	end

	return Result
end

function HitService:ApplyWeaponHitBuffs(Character: Model, Attacker: Model, _Data: { any })
	if Attacker:GetAttribute("SwordOnFire") then
		BuffService:AddBuff(Character, "Burn", "Burn", 2, 5, "int")
	elseif Attacker:GetAttribute("ConfettiOnSword") and Character:GetAttribute("IsGhost") then
		BuffService:AddBuff(Character, "Confetti", "Confetti", 1, 5, "int")
	end
end

function HitService:Hit(Character: Model, Attacker: Model, Damage: number, Data: { any })
	if (Attacker:GetAttribute("CounterLocked") and not Data.CounterSlash)
		or not LayerService:CanInteract(Attacker, Character) then
		return
	end

	if Character:GetAttribute("IntroTutorialProtected") then
		local Result = IntroCombatTutorialService:ResolveHit(Character, Attacker, Data)
		if Result then
			return Result
		end
	end

	if Character.Parent == workspace.NPCs then
		return
	end

	if Character:GetAttribute("ForceField") then
		return
	end

	if not DamageService:CanDamage(Character, Attacker) then
		return
	end

	if IntroCutsceneService:TryInterceptHit(Character, Damage, Attacker) then
		return "HeavyParry"
	end

	local Counter = Counters[Character]
	if Counter and Character ~= Attacker and Damage > 0 and not Data.NoCombat and Counter(Attacker) then
		InCombatService:SetInCombat(Character, true, Attacker)
		return "Countered"
	end

	-- A shove that settles a quarrel (an NPC's kick) is no fight yet.
	if not Data.NoCombat then
		InCombatService:SetInCombat(Character, true, Attacker)
	end

	local ShockDamage, ShockStun
	if Data.By == "Weapon" then
		ShockDamage, ShockStun =
			RaceTraitService:TryShock(Character, Attacker, Damage, Data.Action == "StrongAttack")
	end
	if ShockDamage then
		Damage += ShockDamage
		BuffService:AddBuff(Character, "Electrified", "Electrified", 0, SHOCK_EFFECT_SECONDS, "int")
	end

	local ReleaseStun: (() -> ())?
	local StunSeconds = 0
	if not Data.NoStun then
		SkillService:TryCancelSkillData(Character)
		-- Villagers (HitStunSeconds) stagger briefly and run; fighters reel for a full second.
		if CombatTurnService:CanStun(Character, Attacker) then
			if not Character:GetAttribute("BeenHitted") then
				PlayerStuns[Character] = nil
			end
			StunSeconds = (Character:GetAttribute("HitStunSeconds") or 1) + (ShockStun or 0)
			ReleaseStun = DebounceService:AddDebounce(Character, "BeenHitted", StunSeconds)
		end
		Character:SetAttribute("Blocking", false)
		AnimationService:StopAnimationFind(Character, "Block")

		if not Character:GetAttribute("Stunless") then
			AnimationService:StopAttackAnimations(Character)
		end
		AnimationService:PlayRandomAnimationFromFolder(Character, ReplicatedStorage.Assets.Animations.Combat.Hit)
	end

	DebounceService:AddDebounce(Attacker, "HasHitted", 0.35)

	if Data.By == "Weapon" then
		HitService:ApplyWeaponHitBuffs(Character, Attacker, Data)
	end

	if not Data.Ranged and Data.By ~= "Kick" then
		if not Attacker:GetAttribute("AttackedBeforeUnequip") or not BloodService:HasBloodOnBlade(Attacker) then
			BloodService:ApplyBloodOnBlade(Attacker)
		end
		Attacker:SetAttribute("AttackedBeforeUnequip", true)
	end
	--PostureService:DealPostureDamage(Character, Damage / 3, false, Attacker)

	if Data.By ~= "Kick" then
		RenderService:RenderNearby("Combat", "Blood", {
			Character = Character,
			Attacker = Attacker,
			AttackerPosition = Attacker:GetPivot().Position,
			Ranged = Data.Ranged,
		})
	end
	local KnockedOff = false
	if Character:GetAttribute("Mounted") then
		local Direction = if Data.Ranged and typeof(Data.RayCFrame) == "CFrame" then Data.RayCFrame.LookVector else nil
		KnockedOff = HorseService:KnockOff(Character, Attacker, Direction)
	end

	local Fling = Data.FlingOnLast and not KnockedOff
	local CanStartEscape = Character:GetAttribute("FirstMissionRole") == "Bandit"
		and not Character:GetAttribute("FirstMissionFleeing")
	local DelayFling = Fling and (Character:GetAttribute("RoninCanSurrender") or CanStartEscape)
	if Fling and not DelayFling then
		WeaponService:TryFling(Character, Attacker)
	end

	local PreviousHealth = Character:GetAttribute("Health")
	DamageService:DealDamage(Character, Damage, Attacker)
	if ReleaseStun and PreviousHealth and Character:GetAttribute("Health") < PreviousHealth
		and not Data.NoCombat and not Character:GetAttribute("Downed") and not Character:GetAttribute("Died") then
		TrackPlayerStun(Character, Attacker, StunSeconds, ReleaseStun)
	end

	if Character:GetAttribute("RoninYielding") then
		return "Hit"
	end
	if DelayFling and not Character:GetAttribute("FirstMissionFleeing") then
		WeaponService:TryFling(Character, Attacker)
	end
	if Data.TalentPosture and Data.TalentPosture > 0 then
		PostureService:DealPostureDamage(Character, Data.TalentPosture, false, Attacker)
	end

	return "Hit"
end

function HitService:NormalHit(Character: Model, Attacker: Model, Damage: number, Data: { any })
	if Attacker:GetAttribute("CounterLocked") or not LayerService:CanInteract(Attacker, Character) then
		return
	end

	if Character:GetAttribute("IntroTutorialProtected") then
		local Result = IntroCombatTutorialService:ResolveHit(Character, Attacker, Data)
		if Result then
			return self:ResolveHitResult(Character, Attacker, Damage, Data, Result)
		end
	end

	if not DamageService:CanDamage(Character, Attacker) then
		return
	end

	if Data.By == "Kick" and Character:GetAttribute("RollIFrame") then
		return self:ResolveHitResult(Character, Attacker, Damage, Data, PostureService:Dodged(Character, Attacker))
	end

	local DoubleParry = not Data.Ranged and Damage > 0 and IsDoubleParry(Character, Attacker)
	local CanDeflect = Character:GetAttribute("DeflectTime")
		or (Data.IsFirearm == true and PostureService:CanAutoParryShot(Character))
	local IsBlocked = Character:GetAttribute("Blocking") and HitService:IsGuardedFrom(Attacker, Character)
	local IsShielded = CanShellStop(Data) and not Character:GetAttribute("RollIFrame")
		and HitService:IsShieldedFrom(Attacker, Character)
	local Result
	if DoubleParry or (CanDeflect and HitService:IsGuardedFrom(Attacker, Character)) then
		Result = PostureService:Deflected(Character, Attacker, Damage, Data, DoubleParry)
	elseif IsBlocked then
		Result = PostureService:Blocked(Character, Attacker, Damage, Data)
	elseif IsShielded then
		Result = PostureService:Blocked(Character, Attacker, Damage, Data, true)
	elseif Character:GetAttribute("RollIFrame") then
		Result = PostureService:Dodged(Character, Attacker)
	else
		Result = HitService:Hit(Character, Attacker, Damage, Data)
	end

	return HitService:ResolveHitResult(Character, Attacker, Damage, Data, Result)
end

function HitService:MeleeHit(
	Character: Model,
	Attacker: Model,
	Damage: number,
	Data: { any },
	OnResolved: ((string?) -> ())?
)
	local function Publish(Result: string?)
		if OnResolved then
			OnResolved(Result)
		end
	end

	if Attacker:GetAttribute("CounterLocked") then
		Publish(nil)
		return
	end

	if Data.Action == "StrongAttack" then
		Damage *= RaceTraitService:GetStrongAttackMultiplier(Attacker)
	end

	local function ResolveNormally()
		Publish(self:NormalHit(Character, Attacker, Damage, Data))
	end

	local function ResolveAsClash()
		Publish(self:ResolveHitResult(Character, Attacker, Damage, Data, "HeavyParry"))
	end

	-- A contact during the roll window must resolve before a later click can convert it.
	if Character ~= Attacker and Character:GetAttribute("RollIFrame") and DashSlashService:HasRollWindow(Character) then
		ResolveNormally()
		return
	end

	local Compensation = LagCompensationService:GetCompensation(Character)
	if Character == Attacker or Damage <= 0 or not CanLandMeleeHit(Character, Attacker) or not CanClash(Attacker) then
		task.delay(Compensation, ResolveNormally)
		return
	end

	-- Compare hitbox contacts before each defender's lag compensation is applied.
	local ContactTime = os.clock()
	local ReverseTargets = PendingMeleeHits[Character]
	local ReverseHit = ReverseTargets and ReverseTargets[Attacker]
	if ReverseHit and ContactTime - ReverseHit.ContactTime < CLASH_WINDOW
		and CanLandMeleeHit(Attacker, Character) then
		ReverseHit.Clashed = true
		UnregisterMeleeHit(Attacker, Character, ReverseHit)
		PostureService:Clash(Character, Attacker)
		InCombatService:SetInCombat(Character, true, Attacker)
		InCombatService:SetInCombat(Attacker, true, Character)
		ReverseHit.ResolveClash()
		ResolveAsClash()
		return
	end

	local Hit: PendingMeleeHit = {
		ContactTime = ContactTime,
		Clashed = false,
		ResolveClash = ResolveAsClash,
	}
	local Targets = PendingMeleeHits[Attacker] or {}
	Targets[Character] = Hit
	PendingMeleeHits[Attacker] = Targets

	task.delay(Compensation, function()
		if Hit.Clashed then
			return
		end

		local Remaining = ContactTime + CLASH_WINDOW - os.clock()
		if Remaining <= 0 or not CanLandMeleeHit(Character, Attacker) then
			UnregisterMeleeHit(Character, Attacker, Hit)
			ResolveNormally()
			return
		end

		-- Recheck defense when the pending hit resolves. The guard can change during the clash window.
		task.delay(Remaining, function()
			UnregisterMeleeHit(Character, Attacker, Hit)
			if not Hit.Clashed and Character:IsDescendantOf(workspace) and Attacker:IsDescendantOf(workspace) then
				ResolveNormally()
			end
		end)
	end)
end

function HitService:DodgeOnly(Character: Model, Attacker: Model, Damage: number, Data: { any })
	if Attacker:GetAttribute("CounterLocked") or not DamageService:CanDamage(Character, Attacker) then
		return
	end

	local Result
	if Character:GetAttribute("RollIFrame") then
		Result = PostureService:Dodged(Character, Attacker)
	else
		Result = HitService:Hit(Character, Attacker, Damage, Data)
	end

	return HitService:ResolveHitResult(Character, Attacker, Damage, Data, Result)
end

function HitService:DeflectOnly(Character: Model, Attacker: Model, Damage: number, Data: { any })
	if Attacker:GetAttribute("CounterLocked") or not DamageService:CanDamage(Character, Attacker) then
		return
	end

	local Result
	local DoubleParry = not Data.Ranged and Damage > 0 and IsDoubleParry(Character, Attacker)
	if DoubleParry or (Character:GetAttribute("DeflectTime") and HitService:IsGuardedFrom(Attacker, Character)) then
		Result = PostureService:Deflected(Character, Attacker, Damage, Data, DoubleParry)
	else
		Result = HitService:Hit(Character, Attacker, Damage, Data)
	end

	return HitService:ResolveHitResult(Character, Attacker, Damage, Data, Result)
end

function HitService.KnitInit()
	RaceTraitService = Knit.GetService("RaceTraitService")
	PostureService = Knit.GetService("PostureService")
	DebounceService = Knit.GetService("DebounceService")
	DamageService = Knit.GetService("DamageService")
	RenderService = Knit.GetService("RenderService")
	WeaponService = Knit.GetService("WeaponService")
	AnimationService = Knit.GetService("AnimationService")
	BloodService = Knit.GetService("BloodService")
	BuffService = Knit.GetService("BuffService")
	SkillService = Knit.GetService("SkillService")
	InCombatService = Knit.GetService("InCombatService")
	IntroCutsceneService = Knit.GetService("IntroCutsceneService")
	IntroCombatTutorialService = Knit.GetService("IntroCombatTutorialService")
	HorseService = Knit.GetService("HorseService")
	LagCompensationService = Knit.GetService("LagCompensationService")
	DashSlashService = Knit.GetService("DashSlashService")
	LayerService = Knit.GetService("LayerService")
	CombatTurnService = Knit.GetService("CombatTurnService")
end

function HitService.KnitStart() end

return HitService
