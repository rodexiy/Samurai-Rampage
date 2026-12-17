local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.DashSlashConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)

local DashSlashService = Knit.CreateService({
	Name = "DashSlashService",
	Client = { Started = Knit.CreateSignal() },
})

local DebounceService
local DamageService
local HitboxService
local HitService
local RenderService
local MovementService
local KnockbackService
local AnimationService
local WeaponService
local LayerService

local DashSlashAnimation = ReplicatedStorage.Assets.Animations.Combat.DashSlash

local COOLDOWN = 5
local HITBOX_DURATION = 0.18
local DURATION = 0.8
local ANIMATION_TIMEOUT = 2.0
-- The Dash Slash clip starts its blade sweep at this keyframe.
local SWING_TIME = 0.5
local NPC_ATTACK_REACH = 7
local NPC_MAX_HEIGHT_DIFFERENCE = 2.5
local NPC_ROLL_MOVEMENT_DURATION = 0.15
local NPC_DASH_MOVEMENT_DURATION = 0.3
local NPC_DASH_SPEED = 25
local NPC_FOLLOWUP_DELAY = Config.InputWindow / 2
local CancelAttributes = {
	"Died", "Downed", "Ragdoll", "Blocking", "Clashed", "BeenDeflected", "PostureBreak",
	"HeavyDeflect", "Mounted", "RealmEditing", "UsingSkillCantAttack", "BowEquipped",
}

type RollWindow = {
	Id: number,
	ExpiresAt: number,
	Weapon: string,
	RollCost: number,
}

type NpcLunge = {
	Velocity: Vector3,
	EndsAt: number,
}

local RollWindows: { [Model]: RollWindow } = {}

local function CanContinue(Player: Player?, Character: Model, Weapon: string): boolean
	if (Player and (Player.Character ~= Character or Player:GetAttribute("CantAttack")))
		or (not Player and (not Character:GetAttribute("IsAI") or Character:GetAttribute("IntroTutorialActive")))
		or not Character:IsDescendantOf(workspace) or not Character.PrimaryPart
		or Character:GetAttribute("Weapon") ~= Weapon or Character:GetAttribute("WeaponType") ~= "Katana"
		or Character:GetAttribute("WeaponEquipped") ~= true
		or not Validate:CanPerformIntroAction(Character, "Attack") then
		return false
	end

	for _, Attribute in CancelAttributes do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	return not Character:GetAttribute("BeenHitted") or Character:GetAttribute("Stunless") == true
end

local function GetEligibleWeapon(Player: Player?, Character: Model, RollCost: number?): string?
	local Weapon = Character:GetAttribute("Weapon")
	if typeof(Weapon) == "string" and not Character:GetAttribute("DashSlashDebounce")
		and CanContinue(Player, Character, Weapon) and Validate:CanAttack(Character, RollCost) then
		return Weapon
	end
	return nil
end

local function HitTarget(Attacker: Model, Target: Model, Result: RaycastResult)
	if not DamageService:CanDamage(Target, Attacker) then
		return
	end

	local Damage = DamageService:CalculateDamage(Attacker, Target, 0, { "Weapon" }, "Right")
	HitService:MeleeHit(Target, Attacker, Damage, {
		By = "Weapon",
		Action = "Attack",
		RayCFrame = CFrame.lookAlong(Result.Position, -Result.Normal),
	})
end

function DashSlashService:OpenRollWindow(Player: Player?, Character: Model, Id: number, RollCost: number)
	local Weapon = GetEligibleWeapon(Player, Character)
	if not Weapon then
		return
	end

	local Window = { Id = Id, ExpiresAt = os.clock() + Config.InputWindow, Weapon = Weapon, RollCost = RollCost }
	RollWindows[Character] = Window
	task.delay(Config.InputWindow, function()
		if RollWindows[Character] == Window then
			RollWindows[Character] = nil
		end
	end)
end

function DashSlashService:HasRollWindow(Character: Model): boolean
	local Window = RollWindows[Character]
	return Window ~= nil and os.clock() <= Window.ExpiresAt
end

function DashSlashService:CancelConversion(Character: Model)
	RollWindows[Character] = nil
end

