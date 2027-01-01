local FloatingPassage = {}

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local DebounceService = Knit.GetService("DebounceService")
local SkillService = Knit.GetService("SkillService")
local AnimationService = Knit.GetService("AnimationService")
local RenderService = Knit.GetService("RenderService")
local HitboxService = Knit.GetService("HitboxService")
local HitService = Knit.GetService("HitService")
local LagCompensationService = Knit.GetService("LagCompensationService")
local WeaponService = Knit.GetService("WeaponService")
local SoundEffectService = Knit.GetService("SoundEffectService")
local StaminaService = Knit.GetService("StaminaService")
local SkillTreeService = Knit.GetService("SkillTreeService")
local DamageService = Knit.GetService("DamageService")

local GetModelMass = require(ReplicatedStorage.Shared.Utils.GetModelMass)

local Validate = require(ReplicatedStorage.Shared.Validate)
local Debounce = 25
local Speed = 0.5
local BaseDamage = 25
local SlashDamageShares = { 0.12, 0.16, 0.20, 0.24, 0.28 }

local Assets = ReplicatedStorage.Assets.VFX.Skills.Kendo.FloatingPassage
type Cast = { Animation: AnimationTrack, UnlockAttack: () -> () }
local Casts: { [Model]: Cast } = setmetatable({}, { __mode = "k" }) :: any

local function FinishCast(Attacker: Model, Active: Cast)
	if Casts[Attacker] ~= Active then
		return
	end
	Casts[Attacker] = nil
	if Attacker:IsDescendantOf(workspace) then
		Active.UnlockAttack()
		WeaponService:SwordTrailsEnabled(Attacker, false)
		SkillService:SetSkillData(Attacker, "FloatingPassage", nil)
	end
end

local function ChangeColor(CharacterToRender: Model, VFX: BasePart)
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
end
function FloatingPassage.Charge(Attacker: Model, Data: { any })
	SkillService:SetSkillData(Attacker, "FloatingPassage", "Charge")

	local Animation = AnimationService:PlayAnimation(Attacker, "FloatingPassageRelease") :: AnimationTrack?
	if not Animation then
		FloatingPassage.Cancel(Attacker)
		return
	end
	local Active: Cast = {
		Animation = Animation,
		UnlockAttack = DebounceService:AddDebounce(Attacker, "UsingSkillCantAttack", 2.5),
	}
	Casts[Attacker] = Active
	Animation.Stopped:Once(function()
		FinishCast(Attacker, Active)
	end)
	Animation.Priority = Enum.AnimationPriority.Action4
	Animation:AdjustSpeed(Speed)

	RenderService:RenderNearby("Combat", "Kanji", { Character = Attacker })
	task.wait(0.25)

	if Casts[Attacker] ~= Active or not Attacker:IsDescendantOf(workspace) then
		return
	end

	FloatingPassage.Release(Attacker, Data, Active)
end

