local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)
local DayNightCycleConfig = require(ReplicatedStorage.Shared.DayNightCycleConfig)
local EnemyCatalog = require(ReplicatedStorage.Shared.EnemyCatalog)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

-- Applies the traits of a character's race (Utils/RaceTraits) to combat, healing, movement and items.
local RaceTraitService = Knit.CreateService({
	Name = "RaceTraitService",
	Client = {},
})

local AlertService
local CrimeService
local DataService
local DayNightCycleService
local EgoService
local InventoryService
local WeatherService

local ShockRandom = Random.new()
local DaylightTask: thread? = nil

-- Stronger by level. Creatures of the wild have none, so their health tells.
local function IsStronger(Character: Model, Than: Model): boolean
	if Character:GetAttribute("IsAI") and Character:GetAttribute("Level") == nil then
		local Health = (Character:GetAttribute("MaxHealth") or 0) * math.max(1, Character:GetAttribute("Lifes") or 1)
		return Health > (Than:GetAttribute("MaxHealth") or 100)
	end

	return EgoService:GetLevel(Character) > EgoService:GetLevel(Than)
end

local function IsYokai(Character: Model): boolean
	local Enemy = EnemyCatalog.Enemies[Character:GetAttribute("MobName")]
	return Enemy ~= nil and Enemy.Yokai == true
end

-- Health the character's race heals this second.
function RaceTraitService:GetWaterRegeneration(Character: Model, MaxHealth: number): number
	local Regeneration = RaceTraits.Get(Character).WaterRegeneration
	if not Regeneration or not (Character:GetAttribute("InWater") or Character:GetAttribute("InRain")) then
		return 0
	end

	return MaxHealth * Regeneration
end

function RaceTraitService:GetOutgoingDamageMultiplier(Attacker: Model, Character: Model): number
	local Traits = RaceTraits.Get(Attacker)
	local Multiplier = 1
	if Traits.WetDamageMultiplier and Attacker:GetAttribute("Wet") then
		Multiplier *= Traits.WetDamageMultiplier
	end
	if Traits.StrongerFoeDamageMultiplier and IsStronger(Character, Attacker) then
		Multiplier *= Traits.StrongerFoeDamageMultiplier
	end
	if Traits.YokaiDamageMultiplier and IsYokai(Character) then
		Multiplier *= Traits.YokaiDamageMultiplier
	end

	return Multiplier
end

function RaceTraitService:GetStrongAttackMultiplier(Attacker: Model): number
	local Bonus = RaceTraits.Get(Attacker).LowHealthStrongAttackBonus
	local Health, MaxHealth = Attacker:GetAttribute("Health"), Attacker:GetAttribute("MaxHealth")
	if not Bonus or not Health or not MaxHealth or MaxHealth <= 0 then
		return 1
	end

	return 1 + Bonus * (1 - math.clamp(Health / MaxHealth, 0, 1))
end

-- Whether running out of health kills it on the spot. A duel among villagers is still not to the death.
function RaceTraitService:FightsToDeath(Character: Model, Attacker: Model?): boolean
	return RaceTraits.Get(Character).FightsToDeath == true
		and not (Attacker and (Attacker:GetAttribute("RoninDueling") or CrimeService:IsDueling(Attacker, Character)))
end

function RaceTraitService:GetFireDamageMultiplier(Character: Model): number
	return RaceTraits.Get(Character).FireDamageMultiplier or 1
end

function RaceTraitService:GetElectricDamageMultiplier(Character: Model): number
	return RaceTraits.Get(Character).ElectricDamageMultiplier or 1
end

-- The extra damage and stun of a landed weapon hit that shocks the character, or nil when it doesn't.
function RaceTraitService:TryShock(
	Character: Model,
	Attacker: Model,
	Damage: number,
	IsStrongAttack: boolean
): (number?, number?)
	local Shock = RaceTraits.Get(Attacker).Shock
	if not Shock or Damage <= 0 or not (IsStrongAttack or ShockRandom:NextNumber() < Shock.Chance) then
		return nil, nil
	end

	return Damage * Shock.DamagePortion * self:GetElectricDamageMultiplier(Character), Shock.StunSeconds
end

function RaceTraitService:GuardsBack(Character: Model): boolean
	return RaceTraits.Get(Character).GuardsBack == true and not Character:GetAttribute("Downed")
end

function RaceTraitService:CanHoldItem(Player: Player, ItemName: string): boolean
	local Forbidden = RaceTraits.Get(Player.Character).ForbiddenItems
	return not Forbidden or table.find(Forbidden, ItemName) == nil
end

-- True, and tells the player, when their race can't have the item.
function RaceTraitService:RefusesItem(Player: Player, ItemName: string): boolean
	if self:CanHoldItem(Player, ItemName) then
		return false
	end

	AlertService:AlertPlayer(Player, "Your race cannot hold this item.", "Warn")
	return true
