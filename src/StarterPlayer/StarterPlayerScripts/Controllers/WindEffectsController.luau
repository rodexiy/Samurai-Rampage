local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RainExposure = require(ReplicatedStorage.Shared.Utils.RainExposure)

local WindEffectsController = Knit.CreateController({ Name = "WindEffectsController" })
local HORIZONTAL = Vector3.new(1, 0, 1)
local MINIMUM_WIND = 0.15
local WIND_SPEED_SCALE = 18
local MAXIMUM_SPEED = 192
local MAXIMUM_LINES = 12
local SPAWN_INTERVAL = 0.66
local SPAWN_RADIUS = 150
local PROBE_INTERVAL = 1 / 15
local MAXIMUM_PROBE_DISTANCE = 2.5
local RENDER_DISTANCE = 200
local FAST_CAMERA_SPEED = 20
local MAXIMUM_LEAF_HEIGHT = 1.6
local CLEANUP_DELAY = 10
local RandomSource = Random.new()

type WindLine = {
	Part: BasePart,
	Trail: Trail,
	Leaves: ParticleEmitter?,
	Position: Vector3,
	Ground: Vector3,
	Normal: Vector3,
	Up: Vector3,
	Age: number,
	Duration: number,
	Clearance: number,
	SpeedScale: number,
	Phase: number,
	Frequency: number,
	ProbeElapsed: number,
}

local function findGround(Position: Vector3, Height: number, Depth: number, Params: RaycastParams): RaycastResult?
	local Hit = workspace:Raycast(Position + Vector3.yAxis * Height, -Vector3.yAxis * (Height + Depth), Params)
	if Hit and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y >= 0.5 then
		return Hit
	end

	return nil
end

local function groundFrame(Position: Vector3, Heading: Vector3, Normal: Vector3): CFrame
	return CFrame.lookAlong(Position, Heading - Normal * Heading:Dot(Normal), Normal)
end

local function findVisibleGround(Camera: Camera, CameraVelocity: Vector3, Wind: Vector3, Params: RaycastParams): RaycastResult?
	local Frame = Camera.CFrame
	local Look = Frame.LookVector * HORIZONTAL
	local Forward = if Look.Magnitude > 0.01 then Look.Unit else (Frame.UpVector * HORIZONTAL).Unit
	local Side = Forward:Cross(Vector3.yAxis)
	local Drift = Wind.Unit * math.min(Wind.Magnitude * WIND_SPEED_SCALE, MAXIMUM_SPEED)
	local ClosingSpeed = (CameraVelocity - Drift):Dot(Forward)
	local Lead = math.clamp(ClosingSpeed * SPAWN_INTERVAL, 0, math.max(0, SPAWN_RADIUS - 65))

	for Attempt = 1, 3 do
		-- Shorter attempts keep the effect visible when the camera is tilted down or the ground rises.
		local Distance = if Attempt == 3 then RandomSource:NextNumber(6, 25)
			else RandomSource:NextNumber(30, 56) + Lead / Attempt
		local Offset = Forward * Distance + Side * (Distance * RandomSource:NextNumber(-0.25, 0.25))
		local Hit = findGround(Frame.Position + Offset, 8, 65, Params)
		if Hit then
			local Point = Hit.Position + Vector3.yAxis
			local _, OnScreen = Camera:WorldToViewportPoint(Point)
			if OnScreen and not workspace:Raycast(Frame.Position, Point - Frame.Position, Params) then
				return Hit
			end
		end
	end

	return nil
end

local function updateLeaves(Leaves: ParticleEmitter, Hit: RaycastResult, HeightAboveGround: number)
	local Material = Hit.Material
	if HeightAboveGround > MAXIMUM_LEAF_HEIGHT or (Material ~= Enum.Material.Grass and Material ~= Enum.Material.LeafyGrass) then
		Leaves.Enabled = false
		return
	end

	local Surface = Hit.Instance
	local Color = if Surface:IsA("Terrain") then Surface:GetMaterialColor(Material) else Surface.Color
	if Leaves.Color.Keypoints[1].Value ~= Color then
		Leaves.Color = ColorSequence.new(Color)
	end
	Leaves.Enabled = true
