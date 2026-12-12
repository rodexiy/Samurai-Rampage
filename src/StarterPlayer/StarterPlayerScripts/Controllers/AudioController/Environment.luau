local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioConfig = require(ReplicatedStorage.Shared.AudioConfig)

-- Works out what kind of place a sound plays in (Indoor, Enclosed or Open) and how far the
-- walls are, and turns that plus the sound's category into the echo added on top of the
-- acoustic simulation.
local Environment = {}

export type Effect = { ClassName: string, Properties: { [string]: any } }
type Probe = { Name: string, WallDistance: number, Time: number }

local Settings = AudioConfig.Probe
local FILTER_REFRESH = 2
local CACHE_LIMIT = 2000

local Cache: { [Vector3]: Probe } = {}
local CacheSize = 0
local Params = RaycastParams.new()
Params.FilterType = Enum.RaycastFilterType.Exclude
Params.IgnoreWater = true
local FilterTime = -math.huge

-- Characters, mobs, horses and the camera are not walls.
local function RefreshFilter()
	if os.clock() - FilterTime < FILTER_REFRESH then
		return
	end

	FilterTime = os.clock()
	local Ignored: { Instance } = {}
	for _, Name in { "Entity", "Horses" } do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Ignored, Folder)
		end
	end
	for _, Player in Players:GetPlayers() do
		if Player.Character then
			table.insert(Ignored, Player.Character)
		end
	end
	if workspace.CurrentCamera then
		table.insert(Ignored, workspace.CurrentCamera)
	end

	Params.FilterDescendantsInstances = Ignored
end

local function Measure(Origin: Vector3): (string, number)
	local Roof = workspace:Raycast(Origin, Vector3.yAxis * Settings.RoofDistance, Params)

	local Hits = 0
	local BuildingHits = 0
	local TotalDistance = 0
	for Index = 1, Settings.WallRays do
		local Angle = Index / Settings.WallRays * math.pi * 2
		-- Tilted slightly up so flat ground next to the sound is not a wall.
		local Direction = Vector3.new(math.cos(Angle), 0.15, math.sin(Angle)).Unit * Settings.WallDistance
		local Result = workspace:Raycast(Origin, Direction, Params)
		if Result then
			Hits += 1
			TotalDistance += Result.Distance
			if Result.Instance ~= workspace.Terrain then
				BuildingHits += 1
			end
		end
	end

	local WallDistance = if Hits > 0 then TotalDistance / Hits else Settings.WallDistance
	local Enclosed = Hits / Settings.WallRays >= Settings.EnclosedRatio
	if Enclosed and Roof then
		return "Indoor", WallDistance
	elseif Roof or Enclosed or BuildingHits / Settings.WallRays > Settings.OpenRatio then
		return "Enclosed", WallDistance
	end

	return "Open", WallDistance
end

-- Returns the kind of place at the position and the average distance to its walls.
function Environment.Probe(Position: Vector3): (string, number)
	local Size = Settings.CellSize
	local Cell = Vector3.new(math.floor(Position.X / Size), math.floor(Position.Y / Size), math.floor(Position.Z / Size))
	local Now = os.clock()
	local Cached = Cache[Cell]
	if Cached and Now - Cached.Time < Settings.CacheTime then
		return Cached.Name, Cached.WallDistance
	end

	RefreshFilter()
	local Name, WallDistance = Measure(Position + Vector3.yAxis * Settings.Height)
	if not Cached then
		CacheSize += 1
		if CacheSize > CACHE_LIMIT then
			table.clear(Cache)
			CacheSize = 1
		end
	end
	Cache[Cell] = { Name = Name, WallDistance = WallDistance, Time = Now }

	return Name, WallDistance
end

local SILENT_ECHO = { DryLevel = 0, WetLevel = -80, Feedback = 0 }

-- Echo added to a sound of this category at this position, and how long it rings after the
-- sound ends. Reverb and occlusion come from the acoustic simulation, not from here.
-- Persistent is for chains reused between plays: they keep a silent echo where there is none,
-- so it can be turned up when the sound plays somewhere open.
function Environment.GetEffects(CategoryName: string, Position: Vector3, Persistent: boolean?): ({ Effect }, number)
	local Category = AudioConfig.Categories[CategoryName] or AudioConfig.Categories[AudioConfig.DefaultCategory]
	if Category.Echo == false then
		return {}, 0
	end

	local Preset = AudioConfig.Environments[(Environment.Probe(Position))]
	if not Preset.Echo then
		return if Persistent then { { ClassName = "AudioEcho", Properties = SILENT_ECHO } } else {}, 0
	end

	local Echo = table.clone(Preset.Echo)
	Echo.WetLevel = math.clamp(Echo.WetLevel + Category.Echo, -80, 10)

	-- Each repeat is quieter by the feedback; after about 5 repeats it is inaudible.
	return { { ClassName = "AudioEcho", Properties = Echo } }, Echo.DelayTime * 5
end

return Environment
