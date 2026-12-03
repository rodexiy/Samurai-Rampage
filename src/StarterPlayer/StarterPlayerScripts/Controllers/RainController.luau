local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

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
local AUDIO_SAMPLE_INTERVAL = 0.25
local INDOOR_VOLUME = 0.4
local INDOOR_HIGH_GAIN = -16
local INDOOR_MID_GAIN = -6
local MIX_TRANSITION = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ROOF_RAY = Vector3.yAxis * 64
local COVER_SAMPLE_OFFSETS = {
	Vector3.zero,
	Vector3.xAxis * 6,
	-Vector3.xAxis * 6,
	Vector3.zAxis * 6,
	-Vector3.zAxis * 6,
}

type Sample = {
	Drop: ParticleEmitter,
	DropPoint: Attachment,
	Splash: ParticleEmitter?,
	SplashPoint: Attachment?,
}

local function configureFilter(Params: RaycastParams, Anchor: BasePart, Character: Model?)
	local Excluded: { Instance } = { Anchor }
	if Character then
		table.insert(Excluded, Character)
	end
	RainExposure.ConfigureFilter(Params, Excluded)
end

local function getListenerPosition(Character: Model?, Camera: Camera?): Vector3?
	if Character then
		local Head = Character:FindFirstChild("Head")
		if Head and Head:IsA("BasePart") then
			return Head.Position
		end
		if Character.PrimaryPart then
			return Character.PrimaryPart.Position
		end
	end

	return if Camera then Camera.CFrame.Position else nil
end

local function getCoverage(Position: Vector3, Params: RaycastParams): number
	local Covered = 0
	for _, Offset in COVER_SAMPLE_OFFSETS do
		if workspace:Raycast(Position + Offset, ROOF_RAY, Params) then
			Covered += 1
		end
	end
	return Covered / #COVER_SAMPLE_OFFSETS
end

local function startAudio(
	Template: Sound,
	Position: Vector3?,
	Params: RaycastParams
): ((Vector3) -> (), () -> ())
	local Sound = Template:Clone()
	local Equalizer = Instance.new("EqualizerSoundEffect")
	Equalizer.Name = "RainMuffle"
	Equalizer.LowGain = 0
	Equalizer.Parent = Sound

	local OutdoorVolume = Sound.Volume
	local Coverage = if Position then getCoverage(Position, Params) else 0
	local VolumeTween: Tween?
	local EqualizerTween: Tween?

	local function volumeFor(Cover: number): number
		return OutdoorVolume * (1 + (INDOOR_VOLUME - 1) * Cover)
	end

	Sound.Volume = volumeFor(Coverage)
	Equalizer.HighGain = INDOOR_HIGH_GAIN * Coverage
	Equalizer.MidGain = INDOOR_MID_GAIN * Coverage
	Sound.Parent = SoundService
	Sound:Play()

	local function update(Listener: Vector3)
		local Target = getCoverage(Listener, Params)
		if Target == Coverage then
			return
		end
		Coverage = Target

		if VolumeTween then
			VolumeTween:Cancel()
		end
		if EqualizerTween then
			EqualizerTween:Cancel()
		end
		VolumeTween = TweenService:Create(Sound, MIX_TRANSITION, { Volume = volumeFor(Target) })
		EqualizerTween = TweenService:Create(Equalizer, MIX_TRANSITION, {
			HighGain = INDOOR_HIGH_GAIN * Target,
			MidGain = INDOOR_MID_GAIN * Target,
		})
		VolumeTween:Play()
		EqualizerTween:Play()
	end

	local function stop()
		if VolumeTween then
			VolumeTween:Cancel()
		end
		if EqualizerTween then
			EqualizerTween:Cancel()
		end
		Sound:Destroy()
	end

	return update, stop
end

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

	local RandomSource = Random.new()
	local Params = RaycastParams.new()
	local Player = Players.LocalPlayer
	local UpdateSound: ((Vector3) -> ())?
	local StopSound: (() -> ())?
	if SoundTemplate then
		configureFilter(Params, Anchor, Player.Character)
		UpdateSound, StopSound = startAudio(SoundTemplate, getListenerPosition(Player.Character, Camera), Params)
	end

	local Elapsed = SAMPLE_INTERVAL
	local AudioElapsed = 0
	local Connection = RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		AudioElapsed += DeltaTime
		local CurrentCamera = workspace.CurrentCamera
		local UpdateVisuals = CurrentCamera ~= nil and Elapsed >= SAMPLE_INTERVAL
		local SampleAudio = UpdateSound ~= nil and AudioElapsed >= AUDIO_SAMPLE_INTERVAL
		if not UpdateVisuals and not SampleAudio then
			return
		end

		local Character = Player.Character
		configureFilter(Params, Anchor, Character)
		if SampleAudio and UpdateSound then
			AudioElapsed %= AUDIO_SAMPLE_INTERVAL
			local Listener = getListenerPosition(Character, CurrentCamera)
			if Listener then
				UpdateSound(Listener)
			end
		end

		if UpdateVisuals and CurrentCamera then
			Elapsed %= SAMPLE_INTERVAL
			local Position = CurrentCamera.CFrame.Position
			Anchor.Position = Position
			for Index, Entry in Samples do
				local Offset = sampleOffset(RandomSource, Index > NEAR_SAMPLES)
				emitSample(Entry, Position + Offset, Params)
			end
		end
	end)

	return function()
		Connection:Disconnect()
		Anchor:Destroy()
		if StopSound then
			StopSound()
		end
	end
end

return RainController
