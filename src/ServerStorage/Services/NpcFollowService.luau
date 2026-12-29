local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

-- Has any NPC follow a player around. It walks in the player's footsteps, so it takes the same bridges,
-- stairs and doorways, runs when it falls behind, and finds its own way around when it gets stuck. When
-- the player rides their own horse, it comes up to it and rides behind them, and it gets off as soon as
-- they do (HorseService). Meanwhile the NPC does nothing else: a village NPC is held through
-- NpcChatterService, one with a routine has it paused.
--
-- The NPC carries the player's UserId in the CompanionUserId attribute for as long as it follows them.
local NpcFollowService = Knit.CreateService({
	Name = "NpcFollowService",
	Client = {},
})

-- Stopped: whoever had it follow the player called Stop. Lost: the player left it too far behind.
-- LeaderGone: the player died or left. Taken: something more important took the NPC (a fight, a scare).
export type EndReason = "Stopped" | "Lost" | "LeaderGone" | "Taken"

export type Options = {
	-- How close it comes to the player, and from how far it starts running.
	StopDistance: number?,
	RunDistance: number?,
	WalkSpeed: number?,
	RunSpeed: number?,
	-- It gives up once the player has been this far for LoseSeconds.
	LoseDistance: number?,
	LoseSeconds: number?,
	-- False keeps it off the player's horse.
	Rides: boolean?,
	-- Where they are going, or who to. OnGoal runs once the NPC is within GoalRadius of it; behind the
	-- player on a horse, not before the horse slows down enough to get off (OnNear).
	Goal: (Vector3 | PVInstance)?,
	GoalRadius: number?,
	OnGoal: (() -> ())?,
	-- Runs when it is there, but on a horse going too fast to get off.
	OnNear: (() -> ())?,
	-- Runs now and then while the NPC falls behind.
	OnLag: (() -> ())?,
	OnEnd: ((EndReason) -> ())?,
}

type Speeds = { Walk: number?, Run: number?, CanRun: boolean? }

type Follower = {
	Npc: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Leader: Player,
	Character: Model,
	Options: Options,
	StopDistance: number,
	RunDistance: number,
	-- The player's footsteps it still has to walk, oldest first.
	Trail: { Vector3 },
	Walking: boolean,
	Riding: boolean,
	Speeds: Speeds,
	WasAnchored: boolean,
	FarSince: number?,
	NextLag: number,
	ReachedGoal: boolean,
	-- It already asked for the horse to slow down.
	AskedToStop: boolean,
	ProgressPosition: Vector3,
	ProgressAt: number,
	-- Set while it finds its own way around something, and how many times in a row that failed.
	Rerouting: boolean,
	FailedRoutes: number,
}

NpcFollowService.CompanionAttribute = "CompanionUserId"

local StepSeconds = 0.1
local DefaultStopDistance = 6
local DefaultRunDistance = 16
local DefaultWalkSpeed = 13
local DefaultRunSpeed = 27
local DefaultLoseDistance = 220
local DefaultLoseSeconds = 40
local DefaultGoalRadius = 75
-- How much farther than StopDistance the player gets before it starts walking again.
local StartGap = 2.5
-- Extra room it leaves to a horse it can't get on.
local HorseGap = 5
local CrumbSpacing = 4
local CrumbReach = 3.5
local CrumbHeight = 7
local MaxCrumbs = 400
-- This close and in plain sight, it walks straight to the player instead of in their footsteps.
local DirectDistance = 14
local DirectHeight = 3
local LagDistance = 70
local LagSeconds = 14
local StuckDistance = 1.5
local JumpSeconds = 0.9
local StuckSeconds = 2.2
local MaxFailedRoutes = 3
-- A route stops being worth it once the player has walked this far from where it leads.
local RouteDrift = 30
local CatchUpDistance = 10
-- It gets on a horse that stands still or barely walks, from its side by the seat.
local BoardSide = 4.5
local BoardReach = 3.5
local BoardSpeed = 8
-- Where they were going, it gets off a horse no faster than this: a walk, slower than a trot.
local GetOffSpeed = 14
-- Taken this many times GoalRadius away again, it asks once more the next time they get there.
local PassedShare = 1.5
-- What makes it stop following at once.
local TakenAttributes = { "Died", "Downed", "Ragdoll", "InCombat" }
-- The player leaves no footsteps to walk in while doing these.
local AirborneAttributes = { "Climbing", "WallRunning", "Vaulting", "InWater", "Ragdoll", "Carried" }

