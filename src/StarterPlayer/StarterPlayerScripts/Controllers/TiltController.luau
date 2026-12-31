local TiltController = {}

local CRAWL_SAMPLE_INTERVAL = 0.1
local CRAWL_RESPONSE = 14
local MAX_CRAWL_TILT = math.rad(45)
local MIN_SUPPORT_NORMAL_Y = 0.5
local PROBE_RISE = 1.5
local PROBE_MARGIN = 0.75
local HORIZONTAL = Vector3.new(1, 0, 1)

type CrawlGround = {
	Params: RaycastParams,
	Normal: Vector3,
	TargetNormal: Vector3,
	Height: number,
	Elapsed: number,
}

export type State = {
	Character: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Joint: Motor6D,
	Rest: CFrame,
	Tilt: CFrame,
	Crawl: CrawlGround?,
}

function TiltController.Create(Character: Model): State?
	local Root = Character.PrimaryPart
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Joint = Root and Root:FindFirstChild("RootJoint")
	if not Root or not Humanoid or not Joint or not Joint:IsA("Motor6D") then
		return nil
	end

	return { Character = Character, Root = Root, Humanoid = Humanoid, Joint = Joint, Rest = Joint.C1, Tilt = CFrame.identity }
end

function TiltController.Reset(State: State)
	State.Tilt = CFrame.identity
	State.Crawl = nil
	State.Joint.C1 = State.Rest
end

local function GetGroundHeight(State: State): number
	local Height = State.Root.Size.Y * 0.5 + State.Humanoid.HipHeight
	if State.Humanoid.RigType == Enum.HumanoidRigType.R6 then
		local Leg = State.Character:FindFirstChild("Left Leg")
		Height += if Leg and Leg:IsA("BasePart") then Leg.Size.Y else State.Root.Size.Y
	end
	return Height
end

local function SampleGroundNormal(State: State, Ground: CrawlGround): Vector3
	local Frame = State.Root.CFrame
	local Origin = Frame.Position + Vector3.yAxis * PROBE_RISE
	local Direction = -Vector3.yAxis * (Ground.Height + PROBE_RISE + PROBE_MARGIN)
	Ground.Params.CollisionGroup = State.Root.CollisionGroup

	local Center = workspace:Raycast(Origin, Direction, Ground.Params)
	if not Center or Center.Normal.Y < MIN_SUPPORT_NORMAL_Y then
		return Vector3.yAxis
	end

	local Normal = Center.Normal * 2
	local Spacing = Frame.LookVector * HORIZONTAL * State.Root.Size.X * 0.65
	for _, Offset in { Spacing, -Spacing } do
		local Hit = workspace:Raycast(Origin + Offset, Direction, Ground.Params)
		if Hit and Hit.Normal.Y >= MIN_SUPPORT_NORMAL_Y
			and math.abs((Hit.Position - Center.Position):Dot(Center.Normal)) <= PROBE_MARGIN then
			Normal += Hit.Normal
		end
	end

	Normal = Normal.Unit
	if Normal.Y < math.cos(MAX_CRAWL_TILT) then
		Normal = (Normal * HORIZONTAL).Unit * math.sin(MAX_CRAWL_TILT) + Vector3.yAxis * math.cos(MAX_CRAWL_TILT)
	end
	return Normal
end

local function UpdateCrawl(State: State, DeltaTime: number)
	local Ground = State.Crawl
	if not Ground then
		local Params = RaycastParams.new()
		Params.FilterType = Enum.RaycastFilterType.Exclude
		Params.FilterDescendantsInstances = { State.Character }
		Params.IgnoreWater = true
		Params.RespectCanCollide = true
		Ground = {
			Params = Params, Normal = Vector3.yAxis, TargetNormal = Vector3.yAxis,
			Height = 0, Elapsed = CRAWL_SAMPLE_INTERVAL,
		}
		State.Crawl = Ground
		State.Tilt = CFrame.identity
	end

	Ground.Elapsed += DeltaTime
	if Ground.Elapsed >= CRAWL_SAMPLE_INTERVAL then
		Ground.Height = GetGroundHeight(State)
		Ground.TargetNormal = SampleGroundNormal(State, Ground)
		Ground.Elapsed = 0
	end
	Ground.Normal = Ground.Normal:Lerp(Ground.TargetNormal, 1 - math.exp(-CRAWL_RESPONSE * DeltaTime)).Unit
	if Ground.Normal.Y > 0.999998 then
		State.Joint.C1 = State.Rest
		return
	end

	local Frame = State.Root.CFrame
	local Heading = Frame.LookVector * HORIZONTAL
	if Heading.Magnitude < 0.001 then
		State.Joint.C1 = State.Rest
		return
	end

	local Normal = Ground.Normal
	local Forward = Heading - Vector3.yAxis * (Heading:Dot(Normal) / Normal.Y)
	local Rotation = Frame.Rotation:ToObjectSpace(CFrame.lookAlong(Vector3.zero, Forward, Normal))
	local Pivot = CFrame.new(Frame:VectorToObjectSpace(-Vector3.yAxis * Ground.Height))
	local Adjustment = Pivot * Rotation * Pivot:Inverse()

	-- Convert the ground correction to the animated joint's space and apply it to the pose.
	local Joint = State.Joint
	local Animated = Joint.C0 * Joint.Transform
	Joint.C1 = State.Rest * Animated:ToObjectSpace(Adjustment * Animated):Inverse()
end

function TiltController.Update(State: State, Movement: Vector3, DeltaTime: number)
	local Character = State.Character
	if State.Humanoid.Health <= 0 or State.Humanoid:GetState() == Enum.HumanoidStateType.Seated then
		TiltController.Reset(State)
		return
	end

	if Character:GetAttribute("Crawling") then
		if Character:GetAttribute("Ragdoll") or Character:GetAttribute("Carried") or Character:GetAttribute("Died")
			or Character:GetAttribute("OceanSwimming") or not State.Joint.Enabled then
			TiltController.Reset(State)
		else
			UpdateCrawl(State, math.max(DeltaTime, 0))
		end
		return
	end
	State.Crawl = nil

	for _, Attribute in { "Mounted", "InHorse", "Ragdoll", "Died", "Downed", "PostureBreak", "Meditating" } do
		if Character:GetAttribute(Attribute) then
			TiltController.Reset(State)
			return
		end
	end

	local Maximum = math.rad(if Character:GetAttribute("Climbing") then 15 else 10)
	local Direction = State.Root.CFrame:VectorToObjectSpace(Movement)
	local Target = CFrame.Angles(-Direction.Z * Maximum, -Direction.X * Maximum, 0)
	State.Tilt = State.Tilt:Lerp(Target, 1 - math.exp(-30 * math.max(DeltaTime, 0)))
	State.Joint.C1 = State.Rest * State.Tilt:Inverse()
end

return TiltController
