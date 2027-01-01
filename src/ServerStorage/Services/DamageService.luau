local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)

local DamageService = Knit.CreateService({
	Name = "DamageService",
	Client = {},
})

local DamageApplied: BindableEvent?

local EquipmentService
local ItemService
local ValuesService
local StanceService
local StatService
local IntroCutsceneService
local Progression = require(ReplicatedStorage.Shared.StatProgression)
local SkillTreeConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local SkillTreeService
local TalentService
local LayerService
local QuestService
local FirstMission
local YagyuTrainingService
local RaceTraitService
local ExecutionService

function DamageService:ObserveDamage(Callback: (Model, Model?, number) -> ()): RBXScriptConnection
	local Event = DamageApplied or Instance.new("BindableEvent")
	DamageApplied = Event
	return Event.Event:Connect(Callback)
end

function DamageService:CanDamage(Character: Model, Attacker: Model?): boolean
	if not YagyuTrainingService:AllowsDamage(Character, Attacker) then
		return false
	end
	if Attacker and (not LayerService:CanInteract(Attacker, Character) or QuestService:BlocksPlayerDamage(Character, Attacker)) then
		return false
	end

	if Attacker and Attacker:GetAttribute("AssignedTargetAI") then
		local Target = Attacker:FindFirstChild("RoninTarget") :: ObjectValue?
		if not Target or Target.Value ~= Character or Attacker:GetAttribute("Downed")
			or Attacker:GetAttribute("Died") or Character:GetAttribute("Downed") then
			return false
		end
	end
	if Character:GetAttribute("RoninYielding") then
		return false
	end
	if Attacker and Character:GetAttribute("RoninDueling") then
		local Target = Character:FindFirstChild("RoninTarget") :: ObjectValue?
		if not Target or Target.Value ~= Attacker then
			return false
		end
	end

	return not Character:GetAttribute("Died") and not Character:GetAttribute("ForceField")
		and not Character:GetAttribute("IntroOpening")
		and not Character:GetAttribute("IntroWakeUp")
		and not Character:GetAttribute("IntroTutorialProtected")
end

function DamageService:GetMultiplierTotalFromEquipments(Character: Model, MultiplierName: string)
	local EquipmentTypes = EquipmentService.EquipmentTypes
	local Amount = 0
	for _, Type in EquipmentTypes do
		local ItemName = Character:GetAttribute(Type)

		if ItemName then
			local ItemData = ItemService:GetItemData(ItemName)

			if not ItemData then
				continue
			end
			local AmountMultiplier = ItemData[MultiplierName] or 0
			Amount += AmountMultiplier
		end
	end

	return Amount
end

