local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.AnimalConfig)
local Navigation = require(ServerStorage.Services.Services.AnimalService.AnimalNavigation)
local Zones = require(ServerStorage.Services.Services.AnimalService.AnimalZones)

local AnimalService = Knit.CreateService({
	Name = "AnimalService",
	Client = { WildlifeNoise = Knit.CreateSignal() },
})

-- Hook for NpcFavorService: fired with (Species: string, Attacker: Model, Position: Vector3) when an
-- animal is killed.
local Killed = Instance.new("BindableEvent")
AnimalService.Killed = Killed.Event

type Animal = {
	Id: number,
	Root: BasePart,
	Zone: Zones.Zone,
	Species: Config.Species,
	Position: Vector3,
	Health: number,
	Stamina: number,
	Motion: string,
	MotionSpeed: number,
	Speed: number,
	Exhausted: boolean,
	Fleeing: boolean,
	Threat: Vector3?,
	ThreatUntil: number,
	NextSense: number,
	NextPath: number,
	Requested: boolean,
	Route: Navigation.Route?,
	Waypoint: number,
	BlockedWaypoint: number?,
	Replan: boolean,
}

type Observer = {
	Position: Vector3,
	Eye: Vector3,
	Noise: number,
}

type SightCandidate = {
	Observer: Observer,
	Distance: number,
}

type Corpse = {
	Root: BasePart,
	Expires: number,
}

local HarvestRewards = {
	Bunny = {
		DisplayName = "Rabbit",
		Items = { { Name = "Small Raw Meat", Min = 3, Max = 4 } },
	},
	Doe = {
		DisplayName = "Deer",
		Items = {
			{ Name = "Big Raw Meat", Min = 1, Max = 1 },
			{ Name = "Medium Raw Meat", Min = 3, Max = 5 },
			{ Name = "Leather", Min = 2, Max = 3 },
		},
	},
}

local Roots: Folder
local Templates: Folder
local RenderService
local FloorDropService
local Randomizer = Random.new()
local Population: { [BasePart]: Animal } = {}
local Corpses: { Corpse } = {}
local RegisteredZones: { [BasePart]: Zones.Zone } = {}
local ZoneCells: { [string]: { [Zones.Zone]: boolean } } = {}
local ActiveZones: { [Zones.Zone]: boolean } = {}
local ObserverCells: { [string]: { Observer } } = {}
local ZoneId = 0
local AnimalId = 0
local ActiveCount = 0
local SpawnCursor = 0
local EscapeAngles = { 0, math.rad(92), math.rad(-92) }

