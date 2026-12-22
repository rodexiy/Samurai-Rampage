local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.RewardBoxConfig)

local RewardBoxController = Knit.CreateController({ Name = "RewardBoxController" })
local Player = Players.LocalPlayer
local RewardBoxService
local AnimationController

type BoxView = {
	Model: Model,
	State: string?,
	Animator: Animator?,
	Track: AnimationTrack?,
	LootSound: Sound?,
	Connection: RBXScriptConnection?,
}

local Views: { [Instance]: BoxView } = {}
local EffectClasses = "ParticleEmitter, Beam, Trail, Light"

local function CreateAnimation(Name: string, Id: string): Animation
	local Animation = Instance.new("Animation")
	Animation.Name = Name
	Animation.AnimationId = Id
	return Animation
end

local PlayerOpening = CreateAnimation("OpenRewardBox", Config.OpenPlayerAnimation)
local BoxOpening = CreateAnimation("RewardBoxOpening", Config.OpenBoxAnimation)
local BoxOpened = CreateAnimation("RewardBoxOpened", Config.OpenedBoxAnimation)

local function CreateSound(Name: string, Id: string, Looped: boolean): Sound
	local Sound = Instance.new("Sound")
	Sound.Name = Name
	Sound.SoundId = Id
	Sound.Looped = Looped
	Sound.Volume = 0.5
	Sound.RollOffMinDistance = 4.5
	Sound.RollOffMaxDistance = 56
	return Sound
end

local BoxOpeningSound = CreateSound("Open", Config.OpenSound, false)
local BoxLootSound = CreateSound("LootLoop", Config.LootLoopSound, true)

local function PlayOpeningSound(Part: BasePart)
	local Existing = Part:FindFirstChild("Open")
	local Sound = if Existing and Existing:IsA("Sound") then Existing else BoxOpeningSound:Clone()
	Sound.SoundId = Config.OpenSound
	Sound.Looped = false
	Sound.Parent = Part
	Sound:Play()
end

local function StopLootSound(View: BoxView)
	local Sound = View.LootSound
	if Sound then
		View.LootSound = nil
		Sound:Stop()
		Sound:Destroy()
	end
end

local function StopBoxTrack(View: BoxView)
	local Track = View.Track
	if Track then
		View.Track = nil
		Track:Stop(0)
		Track:Destroy()
	end
end

local function PlayBoxTrack(View: BoxView, Animation: Animation, Looped: boolean, Elapsed: number)
	local Animator = View.Animator
	if not Animator then
		return
	end

	StopBoxTrack(View)
	local Track = Animator:LoadAnimation(Animation)
	View.Track = Track
	Track.Looped = Looped
	Track:Play(0)
	if Elapsed > 0 and Track.Length > 0 then
		Track.TimePosition = if Looped then Elapsed % Track.Length else math.min(Elapsed, Track.Length)
	end
end

local function SilenceEffects(Model: Model)
	for _, Effect in Model:QueryDescendants(EffectClasses) do
		if Effect:IsA("ParticleEmitter") or Effect:IsA("Trail") then
			Effect.Enabled = false
			Effect:Clear()
		elseif Effect:IsA("Beam") or Effect:IsA("Light") then
			Effect.Enabled = false
		end
	end
end

local function OpenedEffect(View: BoxView)
	local Container = View.Model:FindFirstChild("OpenedVFX")
	if not Container then
		return
	end

	local OpenedAt = View.Model:GetAttribute(Config.OpenedTimeAttribute)
	local Elapsed = if typeof(OpenedAt) == "number" then math.max(0, workspace:GetServerTimeNow() - OpenedAt) else 0
	for _, Effect in Container:QueryDescendants(EffectClasses) do
		if Effect:IsA("ParticleEmitter") then
			local Delay = Effect:GetAttribute("EmitDelay") or 0
			local Duration = Effect:GetAttribute("EmitDuration") or 0
			local Count = Effect:GetAttribute("EmitCount") or 0
			local Remaining = Delay + Duration - Elapsed
			local PlayBurst = Count > 0 and Elapsed <= Delay + 1
			if Remaining <= 0 and not PlayBurst then
				continue
			end

			local WaitTime = math.max(0, Delay - Elapsed)
			task.delay(WaitTime, function()
				if Views[View.Model] ~= View or View.State ~= "Open" or not Effect.Parent then
					return
				end

				if Duration > 0 and Remaining > WaitTime then
					Effect.Enabled = true
					task.delay(Remaining - WaitTime, function()
						if Views[View.Model] == View and Effect.Parent then
							Effect.Enabled = false
						end
					end)
				end

				if PlayBurst then
					Effect:Emit(Count)
				end
			end)
		elseif Effect:IsA("Trail") or Effect:IsA("Beam") or Effect:IsA("Light") then
			Effect.Enabled = true
		end
	end
