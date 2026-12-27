local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseRiderStateController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseRiderStateController)

local HorseMountedAnimationController = {}
local Settings = HorseConfig.RiderAnimations
local JumpSettings = HorseConfig.Animation.Jump.Clips
local Animations = ReplicatedStorage.Assets.Animations.Horse

export type State = {
	Animator: Animator?,
	Idle: AnimationTrack?,
	Running: AnimationTrack?,
	Mount: AnimationTrack?,
	Jumps: { [string]: AnimationTrack }?,
	Active: AnimationTrack?,
}

local function LoadTrack(Animator: Animator, Animation: Animation): AnimationTrack
	local Track = Animator:LoadAnimation(Animation)
	Track.Looped = true
	-- Bow poses and shots override the keyed upper-body joints while riding continues.
	Track.Priority = Enum.AnimationPriority.Movement

	return Track
end

local function StopActive(State: State, Fade: number)
	local Active = State.Active
	if not Active then
		return
	end

	if not Active.Looped then
		-- Held on its last pose, or it could end in the middle of the fade.
		Active:AdjustSpeed(0)
	end
	Active:Stop(Fade)
end

local function LoadJumps(Animator: Animator): { [string]: AnimationTrack }?
	local Tracks: { [string]: AnimationTrack } = {}
	for Phase, Name in JumpSettings.Rider do
		local Animation = Animations:FindFirstChild(Name) :: Animation?
		if not Animation then
			return nil
		end

		Tracks[Phase] = LoadTrack(Animator, Animation)
		Tracks[Phase].Looped = Phase == "Fall"
	end

	return Tracks
end

-- Shows the rider's part of the jump. Returns false while there is none to show.
local function UpdateJump(State: State, Phase: string?, RiseTime: number): boolean
	local Track = if Phase and State.Jumps then State.Jumps[Phase] else nil
	if not Track or Track.Length <= 0 then
		return false
	end
	if State.Active == Track then
		return true
	end

	local Fade = JumpSettings.FadeTimes[Phase]
	StopActive(State, Fade)
	Track:Play(Fade, 1, if Phase == "Rise" then Track.Length / math.max(RiseTime, 0.05) else 1)
	State.Active = Track

	return true
end

-- How long the player's pose takes to become the one the animation starts in.
local function GetSettleTime(Character: Model, Side: string): number
	local Settle = HorseConfig.MountSettle
	local Entry = Character:GetAttribute("HorseMountEntry")
	local Stand = HorseRiderStateController.GetStandFrame(Side)
	local Distance = if typeof(Entry) == "CFrame" and Stand then (Entry.Position - Stand.Position).Magnitude else 0

	return math.clamp(Distance / Settle.GlideSpeed, Settle.MinimumTime, Settle.MaximumTime)
end

function HorseMountedAnimationController.Create(): State
	return {}
end

function HorseMountedAnimationController.Reset(State: State)
	for _, Track in { State.Idle, State.Running, State.Mount } do
		Track:Stop(0)
		Track:Destroy()
	end

	for _, Track in State.Jumps or {} do
		Track:Stop(0)
		Track:Destroy()
	end

	State.Animator = nil
	State.Jumps = nil
	State.Idle = nil
	State.Running = nil
	State.Mount = nil
	State.Active = nil
end

function HorseMountedAnimationController.Update(State: State, Character: Model?, Horse: Model?, JumpPhase: string?,
	RiseTime: number): boolean
	local Running = Character ~= nil and HorseRiderStateController.IsRunning(Character)
	local Root = Horse and Horse.PrimaryPart
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	if not Horse or not Horse:IsDescendantOf(workspace) or not Root or not Character
		or Character:GetAttribute("InHorse") ~= true or not Humanoid or Humanoid.Health <= 0 or not Animator
	then
		HorseMountedAnimationController.Reset(State)
		return false
	end

	if State.Animator ~= Animator then
		HorseMountedAnimationController.Reset(State)
		State.Animator = Animator
		State.Idle = LoadTrack(Animator, Animations.HorseMountedIdle)
		State.Running = LoadTrack(Animator, Animations.HorseMountedRunning)
		State.Jumps = LoadJumps(Animator)
	end

	if not State.Mount then
		local Side = Character:GetAttribute("HorseMountSide")
		local Clip = HorseRiderStateController.GetMountAnimation(Side)
		if Clip then
			local Mount = Animator:LoadAnimation(Clip)
			Mount.Looped = false
			Mount.Priority = Enum.AnimationPriority.Action4
			State.Mount = Mount
			-- Held on its first frame while it fades in (HorseRiderController brings the body along).
			Mount:Play(GetSettleTime(Character, Side), 1, 0)
		end
	end

	local Mounting = State.Mount ~= nil and State.Mount.IsPlaying
	if Mounting and State.Mount and State.Mount.Speed == 0 then
		if State.Mount.WeightCurrent < 0.999 then
			return true
		end
		State.Mount:AdjustSpeed(1)
	end

	if not Mounting and UpdateJump(State, JumpPhase, RiseTime) then
		return false
	end

	local Track = if Running and not Mounting then State.Running else State.Idle
	if State.Active ~= Track then
		StopActive(State, Settings.FadeTime)
		State.Active = Track
	end

	if Track and not Track.IsPlaying then
		Track:Play(Settings.FadeTime)
	end
	return Mounting
end

return HorseMountedAnimationController
