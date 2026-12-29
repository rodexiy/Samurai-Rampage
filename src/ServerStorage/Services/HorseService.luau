local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseGrounding = require(ReplicatedStorage.Shared.HorseGrounding)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local HorseService = Knit.CreateService({
	Name = "HorseService",
	Client = {
		Request = Knit.CreateSignal(),
		Whistle = Knit.CreateSignal(),
	},
})

local WATER_CHECK_INTERVAL = 0.15
local WATER_CONTACT_DEPTH = 0.25

type PartState = { CanCollide: boolean, Massless: boolean }
type DismountMode = "Knockback" | "Water"
-- Who sits on a horse: a player, or an NPC riding behind the horse's owner.
type RiderKey = Player | Model
type RiderState = {
	Key: RiderKey,
	Character: Model,
	Humanoid: Humanoid,
	AutoRotate: boolean,
	PlatformStand: boolean,
	Parts: { [BasePart]: PartState },
	Weld: Weld,
}
type HorseState = {
	Owner: Player,
	Model: Model,
	Root: BasePart,
	Prompt: ProximityPrompt,
	Velocity: LinearVelocity,
	Orientation: AlignOrientation,
	Tier: number,
	Rider: RiderState?,
	Passenger: RiderState?,
	LastPosition: Vector3,
	LastCheck: number,
	LastLook: number,
	Grounding: HorseGrounding.State,
	CoastingVelocity: Vector3?,
	LastJump: number?,
}

local Horses: { [Player]: HorseState } = {}
local HorsesByModel: { [Model]: HorseState } = {}
local MountedHorses: { [RiderKey]: HorseState } = {}
local LastSpawn: { [Player]: number } = {}
local HorseFolder: Folder
local LookEvent: UnreliableRemoteEvent
local DataService
local HorseCallService
local KnockbackService
local LayerService
local WeaponService
local CallSettings = HorseConfig.Call

-- Bodies of a Layer the character cannot perceive are not obstacles for it or for its horse.
local function GetObstacleFilter(Character: Model): { Instance }
	local Filter: { Instance } = { Character, HorseFolder }
	for _, Entity in workspace.Entity:GetChildren() do
		if not LayerService:CanSee(Character, Entity) then
			table.insert(Filter, Entity)
		end
	end

	return Filter
end

local function GetGroundParams(Character: Model): RaycastParams
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = GetObstacleFilter(Character)
	Params.RespectCanCollide = true

	return Params
end

local function GetWorldBounds(Model: Model): (CFrame, Vector3)
	local Bounds, Size = Model:GetBoundingBox()
	local Minimum = Vector3.new(math.huge, math.huge, math.huge)
	local Maximum = -Minimum

	-- Imported horse pivots are rotated 90 degrees; physics uses upright world axes.
	for X = -1, 1, 2 do
		for Y = -1, 1, 2 do
			for Z = -1, 1, 2 do
				local Corner = Bounds:PointToWorldSpace(Size * Vector3.new(X, Y, Z) * 0.5)
				Minimum = Minimum:Min(Corner)
				Maximum = Maximum:Max(Corner)
			end
		end
	end

	return CFrame.new((Minimum + Maximum) * 0.5), Maximum - Minimum
end

local function WeldParts(Root: BasePart, Part: BasePart)
	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Root
	Weld.Part1 = Part
	Weld.Parent = Root
end

-- Clients draw the meshes as a group of their own (HorseAnimationController).
local function GroupMeshes(Model: Model)
	local Meshes = Instance.new("Model")
	Meshes.Name = HorseConfig.MeshModelName
	for _, Mesh in Model:QueryDescendants("MeshPart") do
		Mesh.Parent = Meshes
	end
	Meshes.Parent = Model
end

