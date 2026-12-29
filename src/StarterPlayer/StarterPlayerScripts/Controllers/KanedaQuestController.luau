local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local KanedaQuestController = Knit.CreateController({ Name = "KanedaQuestController" })
local DOOR_OPEN_SECONDS = 8
local PULL_REACH = 1.87
local PUSH_REACH = 2.4

type Scene = {
	Kind: string,
	Character: Model,
	Connections: { RBXScriptConnection },
	Tween: Tween?,
	CancelWalk: (() -> ())?,
	TurnTrack: AnimationTrack?,
	TurnProgress: ((number) -> ())?,
	Actor: Model?,
	Hidden: { [BasePart | Decal]: number }?,
	HiddenBillboards: { [BillboardGui]: boolean }?,
	HiddenPrompt: { Prompt: ProximityPrompt, Distance: number }?,
	Sound: Sound?,
	StopShake: (() -> ())?,
}

local Player = Players.LocalPlayer
local CameraController
local CutsceneController
local DialogController
local KanedaQuestService
local Current: Scene?
local PreparedCharacter: Model?
local PreparedTurn: AnimationTrack?
local HandledOpening = 0
local Smoke: Folder?

local function GetClips(): Instance?
	local Animations = ReplicatedStorage.Assets:FindFirstChild("Animations")
	return Animations and Animations:FindFirstChild("KanedaQuest")
end

local function GetQuestAssets(): Instance?
	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	return Quests and Quests:FindFirstChild("KanedaQuest")
end

local function GetGate(): (Model?, Model?)
	local Important = workspace:FindFirstChild("Important")
	local Doors = Important and Important:FindFirstChild("MibuVillageDoors")
	if Doors then
		return Doors:FindFirstChild("LeftDoor") :: Model?, Doors:FindFirstChild("RightDoor") :: Model?
	end
	return nil, nil
end

local function GatePose(Closed: CFrame, Degrees: number): CFrame
	return Closed * CFrame.Angles(0, math.rad(Degrees), 0)
end

-- The server leaves the gate open for NPCs and horses: only a player without access finds it shut.
local function RefreshBlockers()
	local Important = workspace:FindFirstChild("Important")
	local Doors = Important and Important:FindFirstChild("MibuVillageDoors")
	local Collision = Doors and Doors:FindFirstChild("ClosedCollision")
	if not Collision then
		return
	end

	local Closed = Player:GetAttribute("MibuVillageUnlocked") ~= true
	for _, Blocker in Collision:QueryDescendants("BasePart") do
		(Blocker :: BasePart).CanCollide = Closed
	end
end

local function RefreshGate()
	if Current and Current.Kind == "Gate" then
		return
	end

	local Opening = Player:GetAttribute("MibuGateOpeningUntil")
	if typeof(Opening) == "number" and Opening > HandledOpening and Opening > workspace:GetServerTimeNow() then
		return
	end

	local Left, Right = GetGate()
	local Open = Player:GetAttribute("MibuVillageUnlocked") == true
	local LeftClosed, RightClosed = Left and Left:GetAttribute("ClosedPose"), Right and Right:GetAttribute("ClosedPose")
	if Left and typeof(LeftClosed) == "CFrame" then
		Left:PivotTo(GatePose(LeftClosed, if Open then 95 else 0))
	end
	if Right and typeof(RightClosed) == "CFrame" then
		Right:PivotTo(GatePose(RightClosed, if Open then -95 else 0))
	end
end

local function RefreshSmoke()
	local Until = Player:GetAttribute("KanedaSmokeUntil")
	if typeof(Until) ~= "number" or Until <= workspace:GetServerTimeNow() then
		if Smoke then
			Smoke:Destroy()
			Smoke = nil
		end
		return
	end
	if Smoke then
		return
	end

	local Assets = GetQuestAssets()
	local House = Assets and Assets:FindFirstChild("House")
	local Template = House and House:FindFirstChild("Smoke")
	if Template then
		local Clone = Template:Clone() :: Folder
		Smoke = Clone
		Clone.Parent = workspace
	end
end

local function LoadTrack(Character: Model, Clip: Animation): AnimationTrack?
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	return if Animator then Animator:LoadAnimation(Clip) else nil
end

