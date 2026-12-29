local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- The ring of the hammer and the sparks when an NPC works at an anvil
-- (ServerStorage.Services.Services.NpcRoutines.Kotetsu), timed to the swing the server started. Both come
-- from the AnvilImpact attachment in the NPC's root, where the hammer lands.
local SmithController = Knit.CreateController({ Name = "SmithController" })

local NpcTag = "Npc"
local ForgingActivity = "Forging"
local StrikeId = (ReplicatedStorage.Assets.Tools.Pickaxe.Animations.Activated :: Animation).AnimationId
-- How far into the swing the hammer lands.
local ImpactSeconds = 0.38
local HearDistance = 110
local ImpactName = "AnvilImpact"
local SoundFolder = "AnvilHit"
-- No two blows ring the same.
local PitchRange = NumberRange.new(0.94, 1.08)

local Rolls = Random.new()

local RenderController
local SoundEffectController

local function IsStriking(Npc: Model): boolean
	return Npc:GetAttribute("RoutineActivity") == ForgingActivity and Npc:GetAttribute("RoutineAnimation") == StrikeId
end

local function PlayBlow(Npc: Model)
	local Root = Npc.PrimaryPart
	local Impact = Root and Root:FindFirstChild(ImpactName) :: Attachment?
	local Camera = workspace.CurrentCamera
	if not Impact or not Camera or (Camera.CFrame.Position - Impact.WorldPosition).Magnitude > HearDistance then
		return
	end

	RenderController:EmitParticles(Impact)
	local Sound: Sound? = SoundEffectController:PlayRandomFromFolder(SoundFolder, true, Impact)
	if Sound then
		Sound.PlaybackSpeed *= Rolls:NextNumber(PitchRange.Min, PitchRange.Max)
	end
end

local function Watch(Npc: Instance)
	if not Npc:IsA("Model") then
		return
	end

	-- The animation is set after its start time, in the same frame.
	Npc:GetAttributeChangedSignal("RoutineAnimation"):Connect(function()
		if not IsStriking(Npc) then
			return
		end
		task.delay(ImpactSeconds, function()
			if IsStriking(Npc) then
				PlayBlow(Npc)
			end
		end)
	end)
end

function SmithController.KnitInit()
	RenderController = Knit.GetController("RenderController")
	SoundEffectController = Knit.GetController("SoundEffectController")
end

function SmithController.KnitStart()
	CollectionService:GetInstanceAddedSignal(NpcTag):Connect(Watch)
	for _, Npc in CollectionService:GetTagged(NpcTag) do
		Watch(Npc)
	end
end

return SmithController
