local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local NpcPathService = Knit.CreateService({
	Name = "NpcPathService",
	Client = {},
})

local MovementService
local DoorService
local HitboxService

local EdgeClearance = 1
local MaxHeightGap = 2
local FreeMoveEntranceMargin = 2
local WaypointSpacing = 10
local LaneTransitionDistance = 6
local MinDistance = 0.05
local RandomPointAttempts = 8
local DefaultLane = 0.5
local PostsSuffix = "Posts"
local GroundProbeInset = 0.5

local RandomPoints = Random.new()

type Guide = {
	Frame: CFrame,
	HalfSize: Vector3,
	Links: { [number]: Vector3 },
	FreeMove: boolean,
	Door: boolean,
}

export type Route = {
	Start: CFrame,
	Waypoints: { Vector3 },
}

type Network = {
	Guides: { Guide },
	DoorMarkers: { BasePart },
	Routes: { [string]: { [string]: Route } },
}

type Walk = {
	Cancelled: boolean,
	Run: boolean?,
	Interrupt: (() -> ())?,
}

local Networks: { [Folder]: Network } = {}
local ActiveWalks: { [Model]: Walk } = {}

local function Flat(Offset: Vector3): Vector3
	return Vector3.new(Offset.X, 0, Offset.Z)
end

local function ReadMarker(Marker: Instance?): CFrame?
	if not Marker then
		return nil
	elseif Marker:IsA("Attachment") then
		return Marker.WorldCFrame
	elseif Marker:IsA("PVInstance") then
		return Marker:GetPivot()
	end

	return nil
end

local function ReadGuide(Part: BasePart, FreeMove: boolean): Guide
	local Right = Flat(Part.CFrame.RightVector)
	local Size = Part.Size * 0.5
	return {
		Frame = CFrame.fromMatrix(Part.Position, if Right.Magnitude > MinDistance then Right.Unit else Vector3.xAxis, Vector3.yAxis),
		HalfSize = Vector3.new(math.max(0, Size.X - EdgeClearance), Size.Y, math.max(0, Size.Z - EdgeClearance)),
		Links = {},
		FreeMove = FreeMove,
		Door = Part.Name == "Door",
	}
end

