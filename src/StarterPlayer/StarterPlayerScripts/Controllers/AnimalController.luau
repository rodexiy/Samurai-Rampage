local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.AnimalConfig)
local FootstepConfig = require(ReplicatedStorage.Shared.FootstepConfig)
local GroundTilt = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AnimalGroundTiltController)
local FootstepPlayback = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.FootstepPlaybackController)

local AnimalController = Knit.CreateController({ Name = "AnimalController" })

type EmbeddedArrow = { Bone: Bone?, Offset: CFrame }

type Visual = {
	Model: Model,
	Animator: Animator,
	Species: Config.Species,
	Frame: CFrame,
	BlendFrom: CFrame,
	BlendTarget: CFrame,
	BlendAge: number,
	BlendTime: number,
	GroundTilt: GroundTilt.State?,
	Arrows: { [BasePart]: EmbeddedArrow },
	Tracks: { [string]: AnimationTrack },
	Motion: string?,
	Pace: number?,
	Footstep: Sound?,
	NextFootstep: number,
	Reaction: AnimationTrack?,
	ReactionAt: number,
	Death: string?,
	SyncDeath: boolean,
}

type Candidate = {
	Root: BasePart,
	Distance: number,
}

local Templates: Folder
local VisualsFolder: Folder
local Tracked: { [BasePart]: boolean } = {}
local Visuals: { [BasePart]: Visual } = {}
local Assets: { [string]: Animation } = {}

local function GetFrame(Root: BasePart, Species: Config.Species): CFrame
	return Root.CFrame * CFrame.new(-Species.HitboxOffset)
end

local function Drop(Root: BasePart)
	local Visual = Visuals[Root]
	if Visual then
		Visuals[Root] = nil
		Visual.Model:Destroy()
	end
end

local function TrackRoot(Instance: Instance)
	if Instance:IsA("BasePart") and Instance:IsDescendantOf(workspace) then
		Tracked[Instance] = true
	end
end

local function UntrackRoot(Instance: Instance)
	if Instance:IsA("BasePart") then
		Tracked[Instance] = nil
		Drop(Instance)
	end
end

local function Create(Root: BasePart)
	local Name = Root:GetAttribute("AnimalSpecies")
	if typeof(Name) ~= "string" or not Config.Species[Name] then
		return
	end

	local Template = Templates:FindFirstChild(Name)
	if not Template or not Template:IsA("Model") then
		return
	end

	local Model = Template:Clone()
	local Controller = Model:FindFirstChildWhichIsA("AnimationController")
	local Animator = Controller and Controller:FindFirstChildWhichIsA("Animator")
	if not Model.PrimaryPart or not Animator then
		Model:Destroy()
		return
	end

	local Species = Config.Species[Name]
	local Frame = GetFrame(Root, Species)
	Model:PivotTo(Frame)
	Model.Parent = VisualsFolder
	Visuals[Root] = {
		Model = Model,
		Animator = Animator,
		Species = Species,
		Frame = Frame,
		BlendFrom = Frame,
		BlendTarget = Frame,
		BlendAge = Config.MovementStep,
		BlendTime = Config.MovementStep,
		GroundTilt = GroundTilt.Create(Model, Species),
		Arrows = {},
		Tracks = {},
		Motion = nil,
		Pace = nil,
		NextFootstep = 0,
		Reaction = nil,
		ReactionAt = 0,
		Death = nil,
		SyncDeath = false,
	}
end

