local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

local HorseRiderStateController = {}
local RunningCharacters: { [Model]: boolean } = setmetatable({}, { __mode = "k" })
local Animations = ReplicatedStorage.Assets.Animations.Horse
local MountAnimations: { [string]: Animation } = {
	Left = Animations.HorseMountLeft,
	Right = Animations.HorseMountRight,
}

-- Jumps lean the torso about as much as the gallop they start from.
local function IsRunningPose(AnimationId: string): boolean
	if AnimationId == HorseConfig.RiderAnimations.Running then
		return true
	end

	for _, Name in HorseConfig.Animation.Jump.Clips.Rider do
		local Animation = Animations:FindFirstChild(Name) :: Animation?
		if Animation and Animation.AnimationId == AnimationId then
			return true
		end
	end
	return false
end

function HorseRiderStateController.GetMountAnimation(Side: string?): Animation?
	return if Side then MountAnimations[Side] else nil
end

function HorseRiderStateController.GetMountTrack(Animator: Animator, Clip: Animation): AnimationTrack?
	for _, Track in Animator:GetPlayingAnimationTracks() do
		if Track.Animation and Track.Animation.AnimationId == Clip.AnimationId then
			return Track
		end
	end

	return nil
end

function HorseRiderStateController.GetMountOffset(Animator: Animator, Clip: Animation): Vector3?
	local EndOffset = Clip:GetAttribute("EndOffset")
	local Track = HorseRiderStateController.GetMountTrack(Animator, Clip)
	if typeof(EndOffset) ~= "Vector3" or not Track then
		return nil
	end

	-- Keep the authored landing aligned with the saddle, including during the pose fade.
	return -EndOffset * Track.WeightCurrent
end

-- Where the torso is, from the seat, as the mounting animation of that side starts.
function HorseRiderStateController.GetStandFrame(Side: string): CFrame?
	local Clip = MountAnimations[Side]
	local EndOffset = Clip and Clip:GetAttribute("EndOffset")
	local Pose = HorseConfig.MountStartPoses[Side]
	if typeof(EndOffset) ~= "Vector3" or not Pose then
		return nil
	end

	return CFrame.new(-EndOffset) * Pose
end

function HorseRiderStateController.GetTorsoTransform(Animator: Animator): CFrame?
	local Settings = HorseConfig.RiderAnimations
	local IdleWeight, RunningWeight = 0, 0
	for _, Track in Animator:GetPlayingAnimationTracks() do
		local Animation = Track.Animation
		if Animation and Animation.AnimationId == Settings.Idle then
			IdleWeight += Track.WeightCurrent
		elseif Animation and IsRunningPose(Animation.AnimationId) then
			RunningWeight += Track.WeightCurrent
		end
	end

	local TotalWeight = IdleWeight + RunningWeight
	if TotalWeight <= 0 then
		return nil
	end

	return Settings.TorsoTransforms.Idle:Lerp(Settings.TorsoTransforms.Running, RunningWeight / TotalWeight)
end

function HorseRiderStateController.IsRunning(Character: Model): boolean
	local Root = Character.PrimaryPart
	if Character:GetAttribute("InHorse") ~= true or not Root then
		RunningCharacters[Character] = nil
		return false
	end

	-- The rider and horse share an assembly, so they have the same linear velocity.
	local Speed = (Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	local Settings = HorseConfig.RiderAnimations
	local Threshold = if RunningCharacters[Character] then Settings.RunningStopSpeed else Settings.RunningStartSpeed
	local Running = Speed >= Threshold
	RunningCharacters[Character] = Running

	return Running
end

return HorseRiderStateController