end

local function UpdateBox(View: BoxView)
	local Model = View.Model
	local State = Model:GetAttribute(Config.StateAttribute)
	if typeof(State) ~= "string" or State == View.State then
		return
	end

	View.State = State
	if State == "Opening" then
		local StartedAt = Model:GetAttribute(Config.OpeningTimeAttribute)
		local LidStartsAt = (if typeof(StartedAt) == "number" then StartedAt else workspace:GetServerTimeNow()) + Config.LidDelay
		task.delay(math.max(0, LidStartsAt - workspace:GetServerTimeNow()), function()
			if Views[Model] ~= View or View.State ~= "Opening" or not Model:IsDescendantOf(workspace) then
				return
			end

			local Elapsed = math.max(0, workspace:GetServerTimeNow() - LidStartsAt)
			PlayBoxTrack(View, BoxOpening, false, Elapsed)
			local Part = Model.PrimaryPart
			if Part then
				PlayOpeningSound(Part)
			end
		end)
	elseif State == "Open" or State == "Looted" then
		if not View.Track or View.Track.Animation ~= BoxOpened then
			PlayBoxTrack(View, BoxOpened, true, 0)
		end

		if State == "Open" then
			local Part = Model.PrimaryPart
			if Part then
				local Sound = BoxLootSound:Clone()
				Sound.Parent = Part
				View.LootSound = Sound
				Sound:Play()
			end

			OpenedEffect(View)
		else
			StopLootSound(View)
			SilenceEffects(Model)
		end
	end
end

local function TrackBox(InstanceToTrack: Instance)
	if not InstanceToTrack:IsA("Model") or not InstanceToTrack:IsDescendantOf(workspace) or Views[InstanceToTrack] then
		return
	end

	local Rig = InstanceToTrack:FindFirstChildWhichIsA("AnimationController")
	local View: BoxView = {
		Model = InstanceToTrack,
		Animator = Rig and Rig:FindFirstChildWhichIsA("Animator"),
	}
	Views[InstanceToTrack] = View
	View.Connection = InstanceToTrack:GetAttributeChangedSignal(Config.StateAttribute):Connect(function()
		UpdateBox(View)
	end)
	UpdateBox(View)
end

local function ForgetBox(InstanceToForget: Instance)
	local View = Views[InstanceToForget]
	if not View then
		return
	end

	Views[InstanceToForget] = nil
	if View.Connection then
		View.Connection:Disconnect()
	end
	StopBoxTrack(View)
	StopLootSound(View)
end

local function PlayPlayerOpening(Character: Model)
	if Character ~= Player.Character then
		return
	end

	local Track: AnimationTrack? = AnimationController:PlayAnimation(Character, PlayerOpening)
	if Track then
		Track.Looped = false
		Track.Priority = Enum.AnimationPriority.Action
		Track.Ended:Once(function()
			Track:Destroy()
		end)
	end
end

function RewardBoxController.KnitInit()
	RewardBoxService = Knit.GetService("RewardBoxService")
	AnimationController = Knit.GetController("AnimationController")
end

function RewardBoxController.KnitStart()
	RewardBoxService.PlayOpening:Connect(PlayPlayerOpening)
	CollectionService:GetInstanceAddedSignal(Config.Tag):Connect(TrackBox)
	CollectionService:GetInstanceRemovedSignal(Config.Tag):Connect(ForgetBox)

	for _, Model in CollectionService:GetTagged(Config.Tag) do
		TrackBox(Model)
	end

	task.spawn(function()
		ContentProvider:PreloadAsync({ PlayerOpening, BoxOpening, BoxOpened, BoxOpeningSound, BoxLootSound })
	end)
end

return RewardBoxController