function DamageService:CalculateDamage(
	Attacker: Model,
	Enemy: Model?,
	BaseDamage: number,
	Multipliers: { string },
	WeaponSide: string?,
	WeaponDamagePerStrengthLevel: number?
): number
	local TotalStrength = 0
	local TotalResistance = 0
	-- Yagyu's training attacks scale to the student's maximum health and bypass level-based resistance.
	local DefendingEnemy = if Attacker:GetAttribute("YagyuTrainingFighter") then nil else Enemy
	for _, Multiplier in Multipliers do
		local NodeIncrease = 0
		if Multiplier == "Artifact" then
			NodeIncrease = BaseDamage
				* ((ValuesService:GetAmountUnlockedNodesMatch(Attacker, Attacker:GetAttribute("Artifact")) or 0) * 0.15)
		elseif Multiplier == "Weapon" then
			local StanceData = StanceService:GetStance(Attacker:GetAttribute("Stance")) or {}
			local SwordBaseDamage = StanceData.BaseDamage or 0
			SwordBaseDamage += ValuesService:GetWeaponAdditionalStat(Attacker, WeaponSide, "AdditionalDamage")
			local DamagePerLevel = WeaponDamagePerStrengthLevel or Progression.Bonuses.Strength.WeaponDamage
			SwordBaseDamage += StatService:GetLevel(Attacker, "Strength") * DamagePerLevel

			BaseDamage += SwordBaseDamage
		end

		BaseDamage += NodeIncrease

		local Resistance = if DefendingEnemy then DamageService:GetMultiplierTotalFromEquipments(DefendingEnemy, Multiplier .. "Resistance") else 0
		local Strength = DamageService:GetMultiplierTotalFromEquipments(Attacker, Multiplier .. "Strength")
		if Multiplier == "Weapon" and DefendingEnemy then
			Resistance += StatService:GetLevel(DefendingEnemy, "Resistance") * Progression.Bonuses.Resistance.WeaponResistance
		elseif Multiplier == "Artifact" then
			Strength += StatService:GetLevel(Attacker, "Spirit") * Progression.Bonuses.Spirit.ArtifactStrength
		end
		TotalStrength += (Strength / 100)
		TotalResistance += (Resistance / 100)
	end

	local FinalDamage = math.max(0, BaseDamage + ((BaseDamage * TotalStrength) - (BaseDamage * TotalResistance)))
	if Enemy and table.find(Multipliers, "Fire") then
		FinalDamage *= RaceTraitService:GetFireDamageMultiplier(Enemy)
	end
	if Enemy and table.find(Multipliers, "Electric") then
		FinalDamage *= RaceTraitService:GetElectricDamageMultiplier(Enemy)
	end

	return FinalDamage
end

function DamageService:CalculateWeaponSkillDamage(Attacker: Model, Enemy: Model, BaseDamage: number): number
	return self:CalculateDamage(Attacker, Enemy, BaseDamage, { "Weapon" }, nil, Progression.Bonuses.Strength.WeaponSkillDamage)
end

function DamageService:IncrementDamage(Character: Model, Damage: number, Attacker: Model?)
	if not Attacker or Attacker:GetAttribute("IsAI") then
		return
	end
	local Player = Players:GetPlayerFromCharacter(Attacker)

	if not Player then
		return
	end
	local DamageFolder = Character:FindFirstChild("DamageFolder")
	if not DamageFolder then
		DamageFolder = Instance.new("Folder")
		DamageFolder.Name = "DamageFolder"
		DamageFolder.Parent = Character
	end

	local DamageValue = DamageFolder:FindFirstChild(Player.UserId)
	if not DamageValue then
		DamageValue = Instance.new("NumberValue")
		DamageValue.Name = Player.UserId
		DamageValue.Parent = DamageFolder
	end

	DamageValue.Value = DamageValue.Value + Damage
end

