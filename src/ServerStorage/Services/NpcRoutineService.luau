local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local DayNightCycleConfig = require(ReplicatedStorage.Shared.DayNightCycleConfig)
local Definitions = require(ServerStorage.Services.Services.NpcRoutines)
local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local NpcRoutineService = Knit.CreateService({ Name = "NpcRoutineService", Client = {} })

local CharacterService
local DayNightCycleService
local NpcPathService

type Stage = {
	Definition: Types.Stage,
	Stops: { CFrame },
	SleepFrame: CFrame?,
}

type Routine = {
	Character: Model,
	Paths: Folder,
	Definition: Types.Definition,
	Stages: { Stage },
	StageIndex: number?,
	Revision: number,
	Paused: boolean,
	-- Who paused it; it goes on once all of them let go.
	Holders: { [string]: boolean },
	PatrolStops: { CFrame }?,
	PatrolIndex: number?,
	SleepExit: CFrame?,
	Seat: Types.Sitting?,
}

local StageRetrySeconds = 10
local DefaultHolder = "Dialog"

local Routines: { [Model]: Routine } = {}
local NextSchedule: thread?
local RefreshQueued = false

local function IsCurrent(Routine: Routine, Revision: number): boolean
	return not Routine.Paused and Routine.Revision == Revision and Routine.Character:IsDescendantOf(workspace)
end

function NpcRoutineService:SetAnimation(Character: Model, Activity: string?, Animation: string?, Looped: boolean?, Speed: number?)
	Character:SetAttribute("RoutineActivity", Activity)
	Character:SetAttribute("RoutineAnimationLooped", Looped)
	Character:SetAttribute("RoutineAnimationSpeed", Speed)
	Character:SetAttribute("RoutineAnimationStartedAt", if Animation then workspace:GetServerTimeNow() else nil)
	Character:SetAttribute("RoutineAnimation", Animation)
end

local function SetActivity(Routine: Routine, Activity: string)
	local Animations = Routine.Definition.Animations
	NpcRoutineService:SetAnimation(Routine.Character, Activity, Animations and Animations[Activity])
end

local function Visit(Routine: Routine, Revision: number, Stop: CFrame, Activity: string, FaceMarker: boolean): boolean
	SetActivity(Routine, "Walking")
	local Reached, Failure = NpcPathService:WalkTo(Routine.Character, Routine.Paths, Stop.Position, Routine.Definition.CanRun)
	if not IsCurrent(Routine, Revision) then
		return false
	end

	if not Reached then
		SetActivity(Routine, "Idle")
		warn(string.format("[NpcRoutineService] %s could not start %s: %s", Routine.Character.Name, Activity, tostring(Failure)))
		return false
	end

	if FaceMarker then
		local Facing = Stop.LookVector * Vector3.new(1, 0, 1)
		if Facing.Magnitude > 0.01 then
			Routine.Character:PivotTo(CFrame.lookAlong(Routine.Character:GetPivot().Position, Facing))
		end
	end
	SetActivity(Routine, Activity)
	return true
end

