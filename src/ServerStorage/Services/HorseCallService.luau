local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

local HorseCallService = Knit.CreateService({ Name = "HorseCallService" })

type Call = {
	Player: Player,
	Root: BasePart,
	Waypoints: { Vector3 },
	Index: number,
	Target: Vector3,
	Revision: number,
	Computing: boolean,
	StartedAt: number,
	LastPathAt: number,
	ProgressAt: number,
	BestDistance: number,
	Failures: number,
}

local Settings = HorseConfig.Call
local Calls: { [Model]: Call } = {}
local LayerService

local function Flat(Vector: Vector3): Vector3
	return Vector * Vector3.new(1, 0, 1)
end

local function GetPlayerRoot(Player: Player): BasePart?
	local Character = Player.Character
	return if Character and Character.Parent then Character.PrimaryPart else nil
end

-- Stops on the horse's side of the player so the path never ends inside their character.
function HorseCallService:GetGoal(From: Vector3, PlayerPosition: Vector3): Vector3
	local Offset = Flat(From - PlayerPosition)
	local Direction = if Offset.Magnitude > 0.01 then Offset.Unit else Vector3.zAxis

	return PlayerPosition + Direction * Settings.ArriveDistance
end

function HorseCallService:ComputePath(Size: Vector3, From: Vector3, To: Vector3): { Vector3 }?
	local Path = PathfindingService:CreatePath({
		AgentRadius = Size.X * 0.5 + 0.5,
		AgentHeight = Size.Y,
		AgentCanJump = false,
		WaypointSpacing = Settings.WaypointSpacing,
		Costs = { Water = math.huge },
	})
	local Success = pcall(Path.ComputeAsync, Path, From, To)
	if not Success or Path.Status ~= Enum.PathStatus.Success then
		return nil
	end

	local Waypoints: { Vector3 } = {}
	for Index, Waypoint in Path:GetWaypoints() do
		if Index > 1 then
			table.insert(Waypoints, Waypoint.Position)
		end
	end

	return Waypoints
end

local function Repath(Model: Model, Call: Call)
	local PlayerRoot = GetPlayerRoot(Call.Player)
	if not PlayerRoot or Call.Computing then
		return
	end

	Call.Revision += 1
	Call.Computing = true
	Call.LastPathAt = os.clock()
	Call.Target = PlayerRoot.Position
	local Revision = Call.Revision
	local Goal = HorseCallService:GetGoal(Call.Root.Position, PlayerRoot.Position)

	task.spawn(function()
		local Waypoints = HorseCallService:ComputePath(Call.Root.Size, Call.Root.Position, Goal)
		if Calls[Model] ~= Call or Call.Revision ~= Revision then
			return
		end

		Call.Computing = false
		if not Waypoints then
			-- Without a path the horse still heads straight over open ground.
			Call.Failures += 1
			Waypoints = { Goal }
		end
		Call.Waypoints = Waypoints
		Call.Index = 1
	end)
end

function HorseCallService:Call(Player: Player, Model: Model, Waypoints: { Vector3 }?)
	local Root = Model.PrimaryPart
	local PlayerRoot = GetPlayerRoot(Player)
	if not Root or not PlayerRoot or not LayerService:CanInteract(Player, Model) then
		return
	end

	local Now = os.clock()
	local Call: Call = {
		Player = Player, Root = Root, Waypoints = Waypoints or {}, Index = 1, Target = PlayerRoot.Position,
		Revision = 0, Computing = false, StartedAt = Now, LastPathAt = Now,
		ProgressAt = Now, BestDistance = math.huge, Failures = 0,
	}
	Calls[Model] = Call
	if not Waypoints then
		Repath(Model, Call)
	end
end

function HorseCallService:Cancel(Model: Model)
	Calls[Model] = nil
end

function HorseCallService:IsCalling(Model: Model): boolean
	return Calls[Model] ~= nil
end

-- Progress means getting closer to the player; circling or pushing against a wall is not.
local function UpdateProgress(Model: Model, Call: Call, Distance: number, Now: number)
	if Distance < Call.BestDistance - Settings.StuckDistance then
		Call.BestDistance = Distance
		Call.ProgressAt = Now
	elseif Now - Call.ProgressAt > Settings.StuckTime then
		Call.Failures += 1
		Call.ProgressAt = Now
		Call.BestDistance = Distance
		Repath(Model, Call)
	end
end

-- A galloping horse can't turn on a point, so skip waypoints it has reached or already passed.
local function GetAimPoint(Call: Call, Position: Vector3, PlayerPosition: Vector3): Vector3
	local Waypoint = Call.Waypoints[Call.Index]
	while Waypoint do
		local Next = Call.Waypoints[Call.Index + 1] or PlayerPosition
		local Distance = Flat(Waypoint - Position).Magnitude
		if Distance >= Settings.WaypointReach and Flat(Next - Position).Magnitude > Flat(Next - Waypoint).Magnitude then
			break
		end
		Call.Index += 1
		Waypoint = Call.Waypoints[Call.Index]
	end

	return Waypoint or PlayerPosition
end

-- Returns the riderless horse's target velocity and facing for this frame, or nil when it isn't being called.
function HorseCallService:Step(Model: Model, Heading: Vector3, TopSpeed: number): (Vector3?, Vector3?)
	local Call = Calls[Model]
	if not Call then
		return nil, nil
	end

	local Now = os.clock()
	local PlayerRoot = GetPlayerRoot(Call.Player)
	if not PlayerRoot or Now - Call.StartedAt > Settings.Timeout or Call.Failures > Settings.MaximumFailures
		or not LayerService:CanInteract(Call.Player, Model) then
		Calls[Model] = nil
		return Vector3.zero, nil
	end

	local Position = Call.Root.Position
	local ToPlayer = Flat(PlayerRoot.Position - Position)
	if ToPlayer.Magnitude <= Settings.ArriveDistance then
		Calls[Model] = nil
		return Vector3.zero, ToPlayer
	end

	if Now - Call.LastPathAt >= Settings.RepathInterval
		and Flat(PlayerRoot.Position - Call.Target).Magnitude > Settings.RepathDistance then
		Repath(Model, Call)
	end
	UpdateProgress(Model, Call, ToPlayer.Magnitude, Now)

	local Direction = Flat(GetAimPoint(Call, Position, PlayerRoot.Position) - Position)
	if Direction.Magnitude < 0.01 then
		Direction = ToPlayer
	end

	local Remaining = math.max(ToPlayer.Magnitude - Settings.ArriveDistance, 0)
	local Speed = math.max(TopSpeed * Settings.SpeedRatio * math.min(Remaining / Settings.SlowdownDistance, 1), Settings.MinimumSpeed)
	local Alignment = math.max(Heading:Dot(Direction.Unit), Settings.MinimumAlignment)

	return Heading * Speed * Alignment, Direction
end

function HorseCallService.KnitInit()
	LayerService = Knit.GetService("LayerService")
end

return HorseCallService
