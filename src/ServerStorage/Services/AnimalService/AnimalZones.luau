local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.AnimalConfig)

export type Group = {
	Species: string,
	Remaining: number,
	Anchor: Vector3?,
	Attempts: number,
}

export type Zone = {
	Id: number,
	Frame: CFrame,
	HalfSize: Vector3,
	Profile: { Config.SpawnEntry },
	MaxAlive: number,
	RespawnSeconds: number,
	Alive: { [BasePart]: boolean },
	Count: number,
	LastNear: number?,
	NextSpawn: number,
	PendingGroup: Group?,
	Cells: { string },
}

local AnimalZones = {}

local function NumberAttribute(Part: BasePart, Name: string, Default: number, Minimum: number, Maximum: number): number
	local Value = Part:GetAttribute(Name)
	return if typeof(Value) == "number" and Value == Value then math.clamp(Value, Minimum, Maximum) else Default
end

function AnimalZones.Create(Part: BasePart, Id: number): Zone?
	local Name = Part:GetAttribute("SpawnProfile")
	local Profile = Config.Profiles[if typeof(Name) == "string" then Name else "Forest"]
	if not Profile or Part:GetAttribute("Enabled") == false then
		return nil
	end

	local _, Yaw = Part.CFrame:ToOrientation()
	return {
		Id = Id,
		Frame = CFrame.new(Part.Position) * CFrame.Angles(0, Yaw, 0),
		HalfSize = Part.Size * 0.5,
		Profile = Profile,
		MaxAlive = math.floor(NumberAttribute(Part, "MaxAlive", 4, 1, Config.MaxActive)),
		RespawnSeconds = NumberAttribute(Part, "RespawnSeconds", Config.RespawnSeconds, 1, 600),
		Alive = {},
		Count = 0,
		LastNear = nil,
		NextSpawn = 0,
		PendingGroup = nil,
		Cells = {},
	}
end

function AnimalZones.Cell(Position: Vector3): (number, number)
	return math.floor(Position.X / Config.SpatialCellSize), math.floor(Position.Z / Config.SpatialCellSize)
end

function AnimalZones.CellKey(X: number, Z: number): string
	return X .. ":" .. Z
end

function AnimalZones.GetCoveredCells(Zone: Zone): { string }
	local Right = Zone.Frame.RightVector
	local Forward = Zone.Frame.LookVector
	local HalfX, HalfZ = Zone.HalfSize.X, Zone.HalfSize.Z
	local Radius = Config.DeactivationRadius
	local Extents = Vector3.new(
		math.abs(Right.X) * HalfX + math.abs(Forward.X) * HalfZ + Radius,
		0,
		math.abs(Right.Z) * HalfX + math.abs(Forward.Z) * HalfZ + Radius
	)
	local MinX, MinZ = AnimalZones.Cell(Zone.Frame.Position - Extents)
	local MaxX, MaxZ = AnimalZones.Cell(Zone.Frame.Position + Extents)
	local Cells = {}
	for X = MinX, MaxX do
		for Z = MinZ, MaxZ do
			table.insert(Cells, AnimalZones.CellKey(X, Z))
		end
	end

	return Cells
end

function AnimalZones.NearestPoint(Zone: Zone, Point: Vector3): Vector3
	local Local = Zone.Frame:PointToObjectSpace(Point)
	return Zone.Frame:PointToWorldSpace(Vector3.new(
		math.clamp(Local.X, -Zone.HalfSize.X, Zone.HalfSize.X),
		Local.Y,
		math.clamp(Local.Z, -Zone.HalfSize.Z, Zone.HalfSize.Z)
	))
end

function AnimalZones.Distance(Zone: Zone, Point: Vector3): number
	return (Point - AnimalZones.NearestPoint(Zone, Point)).Magnitude
end

function AnimalZones.ActivationDistance(Zone: Zone, Point: Vector3): number
	local Horizontal = AnimalZones.Distance(Zone, Point)
	local Vertical = math.max(0, math.abs(Zone.Frame.Y - Point.Y) - Zone.HalfSize.Y)
	return math.sqrt(Horizontal * Horizontal + Vertical * Vertical)
end

function AnimalZones.Limit(Zone: Zone, Point: Vector3, Margin: number): Vector3
	local Edge = AnimalZones.NearestPoint(Zone, Point)
	local Delta = Point - Edge
	return if Delta.Magnitude > Margin then Edge + Delta.Unit * Margin else Point
end

function AnimalZones.RandomPoint(Zone: Zone, Randomizer: Random): Vector3
	return Zone.Frame:PointToWorldSpace(Vector3.new(
		Randomizer:NextNumber(-Zone.HalfSize.X, Zone.HalfSize.X),
		0,
		Randomizer:NextNumber(-Zone.HalfSize.Z, Zone.HalfSize.Z)
	))
end

function AnimalZones.ChooseGroup(Zone: Zone, Randomizer: Random): Group
	local Total = 0
	for _, Entry in Zone.Profile do
		Total += Entry.Weight
	end

	local Remaining = Randomizer:NextNumber(0, Total)
	local Selected = Zone.Profile[#Zone.Profile]
	for _, Entry in Zone.Profile do
		Remaining -= Entry.Weight
		if Remaining <= 0 then
			Selected = Entry
			break
		end
	end

	return {
		Species = Selected.Species,
		Remaining = math.min(Zone.MaxAlive - Zone.Count, Randomizer:NextInteger(Selected.MinGroup, Selected.MaxGroup)),
		Anchor = nil,
		Attempts = 0,
	}
end

return AnimalZones