local function Finish(Scene: Scene)
	if Current ~= Scene then
		return
	end
	Current = nil
	if Scene.Tween then
		Scene.Tween:Cancel()
	end
	if Scene.CancelWalk then
		Scene.CancelWalk()
	end
	for _, Connection in Scene.Connections do
		Connection:Disconnect()
	end
	if Scene.TurnTrack then
		Scene.TurnTrack:Stop(0.1)
	end
	if Scene.StopShake then
		Scene.StopShake()
	end
	if Scene.Sound then
		Scene.Sound:Stop()
		Scene.Sound:Destroy()
	end
	if Scene.Actor then
		Scene.Actor:Destroy()
	end
	for Part, Transparency in Scene.Hidden or {} do
		Part.LocalTransparencyModifier = Transparency
	end
	for Billboard, Enabled in Scene.HiddenBillboards or {} do
		Billboard.Enabled = Enabled
	end
	local HiddenPrompt = Scene.HiddenPrompt
	if HiddenPrompt then
		HiddenPrompt.Prompt.MaxActivationDistance = HiddenPrompt.Distance
	end

	if Scene.Kind == "Attack" then
		CutsceneController:Finish(true)
	end
	RefreshGate()
end

local function Begin(Kind: string, Character: Model): Scene?
	if Current then
		Finish(Current)
	end
	if (Kind == "Attack" and (CutsceneController:IsActive() or not workspace.CurrentCamera)) or not Character.PrimaryPart
		or Character:GetAttribute("Died") or Character:GetAttribute("Downed") then
		return nil
	end

	local Scene: Scene = { Kind = Kind, Character = Character, Connections = {} }
	Current = Scene
	for _, Name in { "Died", "Downed", "Ragdoll" } do
		table.insert(Scene.Connections, Character:GetAttributeChangedSignal(Name):Connect(function()
			if Character:GetAttribute(Name) then
				Finish(Scene)
			end
		end))
	end
	return Scene
end

local function TweenProgress(Scene: Scene, Duration: number, Update: (number) -> ()): boolean
	if Current ~= Scene then
		return false
	end

	local Progress = Instance.new("NumberValue")
	Progress.Changed:Connect(Update)
	local Tween = TweenService:Create(Progress, TweenInfo.new(Duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = 1 })
	Scene.Tween = Tween
	Update(0)
	Tween:Play()
	local Result = Tween.Completed:Wait()
	Progress:Destroy()
	if Scene.Tween == Tween then
		Scene.Tween = nil
	end
	return Current == Scene and Result == Enum.PlaybackState.Completed
end

function KanedaQuestController:StopAttack()
	local Scene = Current
	if Scene and Scene.Kind == "Attack" then
		Finish(Scene)
	end
end

function KanedaQuestController:PreloadTurn(Character: Model)
	if PreparedCharacter == Character then
		return
	end
	local Clips = GetClips()
	if not Clips then
		return
	end

	PreparedCharacter = Character
	task.spawn(function()
		local Clip = Clips.Turn :: Animation
		local Success, Track = pcall(LoadTrack, Character, Clip)
		if Success and Track then
			if PreparedCharacter ~= Character then
				Track:Destroy()
				return
			end
			PreparedTurn = Track
			Track.Priority = Enum.AnimationPriority.Action4
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, { Clip })
	end)
end

local function PlayTurn(Npc: Model, Duration: number)
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Camera = workspace.CurrentCamera
	local Assets = GetQuestAssets()
	if not Character or not Root or not Camera or not Assets or not DialogController:IsTalkingTo(Npc.Name) then
		return
	end
	local Scene = Begin("Attack", Character)
	if not Scene then
		return
	end

	local DialogueFrame, DialogueFocus, DialogueFov = Camera.CFrame, Camera.Focus.Position, Camera.FieldOfView
	local Fire = Assets.House.Fire:FindFirstChildWhichIsA("BasePart")
	local Target = if Fire then Fire.Position else (Assets.Center :: BasePart).Position
	local Origin = Root.Position + Vector3.yAxis * 2.5
	local Direction = (Target - Origin) * Vector3.new(1, 0, 1)
	local EndOffset = -Direction.Unit * 8 + Root.CFrame.RightVector * 2 + Vector3.yAxis * 3
	local StartOffset = DialogueFrame.Position - Origin
	local StartYaw = math.atan2(StartOffset.X, StartOffset.Z)
	local EndYaw = math.atan2(EndOffset.X, EndOffset.Z)
	local DeltaYaw = (EndYaw - StartYaw + math.pi) % (2 * math.pi) - math.pi
	local StartRadius = (StartOffset * Vector3.new(1, 0, 1)).Magnitude
	local EndRadius = (EndOffset * Vector3.new(1, 0, 1)).Magnitude
	local Progress = 0
	local Clips = GetClips()
	local Track = PreparedTurn or (Clips and LoadTrack(Character, Clips.Turn :: Animation))
	if Track then
		PreparedTurn = Track
		Track.Priority = Enum.AnimationPriority.Action4
		Scene.TurnTrack = Track
		Track.Looped = false
		Track:Play(0.08, 1, 0)
	end
	local function SetTurnProgress(Value: number)
		Progress = Value
	end
	Scene.TurnProgress = SetTurnProgress

	CutsceneController:Begin(Character, function(): (CFrame, Vector3)
		if Track and Track.Length > 0 then
			Track.TimePosition = math.max(0, Track.Length - 1 / 60) * Progress
		end
		Camera.FieldOfView = DialogueFov + (39 - DialogueFov) * Progress
		if Progress <= 0 then
			return DialogueFrame, DialogueFocus
		end
		local Yaw = StartYaw + DeltaYaw * Progress
		local Radius = StartRadius + (EndRadius - StartRadius) * Progress
		local Height = StartOffset.Y + (EndOffset.Y - StartOffset.Y) * Progress
		local Position = Origin + Vector3.new(math.sin(Yaw) * Radius, Height, math.cos(Yaw) * Radius)
		local VillageView = CFrame.lookAt(Position, Target)
		return CFrame.new(Position) * DialogueFrame.Rotation:Lerp(VillageView.Rotation, Progress), DialogueFocus:Lerp(Target, Progress)
	end)
	local Sound = (SoundService.SoundServicePackage.Misc.KanedaQuest.Attack :: Sound):Clone()
	Sound.Parent = SoundService
	Scene.Sound = Sound
	Sound:Play()
	TweenProgress(Scene, Duration, SetTurnProgress)
