local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local ExecutionService = Knit.CreateService({
	Name = "ExecutionService",
	Client = {},
})

ExecutionService.Executed = Instance.new("BindableEvent")

local ONI_HEAL_FRACTION = 0.55

local HitboxService
local RenderService
local QuestService
local SkillTreeService
local KillStreakService
local LayerService
local CrimeService

function ExecutionService:CanExecute(Attacker: Model, Character: Model): boolean
	return Attacker ~= Character and Attacker.Parent ~= nil and Character.Parent ~= nil
		and not (Attacker:GetAttribute("IsAI") and Character:GetAttribute("IsAI") and not CrimeService:AreFoes(Attacker, Character))
		and not Attacker:GetAttribute("RoninDueling") and not Attacker:GetAttribute("RoninYielding")
		and not Character:GetAttribute("RoninDueling") and not Character:GetAttribute("RoninYielding")
		and not Character:GetAttribute("Died") and Character:GetAttribute("Downed") == true
		and LayerService:CanInteract(Attacker, Character) and not QuestService:BlocksPlayerDamage(Character, Attacker)
end

-- Part of the maximum health the killer recovers. Sources don't add up; the best one counts.
local function GetHealFraction(Attacker: Model, BaseFraction: number?): number
	local Fraction = BaseFraction or 0
	if SkillTreeService:IsSkillUnlocked(Attacker, "Oni Health Recovery") then
		return math.max(Fraction, ONI_HEAL_FRACTION)
	elseif SkillTreeService:IsSkillUnlocked(Attacker, "Health Recovery") then
		return math.max(Fraction, TalentConfig.Effects.ExecutionHealFraction)
	end

	return Fraction
end

-- Kills Character for good and rewards the killer, whether or not it was downed first.
function ExecutionService:Kill(Attacker: Model, Character: Model, HealFraction: number?)
	Character:SetAttribute("Died", true)
	self.Executed:Fire(Attacker, Character)

	local ValidReward = not Character:GetAttribute("NoRewards") and not Character:GetAttribute("WisdomWorldMob")
	local Fraction = if ValidReward then GetHealFraction(Attacker, HealFraction) else 0
	if Fraction > 0 then
		local MaxHealth = Attacker:GetAttribute("MaxHealth")
		Attacker:SetAttribute("Health", math.clamp(Attacker:GetAttribute("Health") + MaxHealth * Fraction, 0, MaxHealth))
	end

	if not Character:GetAttribute("IsAI") then
		Attacker:SetAttribute("Stamina", Attacker:GetAttribute("MaxStamina"))
	end

	local Player = Players:GetPlayerFromCharacter(Attacker)
	if Player and ValidReward then
		KillStreakService:HandlePlayerKill(Attacker, Character)
		QuestService:CallQuestFunction(Player, "Kill", Character)
	end
end

function ExecutionService:Execute(Attacker: Model, Character: Model, Ranged: boolean?, HealFraction: number?): boolean
	if not self:CanExecute(Attacker, Character) then
		return false
	end

	-- Ranged hits have already rendered blood through HitService.
	if not Ranged then
		RenderService:RenderNearby("Combat", "Blood", {
			Character = Character,
			Attacker = Attacker,
			AttackerPosition = Attacker:GetPivot().Position,
		})
	end
	self:Kill(Attacker, Character, HealFraction)

	return true
end

function ExecutionService:GetCharactersInRange(Attacker: Model): { Model }
	local Root = Attacker.PrimaryPart
	if not Root then
		return {}
	end

	return HitboxService:GetCharactersInBoxArea(
		Root.CFrame * CFrame.new(0, 0, -2.5),
		Vector3.new(5, 7, 5),
		nil,
		Attacker
	)
end

function ExecutionService:ExecuteInRange(Attacker: Model)
	-- These races devour the fallen instead (DevourService).
	if RaceTraits.Get(Attacker).DevourHeal then
		return
	end

	for _, Character in self:GetCharactersInRange(Attacker) do
		self:Execute(Attacker, Character)
	end
end

function ExecutionService.KnitInit()
	HitboxService = Knit.GetService("HitboxService")
	RenderService = Knit.GetService("RenderService")
	QuestService = Knit.GetService("QuestService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	KillStreakService = Knit.GetService("KillStreakService")
	LayerService = Knit.GetService("LayerService")
	CrimeService = Knit.GetService("CrimeService")
end

function ExecutionService.KnitStart() end

return ExecutionService
