local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local AnimalConfig = require(ReplicatedStorage.Shared.AnimalConfig)
local BowConfig = require(ReplicatedStorage.Shared.BowConfig)
local RangedWeaponConfig = require(ReplicatedStorage.Shared.RangedWeaponConfig)
local BowRaycast = require(ReplicatedStorage.Shared.Utils.BowRaycast)
local MountedAim = require(ReplicatedStorage.Shared.Utils.MountedAim)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)
local Validate = require(ReplicatedStorage.Shared.Validate)
local FastCast = require(ReplicatedStorage.Assets.Libraries.FastCast)

local BowService = Knit.CreateService({
	Name = "BowService",
	Client = {
		Request = Knit.CreateSignal(),
		Feedback = Knit.CreateSignal(),
		Projectile = Knit.CreateSignal(),
	},
})

type BowState = {
	Character: Model,
	Started: number?,
	Seed: number,
	Aim: Vector3?,
	LastShot: number,
	LastAim: number,
	LastToggle: number,
	LastBegin: number,
	Grip: Motor6D?,
	EquipVersion: number,
	SwitchingToRanged: boolean,
}

local DataService
local InventoryService
local ItemService
local WeaponService
local WeaponVisualService
local HitService
local AlertService
local ExecutionService
local AnimalService
local RenderService
local LayerService
local HitboxService
local NpcShotService
local AimEvent: UnreliableRemoteEvent
local Caster = FastCast.new()
local States: { [Player]: BowState } = {}
local PlayerConnections: { [Player]: RBXScriptConnection } = {}
local ShotId = 0
local RandomGenerator = Random.new()
local PROJECTILE_RADIUS = 200

type Recipients = { [Player]: boolean }
type BodyImpact = { Frame: CFrame, IsAnimal: boolean }

local function IncludeObservers(Recipients: Recipients, Additional: Recipients)
	for Player in Additional do
		Recipients[Player] = true
	end
end

local function GetFlightObservers(
	Origin: Vector3,
	Velocity: Vector3,
	Acceleration: Vector3,
	MaxTime: number,
	MaxDistance: number,
	Character: Model,
	Layer: number?
): Recipients
	local Duration = math.min(MaxTime, MaxDistance / math.max(Velocity.Magnitude, 1))
	local Travel = (Velocity.Magnitude + Acceleration.Magnitude * Duration) * Duration
	local Segments = math.clamp(math.ceil(Travel / PROJECTILE_RADIUS), 1, 32)
	local Positions = { Origin }
	for Index = 1, Segments do
		local Time = Duration * Index / Segments
		Positions[Index + 1] = Origin + Velocity * Time + Acceleration * (0.5 * Time * Time)
	end

	return RenderService:GetNearbyPlayers(Positions, PROJECTILE_RADIUS, { Character }, Layer)
end

-- Layer is the one the projectile was launched from. Recipients are collected along the flight, so
-- anyone who left that Layer in the meantime is dropped here.
local function SendProjectile(Recipients: Recipients, Layer: number?, Action: string, Id: number, ...: any)
	for Player in Recipients do
		if Player.Parent == Players and LayerService:CanPlayerSee(Player, Layer) then
			BowService.Client.Projectile:Fire(Player, Action, Id, ...)
		end
	end
end

local function SendImpact(Data: any, Position: Vector3, Velocity: Vector3, Part: BasePart, Kind: string, Impact: BodyImpact?)
	local Recipients = Data.Recipients :: Recipients
	local Target = BowRaycast.GetCharacter(Part)
	IncludeObservers(
		Recipients,
		RenderService:GetNearbyPlayers({ Position }, PROJECTILE_RADIUS, if Target then { Target } else nil, Data.Layer)
	)
	SendProjectile(Recipients, Data.Layer, "Hit", Data.Id, Position, Velocity, Part, Kind, Impact, Data.Config.WeaponName)
end

local function GetState(Player: Player): BowState?
	local State = States[Player]
	return if State and State.Character == Player.Character and State.Character.Parent then State else nil
end

