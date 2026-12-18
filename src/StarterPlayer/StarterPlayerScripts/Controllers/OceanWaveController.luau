local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local WaveFunction = require(ReplicatedStorage.Shared.WaveFunction)

-- Moves the ocean around the character at the quality of the player's "Waves" setting: Off, Low or High.
-- The wave offsets are worked out in parallel by a pool of actors (OceanWaveWorker). Off also takes the bones out
-- of the ocean mesh, since a skinned mesh costs frames even when its bones stand still, and so does an ocean out
-- of sight: a mesh without bones is drawn by the engine like any other part, so it is also skipped when off screen
-- or hidden behind the scenery, which skinned meshes are not.
local OceanWaveController = {}
local SETTING_KEY = "Waves"
local OFF = "Off"
local GRID_SIZE = 512
local CHUNK_SIZE = 128
local VISIBILITY_INTERVAL = 0.25
local WORKER_COUNT = 4
local READY_ATTRIBUTE = "Ready"
-- Seconds the ocean must stay out of sight before its bones are taken out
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
local CHUNKS_PER_STEP = 16
-- Include adjacent vertices and the wave displacement in visibility bounds.
local VISIBILITY_MARGIN = 64
local WAVE_HEIGHT_MARGIN = 16

type BoneData = { Bone: Bone, RestPosition: Vector3, Worker: number, WorkerIndex: number, Attached: boolean }
type Chunk = { Min: Vector3, Max: Vector3, Indices: { number } }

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

local function IsInView(Camera: Camera, Center: Vector3, Radius: number): boolean
	local Local = Camera.CFrame:PointToObjectSpace(Center)
	local Depth = -Local.Z
	local Vertical = math.tan(math.rad(Camera.FieldOfView) / 2)
	local Horizontal = Vertical * Camera.ViewportSize.X / math.max(Camera.ViewportSize.Y, 1)

	return Depth + Radius > 0
		and math.abs(Local.X) <= Depth * Horizontal + Radius * math.sqrt(1 + Horizontal * Horizontal)
		and math.abs(Local.Y) <= Depth * Vertical + Radius * math.sqrt(1 + Vertical * Vertical)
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

