local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local PostureService = Knit.CreateService({
	Name = "PostureService",
	Client = {
		BlockRequest = Knit.CreateSignal(),
		BlockResult = Knit.CreateSignal(),
	},
})

local Validate = require(ReplicatedStorage.Shared.Validate)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local Effects = TalentConfig.Effects

local BlockSequences: { [Model]: number } = setmetatable({}, { __mode = "k" })
local PendingBlocks: { [Model]: RBXScriptConnection } = setmetatable({}, { __mode = "k" })
local BlockObservers: { [Model]: RBXScriptConnection } = setmetatable({}, { __mode = "k" })
local ParryRefreshAvailable: { [Model]: boolean } = setmetatable({}, { __mode = "k" })
local DoubleParries: { [Model]: { FirstAttackerId: number, ExpiresAt: number } } = setmetatable({}, { __mode = "k" }) :: any
local DOUBLE_PARRY_WINDOW = 0.15

local DebounceService
local AnimationService
local RenderService
local WeaponService
local StaminaService
local SkillTreeService
local QuestService
local TalentService
local DashSlashService
local HitboxService
local LayerService

local GetModelMass = require(ReplicatedStorage.Shared.Utils.GetModelMass)
local HEAVY_DEFLECT_DURATION = 0.85
local HEAVY_RECOIL_DURATION = 0.5
local DUEL_CLASH_DISTANCE = 12
local RECOIL_WALL_CLEARANCE = 0.1
local RECOIL_PROBE_DEPTH = 0.1

type HeavyRecoil = {
	Force: BodyVelocity,
	PreviousOwner: Player?,
	WasAutomatic: boolean?,
	Connection: RBXScriptConnection?,
}
local HeavyRecoils: { [BasePart]: HeavyRecoil } = setmetatable({}, { __mode = "k" })

local function LockHeavyDeflectRotation(Character: Model, RootPart: BasePart, Track: AnimationTrack?)
	local PreviousAttachment = RootPart:FindFirstChild("HeavyDeflectRotation")
	local PreviousAlignment = PreviousAttachment and PreviousAttachment:FindFirstChildWhichIsA("AlignOrientation")
	local Attachment = Instance.new("Attachment")
	Attachment.Name = "HeavyDeflectRotation"
	local Alignment = Instance.new("AlignOrientation")
	Alignment.Mode = Enum.OrientationAlignmentMode.OneAttachment
	Alignment.Attachment0 = Attachment
	Alignment.CFrame = if PreviousAlignment then PreviousAlignment.CFrame else RootPart.CFrame.Rotation
	Alignment.RigidityEnabled = true
	Alignment.Parent = Attachment
	Attachment.Parent = RootPart

	local Connections: { RBXScriptConnection } = {}
	local function UpdateLock()
		local Animating = Track and (Track.IsPlaying or Track.WeightCurrent > 0)
		if Character:GetAttribute("Ragdoll") or Character:GetAttribute("Mounted")
			or (not Character:GetAttribute("HeavyDeflect") and not Animating) then
			Attachment:Destroy()
		end
	end

	Attachment.Destroying:Once(function()
		for _, Connection in Connections do
			Connection:Disconnect()
		end
	end)
	for _, Attribute in { "HeavyDeflect", "Ragdoll", "Mounted" } do
		table.insert(Connections, Character:GetAttributeChangedSignal(Attribute):Connect(UpdateLock))
	end
	if Track then
		local function FinishAnimation()
			Track = nil
			UpdateLock()
		end

		table.insert(Connections, Track.Ended:Once(FinishAnimation))
		table.insert(Connections, Track.Destroying:Once(FinishAnimation))
	end
	UpdateLock()
end

