-- Takes the bones out of SmartBone meshes the camera cannot see: off screen, behind terrain or buildings, or past
-- the simulation range. A skinned mesh costs frames even when its bones stand still; without bones the engine
-- draws it like any other part, so it is also skipped off screen or behind the scenery, which skinned meshes are
-- not. The bones go back, and the simulation starts again, as soon as the mesh comes into sight.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Visibility = require(ReplicatedStorage.Shared.Utils.Visibility)

local Culling = {}

local SCAN_INTERVAL = 0.25
-- Seconds of raycasts per frame: a scan of every mesh is spread over as many frames as it needs
local SCAN_BUDGET = 0.0005
-- Meshes whose bones are taken out or put back per frame, so turning the camera does not hitch
local CHANGES_PER_STEP = 16
-- Seconds a mesh must stay out of sight before its bones are taken out
local HIDE_DELAY = 1
-- A camera turn larger than this starts a new scan at once
local TURN_COSINE = math.cos(math.rad(12))
-- How far cloth and hair can swing past their part
local SWING_MARGIN = 2
-- Rays aim at a 3x3 grid over the mesh's two longest sides, reaching this far towards its edges
local SAMPLE_SPREAD = 0.8

export type Chain = { Bone: Bone, Parent: Instance }

type Entry = {
	Object: BasePart,
	LastSeen: number,
	Hidden: boolean,
	-- Set while the bones are out
	Chains: { Chain }?,
}

export type Culler = {
	Add: (Object: BasePart) -> (),
	Remove: (Object: BasePart) -> (),
	Destroy: () -> (),
}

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

-- Nearest the camera first: those are scanned, and change, before the others
local function SortByDistance(Entries: { Entry }, Eye: Vector3)
	table.sort(Entries, function(A: Entry, B: Entry): boolean
		return (A.Object.Position - Eye).Magnitude < (B.Object.Position - Eye).Magnitude
	end)
end

--- Watches the objects given to Add. OnHide runs just before the bones of one are taken out, OnShow just after they
--- are put back. Meshes count as seen when added. MaxDistance is how far from the camera a mesh is still simulated.
function Culling.new(MaxDistance: number, OnShow: (Object: BasePart) -> (), OnHide: (Object: BasePart) -> ()): Culler
	local Entries: { [BasePart]: Entry } = {}
	local List: { Entry } = {}
	local Changes: { Entry } = {}
	local ScanIndex = 0
	local Elapsed = 0
	local LastView: CFrame? = nil

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.IgnoreWater = true

	-- Brings the bones in line with Entry.Hidden
	local function Apply(Entry: Entry)
		if Entries[Entry.Object] ~= Entry then
			return
		end

		if Entry.Hidden and not Entry.Chains then
			OnHide(Entry.Object)
			Entry.Chains = Culling.DetachBones(Entry.Object)
		elseif not Entry.Hidden and Entry.Chains then
			Culling.AttachBones(Entry.Chains)
			Entry.Chains = nil
			OnShow(Entry.Object)
		end
	end

	local function QueueChanges(Changed: { Entry })
		local Camera = workspace.CurrentCamera
		table.move(Changed, 1, #Changed, #Changes + 1, Changes)
		SortByDistance(Changes, if Camera then Camera.CFrame.Position else Vector3.zero)
	end

	local function FinishScan()
		ScanIndex = 0

		local Now = os.clock()
		local Changed: { Entry } = {}
		for _, Entry in List do
			local Hidden = Now - Entry.LastSeen >= HIDE_DELAY
			if Hidden ~= Entry.Hidden then
				Entry.Hidden = Hidden
				table.insert(Changed, Entry)
			end
		end

		QueueChanges(Changed)
	end

	local function StepScan(Camera: Camera)
		local Start = os.clock()

		repeat
			local Entry = List[ScanIndex]
			if IsObjectVisible(Entry.Object, Camera, MaxDistance, Params) then
				Entry.LastSeen = os.clock()
			end

			ScanIndex += 1
		until ScanIndex > #List or os.clock() - Start > SCAN_BUDGET

		if ScanIndex > #List then
			FinishScan()
		end
	end

	local function StepChanges()
		for _ = 1, math.min(CHANGES_PER_STEP, #Changes) do
			Apply(table.remove(Changes, 1) :: Entry)
		end
	end

	local Connection = RunService.Heartbeat:Connect(function(DeltaTime: number)
		local Camera = workspace.CurrentCamera
		if not Camera then
			return
		end

		Elapsed += DeltaTime
		local Turned = LastView ~= nil and Camera.CFrame.LookVector:Dot(LastView.LookVector) < TURN_COSINE
		if ScanIndex == 0 and #List > 0 and (Elapsed >= SCAN_INTERVAL or Turned) then
			Elapsed = 0
			LastView = Camera.CFrame
			ScanIndex = 1
			SortByDistance(List, Camera.CFrame.Position)
		end

		if ScanIndex > 0 then
			debug.profilebegin("SmartBone::Culling")
			StepScan(Camera)
			debug.profileend()
		end
		if #Changes > 0 then
			StepChanges()
		end
	end)

	local function Add(Object: BasePart)
		if Entries[Object] then
			return
		end

		local Entry: Entry = { Object = Object, LastSeen = os.clock(), Hidden = false }
		Entries[Object] = Entry
		table.insert(List, Entry)
	end

	local function Remove(Object: BasePart)
		local Entry = Entries[Object]
		if not Entry then
			return
		end

		Entries[Object] = nil
		table.remove(List, table.find(List, Entry))
		-- A scan in progress continues from the same place in the shorter list, or stops when it is empty
		ScanIndex = math.min(ScanIndex, #List)

		if Entry.Chains then
			Culling.AttachBones(Entry.Chains)
			Entry.Chains = nil
		end
	end

	local function Destroy()
		Connection:Disconnect()

		for Object in Entries do
			Remove(Object)
		end
		table.clear(Changes)
	end

	return { Add = Add, Remove = Remove, Destroy = Destroy }
end

return Culling
