local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UNBIND_DISTANCE = 450
local ROUTINE_LOAD_TIMEOUT = 15
local MAX_ROUTINE_DRIFT = 0.3

local Collector = require(ReplicatedStorage.Shared.Collector)
local CharacterLookController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.CharacterLookController)
local CrawlController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.CrawlController)
local AIConnections = {}
type Binding = {
	RootPart: BasePart,
	Animator: Animator,
	State: string?,
	RoutineId: string?,
	RoutineStartedAt: number?,
	RoutineLoadDeadline: number?,
	NeedsRebind: boolean?,
	Update: (string, number?) -> (),
	CurrentAnim: AnimationTrack?,
	StopCrawl: (() -> ())?,
}

local TrackedAIs: { [Instance]: Binding } = {}

local player = Players.LocalPlayer
local PlayerCharacter = player.Character

player.CharacterAdded:Connect(function(Character: Model)
	PlayerCharacter = Character
end)
player.CharacterRemoving:Connect(function(Character: Model)
	if PlayerCharacter == Character then
		PlayerCharacter = nil
	end
end)

local Assets = ReplicatedStorage:WaitForChild("Assets")
local AllPresets = Assets:WaitForChild("Presets")
local RoutineClips: { [string]: Animation } = {}

local function IndexClip(Clip: Instance)
	if Clip:IsA("Animation") then
		RoutineClips[Clip.AnimationId] = Clip
	end
end

for _, Name in { "Animations", "Tools" } do
	local Folder = Assets:WaitForChild(Name)
	Folder.DescendantAdded:Connect(IndexClip)
	for _, Clip in Folder:QueryDescendants("Animation") do
		IndexClip(Clip)
	end
end

local function GetRoutineClip(Character: Model): Animation?
	local Id = Character:GetAttribute("RoutineAnimation")
	if typeof(Id) ~= "string" then
		return nil
	end

	return RoutineClips[Id]
end

local function SyncRoutineTrack(Character: Model, Tracked: Binding, Nearby: boolean)
	local Track = Tracked.CurrentAnim
	if not Track or Character:GetAttribute("Ragdoll") then
		return
	end

	local Length = Track.Length
	if Length <= 0 then
		-- A failed load can leave a track with no duration even after the NPC streams in.
		if Nearby and Tracked.RoutineLoadDeadline and os.clock() >= Tracked.RoutineLoadDeadline then
			Tracked.NeedsRebind = true
		end
		return
	end
	Tracked.RoutineLoadDeadline = nil

	local StartedAt = Character:GetAttribute("RoutineAnimationStartedAt")
	if typeof(StartedAt) ~= "number" then
		return
	end

	local Looped = Character:GetAttribute("RoutineAnimationLooped") ~= false
	local Speed = if Character:GetAttribute("RoutineAnimationSpeed") == -1 then -1 else 1
	local Elapsed = math.max(0, workspace:GetServerTimeNow() - StartedAt)
	if not Looped and Elapsed >= Length then
		return
	end

	local Restart = not Track.IsPlaying or Track.Speed ~= Speed or Track.WeightTarget == 0
	if Restart then
		Track.Looped = Looped
		Track:Play(0.1)
		Track:AdjustSpeed(Speed)
	end

	-- Streaming can stall playback even after the track starts. Compare across the loop boundary.
	local Position = Elapsed % Length
	if Speed < 0 then
		Position = math.max(0, Length - Position - 0.001)
	end
	local Difference = math.abs(Track.TimePosition - Position)
	local Drift = if Looped then math.min(Difference, Length - Difference) else Difference
	if Restart or Tracked.RoutineStartedAt ~= StartedAt or (Nearby and Drift > MAX_ROUTINE_DRIFT) then
		Track.TimePosition = Position
		Tracked.RoutineStartedAt = StartedAt
	end
end

local function UnbindAI(Character: Model)
	local Tracked = TrackedAIs[Character]
	if not Tracked then
		return
	end
	TrackedAIs[Character] = nil
	CharacterLookController.StopNpcGlance(Character)
	if Tracked.StopCrawl then
		Tracked.StopCrawl()
	end

	local Connections = AIConnections[Character]
	if Connections then
		Connections:Destroy()
		AIConnections[Character] = nil
	end

	if Tracked.CurrentAnim then
		Tracked.CurrentAnim:Stop()
		Tracked.CurrentAnim:Destroy()
	end
end