local function IsChunkVisible(Chunk: Chunk, Surface: BasePart, Camera: Camera, Params: RaycastParams, Excluded: { Instance }): boolean
	local Center = (Chunk.Min + Chunk.Max) * 0.5
	local Radius = (Chunk.Max - Chunk.Min).Magnitude * 0.5 + VISIBILITY_MARGIN
	if not IsInView(Camera, Surface.CFrame:PointToWorldSpace(Center), Radius) then
		return false
	end

	local Origin = Camera.CFrame.Position
	local RaisedCenter = Center + Vector3.yAxis * WAVE_HEIGHT_MARGIN
	if IsUnobstructed(Origin, Surface.CFrame:PointToWorldSpace(RaisedCenter), Params, Excluded) then
		return true
	end

	for _, X in { Chunk.Min.X - VISIBILITY_MARGIN, Chunk.Max.X + VISIBILITY_MARGIN } do
		for _, Z in { Chunk.Min.Z - VISIBILITY_MARGIN, Chunk.Max.Z + VISIBILITY_MARGIN } do
			local Target = Surface.CFrame:PointToWorldSpace(Vector3.new(X, RaisedCenter.Y, Z))
			if IsUnobstructed(Origin, Target, Params, Excluded) then
				return true
			end
		end
	end

	return false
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
	local Surface = Ocean:WaitForChild("HighQuality") :: BasePart
	assert(Surface:IsA("BasePart"), "Ocean.HighQuality must be a BasePart")
	local Center = GetGridCenter(Root.Position)
	Ocean:PivotTo(CFrame.new(Center))
	Ocean.Parent = workspace

	local Bones: { BoneData } = {}
	local Chunks: { [Vector3]: Chunk } = {}
	local WorkerBones: { { Bone } } = {}
	local WorkerPositions: { { Vector3 } } = {}
	for Index = 1, #Pool do
		WorkerBones[Index] = {}
		WorkerPositions[Index] = {}
	end

	for _, Bone in Surface:QueryDescendants("Bone") :: { Bone } do
		local Position = Surface.CFrame:PointToObjectSpace(Bone.WorldPosition)

		-- Dealt in turns, so the bones near the camera are shared by every worker
		local Worker = #Bones % #Pool + 1
		table.insert(WorkerBones[Worker], Bone)
		table.insert(WorkerPositions[Worker], Bone.WorldPosition)

		table.insert(Bones, {
			Bone = Bone,
			RestPosition = Position,
			Worker = Worker,
			WorkerIndex = #WorkerBones[Worker],
			Attached = true,
		})
		local Key = Vector3.new(math.floor(Position.X / CHUNK_SIZE), 0, math.floor(Position.Z / CHUNK_SIZE))
		local Chunk = Chunks[Key]
		if not Chunk then
			Chunk = { Min = Position, Max = Position, Indices = {} }
			Chunks[Key] = Chunk
		end
		Chunk.Min = Chunk.Min:Min(Position)
		Chunk.Max = Chunk.Max:Max(Position)
		table.insert(Chunk.Indices, #Bones)
	end

	-- The positions were taken with the surface here; the workers shift them as the ocean recenters
	for Index, Actor in Pool do
		Actor:SendMessage("Setup", MySession, Surface, Surface.Position, WorkerBones[Index], WorkerPositions[Index])
	end

	-- Bone indices per worker, filled by a visibility scan and sent when it ends
	local PendingNear: { { number } } = {}
	local PendingFar: { { number } } = {}
	local ChunkList: { Chunk } = {}
	for _, Chunk in Chunks do
		table.insert(ChunkList, Chunk)
	end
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
	-- Out of sight for HIDE_DELAY: no bones, no wave updates and no particles until a scan sees it again
	local Hidden = false
	local LastSeen = os.clock()
	-- Bones still to be moved to match the wanted state, in order
	local BonesWanted = true
	local BoneQueue: { BoneData } = {}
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

	-- Puts the bones back nearest to the camera first, so the waves come back where the player looks
	local function UpdateBones()
		local Wanted = Enabled and not Hidden
		if Wanted == BonesWanted then
			return
		end

		BonesWanted = Wanted
		BoneQueue = table.clone(Bones)
		QueueIndex = 1

		local Camera = workspace.CurrentCamera
		if Wanted and Camera then
			local Eye = Surface.CFrame:PointToObjectSpace(Camera.CFrame.Position)
			table.sort(BoneQueue, function(A: BoneData, B: BoneData): boolean
				return (A.RestPosition - Eye).Magnitude < (B.RestPosition - Eye).Magnitude
			end)
		end
	end

	local function StepBones()
		local Last = math.min(QueueIndex + BONES_PER_FRAME - 1, #BoneQueue)
		for Index = QueueIndex, Last do
			local Data = BoneQueue[Index]
			if Data.Attached ~= BonesWanted then
				Data.Attached = BonesWanted
				Data.Bone.Parent = if BonesWanted then Surface else nil
			end
		end

		QueueIndex = Last + 1
		if QueueIndex > #BoneQueue then
			table.clear(BoneQueue)
			QueueIndex = 1
		end
	end

	local function SetHidden(NewHidden: boolean)
		if NewHidden == Hidden then
			return
		end

		Hidden = NewHidden
		if Hidden then
			ClearWorkers()
		end

		for Emitter, WasEnabled in Emitters do
			Emitter.Enabled = WasEnabled and not Hidden
		end

		UpdateBones()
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

	local function StepVisibility()
		debug.profilebegin("OceanWaves.Visibility")
		local Camera = workspace.CurrentCamera
		if Enabled and Camera and Surface.Transparency < 1 and Surface:IsDescendantOf(workspace) then
			local LastIndex = math.min(ScanIndex + CHUNKS_PER_STEP - 1, #ChunkList)
			for ChunkIndex = ScanIndex, LastIndex do
				local Chunk = ChunkList[ChunkIndex]
				if IsChunkVisible(Chunk, Surface, Camera, Params, Excluded) then
					local FullRateDistance = QUALITY_LEVELS[Quality].FullRateDistance
					for _, Index in Chunk.Indices do
						local Data = Bones[Index]
						local Position = Surface.CFrame:PointToWorldSpace(Data.RestPosition)
						local Target = if (Position - Camera.CFrame.Position).Magnitude <= FullRateDistance then PendingNear else PendingFar
						table.insert(Target[Data.Worker], Data.WorkerIndex)
					end
				end
			end
			ScanIndex = LastIndex + 1
		else
			ScanIndex = #ChunkList + 1
		end

		if ScanIndex <= #ChunkList then
			debug.profileend()
			return
		end

		ScanIndex = 0
		if Enabled then
			local Seen = false
			for Index = 1, #Pool do
				if #PendingNear[Index] + #PendingFar[Index] > 0 then
					Seen = true
					break
				end
			end

			local Now = os.clock()
			if Seen then
				LastSeen = Now
				SetHidden(false)
			elseif Now - LastSeen >= HIDE_DELAY then
				SetHidden(true)
			end
		end

		if Enabled and not Hidden then
			local Level = QUALITY_LEVELS[Quality]
			local Intervals = { Level.NearInterval, Level.FarInterval }
			for Index, Actor in Pool do
				Actor:SendMessage("Select", MySession, PendingNear[Index], PendingFar[Index], Intervals)
			end
		end
		debug.profileend()
	end

	local function UpdateSetting()
		Quality = SettingsConfig.Read(Player, SETTING_KEY) :: string
		Enabled = QUALITY_LEVELS[Quality] ~= nil

		if Quality == OFF then
			ClearWorkers()
		end

		-- Counts as seen now: the next scans hide it again if it is out of sight
		LastSeen = os.clock()
		SetHidden(false)
		UpdateBones()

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
