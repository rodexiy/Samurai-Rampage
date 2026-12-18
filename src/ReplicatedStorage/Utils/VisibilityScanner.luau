-- Keeps a set of items split into seen and hidden by the camera, for client culling. A few items are tested each
-- frame, nearest the camera first, within a time budget, so a full scan is spread over frames. An item hides only
-- after HideDelay seconds out of sight and shows again at the first scan that sees it.
local RunService = game:GetService("RunService")

local VisibilityScanner = {}

local SCAN_INTERVAL = 0.25
-- Seconds of tests per frame
local SCAN_BUDGET = 0.0005
-- A camera turn larger than this starts a new scan at once
local TURN_COSINE = math.cos(math.rad(12))

export type Options<Item> = {
	-- True when the camera can see the item
	IsVisible: (Item: Item, Camera: Camera) -> boolean,
	-- Where the item is, to test and change the nearest ones first
	GetPosition: (Item: Item) -> Vector3,
	OnHidden: (Item: Item) -> (),
	OnShown: (Item: Item) -> (),
	-- Seconds out of sight before an item hides
	HideDelay: number,
	-- Items hidden or shown per frame
	ChangesPerStep: number,
}

export type Scanner<Item> = {
	Add: (Item: Item) -> (),
	-- Stops watching the item, showing it first if it is hidden
	Remove: (Item: Item) -> (),
	IsHidden: (Item: Item) -> boolean,
	-- Shows every hidden item and stops
	Destroy: () -> (),
}

type Entry<Item> = {
	Item: Item,
	LastSeen: number,
	-- What the scans decided
	Hidden: boolean,
	-- What OnHidden and OnShown last did
	Applied: boolean,
	Distance: number,
}

function VisibilityScanner.new<Item>(Options: Options<Item>): Scanner<Item>
	local Entries: { [Item]: Entry<Item> } = {}
	local List: { Entry<Item> } = {}
	local Changes: { Entry<Item> } = {}
	local ScanIndex = 0
	local Elapsed = 0
	local LastView: CFrame? = nil

	-- Nearest the camera first; the distances are worked out once per sort
	local function SortByDistance(Sorted: { Entry<Item> }, Eye: Vector3)
		for _, Entry in Sorted do
			Entry.Distance = (Options.GetPosition(Entry.Item) - Eye).Magnitude
		end

		table.sort(Sorted, function(A: Entry<Item>, B: Entry<Item>): boolean
			return A.Distance < B.Distance
		end)
	end

	-- Brings the item in line with what the scans decided
	local function Apply(Entry: Entry<Item>)
		if Entries[Entry.Item] ~= Entry or Entry.Hidden == Entry.Applied then
			return
		end

		Entry.Applied = Entry.Hidden
		if Entry.Hidden then
			Options.OnHidden(Entry.Item)
		else
			Options.OnShown(Entry.Item)
		end
	end

	local function FinishScan(Eye: Vector3)
		ScanIndex = 0

		local Now = os.clock()
		local Changed = false
		for _, Entry in List do
			local Hidden = Now - Entry.LastSeen >= Options.HideDelay
			if Hidden ~= Entry.Hidden then
				Entry.Hidden = Hidden
				table.insert(Changes, Entry)
				Changed = true
			end
		end

		if Changed then
			SortByDistance(Changes, Eye)
		end
	end

	local function StepScan(Camera: Camera)
		local Start = os.clock()

		repeat
			local Entry = List[ScanIndex]
			if Options.IsVisible(Entry.Item, Camera) then
				Entry.LastSeen = os.clock()
			end

			ScanIndex += 1
		until ScanIndex > #List or os.clock() - Start > SCAN_BUDGET

		if ScanIndex > #List then
			FinishScan(Camera.CFrame.Position)
		end
	end

	local function StepChanges()
		for _ = 1, math.min(Options.ChangesPerStep, #Changes) do
			Apply(table.remove(Changes, 1) :: Entry<Item>)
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
			debug.profilebegin("VisibilityScanner")
			StepScan(Camera)
			debug.profileend()
		end
		if #Changes > 0 then
			StepChanges()
		end
	end)

	local function Add(Item: Item)
		if Entries[Item] then
			return
		end

		local Entry: Entry<Item> = { Item = Item, LastSeen = os.clock(), Hidden = false, Applied = false, Distance = 0 }
		Entries[Item] = Entry
		table.insert(List, Entry)
	end

	local function Remove(Item: Item)
		local Entry = Entries[Item]
		if not Entry then
			return
		end

		Entries[Item] = nil
		table.remove(List, table.find(List, Entry))
		-- A scan in progress continues from the same place in the shorter list, or stops when it is empty
		ScanIndex = math.min(ScanIndex, #List)

		if Entry.Applied then
			Options.OnShown(Item)
		end
	end

	local function IsHidden(Item: Item): boolean
		local Entry = Entries[Item]
		return Entry ~= nil and Entry.Applied
	end

	local function Destroy()
		Connection:Disconnect()

		for Item in Entries do
			Remove(Item)
		end
		table.clear(Changes)
	end

	return { Add = Add, Remove = Remove, IsHidden = IsHidden, Destroy = Destroy }
end

return VisibilityScanner