end

-- True, and tells the player, when the item doesn't fit their race variant.
function RaceTraitService:RefusesToWear(Player: Player, ItemName: string): boolean
	if RaceTraits.CanWear(Player.Character, ItemName) then
		return false
	end

	AlertService:AlertPlayer(Player, "This does not fit your face.", "Warn")
	return true
end

-- Puts what no longer fits back in the backpack, after a race change.
local function TakeOffUnwearable(Player: Player, Character: Model)
	local PlayerData = if Player.Character == Character then DataService:GetData(Player) else nil
	if not PlayerData then
		return
	end

	for Slot, ItemId in InventoryStacks.Assignments(PlayerData, "Equipped") do
		local Item = InventoryService:GetRawPlayerStack(Player, ItemId)
		if Item and not RaceTraits.CanWear(Character, Item.Name) then
			InventoryService:UnequipEquipmentSlot(Player, Slot, ItemId)
		end
	end
end

local function SetSpeedMultiplier(Character: Model, Name: string, Multiplier: number?)
	if Character:GetAttribute(Name) ~= Multiplier then
		Character:SetAttribute(Name, Multiplier)
		CharacterShared:UpdateWalkspeed(Character)
	end
end

local function UpdateDaySpeed(Character: Model, IsDay: boolean)
	local Multiplier = if IsDay then RaceTraits.Get(Character).DaySpeedMultiplier else nil
	SetSpeedMultiplier(Character, "DaySpeedMultiplier", Multiplier)
end

local function UpdateStormSpeed(Character: Model, IsStorm: boolean)
	local Multiplier = if IsStorm then RaceTraits.Get(Character).StormSpeedMultiplier else nil
	SetSpeedMultiplier(Character, "StormSpeedMultiplier", Multiplier)
end

local function UpdateEveryStormSpeed()
	local IsStorm = WeatherService:IsRaining()
	for _, Player in Players:GetPlayers() do
		if Player.Character then
			UpdateStormSpeed(Player.Character, IsStorm)
		end
	end
end

local function IsDaytime(): boolean
	local Minutes = DayNightCycleService:GetMinutesAfterMidnight()
	return Minutes ~= nil and DayNightCycleConfig.IsDay(Minutes)
end

-- Updates everyone now and again at the next dawn or dusk.
local function WatchDaylight()
	if DaylightTask then
		task.cancel(DaylightTask)
		DaylightTask = nil
	end

	local Minutes = DayNightCycleService:GetMinutesAfterMidnight()
	if not Minutes then
		return
	end

	local IsDay = DayNightCycleConfig.IsDay(Minutes)
	for _, Player in Players:GetPlayers() do
		if Player.Character then
			UpdateDaySpeed(Player.Character, IsDay)
		end
	end

	local Next = if IsDay then DayNightCycleConfig.NightStartMinutes else DayNightCycleConfig.DayStartMinutes
	DaylightTask = task.delay(DayNightCycleConfig.GetSecondsUntil(Minutes, Next) + 0.5, function()
		DaylightTask = nil
		WatchDaylight()
	end)
end

local function TrackPlayer(Player: Player)
	local function TrackCharacter(Character: Model)
		local function UpdateSpeed()
			UpdateDaySpeed(Character, IsDaytime())
			UpdateStormSpeed(Character, WeatherService:IsRaining())
		end

		-- The race and its variant change one after the other: wait for both.
		local function UpdateWorn()
			task.defer(TakeOffUnwearable, Player, Character)
		end

		Character:GetAttributeChangedSignal("Race"):Connect(UpdateSpeed)
		Character:GetAttributeChangedSignal("Race"):Connect(UpdateWorn)
		Character:GetAttributeChangedSignal("RaceVariant"):Connect(UpdateWorn)
		UpdateSpeed()
	end

	Player.CharacterAdded:Connect(TrackCharacter)
	if Player.Character then
		TrackCharacter(Player.Character)
	end
end

function RaceTraitService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	CrimeService = Knit.GetService("CrimeService")
	DataService = Knit.GetService("DataService")
	DayNightCycleService = Knit.GetService("DayNightCycleService")
	EgoService = Knit.GetService("EgoService")
	InventoryService = Knit.GetService("InventoryService")
	WeatherService = Knit.GetService("WeatherService")
end

function RaceTraitService.KnitStart()
	DayNightCycleService.CycleChanged:Connect(WatchDaylight)
	WatchDaylight()

	-- What decides whether it rains (WeatherService:IsRaining).
	workspace:GetAttributeChangedSignal("Humidity"):Connect(UpdateEveryStormSpeed)
	workspace:GetAttributeChangedSignal("Season"):Connect(UpdateEveryStormSpeed)

	Players.PlayerAdded:Connect(TrackPlayer)
	for _, Player in Players:GetPlayers() do
		TrackPlayer(Player)
	end
end

return RaceTraitService
