local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local Settings = HorseConfig.Animation.Jump.Clips
local Animations = ReplicatedStorage.Assets.Animations.Horse
local HorseJumpClipController = {}

export type Phase = "Rise" | "Fall" | "Land"
type Pose = { [Bone]: CFrame }
export type State = {
	Model: Model,
	Original: Pose,
	LegBones: { [Bone]: boolean },
	Tracks: { [Phase]: AnimationTrack }?,
	Active: Phase?,
	-- The pose the tracks wrote on this frame, mixed into the procedural one by weight.
	Pose: Pose?,
	BodyWeight: number,
	LegWeight: number,
}

function HorseJumpClipController.Create(Model: Model, Original: Pose): State
	return { Model = Model, Original = Original, LegBones = {}, BodyWeight = 0, LegWeight = 0 }
end

local function LoadTracks(State: State): { [Phase]: AnimationTrack }?
	local Controller = State.Model:FindFirstChildWhichIsA("AnimationController")
	local Animator = Controller and Controller:FindFirstChildWhichIsA("Animator")
	if not Animator then
		return nil
	end

	local Tracks: { [Phase]: AnimationTrack } = {}
	for Phase, Name in Settings.Horse do
		local Animation = Animations:FindFirstChild(Name) :: Animation?
		if not Animation then
			return nil
		end

		local Track = Animator:LoadAnimation(Animation)
		Track.Looped = Phase == "Fall"
		Track.Priority = Enum.AnimationPriority.Action
		Tracks[Phase :: Phase] = Track
	end
	return Tracks
end

local function IsReady(State: State): boolean
	if not State.Tracks then
		return false
	end

	for _, Track in State.Tracks do
		if Track.Length <= 0 then
			return false
		end
	end
	return true
end

local function RestorePose(State: State)
	for Bone, Transform in State.Original do
		if Bone.Parent then
			Bone.Transform = Transform
		end
	end
end

function HorseJumpClipController.Stop(State: State)
	if State.Active and State.Tracks then
		for _, Track in State.Tracks do
			Track:Stop(0)
		end
		RestorePose(State)
	end

	State.Active = nil
	State.Pose = nil
	State.BodyWeight, State.LegWeight = 0, 0
end

-- Reads what the tracks wrote since the last frame, before the procedural pose replaces it.
function HorseJumpClipController.Capture(State: State)
	local Track = State.Active and State.Tracks and State.Tracks[State.Active]
	if not Track then
		return
	end

	if Track.IsPlaying then
		local Pose: Pose = {}
		for Bone in State.Original do
			Pose[Bone] = Bone.Transform
		end
		State.Pose = Pose
	end
	RestorePose(State)
end

local function Play(State: State, Phase: Phase, RiseTime: number)
	local Tracks = State.Tracks
	if not Tracks or State.Active == Phase then
		return
	end

	-- The first clip needs no fade of its own, since its weight over the gallop already grows from zero.
	local Previous = State.Active and Tracks[State.Active]
	local Fade = if Previous then Settings.FadeTimes[Phase] else 0
	if Previous then
		-- Held on its last pose, or it could end in the middle of the fade.
		Previous:AdjustSpeed(0)
		Previous:Stop(Fade)
	end

	local Track = Tracks[Phase]
	Track:Play(Fade, 1, if Phase == "Rise" then Track.Length / math.max(RiseTime, 0.05) else 1)
	State.Active = Phase
end

local function Approach(Value: number, Goal: number, Step: number): number
	return if Value < Goal then math.min(Goal, Value + Step) else math.max(Goal, Value - Step)
end

-- The legs return to the ground solver at once, while the body keeps the landing a little longer.
local function UpdateWeights(State: State, Phase: Phase?, DeltaTime: number)
	if Phase == "Rise" or Phase == "Fall" then
		local Step = DeltaTime / Settings.FadeInTime
		State.BodyWeight = Approach(State.BodyWeight, 1, Step)
		State.LegWeight = Approach(State.LegWeight, 1, Step)
		return
	end

	State.LegWeight = Approach(State.LegWeight, 0, DeltaTime / Settings.LegFadeOutTime)
	if not Phase then
		State.BodyWeight = Approach(State.BodyWeight, 0, DeltaTime / Settings.FadeOutTime)
	end
end

function HorseJumpClipController.Update(State: State, Phase: Phase?, RiseTime: number, DeltaTime: number)
	-- Loaded while the horse has a rider, so the clips are ready before its first jump.
	if not State.Tracks and State.Model:GetAttribute("RiderUserId") ~= nil then
		State.Tracks = LoadTracks(State)
	end

	-- A jump that started without the clips keeps the procedural pose until it ends.
	if Phase and (State.Active or Phase == "Rise") and IsReady(State) then
		Play(State, Phase, RiseTime)
	end
	if not State.Active then
		return
	end

	if State.Pose then
		UpdateWeights(State, Phase, DeltaTime)
	end
	if not Phase and State.BodyWeight <= 0 and State.LegWeight <= 0 then
		HorseJumpClipController.Stop(State)
	end
end

local function Mix(Bone: Bone, Target: CFrame, Weight: number)
	local Alpha = Weight * Weight * (3 - 2 * Weight)
	Bone.Transform = Bone.Transform:Lerp(Target, Alpha)
end

-- Returns whether the clips changed the body.
function HorseJumpClipController.BlendBody(State: State): boolean
	if not State.Pose or State.BodyWeight <= 0 then
		return false
	end

	for Bone, Transform in State.Pose do
		if not State.LegBones[Bone] then
			Mix(Bone, Transform, State.BodyWeight)
		end
	end
	return true
end

-- Returns whether the clips changed the legs.
function HorseJumpClipController.BlendLegs(State: State): boolean
	if not State.Pose or State.LegWeight <= 0 then
		return false
	end

	for Bone in State.LegBones do
		Mix(Bone, State.Pose[Bone], State.LegWeight)
	end
	return true
end

function HorseJumpClipController.Destroy(State: State)
	HorseJumpClipController.Stop(State)
	if State.Tracks then
		for _, Track in State.Tracks do
			Track:Destroy()
		end
	end
end

return HorseJumpClipController
