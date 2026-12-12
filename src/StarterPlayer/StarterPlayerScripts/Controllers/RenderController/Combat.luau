local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Combat = {}

local Knit = require(ReplicatedStorage.Packages.Knit)
local BloodEngine = require(ReplicatedStorage.Assets.Libraries.BloodEngine)

local LightningBolt = require(ReplicatedStorage.Assets.Libraries.LightningBolt)
local LightningSparks = require(ReplicatedStorage.Assets.Libraries.LightningBolt.LightningSparks)

local RenderController = Knit.GetController("RenderController")
local SoundEffectController = Knit.GetController("SoundEffectController")
local ScreenParticleController = Knit.GetController("ScreenParticleController")
local AnimationController = Knit.GetController("AnimationController")

local CameraController = Knit.GetController("CameraController")
local HapticsController = Knit.GetController("HapticsController")

local CombatVFX = ReplicatedStorage.Assets.VFX.Combat
local Player = Players.LocalPlayer
local GROUND_BLOOD_INTERVAL = 0.25
local POSTURE_BREAK_RANGE = 25

local LastGroundBlood: { [Model]: number } = setmetatable({}, { __mode = "k" })
local AnimalHitSounds: { [number]: Sound } = {}

local Engine = BloodEngine.new({
	Limit = 500,
	Type = "Decal",
	Expansion = true,
	DecayDelay = { 3, 6 },
	DefaultSize = { 1.5, 2 },
	DefaultTransparency = { 0, 0.1 },
	OffsetRange = { -10, 10 },
	Filter = { workspace:WaitForChild("Entity") },
})

local UnequipEngine = BloodEngine.new({
	Limit = 500,
	Type = "Decal",
	Expansion = true,
	DefaultSize = { 1, 1.5 },
	DefaultTransparency = { 0, 0.1 },
	DecayDelay = { 3, 6 },
	OffsetRange = { -15, 15 },
	Filter = { workspace:WaitForChild("Entity") },
})

function Combat.AttackSlash(Data)
	local CharacterToRender = Data.Character
	local CFrameOffset = Data.SlashCFrame
	local SlashName = Data.Slash or "NormalSlash"
	local Reversed = Data.SlashReverse or false

	if Reversed then
		SlashName = "Reverse" .. SlashName
	end

	local Model = Instance.new("Model")
	local VFX

	if Data.SlashInstance then
		VFX = Data.SlashInstance:Clone()
		CFrameOffset = CFrame.Angles(VFX:GetPivot():ToOrientation())
	else
		if not CombatVFX.Slash:FindFirstChild(SlashName) then
			return
		end
		VFX = CombatVFX.Slash[SlashName]:Clone()
	end

	for _, Particle in VFX:GetDescendants() do
		if Particle:IsA("ParticleEmitter") then
			if CharacterToRender:GetAttribute("SwordOnFire") then
				Particle.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 195, 112)),
					ColorSequenceKeypoint.new(0.154, Color3.fromRGB(255, 94, 19)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 6, 6)),
				})
			elseif CharacterToRender:GetAttribute("ConfettiOnSword") then
				Particle.Color = ColorSequence.new(Color3.fromRGB(168, 87, 235))
			end
		end
	end

	VFX.Parent = Model
	Model.PrimaryPart = VFX
	Model:PivotTo(CharacterToRender:GetPivot() * CFrameOffset)

	VFX.Anchored = true
	--RenderController:WeldConstraint(CharacterToRender, Model)

	RenderController:EmitParticles(VFX)

	Model.Parent = workspace.VFX
	Debris:AddItem(Model, 2)
end