local function HasAmmo(Player: Player, Config: any): boolean
	for ItemName, Amount in Config.Ammunition do
		local Item = InventoryService:GetPlayerItemByName(Player, ItemName)
		if not Item or (Item.Stack or 0) < Amount then
			return false
		end
	end

	return true
end

local function CanUse(Player: Player, State: BowState): boolean
	return BowConfig.CanUse(State.Character)
		and not Player:GetAttribute("CantAttack")
		and State.Character:GetAttribute("Loaded") == true
end

local function SetAim(State: BowState, Aim: any)
	if not BowConfig.IsValidAim(Aim) then
		return
	end

	local Root = State.Character.PrimaryPart
	local Config = RangedWeaponConfig.GetForCharacter(State.Character)
	if Root and (Aim - Root.Position).Magnitude <= Config.MaxDistance + 100 then
		State.Aim = MountedAim.ClampTarget(State.Character, Root.Position, Aim)
	end
end

function BowService:CancelDraw(Player: Player)
	local State = GetState(Player)
	if not State or not State.Started then
		return
	end

	State.Started = nil
	State.Character:SetAttribute("BowDrawing", false)
	State.Character:SetAttribute("BowDrawStarted", nil)
	self.Client.Feedback:Fire(Player, "Cancel")
end

local function GetMountPart(Character: Model, PartName: string): BasePart?
	local Part = if PartName == "PrimaryPart" then Character.PrimaryPart else Character:FindFirstChild(PartName)
	return if Part and Part:IsA("BasePart") then Part else nil
end

function BowService:GetBackMount(Character: Model, Config: any?): (BasePart?, CFrame)
	local Ranged = Config or RangedWeaponConfig.GetForCharacter(Character)
	return GetMountPart(Character, Ranged.BackPart), Ranged.GetBackOffset()
end

function BowService:SetInHand(Player: Player, InHand: boolean)
	if InHand and Player:GetAttribute("InIntroCutscene") then
		return
	end

	local State = GetState(Player)
	if not State then
		return
	end

	local Character = State.Character
	if InHand and Character:FindFirstChild("ShapeshiftAppearance") then
		Knit.GetService("ShapeshiftService"):Clear(Character)
		return
	end
	if not State.Grip then
		return
	end

	if InHand and State.SwitchingToRanged then
		return
	end

	State.EquipVersion += 1
	local EquipVersion = State.EquipVersion
	local Grip = State.Grip
	if InHand and Character:GetAttribute("WeaponEquipped") then
		if not CanUse(Player, State) or not Validate:CanEquipWeapon(Character) then
			return
		end

		State.SwitchingToRanged = true
		WeaponService:Equip(Character, false)
		State.SwitchingToRanged = false

		if GetState(Player) ~= State or State.EquipVersion ~= EquipVersion or State.Grip ~= Grip
			or Character:GetAttribute("WeaponEquipped") or not CanUse(Player, State)
			or Player:GetAttribute("InIntroCutscene") then
			return
		end
	end

	local Config = RangedWeaponConfig.GetForCharacter(Character)
	local BodyPart: BasePart?
	local Offset: CFrame
	if InHand then
		BodyPart = GetMountPart(Character, Config.HandPart)
		Offset = if Config.GetHandOffset then Config.GetHandOffset() else Config.HandOffset
	else
		BodyPart, Offset = self:GetBackMount(Character, Config)
	end
	if not BodyPart then
		return
	end

	self:CancelDraw(Player)
	State.Grip.Enabled = true
	State.Grip.Part0 = BodyPart
	State.Grip.C0 = Offset
	State.Grip.C1 = CFrame.identity
	State.Grip.Parent = BodyPart
	Character:SetAttribute("BowEquipped", InHand)
end

function BowService:Unload(Player: Player)
	local State = GetState(Player)
	if not State then
		return
	end

	self:CancelDraw(Player)
	State.Aim = nil
	State.Character:SetAttribute("BowEquipped", false)
	State.Character:SetAttribute("BowDrawing", false)
	State.Character:SetAttribute("BowDrawStarted", nil)
	if State.Grip then
		State.Grip:Destroy()
		State.Grip = nil
	end

	local Model = State.Character:FindFirstChild("BowModel")
	if Model then
		Model:Destroy()
	end
	State.Character:SetAttribute("Bow", nil)