end

local function spawnLine(Template: BasePart, Folder: Folder, Hit: RaycastResult, Heading: Vector3): WindLine?
	local Part = Template:Clone()
	local Trail = Part:FindFirstChildWhichIsA("Trail", true)
	if not Trail then
		Part:Destroy()
		return nil
	end

	local Clearance = RandomSource:NextNumber(0.65, 3.1)
	local Position = Hit.Position + Vector3.yAxis * Clearance
	Part.Anchored = true
	Part.CanCollide = false
	Part.CanTouch = false
	Part.CanQuery = false
	Part.CastShadow = false
	Part.CFrame = groundFrame(Position, Heading, Hit.Normal)
	Trail.Enabled = true
	local Leaves = Part:FindFirstChildWhichIsA("ParticleEmitter", true)
	if Leaves then
		updateLeaves(Leaves, Hit, Clearance)
	end
	Part.Parent = Folder

	return {
		Part = Part, Trail = Trail, Leaves = Leaves,
		Position = Position, Ground = Hit.Position, Normal = Hit.Normal, Up = Hit.Normal,
		Age = 0, Duration = RandomSource:NextNumber(2.7, 4.2), Clearance = Clearance,
		SpeedScale = RandomSource:NextNumber(0.8, 1.25), Phase = RandomSource:NextNumber(0, 2 * math.pi),
		Frequency = RandomSource:NextNumber(1.15, 2), ProbeElapsed = RandomSource:NextNumber(0, PROBE_INTERVAL),
	}
end

local function retireLine(Line: WindLine)
	Line.Trail.Enabled = false
	local Leaves = Line.Leaves
	if Leaves then
		Leaves.Enabled = false
	end

	Debris:AddItem(Line.Part, CLEANUP_DELAY)
end

local function moveLine(Line: WindLine, Wind: Vector3, CameraPosition: Vector3, DeltaTime: number, Params: RaycastParams): boolean
	Line.Age += DeltaTime
	local Speed = math.min(Wind.Magnitude * WIND_SPEED_SCALE * Line.SpeedScale, MAXIMUM_SPEED)
	local Distance = (Line.Position - CameraPosition).Magnitude
	if Line.Age >= Line.Duration or Speed < MINIMUM_WIND or Distance > RENDER_DISTANCE then
		return false
	end

	local Heading = Wind.Unit
	local Side = Heading:Cross(Vector3.yAxis)
	local Cycle = Line.Age * Line.Frequency + Line.Phase
	local Sway = math.sin(Cycle) * 0.38 + math.sin(Cycle * 0.57 + Line.Phase) * 0.15
	local Direction = Heading + Side * Sway
	local NextPosition = Line.Position + Direction * (Speed * DeltaTime)
	local GroundOffset = (NextPosition - Line.Ground) * HORIZONTAL
	local GroundHit: RaycastResult?

	Line.ProbeElapsed += DeltaTime
	if Line.ProbeElapsed >= PROBE_INTERVAL or GroundOffset.Magnitude >= MAXIMUM_PROBE_DISTANCE then
		Line.ProbeElapsed = 0
		local Target = Vector3.new(NextPosition.X, Line.Ground.Y, NextPosition.Z)
		local Hit = findGround(Target, 4, 7, Params)
		if not Hit then
			return false
		end

		local Step = Hit.Position - Line.Ground
		if workspace:Raycast(Line.Ground + Vector3.yAxis * Line.Clearance, Step, Params) then
			return false
		end

		Line.Ground = Hit.Position
		Line.Normal = Hit.Normal
		GroundOffset = Vector3.zero
		GroundHit = Hit
	end

	local SurfaceY = Line.Ground.Y - GroundOffset:Dot(Line.Normal) / Line.Normal.Y
	local HoverHeight = Line.Clearance + math.sin(Cycle * 0.73) * 0.22
	local Alpha = 1 - math.exp(-12 * DeltaTime)
	local Height = Line.Position.Y + (SurfaceY + HoverHeight - Line.Position.Y) * Alpha
	Line.Position = Vector3.new(NextPosition.X, math.max(Height, SurfaceY + 0.35), NextPosition.Z)
	Line.Up = Line.Up:Lerp(Line.Normal, Alpha).Unit
	Line.Part.CFrame = groundFrame(Line.Position, Direction, Line.Up)
	if GroundHit and Line.Leaves then
		updateLeaves(Line.Leaves, GroundHit, math.max(Line.Clearance, Line.Position.Y - SurfaceY))
	end

	return true