function Combat.DashSlashTrail(Data: { Character: Model, EndsAt: number })
	local Character = Data.Character
	local Remaining = Data.EndsAt - workspace:GetServerTimeNow()
	if Remaining <= 0 or not Character:GetAttribute("DashSlashing") then
		return
	end

	local Root = Character.PrimaryPart
	if Root then
		task.spawn(function()
			local Swing: Sound?
			if Character:GetAttribute("SwordOnFire") then
				Swing = SoundEffectController:PlayRandomFromFolder("FlameWoosh", true, Root)
			elseif Character:GetAttribute("ConfettiOnSword") then
				Swing = SoundEffectController:PlayRandomFromFolder("ConfettiWoosh", true, Root)
			else
				Swing = SoundEffectController:PlaySoundEffect("Swing", true, Root)
			end
			if Swing then
				SoundEffectController:AddPitchEffect(Swing, 0.85, 1.25)
			end
		end)
	end

	local Assets = Character:FindFirstChild("Assets")
	local WeaponFolder = Assets and Assets:FindFirstChild("Weapon")
	local Weapon = WeaponFolder and WeaponFolder:FindFirstChild("Weapon")
	local Trail = Weapon and Weapon:FindFirstChild("SwordTrail", true)
	if not Trail or not Trail:IsA("Trail") then
		return
	end

	local StateChanged: RBXScriptConnection?
	local function Stop()
		if not StateChanged then
			return
		end

		StateChanged:Disconnect()
		StateChanged = nil
		Trail.Enabled = false
	end

	Trail.Enabled = true
	StateChanged = Character:GetAttributeChangedSignal("DashSlashing"):Connect(function()
		if not Character:GetAttribute("DashSlashing") then
			Stop()
		end
	end)
	task.delay(Remaining, Stop)
end

function Combat.ScreenParticle(RenderData)
	local CharacterToRender = RenderData.Character

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		ScreenParticleController:EmitParticle(RenderData.Particle, RenderData.Duration)
	end)
end

local function RenderHit(Template: BasePart, Frame: CFrame)
	local VFX = Template:Clone()
	VFX.Anchored = true
	VFX.CanCollide = false
	VFX.CanQuery = false
	VFX.CanTouch = false
	VFX:PivotTo(Frame)
	VFX.Parent = workspace.VFX

	RenderController:EmitParticles(VFX)
	Debris:AddItem(VFX, 2)
end

function Combat.AnimalHit(Data: { AnimalId: number, RootCFrame: CFrame })
	RenderHit(CombatVFX.Hit :: BasePart, Data.RootCFrame)

	local Id = Data.AnimalId
	local ActiveSound = AnimalHitSounds[Id]
	if ActiveSound and ActiveSound.Parent then
		return
	end

	local Emitter = Instance.new("Attachment")
	Emitter.Name = "AnimalHitAudioEmitter"
	Emitter.Parent = workspace.Terrain
	Emitter.WorldPosition = Data.RootCFrame.Position

	local Sound = SoundEffectController:PlayRandomFromFolder("Hit", true, Emitter)
	if not Sound then
		Emitter:Destroy()
		return
	end

	AnimalHitSounds[Id] = Sound
	Sound.Destroying:Once(function()
		if AnimalHitSounds[Id] == Sound then
			AnimalHitSounds[Id] = nil
		end
		Emitter:Destroy()
	end)
end

