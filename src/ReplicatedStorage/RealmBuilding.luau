local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local RealmBuilding = {
	-- Snap sizes in studs; 0 disables the grid. Rotation steps stay multiples of RotationStep.
	GridSizes = { 1, 2, 4 },
	RotationStep = 15,
	RotationSteps = { 15, 45, 90 },
	-- Uniform scale factor relative to the catalog asset; it does not change resource costs.
	ScaleMin = 0.5,
	ScaleMax = 2,
	ScaleStep = 0.1,
	MaxObjects = 1000,
	SpawnPlacementId = "RealmSpawn",
	BlockedStates = {
		"Died", "Downed", "Ragdoll", "InCombat", "RealmTeleporting", "InWisdomWorld",
		"Mounted", "InHorse", "Climbing", "WallRunning", "Vaulting", "Meditating",
		"Attack", "Attacking", "Blocking", "BowDrawing", "SkillLockMovement", "SkillState", "InWater",
	},
}

export type AssetKey = { Tab: string, Category: string, Name: string }
export type CollisionShape = { Part: BasePart, Offset: CFrame, Size: Vector3 }
export type Bounds = { Offset: CFrame, Size: Vector3, Shapes: { CollisionShape } }

local CollisionProbes: { [BasePart]: BasePart } = setmetatable({}, { __mode = "k" })

local DecorationAliases = {
	["Utility/Workstations/Drying Rack"] = true,
	["Utility/Workstations/Drying Rack 2"] = true,
	["Utility/Workstations/Drying Rack 3"] = true,
	["Utility/Water/Well"] = true,
	["Utility/Storage/Wood Crate"] = true,
}

function RealmBuilding.GetStructures(Realm: Instance): Instance?
	return Realm:FindFirstChild("Structures") or Realm:FindFirstChild("Structure")
end

function RealmBuilding.GetSpawn(Realm: Model): PVInstance?
	local Structures = RealmBuilding.GetStructures(Realm)
	local Spawn = Structures and Structures:FindFirstChild("Spawn")
	return if Spawn and (Spawn:IsA("Model") or Spawn:IsA("BasePart")) then Spawn else nil
end

function RealmBuilding.GetSpawnArrival(Frame: CFrame): CFrame
	return Frame * CFrame.new(0, -2, 0)
end

function RealmBuilding.IsEditableObject(Realm: Model, Object: PVInstance, OwnerId: number): boolean
	local Id = Object:GetAttribute("PlacementId")
	if typeof(Id) ~= "string" or Id == RealmBuilding.SpawnPlacementId or Object:GetAttribute("RealmId") ~= OwnerId then
		return false
	end

	local Objects = Realm:FindFirstChild("PlacedObjects")
	return Objects ~= nil and Object.Parent == Objects
end