end

local function ReturnToTalk(Duration: number)
	local Scene = Current
	local Update = Scene and Scene.TurnProgress
	if not Scene or Scene.Kind ~= "Attack" or not Update then
		return
	end

	if TweenProgress(Scene, Duration, function(Alpha: number)
		Update(1 - Alpha)
	end) then
		Finish(Scene)
	end
end

local function MakeActor(Scene: Scene, Npc: Model): Model
	local Actor = Npc:Clone()
	Scene.Actor = Actor
	for _, Tag in Actor:GetTags() do
		Actor:RemoveTag(Tag)
	end
	for _, Child in Actor:GetDescendants() do
		for _, Tag in Child:GetTags() do
			Child:RemoveTag(Tag)
		end
	end
	for _, Item in Actor:QueryDescendants("ModuleScript, BaseScript, ProximityPrompt, Highlight") do
		Item:Destroy()
	end
	for _, Item in Actor:QueryDescendants("BasePart") do
		local Part = Item :: BasePart
		Part.CanTouch = false
		Part.LocalTransparencyModifier = 0
	end
	local Root = assert(Actor.PrimaryPart, "Kaneda needs a PrimaryPart")
	local Look = Root:FindFirstChild("LookPlayer")
	if Look and Look:IsA("AlignOrientation") then
		Look.Enabled = false
	end
	Root.Anchored = false
	Actor.Parent = workspace

	local Hidden: { [BasePart | Decal]: number } = {}
	Scene.Hidden = Hidden
	for _, Item in Npc:QueryDescendants("BasePart, Decal") do
		local Part = Item :: BasePart | Decal
		Hidden[Part] = Part.LocalTransparencyModifier
		Part.LocalTransparencyModifier = 1
	end

	local HiddenBillboards: { [BillboardGui]: boolean } = {}
	Scene.HiddenBillboards = HiddenBillboards
	for _, Item in Npc:QueryDescendants("BillboardGui") do
		local Billboard = Item :: BillboardGui
		HiddenBillboards[Billboard] = Billboard.Enabled
		Billboard.Enabled = false
	end

	local Prompt = Npc:FindFirstChildWhichIsA("ProximityPrompt", true)
	if Prompt then
		-- The dialogue can re-enable its prompt after the gate sequence has already started.
		Scene.HiddenPrompt = { Prompt = Prompt, Distance = Prompt.MaxActivationDistance }
		Prompt.MaxActivationDistance = 0
	end
	return Actor
end

local function WalkActor(Scene: Scene, Humanoid: Humanoid, Point: Vector3, Face: Vector3, Walk: AnimationTrack?): boolean
	local Root = Humanoid.RootPart
	if Current ~= Scene or not Root then
		return false
	end

	local Completed = Instance.new("BindableEvent")
	local Connection = Humanoid.MoveToFinished:Once(function(Reached: boolean)
		Completed:Fire(Reached)
	end)
	Scene.CancelWalk = function()
		Completed:Fire(false)
	end

	if Walk then
		Walk:Play(0.15)
	end
	Humanoid:MoveTo(Point)
	local Arrived = Completed.Event:Wait()
	Scene.CancelWalk = nil
	Connection:Disconnect()
	Completed:Destroy()
	if Current ~= Scene then
		return false
	end
	if Walk then
		Walk:Stop(0.15)
	end

	local Direction = (Face - Root.Position) * Vector3.new(1, 0, 1)
	if Arrived and Direction.Magnitude > 0.1 then
		Root.CFrame = CFrame.lookAlong(Root.Position, Direction)
	end
	return Arrived
