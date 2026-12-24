local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseGrounding = require(ReplicatedStorage.Shared.HorseGrounding)
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local HorseRiderStateController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseRiderStateController)

-- Walks the player to the side of the horse and turns them to it, right where the mounting animation
-- starts, so nothing jumps when the server puts them on the saddle.
local HorseApproachController = {}

local STEP = "HorseApproach"
local Settings = HorseConfig.Approach
local FLAT = Vector3.new(1, 0, 1)

type State = {
	Character: Model,
	Horse: Model,
	Seat: CFrame,
	Side: string,
	StartedAt: number,
	Remaining: number,
	ProgressAt: number,
	AlignedAt: number?,
	-- The horse's body, while the player's goes through it.
	Collider: BasePart?,
	ArrivedAt: number?,
	OnArrived: () -> (),
	OnFinished: () -> (),
}

local Active: State? = nil

local function GetHorseFrame(HorseRoot: BasePart): CFrame
	local Position = HorseRoot.Position
	return CFrame.lookAt(Position, Position + HorseGrounding.HorizontalDirection(HorseRoot.CFrame.LookVector))
end

local function GetStandFrame(HorseRoot: BasePart, Seat: CFrame, Side: string): CFrame?
	local Stand = HorseRiderStateController.GetStandFrame(Side)
	return Stand and GetHorseFrame(HorseRoot) * Seat * Stand
end

local function IsSideFree(Character: Model, Horse: Model, HorseRoot: BasePart, Stand: CFrame): boolean
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, Horse }
	Params.RespectCanCollide = true

	local Offset = (Stand.Position - HorseRoot.Position) * FLAT
	return workspace:Raycast(HorseRoot.Position, Offset + Offset.Unit * Settings.SideClearance, Params) == nil
end

-- The side the player is on, unless something stands there and the other one is free.
local function ChooseSide(Character: Model, Horse: Model, Root: BasePart, HorseRoot: BasePart, Seat: CFrame): string
	local Near = if GetHorseFrame(HorseRoot):PointToObjectSpace(Root.Position).X < 0 then "Left" else "Right"
	local Far = if Near == "Left" then "Right" else "Left"
	local NearStand = GetStandFrame(HorseRoot, Seat, Near)
	local FarStand = GetStandFrame(HorseRoot, Seat, Far)
	if NearStand and FarStand and not IsSideFree(Character, Horse, HorseRoot, NearStand)
		and IsSideFree(Character, Horse, HorseRoot, FarStand) then
		return Far
	end

	return Near
end

-- Where to walk now: straight to Stand, or first around the corner when the horse's body is in the way.
local function GetGoal(Position: Vector3, HorseRoot: BasePart, Stand: Vector3, Side: string): Vector3
	local Frame = GetHorseFrame(HorseRoot)
	local Offset = Frame:PointToObjectSpace(Position)
	local Sign = if Side == "Left" then -1 else 1
	local PassWidth = HorseRoot.Size.X * 0.5 + Settings.BodyClearance
	local HalfLength = HorseRoot.Size.Z * 0.5
	-- Reached a little before the corner itself, so the walk rounds it.
	if Offset.X * Sign >= PassWidth - Settings.CornerReach then
		return Stand
	end
	if math.abs(Offset.Z) <= HalfLength and Offset.X * Sign > 0 then
		return Stand
	end

	-- On the other side of the horse: around whichever end is closer.
	local End = if Offset.Z < 0 then -1 else 1
	local CornerZ = End * (HalfLength + Settings.BodyClearance)
	if math.abs(Offset.Z) < HalfLength + Settings.BodyClearance * 0.5 then
		return Frame:PointToWorldSpace(Vector3.new(-Sign * PassWidth, 0, CornerZ))
	end
	return Frame:PointToWorldSpace(Vector3.new(Sign * PassWidth, 0, CornerZ))
end

local function Finish(State: State)
	if Active ~= State then
		return
	end

	Active = nil
	RunService:UnbindFromRenderStep(STEP)
	if State.Collider then
		State.Collider.CanCollide = true
	end
	-- Once mounted, the server decides how the character turns.
	if State.AlignedAt and not HorseConfig.IsMounted(State.Character) then
		SetAutoRotate(State.Character, true)
	end
	State.OnFinished()
end

-- The player stands still until the server seats them.
local function Arrive(State: State, Humanoid: Humanoid)
	State.ArrivedAt = os.clock()
	Humanoid:Move(Vector3.zero)
	State.OnArrived()
