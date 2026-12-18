local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local WaveFunction = require(ReplicatedStorage.Shared.WaveFunction)

-- Moves the ocean around the character at the quality of the player's "Waves" setting: Off, Low or High.
-- The ocean is a grid of skinned tiles (Ocean.Tiles): dense ones in the middle, light ones around them, then flat
-- water. The wave offsets are worked out in parallel by a pool of actors (OceanWaveWorker). A tile out of sight
-- has its bones taken out, since a skinned mesh costs frames even when its bones stand still; without bones the
-- engine draws it like any other part, so it is also skipped off screen or behind the scenery, which skinned
-- meshes are not. Off takes the bones out of every tile.
local OceanWaveController = {}
local SETTING_KEY = "Waves"
-- The ocean recenters in steps of this many studs: a multiple of the tiles' bone spacing and texture repeat, so
-- the waves and the texture do not shift when it moves
local GRID_SIZE = 128
-- Waves fade out between these distances from the ocean centre, so the tiles meet the flat water around them
local FADE_START = 384
local FADE_END = 512
local VISIBILITY_INTERVAL = 0.25
local WORKER_COUNT = 4
local READY_ATTRIBUTE = "Ready"
-- Seconds a tile must stay out of sight before its bones are taken out
local HIDE_DELAY = 1
-- Bones taken out or put back per frame, so a large ocean does not hitch
local BONES_PER_FRAME = 256

-- Bones closer to the camera than FullRateDistance update every NearInterval seconds (0 is every frame),
-- the others every FarInterval
local QUALITY_LEVELS: { [string]: { FullRateDistance: number, NearInterval: number, FarInterval: number } } = {
	High = { FullRateDistance = 256, NearInterval = 0, FarInterval = 1 / 15 },
	Low = { FullRateDistance = 128, NearInterval = 1 / 30, FarInterval = 1 / 8 },
}
-- Spread occlusion raycasts over frames instead of producing a periodic spike.
local TILES_PER_STEP = 4
-- A tile counts as seen only when at least MIN_SEEN_SAMPLES of its SAMPLES_PER_SIDE x SAMPLES_PER_SIDE sample points
-- are on screen with nothing in front of them: a sliver peeking past the scenery does not count
local SAMPLES_PER_SIDE = 3
local MIN_SEEN_SAMPLES = 2
-- The sample points sit this far above the water at rest, so the waves do not hide them from the rays
local SAMPLE_HEIGHT = 2
-- How far the waves can move a tile's surface from rest, added to its bounds for the view test
local WAVE_BOUNDS = Vector3.new(8, 16, 8)

type BoneData = { Bone: Bone, Tile: Tile, Worker: number, WorkerIndex: number, Attached: boolean }
type Tile = { Part: BasePart, Min: Vector3, Max: Vector3, Indices: { number }, LastSeen: number, Hidden: boolean }

local Workers: { Actor }? = nil
local Session = 0

local function GetWorkers(): { Actor }
	if Workers then
		return Workers
	end

	local Pool: { Actor } = {}
	local Folder = Instance.new("Folder")
	Folder.Name = "OceanWave-Actors"
	Folder.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")

	for Index = 1, WORKER_COUNT do
		local Actor = Instance.new("Actor")
		Actor.Name = `OceanWave Worker {Index}`
		ReplicatedStorage.Shared.OceanWaveWorker:Clone().Parent = Actor
		Actor.Parent = Folder
		table.insert(Pool, Actor)
	end

	Workers = Pool
	return Pool
end

-- Yields until every worker has bound its message handlers
local function WaitForWorkers(Pool: { Actor })
	for _, Actor in Pool do
		if not Actor:GetAttribute(READY_ATTRIBUTE) then
			Actor:GetAttributeChangedSignal(READY_ATTRIBUTE):Wait()
		end
	end
end

local function GetGridCenter(Position: Vector3): Vector3
	return Vector3.new(math.round(Position.X / GRID_SIZE) * GRID_SIZE, WaveFunction.OceanPivotY,
		math.round(Position.Z / GRID_SIZE) * GRID_SIZE)
end