function DamageService:DealDamage(Character: Model, Amount: number, Attacker: Model?)
	if typeof(Amount) ~= "number" or Amount ~= Amount or Amount <= 0 or Amount == math.huge then
		return
	end

	if
		Character:GetAttribute("ForceField")
		or Character:GetAttribute("InLabor")
		or Character:GetAttribute("InCell")
	then
		return
	end

	if not DamageService:CanDamage(Character, Attacker) then
		return
	end

	local OutgoingMultiplier = Attacker and Attacker:GetAttribute("OutgoingDamageMultiplier")
	if typeof(OutgoingMultiplier) == "number" then
		Amount *= OutgoingMultiplier
	end
	if Attacker then
		Amount *= RaceTraitService:GetOutgoingDamageMultiplier(Attacker, Character)
	end

	if IntroCutsceneService:TryInterceptHit(Character, Amount, Attacker) then
		return
	end

	Amount = YagyuTrainingService:AdjustDamage(Character, Amount)
	if Amount <= 0 then
		return
	end

	local PreviousHealth = Character:GetAttribute("Health")
	local RemainingDamage = PreviousHealth - Amount
	local NextHealth = math.clamp(PreviousHealth - Amount, 0, Character:GetAttribute("MaxHealth"))
	local HealthFloor = Character:GetAttribute("IntroHealthFloor")
	if typeof(HealthFloor) == "number" then
		NextHealth = math.max(NextHealth, math.min(HealthFloor, Character:GetAttribute("MaxHealth")))
		Amount = math.max(0, PreviousHealth - NextHealth)
	end
	if Character:GetAttribute("RoninCanSurrender") then
		local AttackerPlayer = Attacker and Players:GetPlayerFromCharacter(Attacker)
		local SurrenderHealth = Knit.GetService("RoninService"):TrySurrender(Character, AttackerPlayer, NextHealth)
		if SurrenderHealth then
			NextHealth = math.min(PreviousHealth, SurrenderHealth)
			Amount = PreviousHealth - NextHealth
		end
	end
	if Character:GetAttribute("FirstMissionRole") == "Bandit" then
		NextHealth = FirstMission:LimitBanditDamage(Character, Attacker, NextHealth)
		Amount = math.max(0, PreviousHealth - NextHealth)
		if Amount == 0 then
			return
		end
	end
	if NextHealth < PreviousHealth and Character:FindFirstChild("ShapeshiftAppearance") then
		Knit.GetService("ShapeshiftService"):Clear(Character)
	end
	Character:SetAttribute("Health", NextHealth)
	if DamageApplied and NextHealth < PreviousHealth then
		DamageApplied:Fire(Character, Attacker, PreviousHealth - NextHealth)
	end

	DamageService:IncrementDamage(Character, Amount, Attacker)
	StatService:RecordDamage(Character, Attacker, math.min(Amount, PreviousHealth))
	TalentService:RecordDamage(Character, Attacker, math.max(0, PreviousHealth - NextHealth))

	if Character:GetAttribute("Health") <= 0 and not Character:GetAttribute("Downed") then
		if Character:GetAttribute("IsAI") then
			if Character:GetAttribute("Lifes") > 1 then
				Character:SetAttribute("Lifes", Character:GetAttribute("Lifes") - 1)
				Character:SetAttribute("Health", Character:GetAttribute("MaxHealth"))
				Character:SetAttribute("Posture", 0)

				if RemainingDamage < 0 then
					task.defer(function()
						self:DealDamage(Character, math.abs(RemainingDamage), Attacker)
					end)
				end
				return
			end
		end

		if not RaceTraitService:FightsToDeath(Character, Attacker) then
			Character:SetAttribute("Downed", true)
		elseif Attacker and Attacker ~= Character then
			ExecutionService:Kill(Attacker, Character)
		else
			Character:SetAttribute("Died", true)
		end
	end
end
function DamageService.Client:FallDamage(Player: Player, Velocity: number)
	if typeof(Velocity) ~= "number" or Velocity ~= Velocity or Velocity <= 130 or Velocity == math.huge then
		return
	end
	local Character = Player.Character
	if Character then
		local Multiplier = if Velocity <= SkillTreeConfig.Effects.ModerateFallLimit
			and SkillTreeService:IsSkillUnlocked(Character, "Controlled Landing") then SkillTreeConfig.Effects.FallDamageMultiplier else 1
		self.Server:DealDamage(Character, Velocity / 4 * Multiplier)
	end
end

function DamageService.KnitInit()
	RaceTraitService = Knit.GetService("RaceTraitService")
	ExecutionService = Knit.GetService("ExecutionService")
	EquipmentService = Knit.GetService("EquipmentService")
	ItemService = Knit.GetService("ItemService")
	ValuesService = Knit.GetService("ValuesService")
	StanceService = Knit.GetService("StanceService")
	StatService = Knit.GetService("StatService")
	IntroCutsceneService = Knit.GetService("IntroCutsceneService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	TalentService = Knit.GetService("TalentService")
	LayerService = Knit.GetService("LayerService")
	QuestService = Knit.GetService("QuestService")
	YagyuTrainingService = Knit.GetService("YagyuTrainingService")
	FirstMission = QuestService:GetQuestData("FirstMission")
end

function DamageService.KnitStart() end

return DamageService