local function FinishHeavyRecoil(Character: Model, RootPart: BasePart, Recoil: HeavyRecoil)
	if HeavyRecoils[RootPart] ~= Recoil then
		return
	end
	HeavyRecoils[RootPart] = nil
	if Recoil.Connection then
		Recoil.Connection:Disconnect()
	end
	Recoil.Force:Destroy()

	if Recoil.WasAutomatic == nil or not RootPart.Parent or not Character:IsDescendantOf(workspace)
		or Character.PrimaryPart ~= RootPart
		or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Mounted")
		or not RootPart:CanSetNetworkOwnership() or RootPart:GetNetworkOwner() or RootPart:GetNetworkOwnershipAuto() then
		return
	end

	local PreviousOwner = Recoil.PreviousOwner
	if Recoil.WasAutomatic or not PreviousOwner or PreviousOwner.Parent ~= Players then
		RootPart:SetNetworkOwnershipAuto()
	else
		RootPart:SetNetworkOwner(PreviousOwner)
	end
end

local function GetWallHit(
	Character: Model,
	RootPart: BasePart,
	Direction: Vector3,
	Travel: number,
	Params: RaycastParams
): (RaycastResult?, number)
	local RootFrame = RootPart.CFrame
	local Size = RootPart.Size
	local Across = Vector3.new(-Direction.Z, 0, Direction.X)
	local Width = math.abs(RootFrame.RightVector:Dot(Across)) * Size.X
		+ math.abs(RootFrame.LookVector:Dot(Across)) * Size.Z
	local HalfDepth = (math.abs(RootFrame.RightVector:Dot(Direction)) * Size.X
		+ math.abs(RootFrame.LookVector:Dot(Direction)) * Size.Z) / 2
	local Clearance = math.max(0, HalfDepth - RECOIL_PROBE_DEPTH / 2) + RECOIL_WALL_CLEARANCE

	-- Sweep from the center so a wall already touching the front of the character is still detected.
	local Probe = Vector3.new(math.max(Width, RECOIL_PROBE_DEPTH), Size.Y, RECOIL_PROBE_DEPTH)
	local Frame = CFrame.lookAt(RootPart.Position, RootPart.Position + Direction)
	Params.CollisionGroup = RootPart.CollisionGroup
	return HitboxService:LayerBlockcast(Character, Frame, Probe, Direction * (Travel + Clearance), Params), Clearance
end

function PostureService:GetClashDirection(First: Model, Second: Model): Vector3
	local FirstRoot, SecondRoot = First.PrimaryPart, Second.PrimaryPart
	local FirstPosition = if FirstRoot then FirstRoot.Position else First:GetPivot().Position
	local SecondPosition = if SecondRoot then SecondRoot.Position else Second:GetPivot().Position
	local Offset = FirstPosition - SecondPosition
	local Horizontal = Vector3.new(Offset.X, 0, Offset.Z)
	if Horizontal.Magnitude > 0.001 then
		return Horizontal.Unit
	end

	local _, Yaw = First:GetPivot():ToOrientation()
	return -CFrame.Angles(0, Yaw, 0).LookVector
end