local function CreatePhysics(Model: Model): (BasePart, LinearVelocity, AlignOrientation, Vector3)
	local Bounds, Size = GetWorldBounds(Model)
	local RigRoot = Model.PrimaryPart

	for _, Part in Model:QueryDescendants("BasePart") :: { BasePart } do
		Part.Anchored = false
		Part.CanCollide = false
		Part.CanTouch = false
		Part.Massless = true
	end

	local Root = Instance.new("Part")
	Root.Name = "MountRoot"
	Root.Size = Vector3.new(Size.X * 0.8, Size.Y * 0.55, Size.Z * 0.6)
	Root.CFrame = Bounds
	Root.Transparency = 1
	Root.RootPriority = 127
	Root.CanTouch = false
	Root.CollisionGroup = HorseConfig.Grounding.CollisionGroup
	Root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.2, 0, 1, 1)
	Root.Parent = Model

	-- Paths for a called horse start inside its own collider.
	local PathModifier = Instance.new("PathfindingModifier")
	PathModifier.PassThrough = true
	PathModifier.Parent = Root

	if RigRoot then
		WeldParts(Root, RigRoot)
	else
		for _, Part in Model:QueryDescendants("BasePart") :: { BasePart } do
			if Part ~= Root then
				WeldParts(Root, Part)
			end
		end
	end

	GroupMeshes(Model)
	Model.PrimaryPart = Root
	Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	Model:SetAttribute("GroundClearance", Size.Y * 0.5)
	Model:SetAttribute("GroundHalfWidth", Size.X * 0.3)
	Model:SetAttribute("GroundHalfLength", Size.Z * 0.26)

	local Attachment = Instance.new("Attachment")
	Attachment.Name = "MountAttachment"
	Attachment.Parent = Root

	local Velocity = Instance.new("LinearVelocity")
	Velocity.Name = "MountVelocity"
	Velocity.Attachment0 = Attachment
	Velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	Velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	Velocity.PrimaryTangentAxis = Vector3.xAxis
	Velocity.SecondaryTangentAxis = Vector3.zAxis
	Velocity.ForceLimitsEnabled = true
	Velocity.MaxForce = Root.AssemblyMass * HorseConfig.PhysicsAcceleration
	Velocity.Enabled = true
	Velocity.Parent = Root

	local GroundVelocity = Instance.new("LinearVelocity")
	GroundVelocity.Name = "MountGroundVelocity"
	GroundVelocity.Attachment0 = Attachment
	GroundVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	GroundVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	GroundVelocity.LineDirection = Vector3.yAxis
	GroundVelocity.ForceLimitsEnabled = true
	GroundVelocity.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	GroundVelocity.MaxForce = Root.AssemblyMass * (workspace.Gravity + HorseConfig.Grounding.SupportAcceleration)
	GroundVelocity.Enabled = false
	GroundVelocity.Parent = Root

	local Orientation = Instance.new("AlignOrientation")
	Orientation.Name = "MountOrientation"
	Orientation.Attachment0 = Attachment
	Orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	Orientation.MaxTorque = math.huge
	Orientation.MaxAngularVelocity = 10
	Orientation.Responsiveness = 20
	Orientation.Parent = Root

	return Root, Velocity, Orientation, Size
end

-- Drops the horse onto dry, walkable ground at Position, facing Direction, if its box fits there.
local function TryPlace(Model: Model, Size: Vector3, Character: Model, Position: Vector3, Direction: Vector3,
	ProbeHeight: number, ProbeDepth: number): boolean
	local Params = GetGroundParams(Character)
	local Ground = workspace:Raycast(Position + Vector3.yAxis * ProbeHeight, -Vector3.yAxis * (ProbeHeight + ProbeDepth), Params)
	if not Ground or Ground.Material == Enum.Material.Water or not HorseGrounding.IsWalkable(Ground.Normal)
		or Water.GetWaveSurfaceY(Ground.Position, WATER_CONTACT_DEPTH, Ground) then
		return false
	end

	local Center = Ground.Position + Vector3.yAxis * (Size.Y * 0.5 + 0.25)
	Model:PivotTo(CFrame.lookAt(Center, Center + Direction))

	local Filter = Params.FilterDescendantsInstances
	table.insert(Filter, Model)

	local Overlap = OverlapParams.new()
	Overlap.FilterType = Enum.RaycastFilterType.Exclude
	Overlap.FilterDescendantsInstances = Filter
	Overlap.RespectCanCollide = true
	return #workspace:GetPartBoundsInBox((Model.PrimaryPart :: BasePart).CFrame, Size - Vector3.one * 0.2, Overlap) == 0
end

local function PlaceInFront(Model: Model, Size: Vector3, Character: Model): boolean
	local CharacterRoot = Character.PrimaryPart :: BasePart
	local Direction = CharacterRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
	Direction = if Direction.Magnitude > 0.01 then Direction.Unit else -Vector3.zAxis
	if workspace:Raycast(CharacterRoot.Position, Direction * HorseConfig.SpawnDistance, GetGroundParams(Character)) then
		return false
	end

	return TryPlace(Model, Size, Character, CharacterRoot.Position + Direction * HorseConfig.SpawnDistance, Direction,
		HorseConfig.GroundProbeHeight, HorseConfig.GroundProbeDepth)
end

-- Tries random spots around the player until one has a path back to them; returns that path.
local function PlaceDistant(Model: Model, Size: Vector3, Character: Model): { Vector3 }?
	local Root = Model.PrimaryPart :: BasePart
	for _ = 1, CallSettings.SpawnAttempts do
		local CharacterRoot = Character.PrimaryPart
		if not CharacterRoot or not Character.Parent then
			return nil
		end

		local Angle = math.random() * math.pi * 2
		local Distance = CallSettings.SpawnMinimumDistance
			+ math.random() * (CallSettings.SpawnMaximumDistance - CallSettings.SpawnMinimumDistance)
		local Position = CharacterRoot.Position + Vector3.new(math.cos(Angle), 0, math.sin(Angle)) * Distance
		local Direction = ((CharacterRoot.Position - Position) * Vector3.new(1, 0, 1)).Unit
		if TryPlace(Model, Size, Character, Position, Direction, CallSettings.SpawnProbeHeight, CallSettings.SpawnProbeDepth) then
			local Goal = HorseCallService:GetGoal(Root.Position, CharacterRoot.Position)
			local Waypoints = HorseCallService:ComputePath(Root.Size, Root.Position, Goal)
			if Waypoints then
				return Waypoints
			end
		end
	end

	return nil
end