local function UpdateFrame(Root: BasePart, Visual: Visual, DeltaTime: number)
	local Target = GetFrame(Root, Visual.Species)
	if Target ~= Visual.BlendTarget then
		local Distance = (Target.Position - Visual.Frame.Position).Magnitude
		Visual.BlendFrom = Visual.Frame
		Visual.BlendTarget = Target
		Visual.BlendTime = if Distance > 16 then 0
			else math.clamp(Visual.BlendAge, Config.MovementStep * 0.85, Config.MovementStep * 1.15)
		Visual.BlendAge = 0
	end

	Visual.BlendAge = math.min(Visual.BlendAge + DeltaTime, 0.25)
	if Visual.Frame ~= Visual.BlendTarget then
		local Alpha = if Visual.BlendTime == 0 then 1 else math.min(Visual.BlendAge / Visual.BlendTime, 1)
		Visual.Frame = if Alpha == 1 then Visual.BlendTarget else Visual.BlendFrom:Lerp(Visual.BlendTarget, Alpha)
		Visual.Model:PivotTo(Visual.Frame)
	end
end

function AnimalController:AttachArrow(Root: BasePart, Arrow: BasePart, Impact: CFrame, Depth: number): boolean
	local Visual = Visuals[Root]
	if not Visual or not Root:IsDescendantOf(workspace) then
		return false
	end

	local Length = Arrow.Size.Z
	local Contact = Visual.Frame * CFrame.new(Visual.Species.HitboxOffset) * Impact
	local Tip = Contact.Position + Contact.LookVector * Depth
	local Frame = Contact * CFrame.new(0, 0, Length * 0.5 - Depth)

	-- The server hitbox follows the animal's root. Bind the contact to the nearest animated bone.
	local Closest: Bone?
	local BestDistance = math.huge
	for _, Bone in Visual.Model:QueryDescendants("Bone") :: { Bone } do
		if Bone.Name ~= Visual.Species.GroundBone then
			local Distance = (Bone.WorldPosition - Tip).Magnitude
			if Distance < BestDistance then
				Closest = Bone
				BestDistance = Distance
			end
		end
	end

	local Rest = if Closest then Closest.WorldCFrame else Visual.Frame
	local Offset = Rest:ToObjectSpace(Frame)
	Arrow.CFrame = (if Closest then Closest.TransformedWorldCFrame else Visual.Frame) * Offset
	Arrow.Parent = Visual.Model
	Visual.Arrows[Arrow] = { Bone = Closest, Offset = Offset }
	return true
end

local function UpdateArrows(Visual: Visual)
	for Arrow, Attachment in Visual.Arrows do
		if Arrow.Parent ~= Visual.Model then
			Visual.Arrows[Arrow] = nil
		else
			local Bone = Attachment.Bone
			Arrow.CFrame = (if Bone then Bone.TransformedWorldCFrame else Visual.Frame) * Attachment.Offset
		end
	end
end

local function GetTrack(Visual: Visual, Name: string): AnimationTrack?
	local Cached = Visual.Tracks[Name]
	if Cached then
		return Cached
	end

	local Clip = Visual.Species.Clips[Name]
	if not Clip then
		return nil
	end

	local Asset = Assets[Clip.Id]
	if not Asset then
		Asset = Instance.new("Animation")
		Asset.AnimationId = "rbxassetid://" .. Clip.Id
		Assets[Clip.Id] = Asset
	end

	local Track = Visual.Animator:LoadAnimation(Asset)
	Visual.Tracks[Name] = Track
	return Track
end

local function PlayDeath(Visual: Visual, Elapsed: number)
	local Clip = Visual.Species.Clips.Dying
	local Duration = if Clip and Clip.Duration then Clip.Duration else 0
	local Name = if Elapsed < Duration then "Dying" else "Died"
	if Visual.Death ~= Name then
		for _, Track in Visual.Tracks do
			Track:Stop(0)
		end

		Visual.Death = Name
		Visual.SyncDeath = Name == "Dying"
		if Visual.SyncDeath then
			GetTrack(Visual, "Died")
		end

		local Track = GetTrack(Visual, Name)
		if Track then
			Track:Play(0)
		end
	end

	local Track = Visual.Tracks.Dying
	if Visual.SyncDeath and Track and Track.Length > 0 then
		Track.TimePosition = math.clamp(Elapsed, 0, Track.Length - 0.001)
		Visual.SyncDeath = false
	end
