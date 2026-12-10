local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

local Settings = HorseConfig.CameraFollow
local HorseCameraFollowController = {}
local ManualUntil = 0
local LastLook: Vector3? = nil

local function SignedYaw(From: Vector3, To: Vector3): number
	local FlatFrom = From * Vector3.new(1, 0, 1)
	local FlatTo = To * Vector3.new(1, 0, 1)
	if FlatFrom.Magnitude < 0.001 or FlatTo.Magnitude < 0.001 then
		return 0
	end

	FlatFrom, FlatTo = FlatFrom.Unit, FlatTo.Unit
	return math.atan2(FlatFrom:Cross(FlatTo).Y, math.clamp(FlatFrom:Dot(FlatTo), -1, 1))
end

-- The native camera only turns from player input, so any turn since our last frame is a manual look.
local function DetectManualLook(Look: Vector3, Now: number)
	if LastLook and math.abs(SignedYaw(LastLook, Look)) > Settings.ManualThreshold then
		ManualUntil = Now + Settings.ManualDelay
	end
end

function HorseCameraFollowController.Reset()
	LastLook = nil
end

-- Swings the camera around its focus towards the horse's heading, faster as the horse speeds up.
function HorseCameraFollowController.Apply(Pose: CFrame, Focus: Vector3, Mount: CFrame, Speed: number, DeltaTime: number): CFrame
	local Now = os.clock()
	DetectManualLook(Pose.LookVector, Now)

	local Strength = math.clamp((Speed - Settings.MinimumSpeed) / (Settings.FullSpeed - Settings.MinimumSpeed), 0, 1)
	if Strength <= 0 or Now < ManualUntil then
		LastLook = Pose.LookVector
		return Pose
	end

	local Alpha = 1 - math.exp(-Settings.Response * Strength * math.max(DeltaTime, 0))
	local Rotation = CFrame.Angles(0, SignedYaw(Pose.LookVector, Mount.LookVector) * Alpha, 0)
	local Result = CFrame.new(Focus + Rotation:VectorToWorldSpace(Pose.Position - Focus)) * Rotation * Pose.Rotation

	LastLook = Result.LookVector
	return Result
end

return HorseCameraFollowController
