local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Walks NPCs along NpcPathService routes as a crowd: every walker follows its own lane of the
-- road and steers around the bodies in front of it instead of sticking to one shared line.
local NpcCrowdService = Knit.CreateService({
	Name = "NpcCrowdService",
	Client = {},
})

local MovementService
local NpcPathService

local StepInterval = 0.1
local ArriveRadius = 2.5
local GoalRadius = 1.5
local PassRadius = 6
local AvoidRadius = 7
local AvoidHeight = 6
local AvoidWeight = 1.6
local SeparationWeight = 0.6
local HeadOnWidth = 0.4
local FollowDistance = 4
local MinimumPace = 0.4
local SteeringBlend = 0.45
local BoundsLookAhead = 3
local StuckDistance = 1.5
local StuckSeconds = 2.5
local MaxDetours = 3
local BodyTags = { "Entity", "Npc" }

type Agent = {
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Folder: Folder,
	Points: { Vector3 },
	Index: number,
	Run: boolean?,
	Thread: thread,
	Heading: Vector3,
	ProgressPosition: Vector3,
	ProgressAt: number,
	Detours: number,
	Detouring: boolean,
}

type Body = {
	Character: Model,
	Position: Vector3,
	Velocity: Vector3,
}

local Agents: { [Model]: Agent } = {}
local Stepping: RBXScriptConnection? = nil
local Elapsed = 0

local function Flat(Offset: Vector3): Vector3
	return Vector3.new(Offset.X, 0, Offset.Z)
end

local function StopStepping()
	if Stepping then
		Stepping:Disconnect()
		Stepping = nil
	end
end

local function Finish(Agent: Agent, Reached: boolean, Failure: string?)
	if Agents[Agent.Character] ~= Agent then
		return
	end
	Agents[Agent.Character] = nil

	Agent.Humanoid:Move(Vector3.zero)
	if Agent.Run then
		MovementService:SetNpcRunning(Agent.Character, false)
	end
	if next(Agents) == nil then
		StopStepping()
	end

	task.spawn(Agent.Thread, Reached, Failure)
end

local function CollectBodies(): { Body }
	local Bodies: { Body } = {}
	local Seen: { [Instance]: boolean } = {}

	for _, Tag in BodyTags do
		for _, Character in CollectionService:GetTagged(Tag) do
			if Seen[Character] or not Character:IsA("Model") or not Character:IsDescendantOf(workspace) then
				continue
			end
			Seen[Character] = true

			local Root = Character.PrimaryPart
			if Root then
				table.insert(Bodies, {
					Character = Character,
					Position = Root.Position,
					Velocity = Root.AssemblyLinearVelocity,
				})
			end
		end
	end

	return Bodies
end

-- Skips the waypoints already reached or walked past; false once the route is finished.
local function AdvanceWaypoint(Agent: Agent, Position: Vector3): boolean
	local Points = Agent.Points
	while Agent.Index <= #Points do
		local Point = Points[Agent.Index]
		local Next = Points[Agent.Index + 1]
		local Offset = Flat(Point - Position)
		local Distance = Offset.Magnitude

		local Passed = Next ~= nil and Distance < PassRadius and Offset:Dot(Flat(Next - Point)) < 0
		if Distance > (if Next then ArriveRadius else GoalRadius) and not Passed then
			return true
		end
		Agent.Index += 1
	end

	return false
end

-- Sideways push away from the bodies ahead, and the pace needed to stay behind a slower one.
local function Avoid(Agent: Agent, Position: Vector3, Desired: Vector3, Bodies: { Body }): (Vector3, number)
	local Left = Vector3.new(Desired.Z, 0, -Desired.X)
	local Push = Vector3.zero
	local Pace = 1

	for _, Body in Bodies do
		if Body.Character == Agent.Character or math.abs(Position.Y - Body.Position.Y) > AvoidHeight then
			continue
		end

		local Away = Flat(Position - Body.Position)
		local Distance = Away.Magnitude
		if Distance >= AvoidRadius then
			continue
		elseif Distance < 0.05 then
			Push += Left
			continue
		end

		local Ahead = -Away:Dot(Desired) / Distance
		if Ahead < -0.3 then
			continue
		end

		-- Two walkers meeting head-on both step to their own left, so they never mirror each other.
		local Across = Away:Dot(Left)
		local Side = if math.abs(Across) < HeadOnWidth then 1 else math.sign(Across)
		local Strength = 1 - Distance / AvoidRadius
		Push += Left * (Side * Strength * math.max(Ahead, 0.2) * AvoidWeight)
		Push += Away / Distance * (Strength * SeparationWeight)

		if Ahead > 0.75 and Distance < FollowDistance and Body.Velocity:Dot(Desired) > 1 then
			Pace = math.min(Pace, math.max(MinimumPace, Distance / FollowDistance))
		end
	end

	return Push, Pace
end

