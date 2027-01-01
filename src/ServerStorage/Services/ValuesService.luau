local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)

local ValuesService = Knit.CreateService({
	Name = "ValuesService",
	Client = {},
})

local DataService
local ItemService
local StanceService
local RaceService
local SkillTreeService
local StatService
local Progression = require(ReplicatedStorage.Shared.StatProgression)
local HungerConfig = require(ReplicatedStorage.Shared.HungerConfig)

local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

function ValuesService:RestoreCombatResources(Character: Model)
	Character:SetAttribute("Stamina", Character:GetAttribute("MaxStamina"))
	Character:SetAttribute("Posture", 0)
	Character:SetAttribute("Health", Character:GetAttribute("MaxHealth"))
end

function ValuesService:UpdateAll(Character: Model, SetToMax: boolean)
	if not Character then
		return
	end

	ValuesService:UpdateDamage(Character)
	ValuesService:UpdateMaxHealth(Character, SetToMax)
	ValuesService:UpdateMaxPosture(Character)
	ValuesService:UpdateMaxStamina(Character, SetToMax)
	ValuesService:UpdateRegeneration(Character)
	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		SkillTreeService:ApplyCharacterTalents(Player)
	end
	ValuesService:UpdateWalkspeed(Character)
end

function ValuesService:GetEquipmentAttributeValue(Character: Model, AttributeName: string)
	local TotalValue = 0
	for _, Value in Character:GetAttributes() do
		if typeof(Value) ~= "string" then
			continue
		end

		local ItemData = ItemService:GetItemData(Value)
		if ItemData and ItemData[AttributeName] then
			TotalValue += ItemData[AttributeName]
		end
	end

	return TotalValue
end

function ValuesService:UpdateRegeneration(Character: Model)
	Character:SetAttribute("Regeneration", 0.005 + StatService:GetLevel(Character, "Spirit") * Progression.Bonuses.Spirit.Regeneration)
end

local function NormalizeWeaponSide(WeaponSide: string?): string
	if WeaponSide == "Left" or WeaponSide == "Both" then
		return WeaponSide
	end

	return "Right"
end

function ValuesService:GetWeaponName(Character: Model, WeaponSide: string?): string?
	local NormalizedSide = NormalizeWeaponSide(WeaponSide)

	if NormalizedSide == "Left" then
		return Character:GetAttribute("LeftWeapon") or Character:GetAttribute("Weapon")
	end

	return Character:GetAttribute("Weapon")
end

function ValuesService:GetWeaponData(Character: Model, WeaponSide: string?): { [string]: any }?
	local WeaponName = self:GetWeaponName(Character, WeaponSide)
	if not WeaponName then
		return nil
	end

	return ItemService:GetItemData(WeaponName)
end

function ValuesService:GetWeaponAdditionalStat(Character: Model, WeaponSide: string?, StatName: string): number
	local NormalizedSide = NormalizeWeaponSide(WeaponSide)

	if NormalizedSide == "Both" then
		return (
			self:GetWeaponAdditionalStat(Character, "Right", StatName)
			+ self:GetWeaponAdditionalStat(Character, "Left", StatName)
		) / 2
	end

	local WeaponData = self:GetWeaponData(Character, NormalizedSide)
	if not WeaponData then
		return 0
	end

	return WeaponData[StatName] or 0
end

function ValuesService:GetWeaponDamage(Character: Model, WeaponSide: string?): number
	local StanceData = StanceService:GetStance(Character:GetAttribute("Stance")) or {}

	local SwordBaseDamage = StanceData.BaseDamage or 0
	SwordBaseDamage += self:GetWeaponAdditionalStat(Character, WeaponSide, "AdditionalDamage")

	return SwordBaseDamage + StatService:GetLevel(Character, "Strength") * Progression.Bonuses.Strength.WeaponDamage
end

function ValuesService:GetWeaponStaminaCost(Character: Model, WeaponSide: string?): number
	local StanceData = StanceService:GetStance(Character:GetAttribute("Stance")) or {}
	local SwordBaseStaminaCost = StanceData.BaseStaminaCost or 0
	SwordBaseStaminaCost += self:GetWeaponAdditionalStat(Character, WeaponSide, "AdditionalStaminaCost")

	local StatReduction = StatService:GetLevel(Character, "Dexterity") * Progression.Bonuses.Dexterity.StaminaCostReduction
	return SwordBaseStaminaCost * math.max(0.1, 1 - StatReduction)
end

function ValuesService:UpdateDamage(Character: Model)
	Character:SetAttribute("SwordDamage", self:GetWeaponDamage(Character, "Right"))
	Character:SetAttribute("LeftSwordDamage", self:GetWeaponDamage(Character, "Left"))
	Character:SetAttribute("BothSwordDamage", self:GetWeaponDamage(Character, "Both"))

	Character:SetAttribute("SwordStaminaCost", self:GetWeaponStaminaCost(Character, "Right"))
	Character:SetAttribute("LeftSwordStaminaCost", self:GetWeaponStaminaCost(Character, "Left"))
	Character:SetAttribute("BothSwordStaminaCost", self:GetWeaponStaminaCost(Character, "Both"))