end

function BowService:EquipSword(Player: Player)
	local State = GetState(Player)
	if
		not State
		or not State.Character:GetAttribute("BowEquipped")
		or not Validate:CanEquipWeapon(State.Character, true)
	then
		return
	end

	self:SetInHand(Player, false)
	if State.Character:GetAttribute("BowEquipped") then
		return
	end

	WeaponService:Equip(State.Character, true, 0)
end

function BowService:UnequipItem(Player: Player): (boolean, string?)
	local Data = DataService:GetData(Player)
	if Data.Equipped.Bow then
		local NextEquipped = InventoryService:GetInventoryLayout(Player).Equipped
		NextEquipped.Bow = nil
		local Success, Reason = InventoryService:CommitEquipment(Player, NextEquipped)
		if not Success then
			return false, Reason
		end
	end

	self:SetInHand(Player, false)
	self:Unload(Player)
	self.Client.Feedback:Fire(Player, "Unequipped")
	return true
end

function BowService:LoadBow(Player: Player)
	local State = GetState(Player)
	if not State then
		return
	end

	self:Unload(Player)
	local Data = DataService:GetData(Player)
	local ItemName = Data.Equipped.Bow
	local Item = ItemName and InventoryService:GetRawPlayerStack(Player, (Data.EquippedStackIds or {}).Bow or ItemName)
	local ItemData = ItemName and ItemService:GetItemData(ItemName)
	if not Item or Item.Stack <= 0 or not ItemData or ItemData.Type ~= "Bow" then
		Data.Equipped.Bow = nil
		return
	end

	local Config = RangedWeaponConfig.Get(ItemName)
	local Template = RangedWeaponConfig.GetModel(ItemName)
	if not Template then
		return
	end

	local Model = WeaponVisualService:CloneRig(Template)
	Model.Name = "BowModel"
	Model.PrimaryPart = Model.PrimaryPart or Model:FindFirstChild("RootPart") :: BasePart?
	for _, Script in Model:QueryDescendants("LuaSourceContainer") do
		Script:Destroy()
	end
	for _, Part: BasePart in Model:QueryDescendants("BasePart") do
		Part.Anchored = false
		Part.Massless = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
	end
	-- Keep the bow assembled while the character's body joints enter ragdoll.
	for _, Motor: Motor6D in Model:QueryDescendants("Motor6D") do
		Motor:SetAttribute("NotRagdoll", true)
		Motor.Enabled = true
	end
	for _, Emitter: ParticleEmitter in Model:QueryDescendants("ParticleEmitter") do
		Emitter.Enabled = false
	end
	for _, Light: PointLight in Model:QueryDescendants("PointLight") do
		Light.Enabled = false
	end

	local Root = Model.PrimaryPart
	local BackPart, BackOffset = self:GetBackMount(State.Character, Config)
	if not Root or not BackPart then
		Model:Destroy()
		return
	end

	local Grip = Model:FindFirstChild("Weld") :: Motor6D?
	if not Grip then
		Grip = Instance.new("Motor6D")
	end
	Grip.Name = "RootPart"
	Grip:SetAttribute("NotRagdoll", true)
	Grip.Part1 = Root
	State.Grip = Grip
	Model:PivotTo(BackPart.CFrame * BackOffset)
	Model.Parent = State.Character
	State.Character:SetAttribute("Bow", ItemName)
	self:SetInHand(Player, false)
end

function BowService:EquipItem(Player: Player, ItemName: string): (boolean, string?)
	local ItemData = ItemService:GetItemData(ItemName)
	if not ItemData or ItemData.Type ~= "Bow" then
		return false, "This item is not a ranged weapon."
	end

	return InventoryService:EquipUnequipItem(Player, ItemName)
end