end

local function UpdateTracks(Root: BasePart, Visual: Visual, Now: number)
	local DiedAt = Root:GetAttribute("AnimalDiedAt")
	if typeof(DiedAt) == "number" then
		PlayDeath(Visual, Now - DiedAt)
		return
	end

	local State = Root:GetAttribute("AnimalMotion")
	local Name = if State == "Run" or State == "Walk" then State else "Idle"
	if Visual.Motion ~= Name then
		local Previous = Visual.Motion and Visual.Tracks[Visual.Motion]
		if Previous then
			Previous:Stop(0.14)
		end

		Visual.Motion = Name
		Visual.Pace = nil
		local Track = GetTrack(Visual, Name)
		if Track then
			Track:Play(0.14)
		end
		local ScaredTrack = Visual.Tracks.Scared
		if Name == "Run" and ScaredTrack and ScaredTrack.IsPlaying then
			ScaredTrack:Stop(0.14)
		end
	end

	local Speed = Root:GetAttribute("AnimalSpeed")
	local Track = Visual.Tracks[Name]
	if Track and Name ~= "Idle" and typeof(Speed) == "number" and Speed ~= Visual.Pace then
		local Base = if Name == "Run" then Visual.Species.RunAnimationSpeed else Visual.Species.WalkSpeed
		Track:AdjustSpeed(math.clamp(Speed / Base, 0.5, 2))
		Visual.Pace = Speed
	end

	local Hit = Root:GetAttribute("AnimalHitAt")
	local Scared = Root:GetAttribute("AnimalScaredAt")
	local HitAt = if typeof(Hit) == "number" then Hit else 0
	local ScaredAt = if typeof(Scared) == "number" then Scared else 0
	local ReactionAt = math.max(HitAt, ScaredAt)
	if ReactionAt <= Visual.ReactionAt then
		return
	end

	Visual.ReactionAt = ReactionAt
	local Reaction = if HitAt >= ScaredAt then "Hit" else "Scared"
	if Reaction == "Scared" and Name == "Run" then
		return
	end

	local Clip = Visual.Species.Clips[Reaction]
	if Clip and Clip.Duration and Now - ReactionAt < math.min(0.28, Clip.Duration) then
		if Visual.Reaction then
			Visual.Reaction:Stop(0.08)
		end

		Visual.Reaction = GetTrack(Visual, Reaction)
		if Visual.Reaction then
			Visual.Reaction:Play(0.08)
		end
	end
end

local function UpdateFootstep(Visual: Visual, Listener: Vector3, Now: number)
	local Running = Visual.Motion == "Run"
	if Visual.Death or (not Running and Visual.Motion ~= "Walk") or Now < Visual.NextFootstep
		or (Visual.Frame.Position - Listener).Magnitude > FootstepConfig.AudibleDistance then
		return
	end

	Visual.NextFootstep = Now + (if Running then 0.27 else 0.48)
	local Sound = Visual.Footstep
	if Sound and Sound.IsPlaying then
		return
	end

	local Material = if Visual.GroundTilt then Visual.GroundTilt.GroundMaterial else Enum.Material.Grass
	local Samples = Material and FootstepConfig.GetSounds(Material)
	local Id = Samples and FootstepPlayback.PickSound(Samples, if Sound then Sound.SoundId else nil)
	if not Material or not Id then
		return
	end

	if not Sound then
		Sound = Instance.new("Sound")
		Sound.Name = "AnimalFootstep"
		Sound.RollOffMode = Enum.RollOffMode.InverseTapered
		Sound.RollOffMinDistance = FootstepConfig.RollOffMinDistance
		Sound.RollOffMaxDistance = FootstepConfig.AudibleDistance
		Sound.Parent = Visual.Model.PrimaryPart
		Visual.Footstep = Sound
	end

	Sound.SoundId = Id
	Sound.Volume = FootstepConfig.GetVolume(Material) * (if Running then 0.65 else 0.45)
	Sound:Play()