local function OrderStops(Stops: { CFrame }, Origin: Vector3): { CFrame }
	local Remaining = table.clone(Stops)
	local Ordered = table.create(#Stops)
	while #Remaining > 0 do
		local Closest, Distance = 1, math.huge
		for Index, Stop in Remaining do
			local Candidate = (Stop.Position - Origin).Magnitude
			if Candidate < Distance then
				Closest, Distance = Index, Candidate
			end
		end

		local Stop = table.remove(Remaining, Closest) :: CFrame
		table.insert(Ordered, Stop)
		Origin = Stop.Position
	end
	return Ordered
end

local function FollowPatrol(Routine: Routine, Revision: number, Stage: Stage, Patrol: Types.Patrol)
	if not IsCurrent(Routine, Revision) then
		return
	end

	local Stops = Routine.PatrolStops or OrderStops(Stage.Stops, Routine.Character:GetPivot().Position)
	Routine.PatrolStops = Stops
	local Index = Routine.PatrolIndex or 1
	local Definition = Stage.Definition
	local Reached = Visit(Routine, Revision, Stops[Index], Definition.Activity, Definition.FaceMarker ~= false)
	if IsCurrent(Routine, Revision) then
		task.delay(if Reached then Patrol.StaySeconds else Patrol.RetrySeconds, function()
			if IsCurrent(Routine, Revision) then
				Routine.PatrolIndex = Index % #Stops + 1
				FollowPatrol(Routine, Revision, Stage, Patrol)
			end
		end)
	end
end

local function LeaveBed(Routine: Routine)
	local Root = Routine.Character.PrimaryPart
	local Exit = Routine.SleepExit
	if Root and Exit then
		Routine.SleepExit = nil
		Routine.Character:PivotTo(Exit)
		Root.Anchored = false
		if Root:CanSetNetworkOwnership() then
			Root:SetNetworkOwner(nil)
		end
	end
end

local function LeaveSeat(Routine: Routine, Revision: number): boolean
	local Seat = Routine.Seat
	local Character = Routine.Character
	local Root = Character.PrimaryPart
	if not Seat or not Root then
		return true
	end

	NpcRoutineService:SetAnimation(Character, "StandingUp", Seat.Start.AnimationId, false, -1)
	task.wait(Seat.Duration)
	if not IsCurrent(Routine, Revision) then
		return false
	end

	Routine.Seat = nil
	Root.Anchored = false
	if Root:CanSetNetworkOwnership() then
		Root:SetNetworkOwner(nil)
	end
	return true
end

local function RunStage(Routine: Routine, Revision: number, Stage: Stage)
	if not IsCurrent(Routine, Revision) or not LeaveSeat(Routine, Revision) then
		return
	end
	LeaveBed(Routine)

	local Definition = Stage.Definition
	local Patrol = Definition.Patrol
	if Patrol then
		FollowPatrol(Routine, Revision, Stage, Patrol)
		return
	end

	local Stop = Stage.Stops[1]
	local Work = Definition.Work
	if Work then
		Work({
			Character = Routine.Character,
			Paths = Routine.Paths,
			Stop = Stop,
			IsCurrent = function(): boolean
				return IsCurrent(Routine, Revision)
			end,
			Visit = function(Frame: CFrame, Activity: string, FaceMarker: boolean): boolean
				return IsCurrent(Routine, Revision) and Visit(Routine, Revision, Frame, Activity, FaceMarker)
			end,
			Animate = function(Activity: string, Animation: string?, Looped: boolean?)
				NpcRoutineService:SetAnimation(Routine.Character, Activity, Animation, Looped)
			end,
		})
		return
	end

	local SleepFrame = Stage.SleepFrame
	local Sitting = Definition.Sitting
	local ArrivalActivity = if SleepFrame or Sitting then "Idle" else Definition.Activity
	if not Visit(Routine, Revision, Stop, ArrivalActivity, Definition.FaceMarker ~= false) then
		-- A blocked walk is tried again for as long as this is still the NPC's stage.
		if IsCurrent(Routine, Revision) then
			task.delay(StageRetrySeconds, RunStage, Routine, Revision, Stage)
		end
		return
	end

	local Root = Routine.Character.PrimaryPart
	if SleepFrame and Root then
		Routine.SleepExit = Stop
		Root.Anchored = true
		Routine.Character:PivotTo(SleepFrame)
		SetActivity(Routine, Definition.Activity)
	end
	if Sitting and Root then
		Routine.Seat = Sitting
		Root.Anchored = true
		NpcRoutineService:SetAnimation(Routine.Character, "SittingDown", Sitting.Start.AnimationId, false)
		task.delay(Sitting.Duration, function()
			if IsCurrent(Routine, Revision) then
				NpcRoutineService:SetAnimation(Routine.Character, Definition.Activity, Sitting.Loop.AnimationId)
			end
		end)
	end
	for _, Transition in Definition.AfterArrival or {} do
		task.delay(Transition.AfterSeconds, function()
			if IsCurrent(Routine, Revision) then
				SetActivity(Routine, Transition.Activity)
			end
		end)
	end
end

local function UpdateStage(Routine: Routine, Minutes: number): number
	local Stages = Routine.Stages
	local Index = #Stages
	for StageIndex, Stage in Stages do
		if Minutes < Stage.Definition.Minute then
			break
		end
		Index = StageIndex
	end

	if Index ~= Routine.StageIndex then
		Routine.StageIndex = Index
		Routine.PatrolStops = nil
		Routine.PatrolIndex = nil
		Routine.Revision += 1
		if not Routine.Paused then
			NpcPathService:Cancel(Routine.Character)
			task.defer(RunStage, Routine, Routine.Revision, Stages[Index])
		end
	end

	local Next = Stages[Index % #Stages + 1]
	return DayNightCycleConfig.GetSecondsUntil(Minutes, Next.Definition.Minute)
end

local function RefreshSchedules()
	if NextSchedule then
		task.cancel(NextSchedule)
		NextSchedule = nil
	end

	local Minutes = DayNightCycleService:GetMinutesAfterMidnight()
	if not Minutes then
		return
	end

	local NextDelay = math.huge
	for _, Routine in Routines do
		NextDelay = math.min(NextDelay, UpdateStage(Routine, Minutes))
	end
	if NextDelay < math.huge then
		NextSchedule = task.delay(math.max(NextDelay, 0.01), function()
			NextSchedule = nil
			RefreshSchedules()
		end)
	end
end

local function RequestRefresh()
	if not RefreshQueued then
		RefreshQueued = true
		task.defer(function()
			RefreshQueued = false
			RefreshSchedules()
		end)
	end
end

function NpcRoutineService:IsSleeping(Character: Model): boolean
	local Routine = Routines[Character]
	return Routine ~= nil and Routine.SleepExit ~= nil
end

function NpcRoutineService:IsSeated(Character: Model): boolean
	local Routine = Routines[Character]
	return Routine ~= nil and Routine.Seat ~= nil
end

-- Whether it talks without getting up or turning around: it is sitting or meditating.
function NpcRoutineService:IsSettled(Character: Model): boolean
	return self:IsSeated(Character) or Character:GetAttribute("RoutineActivity") == "Meditating"
end

function NpcRoutineService:IsPaused(Character: Model): boolean
	local Routine = Routines[Character]
	return Routine ~= nil and Routine.Paused
end

function NpcRoutineService:GetActivityStop(Character: Model, Activity: string): CFrame?
	local Routine = Routines[Character]
	if Routine then
		for _, Stage in Routine.Stages do
			if Stage.Definition.Activity == Activity then
				return Stage.Stops[1]
			end
		end
	end
	return nil
end

-- Holder tells apart those who may pause the same NPC at once: a player's dialog, a visitor.
function NpcRoutineService:SetDialogPaused(Character: Model, Held: boolean, Holder: string?)
	local Routine = Routines[Character]
	if not Routine then
		if Held then
			NpcPathService:Cancel(Character)
		end
		return
	end

	Routine.Holders[Holder or DefaultHolder] = if Held then true else nil
	local Paused = next(Routine.Holders) ~= nil
	if Routine.Paused == Paused then
		return
	end

	Routine.Paused = Paused
	Routine.Revision += 1
	if Paused then
		NpcPathService:Cancel(Character)
		LeaveBed(Routine)
		SetActivity(Routine, "Talking")
	elseif Routine.StageIndex then
		task.defer(RunStage, Routine, Routine.Revision, Routine.Stages[Routine.StageIndex])
	end
end

local function ResolveStage(Markers: Instance, Definition: Types.Stage): Stage?
	local Marker = if Definition.Marker then Markers:FindFirstChild(Definition.Marker) else nil
	for _, Alias in Definition.MarkerAliases or {} do
		if Marker then
			break
		end
		Marker = Markers:FindFirstChild(Alias)
	end
	if not Marker then
		return nil
	end

	local Offset = Definition.LocalOffset or CFrame.identity
	if Definition.Patrol then
		local Stops = {}
		for _, Point in Marker:QueryDescendants("BasePart") do
			table.insert(Stops, Point.CFrame * Offset)
		end
		return if #Stops > 0 then { Definition = Definition, Stops = Stops } else nil
	end

	local Point = if Marker:IsA("BasePart") then Marker else Marker:FindFirstChildWhichIsA("BasePart")
	if not Point then
		return nil
	end

	local SleepOffset = Definition.SleepOffset
	return {
		Definition = Definition,
		Stops = { Point.CFrame * Offset },
		SleepFrame = if SleepOffset then Point.CFrame + SleepOffset else nil,
	}
end

-- Without Markers, every stage takes place at Place.
local function ResolveStages(Markers: Instance?, Place: CFrame, StageDefinitions: { Types.Stage }): ({ Stage }?, string?)
	if #StageDefinitions == 0 then
		return nil, "No routine stages configured"
	end

	local Stages: { Stage } = {}
	local UsedMinutes: { [number]: boolean } = {}
	for _, Definition in StageDefinitions do
		local Minute = Definition.Minute
		if not (Minute >= 0 and Minute < 24 * 60) or UsedMinutes[Minute] then
			return nil, string.format("Invalid or duplicate start time for %s", Definition.Activity)
		end
		UsedMinutes[Minute] = true
		local Stage: Stage? = if Markers then ResolveStage(Markers, Definition) else { Definition = Definition, Stops = { Place } }
		if not Stage then
			return nil, string.format("Missing marker %s for %s", tostring(Definition.Marker), Definition.Activity)
		end
		table.insert(Stages, Stage)
	end

	table.sort(Stages, function(A: Stage, B: Stage): boolean
		return A.Definition.Minute < B.Definition.Minute
	end)
	return Stages
end

function NpcRoutineService:Register(Character: Model, Definition: Types.Definition | string): (boolean, string?)
	if Routines[Character] then
		return false, "NPC already has a routine"
	end

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Humanoid and Humanoid.RootPart
	if not Root or not Humanoid or not Character:IsDescendantOf(workspace) then
		return false, "NPC needs a Humanoid and its root in Workspace"
	end

	if typeof(Definition) == "string" then
		Character.PrimaryPart = Root
		Root.Anchored = true
		Humanoid.AutoRotate = false
		NpcRoutineService:SetAnimation(Character, "Stationary", Definition)
		CharacterService:PrepareNpc(Character)
		return true
	end

	local Paths = NpcPathService:GetPathsFolder()
	local MarkerFolder = Definition.MarkerFolder
	local Markers = if Paths and MarkerFolder then Paths:FindFirstChild(MarkerFolder) else nil
	if not Paths or (MarkerFolder and not Markers) then
		return false, string.format("Missing NPCPaths/%s", tostring(MarkerFolder))
	end

	local Stages, Failure = ResolveStages(Markers, Root.CFrame, Definition.Stages)
	if not Stages then
		return false, Failure
	end
	if Definition.PrepareRig then
		Definition.PrepareRig(Character)
	end

	Character.PrimaryPart = Root
	Character.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, Part in Root:GetConnectedParts(true) do
		if Part:IsDescendantOf(Character) then
			Part.Anchored = false
		end
	end
	Root.Anchored = MarkerFolder == nil
	if Definition.WalkSpeed then
		Humanoid.WalkSpeed = Definition.WalkSpeed
	end
	Character:SetAttribute("DefaultWalkSpeed", Humanoid.WalkSpeed)
	Character:SetAttribute("NpcCanRun", Definition.CanRun == true)
	Character:SetAttribute("RunningWalkSpeed", Definition.RunSpeed or Humanoid.WalkSpeed * 1.5)
	CharacterService:PrepareNpc(Character)
	if Root:CanSetNetworkOwnership() then
		Root:SetNetworkOwner(nil)
	end

	local Routine: Routine = {
		Character = Character,
		Paths = Paths,
		Definition = Definition,
		Stages = Stages,
		Revision = 0,
		Paused = false,
		Holders = {},
	}
	Routines[Character] = Routine
	SetActivity(Routine, "Idle")
	local Ancestry: RBXScriptConnection
	Ancestry = Character.AncestryChanged:Connect(function()
		if not Character:IsDescendantOf(workspace) then
			Ancestry:Disconnect()
			Routines[Character] = nil
			Routine.Revision += 1
			NpcPathService:Cancel(Character)
			RequestRefresh()
		end
	end)
	RequestRefresh()
	return true
end

function NpcRoutineService.KnitInit()
	CharacterService = Knit.GetService("CharacterService")
	DayNightCycleService = Knit.GetService("DayNightCycleService")
	NpcPathService = Knit.GetService("NpcPathService")
end

function NpcRoutineService.KnitStart()
	local ByName: { [string]: Types.Definition } = {}
	for _, Definition in Definitions.Scheduled do
		for _, Name in Definition.ModelNames do
			ByName[Name] = Definition
		end
	end

	local function Bind(Child: Instance)
		local Definition = ByName[Child.Name] or Definitions.Stationary[Child.Name]
		if Definition and Child:IsA("Model") and not Child:GetAttribute("DisableNpcRoutine") and not Routines[Child] then
			local Success, Failure = NpcRoutineService:Register(Child, Definition)
			if not Success then
				warn(string.format("[NpcRoutineService] %s: %s", Child.Name, tostring(Failure)))
			end
		end
	end

	DayNightCycleService.CycleChanged:Connect(RequestRefresh)
	local function BindContainer(Container: Instance)
		Container.ChildAdded:Connect(Bind)
		for _, Child in Container:GetChildren() do
			Bind(Child)
		end
	end

	local NPCs = workspace:FindFirstChild("NPCs")
	if NPCs then
		BindContainer(NPCs)
	end
	BindContainer(workspace)
end

return NpcRoutineService