-- Scripts can't change a SurfaceAppearance's maps at runtime, so the whole instance is replaced.
local function ApplyCoat(Model: Model, ModelName: string): boolean
	local Source = ReplicatedStorage.Assets.Models.Horses:FindFirstChild(ModelName)
	if not Source then
		return false
	end

	local Surfaces: { [Instance]: SurfaceAppearance } = {}
	for _, Name in HorseConfig.CoatParts do
		local Part = Model:FindFirstChild(Name, true)
		local SourcePart = Source:FindFirstChild(Name)
		local Surface = SourcePart and SourcePart:FindFirstChildWhichIsA("SurfaceAppearance")
		if not Part or not Surface then
			return false
		end
		Surfaces[Part] = Surface
	end

	for Part, Surface in Surfaces do
		local Current = Part:FindFirstChildWhichIsA("SurfaceAppearance")
		Surface:Clone().Parent = Part
		if Current then
			Current:Destroy()
		end
	end
	return true
end

local function UpdateMountPrompt(State: HorseState)
	State.Prompt.Enabled = not State.Rider or not State.Passenger
end

local function GetOccupant(State: HorseState, Key: RiderKey): RiderState?
	return if State.Owner == Key then State.Rider else State.Passenger
end

function HorseService:GetMountedHorse(Player: Player): Model?
	local State = MountedHorses[Player]
	local Rider = State and GetOccupant(State, Player)
	return if State and Rider and Rider.Character == Player.Character then State.Model else nil
end

local function PlaceDismountedRider(State: HorseState, Rider: RiderState, Root: BasePart, IsDriver: boolean)
	local Height = Rider.Humanoid.HipHeight + Root.Size.Y * 0.5 + 0.5
	local Params = GetGroundParams(Rider.Character)
	local Offset = State.Root.Size.X * 0.5 + 3
	local Origin = if IsDriver then State.Root.Position
		else State.Root.CFrame:PointToWorldSpace(Vector3.new(0, 0, HorseConfig.PassengerOffset.Z))
	local PreferredSide = if IsDriver then 1 else -1

	for _, Sign in { PreferredSide, -PreferredSide } do
		local Direction = State.Root.CFrame.RightVector * Offset * Sign
		if workspace:Raycast(Origin, Direction, Params) then
			continue
		end

		local Position = Origin + Direction
		local GroundDistance = State.Root.Size.Y + Rider.Humanoid.HipHeight + Root.Size.Y
		local Ground = workspace:Raycast(Position, -Vector3.yAxis * GroundDistance, Params)
		if Ground and Ground.Normal.Y >= HorseConfig.MinimumGroundNormal then
			Position = Ground.Position + Vector3.yAxis * Height
		end

		local Heading = HorseGrounding.HorizontalDirection(State.Root.CFrame.LookVector)
		Root.CFrame = CFrame.lookAt(Position, Position + Heading)
		break
	end
end

-- Gets a player or an NPC off its horse. An NPC only rides along with the owner, so it gets off with them.
function HorseService:Dismount(Key: RiderKey, Mode: DismountMode?)
	local State = MountedHorses[Key]
	local Rider = State and GetOccupant(State, Key)
	if not State or not Rider then
		return
	end

	local IsDriver = State.Owner == Key
	local Passenger = State.Passenger
	if IsDriver and Passenger and Passenger.Key:IsA("Model") then
		self:Dismount(Passenger.Key)
	end

	local PreserveMomentum = Mode == "Knockback"
	local MountVelocity = State.Root.AssemblyLinearVelocity
	MountedHorses[Key] = nil
	if IsDriver then
		State.Rider = nil
		State.Model:SetAttribute("RiderLookDirection", nil)
		State.Model:SetAttribute("RiderLookTime", nil)
	else
		State.Passenger = nil
	end

	Rider.Weld:Destroy()
	Rider.Character:SetAttribute("HorseMountSide", nil)
	Rider.Character:SetAttribute("HorseMountEntry", nil)
	Rider.Character:SetAttribute("HorseMountTime", nil)
	Rider.Character:SetAttribute("Mounted", nil)
	Rider.Character:SetAttribute("InHorse", false)
	State.Model:SetAttribute(if IsDriver then "RiderUserId" else "PassengerUserId", nil)
	if IsDriver then
		State.CoastingVelocity = if PreserveMomentum then MountVelocity * Vector3.new(1, 0, 1) else nil
		State.Velocity.Enabled = true
		State.Velocity.PlaneVelocity = if State.CoastingVelocity then Vector2.new(MountVelocity.X, MountVelocity.Z) else Vector2.zero
		State.Orientation.CFrame = State.Root.CFrame.Rotation
		State.Root.AssemblyLinearVelocity = if PreserveMomentum then MountVelocity else Vector3.new(0, MountVelocity.Y, 0)
		State.Root.AssemblyAngularVelocity = Vector3.zero
		HorseGrounding.Reset(State.Grounding)
		HorseGrounding.Update(State.Grounding, 0)
		if State.Root:IsDescendantOf(workspace) then
			State.Root:SetNetworkOwner(nil)
		end
	end
	UpdateMountPrompt(State)

	local CharacterRoot = Rider.Character.PrimaryPart
	if CharacterRoot and Rider.Character.Parent and not PreserveMomentum then
		if Mode ~= "Water" then
			PlaceDismountedRider(State, Rider, CharacterRoot, IsDriver)
		end
		CharacterRoot.AssemblyLinearVelocity = Vector3.zero
		CharacterRoot.AssemblyAngularVelocity = Vector3.zero
		if CharacterRoot:IsDescendantOf(workspace) then
			if Key:IsA("Player") then
				CharacterRoot:SetNetworkOwnershipAuto()
			else
				CharacterRoot:SetNetworkOwner(nil)
			end
		end
	end

	for Part, Original in Rider.Parts do
		if Part.Parent then
			Part.CanCollide = Original.CanCollide
			Part.Massless = Original.Massless
		end
	end

	Rider.Humanoid.AutoRotate = Rider.AutoRotate
	Rider.Humanoid.PlatformStand = Rider.PlatformStand

	if PreserveMomentum and CharacterRoot then
		CharacterRoot.AssemblyLinearVelocity = MountVelocity
	end
