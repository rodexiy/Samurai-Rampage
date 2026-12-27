local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseGrounding = require(ReplicatedStorage.Shared.HorseGrounding)
local Settings = HorseConfig.Jump
local HorseJumpArcController = {}

-- Clear: lands on safe ground. Unsafe: nothing in the way, but no good place to land. Blocked: hits something.
export type Result = "Clear" | "Unsafe" | "Blocked"

function HorseJumpArcController.GetLaunchSpeed(Height: number): number
	return math.sqrt(2 * Settings.Gravity * Height)
end

function HorseJumpArcController.GetDuration(Height: number): number
	return 2 * HorseJumpArcController.GetLaunchSpeed(Height) / Settings.Gravity
end

local function IsBlocked(Ground: HorseGrounding.State, Position: Vector3, Rotation: CFrame, Travel: Vector3, FloorY: number): boolean
	-- The box reaches below the body, down to the tucked legs.
	local Size = Ground.Root.Size + Vector3.yAxis * Settings.LegClearance
	local Offset = Vector3.yAxis * Settings.LegClearance * 0.5
	local Hit = workspace:Blockcast(CFrame.new(Position - Offset) * Rotation, Size, Travel, Ground.ObstacleParams)
	if not Hit then
		return false
	end

	-- The ground the horse leaves or lands on is not an obstacle, unlike the top of a fence.
	return not HorseGrounding.IsWalkable(Hit.Normal) or Hit.Position.Y > FloorY + Settings.FloorTolerance
end

local function CanLand(Ground: HorseGrounding.State, Surface: RaycastResult, Position: Vector3, Heading: Vector3,
	Speed: number, FloorY: number): boolean
	local Rise = Surface.Position.Y - FloorY
	if not HorseGrounding.IsWalkable(Surface.Normal) or Rise > Settings.MaximumRise or Rise < -Settings.MaximumDrop then
		return false
	end

	local Standing = Vector3.new(Position.X, Surface.Position.Y + Ground.Clearance + Settings.FloorTolerance, Position.Z)
	local Distance = math.max(Settings.MinimumRunOut, Speed * Settings.RunOutTime)
	local Hit = workspace:Blockcast(CFrame.new(Standing) * CFrame.lookAt(Vector3.zero, Heading), Ground.Root.Size,
		Heading * Distance, Ground.ObstacleParams)

	return Hit == nil or HorseGrounding.IsWalkable(Hit.Normal)
end

-- Follows the whole jump from Start, the position of the horse's body when it leaves the ground.
function HorseJumpArcController.Check(Ground: HorseGrounding.State, Start: Vector3, Heading: Vector3, Speed: number,
	Height: number): Result
	local LaunchSpeed = HorseJumpArcController.GetLaunchSpeed(Height)
	local Rotation = CFrame.lookAt(Vector3.zero, Heading)
	local FloorY = Start.Y - Ground.Clearance
	local Position = Start

	for Index = 1, math.ceil(Settings.MaximumDuration / Settings.SampleTime) do
		local Time = Index * Settings.SampleTime
		local Next = Start + Heading * Speed * Time
			+ Vector3.yAxis * (LaunchSpeed * Time - Settings.Gravity * Time * Time * 0.5)
		if IsBlocked(Ground, Position, Rotation, Next - Position, FloorY) then
			return "Blocked"
		end

		if Next.Y < Position.Y then
			local Fall = Position.Y - Next.Y
			local Surface, Water = HorseGrounding.CastGround(Ground, Next - Vector3.yAxis * Ground.Clearance, Fall + 0.1, 0)
			if Water then
				return "Unsafe"
			end
			if Surface then
				return if CanLand(Ground, Surface, Next, Heading, Speed, FloorY) then "Clear" else "Unsafe"
			end
		end
		Position = Next
	end

	return "Unsafe"
end

return HorseJumpArcController
