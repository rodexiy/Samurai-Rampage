-- Camera visibility tests shared by the client culling: the ocean tiles and the SmartBone meshes.
local Visibility = {}

-- Transparent parts skipped before a ray gives up and counts the target as seen
local MAX_SKIPPED_HITS = 4

local function GetViewSlopes(Camera: Camera): (number, number)
	local Vertical = math.tan(math.rad(Camera.FieldOfView) / 2)
	local Horizontal = Vertical * Camera.ViewportSize.X / math.max(Camera.ViewportSize.Y, 1)
	return Horizontal, Vertical
end

-- The part of a flat convex polygon (world points, in order) that the camera can see, empty when none of it is on
-- screen. SlopeScale widens the view in proportion to the distance, Padding moves its sides out by that many studs.
function Visibility.ClipPolygonToView(Camera: Camera, Polygon: { Vector3 }, SlopeScale: number, Padding: number): { Vector3 }
	local Horizontal, Vertical = GetViewSlopes(Camera)
	Horizontal *= SlopeScale
	Vertical *= SlopeScale

	local View = Camera.CFrame
	local Points: { Vector3 } = {}
	for Index, Point in Polygon do
		Points[Index] = View:PointToObjectSpace(Point)
	end

	-- Inward normals of the sides of the view, which all pass through the camera
	local Normals = {
		Vector3.new(1, 0, -Horizontal).Unit,
		Vector3.new(-1, 0, -Horizontal).Unit,
		Vector3.new(0, 1, -Vertical).Unit,
		Vector3.new(0, -1, -Vertical).Unit,
	}

	for _, Normal in Normals do
		local Clipped: { Vector3 } = {}
		for Index, Point in Points do
			local Next = Points[Index % #Points + 1]
			local Distance = Normal:Dot(Point) + Padding
			local NextDistance = Normal:Dot(Next) + Padding

			if Distance >= 0 then
				table.insert(Clipped, Point)
			end
			if (Distance >= 0) ~= (NextDistance >= 0) then
				table.insert(Clipped, Point:Lerp(Next, Distance / (Distance - NextDistance)))
			end
		end
		Points = Clipped
	end

	for Index, Point in Points do
		Points[Index] = View:PointToWorldSpace(Point)
	end

	return Points
end

-- True unless the box (corners in Frame's space) lies wholly outside one side of the camera's view
function Visibility.IsBoxInView(Camera: Camera, Frame: CFrame, Min: Vector3, Max: Vector3): boolean
	local Horizontal, Vertical = GetViewSlopes(Camera)
	local View = Camera.CFrame
	local Behind, Left, Right, Below, Above = 0, 0, 0, 0, 0

	for _, X in { Min.X, Max.X } do
		for _, Y in { Min.Y, Max.Y } do
			for _, Z in { Min.Z, Max.Z } do
				local Local = View:PointToObjectSpace(Frame:PointToWorldSpace(Vector3.new(X, Y, Z)))
				local Depth = -Local.Z
				Behind += if Depth <= 0 then 1 else 0
				Left += if Local.X < -Depth * Horizontal then 1 else 0
				Right += if Local.X > Depth * Horizontal then 1 else 0
				Below += if Local.Y < -Depth * Vertical then 1 else 0
				Above += if Local.Y > Depth * Vertical then 1 else 0
			end
		end
	end

	return Behind < 8 and Left < 8 and Right < 8 and Below < 8 and Above < 8
end

-- The first opaque thing between Origin and Target, or nil when there is none. Glass and invisible volumes are
-- looked through.
function Visibility.GetBlockingHit(Origin: Vector3, Target: Vector3, Params: RaycastParams, Excluded: { Instance }): RaycastResult?
	local Direction = Target - Origin
	if Direction.Magnitude < 1 then
		return nil
	end

	Params.FilterDescendantsInstances = Excluded
	local Skipped: { Instance }?

	for _ = 1, MAX_SKIPPED_HITS do
		local Hit = workspace:Raycast(Origin, Direction, Params)
		if not Hit then
			return nil
		end
		if not Hit.Instance:IsA("BasePart") or Hit.Instance.Transparency == 0 then
			return Hit
		end

		Skipped = Skipped or table.clone(Excluded)
		table.insert(Skipped, Hit.Instance)
		Params.FilterDescendantsInstances = Skipped
	end

	return nil
end

-- True when nothing opaque stands between Origin and Target
function Visibility.IsUnobstructed(Origin: Vector3, Target: Vector3, Params: RaycastParams, Excluded: { Instance }): boolean
	return Visibility.GetBlockingHit(Origin, Target, Params, Excluded) == nil
end

return Visibility
