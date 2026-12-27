local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local Settings = HorseConfig.Animation.Jump
local HorseJumpPoseController = {}

export type Phase = "Rise" | "Fall" | "Land"
type Key = { number }
export type State = {
	-- Seconds since takeoff; nil on the ground.
	Elapsed: number?,
	Duration: number,
	LandedElapsed: number,
	SeenJump: number?,
	-- How much of the gait's own body motion the jump replaces.
	Weight: number,
	Pitch: number,
	NeckPitch: number,
	Offset: number,
}

function HorseJumpPoseController.Create(): State
	return { Duration = 1, LandedElapsed = math.huge, Weight = 0, Pitch = 0, NeckPitch = 0, Offset = 0 }
end

function HorseJumpPoseController.Start(State: State, Duration: number)
	State.Elapsed = 0
	State.Duration = Duration
end

-- The local driver starts its own jump at once; everyone else hears about it from the server.
local function ReadRemoteJump(State: State, Model: Model)
	local Id = Model:GetAttribute("JumpId") or 0
	local Duration = Model:GetAttribute("JumpDuration")
	local IsNew = State.SeenJump ~= nil and State.SeenJump ~= Id
	State.SeenJump = Id
	if IsNew and typeof(Duration) == "number" and Model:GetAttribute("RiderUserId") ~= Players.LocalPlayer.UserId then
		HorseJumpPoseController.Start(State, Duration)
	end
end

local function IsNearGround(Model: Model, Root: BasePart, Scale: number, Params: RaycastParams): boolean
	local Clearance = Model:GetAttribute("GroundClearance")
	local HalfLength = Model:GetAttribute("GroundHalfLength")
	if typeof(Clearance) ~= "number" or typeof(HalfLength) ~= "number" then
		return true
	end

	-- Both ends need ground below them, or the obstacle under the belly would end the jump.
	local Down = -Vector3.yAxis * (Clearance + Settings.LandingHeight * Scale)
	for _, Side in { -1, 1 } do
		if not workspace:Raycast(Root.Position + Root.CFrame.LookVector * HalfLength * Side, Down, Params) then
			return false
		end
	end

	return true
end

local function HasLanded(State: State, Elapsed: number, Model: Model, Root: BasePart, Scale: number, Params: RaycastParams): boolean
	if Elapsed > State.Duration + Settings.MaximumFall then
		return true
	end
	if Elapsed >= State.Duration * Settings.RestStart and Root.AssemblyLinearVelocity.Y > -Settings.RestSpeed then
		return true
	end

	return Elapsed >= State.Duration * Settings.LandingStart and IsNearGround(Model, Root, Scale, Params)
end

function HorseJumpPoseController.GetRiseTime(State: State): number
	return State.Duration * 0.5
end

-- Which part of the jump is playing; nil once the landing is over.
function HorseJumpPoseController.GetPhase(State: State): Phase?
	local Clips = Settings.Clips
	if State.Elapsed then
		return if State.Elapsed < HorseJumpPoseController.GetRiseTime(State) * Clips.RiseEnd then "Rise" else "Fall"
	end

	return if State.LandedElapsed < Clips.LandTime then "Land" else nil
end

function HorseJumpPoseController.GetAlpha(State: State): number
	return math.clamp((State.Elapsed or 0) / State.Duration, 0, 1)
end

-- Returns whether the horse is in the air.
function HorseJumpPoseController.Update(State: State, Model: Model, Root: BasePart, Scale: number, Params: RaycastParams,
	DeltaTime: number): boolean
	ReadRemoteJump(State, Model)
	State.LandedElapsed += DeltaTime
	if State.Elapsed then
		State.Elapsed += DeltaTime
		if HasLanded(State, State.Elapsed, Model, Root, Scale, Params) then
			State.Elapsed = nil
			State.LandedElapsed = 0
		end
	end

	local Airborne = State.Elapsed ~= nil
	local Alpha = HorseJumpPoseController.GetAlpha(State)
	-- Nose up on the way up, level at the top and down on the way down.
	local Pitch = if not Airborne then 0
		elseif Alpha < 0.5 then Settings.TakeoffPitch * math.cos(Alpha * math.pi)
		else -Settings.LandingPitch * math.cos(Alpha * math.pi)
	local NeckPitch = if Airborne then Settings.NeckPitch * math.sin(Alpha * math.pi) else 0
	local Response = 1 - math.exp(-Settings.PitchResponse * DeltaTime)
	State.Weight += ((if Airborne then 1 else 0) - State.Weight) * Response
	State.Pitch += (Pitch - State.Pitch) * Response
	State.NeckPitch += (NeckPitch - State.NeckPitch) * Response
	-- The legs give in for a moment when they take the weight.
	State.Offset = if State.LandedElapsed < Settings.LandingDuration
		then -Settings.LandingDip * Scale * math.sin(State.LandedElapsed / Settings.LandingDuration * math.pi) else 0

	return Airborne
end

local function Sample(Keys: { Key }, Alpha: number): (number, number)
	for Index = 2, #Keys do
		local From, To = Keys[Index - 1], Keys[Index]
		if Alpha <= To[1] then
			local Blend = (Alpha - From[1]) / (To[1] - From[1])
			Blend = Blend * Blend * (3 - 2 * Blend)
			return From[2] + (To[2] - From[2]) * Blend, From[3] + (To[3] - From[3]) * Blend
		end
	end

	local Last = Keys[#Keys]
	return Last[2], Last[3]
end

-- Where a hoof goes, from the horse's root.
function HorseJumpPoseController.GetFootPosition(State: State, Rest: Vector3, Front: boolean, Scale: number): Vector3
	local Delay = if Rest.X > 0 then Settings.SideDelay else 0
	local Alpha = math.max(0, HorseJumpPoseController.GetAlpha(State) - Delay)
	local Up, Forward = Sample(if Front then Settings.Front else Settings.Back, Alpha)

	return CFrame.Angles(State.Pitch, 0, 0) * (Rest + Vector3.new(0, Up, -Forward) * Scale)
end

-- The forelegs fold under the chest after takeoff and open again to land.
function HorseJumpPoseController.GetFrontFold(State: State): number
	return Settings.FrontFold * math.clamp(math.sin(math.min(1, HorseJumpPoseController.GetAlpha(State) * 1.25) * math.pi) * 1.4, 0, 1)
end

return HorseJumpPoseController