local function ClipPolygon(Polygon: { Vector3 }, Origin: Vector3, Normal: Vector3, Limit: number): { Vector3 }
	local Clipped = {}
	for Index, Point in Polygon do
		local NextPoint = Polygon[Index % #Polygon + 1]
		local Distance = (Point - Origin):Dot(Normal) - Limit
		local NextDistance = (NextPoint - Origin):Dot(Normal) - Limit
		if Distance <= 0 then
			table.insert(Clipped, Point)
		end
		if (Distance <= 0) ~= (NextDistance <= 0) then
			table.insert(Clipped, Point:Lerp(NextPoint, Distance / (Distance - NextDistance)))
		end
	end

	return Clipped
end

local function FindPortal(A: Guide, B: Guide): Vector3?
	local Bottom = math.max(A.Frame.Y - A.HalfSize.Y, B.Frame.Y - B.HalfSize.Y)
	local Top = math.min(A.Frame.Y + A.HalfSize.Y, B.Frame.Y + B.HalfSize.Y)
	if Bottom > Top + MaxHeightGap then
		return nil
	end

	-- Free-movement areas can meet a lane at an edge, outside its walking inset.
	local Margin = if A.FreeMove or B.FreeMove then FreeMoveEntranceMargin else 0
	local X, Z = A.HalfSize.X + Margin, A.HalfSize.Z + Margin
	local Polygon = {
		A.Frame * Vector3.new(-X, 0, -Z),
		A.Frame * Vector3.new(X, 0, -Z),
		A.Frame * Vector3.new(X, 0, Z),
		A.Frame * Vector3.new(-X, 0, Z),
	}
	Polygon = ClipPolygon(Polygon, B.Frame.Position, B.Frame.RightVector, B.HalfSize.X + Margin)
	Polygon = ClipPolygon(Polygon, B.Frame.Position, -B.Frame.RightVector, B.HalfSize.X + Margin)
	Polygon = ClipPolygon(Polygon, B.Frame.Position, B.Frame.LookVector, B.HalfSize.Z + Margin)
	Polygon = ClipPolygon(Polygon, B.Frame.Position, -B.Frame.LookVector, B.HalfSize.Z + Margin)
	if #Polygon == 0 then
		return nil
	end

	local Center = Vector3.zero
	for _, Point in Polygon do
		Center += Point
	end
	Center /= #Polygon
	return Vector3.new(Center.X, (Bottom + Top) * 0.5, Center.Z)
end

-- A sub-folder holding only parts is a set of areas (MainRoad, SmallVillage...) and joins the
-- network of the folder that holds it; it is still a network on its own when passed in, as the
-- Ronins do with MainRoad. Sub-folders holding folders are an NPC's route markers, and folders
-- named "...Posts" (GuardsPosts) hold spots to stand on, not ground to walk.
local function IsAreaFolder(Child: Instance): boolean
	if not Child:IsA("Folder") or Child.Name == "FreeMove" or string.sub(Child.Name, -#PostsSuffix) == PostsSuffix then
		return false
	end

	local Children = Child:GetChildren()
	for _, Area in Children do
		if not Area:IsA("BasePart") then
			return false
		end
	end
	return #Children > 0
end

local function BuildNetwork(Folder: Folder): Network
	local Guides: { Guide } = {}
	local DoorMarkers = {}
	for _, Child in Folder:GetChildren() do
		if Child:IsA("BasePart") and Child.Name ~= "Start" and Child.Name ~= "End" then
			table.insert(Guides, ReadGuide(Child, Child.Name == "FreeMove"))
			if Child.Name == "Door" then
				table.insert(DoorMarkers, Child)
			end
		elseif Child:IsA("Folder") and Child.Name == "FreeMove" then
			for _, Area in Child:QueryDescendants("BasePart") do
				table.insert(Guides, ReadGuide(Area, true))
			end
		elseif IsAreaFolder(Child) then
			for _, Area in Child:GetChildren() do
				table.insert(Guides, ReadGuide(Area :: BasePart, false))
			end
		end
	end

	for Index, Guide in Guides do
		for OtherIndex = Index + 1, #Guides do
			local Other = Guides[OtherIndex]
			local Portal = FindPortal(Guide, Other)
			if Portal then
				Guide.Links[OtherIndex] = Portal
				Other.Links[Index] = Portal
			end
		end
	end

	return { Guides = Guides, DoorMarkers = DoorMarkers, Routes = {} }
end

local function GetNetwork(Folder: Folder): Network
	local Network = Networks[Folder]
	if not Network then
		Network = BuildNetwork(Folder)
		Networks[Folder] = Network
	end
	return Network
end

local function ClampToGuide(Guide: Guide, Position: Vector3): Vector3
	local Local = Guide.Frame:PointToObjectSpace(Position)
	return Guide.Frame * Vector3.new(
		math.clamp(Local.X, -Guide.HalfSize.X, Guide.HalfSize.X),
		Local.Y,
		math.clamp(Local.Z, -Guide.HalfSize.Z, Guide.HalfSize.Z)
	)
end

local function FindClosestGuide(Guides: { Guide }, Position: Vector3): number?
	local Closest: number? = nil
	local BestDistance = math.huge
	for Index, Guide in Guides do
		local Distance = Flat(Position - ClampToGuide(Guide, Position)).Magnitude
		local Height = math.max(0, math.abs(Position.Y - Guide.Frame.Y) - Guide.HalfSize.Y)
		local Score = Distance * Distance + Height * Height
		if Score < BestDistance then
			Closest, BestDistance = Index, Score
		end
	end

	return Closest
end

local function FindGuideChain(Guides: { Guide }, Start: number, Goal: number): { number }?
	local Distance: { [number]: number } = { [Start] = 0 }
	local Previous: { [number]: number } = {}
	local Visited: { [number]: boolean } = {}
	while true do
		local Current: number? = nil
		local BestDistance = math.huge
		for Index, Cost in Distance do
			if not Visited[Index] and Cost < BestDistance then
				Current, BestDistance = Index, Cost
			end
		end
		if not Current then
			return nil
		elseif Current == Goal then
			local Chain = { Goal }
			while Chain[1] ~= Start do
				table.insert(Chain, 1, Previous[Chain[1]])
			end
			return Chain
		end

		Visited[Current] = true
		local Guide = Guides[Current]
		for Neighbor, Portal in Guide.Links do
			local Cost = BestDistance + (Guide.Frame.Position - Portal).Magnitude
				+ (Guides[Neighbor].Frame.Position - Portal).Magnitude
			if not Visited[Neighbor] and Cost < (Distance[Neighbor] or math.huge) then
				Distance[Neighbor], Previous[Neighbor] = Cost, Current
			end
		end
	end
end

local function AvailableOffset(Position: Vector3, Side: Vector3, Guide: Guide): number
	local Local = Guide.Frame:PointToObjectSpace(Position)
	local Direction = Guide.Frame:VectorToObjectSpace(Side)
	local XLimit = if math.abs(Direction.X) > MinDistance
		then (Guide.HalfSize.X - Local.X * math.sign(Direction.X)) / math.abs(Direction.X)
		else math.huge
	local ZLimit = if math.abs(Direction.Z) > MinDistance
		then (Guide.HalfSize.Z - Local.Z * math.sign(Direction.Z)) / math.abs(Direction.Z)
		else math.huge
	return math.max(0, math.min(XLimit, ZLimit))
end

local function ShiftPortalLeft(Position: Vector3, Direction: Vector3, Guide: Guide, NextGuide: Guide, Lane: number): Vector3
	if Guide.FreeMove or NextGuide.FreeMove then
		return Position
	end

	local Left = -Flat(Direction):Cross(Vector3.yAxis)
	if Left.Magnitude <= MinDistance then
		return Position
	end

	local Offset = math.min(Guide.HalfSize.X, Guide.HalfSize.Z) * Lane
	local Side = if Offset >= 0 then Left.Unit else -Left.Unit
	local Available = math.min(AvailableOffset(Position, Side, Guide), AvailableOffset(Position, Side, NextGuide))
	return Position + Side * math.min(math.abs(Offset), Available * 0.8)
end

local function GetLaneCoordinate(Coordinate: number, Side: number, HalfWidth: number, HalfLength: number, Lane: number): number
	if HalfWidth <= HalfLength then
		return Side * HalfWidth * Lane
	end

	-- Crossing the short side of a long guide should stay near the entry and exit.
	local Offset = math.min(HalfLength * 0.5, LaneTransitionDistance) * Lane / DefaultLane
	return math.clamp(Coordinate + Side * Offset, -HalfWidth, HalfWidth)
end

local function GetLeftLane(Guide: Guide, Position: Vector3, Direction: Vector3, Lane: number): Vector3
	if Guide.FreeMove then
		return Position
	end

	local Local = Guide.Frame:PointToObjectSpace(Position)
	local Heading = Guide.Frame:VectorToObjectSpace(Flat(Direction))
	if Heading.Magnitude <= MinDistance then
		return Position
	end

	if math.abs(Heading.Z) >= math.abs(Heading.X) then
		local Across = GetLaneCoordinate(Local.X, math.sign(Heading.Z), Guide.HalfSize.X, Guide.HalfSize.Z, Lane)
		return Guide.Frame * Vector3.new(Across, Local.Y, Local.Z)
	end
	local Across = GetLaneCoordinate(Local.Z, -math.sign(Heading.X), Guide.HalfSize.Z, Guide.HalfSize.X, Lane)
	return Guide.Frame * Vector3.new(Local.X, Local.Y, Across)
end

local function FindGround(Position: Vector3, Guide: Guide, Probe: RaycastParams): RaycastResult?
	local Top = Guide.Frame.Y + Guide.HalfSize.Y + 5
	local Origin = Vector3.new(Position.X, Top, Position.Z)
	local Hit = workspace:Raycast(Origin, -Vector3.yAxis * (2 * Guide.HalfSize.Y + 14), Probe)
	return if Hit and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y >= 0.3 then Hit else nil
end

-- True when the surface is the top of something standing on the ground, like a cart or a roof.
local function HasGroundBelow(Position: Vector3, Guide: Guide, Probe: RaycastParams): boolean
	local Depth = Position.Y - GroundProbeInset - (Guide.Frame.Y - Guide.HalfSize.Y)
	if Depth <= 0 then
		return false
	end

	return workspace:Raycast(Position - Vector3.yAxis * GroundProbeInset, -Vector3.yAxis * Depth, Probe) ~= nil
end

local function CreateGroundProbe(Folder: Folder): RaycastParams
	local Probe = RaycastParams.new()
	Probe.RespectCanCollide = true

	local Excluded: { Instance } = { Folder }
	for _, Door in CollectionService:GetTagged("Door") do
		table.insert(Excluded, Door)
	end
	for _, Name in { "Entity", "NPCs" } do
		local Characters = workspace:FindFirstChild(Name)
		if Characters then
			table.insert(Excluded, Characters)
		end
	end
	Probe.FilterDescendantsInstances = Excluded

	return Probe
end

local function AppendGroundPoints(
	Waypoints: { Vector3 },
	Guide: Guide,
	From: Vector3,
	To: Vector3,
	Probe: RaycastParams
): (boolean, Vector3?)
	local Length = Flat(To - From).Magnitude
	if Length <= MinDistance then
		return true
	end

	local Samples = math.ceil(Length / WaypointSpacing)
	local Tolerance = math.min(2, Length / Samples / 3)
	local Tangent = Flat(To - From).Unit * Tolerance
	for Index = 1, Samples do
		local Position = From:Lerp(To, Index / Samples)
		local Hit = FindGround(Position, Guide, Probe)
		if not Hit and Index < Samples then
			-- A probe can land between the planks of an otherwise walkable surface.
			Hit = FindGround(Position - Tangent, Guide, Probe) or FindGround(Position + Tangent, Guide, Probe)
		end
		if not Hit then
			return false, Position
		end
		table.insert(Waypoints, Hit.Position)
	end

	return true
end

local function BuildWaypoints(
	Folder: Folder,
	Guides: { Guide },
	Chain: { number },
	Start: Vector3,
	Goal: Vector3,
	Lane: number
): ({ Vector3 }?, string?)
	local Probe = CreateGroundProbe(Folder)

	local Centers = { ClampToGuide(Guides[Chain[1]], Start) }
	for Index = 1, #Chain - 1 do
		table.insert(Centers, Guides[Chain[Index]].Links[Chain[Index + 1]])
	end
	table.insert(Centers, ClampToGuide(Guides[Chain[#Chain]], Goal))

	local Waypoints = {}
	local Position = Start
	for Index, GuideIndex in Chain do
		local Guide = Guides[GuideIndex]
		local Entry, Exit = Centers[Index], Centers[Index + 1]
		local Direction = Exit - Entry
		local Taper = math.min(0.33, LaneTransitionDistance / math.max(MinDistance, Flat(Direction).Magnitude))
		local Finish = Goal
		local Following = Centers[Index + 2]
		if Following then
			local NextGuide = Guides[Chain[Index + 1]]
			Finish = ShiftPortalLeft(Exit, Following - Entry, Guide, NextGuide, Lane)
		end

		local LaneEntry = if Guide.Door then Entry:Lerp(Exit, Taper) else GetLeftLane(Guide, Entry:Lerp(Exit, Taper), Direction, Lane)
		local LaneExit = if Guide.Door then Entry:Lerp(Exit, 1 - Taper) else GetLeftLane(Guide, Entry:Lerp(Exit, 1 - Taper), Direction, Lane)
		for _, Target in { LaneEntry, LaneExit, Finish } do
			local Success, MissingGround = AppendGroundPoints(Waypoints, Guide, Position, Target, Probe)
			if not Success then
				return nil, string.format("No walkable ground at %s", tostring(MissingGround))
			end
			Position = Target
		end
	end

	return Waypoints
end

local function FindWaypoints(
	Folder: Folder,
	Network: Network,
	Start: Vector3,
	Goal: Vector3,
	Lane: number
): ({ Vector3 }?, string?)
	local First = FindClosestGuide(Network.Guides, Start)
	local Last = FindClosestGuide(Network.Guides, Goal)
	local Chain = First and Last and FindGuideChain(Network.Guides, First, Last)
	if not Chain then
		return nil, "No connected NPC paths"
	end

	return BuildWaypoints(Folder, Network.Guides, Chain, Start, Goal, Lane)
end

function NpcPathService:GetRoute(Folder: Folder, StartName: string?, EndName: string?): (Route?, string?)
	local Origin = StartName or "Start"
	local Destination = EndName or "End"
	local Network = GetNetwork(Folder)

	local Cached = Network.Routes[Origin]
	if Cached and Cached[Destination] then
		return Cached[Destination]
	end

	local Start = ReadMarker(Folder:FindFirstChild(Origin))
	local Goal = ReadMarker(Folder:FindFirstChild(Destination))
	if not Start or not Goal then
		return nil, string.format("Missing route marker: %s", if not Start then Origin else Destination)
	end

	local Waypoints, Failure = FindWaypoints(Folder, Network, Start.Position, Goal.Position, DefaultLane)
	if not Waypoints then
		return nil, Failure
	end

	local Route: Route = table.freeze({ Start = Start, Waypoints = table.freeze(Waypoints) })
	local Routes = Cached or {}
	Routes[Destination] = Route
	Network.Routes[Origin] = Routes
	return Route
end

function NpcPathService:GetDetour(Origin: Vector3, Goal: Vector3): { Vector3 }?
	local Path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 6 })
	local Success = pcall(function()
		Path:ComputeAsync(Origin, Goal + Vector3.yAxis)
	end)
	local Points: { Vector3 }? = nil
	if Success and Path.Status == Enum.PathStatus.Success then
		Points = {}
		for Index, Waypoint in Path:GetWaypoints() do
			if Index > 1 then
				table.insert(Points, Waypoint.Position)
			end
		end
	end
	Path:Destroy()
	return Points
end

local function FindPassageDoor(From: Vector3, To: Vector3, Markers: { BasePart }): Instance?
	local Segment = Flat(To - From)
	local LengthSquared = Segment:Dot(Segment)
	if LengthSquared <= MinDistance then
		return nil
	end

	for _, Marker in Markers do
		local Center = Marker.Position
		local Offset = Flat(Center - From)
		local Fraction = math.clamp(Offset:Dot(Segment) / LengthSquared, 0, 1)
		if (Offset - Segment * Fraction).Magnitude > 5 or math.abs(Center.Y - From.Y) > 8 then
			continue
		end

		local Closest: Instance? = nil
		local BestDistance = 6
		for _, Door in CollectionService:GetTagged("Door") do
			if Door:IsA("PVInstance") and Door:IsDescendantOf(workspace) then
				local Delta = Door:GetPivot().Position - Center
				local Distance = Flat(Delta).Magnitude
				if Distance < BestDistance and math.abs(Delta.Y) <= 8 then
					Closest, BestDistance = Door, Distance
				end
			end
		end
		if Closest then
			return Closest
		end
	end
	return nil
end

-- A closed door also counts as an obstruction until its passage has been acquired.
function NpcPathService:GetObstruction(Character: Model, Goal: Vector3): RaycastResult?
	local Root = Character.PrimaryPart
	if not Root then
		return nil
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, workspace.Entity }
	Params.RespectCanCollide = true
	return HitboxService:LayerRaycast(Character, Root.Position, Goal - Root.Position, Params)
end

local function GetObstructingDoor(Character: Model, Goal: Vector3): Instance?
	local Hit = NpcPathService:GetObstruction(Character, Goal)
	local Object: Instance? = Hit and Hit.Instance
	while Object and Object ~= workspace do
		if Object:HasTag("Door") then
			return Object
		end
		Object = Object.Parent
	end
	return nil
end

local function WalkWaypoints(
	Character: Model, Humanoid: Humanoid, Root: BasePart, Points: { Vector3 }, State: Walk,
	Detours: boolean, DoorMarkers: { BasePart }
): (boolean, string?)
	local StepFinished = Instance.new("BindableEvent")
	local function Interrupt()
		State.Cancelled = true
		StepFinished:Fire(false)
	end
	State.Interrupt = Interrupt

	local Connections = {
		Humanoid.MoveToFinished:Connect(function(Reached: boolean)
			StepFinished:Fire(Reached)
		end),
		Humanoid.Died:Connect(Interrupt),
		Character.Destroying:Connect(Interrupt),
		Humanoid.Destroying:Connect(Interrupt),
	}

	local Passages: { [Instance]: () -> () } = {}
	local function Move(Point: Vector3): boolean
		if State.Cancelled then
			return false
		end
		if Flat(Root.Position - Point).Magnitude < 0.9 and math.abs(Root.Position.Y - Point.Y) < 5 then
			return true
		end
		local Door = FindPassageDoor(Root.Position, Point, DoorMarkers)
			or GetObstructingDoor(Character, Vector3.new(Point.X, Root.Position.Y, Point.Z))
		if Door and not Passages[Door] then
			Passages[Door] = DoorService:AcquirePassage(Door)
			if State.Cancelled then
				return false
			end
		end
		if State.Run then
			MovementService:SetNpcRunning(Character, true)
		end
		Humanoid:MoveTo(Point)
		local Reached = StepFinished.Event:Wait() and not State.Cancelled
		for Container, Release in Passages do
			if Container:IsA("PVInstance") and Flat(Root.Position - Container:GetPivot().Position).Magnitude > 7 then
				Release()
				Passages[Container] = nil
			end
		end
		return Reached
	end

	local Failure: string? = nil
	for Index, Point in Points do
		local Reached = Move(Point)
		if not Reached and not State.Cancelled and Detours and (Root.Position - Point).Magnitude <= 24 then
			local Detour = NpcPathService:GetDetour(Root.Position, Point)
			if Detour and #Detour > 0 then
				Reached = true
				for _, DetourPoint in Detour do
					if not Move(DetourPoint) then
						Reached = false
						break
					end
				end
			end
		end
		if not Reached then
			Failure = if State.Cancelled then "NPC walk was interrupted" else string.format("NPC could not reach waypoint %d at %s", Index, tostring(Point))
			break
		end
	end

	for _, Release in Passages do
		Release()
	end
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	State.Interrupt = nil
	StepFinished:Destroy()
	return Failure == nil, Failure
end

local function Follow(
	Character: Model, Points: { Vector3 }, Start: CFrame?, Detours: boolean, Run: boolean?, DoorMarkers: { BasePart }?
): (boolean, string?)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Character.PrimaryPart
	if not Humanoid or not Root or Root.Anchored or Humanoid.Health <= 0 or not Character:IsDescendantOf(workspace) then
		return false, "Expected a living NPC in Workspace with an unanchored PrimaryPart"
	end
	if ActiveWalks[Character] then
		return false, "NPC is already following a path"
	end

	local State: Walk = { Cancelled = false, Run = Run }
	ActiveWalks[Character] = State
	if Start then
		Character:PivotTo(Start)
	end
	if Root:CanSetNetworkOwnership() then
		Root:SetNetworkOwner(nil)
	end

	local Reached, WalkFailure = WalkWaypoints(Character, Humanoid, Root, Points, State, Detours, DoorMarkers or {})
	if ActiveWalks[Character] == State then
		if State.Run then
			MovementService:SetNpcRunning(Character, false)
		end
		ActiveWalks[Character] = nil
	end
	return Reached, WalkFailure
end

function NpcPathService:Walk(Character: Model, Folder: Folder, StartName: string?, EndName: string?): (boolean, string?)
	local Route, Failure = self:GetRoute(Folder, StartName, EndName)
	if not Route then
		return false, Failure
	end
	return Follow(Character, Route.Waypoints, Route.Start, false, nil, GetNetwork(Folder).DoorMarkers)
end

function NpcPathService:WalkTo(Character: Model, Folder: Folder, Goal: Vector3, Run: boolean?): (boolean, string?)
	local Root = Character.PrimaryPart
	if not Root then
		return false, "NPC is missing its PrimaryPart"
	end

	local Network = GetNetwork(Folder)
	local Points, Failure = FindWaypoints(Folder, Network, Root.Position, Goal, DefaultLane)
	if not Points then
		return false, Failure
	end
	return Follow(Character, Points, nil, true, Run, Network.DoorMarkers)
end

function NpcPathService:CanWalkBetween(Folder: Folder, Start: Vector3, Goal: Vector3): boolean
	return FindWaypoints(Folder, GetNetwork(Folder), Start, Goal, DefaultLane) ~= nil
end

-- Lane is the share of the road's half-width kept to the left of the walking direction: 0 is the
-- middle, 1 the left edge, and negative values cross over to the oncoming side.
function NpcPathService:GetWaypoints(Folder: Folder, Start: Vector3, Goal: Vector3, Lane: number?): ({ Vector3 }?, string?)
	return FindWaypoints(Folder, GetNetwork(Folder), Start, Goal, Lane or DefaultLane)
end

-- Seen from above: heights are ignored, so it suits steering checks around a walker's own spot.
function NpcPathService:IsInsideAreas(Folder: Folder, Position: Vector3): boolean
	for _, Guide in GetNetwork(Folder).Guides do
		local Local = Guide.Frame:PointToObjectSpace(Position)
		if math.abs(Local.X) <= Guide.HalfSize.X and math.abs(Local.Z) <= Guide.HalfSize.Z then
			return true
		end
	end

	return false
end

-- Seen from above too: the closest spot inside the folder's areas, keeping the position's height.
function NpcPathService:GetNearestAreaPoint(Folder: Folder, Position: Vector3): Vector3?
	local Nearest: Vector3? = nil
	local NearestDistance = math.huge

	for _, Guide in GetNetwork(Folder).Guides do
		local Point = ClampToGuide(Guide, Position)
		local Distance = Flat(Position - Point).Magnitude
		if Distance < NearestDistance then
			Nearest, NearestDistance = Point, Distance
		end
	end

	return Nearest
end

-- Seen from above: how far the position is from the nearest area, zero when it is inside one.
function NpcPathService:GetDistanceToAreas(Folder: Folder, Position: Vector3): number
	local Nearest = self:GetNearestAreaPoint(Folder, Position)
	return if Nearest then Flat(Position - Nearest).Magnitude else math.huge
end

-- True while any player stands within Distance of the folder's areas.
function NpcPathService:IsPlayerNearAreas(Folder: Folder, Distance: number): boolean
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and self:GetDistanceToAreas(Folder, Character:GetPivot().Position) <= Distance then
			return true
		end
	end

	return false
end

-- Picks walkable ground inside the folder's areas, favouring the larger ones. With an Origin,
-- only areas at least MinimumDistance away are used; the farthest one is the fallback.
function NpcPathService:GetRandomPoint(Folder: Folder, Origin: Vector3?, MinimumDistance: number?): Vector3?
	local Candidates: { Guide } = {}
	local TotalArea = 0
	local Farthest: Guide? = nil
	local FarthestDistance = -1

	for _, Guide in GetNetwork(Folder).Guides do
		local Distance = if Origin then Flat(Guide.Frame.Position - Origin).Magnitude else math.huge
		if Distance > FarthestDistance then
			Farthest, FarthestDistance = Guide, Distance
		end
		if Distance >= (MinimumDistance or 0) then
			table.insert(Candidates, Guide)
			TotalArea += Guide.HalfSize.X * Guide.HalfSize.Z
		end
	end

	if #Candidates == 0 then
		if not Farthest then
			return nil
		end
		Candidates = { Farthest }
		TotalArea = Farthest.HalfSize.X * Farthest.HalfSize.Z
	end

	local Probe = CreateGroundProbe(Folder)
	for _ = 1, RandomPointAttempts do
		local Roll = RandomPoints:NextNumber() * TotalArea
		local Guide = Candidates[#Candidates]
		for _, Candidate in Candidates do
			Roll -= Candidate.HalfSize.X * Candidate.HalfSize.Z
			if Roll <= 0 then
				Guide = Candidate
				break
			end
		end

		local Position = Guide.Frame * Vector3.new(
			RandomPoints:NextNumber(-Guide.HalfSize.X, Guide.HalfSize.X),
			0,
			RandomPoints:NextNumber(-Guide.HalfSize.Z, Guide.HalfSize.Z)
		)
		local Hit = FindGround(Position, Guide, Probe)
		if Hit and not HasGroundBelow(Hit.Position, Guide, Probe) then
			return Hit.Position
		end
	end

	return nil
end

function NpcPathService:WalkToPosition(
	Character: Model, Goal: Vector3, CanContinue: (() -> boolean)?, Run: boolean?, Paths: Folder?
): boolean
	local Root = Character.PrimaryPart
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Root or not Humanoid or ActiveWalks[Character] or (CanContinue and not CanContinue()) then
		return false
	end

	local Door = GetObstructingDoor(Character, Goal)
	local Release = if Door then DoorService:AcquirePassage(Door) else nil
	local function Walk(): boolean
		if CanContinue and not CanContinue() then
			return false
		end

		local Network = Paths and GetNetwork(Paths)
		local Points = if Paths and Network then FindWaypoints(Paths, Network, Root.Position, Goal, DefaultLane) else nil
		if Points and #Points > 0 then
			local Reached = Follow(Character, Points, nil, true, Run, Network and Network.DoorMarkers)
			if Reached or (CanContinue and not CanContinue()) then
				return Reached
			end
		end

		-- Ground navigation also works outside the village's authored street network.
		Humanoid:MoveTo(Goal)
		if Run then
			MovementService:SetNpcRunning(Character, true)
		end
		local Detour = self:GetDetour(Root.Position, Goal)
		if CanContinue and not CanContinue() then
			return false
		end
		if not Detour or #Detour == 0 or Character:GetAttribute("Downed") or Character:GetAttribute("Died") then
			Humanoid:Move(Vector3.zero)
			if Run then
				MovementService:SetNpcRunning(Character, false)
			end
			return false
		end
		return (Follow(Character, Detour, nil, false, Run))
	end

	local Reached = Walk()
	if Release then
		Release()
	end
	return Reached
end

function NpcPathService:WalkWaypoints(Character: Model, Points: { Vector3 }, Run: boolean?): boolean
	local Reached = Follow(Character, Points, nil, false, Run)
	return Reached
end

function NpcPathService:Cancel(Character: Model)
	local State = ActiveWalks[Character]
	if not State then
		return
	end

	ActiveWalks[Character] = nil
	if State.Run then
		MovementService:SetNpcRunning(Character, false)
	end
	if State.Interrupt then
		State.Interrupt()
	end
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Humanoid:Move(Vector3.zero)
	end
end

function NpcPathService:GetPathsFolder(): Folder?
	local WorkspacePaths = workspace:FindFirstChild("NPCPaths")
	if WorkspacePaths and WorkspacePaths:IsA("Folder") then
		return WorkspacePaths
	end

	local ReplicatedPaths = ReplicatedStorage:FindFirstChild("NPCPaths")
	return if ReplicatedPaths and ReplicatedPaths:IsA("Folder") then ReplicatedPaths else nil
end

function NpcPathService.KnitInit()
	MovementService = Knit.GetService("MovementService")
	DoorService = Knit.GetService("DoorService")
	HitboxService = Knit.GetService("HitboxService")

	local Folder = NpcPathService:GetPathsFolder()
	if not Folder or Folder.Parent ~= workspace then
		return
	end

	-- The route boxes and endpoint rigs are editing guides, not walkable geometry.
	for _, Humanoid in Folder:QueryDescendants("Humanoid") do
		Humanoid.EvaluateStateMachine = false
	end
	for _, Part in Folder:QueryDescendants("BasePart") do
		Part.Anchored = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
		Part.Transparency = 1
	end
	for _, Decal in Folder:QueryDescendants("Decal") do
		Decal.Transparency = 1
	end
end

return NpcPathService