function BowService:SetTanegashimaCooldown(Player: Player, Seconds: any): (boolean, string?)
	if typeof(Seconds) ~= "number" or Seconds < 0 or Seconds >= math.huge or Seconds ~= Seconds then
		return false, "Cooldown must be a finite number of seconds greater than or equal to zero."
	end
	if Player.Parent ~= Players then
		return false, "Player is not connected."
	end

	Player:SetAttribute("TanegashimaCooldown", Seconds)
	local State = GetState(Player)
	if State and State.LastShot > -math.huge then
		self.Client.Feedback:Fire(Player, "Cooldown", State.LastShot + Seconds, nil, "Tanegashima")
	end

	return true
end

function BowService:BeginDraw(Player: Player, Aim: any)
	local Character = Player.Character
	if Character and Validate:IsInDialog(Character) then
		self.Client.Feedback:Fire(Player, "Cancel")
		return
	end

	if Character and Character:FindFirstChild("ShapeshiftAppearance") then
		Knit.GetService("ShapeshiftService"):Clear(Character)
	end

	local State = GetState(Player)
	if not State or State.Started or not State.Character:GetAttribute("BowEquipped") then
		return
	end

	local Now = workspace:GetServerTimeNow()
	local Config = RangedWeaponConfig.GetForCharacter(State.Character)
	if Now - State.LastBegin < 0.15 then
		self.Client.Feedback:Fire(Player, "Cancel")
		return
	end
	State.LastBegin = Now
	if
		not CanUse(Player, State)
		or not BowConfig.CanAttack(State.Character)
		or (
			not Config.IsFirearm
			and (
				Now - State.LastShot < RangedWeaponConfig.GetShotCooldown(Config, Player) or not HasAmmo(Player, Config)
			)
		)
	then
		self.Client.Feedback:Fire(Player, "Cancel")
		if not HasAmmo(Player, Config) then
			AlertService:AlertPlayer(Player, Config.AmmoWarning, "Warn")
		end
		return
	end

	State.Aim = nil
	SetAim(State, Aim)
	if not State.Aim then
		self.Client.Feedback:Fire(Player, "Cancel")
		return
	end
	State.Started = Now
	State.Seed = RandomGenerator:NextInteger(1, 100000)
	State.Character:SetAttribute("Running", false)
	State.Character:SetAttribute("BowAimSeed", State.Seed)
	State.Character:SetAttribute("BowDrawStarted", Now)
	State.Character:SetAttribute("BowDrawing", true)
	self.Client.Feedback:Fire(Player, "Draw", Now, State.Seed)

	if not Config.IsFirearm then
		task.delay(Config.MaxHoldTime, function()
			if GetState(Player) == State and State.Started == Now then
				self:Release(Player)
			end
		end)
	end
end