end

local function GetDoorStance(Door: Model, GripName: string, Reach: number): CFrame
	local Grip = Door:FindFirstChild(GripName, true)
	assert(Grip and Grip:IsA("Attachment"), `Missing {GripName} on {Door.Name}`)
	local Outward = Grip.WorldCFrame.LookVector
	return CFrame.lookAlong(Grip.WorldPosition + Outward * Reach, -Outward)
end

local function WalkToStance(Scene: Scene, Humanoid: Humanoid, Stance: CFrame, Walk: AnimationTrack?): boolean
	local Root = Humanoid.RootPart
	if not Root then
		return false
	end

	local Approach = (Stance.Position - Root.Position) * Vector3.new(1, 0, 1)
	local Goal = Stance.Position
	-- MoveTo stops within about a stud of its target.
	if Approach.Magnitude > 1 then
		Goal += Approach.Unit * 0.75
	end
	return WalkActor(Scene, Humanoid, Goal, Stance.Position + Stance.LookVector * 8, Walk)
end

local function SwingDoor(
	Scene: Scene, Door: Model, Closed: CFrame, Stance: CFrame, From: number, To: number, Seconds: number, Track: AnimationTrack?, Resume: boolean
): boolean
	local Sound = assert(Scene.Sound, "Kaneda gate sound is missing")
	local Root = assert(Scene.Actor and Scene.Actor.PrimaryPart, "Kaneda needs a PrimaryPart to move the gate")
	local FeetAlignedStance = CFrame.new(Stance.Position.X, Root.Position.Y, Stance.Position.Z) * Stance.Rotation
	local GripOffset = GatePose(Closed, From):ToObjectSpace(FeetAlignedStance)
	Root.Anchored = true
	if Track then
		Track.Looped = false
		Track:Play(0.08, 1, if Track.Length > 0 then Track.Length / Seconds else 1)
	end
	Scene.StopShake = CameraController:StartShake(1.3, 18)
	if Resume then
		Sound:Resume()
	else
		Sound:Play()
	end
	local Moved = TweenProgress(Scene, Seconds, function(Alpha: number)
		local Pose = GatePose(Closed, From + (To - From) * Alpha)
		Door:PivotTo(Pose)
		Root.CFrame = Pose * GripOffset
	end)
	if Moved then
		Sound:Pause()
		if Scene.StopShake then
			Scene.StopShake()
			Scene.StopShake = nil
		end
		if Track then
			Track:Stop(0.1)
		end
		Root.Anchored = false
	end
	return Moved
end

local function OpenGate(Scene: Scene, Npc: Model, Left: Model, Right: Model, LeftClosed: CFrame, RightClosed: CFrame, Clips: Instance)
	local Actor = MakeActor(Scene, Npc)
	local Humanoid = assert(Actor:FindFirstChildWhichIsA("Humanoid"), "Kaneda needs a Humanoid")
	Humanoid.WalkSpeed = 11
	Humanoid.AutoRotate = true
	local Walk = LoadTrack(Actor, ReplicatedStorage.Assets.Presets.Default.walk :: Animation)
	local Pull = LoadTrack(Actor, Clips.Pull :: Animation)
	local Push = LoadTrack(Actor, Clips.Push :: Animation)
	if Walk then
		Walk.Priority = Enum.AnimationPriority.Movement
		Walk.Looped = true
	end
	for _, Track in { Pull, Push } do
		Track.Priority = Enum.AnimationPriority.Action4
	end

	local Sound = (SoundService.SoundServicePackage.Misc.KanedaQuest.Gate :: Sound):Clone()
	Scene.Sound = Sound
	Sound.Parent = SoundService

	local PullStance = GetDoorStance(Left, "PullGrip", PULL_REACH)
	if not WalkToStance(Scene, Humanoid, PullStance, Walk) then
		return
	end
	local LeftFinishTime = os.clock() + DOOR_OPEN_SECONDS
	if not SwingDoor(Scene, Left, LeftClosed, PullStance, 0, 47.5, 3.5, Pull, false) then
		return
	end

	local HalfOpen = GatePose(LeftClosed, 47.5)
	local LeftPush = GetDoorStance(Left, "PushGrip", PUSH_REACH)
	if not WalkActor(Scene, Humanoid, HalfOpen:PointToWorldSpace(Vector3.new(-9.35, 0, 1.7)), LeftPush.Position, Walk)
		or not WalkActor(Scene, Humanoid, HalfOpen:PointToWorldSpace(Vector3.new(-9.35, 0, -2.3)), LeftPush.Position, Walk)
		or not WalkToStance(Scene, Humanoid, LeftPush, Walk) then
		return
	end
	local LeftRemaining = math.max(0.3, LeftFinishTime - os.clock())
	if not SwingDoor(Scene, Left, LeftClosed, LeftPush, 47.5, 95, LeftRemaining, Push, true) then
		return
	end

	local RightPush = GetDoorStance(Right, "PushGrip", PUSH_REACH)
	if not WalkToStance(Scene, Humanoid, RightPush, Walk)
		or not SwingDoor(Scene, Right, RightClosed, RightPush, 0, -95, DOOR_OPEN_SECONDS, Push, true) then
		return
	end

	local Post = Npc.PrimaryPart
	if Post then
		WalkToStance(Scene, Humanoid, Post.CFrame, Walk)
	end