end

function HorseService:KnockOff(Character: Model, Attacker: Model, AttackDirection: Vector3?): boolean
	local Key: RiderKey = Players:GetPlayerFromCharacter(Character) or Character
	local State = MountedHorses[Key]
	local Rider = State and GetOccupant(State, Key)
	if not State or not Rider or Rider.Character ~= Character then
		return false
	end

	local Velocity = State.Root.AssemblyLinearVelocity
	local Direction = AttackDirection or (Character:GetPivot().Position - Attacker:GetPivot().Position)
	Direction = Direction * Vector3.new(1, 0, 1)
	if Direction.Magnitude <= 0.001 then
		Direction = HorseGrounding.HorizontalDirection(Attacker:GetPivot().LookVector)
	end

	self:Dismount(Key, "Knockback")
	KnockbackService:FlingWithVelocity(Character, Velocity
		+ Direction.Unit * HorseConfig.HitDismount.KnockbackSpeed
		+ Vector3.yAxis * HorseConfig.HitDismount.UpwardSpeed)

	return true
end

-- The owner is walking up to their horse: it stops coming over and waits for them.
function HorseService:Approach(Player: Player, Model: Model)
	local State = HorsesByModel[Model]
	if State and State.Owner == Player and not State.Rider then
		HorseCallService:Cancel(Model)
		State.CoastingVelocity = nil
	end
end

-- Where the player stood as they mounted. Their client knows it best, for the server sees them a moment
-- late; only the animation starts from it, and only when it is close to what the server sees.
local function GetEntryFrame(Root: BasePart, Claimed: any): CFrame
	if typeof(Claimed) ~= "CFrame" or not ((Claimed.Position - Root.Position).Magnitude <= HorseConfig.MountSettle.EntryTolerance) then
		return Root.CFrame
	end

	return CFrame.lookAt(Claimed.Position, Claimed.Position + HorseGrounding.HorizontalDirection(Claimed.LookVector))
end

-- Whether the character stands by the horse with nothing in between.
local function IsWithinReach(State: HorseState, Character: Model, Root: BasePart): boolean
	local Offset = State.Root.Position - Root.Position
	return Offset.Magnitude <= HorseConfig.MountDistance and workspace:Raycast(Root.Position, Offset, GetGroundParams(Character)) == nil
end

-- Welds the character onto the seat, the saddle for the horse's owner and behind it for anyone else.
-- Entry is where it stood, for the mounting animation.
local function TakeSeat(State: HorseState, Key: RiderKey, Character: Model, Humanoid: Humanoid, Root: BasePart, Entry: CFrame): RiderState
	local Parts: { [BasePart]: PartState } = {}
	for _, Part in Character:QueryDescendants("BasePart") :: { BasePart } do
		Parts[Part] = { CanCollide = Part.CanCollide, Massless = Part.Massless }
		Part.CanCollide = false
		Part.Massless = true
	end

	local AutoRotate = Humanoid.AutoRotate
	local PlatformStand = Humanoid.PlatformStand
	local IsDriver = State.Owner == Key
	local Seat = if IsDriver then HorseConfig.RiderOffset else HorseConfig.PassengerOffset
	local SeatFrame = State.Root.CFrame * Seat
	local Side = SeatFrame:PointToObjectSpace(Root.Position).X
	-- Where the player stood, from the seat: every client starts the mounting animation from there.
	Character:SetAttribute("HorseMountEntry", SeatFrame:ToObjectSpace(Entry))
	Character:SetAttribute("HorseMountTime", workspace:GetServerTimeNow())
	Character:SetAttribute("HorseMountSide", if Side < 0 then "Left" else "Right")
	Character:SetAttribute("InHorse", true)
	Humanoid.AutoRotate = false
	Humanoid.PlatformStand = true
	Humanoid.Jump = false
	Character:SetAttribute("Running", false)
	Root.CFrame = SeatFrame

	local Weld = Instance.new("Weld")
	Weld.Name = if IsDriver then "RiderWeld" else "PassengerWeld"
	Weld.Part0 = State.Root
	Weld.Part1 = Root
	Weld.C0 = Seat
	Weld.C1 = CFrame.identity
	Weld.Parent = State.Root
	MountedHorses[Key] = State

	return {
		Key = Key, Character = Character, Humanoid = Humanoid, AutoRotate = AutoRotate,
		PlatformStand = PlatformStand, Parts = Parts, Weld = Weld,
	}
end

