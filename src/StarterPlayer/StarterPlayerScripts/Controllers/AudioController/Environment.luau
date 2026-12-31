local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AudioConfig = require(ReplicatedStorage.Shared.AudioConfig)

local Environment = {}

local Settings = AudioConfig.Probe
local FILTER_REFRESH = 2
local LISTENER_INTERVAL = 0.2
local REQUIRED_WALLS = math.ceil(Settings.WallRays * Settings.EnclosedRatio)

local Params = RaycastParams.new()
Params.FilterType = Enum.RaycastFilterType.Exclude
Params.IgnoreWater = true
Params.RespectCanCollide = true
local FilterTime = -math.huge
local CurrentListener: AudioListener?
local ListenerDefault = false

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

function Environment.IsIndoor(Position: Vector3): boolean
	RefreshFilter()
	if not workspace:Raycast(Position, Vector3.yAxis * Settings.RoofDistance, Params) then
		return false
	end

	local Hits = 0
	for Index = 1, Settings.WallRays do
		local Angle = Index / Settings.WallRays * math.pi * 2
		local Direction = Vector3.new(math.cos(Angle), 0, math.sin(Angle)) * Settings.WallDistance
		if workspace:Raycast(Position, Direction, Params) then
			Hits += 1
			if Hits >= REQUIRED_WALLS then
				return true
			end
		end
	end
	return false
end

local function UpdateListener()
	local Camera = workspace.CurrentCamera
	local Listener = Camera and Camera:FindFirstChildWhichIsA("AudioListener")
	if Listener ~= CurrentListener then
		if CurrentListener and CurrentListener.Parent then
			CurrentListener.AcousticSimulationEnabled = ListenerDefault
		end
		CurrentListener = Listener
		ListenerDefault = Listener ~= nil and Listener.AcousticSimulationEnabled
	end

	if Camera and Listener and ListenerDefault then
		-- Roblox uses the same switch for reverb, occlusion, and diffraction.
		Listener.AcousticSimulationEnabled = Environment.IsIndoor(Camera.CFrame.Position)
	end
end

function Environment.Start()
	UpdateListener()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(UpdateListener)
	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed >= LISTENER_INTERVAL then
			Elapsed %= LISTENER_INTERVAL
			UpdateListener()
		end
	end)
end

return Environment
