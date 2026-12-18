-- Camera visibility tests shared by the client culling: the ocean tiles and the SmartBone meshes.
local Visibility = {}

-- Transparent parts skipped before a ray gives up and counts the target as seen
local MAX_SKIPPED_HITS = 4

local function GetViewSlopes(Camera: Camera): (number, number)
	local Vertical = math.tan(math.rad(Camera.FieldOfView) / 2)
	local Horizontal = Vertical * Camera.ViewportSize.X / math.max(Camera.ViewportSize.Y, 1)
	return Horizontal, Vertical
end

-- True when the point is on screen
function Visibility.IsPointInView(Camera: Camera, Point: Vector3): boolean
	local Horizontal, Vertical = GetViewSlopes(Camera)
	local Local = Camera.CFrame:PointToObjectSpace(Point)
	local Depth = -Local.Z

	return Depth > 0 and math.abs(Local.X) <= Depth * Horizontal and math.abs(Local.Y) <= Depth * Vertical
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