function Combat.Blood(Data)
	local CharacterToRender = Data.Character
	local Attacker = Data.Attacker
	RenderController:ExecuteForCharacter(Attacker, function()
		CameraController:ShakeOnce(1.5, 12, 0.03, 0.15)
		HapticsController:Play("HitDealt")
	end)

	local RootPart = CharacterToRender and CharacterToRender.PrimaryPart
	if not RootPart then
		return
	end

	if not Data.Ranged then
		RenderController:ExecuteForCharacter(CharacterToRender, function()
			CameraController:ShakeOnce(2.5, 12, 0.03, 0.2)
			ScreenParticleController:EmitBurst("Blood", 1.5)
		end)
	end

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		HapticsController:Play(if Data.Ranged then "RangedHitTaken" else "HitTaken", {
			Side = HapticsController:GetSide(Data.AttackerPosition or (Attacker and Attacker:GetPivot().Position) or RootPart.Position),
		})
	end)

	local Template = CombatVFX.Hit
	if Attacker and Attacker:GetAttribute("SwordOnFire") then
		Template = CombatVFX.HitFlame
	elseif Attacker and Attacker:GetAttribute("ConfettiOnSword") then
		Template = CombatVFX.HitConfetti
	end

	RenderHit(Template :: BasePart, CharacterToRender:GetPivot())
	SoundEffectController:PlayRandomFromFolder("Hit", true, RootPart)

	local TargetPlayer = Players:GetPlayerFromCharacter(CharacterToRender)
	local Now = os.clock()
	if TargetPlayer and TargetPlayer:GetAttribute("BloodFX")
		and Now - (LastGroundBlood[CharacterToRender] or -math.huge) >= GROUND_BLOOD_INTERVAL then
		LastGroundBlood[CharacterToRender] = Now
		task.defer(function()
			if RootPart.Parent then
				Engine:EmitAmount(RootPart, nil, math.random(2, 5))
			end
		end)
	end
end

local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
local DeflectedCC = Lighting:WaitForChild("DeflectedCC") :: ColorCorrectionEffect
local DeflectedBlur = Lighting:WaitForChild("DeflectedBlur") :: BlurEffect
local Vignette = PlayerGui:WaitForChild("Temporary", math.huge):WaitForChild("Vignette") :: ScreenGui

function Combat.Deflect(Data)
	local CharacterToRender = Data.Character
	local RootPart = CharacterToRender.PrimaryPart
	if not RootPart then
		return
	end

	local IsCounter = Data.IsCounter

	local VFX = CombatVFX.Deflect:Clone()
	VFX:PivotTo(Data.RayCFrame or (CharacterToRender:GetPivot() * CFrame.new(0, 0, -1)))
	VFX.Floor.WorldCFrame = RootPart.CFrame * CFrame.new(0, -2.75, 0)
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	if not IsCounter then
		SoundEffectController:PlayRandomFromFolder("Deflect", true, RootPart)
	else
		SoundEffectController:PlaySoundEffect("Deflected", true, RootPart)
	end

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		CameraController:ShakeOnce(4, 18, 0.02, 0.3)
		HapticsController:Play("Parry")
	end)
	if not Data.Ranged then
		RenderController:ExecuteForCharacter(Data.Attacker, function()
			CameraController:ShakeOnce(4, 18, 0.02, 0.3)
			HapticsController:Play("Deflected")
		end)
	end

	Debris:AddItem(VFX.PointLight, 0.15)

	local function ScreenEffects(Char)
		local Viewer = Players:GetPlayerFromCharacter(Char)
		if not Viewer or not Viewer:GetAttribute("ScreenParticles") or Data.Ranged then
			return
		end

		local Blur = DeflectedBlur:Clone()
		Blur.Parent = Lighting
		Blur.Enabled = true

		TweenService:Create(Blur, TweenInfo.new(0.3, Enum.EasingStyle.Linear), { Size = 0 }):Play()

		Debris:AddItem(Blur, 0.3)

		local CC = DeflectedCC:Clone()
		CC.Parent = Lighting
		CC.Enabled = true

		TweenService:Create(
			CC,
			TweenInfo.new(0.5, Enum.EasingStyle.Linear),
			{ Contrast = 0, Saturation = 0, TintColor = Color3.fromRGB(255, 255, 255) }
		):Play()

		local VignetteGui = Vignette:Clone()
		VignetteGui.Effect.ImageTransparency = 0.65
		VignetteGui.Enabled = true
		VignetteGui.Parent = PlayerGui

		TweenService:Create(VignetteGui.Effect, TweenInfo.new(0.25, Enum.EasingStyle.Linear), { ImageTransparency = 1 })
			:Play()

		Debris:AddItem(VignetteGui, 0.3)

		Debris:AddItem(CC, 0.5)
	end

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		ScreenEffects(CharacterToRender)
	end)

	if not Data.Ranged then
		RenderController:ExecuteForCharacter(Data.Attacker, function()
			ScreenEffects(Data.Attacker)
		end)
	end

	Debris:AddItem(VFX, 1)