function BowService:Release(Player: Player, Aim: any?, Focused: boolean?)
	local State = GetState(Player)
	if not State or not State.Started then
		return
	end

	local Config = RangedWeaponConfig.GetForCharacter(State.Character)
	if Config.IsFirearm and State.Character:GetAttribute("BowDrawing") ~= true then
		return
	end
	if not CanUse(Player, State) or not BowConfig.CanAttack(State.Character) or not State.Character:GetAttribute("BowEquipped") then
		self:CancelDraw(Player)
		return
	end

	local Now = workspace:GetServerTimeNow()
	local Cooldown = RangedWeaponConfig.GetShotCooldown(Config, Player)
	if Now - State.LastShot < Cooldown then
		return
	end
	if not HasAmmo(Player, Config) then
		if Config.IsFirearm then
			AlertService:AlertPlayer(Player, Config.AmmoWarning, "Warn")
		else
			self:CancelDraw(Player)
		end
		return
	end
	if Config.IsFirearm and not Config.IsValidAim(Aim) then
		return
	end
	SetAim(State, Aim)
	local Origin = Config.GetOrigin(State.Character)
	local Root = State.Character.PrimaryPart
	if not Origin or not Root or (Origin - Root.Position).Magnitude > 10 or not State.Aim then
		self:CancelDraw(Player)
		return
	end

	local Elapsed = if State.Started then math.max(0, Now - State.Started) else 0
	if not Config.IsFirearm then
		Elapsed = math.min(Elapsed, Config.MaxHoldTime)
	end
	if Elapsed < Config.MinDrawTime then
		self:CancelDraw(Player)
		return
	end

	-- Roll firearm spread only when the server accepts a shot.
	local ShotSeed = if Config.IsFirearm then RandomGenerator:NextInteger(1, 1000000000) else State.Seed
	local Focusing = Config.IsFirearm and Focused == true and RangedWeaponConfig.CanFocus(State.Character, true)
	local Velocity = Config.GetVelocity(Origin, State.Aim, Elapsed, ShotSeed, Focusing, State.Seed)
	-- Revalidate the current horse heading and include overdraw sway/firearm spread in the limit.
	if MountedAim.IsActive(State.Character) then
		Velocity = MountedAim.ClampDirection(Root.CFrame, Velocity)
	end
	local Charge = Config.GetCharge(Elapsed)
	State.LastShot = Now
	if not Config.IsFirearm then
		State.Started = nil
		State.Character:SetAttribute("BowDrawing", false)
		State.Character:SetAttribute("BowDrawStarted", nil)
	end
	for ItemName, Amount in Config.Ammunition do
		InventoryService:RemoveItemFromPlayer(Player, ItemName, Amount, false)
	end
	if Config.IsFirearm then
		AnimalService:ReportFirearmNoise(Origin)
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = BowRaycast.GetExclusions(State.Character)
	local Behavior = FastCast.newBehavior()
	Behavior.RaycastParams = Params
	Behavior.CanPierceFunction = BowRaycast.CanPierce
	-- Launch toward the cursor, then let gravity bend the trajectory downward.
	Behavior.Acceleration = Vector3.new(0, -workspace.Gravity, 0)
	Behavior.MaxDistance = Config.MaxDistance
	-- The projectile belongs to the Layer it was shot from until it lands, deflections included.
	local Layer = LayerService:GetLayer(State.Character)
	local Recipients = GetFlightObservers(
		Origin, Velocity, Behavior.Acceleration, Config.MaxFlightTime, Config.MaxDistance, State.Character, Layer
	)
	if Config.IsFirearm then
		IncludeObservers(Recipients, RenderService:GetNearbyPlayers({ Origin }, Config.ShotSoundMaxDistance, nil, Layer))
	end
	ShotId += 1
	local Cast = Caster:Fire(Origin, Velocity.Unit, Velocity, Behavior)
	Cast.UserData = {
		Id = ShotId,
		Character = State.Character,
		Origin = Origin,
		Charge = Charge,
		Config = Config,
		Shooter = Player,
		Recipients = Recipients,
		ExpiresAt = Now + Config.MaxFlightTime,
		Layer = Layer,
		CanHit = Layer and HitboxService:GetLayerFilter(Layer),
	}
	task.delay(Config.MaxFlightTime, function()
		if Cast.StateInfo and Cast.StateInfo.UpdateConnection then
			Cast:Terminate()
		end
	end)
	self.Client.Feedback:Fire(Player, "Shot", Charge, nil, Config.WeaponName, Now + Cooldown)
	SendProjectile(
		Recipients,
		Layer,
		"Launch",
		ShotId,
		Player,
		Origin,
		Velocity,
		Behavior.Acceleration,
		Now,
		Config.WeaponName
	)
end

function BowService:ResolveProjectileHit(Target: Model, Attacker: Model, Damage: number, HitData: { [string]: any }): string?
	local WasDowned = Target:GetAttribute("Downed") == true
	local Result = HitService:NormalHit(Target, Attacker, Damage, HitData)
	if WasDowned and Result == "Hit" then
		ExecutionService:Execute(Attacker, Target, true)
	end

	return Result
end