function HorseService:Mount(Player: Player, Model: Model, Claimed: any)
	local State = HorsesByModel[Model]
	local Character = Player.Character
	if not State or not Character or MountedHorses[Player] or not State.Root:IsDescendantOf(workspace)
		or not LayerService:CanInteract(Player, Model) then
		return
	end

	local IsDriver = State.Owner == Player
	if GetOccupant(State, Player) or not State.Prompt.Enabled or not HorseConfig.CanMount(Character) then
		return
	end
	if IsDriver then
		HorseCallService:Cancel(Model)
	end

	local Root = Character.PrimaryPart
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Root or not Humanoid or not IsWithinReach(State, Character, Root) then
		return
	end

	if Character:GetAttribute("WeaponType") == "Katana" then
		WeaponService:SetEquippedState(Character, false)
	end

	local Occupant = TakeSeat(State, Player, Character, Humanoid, Root, GetEntryFrame(Root, Claimed))
	if IsDriver then
		State.Rider = Occupant
		State.LastLook = -math.huge
		State.CoastingVelocity = nil
		State.LastPosition = State.Root.Position
		State.LastCheck = os.clock()
		State.Velocity.MaxForce = State.Root.AssemblyMass * HorseConfig.PhysicsAcceleration
		HorseGrounding.Reset(State.Grounding)
		State.Root:SetNetworkOwner(Player)
	else
		State.Passenger = Occupant
		State.Root:SetNetworkOwner(if State.Rider then State.Owner else nil)
	end

	State.Model:SetAttribute(if IsDriver then "RiderUserId" else "PassengerUserId", Player.UserId)
	Character:SetAttribute("Mounted", true)
	UpdateMountPrompt(State)
end

-- Seats an NPC standing by the horse Driver is riding behind them. False while it can't get on.
function HorseService:MountNpc(Npc: Model, Driver: Player): boolean
	local State = Horses[Driver]
	local Root = Npc.PrimaryPart
	local Humanoid = Npc:FindFirstChildWhichIsA("Humanoid")
	if not State or not State.Rider or State.Passenger or MountedHorses[Npc] or not Root or not Humanoid
		or not HorseConfig.CanMount(Npc) or not IsWithinReach(State, Npc, Root) then
		return false
	end

	State.Passenger = TakeSeat(State, Npc, Npc, Humanoid, Root, Root.CFrame)
	State.Root:SetNetworkOwner(Driver)
	State.Model:SetAttribute("PassengerUserId", HorseConfig.NpcPassengerId)
	Npc:SetAttribute("Mounted", true)
	UpdateMountPrompt(State)

	return true
end

-- Whether someone already sits behind the owner of the horse Player is riding.
function HorseService:HasPassenger(Player: Player): boolean
	local State = Horses[Player]
	return State ~= nil and State.Passenger ~= nil
end

function HorseService:Despawn(Player: Player)
	local State = Horses[Player]
	if not State then
		return
	end

	if State.Passenger then
		self:Dismount(State.Passenger.Key)
	end
	if State.Rider then
		self:Dismount(State.Rider.Key)
	end
	Horses[Player] = nil
	HorsesByModel[State.Model] = nil
	HorseCallService:Cancel(State.Model)
	State.Model:Destroy()
	Player:SetAttribute("HorseSpawned", false)
end

function HorseService:GetTier(Player: Player): number
	local Data = DataService:GetData(Player)
	local Tier = Data and Data.HorseTier

	return if typeof(Tier) == "number" and HorseConfig.GetTier(Tier) then Tier else HorseConfig.DefaultTier
end