end

function ValuesService:UpdateMaxHealth(Character: Model, SetToMax: boolean)
	if Character:GetAttribute("IsAI") then
		return
	end

	local ArmorIncrease = self:GetEquipmentAttributeValue(Character, "MaxHealthIncrease")

	local RaceData = RaceService:GetRaceData(Character:GetAttribute("Race") or "Human")
	local BASE_HEALTH = RaceData.BaseStats.MaxHealth
	local StatIncrease = StatService:GetLevel(Character, "Vitality") * Progression.Bonuses.Vitality.Health

	Character:SetAttribute("MaxHealth", BASE_HEALTH + ArmorIncrease + StatIncrease)

	if SetToMax then
		Character:SetAttribute("Health", Character:GetAttribute("MaxHealth"))
	end

	if Character:GetAttribute("Health") > Character:GetAttribute("MaxHealth") then
		Character:SetAttribute("Health", Character:GetAttribute("MaxHealth"))
	end
end

local BASE_POSTURE = 100
function ValuesService:UpdateMaxPosture(Character: Model)
	local Resistance = StatService:GetLevel(Character, "Resistance")
	local EquipableIncrease = self:GetEquipmentAttributeValue(Character, "MaxPostureIncrease")
	local MaxPosture = Character:GetAttribute("NpcMaxPosture")
		or (BASE_POSTURE + EquipableIncrease + Resistance * Progression.Bonuses.Resistance.Posture)
	local Player = Players:GetPlayerFromCharacter(Character)
	local Hunger = Player and Player:GetAttribute("Hunger")
	if typeof(Hunger) == "number" and Hunger < HungerConfig.StarvingThreshold then
		MaxPosture *= HungerConfig.StarvingMaxPostureMultiplier
	end

	Character:SetAttribute("MaxPosture", MaxPosture)
	Character:SetAttribute("StatWeaponResistance", Resistance * Progression.Bonuses.Resistance.WeaponResistance)
	local Posture = Character:GetAttribute("Posture")
	if typeof(Posture) == "number" and Posture > MaxPosture then
		Character:SetAttribute("Posture", MaxPosture)
	end
end

function ValuesService:GetAmountUnlockedNodesMatch(Player: Player | Model, Pattern: string)
	if Player:IsA("Model") then
		Player = Players:GetPlayerFromCharacter(Player)
		if not Player then
			return 0
		end
	end

	local PlayerData = DataService:GetData(Player)

	local Amount = 0
	for _, Node in PlayerData.UnlockedNodes do
		if Node:find(Pattern) then
			Amount += 1
		end
	end

	return Amount
end

local BASE_STAMINA = 100
function ValuesService:UpdateMaxStamina(Character: Model, SetToMax: boolean)
	if Character:GetAttribute("IsAI") then
		Character:SetAttribute("MaxStamina", math.huge)
		Character:SetAttribute("Stamina", math.huge)
		return
	end

	local ArmorIncrease = self:GetEquipmentAttributeValue(Character, "MaxStaminaIncrease")
	local StatIncrease = StatService:GetLevel(Character, "Resistance") * Progression.Bonuses.Resistance.Stamina

	Character:SetAttribute("MaxStamina", BASE_STAMINA + ArmorIncrease + StatIncrease)

	if SetToMax then
		Character:SetAttribute("Stamina", Character:GetAttribute("MaxStamina"))
	end

	if Character:GetAttribute("Stamina") > Character:GetAttribute("MaxStamina") then
		Character:SetAttribute("Stamina", Character:GetAttribute("MaxStamina"))
	end
end

function ValuesService:UpdateWalkspeed(Character: Model)
	local Agility = StatService:GetLevel(Character, "Agility")
	local Multiplier = Agility * Progression.Bonuses.Agility.RunMultiplier

	local EquipableIncrease = self:GetEquipmentAttributeValue(Character, "RunspeedIncrease")
	local Clamped = math.clamp(Multiplier, 0, 0.35)

	Character:SetAttribute("RunSpeedMultiplier", 1 + Clamped)
	Character:SetAttribute("RunSpeedIncrease", EquipableIncrease)
	Character:SetAttribute("DefaultWalkSpeed", 12 + Agility * Progression.Bonuses.Agility.WalkSpeed)
	CharacterShared:UpdateWalkspeed(Character)
end

function ValuesService:UpdateEquipableValues(Character: Model)
	self:UpdateMaxHealth(Character)
	self:UpdateMaxPosture(Character)
	self:UpdateMaxStamina(Character)
	self:UpdateWalkspeed(Character)
end

function ValuesService.KnitInit()
	DataService = Knit.GetService("DataService")
	ItemService = Knit.GetService("ItemService")
	StanceService = Knit.GetService("StanceService")
	RaceService = Knit.GetService("RaceService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	StatService = Knit.GetService("StatService")
end

function ValuesService.KnitStart() end

return ValuesService
