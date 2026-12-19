-- Takes the bones out of SmartBone meshes the camera cannot see: off screen, behind terrain or buildings, or past
-- the simulation range. A skinned mesh costs frames even when its bones stand still; without bones the engine
-- draws it like any other part, so it is also skipped off screen or behind the scenery, which skinned meshes are
-- not. The simulation waits while the bones are out and carries on from where they are once they are back, as soon
-- as the mesh comes into sight.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Visibility = require(ReplicatedStorage.Shared.Utils.Visibility)
local VisibilityScanner = require(ReplicatedStorage.Shared.Utils.VisibilityScanner)

local Culling = {}

-- Meshes whose bones are taken out or put back per frame, so turning the camera does not hitch
local CHANGES_PER_STEP = 16
-- Seconds a mesh must stay out of sight before its bones are taken out
local HIDE_DELAY = 1
-- How far cloth and hair can swing past their part
local SWING_MARGIN = 2
-- Rays aim at a 3x3 grid over the mesh's two longest sides, reaching this far towards its edges
local SAMPLE_SPREAD = 0.8

export type Chain = { Bone: Bone, Parent: Instance }

export type Culler = {
	Add: (Object: BasePart) -> (),
	Remove: (Object: BasePart) -> (),
	Destroy: () -> (),
}

-- True when every top bone of the object is one SmartBone simulates, as with loose cloth and hair. A rig whose
-- skeleton is also animated by other code, like a horse whose mane is a SmartBone chain under its spine, keeps its
-- bones: taking them out would take the whole skeleton with them.
function Culling.CanDetach(Object: BasePart): boolean
	local Roots: { [string]: true } = {}
	for Name in string.gmatch(tostring(Object:GetAttribute("Roots") or ""), "[^,%s]+") do
		Roots[Name] = true
	end

	local Found = false
	for _, Bone in Object:QueryDescendants("Bone") do
		if not (Bone.Parent :: Instance):IsA("Bone") then
			if not Roots[Bone.Name] then
				return false
			end
			Found = true
		end
	end

	return Found
end

-- Takes out the top bone of every chain of the object; the rest of each chain goes with it
function Culling.DetachBones(Object: BasePart): { Chain }
	local Chains: { Chain } = {}

	for _, Bone in Object:QueryDescendants("Bone") do
		local Parent = Bone.Parent :: Instance
		if not Parent:IsA("Bone") then
			table.insert(Chains, { Bone = Bone :: Bone, Parent = Parent })
		end
	end

	for _, Chain in Chains do
		Chain.Bone.Parent = nil
	end

	return Chains
end

-- Puts back the chains DetachBones took out
function Culling.AttachBones(Chains: { Chain })
	for _, Chain in Chains do
		-- Nothing to put back into an object that was destroyed or streamed out
		if Chain.Parent:IsDescendantOf(game) then
			Chain.Bone.Parent = Chain.Parent
		end
	end
end

-- A 3x3 grid over the object's two longest sides, centre first
local function GetSamplePoints(Object: BasePart): { Vector3 }
	local Frame = Object.CFrame
	local Half = Object.Size * 0.5 * SAMPLE_SPREAD
	local Axes = {
		Vector3.new(Half.X, 0, 0),
		Vector3.new(0, Half.Y, 0),
		Vector3.new(0, 0, Half.Z),
	}
	table.sort(Axes, function(A: Vector3, B: Vector3): boolean
		return A.Magnitude > B.Magnitude
	end)

	local Points = {}
	for _, First in { 0, -1, 1 } do
		for _, Second in { 0, -1, 1 } do
			table.insert(Points, Frame:PointToWorldSpace(Axes[1] * First + Axes[2] * Second))
		end
	end

	return Points
end

local function IsObjectVisible(Object: BasePart, Camera: Camera, MaxDistance: number, Params: RaycastParams): boolean
	local Eye = Camera.CFrame.Position
	if (Object.Position - Eye).Magnitude > MaxDistance + Object.Size.Magnitude then
		return false
	end

	local Half = Object.Size * 0.5 + Vector3.one * SWING_MARGIN
	if not Visibility.IsBoxInView(Camera, Object.CFrame, -Half, Half) then
		return false
	end

	local Excluded: { Instance } = { Object }
	local Character = Players.LocalPlayer.Character
	if Character then
		table.insert(Excluded, Character)
	end

	for _, Point in GetSamplePoints(Object) do
		if Visibility.IsUnobstructed(Eye, Point, Params, Excluded) then
			return true
		end
	end

	return false
end

--- Takes the bones out of the objects given to Add while the camera cannot see them, and puts them back when it
--- can. Objects whose bones cannot come out (see CanDetach) are left alone. Meshes count as seen when added. MaxDistance is how far from the camera a mesh is still simulated.
function Culling.new(MaxDistance: number): Culler
	local Chains: { [BasePart]: { Chain } } = {}

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.IgnoreWater = true

	local Scanner = VisibilityScanner.new({
		IsVisible = function(Object: BasePart, Camera: Camera): boolean
			return IsObjectVisible(Object, Camera, MaxDistance, Params)
		end,
		GetPosition = function(Object: BasePart): Vector3
			return Object.Position
		end,
		OnHidden = function(Object: BasePart)
			Chains[Object] = Culling.DetachBones(Object)
		end,
		OnShown = function(Object: BasePart)
			local Removed = Chains[Object]
			if Removed then
				Chains[Object] = nil
				Culling.AttachBones(Removed)
			end
		end,
		HideDelay = HIDE_DELAY,
		ChangesPerStep = CHANGES_PER_STEP,
	})

	local function Add(Object: BasePart)
		if Culling.CanDetach(Object) then
			Scanner.Add(Object)
		end
	end

	return { Add = Add, Remove = Scanner.Remove, Destroy = Scanner.Destroy }
end

return Culling