end

function Combat.HeavyDeflect(Data)
	local CharacterToRender = Data.Character

	local VFX = CombatVFX.HeavyDeflect:Clone()
	VFX:PivotTo(CharacterToRender:GetPivot())
	VFX.Parent = workspace.VFX
	VFX.Anchored = true
	RenderController:EmitParticles(VFX)
	Debris:AddItem(VFX, 1.5)

	if Data.PlaySound then
		SoundEffectController:PlayRandomFromFolder("Deflect", true, CharacterToRender.PrimaryPart)
	end

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		CameraController:ShakeOnce(2.5, 12, 0.02, 0.3)
		CameraController:PulseFieldOfView(-4, 0.12)
		HapticsController:Play("HeavyDeflect")
	end)
end

function Combat.Block(Data)
	local CharacterToRender = Data.Character
	local VFX = CombatVFX.Block:Clone()
	VFX:PivotTo(Data.RayCFrame or (CharacterToRender:GetPivot() * CFrame.new(0, 0, -1)))
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		CameraController:ShakeOnce(1.5, 14, 0.03, 0.18)
		HapticsController:Play("Block")
	end)

	if not Data.Ranged then
		RenderController:ExecuteForCharacter(Data.Attacker, function()
			CameraController:ShakeOnce(0.75, 12, 0.03, 0.15)
			HapticsController:Play("BlockAttacker")
		end)
	end

	SoundEffectController:PlayRandomFromFolder("Block", true, CharacterToRender.PrimaryPart)

	Debris:AddItem(VFX, 2)
end

