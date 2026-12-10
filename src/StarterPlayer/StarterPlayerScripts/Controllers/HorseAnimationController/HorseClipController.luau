local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local Settings = HorseConfig.Animation.Clips
local Grazing = Settings.Grazing
local Randomizer = Random.new()
local HorseClipController = {}

export type Locomotion = "Walk" | "Run"
type Clip = Locomotion | "Grazing"
export type State = {
	Model: Model,
	Tracks: { [Clip]: AnimationTrack },
	Active: Clip?,
	NextGraze: number?,
	GrazeEnd: number,
	NextGroundCheck: number,
	FadeEnd: number,
}

local Animations: { [Clip]: Animation } = {}
for Name, Asset in { Walk = Settings.Walk.Asset, Run = Settings.Run.Asset, Grazing = Grazing.Asset } do
	local Animation = Instance.new("Animation")
	Animation.Name = Name
	Animation.AnimationId = Asset
	Animations[Name] = Animation
end

function HorseClipController.Create(Model: Model): State
	return { Model = Model, Tracks = {}, GrazeEnd = 0, NextGroundCheck = 0, FadeEnd = 0 }
end

local function GetTrack(State: State, Name: Clip): AnimationTrack?
	local Track = State.Tracks[Name]
	if Track then
		return Track
	end

	local Controller = State.Model:FindFirstChildWhichIsA("AnimationController")
	local Animator = Controller and Controller:FindFirstChildWhichIsA("Animator")
	if not Animator then
		return nil
	end

	local Loaded = Animator:LoadAnimation(Animations[Name])
	Loaded.Looped = Name ~= "Grazing"
	State.Tracks[Name] = Loaded
	return Loaded
end

local function StopTracks(State: State)
	for _, Track in State.Tracks do
		if Track.IsPlaying or Track.WeightCurrent > 0 then
			Track:Stop(0)
		end
	end
	State.Active = nil
	State.FadeEnd = 0
end

function HorseClipController.Stop(State: State)
	StopTracks(State)
	State.NextGraze = nil
end

local function IsOnGrass(Model: Model, Root: BasePart, Params: RaycastParams, Scale: number): boolean
	local Clearance = Model:GetAttribute("GroundClearance")
	local Depth = (if typeof(Clearance) == "number" then Clearance else Root.Size.Y * 0.5) + Grazing.GroundTolerance * Scale
	local Hit = workspace:Raycast(Root.Position, -Vector3.yAxis * Depth, Params)

	return Hit ~= nil and Hit.Instance == workspace.Terrain and Hit.Material == Enum.Material.Grass
end

local function WantsGrazing(State: State, Root: BasePart, Params: RaycastParams, Scale: number, Now: number): boolean
	if State.Active == "Grazing" then
		if Now >= State.GrazeEnd then
			return false
		end
		if Now < State.NextGroundCheck then
			return true
		end

		State.NextGroundCheck = Now + Grazing.GroundCheckInterval
		return IsOnGrass(State.Model, Root, Params, Scale)
	end

	local NextGraze = State.NextGraze
	if not NextGraze then
		State.NextGraze = Now + Randomizer:NextNumber(Grazing.MinimumDelay, Grazing.MaximumDelay)
	elseif Now >= NextGraze then
		State.NextGraze = Now + Grazing.RetryInterval
		return IsOnGrass(State.Model, Root, Params, Scale)
	end

	return false
end

-- A negative speed means the horse is backing up, so the stride plays in reverse.
local function GetPlaybackSpeed(Name: Clip, Speed: number, Scale: number): number
	if Name == "Grazing" then
		return 1
	end

	local Rate = math.clamp(math.abs(Speed) / (Settings[Name].Speed * Scale), 0.3, 1.85)
	return if Speed < 0 then -Rate else Rate
end

function HorseClipController.Update(State: State, Root: BasePart, Params: RaycastParams, Now: number, Locomotion: Locomotion?,
	Resting: boolean, Speed: number, Scale: number): boolean
	local CanGraze = Resting and State.Model:GetAttribute("RiderUserId") == nil and State.Model:GetAttribute("PassengerUserId") == nil
		and Root.AssemblyLinearVelocity.Magnitude <= HorseConfig.Animation.MoveThreshold * Scale
	local Desired: Clip? = Locomotion
	if not CanGraze then
		State.NextGraze = nil
	elseif WantsGrazing(State, Root, Params, Scale, Now) then
		Desired = "Grazing"
	end

	local Active = State.Active
	local Current = Active and State.Tracks[Active]
	if Active and Active == Desired and Current and Current.IsPlaying then
		Current:AdjustSpeed(GetPlaybackSpeed(Active, Speed, Scale))
		return true
	end

	local Incoming = Desired and GetTrack(State, Desired)
	if Incoming and Incoming.Length > 0 and Desired then
		local Fade = if Desired == "Grazing" then Grazing.LowerHeadTime else Settings.FadeTime
		if Current and Current ~= Incoming then
			Current:Stop(Fade)
		end

		Incoming:Play(Fade, 1, GetPlaybackSpeed(Desired, Speed, Scale))
		State.Active = Desired
		State.FadeEnd = 0
		if Desired == "Grazing" then
			State.GrazeEnd = Now + Incoming.Length - Grazing.RaiseHeadTime
			State.NextGroundCheck = Now + Grazing.GroundCheckInterval
			State.NextGraze = Now + Incoming.Length + Randomizer:NextNumber(Grazing.MinimumDelay, Grazing.MaximumDelay)
		end
		return true
	end

	if Current and Current.IsPlaying and Locomotion and Active ~= "Grazing" and Active then
		Current:AdjustSpeed(GetPlaybackSpeed(Active, Speed, Scale))
		return true
	end
	if CanGraze and Active == "Grazing" and Current and Current.IsPlaying then
		Current:Stop(Grazing.RaiseHeadTime)
		State.Active = nil
		State.FadeEnd = Now + Grazing.RaiseHeadTime
	end
	if CanGraze and Now < State.FadeEnd then
		return true
	end
	if State.Active or State.FadeEnd > 0 then
		StopTracks(State)
	end

	return false
end

function HorseClipController.GetFootCycle(State: State, Prefix: string): number?
	local Name = State.Active
	if Name == "Walk" or Name == "Run" then
		local Track = State.Tracks[Name]
		return (Track.TimePosition / Track.Length - Settings[Name].Footfalls[Prefix]) % 1
	end

	return nil
end

function HorseClipController.Destroy(State: State)
	StopTracks(State)
	for _, Track in State.Tracks do
		Track:Destroy()
	end
end

return HorseClipController