function PostureService:PushHeavyDeflect(
	Character: Model,
	Opponent: Model,
	Direction: Vector3,
	Speed: number,
	Duration: number,
	Track: AnimationTrack?
)
	local RootPart = Character.PrimaryPart
	if not RootPart or RootPart.Anchored or not Character:IsDescendantOf(workspace)
		or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Mounted") then
		return
	end

	local Mass = RootPart.AssemblyMass
	if Mass <= 0 or Mass == math.huge then
		return
	end

	local Previous = HeavyRecoils[RootPart]
	local PreviousOwner = Previous and Previous.PreviousOwner
	local WasAutomatic = if Previous then Previous.WasAutomatic else nil
	if Previous then
		if Previous.Connection then
			Previous.Connection:Disconnect()
		end
		Previous.Force:Destroy()
	end

	if RootPart:CanSetNetworkOwnership() then
		local Owner = RootPart:GetNetworkOwner()
		local Automatic = RootPart:GetNetworkOwnershipAuto()
		if Owner or Automatic then
			PreviousOwner = Owner
			WasAutomatic = Automatic
			RootPart:SetNetworkOwner(nil)
		end
	end

	LockHeavyDeflectRotation(Character, RootPart, Track)
	RootPart.AssemblyAngularVelocity = Vector3.zero

	local BodyVelocity = Instance.new("BodyVelocity")
	BodyVelocity.MaxForce = Vector3.new(1, 0, 1) * 5000 * Mass
	BodyVelocity.Velocity = Direction * Speed
	BodyVelocity.P = 850
	BodyVelocity.Parent = RootPart

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, Opponent }
	Params.RespectCanCollide = true
	Params.IgnoreWater = true

	local Recoil: HeavyRecoil = { Force = BodyVelocity, PreviousOwner = PreviousOwner, WasAutomatic = WasAutomatic }
	HeavyRecoils[RootPart] = Recoil
	local Started = false
	Recoil.Connection = RunService.PreSimulation:Connect(function(DeltaTime: number)
		if HeavyRecoils[RootPart] ~= Recoil or DeltaTime <= 0 then
			return
		end
		if not RootPart.Parent or not BodyVelocity.Parent or not Character:IsDescendantOf(workspace)
			or Character.PrimaryPart ~= RootPart or RootPart.Anchored
			or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Mounted") then
			FinishHeavyRecoil(Character, RootPart, Recoil)
			return
		end

		local Velocity = RootPart.AssemblyLinearVelocity
		local Travel = math.max(Speed, Velocity:Dot(Direction)) * DeltaTime
		local Hit, Clearance = GetWallHit(Character, RootPart, Direction, Travel, Params)
		local AllowedSpeed = if Hit then math.clamp((Hit.Distance - Clearance) / DeltaTime, 0, Speed) else Speed
		local RecoilVelocity = Direction * AllowedSpeed
		BodyVelocity.Velocity = RecoilVelocity
		if Hit or not Started then
			Started = true
			RootPart.AssemblyLinearVelocity = Vector3.new(RecoilVelocity.X, Velocity.Y, RecoilVelocity.Z)
		end
	end)
	task.delay(Duration, function()
		FinishHeavyRecoil(Character, RootPart, Recoil)
	end)
end

local function ApplyHeavyDeflect(
	Character: Model,
	Attacker: Model,
	Direction: Vector3,
	ShowEffect: boolean,
	PlaySound: boolean?
)
	DebounceService:AddDebounce(Character, "HeavyDeflect", HEAVY_DEFLECT_DURATION)
	if not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Downed") then
		local Speed = 25 * (if TalentService:Has(Character, "Firm Footing") then Effects.GuardPushMultiplier else 1)
		local Track = AnimationService:PlayAnimation(Character, ReplicatedStorage.Assets.Animations.Combat.HeavyDeflect)
		if Track then
			Track.Looped = false
		end
		PostureService:PushHeavyDeflect(Character, Attacker, Direction, Speed, HEAVY_RECOIL_DURATION, Track)
	end

	if ShowEffect then
		RenderService:RenderNearby("Combat", "HeavyDeflect", {
			Character = Character,
			Attacker = Attacker,
			PlaySound = PlaySound,
		})
	end
end

function PostureService:CanAutoParryShot(Character: Model): boolean
	local Player = Players:GetPlayerFromCharacter(Character)
	return Player ~= nil and Player:GetAttribute("AutoParryShots") == true
		and not Character:GetAttribute("Downed") and Validate:CanBlock(Character)
end

function PostureService:LastHitReset(Attacker: Model, Data: { any })
	if Attacker:GetAttribute("ComboCounter") == 5 and Data.By and Data.By == "Weapon" then
		Attacker:SetAttribute("ComboCounter", 0)
		DebounceService:RemoveDebounce(Attacker, "ComboDebounce")
	end
end