local MiscFolder = game.ReplicatedStorage.Assets.VFX.Misc
function Combat.Roll(Data)
	local CharacterToRender = Data.Character
	local StartCFrame = Data.StartCFrame
	if not CharacterToRender then
		return
	end

	if Data.PlayAnimation and not CharacterToRender:GetAttribute("DashSlashing") then
		local Animation = ReplicatedStorage.Assets.Animations.Combat.Roll.Forward
		local Track = AnimationController:PlayAnimation(CharacterToRender, Animation)
		if Track then
			Track.Priority = Enum.AnimationPriority.Action
			local DashStarted = CharacterToRender:GetAttributeChangedSignal("DashSlashing"):Connect(function()
				if CharacterToRender:GetAttribute("DashSlashing") then
					Track:Stop(0.05)
				end
			end)
			Track.Stopped:Once(function()
				DashStarted:Disconnect()
			end)
		end
	end

	Knit.GetController("FootstepsController"):PlayArmorSound(CharacterToRender)

	local ConvertDirection = {
		Forward = CFrame.Angles(0, math.rad(180), 0),
		Backward = CFrame.Angles(0, 0, 0),
		Left = CFrame.Angles(0, math.rad(-90), 0),
		Right = CFrame.Angles(0, math.rad(90), 0),
	}

	local PlayerToRender = Players:GetPlayerFromCharacter(CharacterToRender)
	local HasLightningDash = false

	if PlayerToRender then
		HasLightningDash = PlayerToRender.UnlockedNodes:FindFirstChild("Lightning Dash") ~= nil
	end
	if CharacterToRender:GetAttribute("Race") == "Raijin" and HasLightningDash then
		local A1 = Instance.new("Attachment")
		A1.Parent = workspace.LightningHandler.PrimaryPart
		A1.WorldCFrame = StartCFrame

		local A2 = Instance.new("Attachment")
		A2.Parent = workspace.LightningHandler.PrimaryPart
		A2.WorldCFrame = CharacterToRender.HumanoidRootPart.CFrame

		local NewBolt = LightningBolt.new(A1, A2, 50)
		NewBolt.PulseSpeed = 20
		NewBolt.PulseLength = 2
		NewBolt.Thickness = 1
		NewBolt.FadeLength = 0.2
		NewBolt.AnimationSpeed = 20
		NewBolt.Frequency = 5
		NewBolt.Color = Color3.fromRGB(255, 255, 0)

		LightningSparks.new(NewBolt)

		local Lightning = MiscFolder.DashLightning:Clone()
		local Distance = (StartCFrame.Position - CharacterToRender.HumanoidRootPart.CFrame.Position).Magnitude

		local MiddleCFrame = CFrame.new(StartCFrame.Position, CharacterToRender.HumanoidRootPart.CFrame.Position)
			* CFrame.new(0, 0, -Distance / 2)
			* CFrame.Angles(0, math.rad(90), 0)
		Lightning.Size = Vector3.new(Distance, 3, 3)

		Lightning.CFrame = MiddleCFrame
		Lightning.Anchored = true
		Lightning.Parent = workspace.VFX
		RenderController:EmitParticles(Lightning)
		Debris:AddItem(Lightning, 5)
		Debris:AddItem(A1, 2)
		Debris:AddItem(A2, 2)

		local Sound = SoundEffectController:PlaySoundEffect("LightningTp", true, CharacterToRender.HumanoidRootPart)
		SoundEffectController:AddPitchEffect(Sound, 0.9, 1.1)

		return
	end

	SoundEffectController:PlaySoundEffect("Roll", true, CharacterToRender.PrimaryPart)
	local Dash = CombatVFX.Dash:Clone()

	local RayParams = RaycastParams.new()
	RayParams.FilterDescendantsInstances = { workspace:WaitForChild("Entity") }
	RayParams.FilterType = Enum.RaycastFilterType.Exclude
	RayParams.RespectCanCollide = true

	local cast = workspace:Raycast(
		CharacterToRender:GetPivot().Position,
		-(CharacterToRender:GetPivot().UpVector * 3.5),
		RayParams
	)

	if not cast then
		Dash:Destroy()
		return
	end
	for _, particle in Dash:GetDescendants() do
		if particle:IsA("ParticleEmitter") then
			local x = cast.Instance.Color
			particle.Color = ColorSequence.new(x, x)
		end
	end
	Dash:PivotTo(CharacterToRender:GetPivot() * CFrame.new(0, -2.5, 0) * ConvertDirection[Data.Direction])
	Dash.Parent = workspace.VFX
	Debris:AddItem(Dash, 5)
	RenderController:EmitParticles(Dash)
end

function Combat.Kanji(Data)
	local CharacterToRender = Data.Character
	local VFX = CombatVFX.Kanji:Clone()

	Debris:AddItem(VFX.PointLight, 0.15)

	VFX.Anchored = true
	VFX:PivotTo(CharacterToRender:GetPivot() * CFrame.new(0, 5, 0))
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	SoundEffectController:PlaySoundEffect("Kanji", true, CharacterToRender.PrimaryPart)

	Debris:AddItem(VFX, 3)
end

function Combat.DodgeKanji(Data)
	local CharacterToRender = Data.Character
	local VFX = CombatVFX.DodgeKanji:Clone()

	Debris:AddItem(VFX.PointLight, 0.15)
	VFX.Anchored = true
	VFX:PivotTo(CharacterToRender:GetPivot() * CFrame.new(0, 5, 0))
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	SoundEffectController:PlaySoundEffect("DodgeKanji", true, CharacterToRender.PrimaryPart)

	Debris:AddItem(VFX, 3)
end