function BowService:DeflectProjectile(Cast: any, Result: RaycastResult, Velocity: Vector3, Target: Model, Outcome: string?): boolean
	local Data = Cast.UserData
	if Data.Harmless or Data.Config.IsFirearm or (Outcome ~= "Deflect" and Outcome ~= "Block") then
		return false
	end
	local Now = workspace:GetServerTimeNow()
	local Remaining = (Data.ExpiresAt or Now + Data.Config.MaxFlightTime) - Now
	local Distance = (Data.Distance or 0) + (Result.Position - Data.Origin).Magnitude
	local RemainingDistance = Data.Config.MaxDistance - Distance
	if Remaining <= 0 or RemainingDistance <= 0 or Velocity.Magnitude < 0.001 then
		return false
	end

	local Harmless = Outcome == "Block"
	local Direction = -Vector3.yAxis
	if not Harmless then
		local Y = RandomGenerator:NextNumber(-1, 1)
		local Yaw = RandomGenerator:NextNumber(0, math.pi * 2)
		local Radius = math.sqrt(1 - Y * Y)
		Direction = Vector3.new(math.cos(Yaw) * Radius, Y, math.sin(Yaw) * Radius)
		if Direction:Dot(Result.Normal) < 0 then
			Direction = -Direction
		end
	end
	local ProtectedCharacters = table.clone(Data.ProtectedCharacters or {})
	if not table.find(ProtectedCharacters, Target) then
		table.insert(ProtectedCharacters, Target)
	end
	local ProtectedPlayers = table.clone(Data.ProtectedPlayers or {})
	local Shooter = Players:GetPlayerFromCharacter(Target)
	if Shooter and not table.find(ProtectedPlayers, Shooter) then
		table.insert(ProtectedPlayers, Shooter)
	end
	local Origin = Result.Position + Direction * 0.05
	local DeflectedVelocity = Direction * Velocity.Magnitude
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	local Excluded = BowRaycast.GetExclusions(Target)
	for _, Character in ProtectedCharacters do
		table.insert(Excluded, Character)
	end
	Params.FilterDescendantsInstances = Excluded
	local Behavior = FastCast.newBehavior()
	Behavior.RaycastParams = Params
	Behavior.CanPierceFunction = BowRaycast.CanPierce
	Behavior.Acceleration = Vector3.new(0, -workspace.Gravity, 0)
	Behavior.MaxDistance = RemainingDistance
	local Recipients = GetFlightObservers(
		Origin, DeflectedVelocity, Behavior.Acceleration, Remaining, RemainingDistance, Target, Data.Layer
	)
	IncludeObservers(Recipients, Data.Recipients)
	ShotId += 1
	local NewCast = Caster:Fire(Origin, Direction, DeflectedVelocity, Behavior)
	NewCast.UserData = {
		Id = ShotId, Character = Target, Shooter = Shooter, Origin = Origin, Distance = Distance,
		Charge = Data.Charge, Config = Data.Config, ExpiresAt = Now + Remaining, Recipients = Recipients,
		ProtectedCharacters = ProtectedCharacters, ProtectedPlayers = ProtectedPlayers, Harmless = Harmless,
		Layer = Data.Layer, CanHit = Data.CanHit,
	}
	task.delay(Remaining, function()
		if NewCast.StateInfo and NewCast.StateInfo.UpdateConnection then
			NewCast:Terminate()
		end
	end)
	SendProjectile(Recipients, Data.Layer, "Deflect", Data.Id, ShotId, Shooter, Origin, DeflectedVelocity,
		Behavior.Acceleration, Now, Data.Config.WeaponName, {
			Character = Target, ProtectedCharacters = ProtectedCharacters, ProtectedPlayers = ProtectedPlayers,
			Harmless = Harmless, MaxDistance = RemainingDistance, MaxFlightTime = Remaining,
			ImpactPosition = Result.Position, IncomingVelocity = Velocity,
		})

	return true
end