function PostureService:Clash(First: Model, Second: Model)
	for _, Character in { First, Second } do
		DebounceService:AddDebounce(Character, "Clashed", HEAVY_DEFLECT_DURATION)
		Character:SetAttribute("Running", false)
		Character:SetAttribute("Blocking", false)
		AnimationService:StopAttackAnimations(Character)
		AnimationService:StopAnimationFind(Character, "Block")
		AnimationService:StopAnimationFind(Character, "Deflected")
	end

	local Direction = self:GetClashDirection(First, Second)
	ApplyHeavyDeflect(First, Second, Direction, true, true)
	ApplyHeavyDeflect(Second, First, -Direction, true)
end

function PostureService:TryDuelClash(First: Model, Second: Model): boolean
	local FirstRoot, SecondRoot = First.PrimaryPart, Second.PrimaryPart
	if not FirstRoot or not SecondRoot or not First:IsDescendantOf(workspace) or not Second:IsDescendantOf(workspace)
		or First:GetAttribute("Died") or Second:GetAttribute("Died")
		or (FirstRoot.Position - SecondRoot.Position).Magnitude > DUEL_CLASH_DISTANCE
		or not LayerService:CanInteract(First, Second) then
		return false
	end

	self:Clash(First, Second)
	return true
end

function PostureService:CanDoubleParry(Character: Model, Attacker: Model): boolean
	local Window = DoubleParries[Character]
	if not Window or os.clock() >= Window.ExpiresAt or Character:GetAttribute("Rolling")
		or Character:GetAttribute("Downed") or Character:GetAttribute("Ragdoll") or Character:GetAttribute("PostureBreak") then
		return false
	end

	local Player = Players:GetPlayerFromCharacter(Attacker)
	return Player ~= nil and Character ~= Attacker and Player.UserId ~= Window.FirstAttackerId
end

