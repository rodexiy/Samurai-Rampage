local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.AnimalConfig)

export type Route = {
	Path: Path,
	Points: { PathWaypoint },
	TailDistances: { number },
}

type Request = {
	Root: BasePart,
	Species: Config.Species,
	GetEndpoints: () -> (Vector3, Vector3?),
	QueuedAt: number,
	Priority: boolean,
	Finish: (Route?) -> (),
}

local AnimalNavigation = {}
local Requests: { [BasePart]: Request } = {}
local Queue: { Request } = {}
local InFlight = 0
local NextCompute = 0

local GroundParams = RaycastParams.new()
GroundParams.RespectCanCollide = true

local SpaceParams = OverlapParams.new()
SpaceParams.RespectCanCollide = true
SpaceParams.MaxParts = 1

function AnimalNavigation.SetExcluded(Characters: { Instance })
	GroundParams.FilterDescendantsInstances = Characters
	SpaceParams.FilterDescendantsInstances = Characters
end

function AnimalNavigation.Floor(Position: Vector3, Above: number, Below: number): Vector3?
	local Result = workspace:Raycast(Position + Vector3.yAxis * Above, -Vector3.yAxis * (Above + Below), GroundParams)
	if not Result or Result.Normal.Y < 0.64 or Result.Material == Enum.Material.Water then
		return nil
	end

	return Result.Position
end

function AnimalNavigation.LineClear(Origin: Vector3, Target: Vector3): boolean
	return workspace:Raycast(Origin, Target - Origin, GroundParams) == nil
end

function AnimalNavigation.CanSpawn(Ground: Vector3, Species: Config.Species): boolean
	local Height = Species.AgentHeight
	local Radius = Species.AgentRadius
	local Center = CFrame.new(Ground + Vector3.yAxis * (Height * 0.5 + 0.25))
	return #workspace:GetPartBoundsInBox(Center, Vector3.new(Radius * 2, Height, Radius * 2), SpaceParams) == 0
end

function AnimalNavigation.CanStep(Origin: Vector3, Target: Vector3, Species: Config.Species): boolean
	local Height = Species.AgentHeight
	local Width = Species.AgentRadius * 1.3
	local Lift = Vector3.yAxis * (Height * 0.55 + 0.5)
	local Center = CFrame.new(Origin + Lift)
	-- A blockcast skips colliders already touching its starting volume.
	return workspace:Blockcast(Center, Vector3.new(Width, Height * 0.7, Width), Target - Origin, GroundParams) == nil
		and AnimalNavigation.LineClear(Center.Position, Target + Lift)
end

function AnimalNavigation.StepOnGround(
	Origin: Vector3,
	Target: Vector3,
	Species: Config.Species
): Vector3?
	local Delta = Target - Origin
	if Delta.Magnitude < 0.01 then
		return nil
	end

	local Ground = AnimalNavigation.Floor(Target, 3, 3.5)
	if Ground and AnimalNavigation.CanStep(Origin, Ground, Species) then
		return Ground
	end

	-- Shorter steps keep a fast animal from losing the ground probe on uneven terrain.
	if Delta.Magnitude > 2.5 then
		Ground = AnimalNavigation.Floor(Origin + Delta.Unit * 2.5, 3, 3.5)
		if Ground and AnimalNavigation.CanStep(Origin, Ground, Species) then
			return Ground
		end
	end

	return nil
end

function AnimalNavigation.DistanceRemaining(Route: Route, Waypoint: number, Position: Vector3): number
	local Point = Route.Points[Waypoint]
	if not Point then
		return 0
	end

	local Offset = Point.Position - Position
	return Vector2.new(Offset.X, Offset.Z).Magnitude + Route.TailDistances[Waypoint]
end

function AnimalNavigation.JoinWaypoint(Route: Route, Position: Vector3): number
	local Closest = math.huge
	local Waypoint = 1
	for Index = 2, math.min(#Route.Points, 5) do
		local A = Route.Points[Index - 1].Position
		local B = Route.Points[Index].Position
		local Segment = B - A
		local Ratio = math.clamp((Position - A):Dot(Segment) / math.max(Segment:Dot(Segment), 0.01), 0, 1)
		local Distance = (Position - (A + Segment * Ratio)).Magnitude
		if Distance < Closest then
			Closest = Distance
			Waypoint = Index
		end
	end

	return Waypoint
end

function AnimalNavigation.Request(
	Root: BasePart,
	Species: Config.Species,
	GetEndpoints: () -> (Vector3, Vector3?),
	Priority: boolean,
	Now: number,
	Finish: (Route?) -> ()
)
	local Request: Request = {
		Root = Root,
		Species = Species,
		GetEndpoints = GetEndpoints,
		QueuedAt = Now,
		Priority = Priority,
		Finish = Finish,
	}

	AnimalNavigation.Cancel(Root)
	Requests[Root] = Request
	table.insert(Queue, Request)
end

function AnimalNavigation.Cancel(Root: BasePart)
	local Request = Requests[Root]
	if not Request then
		return
	end

	Requests[Root] = nil
	local Index = table.find(Queue, Request)
	if Index then
		table.remove(Queue, Index)
	end
end

local function Compute(Request: Request)
	if Requests[Request.Root] ~= Request then
		InFlight -= 1
		return
	end

	local Origin, Destination = Request.GetEndpoints()
	if not Destination then
		InFlight -= 1
		Requests[Request.Root] = nil
		Request.Finish(nil)
		return
	end

	local Species = Request.Species
	local Path = PathfindingService:CreatePath({
		AgentRadius = Species.AgentRadius,
		AgentHeight = Species.AgentHeight,
		AgentCanJump = false,
		WaypointSpacing = 6,
		Costs = { Water = math.huge },
	})
	local Success = pcall(function()
		Path:ComputeAsync(Origin + Vector3.yAxis, Destination + Vector3.yAxis)
	end)

	InFlight -= 1
	if Requests[Request.Root] ~= Request then
		Path:Destroy()
		return
	end

	Requests[Request.Root] = nil
	if Success and Path.Status == Enum.PathStatus.Success then
		local Points = Path:GetWaypoints()
		if #Points >= 2 then
			local TailDistances = table.create(#Points, 0)
			for Index = #Points - 1, 1, -1 do
				local Delta = Points[Index + 1].Position - Points[Index].Position
				TailDistances[Index] = TailDistances[Index + 1] + Vector2.new(Delta.X, Delta.Z).Magnitude
			end
			Request.Finish({ Path = Path, Points = Points, TailDistances = TailDistances })
			return
		end
	end

	Path:Destroy()
	Request.Finish(nil)
end

function AnimalNavigation.Step(Now: number)
	if #Queue == 0 or Now < NextCompute or InFlight >= Config.MaxConcurrentPaths then
		return
	end

	local Selected = 1
	local HighestScore = -math.huge
	for Index, Request in Queue do
		local Score = Now - Request.QueuedAt + (if Request.Priority then 2 else 0)
		if Score > HighestScore then
			HighestScore = Score
			Selected = Index
		end
	end

	local Request = table.remove(Queue, Selected) :: Request
	NextCompute = Now + 1 / Config.PathRequestsPerSecond
	InFlight += 1
	task.spawn(Compute, Request)
end

return AnimalNavigation