local function BindAI(Character: Model, RootPart: BasePart, Animator: Animator)
	local currentState: string? = "idle"
	local currentTrack: AnimationTrack? = nil
	local currentAnimInstance: Instance? = nil

	AIConnections[Character] = Collector.new()
	local Connections = AIConnections[Character]

	local function getrandomanim(folder, totalweight)
		local weighttable = {}
		for _, obj in pairs(folder:GetChildren()) do
			weighttable[obj.Name] = obj:GetAttribute("Weight") or 0
		end

		local RandomNumber = math.random(1, totalweight)
		local Number = 0

		for anim, weight in pairs(weighttable) do
			Number = Number + weight
			if RandomNumber <= Number then
				return folder:FindFirstChild(anim)
			end
		end
	end

	local function gettotalweight(folder)
		local weight = 0
		for _, obj in pairs(folder:GetChildren()) do
			if obj:GetAttribute("Weight") then
				weight += obj:GetAttribute("Weight")
			end
		end
		return weight
	end

	local function updateAnimation(animName: string, transitionTime: number?)
		local anim: Instance? = nil
		local RoutineClip = GetRoutineClip(Character)
		local function getanim()
			if animName == "idle" and Character:HasTag("Npc") then
				local Idle = Character:FindFirstChild("Idle")
				if Idle and Idle:IsA("Animation") then
					anim = Idle
					return
				end
			end

			local PresetName = Character:GetAttribute("AnimationPreset")
			local Preset = typeof(PresetName) == "string" and AllPresets:FindFirstChild(PresetName)
			local Default = AllPresets:FindFirstChild("Default")
			anim = (Preset and Preset:FindFirstChild(animName)) or (Default and Default:FindFirstChild(animName))

			if anim and anim:IsA("Folder") then
				local TotalWeight = gettotalweight(anim)
				anim = if TotalWeight > 0 then getrandomanim(anim, TotalWeight) else anim:FindFirstChildWhichIsA("Animation")
			end
		end

		if RoutineClip then
			anim = RoutineClip
			animName = "idle"
		else
			getanim()
		end

		-- custom swim integration
		if not anim and animName == "swim" then
			animName = "run"
			getanim()
		elseif not anim and animName == "swimidle" then
			animName = "idle"
			getanim()
		end

		-- switch animation
		if anim and anim:IsA("Animation") and anim ~= currentAnimInstance and Animator:IsDescendantOf(workspace) then
			if currentTrack ~= nil then
				currentTrack:Stop(transitionTime)
				currentTrack:Destroy()
			end

			currentTrack = Animator:LoadAnimation(anim)
			currentTrack.Priority = if RoutineClip then Enum.AnimationPriority.Action else Enum.AnimationPriority.Core
			if Character:HasTag("Npc") then
				currentTrack.Looped = true
			end
			if not RoutineClip then
				currentTrack:Play(transitionTime)
			end

			currentState = animName
			currentAnimInstance = anim

			if TrackedAIs[Character] then
				TrackedAIs[Character].State = currentState
				TrackedAIs[Character].RoutineId = RoutineClip and RoutineClip.AnimationId
				TrackedAIs[Character].RoutineStartedAt = nil
				TrackedAIs[Character].RoutineLoadDeadline = if RoutineClip then os.clock() + ROUTINE_LOAD_TIMEOUT else nil
				TrackedAIs[Character].CurrentAnim = currentTrack
			end
		end
	end

	Connections:Add(RootPart:GetPropertyChangedSignal("Anchored"):Connect(function()
		if RootPart.Anchored then
			updateAnimation("idle", 0)
		end
	end))

	Connections:Add(Character:GetAttributeChangedSignal("AnimationPreset"):Connect(function()
		updateAnimation(currentState or "idle", 0.1)
	end))
	Connections:Add(Character:GetAttributeChangedSignal("RoutineAnimation"):Connect(function()
		local State = if Character:GetAttribute("RoutineAnimation") then "idle" else currentState or "idle"
		updateAnimation(State, 0.1)
	end))
	if Character:HasTag("Npc") then

		local function JointChanged(Descendant: Instance)
			local Tracked = TrackedAIs[Character]
			if Tracked and Tracked.RoutineId and (Descendant:IsA("Motor6D") or Descendant:IsA("AnimationConstraint")) then
				Tracked.NeedsRebind = true
			end
		end
		Connections:Add(Character.DescendantAdded:Connect(JointChanged))
		Connections:Add(Character.DescendantRemoving:Connect(JointChanged))
	end

	Connections:Add(Character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		if Character:GetAttribute("Ragdoll") then
			if RootPart.Anchored then
				if currentTrack then
					currentTrack:Stop()
					currentTrack:Destroy()
					currentTrack = nil
				end
				TrackedAIs[Character].CurrentAnim = nil
				currentAnimInstance = nil
				currentState = nil
			end
		end
	end))

	TrackedAIs[Character] = {
		RootPart = RootPart,
		Animator = Animator,
		State = currentState,
		Update = updateAnimation,
	}
	updateAnimation("idle")
