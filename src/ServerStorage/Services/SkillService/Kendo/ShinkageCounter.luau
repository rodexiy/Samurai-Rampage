local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)

local AnimationService = Knit.GetService("AnimationService")
local DamageService = Knit.GetService("DamageService")
local DebounceService = Knit.GetService("DebounceService")
local HitboxService = Knit.GetService("HitboxService")
local HitService = Knit.GetService("HitService")
local KnockbackService = Knit.GetService("KnockbackService")
local RenderService = Knit.GetService("RenderService")
local SkillService = Knit.GetService("SkillService")
local StaminaService = Knit.GetService("StaminaService")

local ShinkageCounter = {}
local SkillName = "ShinkageCounter"
local Cooldown = 25
local MaxCastDuration = 10
local WindupDuration = 0.25
local HitDelay = 0.2
local MissRecovery = 0.5
local BaseDamage = 25
local TargetDistance = 4

local Animations = ReplicatedStorage.Assets.Animations.Skills.Kendo.ShinkageCounter
local Start = Animations.ShinkageCounterStart :: Animation
local CounterSlash = Animations.ShinkageCounterSlash :: Animation
local Countered = Animations.ShinkageCountered :: Animation

task.defer(function()
	ContentProvider:PreloadAsync({ Start, CounterSlash, Countered })
end)

type Cast = {
	Root: BasePart,
	Phase: "Windup" | "Waiting" | "Slash" | "Recovery",
	StartTrack: AnimationTrack,
	SlashTrack: AnimationTrack?,
	Connections: { RBXScriptConnection },
	UnlockCaster: () -> (),
	ReleaseCasterRoot: () -> (),
	DamageConnection: RBXScriptConnection?,
	UnregisterCounter: (() -> ())?,
	ReleaseTarget: (() -> ())?,
}

local Casts: { [Model]: Cast } = {}
local Interrupted = { "Died", "Downed", "Ragdoll", "PostureBreak", "Clashed" }

local function GetAvailableRoot(Character: Model): BasePart?
	local Root = Character.PrimaryPart
	if not Root or Root.Anchored or not Character:IsDescendantOf(workspace) or Character:GetAttribute("CounterLocked")
		or Character:GetAttribute("Mounted") or Character:GetAttribute("Carried") then
		return nil
	end

	for _, Attribute in Interrupted do
		if Character:GetAttribute(Attribute) then
			return nil
		end
	end
	return Root
end

local function WatchInterruption(Character: Model, Root: BasePart, OnInterrupt: () -> ()): { RBXScriptConnection }
	local Connections = {
		Root.Destroying:Once(OnInterrupt),
		Character.AncestryChanged:Connect(function()
			if not Character:IsDescendantOf(workspace) then
				OnInterrupt()
			end
		end),
	}
	for _, Attribute in Interrupted do
		table.insert(Connections, Character:GetAttributeChangedSignal(Attribute):Connect(function()
			if Character:GetAttribute(Attribute) then
				OnInterrupt()
			end
		end))
	end
	return Connections
end

local function LockCharacter(Character: Model, Root: BasePart): (() -> (), () -> ())
	Character:SetAttribute("CounterLocked", true)
	local UnlockMovement = DebounceService:AddDebounce(Character, "SkillLockMovement", MaxCastDuration)
	local UnlockAttack = DebounceService:AddDebounce(Character, "UsingSkillCantAttack", MaxCastDuration)
	Root.AssemblyLinearVelocity = Vector3.zero
	Root.AssemblyAngularVelocity = Vector3.zero
	Root.Anchored = true

	local AnchorHeld = true
	local function ReleaseRoot()
		if not AnchorHeld then
			return
		end
		AnchorHeld = false
		if Root.Parent then
			Root.Anchored = false
		end
	end

	local function Unlock()
		ReleaseRoot()
		UnlockMovement()
		UnlockAttack()
		Character:SetAttribute("CounterLocked", nil)
	end

	return Unlock, ReleaseRoot