function PostureService:Deflected(Character: Model, Attacker: Model, Damage: number, Data: { any }, DoubleParry: boolean?)
	if Character:GetAttribute("ForceField") then
		return
	end

	local HadParryWindow = Character:GetAttribute("DeflectTime") == true
	if DoubleParry then
		-- Leave the spent window in place until the next manual parry, even during a barrage.
		DoubleParries[Character].ExpiresAt = 0
	elseif Data.ExtendDeflectTime and Character:GetAttribute("Blocking") then
		DebounceService:AddDebounce(Character, "DeflectTime", Data.ExtendDuration or 0.125)
	end

	if HadParryWindow and not DoubleParry and Players:GetPlayerFromCharacter(Character) then
		ParryRefreshAvailable[Character] = true
		if not DoubleParries[Character] and not Data.Ranged and Damage > 0 and Character ~= Attacker then
			local Player = Players:GetPlayerFromCharacter(Attacker)
			if Player then
				DoubleParries[Character] = { FirstAttackerId = Player.UserId, ExpiresAt = os.clock() + DOUBLE_PARRY_WINDOW }
			end
		end
	end

	local IsCounter = false

	if not Data.Ranged and Data.By ~= "Kick" then
		PostureService:LastHitReset(Attacker, Data)

		DebounceService:RemoveDebounce(Attacker, "BlockDebounce")
		DebounceService:AddDebounce(Attacker, "BeenDeflected", 0.75)
	end

	TalentService:OnParry(Character)
	DebounceService:AddDebounce(Character, "HasDeflected", if TalentService:Has(Character, "Retake Initiative") then Effects.ParryRecovery else 0.25)

	AnimationService:StopAnimationFind(Character, "Deflected")
	local CombatAnimations = WeaponService:GetCombatAnimationFolder(Character)
	local DeflectAnimations = CombatAnimations.Deflected:GetChildren()
	local Animation = AnimationService:PlayAnimation(Character, DeflectAnimations[math.random(1, #DeflectAnimations)])
	Animation.Priority = Enum.AnimationPriority.Action3
	Animation.Name = "Deflected"

	local _, ry = Character:GetPivot():ToOrientation()
	local CharacterLookVector = (CFrame.new(Character:GetPivot().Position) * CFrame.Angles(0, ry, 0)).LookVector
	if Data.HeavyDeflect then
		ApplyHeavyDeflect(Character, Attacker, -CharacterLookVector, Players:GetPlayerFromCharacter(Character) ~= nil)
	elseif not Data.DontApplyForce then
		local RootPart = Character.PrimaryPart
		local BodyVelocity = Instance.new("BodyVelocity")
		BodyVelocity.MaxForce = Vector3.new(1, 0, 1) * 5000 * GetModelMass(Attacker)
		BodyVelocity.Velocity = CharacterLookVector * -17.5 * (if TalentService:Has(Character, "Firm Footing") then Effects.GuardPushMultiplier else 1)
		BodyVelocity.P = 850
		BodyVelocity.Parent = RootPart

		Debris:AddItem(BodyVelocity, 0.2)
	end

	if not Data.Ranged and Data.By ~= "Kick" then
		AnimationService:StopAnimationFind(Attacker, "Deflected")
		AnimationService:StopAttackAnimations(Attacker)
		local AttackerAnimations = WeaponService:GetCombatAnimationFolder(Attacker)
		local AttackerDeflectAnimations = AttackerAnimations.Deflected:GetChildren()

		local AttackerAnimation =
			AnimationService:PlayAnimation(Attacker, AttackerDeflectAnimations[math.random(1, #AttackerDeflectAnimations)])
		AttackerAnimation.Priority = Enum.AnimationPriority.Action3
		AttackerAnimation.Name = "Deflected"

		local AttackerPostureDamage = if Attacker:GetAttribute("IsAI") then Damage else Damage / 2
		PostureService:DealPostureDamage(Attacker, AttackerPostureDamage, not Attacker:GetAttribute("IsAI"), Character)
	end

	if not Character:GetAttribute("IsAI") then
		if SkillTreeService:IsSkillUnlocked(Character, "Deflect Stamina Recovery") then
			StaminaService:AddStamina(Character, Damage / Effects.ParryStaminaDivisor)
		else
			StaminaService:AddStamina(Character, Damage / 2)
		end
	end

	if not DoubleParry then
		local DeflectedPostureDamage = if Character:GetAttribute("IsAI") then Damage else Damage / 2
		PostureService:DealPostureDamage(Character, DeflectedPostureDamage, true, Attacker)
	end

	RenderService:RenderNearby("Combat", "Deflect", {
		Character = Character,
		Attacker = Attacker,
		RayCFrame = Data.RayCFrame,
		IsCounter = IsCounter,
		Ranged = Data.Ranged,
	})

	return "Deflect"
end

-- The shell takes one third of the posture damage and skips the normal block reaction.
function PostureService:Blocked(Character: Model, Attacker: Model, Damage: number, Data: { any }, ByShell: boolean?)
	DebounceService:AddDebounce(Attacker, "BeenBlocked", 0.15)
	if not ByShell then
		DebounceService:AddDebounce(Character, "HasBlocked", if TalentService:Has(Character, "Defensive Retreat") then Effects.BlockRecovery else 0.65)
	end

	if Character:GetAttribute("ForceField") then
		return
	end

	local CombatAnimations = WeaponService:GetCombatAnimationFolder(Character)

	if not ByShell then
		AnimationService:PlayAnimation(Character, CombatAnimations.BlockHit)

		if Data.PostureBreak then
			PostureService:PostureBreak(Character, Attacker)
			return
		end
	end

	local Multiplier = if Data.Action == "StrongAttack" and TalentService:Has(Attacker, "Committed Attack") then Effects.HeavyPostureMultiplier else 1
	local PostureDamage = Damage * 2 * Multiplier + (Data.TalentPosture or 0)
	PostureService:DealPostureDamage(Character, if ByShell then PostureDamage / 3 else PostureDamage, false, Attacker)

	if not Character:GetAttribute("PostureBreak") then
		TalentService:OnBlock(Character)
	end

	if not Data.Ranged and Data.By ~= "Kick" then
		AnimationService:StopAttackAnimations(Attacker)
		PostureService:LastHitReset(Attacker, Data)
		AnimationService:PlayAnimation(Attacker, CombatAnimations.BlockHit)
	end

	local RayCFrame = Data.RayCFrame
	if ByShell and not RayCFrame then
		RayCFrame = Character:GetPivot() * CFrame.new(0, 0, 1)
	end
	RenderService:RenderNearby(
		"Combat",
		"Block",
		{ Character = Character, Attacker = Attacker, RayCFrame = RayCFrame, Ranged = Data.Ranged }
	)

	return "Block"
end

function PostureService:Dodged(Character: Model, _Attacker: Model)
	if Character:GetAttribute("ForceField") then
		return
	end

	DashSlashService:CancelConversion(Character)
	RenderService:RenderNearby("Combat", "Dodge", { Character = Character })
	return "Dodge"
end

function PostureService:PostureBreak(Character: Model, Attacker: Model)
	if Character:GetAttribute("PostureBreak") then
		return
	end

	Attacker:SetAttribute("ComboCounter", math.max(0, Attacker:GetAttribute("ComboCounter") - 2))
	DebounceService:RemoveDebounce(Attacker, "ComboDebounce")

	ParryRefreshAvailable[Character] = nil
	DoubleParries[Character] = nil
	DebounceService:RemoveDebounce(Character, "BlockDebounce")

	DebounceService:AddDebounce(Character, "PostureBreak", TalentService:GetPostureBreakDuration(Character))
	TalentService:OnGuardBreak(Attacker)
	AnimationService:PlayAnimation(Character, game.ReplicatedStorage.Assets.Animations.Combat.PostureBreak)

	Character:SetAttribute("Posture", 0)
	Character:SetAttribute("Blocking", false)
	AnimationService:StopAnimationFind(Character, "Block")

	DebounceService:RemoveDebounce(Character, "DeflectTime")

	RenderService:RenderNearby("Combat", "PostureBreak", { Character = Character, Attacker = Attacker })
end

function PostureService:DealPostureDamage(Character: Model, Damage: number, ByDeflect: boolean, Attacker: Model)
	if Character:GetAttribute("Downed") or Character:GetAttribute("IntroWakeUp") then
		return
	end
	Character:SetAttribute(
		"Posture",
		math.clamp(Character:GetAttribute("Posture") + Damage, 0, Character:GetAttribute("MaxPosture"))
	)

	if not ByDeflect and Character:GetAttribute("Posture") >= Character:GetAttribute("MaxPosture") then
		PostureService:PostureBreak(Character, Attacker)
	end
end

function PostureService:RecoverPostureDamage(Character: Model, Amount: number)
	Character:SetAttribute(
		"Posture",
		math.clamp(Character:GetAttribute("Posture") - Amount, 0, Character:GetAttribute("MaxPosture"))
	)
end

-- A parry can expire without leaving a standing guard.
function PostureService:OpenParryWindow(Character: Model)
	DoubleParries[Character] = nil
	DebounceService:AddDebounce(Character, "DeflectTime", 0.175)
end

-- NoParry raises the guard without a parry window: blows are blocked, not deflected.
function PostureService:Block(Character: Model, State: boolean, NoParry: boolean?): boolean
	if State then
		if Character:GetAttribute("Blocking") then
			return true
		end

		local IsAI = Character:GetAttribute("IsAI") == true
		if IsAI then
			Character:SetAttribute("Attacking", false)
			Character:SetAttribute("Attack", false)
		end

		if not Validate:CanBlock(Character) then
			return false
		end

		local AlreadyDeflecting = Character:GetAttribute("DeflectTime") == true
		local CanRefreshParry = ParryRefreshAvailable[Character] == true
		ParryRefreshAvailable[Character] = nil

		if not NoParry and (CanRefreshParry or not AlreadyDeflecting) then
			local TimeSinceRelease = tick() - (Character:GetAttribute("StopBlockingTick") or 0)
			if not CanRefreshParry and not IsAI and TimeSinceRelease < 0.07 then
				Character:SetAttribute("AppliedPenality", true)
			else
				self:OpenParryWindow(Character)
			end
		end

		Character:SetAttribute("Blocking", true)
		AnimationService:StopAttackAnimations(Character)

		local Player = Players:GetPlayerFromCharacter(Character)
		if Player then
			QuestService:CallQuestFunction(Player, "CombatAction", "Block")
		end

		if IsAI and not AlreadyDeflecting then
			local CombatFolder = WeaponService:GetCombatAnimationFolder(Character)
			if CombatFolder then
				AnimationService:PlayAnimation(Character, CombatFolder.Block)
			end
		end

		return true
	else
		if not Character:GetAttribute("Blocking") then
			return false
		end
		if Character:GetAttribute("AppliedPenality") then
			Character:SetAttribute("AppliedPenality", false)
		end

		if Character:GetAttribute("IsAI") then
			AnimationService:StopAnimationFind(Character, "Block")
		end

		Character:SetAttribute("Blocking", false)
		Character:SetAttribute("StopBlockingTick", tick())
		return false
	end
end
local function CancelPendingBlock(Character: Model)
	local Connection = PendingBlocks[Character]
	if Connection then
		PendingBlocks[Character] = nil
		Connection:Disconnect()
	end
end

function PostureService:RequestBlock(Player: Player, Character: Model, State: boolean, Sequence: number)
	if typeof(Character) ~= "Instance" or not Character:IsA("Model") or Player.Character ~= Character
		or typeof(State) ~= "boolean" or typeof(Sequence) ~= "number"
		or Sequence ~= Sequence or Sequence <= 0 or Sequence >= math.huge or Sequence % 1 ~= 0 then
		return
	end

	if Sequence <= (BlockSequences[Character] or 0) then
		return
	end

	BlockSequences[Character] = Sequence
	CancelPendingBlock(Character)
	local function PublishBlock()
		if Player.Character == Character then
			self.Client.BlockResult:Fire(Player, Character, BlockSequences[Character], Character:GetAttribute("Blocking") == true)
		end
	end

	if not BlockObservers[Character] then
		BlockObservers[Character] = Character:GetAttributeChangedSignal("Blocking"):Connect(PublishBlock)
		Character.Destroying:Connect(function()
			BlockSequences[Character] = nil
			PendingBlocks[Character] = nil
			BlockObservers[Character] = nil
			ParryRefreshAvailable[Character] = nil
		end)
	end

	if not State then
		self:Block(Character, false)
		PublishBlock()
		return
	end

	local function TryBlock()
		if Player.Character ~= Character or BlockSequences[Character] ~= Sequence
			or not Character:IsDescendantOf(workspace) or Character:GetAttribute("RealmEditing") then
			CancelPendingBlock(Character)
			return
		end

		if not Validate:CanBlock(Character) then
			return
		end

		-- Disconnect before Block changes attributes and triggers another attempt.
		CancelPendingBlock(Character)
		self:Block(Character, true)
	end

	PendingBlocks[Character] = Character.AttributeChanged:Connect(TryBlock)
	TryBlock()
	if BlockSequences[Character] == Sequence then
		PublishBlock()
	end
end

function PostureService.KnitInit()
	DebounceService = Knit.GetService("DebounceService")
	AnimationService = Knit.GetService("AnimationService")
	RenderService = Knit.GetService("RenderService")
	WeaponService = Knit.GetService("WeaponService")
	StaminaService = Knit.GetService("StaminaService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	QuestService = Knit.GetService("QuestService")
	TalentService = Knit.GetService("TalentService")
	DashSlashService = Knit.GetService("DashSlashService")
	HitboxService = Knit.GetService("HitboxService")
	LayerService = Knit.GetService("LayerService")
end

function PostureService.KnitStart()
	PostureService.Client.BlockRequest:Connect(function(Player: Player, Character: Model, State: boolean, Sequence: number)
		PostureService:RequestBlock(Player, Character, State, Sequence)
	end)
end

return PostureService
