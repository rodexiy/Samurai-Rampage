local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local RainExposure = require(ReplicatedStorage.Shared.Utils.RainExposure)

local RainController = {}

local SAMPLE_INTERVAL = 1 / 24
local NEAR_SAMPLES = 12
local DISTANT_SAMPLES = 8
local NEAR_RADIUS = 48
local RAIN_RADIUS = 96
local SPAWN_HEIGHT = 30
local FALL_DISTANCE = 120
local DROP_SPEED = 180
local DROP_CLEARANCE = 0.75

type Sample = {
	Drop: ParticleEmitter,
	DropPoint: Attachment,
	Splash: ParticleEmitter?,
	SplashPoint: Attachment?,
}

local function createEmitter(Template: ParticleEmitter, Anchor: BasePart): (ParticleEmitter, Attachment)
	local Point = Instance.new("Attachment")
	Point.Parent = Anchor

	local Emitter = Template:Clone()
	Emitter.Enabled = false
	Emitter.LockedToPart = false
	Emitter.VelocityInheritance = 0
	Emitter.Shape = Enum.ParticleEmitterShape.Box
	Emitter.SpreadAngle = Vector2.zero
	Emitter.Parent = Point

	return Emitter, Point
end

local function emitSample(Sample: Sample, Position: Vector3, Params: RaycastParams)
	local Surface = RainExposure.FindSurface(Position, FALL_DISTANCE - SPAWN_HEIGHT, Params)
	local Spawn = Position + Vector3.yAxis * SPAWN_HEIGHT
	local Distance = if Surface then Spawn.Y - Surface.Position.Y - DROP_CLEARANCE else FALL_DISTANCE
	if Distance <= 0 then
		return
	end

	Sample.DropPoint.WorldPosition = Spawn
	Sample.Drop.Lifetime = NumberRange.new(Distance / DROP_SPEED)
	Sample.Drop:Emit(1)

	if Surface and Sample.Splash and Sample.SplashPoint then
		Sample.SplashPoint.WorldPosition = Surface.Position + Vector3.yAxis * 0.1
		Sample.Splash:Emit(1)
	end
end

local function sampleOffset(RandomSource: Random, Distant: boolean): Vector3
	if not Distant then
		return Vector3.new(RandomSource:NextNumber(-NEAR_RADIUS, NEAR_RADIUS), 0, RandomSource:NextNumber(-NEAR_RADIUS, NEAR_RADIUS))
	end

	local Radius = RandomSource:NextNumber(NEAR_RADIUS, RAIN_RADIUS)
	local AlongEdge = RandomSource:NextNumber(-Radius, Radius)
	local Edge = if RandomSource:NextNumber() < 0.5 then -Radius else Radius
	return if RandomSource:NextNumber() < 0.5 then Vector3.new(Edge, 0, AlongEdge) else Vector3.new(AlongEdge, 0, Edge)
end

function RainController.Start(Template: Model): (() -> ())?
	local Top = Template:FindFirstChild("Top")
	local DropTemplate = Top and Top:FindFirstChildWhichIsA("ParticleEmitter")
	if not DropTemplate then
		return nil
	end

	local Bottom = Template:FindFirstChild("Bottom")
	local SplashTemplate = Bottom and Bottom:FindFirstChild("Splash") :: ParticleEmitter?
	local SoundTemplate = Bottom and Bottom:FindFirstChildWhichIsA("Sound")

	local Anchor = Instance.new("Part")
	Anchor.Name = "Rain"
	Anchor.Size = Vector3.one
	Anchor.Anchored = true
	Anchor.CanCollide = false
	Anchor.CanTouch = false
	Anchor.CanQuery = false
	Anchor.Transparency = 1

	local Samples: { Sample } = {}
	for _ = 1, NEAR_SAMPLES + DISTANT_SAMPLES do
		local Drop, DropPoint = createEmitter(DropTemplate, Anchor)
		Drop.EmissionDirection = Enum.NormalId.Bottom
		Drop.Speed = NumberRange.new(DROP_SPEED)
		Drop.Acceleration = Vector3.zero
		Drop.Drag = 0

		local Splash, SplashPoint
		if SplashTemplate then
			Splash, SplashPoint = createEmitter(SplashTemplate, Anchor)
			Splash.EmissionDirection = Enum.NormalId.Top
			Splash.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		end
		table.insert(Samples, { Drop = Drop, DropPoint = DropPoint, Splash = Splash, SplashPoint = SplashPoint })
	end

	local Camera = workspace.CurrentCamera
	if Camera then
		Anchor.Position = Camera.CFrame.Position
	end
	Anchor.Parent = workspace
	local Sound = if SoundTemplate then SoundTemplate:Clone() else nil
	if Sound then
		Sound.Parent = SoundService
		Sound:Play()
	end

	local RandomSource = Random.new()
	local Params = RaycastParams.new()
	local Elapsed = SAMPLE_INTERVAL
	local Connection = RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		local CurrentCamera = workspace.CurrentCamera
		if Elapsed < SAMPLE_INTERVAL or not CurrentCamera then
			return
		end
		Elapsed %= SAMPLE_INTERVAL

		local Position = CurrentCamera.CFrame.Position
		Anchor.Position = Position
		local Excluded: { Instance } = { Anchor }
		local Character = Players.LocalPlayer.Character
		if Character then
			table.insert(Excluded, Character)
		end
		RainExposure.ConfigureFilter(Params, Excluded)
		for Index, Entry in Samples do
			local Offset = sampleOffset(RandomSource, Index > NEAR_SAMPLES)
			emitSample(Entry, Position + Offset, Params)
		end
	end)

	return function()
		Connection:Disconnect()
		Anchor:Destroy()
		if Sound then
			Sound:Destroy()
		end
	end
end

return RainController