local function Horizontal(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function GetCellKey(Position: Vector3): string
	local X, Z = Zones.Cell(Position)
	return Zones.CellKey(X, Z)
end

local function GetObservers(Position: Vector3, Range: number): { Observer }
	local Extent = Vector3.new(Range, 0, Range)
	local MinX, MinZ = Zones.Cell(Position - Extent)
	local MaxX, MaxZ = Zones.Cell(Position + Extent)
	local Result = {}
	for X = MinX, MaxX do
		for Z = MinZ, MaxZ do
			local Bucket = ObserverCells[Zones.CellKey(X, Z)]
			if Bucket then
				for _, Observer in Bucket do
					table.insert(Result, Observer)
				end
			end
		end
	end

	return Result
end

local function ClearRoute(Animal: Animal)
	if Animal.Route then
		Animal.Route.Path:Destroy()
		Animal.Route = nil
	end

	Animal.BlockedWaypoint = nil
end

local function CancelRouteRequest(Animal: Animal)
	Navigation.Cancel(Animal.Root)
	Animal.Requested = false
end

local function RemoveFromPopulation(Animal: Animal)
	CancelRouteRequest(Animal)
	ClearRoute(Animal)
	Population[Animal.Root] = nil
	Animal.Zone.Alive[Animal.Root] = nil
	Animal.Zone.Count -= 1
	ActiveCount -= 1
end

local function DeactivateZone(Zone: Zones.Zone)
	for Root in Zone.Alive do
		RemoveFromPopulation(Population[Root])
		Root:Destroy()
	end

	Zone.PendingGroup = nil
	Zone.LastNear = nil
	ActiveZones[Zone] = nil
end

local function RegisterZone(Instance: Instance)
	if not Instance:IsA("BasePart") or RegisteredZones[Instance] then
		return
	end

	ZoneId += 1
	local Zone = Zones.Create(Instance, ZoneId)
	if not Zone then
		return
	end

	RegisteredZones[Instance] = Zone
	Zone.Cells = Zones.GetCoveredCells(Zone)
	for _, Key in Zone.Cells do
		local Bucket = ZoneCells[Key] or {}
		Bucket[Zone] = true
		ZoneCells[Key] = Bucket
	end
end

local function UnregisterZone(Instance: Instance)
	if not Instance:IsA("BasePart") then
		return
	end

	local Zone = RegisteredZones[Instance]
	if not Zone then
		return
	end

	DeactivateZone(Zone)
	RegisteredZones[Instance] = nil
	for _, Key in Zone.Cells do
		local Bucket = ZoneCells[Key]
		Bucket[Zone] = nil
		if next(Bucket) == nil then
			ZoneCells[Key] = nil
		end
	end
end

local function UpdateObservers(Now: number)
	local Excluded = {}
	table.clear(ObserverCells)
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		local Root = Character and Character.PrimaryPart
		local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
		if not Character or not Root or not Humanoid or Humanoid.Health <= 0 or Character:GetAttribute("Died") then
			continue
		end

		table.insert(Excluded, Character)
		local Position = Root.Position
		local Key = GetCellKey(Position)
		local Speed = Horizontal(Root.AssemblyLinearVelocity).Magnitude
		local Noise = if Humanoid.FloorMaterial ~= Enum.Material.Air and Speed >= 2
			then math.clamp(Speed / 20, 0.18, 1)
			else 0
		local Bucket = ObserverCells[Key] or {}
		ObserverCells[Key] = Bucket
		table.insert(Bucket, {
			Position = Position,
			Eye = Position + Vector3.yAxis * 1.4,
			Noise = Noise,
		})

		for Zone in ZoneCells[Key] or {} do
			local Radius = if Zone.LastNear then Config.DeactivationRadius else Config.ActivationRadius
			if Zones.ActivationDistance(Zone, Position) <= Radius then
				Zone.LastNear = Now
				ActiveZones[Zone] = true
			end
		end
	end

	Navigation.SetExcluded(Excluded)
end

local function FindSpawnGround(Zone: Zones.Zone, Group: Zones.Group, Species: Config.Species): Vector3?
	local Position = Zones.RandomPoint(Zone, Randomizer)
	if Group.Anchor then
		local Angle = Randomizer:NextNumber(0, math.pi * 2)
		local Offset = Vector3.new(math.cos(Angle), 0, math.sin(Angle)) * Randomizer:NextNumber(4, 15)
		local Nearby = Zones.NearestPoint(Zone, Group.Anchor + Offset)
		Position = Vector3.new(Nearby.X, Zone.Frame.Y, Nearby.Z)
	end

	local Ground = Navigation.Floor(Position, Zone.HalfSize.Y + 5, Zone.HalfSize.Y + 12)
	if not Ground or not Navigation.CanSpawn(Ground, Species) then
		return nil
	end

	for _, Observer in GetObservers(Ground, Config.MinSpawnDistance) do
		if (Observer.Position - Ground).Magnitude < Config.MinSpawnDistance then
			return nil
		end
	end

	for _, Animal in Population do
		local Space = Species.AgentRadius + Animal.Species.AgentRadius
		if (Animal.Position - Ground).Magnitude < Space then
			return nil
		end
	end

	return Ground
end

local function Spawn(Zone: Zones.Zone, Group: Zones.Group, Now: number): boolean
	local Species = Config.Species[Group.Species]
	if not Templates:FindFirstChild(Group.Species) then
		return false
	end

	local Ground = FindSpawnGround(Zone, Group, Species)
	if not Ground then
		return false
	end

	local Root = Instance.new("Part")
	Root.Name = Group.Species
	Root.Anchored = true
	Root.CanCollide = false
	Root.CanTouch = false
	Root.Transparency = 1
	Root.CastShadow = false
	Root.CanQuery = true
	Root.Size = Species.HitboxSize
	Root.CFrame = CFrame.new(Ground) * CFrame.Angles(0, Randomizer:NextNumber(0, math.pi * 2), 0)
		* CFrame.new(Species.HitboxOffset)
	Root:SetAttribute("AnimalSpecies", Group.Species)
	Root:SetAttribute("AnimalMotion", "Idle")
	Root:SetAttribute("AnimalSpeed", 0)
	Root:AddTag(Config.RootTag)

	AnimalId += 1
	local Animal: Animal = {
		Id = AnimalId,
		Root = Root,
		Zone = Zone,
		Species = Species,
		Position = Ground,
		Health = Species.MaxHealth,
		Stamina = Species.MaxStamina,
		Motion = "Idle",
		MotionSpeed = 0,
		Speed = 0,
		Exhausted = false,
		Fleeing = false,
		Threat = nil,
		ThreatUntil = 0,
		NextSense = Now + Randomizer:NextNumber(0, Config.PerceptionStep),
		NextPath = Now + Randomizer:NextNumber(0.8, 3),
		Requested = false,
		Route = nil,
		Waypoint = 1,
		BlockedWaypoint = nil,
		Replan = false,
	}

	Group.Anchor = Group.Anchor or Ground
	Zone.Alive[Root] = true
	Zone.Count += 1
	ActiveCount += 1
	Population[Root] = Animal
	Root.Parent = Roots
	return true
end

local function UpdatePopulation(Now: number)
	if next(RegisteredZones) ~= nil then
		UpdateObservers(Now)
	end
	while Corpses[1] and Corpses[1].Expires <= Now do
		table.remove(Corpses, 1).Root:Destroy()
	end

	local Near = {}
	for Zone in ActiveZones do
		local LastNear = Zone.LastNear
		if LastNear == Now then
			table.insert(Near, Zone)
		elseif LastNear and Now - LastNear >= Config.DeactivationDelay then
			DeactivateZone(Zone)
		end
	end

	table.sort(Near, function(A: Zones.Zone, B: Zones.Zone): boolean
		return A.Id < B.Id
	end)

	local Attempts = 0
	for _ = 1, #Near do
		if Attempts >= Config.MaxSpawnAttempts or ActiveCount >= Config.MaxActive then
			break
		end

		SpawnCursor = SpawnCursor % #Near + 1
		local Zone: Zones.Zone = Near[SpawnCursor]
		if Zone.Count >= Zone.MaxAlive or Now < Zone.NextSpawn then
			continue
		end

		local Group = Zone.PendingGroup or Zones.ChooseGroup(Zone, Randomizer)
		Zone.PendingGroup = Group
		Attempts += 1
		if Spawn(Zone, Group, Now) then
			Group.Remaining -= 1
			Group.Attempts = 0
			if Group.Remaining == 0 then
				Zone.PendingGroup = nil
				Zone.NextSpawn = Now + 3
			end
		else
			Group.Attempts += 1
			if Group.Attempts >= 6 then
				Zone.PendingGroup = nil
				Zone.NextSpawn = Now + 4
			end
		end
	end
end

local function ReactToThreat(Animal: Animal, Position: Vector3, Now: number, Urgent: boolean?)
	local PriorThreat = Animal.Threat
	Animal.Threat = Position
	Animal.ThreatUntil = Now + Config.ThreatMemory

	if not Animal.Fleeing then
		Animal.Fleeing = true
		Animal.Root:SetAttribute("AnimalScaredAt", Now)
		CancelRouteRequest(Animal)
		Animal.Replan = true
		Animal.NextPath = Now
	elseif not Urgent and (not PriorThreat or (PriorThreat - Position).Magnitude < 20) then
		return
	end

	local Route = Animal.Route
	if Route then
		local Endpoint = Route.Points[#Route.Points].Position
		local Distance = (Animal.Position - Position).Magnitude
		if (Endpoint - Position).Magnitude < Distance + 6 then
			Animal.Replan = true
			local Ahead = Route.Points[Animal.Waypoint]
			if Ahead and (Ahead.Position - Position).Magnitude < Distance - 2 then
				ClearRoute(Animal)
			end
		end
	end
end

local function Sense(Animal: Animal, Now: number)
	local Species = Animal.Species
	local Closest: Vector3? = nil
	local BestDistance = math.huge
	local Eye = Animal.Position + Vector3.yAxis * Species.EyeHeight
	local DirectionFacing = Animal.Root.CFrame.LookVector
	local Sight: { SightCandidate } = {}
	for _, Observer in GetObservers(Animal.Position, math.max(Species.SightRange, Species.HearingRange)) do
		local Delta = Observer.Position - Animal.Position
		local Distance = Delta.Magnitude
		if Distance >= BestDistance then
			continue
		end

		local Direction = Horizontal(Delta)
		if Distance < Species.HearingRange * Observer.Noise then
			Closest = Observer.Position
			BestDistance = Distance
		elseif Distance < Species.SightRange
			and (Direction.Magnitude < 1 or Direction.Unit:Dot(DirectionFacing) >= Config.SightConeDot)
		then
			table.insert(Sight, { Observer = Observer, Distance = Distance })
		end
	end

	if #Sight > 1 then
		table.sort(Sight, function(A: SightCandidate, B: SightCandidate): boolean
			return A.Distance < B.Distance
		end)
	end

	for Index = 1, math.min(#Sight, Config.MaxSightChecks) do
		local Candidate = Sight[Index]
		if Candidate.Distance >= BestDistance then
			break
		end
		if Navigation.LineClear(Eye, Candidate.Observer.Eye) then
			Closest = Candidate.Observer.Position
			break
		end
	end

	if Closest then
		ReactToThreat(Animal, Closest, Now)
	end
end

local function EscapeDirection(Animal: Animal, Position: Vector3, Facing: Vector3): Vector3
	local Threat = Animal.Threat
	local Away = if Threat then Horizontal(Position - Threat) else Vector3.zero
	if Away.Magnitude < 1 then
		return Facing
	end

	local Direction = Away.Unit
	return if Facing:Dot(Direction) >= 0.25 then (Facing + Direction * 0.6).Unit else Direction
end

local function ChooseDestination(Animal: Animal): Vector3?
	local Position = Animal.Position
	local Zone = Animal.Zone
	local Margin = if Animal.Fleeing then Config.FleeMargin - 10 else Config.WanderMargin - 6
	for _ = 1, 3 do
		local Candidate: Vector3
		if Animal.Fleeing then
			local Direction = EscapeDirection(Animal, Position, Animal.Root.CFrame.LookVector)
			local Turn = CFrame.Angles(0, Randomizer:NextNumber(-0.95, 0.95), 0)
			Candidate = Position + Turn:VectorToWorldSpace(Direction) * Randomizer:NextNumber(48, 82)
		elseif Zones.Distance(Zone, Position) >= Config.WanderMargin - 6 then
			local Point = Zones.RandomPoint(Zone, Randomizer)
			local Towards = Horizontal(Point - Position)
			Candidate = Position + Towards.Unit * math.min(Towards.Magnitude, 60)
		else
			local Angle = Randomizer:NextNumber(0, math.pi * 2)
			Candidate = Position + Vector3.new(math.cos(Angle), 0, math.sin(Angle)) * Randomizer:NextNumber(12, 34)
		end

		Candidate = Zones.Limit(Zone, Candidate, Margin)
		if (Candidate - Position).Magnitude >= 5 then
			local Ground = Navigation.Floor(Candidate, 16, 20)
			if Ground then
				return Ground
			end
		end
	end

	return nil
end

local function RequestRoute(Animal: Animal, Now: number)
	local Fleeing = Animal.Fleeing
	Animal.NextPath = Now + (if Fleeing then 0.65 else 2) + Randomizer:NextNumber(0, 0.35)
	Animal.Requested = true

	local ThreatAtPlan: Vector3?
	local function GetEndpoints(): (Vector3, Vector3?)
		ThreatAtPlan = Animal.Threat
		return Animal.Position, ChooseDestination(Animal)
	end

	Navigation.Request(Animal.Root, Animal.Species, GetEndpoints, Fleeing, Now, function(Route: Navigation.Route?)
		Animal.Requested = false
		if not Route then
			return
		end

		local Threat = Animal.Threat
		local End = Route.Points[#Route.Points].Position
		if Threat and ThreatAtPlan and (Threat - ThreatAtPlan).Magnitude >= 20
			and (End - Threat).Magnitude < (Animal.Position - Threat).Magnitude
		then
			Route.Path:Destroy()
			return
		end

		-- A return route may begin outside the walking margin after a chase.
		local Margin = if Fleeing then Config.FleeMargin
			else math.max(Config.WanderMargin, Zones.Distance(Animal.Zone, Animal.Position) + 2)
		for _, Point in Route.Points do
			if Zones.Distance(Animal.Zone, Point.Position) > Margin then
				Route.Path:Destroy()
				return
			end
		end

		ClearRoute(Animal)
		Animal.Route = Route
		Animal.Waypoint = Navigation.JoinWaypoint(Route, Animal.Position)
		Animal.Replan = false
		Route.Path.Blocked:Connect(function(Index: number)
			if Index >= Animal.Waypoint then
				Animal.BlockedWaypoint = math.min(Index, Animal.BlockedWaypoint or Index)
				Animal.Replan = true
			end
		end)
	end)
end

local function EscapeStep(Animal: Animal, Position: Vector3, Facing: Vector3, Distance: number): Vector3?
	local Direction = EscapeDirection(Animal, Position, Facing)
	for _, Angle in EscapeAngles do
		local Heading = CFrame.Angles(0, Angle, 0):VectorToWorldSpace(Direction)
		local Target = Zones.Limit(Animal.Zone, Position + Heading * Distance, Config.FleeMargin - 0.5)
		if Horizontal(Target - Position).Magnitude < Distance * 0.5 then
			continue
		end

		local Ground = Navigation.StepOnGround(Position, Target, Animal.Species)
		if Ground then
			return Ground
		end
	end

	return nil
end

local function Move(Animal: Animal, Budget: number, DeltaTime: number, Now: number, CoastToStop: boolean): (number, boolean)
	local Position = Animal.Position
	local OldFacing = Animal.Root.CFrame.LookVector
	local Facing = OldFacing
	local Moved = 0
	local Arrived = false
	local Route = Animal.Route
	while Route do
		local Target = Route.Points[Animal.Waypoint]
		if not Target then
			ClearRoute(Animal)
			Arrived = not Animal.Fleeing
			if not Animal.Fleeing and not Animal.Replan then
				Animal.NextPath = Now + Randomizer:NextNumber(1.5, 5)
			end
			break
		end

		local Delta = Horizontal(Target.Position - Position)
		local Remaining = Delta.Magnitude
		local ArrivalRadius = if Animal.Waypoint == #Route.Points then 0.05 else 0.45
		if Remaining < ArrivalRadius then
			Animal.Waypoint += 1
			continue
		end
		if Budget - Moved <= 0.01 then
			break
		end
		if Animal.BlockedWaypoint and Animal.Waypoint >= Animal.BlockedWaypoint then
			ClearRoute(Animal)
			break
		end

		local Distance = math.min(Remaining, Budget - Moved)
		local Ground = Navigation.StepOnGround(Position, Position + Delta / Remaining * Distance, Animal.Species)
		if not Ground then
			ClearRoute(Animal)
			Animal.Replan = true
			break
		end

		local Step = Horizontal(Ground - Position)
		Position = Ground
		Facing = Step.Unit
		Moved += Step.Magnitude
	end

	local Remaining = Budget - Moved
	if not Animal.Route and not Arrived and Remaining > 0.01 then
		local Ground
		if Animal.Fleeing then
			Ground = EscapeStep(Animal, Position, Facing, Remaining)
		elseif CoastToStop then
			local Margin = math.max(Config.WanderMargin, Zones.Distance(Animal.Zone, Position))
			local Target = Zones.Limit(Animal.Zone, Position + Facing * Remaining, Margin)
			Ground = Navigation.StepOnGround(Position, Target, Animal.Species)
		end

		if Ground then
			local Step = Horizontal(Ground - Position)
			Position = Ground
			Facing = Step.Unit
			Moved += Step.Magnitude
		end
	end

	if Moved > 0 then
		local Angle = math.atan2(OldFacing:Cross(Facing).Y, OldFacing:Dot(Facing))
		local Turn = math.clamp(Angle, -Config.TurnRate * DeltaTime, Config.TurnRate * DeltaTime)
		Animal.Position = Position
		Animal.Root.CFrame = CFrame.lookAlong(Position, CFrame.Angles(0, Turn, 0):VectorToWorldSpace(OldFacing))
			* CFrame.new(Animal.Species.HitboxOffset)
	end
	return Moved, Arrived
end

local function StepAnimal(Animal: Animal, Now: number, DeltaTime: number)
	if Now >= Animal.NextSense then
		Animal.NextSense = Now + Config.PerceptionStep
		Sense(Animal, Now)
	end

	if Animal.Fleeing and Now >= Animal.ThreatUntil then
		Animal.Fleeing = false
		Animal.Threat = nil
		CancelRouteRequest(Animal)
		Animal.Replan = Animal.Route ~= nil or Zones.Distance(Animal.Zone, Animal.Position) > Config.WanderMargin
		Animal.NextPath = Now + Randomizer:NextNumber(0.2, 0.6)
	end

	local Route = Animal.Route
	local DistanceLeft = if Route then Navigation.DistanceRemaining(Route, Animal.Waypoint, Animal.Position) else 0
	local PlanAhead = Animal.Fleeing and DistanceLeft < math.max(28, Animal.Speed * 1.1)
	if (not Route or Animal.Replan or PlanAhead) and not Animal.Requested and Now >= Animal.NextPath then
		RequestRoute(Animal, Now)
	end

	local Species = Animal.Species
	local Running = Animal.Fleeing and not Animal.Exhausted
	local Pace = math.clamp(Animal.Stamina / (Species.MaxStamina * 0.28), 0, 1)
	local DesiredSpeed = if Running then Species.RunSpeed * (0.65 + Pace * 0.35)
		else Species.WalkSpeed
	local Speed = Animal.Speed
	local BrakeRate = if Speed > Species.WalkSpeed then Config.Braking else Config.WalkBraking
	local Acceleration = if Running then Config.Acceleration else Config.WalkAcceleration
	if not Animal.Fleeing then
		-- Reserve room to brake after taking this frame's step.
		local HalfStep = BrakeRate * DeltaTime * 0.5
		local StopSpeed = math.sqrt(math.max(0, HalfStep ^ 2 + 2 * BrakeRate * DistanceLeft - 2 * HalfStep * Speed))
		DesiredSpeed = math.min(DesiredSpeed, math.max(0, StopSpeed - HalfStep))
	end

	local NextSpeed = Speed + math.clamp(DesiredSpeed - Speed, -BrakeRate * DeltaTime, Acceleration * DeltaTime)
	local Budget = (Speed + NextSpeed) * 0.5 * DeltaTime
	local CoastToStop = DesiredSpeed == 0 and (not Route or Speed > Species.WalkSpeed)
	local Moved, Arrived = Move(Animal, Budget, DeltaTime, Now, CoastToStop)
	Animal.Speed = if Moved > 0 and not Arrived then NextSpeed else 0
	if Running and Moved > 0 then
		Animal.Stamina = math.max(0, Animal.Stamina - Species.StaminaDrain * Moved / Species.RunSpeed)
		Animal.Exhausted = Animal.Stamina == 0
	elseif not Animal.Fleeing then
		Animal.Stamina = math.min(Species.MaxStamina, Animal.Stamina + Species.StaminaRecovery * DeltaTime)
		if Animal.Stamina >= Species.MaxStamina * 0.5 then
			Animal.Exhausted = false
		end
	end

	local MotionSpeed = math.round(Moved / DeltaTime)
	local RunThreshold = Species.WalkSpeed * (if Animal.Motion == "Run" then 1.2 else 1.45)
	local Motion = if MotionSpeed == 0 then "Idle" elseif MotionSpeed >= RunThreshold then "Run" else "Walk"
	if Animal.Motion ~= Motion then
		Animal.Motion = Motion
		Animal.Root:SetAttribute("AnimalMotion", Motion)
	end
	if Animal.MotionSpeed ~= MotionSpeed then
		Animal.MotionSpeed = MotionSpeed
		Animal.Root:SetAttribute("AnimalSpeed", MotionSpeed)
	end
end

local function ReportNoise(Position: Vector3, Range: number, IgnoreRoot: BasePart?)
	local Now = workspace:GetServerTimeNow()
	for Root, Animal in Population do
		if Root ~= IgnoreRoot and (Animal.Position - Position).Magnitude <= Range then
			ReactToThreat(Animal, Position, Now, true)
		end
	end

	AnimalService.Client.WildlifeNoise:FireAll(Position, Range)
end

function AnimalService:ReportArrowImpact(Position: Vector3, HitRoot: BasePart)
	ReportNoise(Position, Config.ArrowImpactRange, HitRoot)
end

function AnimalService:ReportFirearmNoise(Position: Vector3)
	ReportNoise(Position, Config.FirearmHearingRange)
end

local function RenderHit(Id: number, Frame: CFrame)
	local Recipients = {}
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		local Root = Character and Character.PrimaryPart
		if Root and (Root.Position - Frame.Position).Magnitude <= Config.HitEffectRange then
			table.insert(Recipients, Player)
		end
	end

	if #Recipients > 0 then
		RenderService:RenderForPlayers(Recipients, "Combat", "AnimalHit", {
			Character = ReplicatedStorage.Assets.RenderHolder,
			AnimalId = Id,
			RootCFrame = Frame,
		})
	end
end

local function AddHarvestPrompt(Root: BasePart, Position: Vector3)
	local SpeciesName = Root:GetAttribute("AnimalSpecies")
	local Reward = if typeof(SpeciesName) == "string" then HarvestRewards[SpeciesName] else nil
	if not Reward then
		return
	end

	local Prompt = Instance.new("ProximityPrompt")
	Prompt.Name = "HarvestPrompt"
	Prompt.ActionText = "Harvest"
	Prompt.ObjectText = Reward.DisplayName
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.MaxActivationDistance = 6
	Prompt.RequiresLineOfSight = false
	Prompt.Style = Enum.ProximityPromptStyle.Custom

	Prompt.Triggered:Connect(function(Player: Player)
		local Character = Player.Character
		local PlayerRoot = Character and Character.PrimaryPart
		local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
		if not Prompt.Enabled or not Root:IsDescendantOf(workspace)
			or not Character or not Character:IsDescendantOf(workspace) or Character:GetAttribute("Died")
			or not Humanoid or Humanoid.Health <= 0 or not PlayerRoot
			or (PlayerRoot.Position - Root.Position).Magnitude > Prompt.MaxActivationDistance then
			return
		end

		Prompt.Enabled = false
		local Items = {}
		for _, Entry in Reward.Items do
			table.insert(Items, { Name = Entry.Name, Amount = Randomizer:NextInteger(Entry.Min, Entry.Max) })
		end

		FloorDropService:DropItems(Items, Position, Player)
		Prompt:Destroy()
	end)
	Prompt.Parent = Root
end

function AnimalService:ApplyDamage(Root: BasePart, Damage: number, Attacker: Model, ImpactPosition: Vector3?): boolean
	local Animal = Population[Root]
	if not Animal or not Attacker:IsDescendantOf(workspace) or not (Damage > 0 and Damage < math.huge) then
		return false
	end

	local Now = workspace:GetServerTimeNow()
	local HitFrame = CFrame.new(ImpactPosition or Root.Position) * Root.CFrame.Rotation
	Animal.Health = math.max(0, Animal.Health - Damage)
	if Animal.Health > 0 then
		Root:SetAttribute("AnimalHitAt", Now)
		ReactToThreat(Animal, Attacker:GetPivot().Position, Now, true)
		RenderHit(Animal.Id, HitFrame)
		return true
	end

	-- Hook for NpcFavorService (fox hunts): tells listeners which animal died and who killed it.
	Killed:Fire(Root:GetAttribute("AnimalSpecies"), Attacker, Animal.Position)
	RemoveFromPopulation(Animal)
	Animal.Zone.NextSpawn = Now + Animal.Zone.RespawnSeconds
	Animal.Zone.PendingGroup = nil
	Root.CanQuery = false
	if Animal.Species.DisappearsOnDeath then
		Root:Destroy()
	else
		Root:SetAttribute("AnimalDiedAt", Now)
		AddHarvestPrompt(Root, Animal.Position)
		table.insert(Corpses, { Root = Root, Expires = Now + Config.CorpseDuration })
		if #Corpses > Config.MaxCorpses then
			table.remove(Corpses, 1).Root:Destroy()
		end
	end

	RenderHit(Animal.Id, HitFrame)
	return true
end

function AnimalService.KnitInit()
	RenderService = Knit.GetService("RenderService")
	FloorDropService = Knit.GetService("FloorDropService")
end

function AnimalService.KnitStart()
	local SpawnZones = ReplicatedStorage.Assets:WaitForChild("AnimalSpawnZones")
	Templates = ReplicatedStorage.Assets:WaitForChild("Animals") :: Folder
	Roots = Instance.new("Folder")
	Roots.Name = Config.RootFolder
	Roots.Parent = workspace

	SpawnZones.ChildAdded:Connect(RegisterZone)
	SpawnZones.ChildRemoved:Connect(UnregisterZone)
	for _, Zone in SpawnZones:GetChildren() do
		RegisterZone(Zone)
	end

	local NextPopulation = 0
	local MovementTime = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		local Now = workspace:GetServerTimeNow()
		if Now >= NextPopulation then
			NextPopulation = Now + Config.PopulationStep
			UpdatePopulation(Now)
		end

		MovementTime += DeltaTime
		if MovementTime >= Config.MovementStep then
			local Step = math.min(MovementTime, Config.MovementStep * 2)
			MovementTime = 0
			for _, Animal in Population do
				StepAnimal(Animal, Now, Step)
			end
		end
		Navigation.Step(Now)
	end)
end

return AnimalService
