local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseRiderStateController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseRiderStateController)

local HorseRiderController = {}

export type State = {
	Joint: Weld?,
	Rest: CFrame?,
	IsPassenger: boolean?,
	Mounting: boolean?,
	-- Whether the rider's body already is where the mounting animation starts, and where it came from.
	Settled: boolean?,
	Body: CFrame?,
}

function HorseRiderController.Create(IsPassenger: boolean?): State
	return { IsPassenger = IsPassenger }
end

function HorseRiderController.Reset(State: State)
	if State.Joint and State.Joint.Parent and State.Rest then
		State.Joint.C0 = State.Rest
	end
	State.Joint = nil
	State.Rest = nil
	State.Mounting = false
	State.Settled = false
	State.Body = nil
end

-- The torso from the root, as posed on this frame.
local function GetBodyPose(RiderRoot: BasePart): CFrame
	local Joint = RiderRoot:FindFirstChild("RootJoint")
	return if Joint and Joint:IsA("Motor6D") then Joint.C0 * Joint.Transform * Joint.C1:Inverse() else CFrame.identity
end

-- The weld takes the root to the saddle at once. Until the mounting animation has faded in, this keeps
-- the body where the rider stood and brings it to where the animation starts. The root, from the seat.
local function Settle(State: State, Character: Model, RiderRoot: BasePart, Track: AnimationTrack?): CFrame?
	local Entry = Character:GetAttribute("HorseMountEntry")
	local MountedAt = Character:GetAttribute("HorseMountTime")
	local Side = Character:GetAttribute("HorseMountSide")
	local Stand = if typeof(Side) == "string" then HorseRiderStateController.GetStandFrame(Side) else nil
	local Weight = if Track then Track.WeightCurrent else 0
	if State.Settled or typeof(Entry) ~= "CFrame" or typeof(MountedAt) ~= "number" or not Stand or Weight >= 0.999
		or workspace:GetServerTimeNow() - MountedAt > HorseConfig.MountSettle.Timeout then
		State.Settled = true
		return nil
	end

	local Pose = GetBodyPose(RiderRoot)
	if Weight <= 0 then
		State.Body = Entry * Pose
		return Entry
	end
	return (State.Body or Entry):Lerp(Stand, Weight) * Pose:Inverse()
end

function HorseRiderController.Update(State: State, Model: Model, SaddleMotion: CFrame)
	local Root = Model.PrimaryPart
	local Joint = Root and Root:FindFirstChild(if State.IsPassenger then "PassengerWeld" else "RiderWeld")
	local Occupant = Model:GetAttribute(if State.IsPassenger then "PassengerUserId" else "RiderUserId")
	local RiderRoot = if Joint and Joint:IsA("Weld") then Joint.Part1 else nil
	if typeof(Occupant) ~= "number" or not Root or not Joint or not Joint:IsA("Weld")
		or Joint.Part0 ~= Root or not RiderRoot or not RiderRoot:IsDescendantOf(workspace)
	then
		HorseRiderController.Reset(State)
		return
	end

	if State.Joint ~= Joint then
		HorseRiderController.Reset(State)
		State.Joint = Joint
		State.Rest = Joint.C0
	end
	if State.Rest then
		-- Follow the animated saddle, including the spine's flexion and the body motion.
		local Seat = SaddleMotion * State.Rest
		State.Mounting = false
		local Character = RiderRoot.Parent
		local Clip = Character and HorseRiderStateController.GetMountAnimation(Character:GetAttribute("HorseMountSide"))
		if Clip and Character then
			local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
			local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
			local Track = Animator and HorseRiderStateController.GetMountTrack(Animator, Clip)
			local Settling = Settle(State, Character :: Model, RiderRoot, Track)
			local Offset = Animator and HorseRiderStateController.GetMountOffset(Animator, Clip)
			if Settling then
				State.Mounting = true
				Seat *= Settling
			elseif Offset then
				State.Mounting = true
				Seat *= CFrame.new(Offset)
			end
		end
		Joint.C0 = Seat
	end
end

return HorseRiderController