end

local function LoadTrack(Character: Model, Clip: Animation): AnimationTrack?
	local Animator = AnimationService:GetAnimator(Character) :: Animator?
	if not Animator then
		return nil
	end

	local Track = Animator:LoadAnimation(Clip)
	Track.Priority = Enum.AnimationPriority.Action4
	Track.Looped = false
	return Track
end

local function Stop(Track: AnimationTrack?)
	if Track then
		if Track.IsPlaying then
			Track:Stop(0.1)
		end
		Debris:AddItem(Track, 0.2)
	end
end

local function StopListening(Cast: Cast)
	if Cast.DamageConnection then
		Cast.DamageConnection:Disconnect()
		Cast.DamageConnection = nil
	end
	if Cast.UnregisterCounter then
		Cast.UnregisterCounter()
		Cast.UnregisterCounter = nil
	end
end

local function Finish(Character: Model, Cast: Cast)
	if Casts[Character] ~= Cast then
		return
	end

	Casts[Character] = nil
	StopListening(Cast)
	for _, Connection in Cast.Connections do
		Connection:Disconnect()
	end
	if Cast.ReleaseTarget then
		Cast.ReleaseTarget()
	end
	Stop(Cast.StartTrack)
	Stop(Cast.SlashTrack)
	Cast.UnlockCaster()
	if SkillService:GetSkillState(Character, SkillName) then
		SkillService:SetSkillData(Character, SkillName, nil)
	end
end

local function GetTargetFrame(Character: Model, Root: BasePart, Target: Model, TargetRoot: BasePart): CFrame?
	local Forward = Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if Forward.Magnitude < 0.001 then
		return nil
	end
	Forward = Forward.Unit

	local Params = RaycastParams.new()
	Params.RespectCanCollide = true
	Params.FilterDescendantsInstances = { Character, Target }
	local Origin = CFrame.lookAlong(Root.Position, Forward)
	local Obstruction = HitboxService:LayerBlockcast(Character, Origin, TargetRoot.Size, Forward * TargetDistance, Params)
	local Distance = if Obstruction then Obstruction.Distance - 0.2 else TargetDistance
	if Distance < 2 then
		return nil
	end
	return CFrame.lookAlong(Root.Position + Forward * Distance, -Forward)
end

local function Strike(Character: Model, Target: Model)
	local Damage = DamageService:CalculateDamage(Character, Target, BaseDamage, { "Weapon" })
	local Data = { By = "Weapon", NoStun = true, CounterSlash = true }
	local Result = HitService:Hit(Target, Character, Damage, Data)
	HitService:ResolveHitResult(Target, Character, Damage, Data, Result)
	if Result == "Hit" and Target:IsDescendantOf(workspace) then
		KnockbackService:Fling(Target, Character, true)
	end
end

local function Capture(Character: Model, Cast: Cast, Target: Model): boolean
	local TargetRoot = GetAvailableRoot(Target)
	if Cast.Phase ~= "Waiting" or not TargetRoot or Target.Parent == workspace:FindFirstChild("NPCs")
		or not DamageService:CanDamage(Target, Character) then
		return false
	end

	local Frame = GetTargetFrame(Character, Cast.Root, Target, TargetRoot)
	if not Frame then
		return false
	end

	local SlashTrack = LoadTrack(Character, CounterSlash)
	local TargetTrack = LoadTrack(Target, Countered)
	if not SlashTrack or not TargetTrack then
		Stop(SlashTrack)
		Stop(TargetTrack)
		return false
	end

	Cast.Phase = "Slash"
	Cast.SlashTrack = SlashTrack
	StopListening(Cast)
	Cast.StartTrack:Stop(0.05)
	SkillService:TryCancelSkillData(Target, true)
	AnimationService:StopAttackAnimations(Target)
	local UnlockTarget = LockCharacter(Target, TargetRoot)
	Target:PivotTo(Frame * TargetRoot.CFrame:ToObjectSpace(Target:GetPivot()))

	local TargetConnections: { RBXScriptConnection }
	local function ReleaseTarget()
		Cast.ReleaseTarget = nil
		for _, Connection in TargetConnections do
			Connection:Disconnect()
		end
		Stop(TargetTrack)
		UnlockTarget()
	end
	TargetConnections = WatchInterruption(Target, TargetRoot, ReleaseTarget)
	Cast.ReleaseTarget = ReleaseTarget

	table.insert(Cast.Connections, SlashTrack.Stopped:Once(function()
		Finish(Character, Cast)
	end))
	TargetTrack:Play()
	SlashTrack:Play()

	task.delay(HitDelay, function()
		if Casts[Character] ~= Cast then
			return
		end

		-- The remaining attack animation must not prevent incoming knockback.
		Cast.ReleaseCasterRoot()
		if Cast.ReleaseTarget then
			Cast.ReleaseTarget()
			Strike(Character, Target)
		end
	end)
	return true