function FloatingPassage.Release(Attacker: Model, Data: { any }, Active: Cast)
	local Animation = Active.Animation
	local RootPart = Attacker.PrimaryPart
	if not Animation.IsPlaying or not RootPart then
		FloatingPassage.Cancel(Attacker)
		return
	end
	SkillService:SetSkillData(Attacker, "FloatingPassage", "Release")
	WeaponService:SwordTrailsEnabled(Attacker, true)

	local VFX = Assets.FloatingPassage:Clone() :: BasePart
	VFX:PivotTo(
		RootPart:GetPivot() * CFrame.new(-0.126, -0.562, -2.254) * CFrame.Angles(0, math.rad(-180), math.rad(-15.14))
	)
	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = RootPart
	Weld.Part1 = VFX
	Weld.Parent = VFX
	ChangeColor(Attacker, VFX)
	local NextSlash = 1
	VFX.Parent = workspace.VFX
	Animation:GetMarkerReachedSignal("StartHitbox"):Connect(function(duration)
		if Attacker:GetAttribute("PostureBreak") or Attacker:GetAttribute("Ragdoll") or Attacker:GetAttribute("Clashed") then
			FloatingPassage.Cancel(Attacker)
			return
		end

		local Slash = NextSlash
		local DamageShare = SlashDamageShares[Slash]
		if not DamageShare then
			return
		end
		NextSlash += 1

		if Slash >= 4 then
			local BodyVelocity = Instance.new("BodyVelocity")
			BodyVelocity.MaxForce = Vector3.new(0, 1, 0) * 5000 * GetModelMass(Attacker)
			BodyVelocity.Velocity = Attacker:GetPivot().UpVector * (4.25 * Slash)
			BodyVelocity.P = 850
			BodyVelocity.Parent = RootPart
			Debris:AddItem(BodyVelocity, 0.15)
			if Slash == 5 then
				local AlignPosition = Instance.new("AlignPosition")
				AlignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
				AlignPosition.ForceLimitMode = Enum.ForceLimitMode.PerAxis
				AlignPosition.Attachment0 = RootPart.RootAttachment
				AlignPosition.MaxAxesForce = Vector3.new(0, 10 * GetModelMass(Attacker), 0)
				AlignPosition.Position = Attacker.Torso.Position
				AlignPosition.Responsiveness = 100
				AlignPosition.Parent = RootPart
				TweenService:Create(AlignPosition, TweenInfo.new(0.3), { Responsiveness = 5 }):Play()
				Debris:AddItem(AlignPosition, 0.3)
			end
		end
		RenderService:EmitParticles(VFX["A" .. Slash])
		duration = duration + (duration - (duration * Speed))
		DebounceService:AddDebounce(Attacker, "Attack", duration)
		local Swing = SoundEffectService:CustomSwordWoosh(Attacker, "M1")
		SoundEffectService:AddPitchEffect(Swing, 0.9, 1.1)
		local HeavyDeflect = SkillTreeService:IsSkillUnlocked(Attacker, "Heavy Deflect")
		local function Hitted(Character: Model)
			local Damage = DamageService:CalculateWeaponSkillDamage(Attacker, Character, BaseDamage) * DamageShare
			task.delay(LagCompensationService:GetCompensation(Character), function()
				if Casts[Attacker] ~= Active then
					return
				end
				HitService:NormalHit(
					Character,
					Attacker,
					Damage,
					{ By = "Weapon", HeavyDeflect = (Slash == 5 and HeavyDeflect) }
				)
			end)
		end
		task.wait(0.1)
		if not RootPart:IsDescendantOf(workspace) or Attacker:GetAttribute("Clashed") or not Animation.IsPlaying then
			return
		end
		if Slash >= 4 then
			HitboxService:CreatePartHitbox(Attacker, {
				Size = Vector3.new(15, 5.5, 13.5),
				CFrame = RootPart:GetPivot() * CFrame.new(0, -3, -7) * CFrame.Angles(math.rad(-35), 0, 0),
				Frames = 16,
				IgnoreCheck = true,
				Layer = Data.Layer,
			}, Hitted)
		else
			HitboxService:CreatePartHitbox(
				Attacker,
				{ Size = Vector3.new(7.5, 7.5, 7.5), Frames = 16, IgnoreCheck = true, Layer = Data.Layer },
				Hitted
			)
		end
	end)
	Debris:AddItem(VFX, 3)
end

function FloatingPassage.Cancel(Attacker: Model)
	DebounceService:RemoveDebounce(Attacker, "FloatingPassageDebounce")
	local Active = Casts[Attacker]
	if Active then
		FinishCast(Attacker, Active)
		Active.Animation:Stop()
	else
		SkillService:SetSkillData(Attacker, "FloatingPassage", nil)
	end
end

function FloatingPassage.Caller(Attacker: Model, Data: { any })
	local StaminaCost = Attacker:GetAttribute("SwordStaminaCost") * 4
	if
		Validate:CanUseSkill(Attacker, StaminaCost)
		and Attacker:GetAttribute("WeaponEquipped")
		and not Attacker:GetAttribute("FloatingPassageDebounce")
	then
		DebounceService:AddDebounce(Attacker, "FloatingPassageDebounce", Debounce, true)

		StaminaService:RemoveStamina(Attacker, StaminaCost)
		task.spawn(function()
			FloatingPassage.Charge(Attacker, Data)
		end)

		return true
	end
	return false
end

function FloatingPassage.Start() end

return FloatingPassage