end

local function stopLegacyLines()
	local LegacyController = Players.LocalPlayer.PlayerScripts:FindFirstChild("WindController")
	local LegacyModule = LegacyController and LegacyController:FindFirstChild("WindLines")
	if LegacyModule and LegacyModule:IsA("ModuleScript") then
		local WindLines = require(Players.LocalPlayer.PlayerScripts.WindController.WindLines)
		WindLines:Cleanup()
	end
end

function WindEffectsController.KnitStart()
	local Template = ReplicatedStorage.Assets.VFX.Weather:WaitForChild("WindEffect", 10)
	if not Template or not Template:IsA("BasePart") or not Template:FindFirstChildWhichIsA("Trail", true) then
		return
	end

	stopLegacyLines()

	local Folder = Instance.new("Folder")
	Folder.Name = "ClientWindEffects"
	Folder.Parent = workspace

	local Excluded: { Instance } = { Folder }
	local Horses = workspace:FindFirstChild("Horses")
	if Horses then
		table.insert(Excluded, Horses)
	end
	local Params = RaycastParams.new()
	RainExposure.ConfigureFilter(Params, Excluded)

	local Lines: { WindLine } = {}
	local Wind = Vector3.zero
	local PreviousCameraPosition: Vector3?
	local CameraVelocity = Vector3.zero
	local SpawnElapsed = SPAWN_INTERVAL
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		local Camera = workspace.CurrentCamera
		if not Camera then
			return
		end

		local Frame = Camera.CFrame
		local Travel = if PreviousCameraPosition then (Frame.Position - PreviousCameraPosition) * HORIZONTAL else Vector3.zero
		PreviousCameraPosition = Frame.Position
		local Velocity = Travel / math.max(DeltaTime, 1 / 240)
		if Velocity.Magnitude > 120 then
			Velocity = Velocity.Unit * 120
		end

		DeltaTime = math.min(DeltaTime, 0.1)
		CameraVelocity = CameraVelocity:Lerp(Velocity, 1 - math.exp(-10 * DeltaTime))
		local CurrentWind = workspace.GlobalWind * HORIZONTAL
		Wind = Wind:Lerp(CurrentWind, 1 - math.exp(-5 * DeltaTime))

		for Index = #Lines, 1, -1 do
			local Line = Lines[Index]
			if not moveLine(Line, Wind, Frame.Position, DeltaTime, Params) then
				retireLine(Line)
				table.remove(Lines, Index)
			end
		end

		SpawnElapsed = math.min(SpawnElapsed + DeltaTime, SPAWN_INTERVAL)
		if SpawnElapsed < SPAWN_INTERVAL or #Lines >= MAXIMUM_LINES
			or CurrentWind.Magnitude < MINIMUM_WIND or Wind.Magnitude < MINIMUM_WIND then
			return
		end

		SpawnElapsed = 0
		local Hit = if CameraVelocity.Magnitude >= FAST_CAMERA_SPEED or #Lines == 0
			then findVisibleGround(Camera, CameraVelocity, Wind, Params) else nil
		if not Hit then
			local Angle = RandomSource:NextNumber(0, 2 * math.pi)
			local Offset = Vector3.new(math.cos(Angle), 0, math.sin(Angle)) * RandomSource:NextNumber(10, SPAWN_RADIUS)
			local Origin = Frame.Position + Frame.LookVector * HORIZONTAL * 16 + Offset
			Hit = findGround(Origin, 8, 65, Params)
		end
		if Hit then
			local Line = spawnLine(Template, Folder, Hit, Wind.Unit)
			if Line then
				table.insert(Lines, Line)
			end
		end
	end)
end

return WindEffectsController