function HorseService:SetTier(Player: Player, Tier: any): (boolean, string?)
	if typeof(Tier) ~= "number" or Tier % 1 ~= 0 or not HorseConfig.GetTier(Tier) then
		return false, "Invalid horse level. Choose a level from 1 to " .. tostring(#HorseConfig.Tiers) .. "."
	end

	local Data = DataService:GetData(Player)
	if not Data then
		return false, "Player data is not ready."
	end

	if Data.HorseTier ~= Tier then
		Data.HorseTier = Tier
		self:Despawn(Player)
	end

	return true
end

function HorseService:GetCoat(Player: Player): string
	local Data = DataService:GetData(Player)
	local Coat = Data and Data.HorseCoat

	return if typeof(Coat) == "string" and HorseConfig.GetCoat(Coat) then Coat else HorseConfig.DefaultCoat
end

-- The model that lends its surfaces to the player's horse of the given tier.
local function GetCoatModelName(Player: Player, Stats: HorseConfig.HorseStats): string
	local Coat = HorseConfig.GetCoat(HorseService:GetCoat(Player))
	return if Coat then Coat.ModelName else Stats.ModelName
end

function HorseService:SetCoat(Player: Player, CoatName: any): (boolean, string?)
	if typeof(CoatName) ~= "string" or (CoatName ~= HorseConfig.DefaultCoat and not HorseConfig.GetCoat(CoatName)) then
		return false, "Invalid horse coat."
	end

	local Data = DataService:GetData(Player)
	if not Data then
		return false, "Player data is not ready."
	end
	Data.HorseCoat = CoatName

	-- A horse that is already out changes right away, even while someone rides it.
	local State = Horses[Player]
	local Stats = State and HorseConfig.GetTier(State.Tier)
	if State and Stats and not ApplyCoat(State.Model, GetCoatModelName(Player, Stats)) then
		return false, "The coat was saved, but its model is missing surfaces."
	end

	return true
end

-- The owner whistles for the horse; every client that can see the owner plays it from their character.
-- Each whistle picks a different variation from the last one.
local LastWhistles: { [Player]: number } = {}

local function Whistle(Player: Player)
	local Character = Player.Character
	local Count = #HorseConfig.Whistle.Sounds
	if not Character or Count == 0 then
		return
	end

	local Last = LastWhistles[Player]
	local Index = math.random(1, Count)
	if Count > 1 and Index == Last then
		Index = Index % Count + 1
	end

	LastWhistles[Player] = Index
	for _, Observer in LayerService:GetObservers(Character) do
		HorseService.Client.Whistle:Fire(Observer, Character, Index)
	end
end

-- Occupants that will not share the horse's Layer once Player has moved get off before the move:
-- Player itself when riding someone else's horse, or the passenger of the horse Player owns.
local function DismountBeforeLayerChange(Subject: Instance)
	if not Subject:IsA("Player") then
		return
	end

	local Mounted = MountedHorses[Subject]
	if Mounted and Mounted.Owner ~= Subject then
		HorseService:Dismount(Subject)
	end

	local Owned = Horses[Subject]
	if Owned and Owned.Passenger then
		HorseService:Dismount(Owned.Passenger.Key)
	end
end

-- A horse belongs to its owner, so it follows them into their new Layer whether ridden or idle.
local function MoveHorseWithOwner(Subject: Instance, _Old: number?, New: number?)
	local Owned = if Subject:IsA("Player") then Horses[Subject] else nil
	if Owned and New then
		LayerService:SetLayer(Owned.Model, New)
	end
end

-- Tier is chosen by server code only; requests from clients never accept a tier.
function HorseService:Spawn(Player: Player, Tier: number?)
	local Character = Player.Character
	if MountedHorses[Player] then
		self:Dismount(Player)
		return
	end

	if Player:GetAttribute("FirstMissionActive") or not Character or not HorseConfig.CanMount(Character)
		or Character:GetAttribute("Loaded") ~= true then
		return
	end

	local Now = os.clock()
	if Now - (LastSpawn[Player] or -math.huge) < HorseConfig.SpawnCooldown then
		return
	end
	LastSpawn[Player] = Now

	local HorseTier = Tier or self:GetTier(Player)
	local Stats = HorseConfig.GetTier(HorseTier)
	if not Stats then
		return
	end

	local Template = ReplicatedStorage.Assets.Models.Horses:FindFirstChild(Stats.ModelName) :: Model?
	if not Template or not Template:IsA("Model") or not Character.PrimaryPart then
		return
	end

	local Model = Template:Clone()
	local CoatModelName = GetCoatModelName(Player, Stats)
	if CoatModelName ~= Stats.ModelName then
		ApplyCoat(Model, CoatModelName)
	end

	local Root, Velocity, Orientation, Size = CreatePhysics(Model)
	local Waypoints = PlaceDistant(Model, Size, Character)
	if not Waypoints and not PlaceInFront(Model, Size, Character) then
		Model:Destroy()
		return
	end

	-- Finding a path yields; the player may have left, respawned or mounted in the meantime.
	if not Player.Parent or Player.Character ~= Character or MountedHorses[Player] then
		Model:Destroy()
		return
	end
	Orientation.CFrame = Root.CFrame.Rotation

	-- Applied before the horse enters the Workspace, with the Layer the owner is in after the yields above.
	if not LayerService:SetLayer(Model, LayerService:GetLayer(Player)) then
		Model:Destroy()
		return
	end

	self:Despawn(Player)
	Model.Name = "Horse_" .. Player.UserId
	Model:SetAttribute("OwnerUserId", Player.UserId)
	Model:SetAttribute("HorseTier", HorseTier)
	Model:SetAttribute("GaitEpoch", workspace:GetServerTimeNow())

	local Prompt = Instance.new("ProximityPrompt")
	Prompt.Name = "MountPrompt"
	Prompt.ActionText = "Mount"
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.MaxActivationDistance = HorseConfig.MountDistance
	Prompt.RequiresLineOfSight = false
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt:SetAttribute("HideObjectName", true)
	Prompt.Parent = Root

	Model.Parent = HorseFolder
	local Grounding = assert(HorseGrounding.Create(Model), "Horse grounding constraints are missing")
	local State: HorseState = {
		Owner = Player, Model = Model, Root = Root, Prompt = Prompt, Velocity = Velocity,
		Orientation = Orientation, Tier = HorseTier, LastPosition = Root.Position, LastCheck = Now, LastLook = -math.huge, Grounding = Grounding,
	}
	Horses[Player] = State
	HorsesByModel[Model] = State
	Root:SetNetworkOwner(nil)
	HorseGrounding.Update(Grounding, 0)
	CollectionService:AddTag(Model, HorseConfig.Tag)
	Player:SetAttribute("HorseSpawned", true)
	Whistle(Player)
	HorseCallService:Call(Player, Model, Waypoints)
end

-- Action wheel: bring the horse over, spawning a new one out of the way when there is none nearby.
function HorseService:Summon(Player: Player)
	local State = Horses[Player]
	local Character = Player.Character
	local CharacterRoot = Character and Character.PrimaryPart
	if not State or not CharacterRoot then
		self:Spawn(Player)
		return
	end

	if MountedHorses[Player] or State.Rider then
		self:Despawn(Player)
		return
	end

	local Distance = ((State.Root.Position - CharacterRoot.Position) * Vector3.new(1, 0, 1)).Magnitude
	if Distance <= CallSettings.DismissDistance then
		self:Despawn(Player)
	elseif Distance <= CallSettings.CallRange then
		State.CoastingVelocity = nil
		Whistle(Player)
		HorseCallService:Call(Player, State.Model)
	else
		self:Spawn(Player)
	end
end

local function IsInWater(State: HorseState): boolean
	local Frame = State.Root.CFrame
	local Feet = Frame:PointToWorldSpace(Vector3.new(0, -State.Grounding.Clearance, 0))
	local Params = State.Grounding.Params
	if Water.GetSurfaceY(Feet, Params, WATER_CONTACT_DEPTH) then
		return true
	end

	local Ground = workspace:Raycast(Feet + Vector3.yAxis, -Vector3.yAxis * 2.5, Params)
	return Water.GetWaveSurfaceY(Feet, WATER_CONTACT_DEPTH, Ground) ~= nil
end

local function IsOccupantPresent(Occupant: RiderState): boolean
	local Key = Occupant.Key
	return (Key:IsA("Model") or Key.Character == Occupant.Character) and Occupant.Character.Parent ~= nil and Occupant.Humanoid.Health > 0
end

local function IsOccupantBlocked(Occupant: RiderState): boolean
	for _, Attribute in HorseConfig.BlockedAttributes do
		if Occupant.Character:GetAttribute(Attribute) then
			return true
		end
	end
	return false
end

local function ValidateOccupants(Player: Player, State: HorseState, Now: number)
	local Passenger = State.Passenger
	if Passenger and (not IsOccupantPresent(Passenger) or IsOccupantBlocked(Passenger)) then
		HorseService:Dismount(Passenger.Key)
	end

	local Rider = State.Rider
	if not Rider then
		return
	end

	if not IsOccupantPresent(Rider) then
		HorseService:Despawn(Player)
		return
	end

	if IsOccupantBlocked(Rider) then
		HorseService:Dismount(Player)
		return
	end

	local Position = State.Root.Position
	local Distance = ((Position - State.LastPosition) * Vector3.new(1, 0, 1)).Magnitude
	local Stats = HorseConfig.GetTier(State.Tier)
	if not Stats then
		HorseService:Despawn(Player)
		return
	end

	local MaximumDistance = Stats.Speed * (Now - State.LastCheck) + HorseConfig.PositionTolerance
	if Position.X ~= Position.X or Position.Y ~= Position.Y or Position.Z ~= Position.Z
		or math.abs(Position.X) == math.huge or math.abs(Position.Y) == math.huge or math.abs(Position.Z) == math.huge
		or Distance > MaximumDistance
	then
		State.Model:PivotTo(CFrame.new(State.LastPosition) * State.Orientation.CFrame)
		HorseService:Dismount(Player)
		return
	end

	State.LastPosition = Position
	State.LastCheck = Now
end

-- The driver's client moves the horse; this only tells the other players to animate the jump.
function HorseService:Jump(Player: Player, Duration: any)
	local State = Horses[Player]
	if not State or not State.Rider or typeof(Duration) ~= "number" or not (Duration > 0 and Duration <= HorseConfig.Jump.MaximumDuration) then
		return
	end

	local Now = os.clock()
	if State.LastJump and Now - State.LastJump < HorseConfig.Jump.ReportInterval then
		return
	end
	State.LastJump = Now
	State.Model:SetAttribute("JumpDuration", Duration)
	State.Model:SetAttribute("JumpId", (State.Model:GetAttribute("JumpId") or 0) + 1)
end

function HorseService:UpdateRiderLook(Player: Player, Direction: any)
	local State = Horses[Player]
	if not State or not State.Rider or State.Rider.Character ~= Player.Character or typeof(Direction) ~= "Vector3" then
		return
	end
	local Magnitude = Direction.Magnitude
	if Magnitude ~= Magnitude or Magnitude < 0.5 or Magnitude > 2
		or (State.Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude > HorseConfig.Animation.RiderLook.MaximumSpeed then
		return
	end
	local Now = os.clock()
	if Now - State.LastLook < HorseConfig.Animation.RiderLook.Interval * 0.75 then
		return
	end
	State.LastLook = Now
	State.Model:SetAttribute("RiderLookDirection", Direction.Unit)
	State.Model:SetAttribute("RiderLookTime", workspace:GetServerTimeNow())
end

function HorseService.KnitInit()
	DataService = Knit.GetService("DataService")
	HorseCallService = Knit.GetService("HorseCallService")
	KnockbackService = Knit.GetService("KnockbackService")
	LayerService = Knit.GetService("LayerService")
	WeaponService = Knit.GetService("WeaponService")

	local Events = ReplicatedStorage.Assets:FindFirstChild("Events")
	if not Events then
		Events = Instance.new("Folder")
		Events.Name = "Events"
		Events.Parent = ReplicatedStorage.Assets
	end
	LookEvent = Events:FindFirstChild("HorseLook") :: UnreliableRemoteEvent?
	if not LookEvent then
		LookEvent = Instance.new("UnreliableRemoteEvent")
		LookEvent.Name = "HorseLook"
		LookEvent.Parent = Events
	end
end

function HorseService.KnitStart()
	LookEvent.OnServerEvent:Connect(function(Player: Player, Direction: any)
		HorseService:UpdateRiderLook(Player, Direction)
	end)
	local GroupName = HorseConfig.Grounding.CollisionGroup
	if not PhysicsService:IsCollisionGroupRegistered(GroupName) then
		PhysicsService:RegisterCollisionGroup(GroupName)
	end
	for _, Group in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(GroupName, Group.name, table.find(HorseConfig.Grounding.CharacterGroups, Group.name) ~= nil)
	end

	HorseFolder = Instance.new("Folder")
	HorseFolder.Name = "Horses"
	HorseFolder.Parent = workspace

	LayerService:OnLayerChanging(DismountBeforeLayerChange)
	LayerService:OnLayerChanged(MoveHorseWithOwner)

	HorseService.Client.Request:Connect(function(Player: Player, Action: string, Model: any, Frame: any)
		if Action == "Toggle" then
			HorseService:Summon(Player)
		elseif Action == "Spawn" then
			HorseService:Spawn(Player)
		elseif Action == "Dismount" then
			HorseService:Dismount(Player)
		elseif Action == "Jump" then
			HorseService:Jump(Player, Model)
		elseif typeof(Model) == "Instance" and Model:IsA("Model") then
			if Action == "Approach" then
				HorseService:Approach(Player, Model)
			elseif Action == "Mount" then
				HorseService:Mount(Player, Model, Frame)
			end
		end
	end)

	local function TrackPlayer(Player: Player)
		local function TrackCharacter(Character: Model)
			Character:SetAttribute("InHorse", false)
		end

		Player.CharacterAdded:Connect(TrackCharacter)
		if Player.Character then
			TrackCharacter(Player.Character)
		end

		Player.CharacterRemoving:Connect(function()
			HorseService:Dismount(Player)
			HorseService:Despawn(Player)
		end)
	end

	Players.PlayerAdded:Connect(TrackPlayer)
	for _, Player in Players:GetPlayers() do
		TrackPlayer(Player)
	end

	Players.PlayerRemoving:Connect(function(Player: Player)
		HorseService:Dismount(Player)
		HorseService:Despawn(Player)
		LastSpawn[Player] = nil
		LastWhistles[Player] = nil
	end)

	local Elapsed, WaterElapsed = 0, 0
	RunService.PreSimulation:Connect(function(DeltaTime: number)
		for _, State in Horses do
			if not State.Rider and State.Root:IsDescendantOf(workspace) then
				local Stats = HorseConfig.GetTier(State.Tier)
				local CallVelocity, CallDirection = HorseCallService:Step(State.Model, State.Grounding.Heading,
					if Stats then Stats.Speed else HorseConfig.Gaits.TrotSpeed)
				if CallVelocity then
					local Velocity = HorseGrounding.ConstrainMovement(State.Grounding, CallVelocity, DeltaTime)
					State.CoastingVelocity = nil
					State.Velocity.Enabled = true
					State.Velocity.PlaneVelocity = Vector2.new(Velocity.X, Velocity.Z)
					HorseGrounding.Update(State.Grounding, DeltaTime, CallDirection, if Stats then Stats.TurnSpeed else nil)
					continue
				end

				local Velocity = State.CoastingVelocity
				if Velocity then
					local Speed = math.max(0, Velocity.Magnitude - HorseConfig.HitDismount.CoastingDeceleration * DeltaTime)
					Velocity = if Speed > 0 then Velocity.Unit * Speed else Vector3.zero
					Velocity = HorseGrounding.ConstrainMovement(State.Grounding, Velocity, DeltaTime)
					if Velocity.Magnitude <= 0.01 then
						Velocity = Vector3.zero
					end

					State.CoastingVelocity = if Velocity.Magnitude > 0.01 then Velocity else nil
					State.Velocity.Enabled = true
					State.Velocity.PlaneVelocity = Vector2.new(Velocity.X, Velocity.Z)
				end

				HorseGrounding.Update(State.Grounding, DeltaTime)
			end
		end
	end)
	RunService.PostSimulation:Connect(function()
		for _, State in Horses do
			if not State.Rider and State.Root:IsDescendantOf(workspace) then
				HorseGrounding.Update(State.Grounding, 0)
			end
		end
	end)

	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		WaterElapsed += DeltaTime
		local ShouldValidate = Elapsed >= HorseConfig.ValidationInterval
		local ShouldCheckWater = WaterElapsed >= WATER_CHECK_INTERVAL
		if not ShouldValidate and not ShouldCheckWater then
			return
		end
		if ShouldValidate then
			Elapsed = 0
		end
		if ShouldCheckWater then
			WaterElapsed %= WATER_CHECK_INTERVAL
		end

		local Now = os.clock()
		for Player, State in Horses do
			if not State.Model.Parent or State.Root.Position.Y < workspace.FallenPartsDestroyHeight + 20 then
				HorseService:Despawn(Player)
				continue
			end
			if ShouldCheckWater and IsInWater(State) then
				HorseService:Despawn(Player)
				continue
			end
			if ShouldValidate then
				ValidateOccupants(Player, State, Now)
			end
		end
	end)
end

return HorseService