function BowService:HandleProjectileHit(Cast: any, Result: RaycastResult, Velocity: Vector3)
	local Data = Cast.UserData
	if not Data then
		return
	end
	local HitPart = Result.Instance
	if not Data.Config.IsFirearm then
		AnimalService:ReportArrowImpact(Result.Position, HitPart)
	end

	local IsAnimal = HitPart:HasTag(AnimalConfig.RootTag)
	local Target = if IsAnimal then nil else BowRaycast.GetCharacter(HitPart)
	local BodyImpact: BodyImpact?
	if not Data.Config.IsFirearm and (IsAnimal or Target) then
		-- Resolve the contact before damage can move the limb or remove the target.
		local Direction = if Velocity.Magnitude > 0.001 then Velocity else -Result.Normal
		BodyImpact = {
			Frame = HitPart.CFrame:ToObjectSpace(BowConfig.GetArrowCFrame(Result.Position, Direction, 0)),
			IsAnimal = IsAnimal,
		}
	end

	if IsAnimal then
		if not Data.Harmless and Data.Character.Parent and HitboxService:CanHit(Data.Character, HitPart, Data.Layer) then
			local Distance = (Data.Distance or 0) + (Result.Position - Data.Origin).Magnitude
			AnimalService:ApplyDamage(HitPart, Data.Config.GetDamage(Data.Charge, Distance), Data.Character, Result.Position)
		end
		SendImpact(Data, Result.Position, Velocity, HitPart, "Player", BodyImpact)
		return
	end

	if Target and not Data.Harmless and typeof(Target:GetAttribute("Health")) == "number"
		and Target ~= Data.Character and Data.Character.Parent and not Target:GetAttribute("Died")
		and not (Data.ProtectedCharacters and table.find(Data.ProtectedCharacters, Target))
		and HitboxService:CanHit(Data.Character, Target, Data.Layer) then
		local Player = Players:GetPlayerFromCharacter(Target)
		if not (Player and Data.ProtectedPlayers and table.find(Data.ProtectedPlayers, Player)) then
			local Distance = (Data.Distance or 0) + (Result.Position - Data.Origin).Magnitude
			local IsFirearm = Data.Config.IsFirearm == true
			-- A village NPC reacts to being shot, but it has no one to fight if nobody saw the shooter.
			local Shot = NpcShotService:Begin(Target, Data.Character, Data.Origin, IsFirearm)
			local Outcome = self:ResolveProjectileHit(Target, Data.Character, Data.Config.GetDamage(Data.Charge, Distance), {
				By = Data.Config.WeaponName, Ranged = true, NoStun = true,
				IsFirearm = IsFirearm,
				NoCombat = Shot ~= nil and #Shot.Witnesses == 0,
				RayCFrame = CFrame.lookAt(Result.Position, Result.Position + Velocity),
			})
			if Shot and Outcome then
				NpcShotService:Land(Shot, Outcome)
			end
			if self:DeflectProjectile(Cast, Result, Velocity, Target, Outcome) then
				return
			end
		end
	end
	if not Target and not Data.Harmless and Data.Character.Parent then
		NpcShotService:Miss(Data.Character, Data.Origin, Result.Position, Data.Config.IsFirearm == true)
	end
	local ImpactType = BowConfig.GetImpactSoundType(HitPart, Result.Material)
	SendImpact(Data, Result.Position, Velocity, HitPart, ImpactType, BodyImpact)
end

local function BindCharacter(Player: Player, Character: Model)
	States[Player] = {
		Character = Character,
		Seed = 0,
		LastShot = -math.huge,
		LastAim = 0,
		LastToggle = 0,
		LastBegin = 0,
		EquipVersion = 0,
		SwitchingToRanged = false,
	}
	Character:SetAttribute("BowEquipped", false)
	Character:SetAttribute("BowDrawing", false)
	Character:GetAttributeChangedSignal("BowDrawing"):Connect(function()
		if Character:GetAttribute("BowDrawing") then
			Character:SetAttribute("Running", false)
		end

		CharacterShared:UpdateBoth(Character)
	end)

	for _, Attribute in BowConfig.CancelAttributes do
		Character:GetAttributeChangedSignal(Attribute):Connect(function()
			if not Character:GetAttribute(Attribute) or GetState(Player) == nil then
				return
			end

			BowService:CancelDraw(Player)
			if
				Attribute == "Died"
				or Attribute == "Downed"
				or Attribute == "Ragdoll"
				or Attribute == "CameraCutscene"
				or Attribute == "RealmTeleporting"
			then
				BowService:SetInHand(Player, false)
			end
		end)
	end
	Character.ChildAdded:Connect(function(Child: Instance)
		if Child:IsA("Tool") then
			BowService:SetInHand(Player, false)
		end
	end)

	local function LoadWhenReady()
		if Character:GetAttribute("Loaded") and Player.Character == Character then
			BowService:LoadBow(Player)
		end
	end
	Character:GetAttributeChangedSignal("Loaded"):Connect(LoadWhenReady)
	LoadWhenReady()
