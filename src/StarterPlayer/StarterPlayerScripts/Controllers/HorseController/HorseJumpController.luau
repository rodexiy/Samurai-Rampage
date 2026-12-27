local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseGrounding = require(ReplicatedStorage.Shared.HorseGrounding)
local HorseJumpArcController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseJumpArcController)
local Settings = HorseConfig.Jump
local Avoidance = HorseConfig.Steering.Avoidance
local HorseJumpController = {}
local MinimumFacing = math.cos(Settings.MaximumApproachAngle)
local MinimumInput = math.cos(Settings.MaximumInputAngle)

type Target = { Takeoff: Vector3, Height: number }
export type Launch = { Height: number, Speed: number }
export type State = {
	-- The obstacle ahead that the horse is going to jump, and where it leaves the ground.
	Target: Target?,
	RequestedAt: number,
	LandedAt: number,
	ScanElapsed: number,
	-- Horizontal speed kept until landing; nil on the ground.
	FlightSpeed: number?,
}

function HorseJumpController.Create(): State
	return { RequestedAt = -math.huge, LandedAt = -math.huge, ScanElapsed = Avoidance.ScanInterval }
end

function HorseJumpController.Request(State: State)
	State.RequestedAt = os.clock()
	State.ScanElapsed = Avoidance.ScanInterval
end

-- The body's position when the horse reaches a point ahead, following the ground on the way there.
local function GetTakeoff(Ground: HorseGrounding.State, Heading: Vector3, Distance: number): Vector3?
	local Position = Ground.Root.Position
	if Distance <= 0 then
		return Position
	end

	local Slack = Settings.TakeoffProbe + Distance * 0.5
	local Point = Position + Heading * Distance
	local Surface = HorseGrounding.CastGround(Ground, Point - Vector3.yAxis * Ground.Clearance, Slack, Slack)

	return if Surface then Vector3.new(Point.X, Surface.Position.Y + Ground.Clearance, Point.Z) else nil
end

local function FindTarget(Ground: HorseGrounding.State, Heading: Vector3, Speed: number): Target?
	local Distance = math.clamp(Speed * Avoidance.LookAheadTime, Avoidance.MinimumDistance, Avoidance.MaximumDistance)
	local Clearance, Normal = HorseGrounding.ScanMovement(Ground, Heading, Distance, Settings.TakeoffProbe)
	if not Normal or -Heading:Dot(HorseGrounding.HorizontalDirection(Normal)) < MinimumFacing then
		return nil
	end

	-- The lowest jump that clears it wins; a later takeoff suits deeper obstacles.
	for _, Height in Settings.Heights do
		local Rise = HorseJumpArcController.GetLaunchSpeed(Height) / Settings.Gravity
		for _, Lead in Settings.TakeoffLeads do
			local Approach = Clearance - (Speed * Rise * Lead - Ground.Root.Size.Z * 0.5)
			local Takeoff = GetTakeoff(Ground, Heading, Approach)
			if Takeoff and HorseJumpArcController.Check(Ground, Takeoff, Heading, Speed, Height) == "Clear" then
				return { Takeoff = Takeoff, Height = Height }
			end
		end
	end

	return nil
end

-- The player may jump into a river or off a ledge, but the horse refuses to jump into a wall.
local function FindFreeHeight(Ground: HorseGrounding.State, Heading: Vector3, Speed: number, Safe: boolean): number?
	local Fallback: number? = nil
	for _, Height in Settings.Heights do
		local Result = HorseJumpArcController.Check(Ground, Ground.Root.Position, Heading, Speed, Height)
		if Result == "Clear" then
			return Height
		elseif Result == "Unsafe" and not Safe then
			Fallback = Fallback or Height
		end
	end

	return Fallback
end

local function IsUrged(Heading: Vector3, Speed: number, Input: Vector3): boolean
	return Speed >= Settings.AutomaticSpeed and Input.Magnitude > 0.01 and Heading:Dot(Input.Unit) >= MinimumInput
end

-- Decides when the horse leaves the ground, by the player's request or on its own at high speed.
function HorseJumpController.Update(State: State, Ground: HorseGrounding.State, CurrentSpeed: number, Input: Vector3,
	DeltaTime: number): Launch?
	local Now = os.clock()
	local Heading = HorseGrounding.HorizontalDirection(Ground.Root.CFrame.LookVector)
	local Requested = Now - State.RequestedAt <= Settings.InputBuffer
	if not Ground.Grounded or CurrentSpeed < 0 or Now - State.LandedAt < Settings.Cooldown
		or not (Requested or IsUrged(Heading, CurrentSpeed, Input)) then
		State.Target = nil
		return nil
	end

	local Speed = math.max(CurrentSpeed, Settings.MinimumSpeed)
	State.ScanElapsed += DeltaTime
	if State.ScanElapsed >= Avoidance.ScanInterval then
		State.ScanElapsed = 0
		State.Target = FindTarget(Ground, Heading, Speed)
	end

	local Target = State.Target
	local Remaining = if Target then (Target.Takeoff - Ground.Root.Position):Dot(Heading) else 0
	local Arriving = Target ~= nil and Remaining <= Speed * DeltaTime * 0.5
	if Target and not Arriving and (not Requested or Remaining <= CurrentSpeed * Settings.InputBuffer) then
		if Requested then
			-- Pressed a little early: hold the jump until the right spot.
			State.RequestedAt = Now
		end
		return nil
	end
	if not Arriving and not Requested then
		return nil
	end

	local Height = FindFreeHeight(Ground, Heading, Speed, not Requested)
	State.Target = nil
	State.RequestedAt = -math.huge

	return if Height then { Height = Height, Speed = Speed } else nil
end

function HorseJumpController.Start(State: State, Ground: HorseGrounding.State, Launch: Launch)
	State.FlightSpeed = Launch.Speed
	HorseGrounding.Jump(Ground, HorseJumpArcController.GetLaunchSpeed(Launch.Height), Settings.Gravity)
end

-- The horizontal speed while in the air, or nil once the horse is back on the ground.
function HorseJumpController.GetFlightSpeed(State: State, Ground: HorseGrounding.State): number?
	if State.FlightSpeed and not HorseGrounding.IsJumping(Ground) then
		State.FlightSpeed = nil
		State.LandedAt = os.clock()
		State.ScanElapsed = Avoidance.ScanInterval
	end

	return State.FlightSpeed
end

return HorseJumpController
