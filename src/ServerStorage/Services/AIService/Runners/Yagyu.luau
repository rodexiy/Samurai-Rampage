local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)
local Config = require(ServerStorage.Services.Services.AIService.Configs.YagyuTraining)

local Combat = Config.Combat
local Rolls = Random.new()
local Yagyu = {}

type AttackData = { Action: string?, TimeUntilHit: number?, DodgeOnly: boolean? }
type Settings = {
	Opponent: Model,
	Lesson: number,
	BindStep: ((number, BasePart, BasePart) -> ()) -> (),
}

local CombatTurnService
local DamageService
local DebounceService
local EnemyReactionService
local HitService
local KickService
local SkillService
local WeaponService

local function IsCommitted(Fighter: Model): boolean
	return Fighter:GetAttribute("SkillState") ~= nil or Fighter:GetAttribute("Attacking") == true
		or Fighter:GetAttribute("Attack") == true or Fighter:GetAttribute("StrongAttack") == true
		or Fighter:GetAttribute("Kicking") == true or Fighter:GetAttribute("Rolling") == true
end

local function CanReact(Fighter: Model, Opponent: Model): boolean
	local Root = Fighter.PrimaryPart
	return script:GetAttribute("Enabled") == true and Fighter:IsDescendantOf(workspace)
		and Opponent:IsDescendantOf(workspace) and Root ~= nil and not Root.Anchored
		and not IsCommitted(Fighter) and not Fighter:GetAttribute("BeenHitted")
		and not Fighter:GetAttribute("Clashed") and not Fighter:GetAttribute("DeflectTime")
		and DamageService:CanDamage(Fighter, Opponent) and HitService:IsInFront(Opponent, Fighter)
end

local function TryWeaponAction(Fighter: Model, Opponent: Model, Distance: number): boolean
	local Guarding = Opponent:GetAttribute("Blocking")
	if Distance <= Combat.KickDistance and (Guarding or Rolls:NextNumber(0, 100) < Combat.KickChance)
		and Validate:CanKick(Fighter) then
		KickService:Kick(Fighter)
		return true
	end

	if (Guarding or Rolls:NextNumber(0, 100) < Combat.StrongAttackChance) and Validate:CanStrongAttack(Fighter) then
		WeaponService:WeaponInput(Fighter, "StrongAttack", { RootCFrame = Fighter:GetPivot() })
		return true
	end
	if Validate:CanAttack(Fighter) then
		WeaponService:WeaponInput(Fighter, "Attack", { RootCFrame = Fighter:GetPivot() })
		return true
	end
	return false
end

function Yagyu.Start(Settings: Settings)
	CombatTurnService = Knit.GetService("CombatTurnService")
	DamageService = Knit.GetService("DamageService")
	DebounceService = Knit.GetService("DebounceService")
	EnemyReactionService = Knit.GetService("EnemyReactionService")
	HitService = Knit.GetService("HitService")
	KickService = Knit.GetService("KickService")
	SkillService = Knit.GetService("SkillService")
	WeaponService = Knit.GetService("WeaponService")

	local Fighter = script.Parent :: Model
	local Humanoid = Fighter:FindFirstChildWhichIsA("Humanoid") :: Humanoid
	local Detection = Fighter:FindFirstChild("HitboxDetected") :: BindableEvent
	local Opponent = Settings.Opponent
	local RecoveryUntil = 0
	local NextRecoveryParry = 0
	local NextAttack = 0
	local NextTechnique = 0
	local NextSkill = 1

	Fighter:GetAttributeChangedSignal("BeenHitted"):Connect(function()
		if not Fighter:GetAttribute("BeenHitted") or not DamageService:CanDamage(Fighter, Opponent) then
			return
		end

		local Now = workspace:GetServerTimeNow()
		if Now >= NextRecoveryParry then
			RecoveryUntil = Now + Combat.RecoveryGuardDuration
			NextRecoveryParry = Now + Combat.RecoveryParryCooldown
		end
	end)

	local function React(Data: AttackData)
		if not CanReact(Fighter, Opponent) then
			return
		end

		if Data.Action == "Kick" and (not Opponent:GetAttribute("Kicking")
			or (Opponent:GetPivot().Position - Fighter:GetPivot().Position).Magnitude > KickConfig.HitboxSize.Magnitude) then
			return
		end

		local Roll = Rolls:NextNumber(0, 100)
		local Recovering = workspace:GetServerTimeNow() < RecoveryUntil
		if not Data.DodgeOnly and (Recovering or Roll < Combat.ParryChance) then
			if EnemyReactionService:Parry(Fighter) then
				RecoveryUntil = 0
			end
		elseif Roll >= 100 - Combat.DodgeChance then
			EnemyReactionService:Dodge(Fighter)
		end
	end

	Detection.Event:Connect(function(Attacker: Model, Data: AttackData)
		if Attacker ~= Opponent then
			return
		end

		-- Kicks are announced before contact. Keep the short parry window over the impact.
		local Delay = (Data.TimeUntilHit or 0) - 0.08
		if Delay <= 0 then
			React(Data)
		elseif CanReact(Fighter, Opponent) then
			task.delay(Delay, React, Data)
		end
	end)

	-- The lesson drives this only during the active duel, on its existing update interval.
	Settings.BindStep(function(Now: number, FighterRoot: BasePart, PlayerRoot: BasePart)
		if NextAttack == 0 then
			NextAttack = Now + Combat.FirstAttackDelay
			NextTechnique = Now + Combat.FirstSkillDelay
		end

		if not script:GetAttribute("Enabled") or FighterRoot.Anchored or IsCommitted(Fighter) or Fighter:GetAttribute("Ragdoll")
			or Fighter:GetAttribute("DeflectTime") or Fighter:GetAttribute("Clashed") or Fighter:GetAttribute("BeenHitted")
			or Fighter:GetAttribute("PostureBreak") or Fighter:GetAttribute("HeavyDeflect") then
			return
		end

		local Offset = PlayerRoot.Position - FighterRoot.Position
		local Distance = Offset.Magnitude
		if Distance > Combat.AttackDistance then
			Humanoid:MoveTo(PlayerRoot.Position)
			return
		end
		Humanoid:Move(Vector3.zero)
		local Direction = Offset * Vector3.new(1, 0, 1)
		if Direction.Magnitude < 0.01 then
			return
		end
		if FighterRoot.CFrame.LookVector:Dot(Direction.Unit) < 0.995 then
			Fighter:PivotTo(CFrame.lookAlong(FighterRoot.Position, Direction) * FighterRoot.CFrame:ToObjectSpace(Fighter:GetPivot()))
		end
		if Now < RecoveryUntil then
			return
		end
		local CounterStarted = CombatTurnService:TryParryCounter(Fighter, Opponent, Combat.AttackDistance)
		if CounterStarted ~= nil then
			if CounterStarted then
				NextAttack = Now + Combat.AttackInterval
			end
			return
		end
		if Now < NextAttack then
			return
		end

		if Now >= NextTechnique then
			local Skill = Config.Lessons[NextSkill].Item
			DebounceService:RemoveDebounce(Fighter, Skill .. "Debounce")
			if SkillService:UseSkill(Fighter, Skill, { InputState = Enum.UserInputState.Begin, MousePosition = PlayerRoot.Position }) then
				NextSkill = NextSkill % Settings.Lesson + 1
				NextTechnique = Now + Combat.SkillInterval
				NextAttack = Now + Combat.SkillRecovery
				return
			end
		end
		if TryWeaponAction(Fighter, Opponent, Distance) then
			NextAttack = Now + Combat.AttackInterval
		end
	end)
end

return Yagyu
