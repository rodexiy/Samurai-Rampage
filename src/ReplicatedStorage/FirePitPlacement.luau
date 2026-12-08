local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FirePitPlacement = {
	ItemName = "Fire Pit",
	RecipeType = "FirePit",
	Tag = "FirePit",
	UseDistance = 12,
}

local PLACE_DISTANCE = 9
local MAX_GROUND_DROP = 9
local MIN_GROUND_NORMAL_Y = math.cos(math.rad(30))
local GROUND_CLEARANCE = 0.15
local SUPPORT_HEIGHT = 1.25

type Query = { Ray: RaycastParams, Overlap: OverlapParams }
type Footprint = { GroundY: number, Center: Vector3, Size: Vector3, SupportOffsets: { Vector3 } }
local CachedFootprint: Footprint?
local PlacementProbe: Part?

function FirePitPlacement.GetTemplate(): Model
	return ReplicatedStorage.Assets.Models:WaitForChild(FirePitPlacement.ItemName) :: Model
end

function FirePitPlacement.ClonePreview(): Model
	local Preview = FirePitPlacement.GetTemplate():Clone()
	for _, Child in Preview:GetChildren() do
		if Child.Name ~= "Rocks" and Child.Name ~= "Logs" then
			Child:Destroy()
		end
	end

	return Preview
end

local function GetFootprint(): Footprint
	if CachedFootprint then
		return CachedFootprint
	end

	local Template = FirePitPlacement.GetTemplate()
	local Ash = Template.Ash:FindFirstChildWhichIsA("BasePart") :: BasePart
	local GroundY = Template:GetPivot():PointToObjectSpace(Ash.CFrame * Vector3.new(0, Ash.Size.Y / 2, 0)).Y
	local Preview = FirePitPlacement.ClonePreview()
	Preview:PivotTo(CFrame.identity)
	local Bounds, Size = Preview:GetBoundingBox()
	Preview:Destroy()

	local Center = Vector3.new(Bounds.X, 0, Bounds.Z)
	local Width, Depth = Size.X * 0.38, Size.Z * 0.38
	local Height = Bounds.Y + Size.Y / 2 - GroundY
	CachedFootprint = {
		GroundY = GroundY,
		Center = Center,
		Size = Vector3.new(Size.X, Height, Size.Z),
		SupportOffsets = {
			Center + Vector3.new(-Width, 0, 0),
			Center + Vector3.new(Width, 0, 0),
			Center + Vector3.new(0, 0, -Depth),
			Center + Vector3.new(0, 0, Depth),
		},
	}
	return CachedFootprint
end

function FirePitPlacement.CreateQuery(Character: Model, PreviousFirePit: Model?): Query
	local Excluded: { Instance } = { Character }
	if PreviousFirePit then
		table.insert(Excluded, PreviousFirePit)
	end

	local Ray = RaycastParams.new()
	Ray.FilterType = Enum.RaycastFilterType.Exclude
	Ray.FilterDescendantsInstances = Excluded
	Ray.RespectCanCollide = true

	local Overlap = OverlapParams.new()
	Overlap.FilterType = Enum.RaycastFilterType.Exclude
	Overlap.FilterDescendantsInstances = Excluded
	Overlap.RespectCanCollide = true
	Overlap.MaxParts = 1

	return { Ray = Ray, Overlap = Overlap }
end

local function IsGround(Hit: RaycastResult?): boolean
	return Hit ~= nil and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y >= MIN_GROUND_NORMAL_Y
		and Hit.Instance:FindFirstAncestor(FirePitPlacement.ItemName) == nil
end

local function HasBlockingOverlap(Box: CFrame, Size: Vector3, Params: OverlapParams): boolean
	if #workspace:GetPartBoundsInBox(Box, Size, Params) == 0 then
		return false
	end

	local Probe = PlacementProbe
	if not Probe then
		Probe = Instance.new("Part")
		Probe.Name = "FirePitPlacementProbe"
		Probe.Anchored = true
		Probe.Transparency = 1
		Probe.CanCollide = false
		Probe.CanTouch = false
		Probe.CanQuery = false
		Probe.CastShadow = false
		PlacementProbe = Probe
	end

	-- Trunk meshes can have wide bounds that cover empty space near their roots.
	Probe.Size = Size
	Probe.CFrame = Box
	Probe.Parent = workspace
	local IsBlocked = #workspace:GetPartsInPart(Probe, Params) > 0
	Probe.Parent = nil
	return IsBlocked
end

function FirePitPlacement.Resolve(Root: CFrame, Query: Query): (CFrame, boolean)
	local Footprint = GetFootprint()
	local Look = Root.LookVector
	local FlatLook = Vector3.new(Look.X, 0, Look.Z)
	local Forward = if FlatLook.Magnitude > 0.001 then FlatLook.Unit else -Vector3.zAxis
	local Ahead = Forward * PLACE_DISTANCE
	local Origin = Root.Position + Ahead + Vector3.yAxis
	local Ground = workspace:Raycast(Origin, -Vector3.yAxis * (MAX_GROUND_DROP + 1), Query.Ray)
	local Surface = if Ground then Ground.Position else Root.Position + Ahead - Vector3.yAxis * 3
	local Normal = if Ground and IsGround(Ground) then Ground.Normal else Vector3.yAxis
	local Tangent = (Forward - Normal * Forward:Dot(Normal)).Unit
	local Aligned = CFrame.lookAt(Surface, Surface + Tangent, Normal)
	local Pivot = Aligned * CFrame.new(0, -Footprint.GroundY + 0.4, 0)

	if not IsGround(Ground) or workspace:Raycast(Root.Position, Ahead, Query.Ray) then
		return Pivot, false
	end

	local Box = Aligned * CFrame.new(Footprint.Center + Vector3.yAxis * (Footprint.Size.Y / 2 + GROUND_CLEARANCE))
	if HasBlockingOverlap(Box, Footprint.Size, Query.Overlap) then
		return Pivot, false
	end

	for _, Offset in Footprint.SupportOffsets do
		local Expected = Aligned * Offset
		local Support = workspace:Raycast(
			Expected + Vector3.yAxis * SUPPORT_HEIGHT,
			-Vector3.yAxis * (SUPPORT_HEIGHT * 2),
			Query.Ray
		)
		if not IsGround(Support) then
			return Pivot, false
		end
	end

	return Pivot, true
end

return FirePitPlacement
