local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local AnimationController = Knit.GetController("AnimationController")
local LocalizationController = Knit.GetController("LocalizationController")
local NpcBubbleController = Knit.GetController("NpcBubbleController")
local RenderController = Knit.GetController("RenderController")
local SoundEffectController = Knit.GetController("SoundEffectController")

local Misc = {}
local NumberIndicator = require(ReplicatedStorage.Shared.Utils.NumberIndicator)

local MiscVFX = ReplicatedStorage.Assets.VFX.Misc
local EATING_CLEANUP_DELAY = 2
local EatingVFX: BasePart?
local EatAnimation = ReplicatedStorage.Assets.Animations.Misc.Consumables.Eat :: Animation
local EatSounds = SoundService.SoundServicePackage.Misc.Consumables

local function PlayEatingEffect(Character: Model, Track: AnimationTrack)
	local Head = Character:FindFirstChild("Head")
	if not Head or not Head:IsA("BasePart") then
		return
	end

	-- Studio has more than one Misc folder. Find the one containing Eating.
	EatingVFX = EatingVFX or ReplicatedStorage.Assets.VFX
		:QueryDescendants('Folder[Name = "Misc"] > BasePart[Name = "Eating"]')[1] :: BasePart?
	if not EatingVFX then
		return
	end

	local Effect = EatingVFX:Clone()
	local MouthOffset = CFrame.new(0, -Head.Size.Y * 0.2, -(Head.Size.Z + Effect.Size.Z) * 0.5)
	Effect.CFrame = Head.CFrame * MouthOffset
	RenderController:WeldConstraint(Head, Effect)

	for _, Emitter in Effect:QueryDescendants("ParticleEmitter") :: { ParticleEmitter } do
		Emitter.Enabled = true
	end
	Effect.Parent = Head

	local Stopping = false
	local function StopEffect()
		if Stopping or not Effect.Parent then
			return
		end

		Stopping = true
		local ParticleLifetime = RenderController:StopParticles(Effect)
		Debris:AddItem(Effect, math.max(EATING_CLEANUP_DELAY, ParticleLifetime))
	end

	local StoppedConnection = Track.Stopped:Once(StopEffect)
	local DestroyingConnection = Track.Destroying:Once(StopEffect)
	Effect.Destroying:Once(function()
		StoppedConnection:Disconnect()
		DestroyingConnection:Disconnect()
	end)
end

function Misc.SpeechBubble(RenderData: { Character: Model, Text: string })
	NpcBubbleController:Show(RenderData.Character, LocalizationController:Translate(RenderData.Text))
end

function Misc.Eat(RenderData: { Character: Model })
	local Character = RenderData.Character
	if Character ~= Players.LocalPlayer.Character then
		return
	end

	SoundEffectController:PlayRandomFromFolder(EatSounds, true, Character)

	local Animator = AnimationController:GetAnimator(Character) :: Animator?
	if not Animator then
		return
	end

	local Track = Animator:GetTrackByAnimationId(EatAnimation.AnimationId)
	if not Track then
		Track = Animator:LoadAnimation(EatAnimation)
		Track.Priority = Enum.AnimationPriority.Action
		Track.Looped = false
	end

	if Track.IsPlaying then
		Track.TimePosition = 0
	else
		Track:Play()
		if Track.IsPlaying then
			PlayEatingEffect(Character, Track)
		end
	end
end

function Misc.LevelUp(RenderData: { Character: Model })
	local CharacterToRender = RenderData.Character

	local LevelUp = MiscVFX.LevelUp:Clone()
	RenderController:WeldConstraint(CharacterToRender, LevelUp)
	LevelUp:PivotTo(CharacterToRender:GetPivot())
	LevelUp.Parent = workspace.VFX

	RenderController:EmitParticles(LevelUp)

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		SoundEffectController:PlaySoundEffect("LevelUp", true, SoundService)
	end)
	Knit.GetController("HapticsController"):PlayForCharacter(CharacterToRender, "LevelUp")

	Debris:AddItem(LevelUp, 3)
end

function Misc.EarnExp(RenderData)
	local CharacterToRender = RenderData.Character

	local EarnExp = MiscVFX.EarnExp:Clone()
	RenderController:WeldConstraint(CharacterToRender, EarnExp)
	EarnExp:PivotTo(CharacterToRender:GetPivot())
	EarnExp.Parent = workspace.VFX

	RenderController:EmitParticles(EarnExp)

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		NumberIndicator:Indicate("+" .. RenderData.Amount, CharacterToRender, "Exp", 2)
	end)
	--SoundEffectController:PlaySoundEffect("LevelUp", true, CharacterToRender.PrimaryPart)

	Debris:AddItem(EarnExp, 3)
end

function Misc.Countdown(RenderData)
	local CharacterToRender = RenderData.Character

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		NumberIndicator:Countdown(RenderData.InitialValue, CharacterToRender, "Countdown", 2)
	end)
end

function Misc.MeditateNewRug(RenderData)
	local CharacterToRender = RenderData.Character

	local LevelUp = MiscVFX.MeditateNewRug:Clone()
	RenderController:WeldConstraint(CharacterToRender, LevelUp)
	LevelUp:PivotTo(CharacterToRender:GetPivot())
	LevelUp.Parent = workspace.VFX

	RenderController:EmitParticles(LevelUp)

	Debris:AddItem(LevelUp, 3)
end

function Misc.FishingCatch(RenderData: { Character: Model, FishName: string, Surface: Vector3 })
	Knit.GetController("FishingBobberController"):ShowCatch(RenderData.Character, RenderData.FishName, RenderData.Surface)
end

return Misc