end

local function UpdateVisibility()
	local Character = Players.LocalPlayer.Character
	local Origin = Character and Character.PrimaryPart
	if not Origin then
		for Root in Visuals do
			Drop(Root)
		end
		return
	end

	local Candidates: { Candidate } = {}
	for Root in Tracked do
		if not Root:IsDescendantOf(workspace) then
			UntrackRoot(Root)
			continue
		end

		local Distance = (Root.Position - Origin.Position).Magnitude
		local Radius = if Visuals[Root] then Config.RenderReleaseRadius else Config.RenderRadius
		if Distance <= Radius then
			table.insert(Candidates, { Root = Root, Distance = Distance })
		end
	end

	table.sort(Candidates, function(A: Candidate, B: Candidate): boolean
		return A.Distance < B.Distance
	end)

	local Selected = {}
	for Index = 1, math.min(#Candidates, Config.MaxVisuals) do
		local Root = Candidates[Index].Root
		Selected[Root] = true
		if not Visuals[Root] then
			Create(Root)
		end
	end

	for Root in Visuals do
		if not Selected[Root] then
			Drop(Root)
		end
	end
end

function AnimalController.KnitStart()
	Templates = ReplicatedStorage.Assets:WaitForChild("Animals") :: Folder
	VisualsFolder = Instance.new("Folder")
	VisualsFolder.Name = "LocalAnimalVisuals"
	VisualsFolder.Parent = workspace
	GroundTilt.SetExcluded(VisualsFolder, Players.LocalPlayer.Character)
	Players.LocalPlayer.CharacterAdded:Connect(function(Character: Model)
		GroundTilt.SetExcluded(VisualsFolder, Character)
	end)

	RunService.PreAnimation:Connect(function()
		for _, Visual in Visuals do
			if Visual.GroundTilt then
				GroundTilt.Restore(Visual.GroundTilt)
			end
		end
	end)
	RunService.PreSimulation:Connect(function(DeltaTime: number)
		for _, Visual in Visuals do
			if Visual.GroundTilt then
				local Moving = Visual.Frame ~= Visual.BlendTarget
					or (Visual.Death == nil and (Visual.Motion == "Walk" or Visual.Motion == "Run"))
				GroundTilt.Apply(Visual.GroundTilt, Visual.Frame, DeltaTime, Moving, Visual.Death ~= nil and not Moving)
			end
		end
	end)

	CollectionService:GetInstanceAddedSignal(Config.RootTag):Connect(TrackRoot)
	CollectionService:GetInstanceRemovedSignal(Config.RootTag):Connect(UntrackRoot)
	for _, Instance in CollectionService:GetTagged(Config.RootTag) do
		TrackRoot(Instance)
	end

	local VisibilityElapsed = 0.25
	local AnimationElapsed = 0.05
	RunService.PreRender:Connect(function(DeltaTime: number)
		VisibilityElapsed += DeltaTime
		if VisibilityElapsed >= 0.25 then
			VisibilityElapsed = 0
			UpdateVisibility()
		end

		AnimationElapsed += DeltaTime
		local UpdateAnimation = AnimationElapsed >= 0.05
		local Now = if UpdateAnimation then workspace:GetServerTimeNow() else 0
		local Camera = if UpdateAnimation then workspace.CurrentCamera else nil
		local Listener = Camera and Camera.CFrame.Position
		if UpdateAnimation then
			AnimationElapsed = 0
		end

		for Root, Visual in Visuals do
			UpdateFrame(Root, Visual, DeltaTime)
			if UpdateAnimation then
				UpdateTracks(Root, Visual, Now)
				if Listener then
					UpdateFootstep(Visual, Listener, Now)
				end
			end
			UpdateArrows(Visual)
		end
	end)
end

return AnimalController
