local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- NPCs that were shot (tagged Wounded by NpcShotService) hold their shoulder, as a badly hurt player
-- does (DamagedAnimationController). The animation only moves the arms, so they still walk and run.
local NpcWoundController = Knit.CreateController({ Name = "NpcWoundController" })

type Wound = { Connections: { RBXScriptConnection }, Track: AnimationTrack? }

local TAG = "Wounded"
local FADE_TIME = 0.2
-- With any of these set, the arms are busy with something else.
local BLOCKING_ATTRIBUTES = { "WeaponEquipped", "Died", "Downed", "Ragdoll", "RagdollRecoveryId" }

local Animation = ReplicatedStorage.Assets.Animations.Combat.DamageReaction.DamageFlinch :: Animation

local Wounds: { [Model]: Wound } = {}

local function IsBlocked(Npc: Model): boolean
	for _, Attribute in BLOCKING_ATTRIBUTES do
		if Npc:GetAttribute(Attribute) then
			return true
		end
	end
	return false
end

local function LoadTrack(Npc: Model): AnimationTrack?
	local Humanoid = Npc:FindFirstChildWhichIsA("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	if not Animator then
		return nil
	end

	local Track = Animator:LoadAnimation(Animation)
	Track.Name = Animation.Name
	Track.Looped = true
	Track.Priority = Enum.AnimationPriority.Action
	return Track
end

local function Refresh(Npc: Model)
	local Wound = Wounds[Npc]
	if not Wound then
		return
	end

	if IsBlocked(Npc) then
		if Wound.Track then
			Wound.Track:Stop(FADE_TIME)
		end
		return
	end

	Wound.Track = Wound.Track or LoadTrack(Npc)
	if Wound.Track and not Wound.Track.IsPlaying then
		Wound.Track:Play(FADE_TIME)
	end
end

local function Bind(Npc: Instance)
	if not Npc:IsA("Model") or Wounds[Npc] then
		return
	end

	local Wound: Wound = { Connections = {}, Track = nil }
	Wounds[Npc] = Wound
	for _, Attribute in BLOCKING_ATTRIBUTES do
		-- Let the ragdoll controller release the Animator before playback resumes.
		table.insert(Wound.Connections, Npc:GetAttributeChangedSignal(Attribute):Connect(function()
			task.defer(Refresh, Npc)
		end))
	end
	Refresh(Npc)
end

local function Unbind(Npc: Instance)
	local Wound = Wounds[Npc :: Model]
	if not Wound then
		return
	end

	Wounds[Npc :: Model] = nil
	for _, Connection in Wound.Connections do
		Connection:Disconnect()
	end
	if Wound.Track then
		Wound.Track:Stop(FADE_TIME)
		task.delay(FADE_TIME, Wound.Track.Destroy, Wound.Track)
	end
end

function NpcWoundController.KnitStart()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(Bind)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(Unbind)
	for _, Npc in CollectionService:GetTagged(TAG) do
		Bind(Npc)
	end
end

return NpcWoundController
