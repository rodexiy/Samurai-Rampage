local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RenderController = Knit.GetController("RenderController")
local SoundEffectController = Knit.GetController("SoundEffectController")

local Template = ReplicatedStorage.Assets.VFX.Races.Kitsune.Shapeshift.Torso :: BasePart
local Sounds = SoundService.SoundServicePackage.Skill.Kitsune
local TransformSound = Sounds.KitsuneTransform :: Sound
local RevertSound = Sounds.KitsuneRevert :: Sound

local KitsuneShapeshift = {}

function KitsuneShapeshift.Transition(Data: { Character: Model, RootCFrame: CFrame, Transformed: boolean })
	local Character = Data.Character
	local Torso = Character:FindFirstChild("Torso") :: BasePart?
	local Mount = Torso or Character.PrimaryPart
	local Effect = Template:Clone()
	Effect.Name = "Shapeshift"
	Effect.Anchored = true
	Effect.CanCollide = false
	Effect.CanQuery = false
	Effect.CanTouch = false
	Effect.CFrame = if Mount then Mount.CFrame else Data.RootCFrame
	Effect.Parent = workspace.VFX

	if Mount then
		RenderController:RenderSteppedWeldConstraint(Mount, Effect)
	end

	RenderController:EmitParticles(Effect)
	local Light = Effect:FindFirstChildWhichIsA("PointLight")
	if Light then
		TweenService:Create(Light, TweenInfo.new(0.45), { Brightness = 0 }):Play()
	end
	Debris:AddItem(Effect, 2)

	if Mount then
		local Sound = if Data.Transformed then TransformSound else RevertSound
		SoundEffectController:PlaySoundEffect(Sound, true, Mount)
	end
end

return KitsuneShapeshift
