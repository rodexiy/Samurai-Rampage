local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RenderController = Knit.GetController("RenderController")
local SoundEffectController = Knit.GetController("SoundEffectController")

local OneMind = {}

local RUNNING_TAG = "OneMindRunning"
local WIND_FADE_IN = TweenInfo.new(0.15, Enum.EasingStyle.Sine)
local WIND_FADE_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Sine)
local HIDDEN_BEAM = NumberSequence.new(1)
local VFX = ReplicatedStorage.Assets.VFX.Skills.Kendo.OneMind.OneMind :: Model
local WindTemplate = ReplicatedStorage.Assets.VFX.Misc.WindBeams :: Model
local Animation = ReplicatedStorage.Assets.Animations.Skills.Kendo.OneMind.OneMindRelease :: Animation
local Sounds = SoundService:WaitForChild("SoundServicePackage"):WaitForChild("Combat"):WaitForChild("OneMind") :: Folder

type RenderData = { Character: Model }

local StopWindEffects: { [Model]: () -> () } = {}

local function PlaySound(Character: Model, Name: string)
	local Root = Character.PrimaryPart
	local Sound = Sounds:FindFirstChild(Name)
	if Root and Sound and Sound:IsA("Sound") then
		SoundEffectController:PlaySoundEffect(Sound, true, Root)
	end
end

local function AttachEffect(Effect: BasePart | Model, Root: BasePart, Offset: CFrame, WeldRoot: BasePart?)
	Effect:PivotTo(Root.CFrame * Offset)
	local Parts = Effect:QueryDescendants("BasePart") :: { BasePart }
	if Effect:IsA("BasePart") then
		table.insert(Parts, Effect)
	end

	for _, Part in Parts do
		Part.Massless = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
		Part.Anchored = false
	end

	if WeldRoot then
		RenderController:WeldConstraint(Root, WeldRoot)
	else
		for _, Part in Parts do
			RenderController:WeldConstraint(Root, Part)
		end
	end
	Effect.Parent = workspace.VFX
end

local function Emit(Template: BasePart | Model, Character: Model)
	local Root = Character.PrimaryPart
	if not Root then
		return
	end

	local Effect = Template:Clone()
	AttachEffect(Effect, Root, VFX:GetPivot():ToObjectSpace(Template:GetPivot()))
	RenderController:EmitParticles(Effect)
	Debris:AddItem(Effect, 3)
end

local function StopWind(Character: Model)
	local Cleanup = StopWindEffects[Character]
	if Cleanup then
		StopWindEffects[Character] = nil
		Cleanup()
	end
end

local function PrepareWindFade(Wind: Model): NumberValue
	local Opacity = Instance.new("NumberValue")
	Opacity.Name = "WindOpacity"
	Opacity.Parent = Wind

	local OriginalTransparency: { [Beam]: NumberSequence } = {}
	for _, Beam in Wind:QueryDescendants("Beam") :: { Beam } do
		OriginalTransparency[Beam] = Beam.Transparency
		Beam.Transparency = HIDDEN_BEAM
		Beam.Enabled = true
	end

	Opacity.Changed:Connect(function(Value: number)
		for Beam, Transparency in OriginalTransparency do
			if Value == 0 then
				Beam.Transparency = HIDDEN_BEAM
			elseif Value == 1 then
				Beam.Transparency = Transparency
			else
				local Keypoints = {}
				for Index, Keypoint in Transparency.Keypoints do
					Keypoints[Index] = NumberSequenceKeypoint.new(
						Keypoint.Time,
						1 - (1 - Keypoint.Value) * Value,
						Keypoint.Envelope * Value
					)
				end
				Beam.Transparency = NumberSequence.new(Keypoints)
			end
		end
	end)
	return Opacity
end

local function StartWind(Character: Model)
	if StopWindEffects[Character] then
		return
	end

	local Effect: Model?
	local Opacity: NumberValue?
	local function ClearEffect()
		if Effect then
			Effect:Destroy()
			Effect = nil
			Opacity = nil
		end
	end

	local function AttachWind()
		ClearEffect()
		local Root = Character.PrimaryPart
		if not Root then
			return
		end

		local Wind = WindTemplate:Clone()
		local WindOpacity = PrepareWindFade(Wind)
		AttachEffect(Wind, Root, CFrame.identity, Wind.PrimaryPart)
		Effect = Wind
		Opacity = WindOpacity
		TweenService:Create(WindOpacity, WIND_FADE_IN, { Value = 1 }):Play()
	end

	local RootChanged = Character:GetPropertyChangedSignal("PrimaryPart"):Connect(AttachWind)
	StopWindEffects[Character] = function()
		RootChanged:Disconnect()
		local Wind = Effect
		if not Wind or not Opacity or not Character:IsDescendantOf(workspace) or not Character.PrimaryPart then
			ClearEffect()
			return
		end

		local Fade = TweenService:Create(Opacity, WIND_FADE_OUT, { Value = 0 })
		Fade.Completed:Once(function()
			Wind:Destroy()
		end)
		Fade:Play()
	end
	AttachWind()
end

function OneMind.FirstSlash(Data: RenderData)
	Emit(VFX.FirstSlash, Data.Character)
	PlaySound(Data.Character, "FirstSlash")
end

function OneMind.Barrage(Data: RenderData)
	Emit(VFX.Barrage, Data.Character)
end

function OneMind.BarrageSound(Data: { Character: Model, Index: number })
	PlaySound(Data.Character, "Barrage" .. Data.Index)
end

function OneMind.Escorregando(Data: RenderData)
	PlaySound(Data.Character, "Escorregando")
end

function OneMind.Star(Data: RenderData)
	Emit(VFX.Star, Data.Character)
	PlaySound(Data.Character, "Star")
end

function OneMind.FinalSlash(Data: RenderData)
	Emit(VFX.FinalSlash, Data.Character)
	PlaySound(Data.Character, "FinalSlash")
end

function OneMind.SkipRun(Data: { Character: Model, TimePosition: number })
	local Humanoid = Data.Character:FindFirstChildWhichIsA("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	if not Animator then
		return
	end

	for _, Track in Animator:GetPlayingAnimationTracks() do
		if Track.Animation and Track.Animation.AnimationId == Animation.AnimationId then
			if Track.TimePosition < Data.TimePosition then
				Track.TimePosition = Data.TimePosition
			end
			break
		end
	end
end

function OneMind.Start()
	CollectionService:GetInstanceAddedSignal(RUNNING_TAG):Connect(StartWind)
	CollectionService:GetInstanceRemovedSignal(RUNNING_TAG):Connect(StopWind)
	for _, Character in CollectionService:GetTagged(RUNNING_TAG) do
		StartWind(Character)
	end
end

return OneMind