function Combat.IncomingHit(Data)
	local CharacterToRender = Data.Character
	HapticsController:Play("IncomingHit")
	SoundEffectController:PlaySoundEffect("Kanji", true)
	local Exclamation = CombatVFX.IncomingHit:Clone()
	Exclamation.Anchored = true
	Exclamation:PivotTo(CharacterToRender:GetPivot())
	Exclamation.Parent = workspace.VFX
	RenderController:EmitParticles(Exclamation)
	Debris:AddItem(Exclamation, 1)
end

function Combat.UnequipBlood(Data)
	local CharacterToRender = Data.Character
	local Root = CharacterToRender.PrimaryPart
	if not Root then
		return
	end

	local Assets = CharacterToRender:FindFirstChild("Assets")
	local WeaponFolder = Assets and Assets:FindFirstChild("Weapon")
	local Weapon = WeaponFolder and WeaponFolder:FindFirstChild("Weapon") :: Model?
	local Position = (Root.CFrame * CFrame.new(1.5, -1, -1)).Position

	if Weapon and Weapon.PrimaryPart then
		Position = Weapon.PrimaryPart
	end

	local CharacterPlayer = Players:GetPlayerFromCharacter(CharacterToRender)
	if not CharacterPlayer then
		return
	end
	if CharacterPlayer:GetAttribute("BloodFX") then
		UnequipEngine:EmitAmount(Position, Root.CFrame.RightVector, math.random(4, 6))
	end
end

function Combat.Dodge(Data)
	local CharacterToRender = Data.Character

	HapticsController:PlayForCharacter(CharacterToRender, "Dodge")

	local VFX = CombatVFX.Dodge:Clone()
	VFX.Anchored = true
	--RenderController:WeldConstraint(VFX, CharacterToRender.PrimaryPart)
	VFX:PivotTo(CharacterToRender:GetPivot())
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	Debris:AddItem(VFX, 1.5)
end
function Combat.SheathStar(Data)
	local CharacterToRender = Data.Character

	local Assets = CharacterToRender:FindFirstChild("Assets")
	local WeaponFolder = Assets and Assets:FindFirstChild("Weapon")
	local WeaponModel = WeaponFolder and WeaponFolder:FindFirstChild("Weapon") :: Model?
	if not WeaponModel or not WeaponModel.PrimaryPart then
		return
	end

	SoundEffectController:PlaySoundEffect("SheathStar", true, CharacterToRender.PrimaryPart)
	local VFX = CombatVFX.SheathStar:Clone()
	VFX:PivotTo(WeaponModel.PrimaryPart:GetPivot())
	VFX.Anchored = true
	--RenderController:WeldConstraint(VFX, WeaponModel.PrimaryPart)
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	Debris:AddItem(VFX, 1.5)
end

function Combat.PostureBreak(Data)
	local CharacterToRender = Data.Character
	local Root = CharacterToRender.PrimaryPart
	if Root then
		task.spawn(function()
			SoundEffectController:PlaySoundEffect("PostureBreak", true, Root)
		end)
	end

	RenderController:ExecuteForCharacter(CharacterToRender, function()
		AnimationController:StopAnimationFind(CharacterToRender, "Block")
	end)

	if CharacterToRender == Player.Character then
		HapticsController:Play("PostureBroken")
	else
		HapticsController:PlayAt("PostureBreakEnemy", CharacterToRender:GetPivot().Position, POSTURE_BREAK_RANGE)
	end

	local VFX = CombatVFX.PostureBreak:Clone()
	Debris:AddItem(VFX.PointLight, 0.15)

	VFX.Anchored = true
	VFX:PivotTo(CharacterToRender:GetPivot())
	RenderController:EmitParticles(VFX)
	VFX.Parent = workspace.VFX

	Debris:AddItem(VFX, 5)
end

for _, Sound: Sound in game:GetDescendants() do
	if Sound:IsA("Sound") and Sound.SoundId == "rbxassetid://3537873683" then
		print(Sound)
	end
end

return Combat