end

local function OpenForPlayer(Npc: Model?, OpeningUntil: number)
	HandledOpening = OpeningUntil
	local Left, Right = GetGate()
	local Character = Player.Character
	local Clips = GetClips()
	local LeftClosed, RightClosed = Left and Left:GetAttribute("ClosedPose"), Right and Right:GetAttribute("ClosedPose")
	if not Character or not Npc or not Left or not Right or not Clips or typeof(LeftClosed) ~= "CFrame" or typeof(RightClosed) ~= "CFrame" then
		RefreshGate()
		return
	end

	local Scene = Begin("Gate", Character)
	if Scene then
		local Success, Reason = pcall(OpenGate, Scene, Npc, Left, Right, LeftClosed, RightClosed, Clips)
		if not Success then
			warn(`Kaneda gate scene: {Reason}`)
		end
		Finish(Scene)
	end
	RefreshGate()
end

function KanedaQuestController.KnitInit()
	CameraController = Knit.GetController("CameraController")
	CutsceneController = Knit.GetController("CutsceneController")
	DialogController = Knit.GetController("DialogController")
	KanedaQuestService = Knit.GetService("KanedaQuestService")
end

function KanedaQuestController.KnitStart()
	KanedaQuestService.AttackScene:Connect(function(Phase: string, Npc: Model, Duration: number?)
		local Success, Reason = pcall(function()
			if Phase == "Turn" and Duration then
				PlayTurn(Npc, Duration)
			elseif Phase == "Return" and Duration then
				ReturnToTalk(Duration)
			end
		end)
		if not Success then
			KanedaQuestController:StopAttack()
			warn(`Kaneda attack scene: {Reason}`)
		end
	end)
	KanedaQuestService.OpenGate:Connect(OpenForPlayer)
	Player.CharacterRemoving:Connect(function()
		if Current then
			Finish(Current)
		end
		if PreparedTurn then
			PreparedTurn:Destroy()
		end
		PreparedCharacter, PreparedTurn = nil, nil
	end)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		KanedaQuestController:StopAttack()
	end)

	Player:GetAttributeChangedSignal("MibuVillageUnlocked"):Connect(function()
		RefreshBlockers()

		local Scene = Current
		if Scene and Scene.Kind == "Gate" and not Player:GetAttribute("MibuVillageUnlocked") then
			Finish(Scene)
		else
			RefreshGate()
		end
	end)
	Player:GetAttributeChangedSignal("MibuGateOpeningUntil"):Connect(function()
		local Opening = Player:GetAttribute("MibuGateOpeningUntil")
		if typeof(Opening) == "number" then
			task.delay(math.max(0, Opening - workspace:GetServerTimeNow()), RefreshGate)
		end
	end)
	workspace.DescendantAdded:Connect(function(Item: Instance)
		if Item.Name ~= "LeftDoor" and Item.Name ~= "RightDoor" then
			return
		end

		if Item:IsA("Model") then
			task.defer(RefreshGate)
		elseif Item:IsA("BasePart") then
			task.defer(RefreshBlockers)
		end
	end)
	Player:GetAttributeChangedSignal("KanedaSmokeUntil"):Connect(RefreshSmoke)
	RefreshGate()
	RefreshBlockers()
	RefreshSmoke()
end

return KanedaQuestController