end

function BowService.KnitInit()
	RenderService = Knit.GetService("RenderService")
	WeaponVisualService = Knit.GetService("WeaponVisualService")
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	WeaponService = Knit.GetService("WeaponService")
	HitService = Knit.GetService("HitService")
	AlertService = Knit.GetService("AlertService")
	ExecutionService = Knit.GetService("ExecutionService")
	AnimalService = Knit.GetService("AnimalService")
	LayerService = Knit.GetService("LayerService")
	HitboxService = Knit.GetService("HitboxService")
	NpcShotService = Knit.GetService("NpcShotService")

	local Events = ReplicatedStorage.Assets:FindFirstChild("Events")
	if not Events then
		Events = Instance.new("Folder")
		Events.Name = "Events"
		Events.Parent = ReplicatedStorage.Assets
	end
	AimEvent = Events:FindFirstChild("BowAim") :: UnreliableRemoteEvent
	if not AimEvent then
		AimEvent = Instance.new("UnreliableRemoteEvent")
		AimEvent.Name = "BowAim"
		AimEvent.Parent = Events
	end
end

function BowService.KnitStart()
	BowService.Client.Request:Connect(function(Player: Player, Action: string, Aim: any, Focused: any)
		local State = GetState(Player)
		if not State then
			return
		end

		if Action == "Toggle" then
			local Now = workspace:GetServerTimeNow()
			if Now - State.LastToggle < 0.25 then
				return
			end
			State.LastToggle = Now
			if State.Character:GetAttribute("BowEquipped") then
				BowService:SetInHand(Player, false)
			elseif CanUse(Player, State) then
				BowService:SetInHand(Player, true)
			end
		elseif Action == "Begin" then
			BowService:BeginDraw(Player, Aim)
		elseif Action == "EquipSword" then
			BowService:EquipSword(Player)
		elseif
			Action == "Release" or (Action == "Shoot" and RangedWeaponConfig.GetForCharacter(State.Character).IsFirearm)
		then
			BowService:Release(Player, Aim, Focused == true)
		elseif Action == "Cancel" then
			BowService:CancelDraw(Player)
		end
	end)
	AimEvent.OnServerEvent:Connect(function(Player: Player, Aim: any)
		local State = GetState(Player)
		local Now = workspace:GetServerTimeNow()
		if State and State.Started and Now - State.LastAim >= BowConfig.AimUpdateInterval * 0.75 then
			State.LastAim = Now
			SetAim(State, Aim)
		end
	end)
	Caster.RayHit:Connect(function(Cast: any, Result: RaycastResult, Velocity: Vector3)
		BowService:HandleProjectileHit(Cast, Result, Velocity)
	end)

	HitService.HitResolved.Event:Connect(function(Target: Model, _Attacker: Model, Result: string)
		if Result == "Hit" then
			local Player = Players:GetPlayerFromCharacter(Target)
			if Player then
				BowService:CancelDraw(Player)
			end
		end
	end)

	local function BindPlayer(Player: Player)
		PlayerConnections[Player] = Player.CharacterAdded:Connect(function(Character: Model)
			BindCharacter(Player, Character)
		end)
		if Player.Character then
			BindCharacter(Player, Player.Character)
		end
	end
	Players.PlayerAdded:Connect(BindPlayer)
	Players.PlayerRemoving:Connect(function(Player: Player)
		States[Player] = nil
		local Connection = PlayerConnections[Player]
		if Connection then
			Connection:Disconnect()
			PlayerConnections[Player] = nil
		end
	end)
	for _, Player in Players:GetPlayers() do
		BindPlayer(Player)
	end
end

return BowService