local Followers: { [Model]: Follower } = {}
local Stepping: RBXScriptConnection? = nil
local Elapsed = 0

local HorseService
local MovementService
local NpcChatterService
local NpcPathService
local NpcRoutineService

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function HasAny(Character: Model, Attributes: { string }): boolean
	for _, Attribute in Attributes do
		if Character:GetAttribute(Attribute) then
			return true
		end
	end
	return false
end

local function GetGoal(Options: Options): Vector3?
	local Goal = Options.Goal
	return if typeof(Goal) == "Instance" then Goal:GetPivot().Position else Goal
end

local function IsCurrent(Follower: Follower): boolean
	return Followers[Follower.Npc] == Follower
end

-- Keeps the NPC from going about its own business.
local function Hold(Npc: Model, Character: Model): boolean
	if NpcChatterService:IsMember(Npc) then
		return NpcChatterService:Engage(Npc, Character)
	end

	NpcRoutineService:SetDialogPaused(Npc, true)
	NpcRoutineService:SetAnimation(Npc, "Following")
	return true
end

local function LetGo(Npc: Model)
	if NpcChatterService:IsMember(Npc) then
		NpcChatterService:Disengage(Npc)
	else
		NpcRoutineService:SetDialogPaused(Npc, false)
	end
end

local function TakeSpeeds(Npc: Model, Options: Options): Speeds
	local Speeds: Speeds = {
		Walk = Npc:GetAttribute("DefaultWalkSpeed") :: number?,
		Run = Npc:GetAttribute("RunningWalkSpeed") :: number?,
		CanRun = Npc:GetAttribute("NpcCanRun") :: boolean?,
	}

	Npc:SetAttribute("NpcCanRun", true)
	MovementService:SetNpcSpeeds(Npc, Options.WalkSpeed or DefaultWalkSpeed, Options.RunSpeed or DefaultRunSpeed)
	return Speeds
end

local function RestoreSpeeds(Npc: Model, Speeds: Speeds)
	MovementService:SetNpcRunning(Npc, false)
	Npc:SetAttribute("NpcCanRun", Speeds.CanRun)
	if Speeds.Walk and Speeds.Run then
		MovementService:SetNpcSpeeds(Npc, Speeds.Walk, Speeds.Run)
	end
end

local function ResetProgress(Follower: Follower)
	Follower.ProgressPosition = Follower.Root.Position
	Follower.ProgressAt = os.clock()
end

local function StandStill(Follower: Follower)
	if Follower.Walking then
		Follower.Walking = false
		Follower.Humanoid:Move(Vector3.zero)
		MovementService:SetNpcRunning(Follower.Npc, false)
	end
	ResetProgress(Follower)
end