end

local AllAIs: { [Model]: boolean } = {}

local function IsNearby(RootPart: BasePart): boolean
	return PlayerCharacter ~= nil and (RootPart.Position - PlayerCharacter:GetPivot().Position).Magnitude <= UNBIND_DISTANCE
end

local function ReconcileAI(Character: Model)
	local IsNpc = Character:HasTag("Npc")
	if not Character:IsDescendantOf(workspace) or not (IsNpc or Character:GetAttribute("IsAI")) then
		UnbindAI(Character)
		return
	end

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Humanoid and (Humanoid.RootPart or Character.PrimaryPart)
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	if not Root or not Animator then
		UnbindAI(Character)
		return
	end

	local Nearby = IsNearby(Root)
	local IsRoutineNpc = IsNpc and Character:GetAttribute("RoutineActivity") ~= nil
	if not Nearby and not IsRoutineNpc then
		UnbindAI(Character)
		return
	end

	local Tracked = TrackedAIs[Character]
	if not Tracked or Tracked.RootPart ~= Root or Tracked.Animator ~= Animator or Tracked.NeedsRebind then
		UnbindAI(Character)
		BindAI(Character, Root, Animator)
		Tracked = TrackedAIs[Character]
	end

	local Crawling = Character:GetAttribute("Crawling") and not Character:GetAttribute("Carried")
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Ragdoll")
	if Crawling and not Tracked.StopCrawl then
		Tracked.StopCrawl = CrawlController.StartNpc(Character, Animator)
	elseif not Crawling and Tracked.StopCrawl then
		Tracked.StopCrawl()
		Tracked.StopCrawl = nil
	end

	local RoutineId = Character:GetAttribute("RoutineAnimation")
	local Velocity = Root.AssemblyLinearVelocity
	local HorizontalSpeed = Vector2.new(Velocity.X, Velocity.Z).Magnitude
	-- A standing humanoid keeps a tiny residual velocity, so any speed above zero is not enough.
	local Moving = if IsNpc
		then not Root.Anchored and not RoutineId and HorizontalSpeed > 0.5
		else HorizontalSpeed > 0.5
	local State = if not Moving then "idle"
		elseif HorizontalSpeed > 0.5 and Character:GetAttribute("Running") then "running"
		else "walk"
	if State ~= Tracked.State or RoutineId ~= Tracked.RoutineId or not Tracked.CurrentAnim then
		Tracked.Update(State, 0.1)
	end
	if RoutineId and Tracked.RoutineId == RoutineId then
		SyncRoutineTrack(Character, Tracked, Nearby)
	end

	if IsNpc or Character:GetAttribute("WanderingNpc") then
		local Target = PlayerCharacter and not PlayerCharacter:GetAttribute("Died") and PlayerCharacter:FindFirstChild("Head")
		local Walking = Moving and not Root.Anchored and HorizontalSpeed > 0.5
		CharacterLookController.UpdateNpcGlance(Character, Walking, if Target and Target:IsA("BasePart") then Target else nil)
	end
end

local function TrackAI(Instance: Instance)
	if Instance:IsA("Model") then
		AllAIs[Instance] = true
		ReconcileAI(Instance)
	end
end

local function StopTracking(Instance: Instance)
	task.defer(function()
		if Instance:IsA("Model") and (not Instance:IsDescendantOf(workspace)
			or not (Instance:HasTag("Entity") or Instance:HasTag("Npc"))) then
			AllAIs[Instance] = nil
			UnbindAI(Instance)
		end
	end)
end

for _, Tag in { "Entity", "Npc" } do
	CollectionService:GetInstanceAddedSignal(Tag):Connect(TrackAI)
	CollectionService:GetInstanceRemovedSignal(Tag):Connect(StopTracking)
	for _, Npc in CollectionService:GetTagged(Tag) do
		TrackAI(Npc)
	end
end

local Elapsed = 0
RunService.Heartbeat:Connect(function(DeltaTime: number)
	Elapsed += DeltaTime
	if Elapsed < 0.1 then
		return
	end
	Elapsed = 0

	for Character in AllAIs do
		ReconcileAI(Character)
	end
end)