end

local function TurnTo(Root: BasePart, Direction: Vector3, DeltaTime: number): number
	local Target = CFrame.lookAt(Vector3.zero, Direction)
	local Rotation = CFrame.lookAt(Vector3.zero, HorseGrounding.HorizontalDirection(Root.CFrame.LookVector))
		:Lerp(Target, 1 - math.exp(-Settings.TurnResponse * DeltaTime))
	Root.CFrame = CFrame.new(Root.Position) * Rotation

	return Rotation.LookVector:Angle(Direction)
end

local function Walk(State: State, Humanoid: Humanoid, Root: BasePart, HorseRoot: BasePart, Stand: CFrame, DeltaTime: number)
	local Now = os.clock()
	local Goal = GetGoal(Root.Position, HorseRoot, Stand.Position, State.Side)
	local Offset = (Goal - Root.Position) * FLAT
	local Distance = ((Stand.Position - Root.Position) * FLAT).Magnitude
	local Remaining = Offset.Magnitude + ((Stand.Position - Goal) * FLAT).Magnitude

	if Remaining < State.Remaining - Settings.ProgressDistance then
		State.Remaining = Remaining
		State.ProgressAt = Now
	end
	if Distance <= Settings.AlignDistance and not State.AlignedAt then
		State.AlignedAt = Now
		SetAutoRotate(State.Character, false)
		-- The animation starts right against the horse, closer than the two bodies let the player turn.
		State.Collider = HorseRoot
		HorseRoot.CanCollide = false
	end

	local Angle = math.pi
	if State.AlignedAt then
		Angle = TurnTo(Root, HorseGrounding.HorizontalDirection(Stand.LookVector), DeltaTime)
	end

	local Arrived = Distance <= Settings.ArriveDistance and Angle <= Settings.ArriveAngle
	local GaveUp = Now - State.StartedAt > Settings.Timeout or Now - State.ProgressAt > Settings.StuckTime
	if Arrived or GaveUp then
		Arrive(State, Humanoid)
		return
	end

	if Distance <= Settings.ArriveDistance or Offset.Magnitude < 0.01 then
		Humanoid:Move(Vector3.zero)
	else
		Humanoid:Move(Offset.Unit * math.clamp(Distance / Settings.SlowDistance, Settings.MinimumSpeedRatio, 1))
	end
end

local function Step(DeltaTime: number)
	local State = Active
	if not State then
		return
	end

	local Character = State.Character
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Character.PrimaryPart
	local HorseRoot = State.Horse.PrimaryPart
	if HorseConfig.IsMounted(Character) or not Humanoid or not Root or not HorseRoot or not HorseRoot:IsDescendantOf(workspace)
		or not HorseConfig.CanMount(Character) or (HorseRoot.Position - Root.Position).Magnitude > Settings.CancelDistance then
		Finish(State)
		return
	end

	if State.ArrivedAt then
		Humanoid:Move(Vector3.zero)
		if os.clock() - State.ArrivedAt > Settings.ReplyTimeout then
			Finish(State)
		end
		return
	end

	local Stand = GetStandFrame(HorseRoot, State.Seat, State.Side)
	if Stand then
		Walk(State, Humanoid, Root, HorseRoot, Stand, DeltaTime)
	else
		Arrive(State, Humanoid)
	end
end

function HorseApproachController.IsActive(): boolean
	return Active ~= nil
end

function HorseApproachController.Cancel()
	if Active then
		Finish(Active)
	end
end

-- OnArrived runs when the player stands where the animation starts (or can't get any closer), and
-- OnFinished when the controls are theirs again.
function HorseApproachController.Start(Horse: Model, Seat: CFrame, OnArrived: () -> (), OnFinished: () -> ()): boolean
	local Character = Players.LocalPlayer.Character
	local Root = Character and Character.PrimaryPart
	local HorseRoot = Horse.PrimaryPart
	if Active or not Character or not Root or not HorseRoot or not HorseConfig.CanMount(Character) then
		return false
	end

	local Now = os.clock()
	Active = {
		Character = Character, Horse = Horse, Seat = Seat,
		Side = ChooseSide(Character, Horse, Root, HorseRoot, Seat),
		StartedAt = Now, Remaining = math.huge, ProgressAt = Now,
		OnArrived = OnArrived, OnFinished = OnFinished,
	}
	-- Right after the player's own input, which this replaces.
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Input.Value + 1, Step)

	return true
end

return HorseApproachController