end

function ShinkageCounter.Caller(Character: Model, Data: { InputState: Enum.UserInputState? }): boolean
	local Root = GetAvailableRoot(Character)
	local SwordCost = Character:GetAttribute("SwordStaminaCost")
	if Data.InputState == Enum.UserInputState.End or not Root or typeof(SwordCost) ~= "number"
		or Character:GetAttribute("WeaponType") ~= "Katana" or not Character:GetAttribute("WeaponEquipped")
		or Character:GetAttribute("Equipping") or Character:GetAttribute("Unequipping")
		or Character:GetAttribute("ShinkageCounterDebounce") or Character:GetAttribute("SkillLockMovement")
		or Casts[Character] or not Validate:CanUseCounter(Character, SwordCost * 2) then
		return false
	end

	local Track = LoadTrack(Character, Start)
	if not Track then
		return false
	end

	local UnlockCaster, ReleaseCasterRoot = LockCharacter(Character, Root)
	local Cast: Cast = {
		Root = Root,
		Phase = "Windup",
		StartTrack = Track,
		Connections = {},
		UnlockCaster = UnlockCaster,
		ReleaseCasterRoot = ReleaseCasterRoot,
	}
	Casts[Character] = Cast
	Cast.Connections = WatchInterruption(Character, Root, function()
		Finish(Character, Cast)
	end)
	local StartHealth = Character:GetAttribute("Health") :: number
	Cast.DamageConnection = DamageService:ObserveDamage(function(Victim: Model)
		if Victim == Character and Cast.Phase == "Windup" then
			Finish(Character, Cast)
		end
	end)
	table.insert(Cast.Connections, Track.Stopped:Once(function()
		if Cast.Phase == "Windup" or Cast.Phase == "Waiting" then
			Cast.Phase = "Recovery"
			StopListening(Cast)
			Cast.ReleaseCasterRoot()
			task.delay(MissRecovery, Finish, Character, Cast)
		end
	end))

	SkillService:SetSkillData(Character, SkillName, "Release")
	DebounceService:AddDebounce(Character, "ShinkageCounterDebounce", Cooldown, true)
	StaminaService:RemoveStamina(Character, SwordCost * 2)
	Track:Play()
	RenderService:RenderNearby("Combat", "Kanji", { Character = Character })

	task.delay(WindupDuration, function()
		if Casts[Character] ~= Cast or Cast.Phase ~= "Windup" then
			return
		end
		if (Character:GetAttribute("Health") :: number) < StartHealth then
			Finish(Character, Cast)
			return
		end

		StopListening(Cast)
		Cast.Phase = "Waiting"
		Cast.UnregisterCounter = HitService:RegisterCounter(Character, function(Target: Model): boolean
			return Capture(Character, Cast, Target)
		end)
	end)
	task.delay(MaxCastDuration, Finish, Character, Cast)
	return true
end

return ShinkageCounter