function DashSlashService:TryStart(Player: Player?, Character: Model, Id: number, Motion: NpcLunge?): boolean
	local Window = RollWindows[Character]
	if not Window or Window.Id ~= Id or not self:HasRollWindow(Character) or not Character:GetAttribute("Rolling") then
		return false
	end

	self:CancelConversion(Character)
	if GetEligibleWeapon(Player, Character, Window.RollCost) ~= Window.Weapon then
		return false
	end

	-- Play on the server so damage follows the animated blade for players and NPCs.
	local Track = AnimationService:PlayAnimation(Character, DashSlashAnimation)
	if not Track then
		return false
	end
	Track.Priority = Enum.AnimationPriority.Action2
	Track.Looped = false

	local Started = workspace:GetServerTimeNow()
	local Layer = LayerService:GetLayer(Character)
	DebounceService:RemoveDebounce(Character, "RollIFrame")
	DebounceService:AddDebounce(Character, "DashSlashDebounce", COOLDOWN)
	local ClearAttackDebounce = DebounceService:AddDebounce(Character, "AttackDebounce", ANIMATION_TIMEOUT)
	local ClearAttacking = DebounceService:AddDebounce(Character, "Attacking", ANIMATION_TIMEOUT)
	Character:SetAttribute("DashSlashing", true)

	local Active = true
	local StopHitbox: (() -> ())?
	local Lunge: Attachment?
	local Connection: RBXScriptConnection
	local SwingConnection: RBXScriptConnection?
	local AnimationStopped: RBXScriptConnection?
	local function Stop()
		if not Active then
			return
		end

		Active = false
		Connection:Disconnect()
		if SwingConnection then
			SwingConnection:Disconnect()
		end
		if AnimationStopped then
			AnimationStopped:Disconnect()
		end
		if StopHitbox then
			StopHitbox()
		end
		if Track.IsPlaying then
			Track:Stop(0.05)
		end
		task.delay(math.max(0, Started + DURATION - workspace:GetServerTimeNow()), function()
			ClearAttackDebounce()
			ClearAttacking()
		end)
		if Lunge and Lunge.Parent then
			Lunge:Destroy()
		end
		Character:SetAttribute("DashSlashing", false)
	end

	Connection = Character.AttributeChanged:Connect(function()
		if not CanContinue(Player, Character, Window.Weapon) then
			Stop()
		end
	end)

	if Motion then
		local Remaining = Motion.EndsAt - os.clock()
		if Remaining > 0 then
			Lunge = KnockbackService:Push(Character, Motion.Velocity, Remaining)
		end
	end

	local function CanHit(): boolean
		return Active and CanContinue(Player, Character, Window.Weapon)
	end

	local function StartHitbox()
		if not CanHit() then
			Stop()
			return
		end

		RenderService:RenderNearby("Combat", "DashSlashTrail", {
			Character = Character,
			EndsAt = workspace:GetServerTimeNow() + HITBOX_DURATION,
		})
		WeaponService:ShowSlash(Character, DashSlashAnimation)

		StopHitbox = HitboxService:CharacterRaycastHitbox(Character, HITBOX_DURATION, function(
			Target: Model, _Hit: BasePart, Result: RaycastResult
		)
			if CanHit() then
				HitTarget(Character, Target, Result)
			end
		end, Stop, {
			HandHitbox = "Right",
			Action = "Attack",
			CanContinue = CanHit,
			Layer = Layer,
			AnimalDamage = function(): number
				return DamageService:CalculateDamage(Character, nil, 0, { "Weapon" }, "Right")
			end,
		})
		if not StopHitbox then
			Stop()
		end
	end

	AnimationStopped = Track.Stopped:Once(Stop)
	SwingConnection = RunService.PostSimulation:Connect(function()
		if Track.TimePosition < SWING_TIME then
			return
		end

		if SwingConnection then
			SwingConnection:Disconnect()
			SwingConnection = nil
		end
		StartHitbox()
	end)
	task.delay(ANIMATION_TIMEOUT, Stop)
	if Player then
		self.Client.Started:Fire(Player, Character, Id)
	end
	return true
end

function DashSlashService:TryNpcAttack(Character: Model, Target: Model, AttackDistance: number): boolean
	local Root = Character.PrimaryPart
	local TargetRoot = Target.PrimaryPart
	if not Root or Root.Anchored or not TargetRoot or Target == Character or not Target:IsDescendantOf(workspace) then
		return false
	end

	local Offset = TargetRoot.Position - Root.Position
	local HorizontalOffset = Offset * Vector3.new(1, 0, 1)
	local Distance = HorizontalOffset.Magnitude
	local MaxLunge = NPC_DASH_SPEED * NPC_DASH_MOVEMENT_DURATION
	if Offset.Magnitude <= AttackDistance or Distance <= NPC_ATTACK_REACH / 2 or Distance > MaxLunge + NPC_ATTACK_REACH
		or math.abs(Offset.Y) > NPC_MAX_HEIGHT_DIFFERENCE or Target:GetAttribute("Downed")
		or Character:GetAttribute("Attacking") or Character:GetAttribute("Attack")
		or not GetEligibleWeapon(nil, Character) or not Validate:CanRoll(Character)
		or not DamageService:CanDamage(Target, Character) then
		return false
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, Target }
	Params.RespectCanCollide = true
	if HitboxService:LayerRaycast(Character, Root.Position, Offset, Params) then
		return false
	end

	local Direction = HorizontalOffset.Unit
	local Facing = CFrame.lookAlong(Root.Position, Direction)
	Character:PivotTo(Facing * Root.CFrame:ToObjectSpace(Character:GetPivot()))
	local Id = workspace:GetServerTimeNow()
	if not MovementService:Roll(Character, "Forward", Character:GetPivot(), Id) then
		return false
	end

	MovementService:SetNpcRunning(Character, false)
	local Travel = math.min(MaxLunge, Distance - NPC_ATTACK_REACH / 2)
	local Motion: NpcLunge = {
		Velocity = Direction * (Travel / NPC_DASH_MOVEMENT_DURATION),
		EndsAt = os.clock() + NPC_DASH_MOVEMENT_DURATION,
	}
	KnockbackService:Push(Character, Motion.Velocity, NPC_ROLL_MOVEMENT_DURATION)
	task.delay(NPC_FOLLOWUP_DELAY, function()
		if Target:IsDescendantOf(workspace) and not Target:GetAttribute("Downed")
			and DamageService:CanDamage(Target, Character) then
			self:TryStart(nil, Character, Id, Motion)
		end
	end)
	return true
end

function DashSlashService.KnitInit()
	DebounceService = Knit.GetService("DebounceService")
	DamageService = Knit.GetService("DamageService")
	HitboxService = Knit.GetService("HitboxService")
	HitService = Knit.GetService("HitService")
	RenderService = Knit.GetService("RenderService")
	MovementService = Knit.GetService("MovementService")
	KnockbackService = Knit.GetService("KnockbackService")
	AnimationService = Knit.GetService("AnimationService")
	WeaponService = Knit.GetService("WeaponService")
	LayerService = Knit.GetService("LayerService")
end

return DashSlashService