-- True unless the box (corners in Frame's space) lies wholly outside one side of the camera's view
local function IsBoxInView(Camera: Camera, Frame: CFrame, Min: Vector3, Max: Vector3): boolean
	local View = Camera.CFrame
	local Vertical = math.tan(math.rad(Camera.FieldOfView) / 2)
	local Horizontal = Vertical * Camera.ViewportSize.X / math.max(Camera.ViewportSize.Y, 1)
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

local function IsUnobstructed(Origin: Vector3, Target: Vector3, Params: RaycastParams, Excluded: { Instance }): boolean
	local Direction = Target - Origin
	if Direction.Magnitude < 1 then
		return true
	end

	Params.FilterDescendantsInstances = Excluded
	local Skipped: { Instance }?
	for _ = 1, 4 do
		local Hit = workspace:Raycast(Origin, Direction, Params)
		if not Hit then
			return true
		end
		if not Hit.Instance:IsA("BasePart") or Hit.Instance.Transparency == 0 then
			return false
		end

		-- Glass and invisible trigger volumes must not hide the ocean animation.
		Skipped = Skipped or table.clone(Excluded)
		table.insert(Skipped, Hit.Instance)
		Params.FilterDescendantsInstances = Skipped
	end

	return true
end

local function IsPointInView(Camera: Camera, Point: Vector3): boolean
	local Local = Camera.CFrame:PointToObjectSpace(Point)
	local Depth = -Local.Z
	local Vertical = math.tan(math.rad(Camera.FieldOfView) / 2)
	local Horizontal = Vertical * Camera.ViewportSize.X / math.max(Camera.ViewportSize.Y, 1)

	return Depth > 0 and math.abs(Local.X) <= Depth * Horizontal and math.abs(Local.Y) <= Depth * Vertical
end

-- Seen when enough of the tile's sample points are on screen and not behind terrain or buildings
local function IsTileVisible(Tile: Tile, Camera: Camera, Params: RaycastParams, Excluded: { Instance }): boolean
	local Frame = Tile.Part.CFrame
	if not IsBoxInView(Camera, Frame, Tile.Min - WAVE_BOUNDS, Tile.Max + WAVE_BOUNDS) then
		return false
	end

	local Origin = Camera.CFrame.Position
	local Size = Tile.Max - Tile.Min
	local Remaining = SAMPLES_PER_SIDE * SAMPLES_PER_SIDE
	local Seen = 0

	for Row = 1, SAMPLES_PER_SIDE do
		for Column = 1, SAMPLES_PER_SIDE do
			local Point = Frame:PointToWorldSpace(Vector3.new(
				Tile.Min.X + Size.X * (Column - 0.5) / SAMPLES_PER_SIDE,
				Tile.Min.Y + SAMPLE_HEIGHT,
				Tile.Min.Z + Size.Z * (Row - 0.5) / SAMPLES_PER_SIDE
			))

			if IsPointInView(Camera, Point) and IsUnobstructed(Origin, Point, Params, Excluded) then
				Seen += 1
				if Seen >= MIN_SEEN_SAMPLES then
					return true
				end
			end

			-- Not enough points left to reach the minimum
			Remaining -= 1
			if Seen + Remaining < MIN_SEEN_SAMPLES then
				return false
			end
		end
	end

	return false
end

-- 1 inside FADE_START of the ocean centre, 0 at FADE_END and beyond (square distance, like the tile grid)
local function GetFade(Offset: Vector3): number
	local Distance = math.max(math.abs(Offset.X), math.abs(Offset.Z))
	return math.clamp((FADE_END - Distance) / (FADE_END - FADE_START), 0, 1)
end

function OceanWaveController.Start(Character: Model): () -> ()
	local Player = Players.LocalPlayer
	local Root = Character.PrimaryPart
	assert(Root, "Character must have a PrimaryPart")

	local Pool = GetWorkers()
	WaitForWorkers(Pool)
	Session += 1
	local MySession = Session

	local Ocean = (ReplicatedFirst:WaitForChild("Ocean") :: Model):Clone()
	local TileFolder = Ocean:WaitForChild("Tiles")
	local Center = GetGridCenter(Root.Position)
	Ocean:PivotTo(CFrame.new(Center))
	Ocean.Parent = workspace

	local Bones: { BoneData } = {}
	local Tiles: { Tile } = {}
	local WorkerBones: { { Bone } } = {}
	local WorkerPositions: { { Vector3 } } = {}
	local WorkerFades: { { number } } = {}
	for Index = 1, #Pool do
		WorkerBones[Index] = {}
		WorkerPositions[Index] = {}
		WorkerFades[Index] = {}
	end

	local Pivot = Ocean:GetPivot()
	for _, Part in TileFolder:QueryDescendants("BasePart") :: { BasePart } do
		local Tile: Tile = { Part = Part, Min = Vector3.zero, Max = Vector3.zero, Indices = {}, LastSeen = os.clock(), Hidden = false }
		local TileBones = Part:QueryDescendants("Bone") :: { Bone }
		if #TileBones == 0 then
			continue
		end

		Tile.Min = Part.CFrame:PointToObjectSpace(TileBones[1].WorldPosition)
		Tile.Max = Tile.Min
		for _, Bone in TileBones do
			local Position = Part.CFrame:PointToObjectSpace(Bone.WorldPosition)
			Tile.Min = Tile.Min:Min(Position)
			Tile.Max = Tile.Max:Max(Position)

			-- Dealt in turns, so the bones near the camera are shared by every worker
			local Worker = #Bones % #Pool + 1
			table.insert(WorkerBones[Worker], Bone)
			table.insert(WorkerPositions[Worker], Bone.WorldPosition)
			table.insert(WorkerFades[Worker], GetFade(Pivot:PointToObjectSpace(Bone.WorldPosition)))

			table.insert(Bones, { Bone = Bone, Tile = Tile, Worker = Worker, WorkerIndex = #WorkerBones[Worker], Attached = true })
			table.insert(Tile.Indices, #Bones)
		end

		table.insert(Tiles, Tile)
	end

	local Reference = Tiles[1].Part

	-- The positions were taken with the ocean here; the workers shift them as it recenters
	for Index, Actor in Pool do
		Actor:SendMessage("Setup", MySession, Reference, Reference.Position, WorkerBones[Index], WorkerPositions[Index], WorkerFades[Index])
	end

	-- Bone indices per worker, filled by a visibility scan and sent when it ends
	local PendingNear: { { number } } = {}
	local PendingFar: { { number } } = {}
	local ScanIndex = 0
	local Params = RaycastParams.new()
	Params.IgnoreWater = true
	Params.FilterType = Enum.RaycastFilterType.Exclude
	local Excluded: { Instance } = { Ocean, Character }
	local VFX = workspace:FindFirstChild("VFX")
	if VFX then
		table.insert(Excluded, VFX)
	end

	local Emitters: { [ParticleEmitter]: boolean } = {}
	for _, Emitter in Ocean:QueryDescendants("ParticleEmitter") :: { ParticleEmitter } do
		Emitters[Emitter] = Emitter.Enabled
	end

	local Quality = SettingsConfig.Read(Player, SETTING_KEY) :: string
	local Enabled = QUALITY_LEVELS[Quality] ~= nil
	local EmittersOn = true

	-- Bones whose tile changed state, moved a few per frame, nearest to the camera first
	local BoneQueue: { number } = {}
	local QueueIndex = 1
	local Elapsed = VISIBILITY_INTERVAL
	local LastView: CFrame?
	local HeartbeatConnection: RBXScriptConnection?
	local RemovingConnection: RBXScriptConnection?
	local SettingConnection: RBXScriptConnection?
	local CleanedUp = false

	local function ClearWorkers()
		for _, Actor in Pool do
			Actor:SendMessage("Clear", MySession)
		end
	end

	-- Works for bones taken out of their tile too: their CFrame still holds the place they came from
	local function GetBonePosition(Data: BoneData): Vector3
		return Data.Tile.Part.CFrame:PointToWorldSpace(Data.Bone.Position)
	end

	local function IsWanted(Data: BoneData): boolean
		return Enabled and not Data.Tile.Hidden
	end

	local function QueueTiles(Changed: { Tile })
		if #Changed == 0 then
			return
		end

		local Queue = table.move(BoneQueue, QueueIndex, #BoneQueue, 1, {})
		for _, Tile in Changed do
			table.move(Tile.Indices, 1, #Tile.Indices, #Queue + 1, Queue)
		end

		local Camera = workspace.CurrentCamera
		if Camera then
			local Eye = Camera.CFrame.Position
			table.sort(Queue, function(A: number, B: number): boolean
				return (GetBonePosition(Bones[A]) - Eye).Magnitude < (GetBonePosition(Bones[B]) - Eye).Magnitude
			end)
		end

		BoneQueue = Queue
		QueueIndex = 1
	end

	local function StepBones()
		local Last = math.min(QueueIndex + BONES_PER_FRAME - 1, #BoneQueue)
		for Index = QueueIndex, Last do
			local Data = Bones[BoneQueue[Index]]
			local Wanted = IsWanted(Data)
			if Data.Attached ~= Wanted then
				Data.Attached = Wanted
				Data.Bone.Parent = if Wanted then Data.Tile.Part else nil
			end
		end

		QueueIndex = Last + 1
		if QueueIndex > #BoneQueue then
			table.clear(BoneQueue)
			QueueIndex = 1
		end
	end

	-- The particles pause while no tile is in sight
	local function UpdateEmitters()
		local AnySeen = false
		for _, Tile in Tiles do
			if not Tile.Hidden then
				AnySeen = true
				break
			end
		end

		if AnySeen == EmittersOn then
			return
		end

		EmittersOn = AnySeen
		for Emitter, WasEnabled in Emitters do
			Emitter.Enabled = WasEnabled and AnySeen
		end
	end

	local function StartVisibilityScan()
		for Index = 1, #Pool do
			PendingNear[Index] = {}
			PendingFar[Index] = {}
		end
		local Camera = workspace.CurrentCamera
		LastView = if Camera then Camera.CFrame else nil
		ScanIndex = 1
	end

	local function FinishVisibilityScan()
		ScanIndex = 0

		local Now = os.clock()
		local Changed: { Tile } = {}
		for _, Tile in Tiles do
			local Hidden = Enabled and Now - Tile.LastSeen >= HIDE_DELAY
			if Hidden ~= Tile.Hidden then
				Tile.Hidden = Hidden
				table.insert(Changed, Tile)
			end
		end

		QueueTiles(Changed)
		UpdateEmitters()

		if Enabled then
			local Level = QUALITY_LEVELS[Quality]
			local Intervals = { Level.NearInterval, Level.FarInterval }
			for Index, Actor in Pool do
				Actor:SendMessage("Select", MySession, PendingNear[Index], PendingFar[Index], Intervals)
			end
		end
	end

	local function StepVisibility()
		debug.profilebegin("OceanWaves.Visibility")
		local Camera = workspace.CurrentCamera
		if Enabled and Camera then
			local FullRateDistance = QUALITY_LEVELS[Quality].FullRateDistance
			local Eye = Camera.CFrame.Position
			local LastIndex = math.min(ScanIndex + TILES_PER_STEP - 1, #Tiles)
			for TileIndex = ScanIndex, LastIndex do
				local Tile = Tiles[TileIndex]
				if IsTileVisible(Tile, Camera, Params, Excluded) then
					Tile.LastSeen = os.clock()
					for _, Index in Tile.Indices do
						local Data = Bones[Index]
						local Near = (GetBonePosition(Data) - Eye).Magnitude <= FullRateDistance
						table.insert(if Near then PendingNear[Data.Worker] else PendingFar[Data.Worker], Data.WorkerIndex)
					end
				end
			end
			ScanIndex = LastIndex + 1
		else
			ScanIndex = #Tiles + 1
		end

		if ScanIndex > #Tiles then
			FinishVisibilityScan()
		end
		debug.profileend()
	end

	local function UpdateSetting()
		Quality = SettingsConfig.Read(Player, SETTING_KEY) :: string
		Enabled = QUALITY_LEVELS[Quality] ~= nil

		if not Enabled then
			ClearWorkers()
		end

		-- Every tile counts as seen now: the next scans hide again the ones out of sight
		local Now = os.clock()
		for _, Tile in Tiles do
			Tile.LastSeen = Now
			Tile.Hidden = false
		end

		QueueTiles(Tiles)
		UpdateEmitters()

		-- Scan again at once, so the new quality shows without waiting
		Elapsed = VISIBILITY_INTERVAL
		ScanIndex = 0
	end

	local function Cleanup()
		if CleanedUp then
			return
		end

		CleanedUp = true
		ClearWorkers()
		if HeartbeatConnection then
			HeartbeatConnection:Disconnect()
		end
		if RemovingConnection then
			RemovingConnection:Disconnect()
		end
		if SettingConnection then
			SettingConnection:Disconnect()
		end
		Ocean:Destroy()
	end

	HeartbeatConnection = RunService.Heartbeat:Connect(function(DeltaTime: number)
		if not Root.Parent or not Ocean.Parent then
			Cleanup()
			return
		end

		Elapsed += DeltaTime
		local Camera = workspace.CurrentCamera
		local Turned = Enabled and Camera and LastView and Camera.CFrame.LookVector:Dot(LastView.LookVector) < math.cos(math.rad(12))
		if Elapsed >= VISIBILITY_INTERVAL or Turned then
			Elapsed = 0
			local NextCenter = GetGridCenter(Root.Position)
			local Recentered = NextCenter ~= Center
			if Recentered then
				Center = NextCenter
				Ocean:PivotTo(CFrame.new(Center))
			end

			-- Finish an in-flight scan during camera turns so continuous rotation
			-- cannot keep restarting the scan before any new selection is applied.
			if ScanIndex == 0 or Recentered then
				StartVisibilityScan()
			end
		end
		if ScanIndex > 0 then
			StepVisibility()
		end
		if #BoneQueue > 0 then
			StepBones()
		end
	end)
	SettingConnection = Player:GetAttributeChangedSignal(SETTING_KEY):Connect(UpdateSetting)
	RemovingConnection = Player.CharacterRemoving:Connect(function(Removing: Model)
		if Removing == Character then
			Cleanup()
		end
	end)
	UpdateSetting()

	return Cleanup
end

return OceanWaveController
