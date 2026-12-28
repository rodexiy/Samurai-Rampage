local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.DashSlashConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)

local DashSlashService = Knit.CreateService({
	Name = "DashSlashService",
	Client = { Started = Knit.CreateSignal(), ApproachStopped = Knit.CreateSignal() },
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
local PartyService

local DashSlashAnimation = ReplicatedStorage.Assets.Animations.Combat.DashSlash

local COOLDOWN = 5
local HITBOX_DURATION = 0.12
local DURATION = 0.8
local ANIMATION_TIMEOUT = 2.0
local SWING_TIME = 0.65
local ANIMATION_END_TIME = 1.17
local APPROACH_SIZE = Vector3.new(5, 6, 4)
local APPROACH_MAX_ACCELERATION = 2000
local NPC_MINIMUM_APPROACH_DISTANCE = 3.5
local NPC_MAX_HEIGHT_DIFFERENCE = 2.5
local NPC_ROLL_MOVEMENT_DURATION = 0.15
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

local function CreateApproachForce(Root: BasePart, Velocity: Vector3): Attachment
	local Attachment = Instance.new("Attachment")
	Attachment.Name = "DashSlashApproach"

	local Force = Instance.new("LinearVelocity")
	Force.Attachment0 = Attachment
	Force.RelativeTo = Enum.ActuatorRelativeTo.World
	Force.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	Force.VectorVelocity = Velocity
	Force.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	Force.MaxAxesForce = Vector3.new(1, 0, 1) * (Root.AssemblyMass * APPROACH_MAX_ACCELERATION)
	Force.Parent = Attachment
	Attachment.Parent = Root
	return Attachment
end

local function HasEnemyAhead(
	Character: Model, Player: Player?, Frame: CFrame, EnemyParams: OverlapParams, WallParams: RaycastParams
): boolean
	local Box = Frame * CFrame.new(0, 0, -APPROACH_SIZE.Z / 2)
	for _, Target in HitboxService:GetCharactersInBoxArea(Box, APPROACH_SIZE, EnemyParams, Character) do
		local TargetRoot = Target.PrimaryPart
		if not TargetRoot or Target == Character or Target.Parent == workspace.NPCs or Target:GetAttribute("Downed")
			or not DamageService:CanDamage(Target, Character)
			or PartyService:ArePartyMembers(Player, Players:GetPlayerFromCharacter(Target)) then
			continue
		end

		local Offset = TargetRoot.Position - Frame.Position
		if Frame.LookVector:Dot(Offset) > 0 and not HitboxService:LayerRaycast(Character, Frame.Position, Offset, WallParams) then
			return true
		end
	end
	return false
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

function DashSlashService:TryStart(
	Player: Player?, Character: Model, Id: number, PredictedAt: number?, RollPush: Attachment?
): boolean
	local Window = RollWindows[Character]
	local Root = Character.PrimaryPart
	if not Window or Window.Id ~= Id or not self:HasRollWindow(Character) or not Character:GetAttribute("Rolling")
		or not Root or Root.Anchored then
		return false
	end

	self:CancelConversion(Character)
	if GetEligibleWeapon(Player, Character, Window.RollCost) ~= Window.Weapon then
		return false
	end

	local Direction = Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if Direction.Magnitude < 0.001 then
		return false
	end
	Direction = Direction.Unit

	-- Play on the server so damage follows the animated blade for players and NPCs.
	local Track = AnimationService:PlayAnimation(Character, DashSlashAnimation)
	if not Track then
		return false
	end
	Track.Priority = Enum.AnimationPriority.Action2
	Track.Looped = false

	local Started = os.clock()
	local AttackUnlockAt = Started + DURATION
	local Layer = LayerService:GetLayer(Character)
	DebounceService:RemoveDebounce(Character, "RollIFrame")
	DebounceService:AddDebounce(Character, "DashSlashDebounce", COOLDOWN)
	local ClearAttackDebounce = DebounceService:AddDebounce(Character, "AttackDebounce", ANIMATION_TIMEOUT)
	local ClearAttacking = DebounceService:AddDebounce(Character, "Attacking", ANIMATION_TIMEOUT)
	local UnlockMovement = DebounceService:AddDebounce(Character, "SkillLockMovement", ANIMATION_TIMEOUT)
	Character:SetAttribute("DashSlashing", true)

	if RollPush and RollPush.Parent then
		RollPush:Destroy()
	end

	local NpcApproach = if Player then nil else CreateApproachForce(Root, Direction * NPC_DASH_SPEED)
	local Approaching = true
	local ServerNow = workspace:GetServerTimeNow()
	local ApproachStartedAt = ServerNow
	if Player and PredictedAt and math.abs(PredictedAt) < math.huge then
		ApproachStartedAt = math.clamp(PredictedAt, ServerNow - Config.ApproachDuration, ServerNow)
	end
	local ApproachEndsAt = ApproachStartedAt + Config.ApproachDuration
	local PausedAt: number?
	local EnemyParams = OverlapParams.new()
	EnemyParams.FilterType = Enum.RaycastFilterType.Include
	EnemyParams.FilterDescendantsInstances = CollectionService:GetTagged("HitboxDetectable")
	local WallParams = RaycastParams.new()
	WallParams.FilterType = Enum.RaycastFilterType.Exclude
	WallParams.FilterDescendantsInstances = CollectionService:GetTagged("Entity")
	WallParams:AddToFilter(Character)
	WallParams.RespectCanCollide = true

	local function StopApproach()
		if not Approaching then
			return
		end

		Approaching = false
		if NpcApproach then
			NpcApproach:Destroy()
			if Root:IsDescendantOf(workspace) then
				Root.AssemblyLinearVelocity = Vector3.new(0, Root.AssemblyLinearVelocity.Y, 0)
			end
		elseif Player and Player.Parent == Players then
			self.Client.ApproachStopped:Fire(Player, Character, Id)
		end
		if PausedAt then
			AttackUnlockAt += os.clock() - PausedAt
			PausedAt = nil
		end
	end

	local Active = true
	local SwingStarted = false
	local StopHitbox: (() -> ())?
	local Connection: RBXScriptConnection
	local TimelineConnection: RBXScriptConnection?
	local AnimationStopped: RBXScriptConnection?
	local function Stop()
		if not Active then
			return
		end

		Active = false
		Connection:Disconnect()
		if TimelineConnection then
			TimelineConnection:Disconnect()
		end
		if AnimationStopped then
			AnimationStopped:Disconnect()
		end
		if StopHitbox then
			StopHitbox()
		end
		StopApproach()
		if Track.IsPlaying then
			Track:Stop(0.05)
		end
		UnlockMovement()
		task.delay(math.max(0, AttackUnlockAt - os.clock()), function()
			ClearAttackDebounce()
			ClearAttacking()
		end)
		Character:SetAttribute("DashSlashing", false)
	end

	Connection = Character.AttributeChanged:Connect(function()
		if not CanContinue(Player, Character, Window.Weapon) then
			Stop()
		end
	end)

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
	TimelineConnection = RunService.PostSimulation:Connect(function()
		if not CanHit() or Character.PrimaryPart ~= Root then
			Stop()
			return
		end

		if Approaching then
			if Player then
				local Facing = Root.CFrame.LookVector * Vector3.new(1, 0, 1)
				if Facing.Magnitude > 0.001 then
					Direction = Facing.Unit
				end
			end
			local Frame = CFrame.lookAlong(Root.Position, Direction)
			if workspace:GetServerTimeNow() >= ApproachEndsAt or Root.Anchored
				or HitboxService:LayerRaycast(Character, Root.Position, Direction * Config.WallStopDistance, WallParams)
				or HasEnemyAhead(Character, Player, Frame, EnemyParams, WallParams) then
				StopApproach()
				Track:AdjustSpeed(1)
				return
			end

			if not PausedAt and Track.TimePosition >= Config.ApproachHoldTime then
				Track:AdjustSpeed(0)
				Track.TimePosition = Config.ApproachHoldTime
				PausedAt = os.clock()
			end
			return
		end

		local Position = Track.TimePosition
		if Position >= ANIMATION_END_TIME then
			Stop()
		elseif not SwingStarted and Position >= SWING_TIME then
			SwingStarted = true
			StartHitbox()
		end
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
	local MaxLunge = NPC_DASH_SPEED * Config.ApproachDuration
	if Offset.Magnitude <= AttackDistance or Distance <= NPC_MINIMUM_APPROACH_DISTANCE
		or Distance > MaxLunge + APPROACH_SIZE.Z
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
	local RollSpeed = math.min(NPC_DASH_SPEED, (Distance - NPC_MINIMUM_APPROACH_DISTANCE) / NPC_FOLLOWUP_DELAY)
	local RollPush = KnockbackService:Push(Character, Direction * RollSpeed, NPC_ROLL_MOVEMENT_DURATION)
	task.delay(NPC_FOLLOWUP_DELAY, function()
		if Target:IsDescendantOf(workspace) and not Target:GetAttribute("Downed")
			and DamageService:CanDamage(Target, Character) then
			self:TryStart(nil, Character, Id, nil, RollPush)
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
	PartyService = Knit.GetService("PartyService")
end

return DashSlashService