-- Remembers where the player walked. Walking back over their own footsteps drops the loop between.
local function DropCrumb(Follower: Follower, LeaderRoot: BasePart, Humanoid: Humanoid?)
	local Character = Follower.Character
	local Mounted = Character:GetAttribute("Mounted") == true
	if HasAny(Character, AirborneAttributes) or (not Mounted and Humanoid and Humanoid.FloorMaterial == Enum.Material.Air) then
		return
	end

	local Trail = Follower.Trail
	local Position = LeaderRoot.Position
	local Last = Trail[#Trail]
	if Last and Flat(Position - Last).Magnitude < CrumbSpacing then
		return
	end

	for Index = 1, #Trail - 2 do
		local Crumb = Trail[Index]
		if Flat(Position - Crumb).Magnitude < CrumbSpacing and math.abs(Position.Y - Crumb.Y) < CrumbHeight then
			for Later = #Trail, Index + 1, -1 do
				Trail[Later] = nil
			end
			return
		end
	end

	table.insert(Trail, Position)
	if #Trail > MaxCrumbs then
		table.remove(Trail, 1)
	end
end

-- Forgets the footsteps up to the last one it stands on.
local function PruneTrail(Follower: Follower)
	local Trail = Follower.Trail
	local Position = Follower.Root.Position
	for Index = #Trail, 1, -1 do
		local Crumb = Trail[Index]
		if Flat(Crumb - Position).Magnitude <= CrumbReach and math.abs(Crumb.Y - Position.Y) <= CrumbHeight then
			Follower.Trail = table.move(Trail, Index + 1, #Trail, 1, {})
			return
		end
	end
end

local function GetNextPoint(Follower: Follower, Goal: Vector3): Vector3
	PruneTrail(Follower)

	local Offset = Goal - Follower.Root.Position
	local Straight = Flat(Offset).Magnitude <= DirectDistance and math.abs(Offset.Y) <= DirectHeight
	if Straight and not NpcPathService:GetObstruction(Follower.Npc, Goal) then
		return Goal
	end
	return Follower.Trail[1] or Goal
end

-- The player is out of reach on foot: it shows up in their footsteps, a little behind them.
local function CatchUp(Follower: Follower, LeaderPosition: Vector3)
	local Trail = Follower.Trail
	for Index = #Trail, 1, -1 do
		if (Trail[Index] - LeaderPosition).Magnitude >= CatchUpDistance then
			Follower.Npc:PivotTo(CFrame.lookAt(Trail[Index], Vector3.new(LeaderPosition.X, Trail[Index].Y, LeaderPosition.Z)))
			Follower.Trail = table.move(Trail, Index + 1, #Trail, 1, {})
			return
		end
	end
end

-- Stuck in the player's footsteps, it finds its own way to them.
local function Reroute(Follower: Follower, Goal: Vector3)
	Follower.Rerouting = true
	local From = Follower.Root.Position

	task.spawn(function()
		local Reached = NpcPathService:WalkToPosition(Follower.Npc, Goal, function(): boolean
			local LeaderRoot = Follower.Character.PrimaryPart
			return IsCurrent(Follower) and LeaderRoot ~= nil and (LeaderRoot.Position - Goal).Magnitude <= RouteDrift
		end, true)
		if not IsCurrent(Follower) then
			return
		end

		Follower.Rerouting = false
		local Moved = Reached or Flat(Follower.Root.Position - From).Magnitude > CrumbReach * 2
		Follower.FailedRoutes = if Moved then 0 else Follower.FailedRoutes + 1
		if Moved then
			PruneTrail(Follower)
		elseif Follower.FailedRoutes >= MaxFailedRoutes then
			Follower.FailedRoutes = 0
			CatchUp(Follower, Goal)
		end
		ResetProgress(Follower)
	end)
end

local function WalkTo(Follower: Follower, Goal: Vector3, Run: boolean)
	local Position = Follower.Root.Position
	local Offset = Flat(GetNextPoint(Follower, Goal) - Position)
	if Offset.Magnitude < 0.05 then
		return
	end

	Follower.Walking = true
	MovementService:SetNpcRunning(Follower.Npc, Run)
	Follower.Humanoid:Move(Offset.Unit)

	if Flat(Position - Follower.ProgressPosition).Magnitude > StuckDistance then
		ResetProgress(Follower)
		return
	end
	local Stuck = os.clock() - Follower.ProgressAt
	if Stuck > StuckSeconds then
		Follower.Humanoid:Move(Vector3.zero)
		Reroute(Follower, Goal)
	elseif Stuck > JumpSeconds then
		Follower.Humanoid.Jump = true
	end
end

-- The player's own horse, while they ride it with nobody behind them.
local function GetFreeHorse(Follower: Follower): BasePart?
	local Leader = Follower.Leader
	local Horse = HorseService:GetMountedHorse(Leader)
	if Follower.Options.Rides == false or not Horse or Horse:GetAttribute("OwnerUserId") ~= Leader.UserId
		or HorseService:HasPassenger(Leader) then
		return nil
	end
	return Horse.PrimaryPart
end

-- Walks up to the nearer side of the horse, by the seat, and gets on once it stands there.
local function Board(Follower: Follower, HorseRoot: BasePart)
	local Position = Follower.Root.Position
	local Side = if HorseRoot.CFrame:PointToObjectSpace(Position).X < 0 then -BoardSide else BoardSide
	local Spot = HorseRoot.CFrame:PointToWorldSpace(Vector3.new(Side, 0, HorseConfig.PassengerOffset.Z))
	local Distance = Flat(Spot - Position).Magnitude

	if Distance > BoardReach then
		WalkTo(Follower, Spot, Distance > Follower.StopDistance)
		return
	end

	StandStill(Follower)
	if Flat(HorseRoot.AssemblyLinearVelocity).Magnitude > BoardSpeed then
		return
	end
	-- Turned to the player, it would fight the horse for which way to face.
	NpcChatterService:SetFocus(Follower.Npc, nil)
	if HorseService:MountNpc(Follower.Npc, Follower.Leader) then
		Follower.Riding = true
	else
		NpcChatterService:SetFocus(Follower.Npc, Follower.Character)
	end
end

local function GetOff(Follower: Follower)
	Follower.Riding = false
	Follower.Walking = false
	Follower.Trail = {}
	NpcChatterService:SetFocus(Follower.Npc, Follower.Character)
	ResetProgress(Follower)
end

local function AskToStop(Follower: Follower)
	if Follower.AskedToStop then
		return
	end

	Follower.AskedToStop = true
	if Follower.Options.OnNear then
		task.spawn(Follower.Options.OnNear)
	end
end

-- True once it got where they were going. On a horse it holds on until the player slows down.
local function CheckGoal(Follower: Follower): boolean
	local Goal = GetGoal(Follower.Options)
	if not Goal or Follower.ReachedGoal then
		return false
	end

	local Radius = Follower.Options.GoalRadius or DefaultGoalRadius
	local Distance = Flat(Goal - Follower.Root.Position).Magnitude
	if Distance > Radius then
		Follower.AskedToStop = Follower.AskedToStop and Distance <= Radius * PassedShare
		return false
	end
	if Follower.Riding and Flat(Follower.Root.AssemblyLinearVelocity).Magnitude > GetOffSpeed then
		AskToStop(Follower)
		return false
	end

	Follower.ReachedGoal = true
	if Follower.Options.OnGoal then
		task.spawn(Follower.Options.OnGoal)
	end
	return true
end

-- Whether the player has been too far for too long. Waiting for it where they were going never is.
local function IsLost(Follower: Follower, LeaderPosition: Vector3, Distance: number, Now: number): boolean
	local Options = Follower.Options
	local Goal = GetGoal(Options)
	local Waiting = Goal ~= nil and Flat(Goal - LeaderPosition).Magnitude <= (Options.GoalRadius or DefaultGoalRadius)
	if Waiting or Distance <= (Options.LoseDistance or DefaultLoseDistance) then
		Follower.FarSince = nil
		return false
	end

	Follower.FarSince = Follower.FarSince or Now
	return Now - (Follower.FarSince :: number) > (Options.LoseSeconds or DefaultLoseSeconds)
end

local function CallOut(Follower: Follower, Distance: number, Now: number)
	if Distance > LagDistance and Now >= Follower.NextLag then
		Follower.NextLag = Now + LagSeconds
		if Follower.Options.OnLag then
			task.spawn(Follower.Options.OnLag)
		end
	end
end

local function KeepUp(Follower: Follower, LeaderRoot: BasePart, Distance: number)
	local HorseRoot = GetFreeHorse(Follower)
	if HorseRoot then
		Board(Follower, HorseRoot)
		return
	end

	local Stop = Follower.StopDistance + (if Follower.Character:GetAttribute("Mounted") then HorseGap else 0)
	local Limit = if Follower.Walking then Stop else Stop + StartGap
	if Distance <= Limit and math.abs(LeaderRoot.Position.Y - Follower.Root.Position.Y) <= CrumbHeight then
		StandStill(Follower)
		return
	end

	-- Once running, it only slows down close to the player.
	local Running = Follower.Npc:GetAttribute("Running") == true
	WalkTo(Follower, LeaderRoot.Position, Distance > (if Running then Stop + StartGap else Follower.RunDistance))
end

local function StepFollower(Follower: Follower, Now: number)
	local Npc, Leader, Character = Follower.Npc, Follower.Leader, Follower.Character
	local LeaderRoot = Character.PrimaryPart
	if not Npc:IsDescendantOf(workspace) or HasAny(Npc, TakenAttributes) then
		NpcFollowService:Stop(Npc, "Taken")
		return
	end
	if Leader.Character ~= Character or not LeaderRoot or not Character:IsDescendantOf(workspace) or Character:GetAttribute("Died") then
		NpcFollowService:Stop(Npc, "LeaderGone")
		return
	end

	if CheckGoal(Follower) then
		return
	end
	if Npc:GetAttribute("Mounted") then
		return
	elseif Follower.Riding then
		GetOff(Follower)
	end

	DropCrumb(Follower, LeaderRoot, Character:FindFirstChildWhichIsA("Humanoid"))
	local Distance = Flat(LeaderRoot.Position - Follower.Root.Position).Magnitude
	if IsLost(Follower, LeaderRoot.Position, Distance, Now) then
		NpcFollowService:Stop(Npc, "Lost")
		return
	end
	CallOut(Follower, Distance, Now)
	if not Follower.Rerouting then
		KeepUp(Follower, LeaderRoot, Distance)
	end
end

local function Step(DeltaTime: number)
	Elapsed += DeltaTime
	if Elapsed < StepSeconds then
		return
	end
	Elapsed = 0

	local Now = os.clock()
	for _, Follower in table.clone(Followers) do
		StepFollower(Follower, Now)
	end
end

-- Has Npc follow Player until Stop is called or something ends it (OnEnd). False when the NPC is taken.
function NpcFollowService:Follow(Npc: Model, Player: Player, Settings: Options?): boolean
	local Options: Options = Settings or {}
	local Character = Player.Character
	local Humanoid = Npc:FindFirstChildWhichIsA("Humanoid")
	local Root = Npc.PrimaryPart
	if Followers[Npc] or not Character or not Character.PrimaryPart or not Humanoid or not Root
		or not Npc:IsDescendantOf(workspace) or HasAny(Npc, TakenAttributes) or not Hold(Npc, Character) then
		return false
	end

	local WasAnchored = Root.Anchored
	Root.Anchored = false
	if Root:CanSetNetworkOwnership() then
		Root:SetNetworkOwner(nil)
	end

	local Now = os.clock()
	Followers[Npc] = {
		Npc = Npc,
		Humanoid = Humanoid,
		Root = Root,
		Leader = Player,
		Character = Character,
		Options = Options,
		StopDistance = Options.StopDistance or DefaultStopDistance,
		RunDistance = Options.RunDistance or DefaultRunDistance,
		Trail = {},
		Walking = false,
		Riding = false,
		Speeds = TakeSpeeds(Npc, Options),
		WasAnchored = WasAnchored,
		FarSince = nil,
		NextLag = Now + LagSeconds,
		ReachedGoal = false,
		AskedToStop = false,
		ProgressPosition = Root.Position,
		ProgressAt = Now,
		Rerouting = false,
		FailedRoutes = 0,
	}
	Npc:SetAttribute(NpcFollowService.CompanionAttribute, Player.UserId)

	if not Stepping then
		Elapsed = 0
		Stepping = RunService.Heartbeat:Connect(Step)
	end
	return true
end

-- The NPC stops where it is, gets off the horse if it was on one, and goes back to its own business.
function NpcFollowService:Stop(Npc: Model, Reason: EndReason?)
	local Follower = Followers[Npc]
	if not Follower then
		return
	end

	Followers[Npc] = nil
	if Stepping and next(Followers) == nil then
		Stepping:Disconnect()
		Stepping = nil
	end

	HorseService:Dismount(Npc)
	NpcPathService:Cancel(Npc)
	Follower.Humanoid:Move(Vector3.zero)
	RestoreSpeeds(Npc, Follower.Speeds)
	Npc:SetAttribute(NpcFollowService.CompanionAttribute, nil)
	if Follower.WasAnchored then
		Follower.Root.Anchored = true
	end
	if Reason ~= "Taken" then
		LetGo(Npc)
	end

	if Follower.Options.OnEnd then
		task.spawn(Follower.Options.OnEnd, Reason or "Stopped")
	end
end

-- The player the NPC follows, if any.
function NpcFollowService:GetLeader(Npc: Model): Player?
	local Follower = Followers[Npc]
	return if Follower then Follower.Leader else nil
end

-- Whether some NPC already follows the player.
function NpcFollowService:HasFollower(Player: Player): boolean
	for _, Follower in Followers do
		if Follower.Leader == Player then
			return true
		end
	end
	return false
end

function NpcFollowService.KnitInit()
	HorseService = Knit.GetService("HorseService")
	MovementService = Knit.GetService("MovementService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcRoutineService = Knit.GetService("NpcRoutineService")
end

function NpcFollowService.KnitStart()
	-- An alarm, a fight or its patience running out took the NPC.
	NpcChatterService:OnLeave(function(Npc: Model)
		NpcFollowService:Stop(Npc, "Taken")
	end)
end

return NpcFollowService