function RealmBuilding.Clone(Object: PVInstance): (PVInstance, () -> ())
	local Marker = "RealmClone_" .. string.gsub(HttpService:GenerateGUID(false), "-", "")
	local Tagged: { { Object: Instance, Tags: { string } } } = {}
	local Instances = Object:QueryDescendants("Instance")
	table.insert(Instances, Object)
	for _, Instance in Instances do
		local Tags = {}
		for _, Tag in { "WindShake", "SmartBone" } do
			if CollectionService:HasTag(Instance, Tag) then
				table.insert(Tags, Tag)
				CollectionService:RemoveTag(Instance, Tag)
			end
		end
		if #Tags > 0 then
			table.insert(Tagged, { Object = Instance, Tags = Tags })
			Instance:SetAttribute(Marker, #Tagged)
		end
	end

	local Success, Copy = pcall(function(): PVInstance?
		return Object:Clone()
	end)
	for _, Entry in Tagged do
		Entry.Object:SetAttribute(Marker, nil)
		for _, Tag in Entry.Tags do
			CollectionService:AddTag(Entry.Object, Tag)
		end
	end
	assert(Success and Copy, "Unable to clone realm asset: " .. Object.Name)

	local Restore: { { Object: Instance, Tags: { string } } } = {}
	local ClonedInstances = Copy:QueryDescendants("Instance")
	table.insert(ClonedInstances, Copy)
	for _, Instance in ClonedInstances do
		local Id = Instance:GetAttribute(Marker)
		if Id then
			Instance:SetAttribute(Marker, nil)
			table.insert(Restore, { Object = Instance, Tags = Tagged[Id].Tags })
		end
	end
	local Restored = false
	local function RestoreTags()
		if Restored then
			return
		end
		Restored = true
		for _, Entry in Restore do
			if Entry.Object == Copy or Entry.Object:IsDescendantOf(Copy) then
				for _, Tag in Entry.Tags do
					CollectionService:AddTag(Entry.Object, Tag)
				end
			end
		end
	end

	return Copy, RestoreTags
end

function RealmBuilding.GetRoot(): Folder?
	return ReplicatedStorage.Assets:FindFirstChild("RealmAssets") :: Folder?
end

function RealmBuilding.Resolve(Key: AssetKey): PVInstance?
	if typeof(Key) ~= "table" or (Key.Tab ~= "Decorations" and Key.Tab ~= "Utility")
		or typeof(Key.Category) ~= "string" or typeof(Key.Name) ~= "string" then
		return nil
	end

	local Root = RealmBuilding.GetRoot()
	local Tab = Root and Root:FindFirstChild(Key.Tab)
	local Category = Tab and Tab:FindFirstChild(Key.Category)
	local Asset = Category and Category:FindFirstChild(Key.Name)
	-- Keep previously saved placements valid after moving these props into Decorations.
	if not Asset and Root and DecorationAliases[Key.Tab .. "/" .. Key.Category .. "/" .. Key.Name] then
		local Decorations = Root:FindFirstChild("Decorations")
		local Props = Decorations and Decorations:FindFirstChild("Props")
		Asset = Props and Props:FindFirstChild(Key.Name)
	end

	return if Asset and (Asset:IsA("Model") or Asset:IsA("BasePart")) then Asset else nil
end

-- Placed objects keep their catalog key so the client can place another copy.
function RealmBuilding.SetAssetKey(Object: Instance, Key: AssetKey)
	Object:SetAttribute("AssetTab", Key.Tab)
	Object:SetAttribute("AssetCategory", Key.Category)
	Object:SetAttribute("AssetName", Key.Name)
end

function RealmBuilding.GetAssetKey(Object: Instance): AssetKey?
	local Key = {
		Tab = Object:GetAttribute("AssetTab"),
		Category = Object:GetAttribute("AssetCategory"),
		Name = Object:GetAttribute("AssetName"),
	}

	return if RealmBuilding.Resolve(Key :: any) then Key :: any else nil
end

function RealmBuilding.CanScale(Object: Instance): boolean
	return Object:IsA("Model")
end

function RealmBuilding.SnapScale(Value: number): number
	local Step = RealmBuilding.ScaleStep
	local Snapped = math.round(Value / Step) * Step

	return math.clamp(math.round(Snapped * 1000) / 1000, RealmBuilding.ScaleMin, RealmBuilding.ScaleMax)
end

function RealmBuilding.IsScale(Value: any): boolean
	return typeof(Value) == "number" and RealmBuilding.IsFinite(Value)
		and Value >= RealmBuilding.ScaleMin - 0.0001 and Value <= RealmBuilding.ScaleMax + 0.0001
		and math.abs(RealmBuilding.SnapScale(Value) - Value) < 0.0001
end

-- Current factor relative to the catalog asset; objects without the attribute keep their original size.
function RealmBuilding.GetScale(Object: Instance): number
	local Value = Object:GetAttribute("PlacementScale")

	return if RealmBuilding.IsScale(Value) then Value else 1
end

-- Model:ScaleTo scales about the pivot, so the pivot stays where it is.
function RealmBuilding.SetScale(Object: PVInstance, Factor: number)
	local Current = RealmBuilding.GetScale(Object)
	if Object:IsA("Model") and math.abs(Factor - Current) > 0.0001 then
		Object:ScaleTo(Object:GetScale() / Current * Factor)
	end
	Object:SetAttribute("PlacementScale", if math.abs(Factor - 1) > 0.0001 then Factor else nil)
end

function RealmBuilding.ScaleBounds(Bounds: Bounds, Ratio: number): Bounds
	if math.abs(Ratio - 1) < 0.0001 then
		return Bounds
	end
	local Shapes: { CollisionShape } = {}
	for _, Shape in Bounds.Shapes do
		table.insert(Shapes, {
			Part = Shape.Part,
			Offset = Shape.Offset.Rotation + Shape.Offset.Position * Ratio,
			Size = Shape.Size * Ratio,
		})
	end

	return { Offset = Bounds.Offset.Rotation + Bounds.Offset.Position * Ratio, Size = Bounds.Size * Ratio, Shapes = Shapes }
end

function RealmBuilding.GetParts(Object: PVInstance): { BasePart }
	local Parts = Object:QueryDescendants("BasePart") :: { BasePart }
	if Object:IsA("BasePart") then
		table.insert(Parts, Object)
	end

	return Parts
end

function RealmBuilding.GetBounds(Object: PVInstance): Bounds
	local Parts = RealmBuilding.GetParts(Object)
	local Pivot = Object:GetPivot()
	local Visible = {}
	local Solid = {}
	for _, Part in Parts do
		if Part.Transparency < 1 or Part.CanCollide then
			table.insert(Visible, Part)
		end
		if Part.CanCollide then
			table.insert(Solid, Part)
		end
	end
	local Shapes: { CollisionShape } = {}
	-- Physical parts define mixed models; fully decorative props still block overlap.
	for _, Part in if #Solid > 0 then Solid else Visible do
		table.insert(Shapes, { Part = Part, Offset = Pivot:ToObjectSpace(Part.CFrame), Size = Part.Size })
	end

	if #Visible > 0 and #Visible < #Parts then
		local Low, High = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, Part in Visible do
			local Local = Pivot:ToObjectSpace(Part.CFrame)
			local Half = Part.Size / 2
			for X = -1, 1, 2 do
				for Y = -1, 1, 2 do
					for Z = -1, 1, 2 do
						local Point = Local:PointToWorldSpace(Half * Vector3.new(X, Y, Z))
						Low, High = Low:Min(Point), High:Max(Point)
					end
				end
			end
		end

		return { Offset = CFrame.new((Low + High) / 2), Size = High - Low, Shapes = Shapes }
	end

	local Frame, Size
	if Object:IsA("Model") then
		Frame, Size = Object:GetBoundingBox()
	else
		local Part = Object :: BasePart
		Frame, Size = Part.CFrame, Part.Size
	end

	return { Offset = Pivot:ToObjectSpace(Frame), Size = Size, Shapes = Shapes }
end

function RealmBuilding.IsFinite(Value: number): boolean
	return Value == Value and math.abs(Value) < 10000000
end

function RealmBuilding.IsVector(Value: any): boolean
	return typeof(Value) == "Vector3" and RealmBuilding.IsFinite(Value.X)
		and RealmBuilding.IsFinite(Value.Y) and RealmBuilding.IsFinite(Value.Z)
end

function RealmBuilding.IsRotation(Value: any): boolean
	if typeof(Value) == "CFrame" then
		for _, Component in { Value:GetComponents() } do
			if not RealmBuilding.IsFinite(Component) then
				return false
			end
		end

		local X, Y, Z = Value.RightVector, Value.UpVector, -Value.LookVector

		return Value.Position.Magnitude < 0.0001
			and math.abs(X.Magnitude - 1) < 0.0001 and math.abs(Y.Magnitude - 1) < 0.0001
			and math.abs(Z.Magnitude - 1) < 0.0001 and math.abs(X:Dot(Y)) < 0.0001
			and (X:Cross(Y) - Z).Magnitude < 0.0001
	end

	return RealmBuilding.IsVector(Value) and Value.X % RealmBuilding.RotationStep == 0
		and Value.Y % RealmBuilding.RotationStep == 0 and Value.Z % RealmBuilding.RotationStep == 0
end

function RealmBuilding.GetTransform(Origin: CFrame, Position: Vector3, Rotation: Vector3 | CFrame): CFrame
	local Offset = if typeof(Rotation) == "CFrame" then Rotation.Rotation
		else CFrame.Angles(math.rad(Rotation.X), math.rad(Rotation.Y), math.rad(Rotation.Z))

	return CFrame.new(Position) * Origin.Rotation * Offset
end

function RealmBuilding.GetTransformAxes(Origin: CFrame, Rotation: Vector3 | CFrame): { Vector3 }
	local Frame = RealmBuilding.GetTransform(Origin, Vector3.zero, Rotation)

	return { Frame.RightVector, Frame.UpVector, -Frame.LookVector }
end

function RealmBuilding.IsInside(Realm: Model, Frame: CFrame, Size: Vector3): boolean
	local Center, Extent = Realm:GetAttribute("TerrainCenter"), Realm:GetAttribute("TerrainSize")
	if typeof(Center) ~= "Vector3" or typeof(Extent) ~= "Vector3" then
		return false
	end

	for X = -1, 1, 2 do
		for Y = -1, 1, 2 do
			for Z = -1, 1, 2 do
				local Point = Frame:PointToWorldSpace(Size * Vector3.new(X, Y, Z) / 2) - Center
				if math.abs(Point.X) > Extent.X / 2 or math.abs(Point.Z) > Extent.Z / 2
					or math.abs(Point.Y) > Extent.Y / 2 + 128 then
					return false
				end
			end
		end
	end

	return true
end

function RealmBuilding.GetTerrainTop(Realm: Model): number?
	local Center, Size = Realm:GetAttribute("TerrainCenter"), Realm:GetAttribute("TerrainSize")
	if typeof(Center) == "Vector3" and typeof(Size) == "Vector3" then
		return Center.Y + Size.Y / 2 + 130
	end
	return nil
end

function RealmBuilding.IsTerrainClear(Realm: Model, Frame: CFrame, Size: Vector3): boolean
	local Top = RealmBuilding.GetTerrainTop(Realm)
	if not Top then
		return false
	end
	local Half = Size / 2
	local Height = math.abs(Frame.RightVector.Y) * Half.X + math.abs(Frame.UpVector.Y) * Half.Y
		+ math.abs(Frame.LookVector.Y) * Half.Z
	local Distance = Top + Height - Frame.Position.Y
	if Distance <= 0 then
		return true
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Include
	Params.FilterDescendantsInstances = { workspace.Terrain }
	-- Sweep from above the realm so even a box entirely buried in terrain is detected.
	local Hit = workspace:Blockcast(Frame + Vector3.yAxis * Distance, Size, -Vector3.yAxis * Distance, Params)
	return Hit == nil or Hit.Distance >= Distance - 0.15
end

function RealmBuilding.CanUseSurface(Realm: Model, Hit: RaycastResult, Asset: PVInstance): boolean
	local Wall = Asset:GetAttribute("PlacementType") == "Wall"
	if (Wall and math.abs(Hit.Normal.Y) > 0.2) or (not Wall and Hit.Normal.Y < 0.7) then
		return false
	end

	if Hit.Instance == workspace.Terrain then
		return not Wall and Hit.Material ~= Enum.Material.Water
	end
	if not Hit.Instance:IsDescendantOf(Realm) then
		return false
	end

	local Players = Realm:FindFirstChild("Players")
	if Players and Hit.Instance:IsDescendantOf(Players) then
		return false
	end

	local Objects = Realm:FindFirstChild("PlacedObjects")
	local Current: Instance? = Hit.Instance
	while Current and Current ~= Realm do
		if Current:GetAttribute("PlacementSurface") == (if Wall then "Wall" else "Floor") then
			return true
		end
		if Objects and Current.Parent == Objects then
			return Current:GetAttribute(if Wall then "SupportsWallPlacement" else "SupportsPlacement") == true
		end
		Current = Current.Parent
	end

	return true
end

function RealmBuilding.IsGridSize(Value: any): boolean
	return Value == 0 or table.find(RealmBuilding.GridSizes, Value) ~= nil
end

function RealmBuilding.IsWall(Asset: Instance): boolean
	return Asset:GetAttribute("PlacementType") == "Wall"
end

function RealmBuilding.GetSurfaceNormal(Asset: Instance, Hit: RaycastResult): Vector3
	return if RealmBuilding.IsWall(Asset) then Hit.Normal else Vector3.yAxis
end

-- Plane through Point whose local X and Y axes are the grid axes, aligned to the realm origin.
function RealmBuilding.GetGridPlane(Normal: Vector3, Point: Vector3, Origin: Vector3): CFrame
	local PlaneOrigin = Origin + Normal * (Point - Origin):Dot(Normal)
	if math.abs(Normal.Y) > 0.99 then
		return CFrame.fromMatrix(PlaneOrigin, Vector3.xAxis, -Vector3.zAxis)
	end

	return CFrame.lookAt(PlaneOrigin, PlaneOrigin + Normal)
end

function RealmBuilding.SnapToGrid(Plane: CFrame, Point: Vector3, Grid: number): Vector3
	local Local = Plane:PointToObjectSpace(Point)
	local Snapped = Vector3.new(math.round(Local.X / Grid) * Grid, math.round(Local.Y / Grid) * Grid, Local.Z)

	return Plane:PointToWorldSpace(Snapped)
end

function RealmBuilding.GetPlacement(Asset: PVInstance, Bounds: Bounds, Hit: RaycastResult, Angle: number,
	Origin: Vector3, Orientation: CFrame?, Grid: number?): CFrame
	local Wall = RealmBuilding.IsWall(Asset)
	local Normal = RealmBuilding.GetSurfaceNormal(Asset, Hit)
	local Rotation: CFrame
	if Orientation then
		Rotation = CFrame.fromAxisAngle(Normal, math.rad(if Wall then Angle else -Angle)) * Orientation
	else
		Rotation = if Wall then CFrame.lookAt(Vector3.zero, Normal) * CFrame.Angles(0, 0, -math.rad(Angle))
			else CFrame.Angles(0, -math.rad(Angle), 0)
	end

	local Point = Hit.Position
	if Grid and Grid > 0 then
		Point = RealmBuilding.SnapToGrid(RealmBuilding.GetGridPlane(Normal, Point, Origin), Point, Grid)
	end

	local BoxRotation = Rotation * Bounds.Offset.Rotation
	local Half = Bounds.Size / 2
	local Radius = math.abs(Normal:Dot(BoxRotation.RightVector)) * Half.X
		+ math.abs(Normal:Dot(BoxRotation.UpVector)) * Half.Y
		+ math.abs(Normal:Dot(BoxRotation.LookVector)) * Half.Z
	local Center = Point + Normal * (Radius + 0.025)

	return CFrame.new(Center - Rotation:VectorToWorldSpace(Bounds.Offset.Position)) * Rotation
end

local function GetCollisionProbe(Source: BasePart): BasePart
	local Cached = CollisionProbes[Source]
	if Cached then
		return Cached
	end

	local Probe = Source:Clone() :: BasePart
	Probe:ClearAllChildren()
	for _, Tag in Probe:GetTags() do
		Probe:RemoveTag(Tag)
	end
	Probe.Name = "RealmCollisionProbe"
	Probe.Anchored = true
	Probe.Transparency = 1
	Probe.CanCollide, Probe.CanTouch, Probe.CanQuery = false, false, false
	Probe.CastShadow = false
	CollisionProbes[Source] = Probe
	Source.Destroying:Once(function()
		CollisionProbes[Source] = nil
		Probe:Destroy()
	end)

	return Probe
end

local function IsBlockingPart(Part: BasePart, Objects: Instance?, SolidModels: { [Instance]: boolean }): boolean
	if Part.CanCollide then
		return true
	end
	if Part.Transparency >= 1 or not Objects or not Part:IsDescendantOf(Objects) then
		return false
	end

	local Root: Instance = Part
	while Root.Parent and Root.Parent ~= Objects do
		Root = Root.Parent
	end
	local HasSolid = SolidModels[Root]
	if HasSolid == nil then
		HasSolid = Root:IsA("BasePart") and Root.CanCollide
		for _, Child in Root:QueryDescendants("BasePart") :: { BasePart } do
			if Child.CanCollide then
				HasSolid = true
				break
			end
		end
		SolidModels[Root] = HasSolid
	end

	return not HasSolid
end

function RealmBuilding.IsClear(Realm: Model, Bounds: Bounds, Frame: CFrame, Exclude: { Instance }, AllowTerrainOverlap: boolean?): boolean
	if not RealmBuilding.IsInside(Realm, Frame * Bounds.Offset, Bounds.Size) then
		return false
	end

	local Params = OverlapParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Exclude
	if AllowTerrainOverlap then
		Params:AddToFilter(workspace.Terrain)
	end
	Params.RespectCanCollide = false
	local Size = (Bounds.Size - Vector3.one * 0.08):Max(Vector3.one * 0.01)
	local Objects = Realm:FindFirstChild("PlacedObjects")
	local SolidModels: { [Instance]: boolean } = {}
	local Blockers: { Instance } = {}
	for _, Part in workspace:GetPartBoundsInBox(Frame * Bounds.Offset, Size, Params) do
		if IsBlockingPart(Part, Objects, SolidModels) then
			table.insert(Blockers, Part)
		end
	end
	if #Blockers == 0 then
		return true
	end

	-- The model box only finds candidates. Confirm overlap using each physical shape.
	Params.FilterType = Enum.RaycastFilterType.Include
	Params.FilterDescendantsInstances = Blockers
	Params.MaxParts = 1
	for _, Shape in Bounds.Shapes do
		local ShapeFrame = Frame * Shape.Offset
		local ShapeSize = (Shape.Size - Vector3.one * 0.08):Max(Vector3.one * 0.01)
		if #workspace:GetPartBoundsInBox(ShapeFrame, ShapeSize, Params) == 0 then
			continue
		end

		local Probe = GetCollisionProbe(Shape.Part)
		Probe.Size = ShapeSize
		Probe.CFrame = ShapeFrame
		Probe.Parent = workspace
		local Blocked = #workspace:GetPartsInPart(Probe, Params) > 0
		Probe.Parent = nil
		if Blocked then
			return false
		end
	end

	return true
end

function RealmBuilding.Prepare(Object: PVInstance, Preview: boolean)
	for _, Script in Object:QueryDescendants("LuaSourceContainer") do
		Script:Destroy()
	end
	for _, Part in RealmBuilding.GetParts(Object) do
		Part.Anchored = true
		if Preview then
			Part.Transparency = 1 - (1 - Part.Transparency) * 0.5
			Part.CanCollide = false
			Part.CanTouch = false
			Part.CanQuery = false
			Part.CastShadow = false
		else
			Part.CanQuery = true
		end
	end
end

return RealmBuilding