local function Detour(Agent: Agent)
	Agent.Detours += 1
	Agent.Detouring = true
	Agent.Humanoid:Move(Vector3.zero)

	task.spawn(function()
		local Points = Agent.Points
		local Rejoin = math.min(Agent.Index + 1, #Points)
		local Around = NpcPathService:GetDetour(Agent.Root.Position, Points[Rejoin])
		if Agents[Agent.Character] ~= Agent then
			return
		end
		if not Around or #Around == 0 then
			Finish(Agent, false, "NPC is blocked and found no way around")
			return
		end

		table.move(Points, Rejoin + 1, #Points, #Around + 1, Around)
		Agent.Points = Around
		Agent.Index = 1
		Agent.ProgressPosition = Agent.Root.Position
		Agent.ProgressAt = os.clock()
		Agent.Detouring = false
	end)
end

local function StepAgent(Agent: Agent, Bodies: { Body }, Now: number)
	local Character = Agent.Character
	local Humanoid = Agent.Humanoid
	local Root = Agent.Root
	if not Character:IsDescendantOf(workspace) or Humanoid.Health <= 0 or Character:GetAttribute("Died") then
		Finish(Agent, false, "NPC left the crowd")
		return
	end
	if Root.Anchored or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Downed") then
		Finish(Agent, false, "NPC cannot walk right now")
		return
	end
	if Agent.Detouring then
		return
	end

	local Position = Root.Position
	if not AdvanceWaypoint(Agent, Position) then
		Finish(Agent, true)
		return
	end

	if Flat(Position - Agent.ProgressPosition).Magnitude > StuckDistance then
		Agent.ProgressPosition = Position
		Agent.ProgressAt = Now
	elseif Now - Agent.ProgressAt > StuckSeconds then
		if Agent.Detours >= MaxDetours then
			Finish(Agent, false, "NPC is stuck")
		else
			Detour(Agent)
		end
		return
	end

	local Desired = Flat(Agent.Points[Agent.Index] - Position).Unit
	local Push, Pace = Avoid(Agent, Position, Desired, Bodies)
	local Steer = Desired + Push
	Steer = if Steer.Magnitude > 0.05 then Steer.Unit else Desired

	-- Dodging must never carry a walker off the road.
	if Push ~= Vector3.zero and not NpcPathService:IsInsideAreas(Agent.Folder, Position + Steer * BoundsLookAhead) then
		Steer = Desired
	end

	local Heading = Agent.Heading:Lerp(Steer, SteeringBlend)
	Heading = if Heading.Magnitude > 0.05 then Heading.Unit else Steer
	Agent.Heading = Heading

	if Agent.Run then
		MovementService:SetNpcRunning(Character, true)
	end
	Humanoid:Move(Heading * Pace)
end

local function Step(DeltaTime: number)
	Elapsed += DeltaTime
	if Elapsed < StepInterval then
		return
	end
	Elapsed = 0

	local Bodies = CollectBodies()
	local Now = os.clock()
	for _, Agent in table.clone(Agents) do
		StepAgent(Agent, Bodies, Now)
	end
end

-- Yields until the NPC arrives. Lane follows NpcPathService:GetWaypoints.
function NpcCrowdService:WalkTo(Character: Model, Folder: Folder, Goal: Vector3, Run: boolean?, Lane: number?): (boolean, string?)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Character.PrimaryPart
	if not Humanoid or not Root or Root.Anchored or Humanoid.Health <= 0 or not Character:IsDescendantOf(workspace) then
		return false, "Expected a living NPC in Workspace with an unanchored PrimaryPart"
	end
	if Agents[Character] then
		return false, "NPC is already walking in the crowd"
	end

	local Points, Failure = NpcPathService:GetWaypoints(Folder, Root.Position, Goal, Lane)
	if not Points then
		return false, Failure
	end
	if #Points == 0 then
		return true
	end

	local Facing = Flat(Points[1] - Root.Position)
	Agents[Character] = {
		Character = Character,
		Humanoid = Humanoid,
		Root = Root,
		Folder = Folder,
		Points = Points,
		Index = 1,
		Run = Run,
		Thread = coroutine.running(),
		Heading = if Facing.Magnitude > 0.05 then Facing.Unit else Flat(Root.CFrame.LookVector).Unit,
		ProgressPosition = Root.Position,
		ProgressAt = os.clock(),
		Detours = 0,
		Detouring = false,
	}

	if Root:CanSetNetworkOwnership() then
		Root:SetNetworkOwner(nil)
	end
	if not Stepping then
		Elapsed = 0
		Stepping = RunService.Heartbeat:Connect(Step)
	end

	return coroutine.yield()
end

function NpcCrowdService:Cancel(Character: Model)
	local Agent = Agents[Character]
	if Agent then
		Finish(Agent, false, "NPC walk was interrupted")
	end
end

function NpcCrowdService.KnitInit()
	MovementService = Knit.GetService("MovementService")
	NpcPathService = Knit.GetService("NpcPathService")
end

return NpcCrowdService
