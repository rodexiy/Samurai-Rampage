local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Races = require(ReplicatedStorage.Shared.Index.Races)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)

export type Shock = {
	-- From 0 to 1.
	Chance: number,
	-- Extra damage, as a part of the hit's.
	DamagePortion: number,
	-- Added to the hit's own stun.
	StunSeconds: number,
}

-- What sets a race apart beyond its base stats, declared as Traits in Index/Races.
export type Traits = {
	-- Part of the maximum health healed each second in water or rain.
	WaterRegeneration: number?,
	-- Damage dealt while wet.
	WetDamageMultiplier: number?,
	FireDamageMultiplier: number?,
	-- Damage taken from lightning: storm skills and the shocks below.
	ElectricDamageMultiplier: number?,
	-- Weapon hits may shock the target, and landed strong attacks always do.
	Shock: Shock?,
	-- Rolls are an instant flash forward.
	LightningDash: boolean?,
	-- Damage dealt to yokai and corrupted creatures (Yokai in EnemyCatalog).
	YokaiDamageMultiplier: number?,
	-- What shops charge, and what NPCs charge for the rest: lessons, meals, drinks.
	ShopPriceMultiplier: number?,
	ServicePriceMultiplier: number?,
	-- Part of the maximum health healed by devouring the fallen, which takes the place of executions.
	DevourHeal: number?,
	DevourHungerRestore: number?,
	-- Damage dealt to anyone stronger than itself.
	StrongerFoeDamageMultiplier: number?,
	-- Extra strong attack damage when almost out of health; it grows as health falls.
	LowHealthStrongAttackBonus: number?,
	-- How much more its ego weighs than its level says.
	PresenceMultiplier: number?,
	DaySpeedMultiplier: number?,
	-- Movement speed while it rains.
	StormSpeedMultiplier: number?,
	-- Dies instead of being downed, and low health doesn't slow it.
	FightsToDeath: boolean?,
	-- The white of the eyes is black.
	BlackEyes: boolean?,
	-- Weapon blows and shots from behind count as blocked, and cost no posture.
	GuardsBack: boolean?,
	-- Bows back to a player who bows to it.
	ReturnsBow: boolean?,
	-- Villagers and guards may greet it with <Role>Shuns<Race> lines.
	ShunnedByHumans: boolean?,
	-- Or thank it with <Role>Thanks<Race> lines.
	ThankedByHumans: boolean?,
	-- Items it can't pick up, equip or craft.
	ForbiddenItems: { string }?,
}

local RaceTraits = {}

local NoTraits: Traits = {}
local RaceAssets = ReplicatedStorage.Assets.Races
local Equipables = ReplicatedStorage.Assets.Equipables

local function Find(RaceName: any): Traits
	local Race = if typeof(RaceName) == "string" then Races[RaceName] else nil
	return if Race and Race.Traits then Race.Traits else NoTraits
end

function RaceTraits.Get(Character: Model?): Traits
	return if Character then Find(Character:GetAttribute("Race")) else NoTraits
end

-- The race others see, which a disguise changes.
function RaceTraits.GetApparentRace(Character: Model?): string?
	local RaceName = if Character then Appearance.GetAttribute(Character, "Race") else nil
	return if typeof(RaceName) == "string" then RaceName else nil
end

function RaceTraits.GetApparent(Character: Model?): Traits
	return Find(RaceTraits.GetApparentRace(Character))
end

local function HasCustomFace(Character: Model): boolean
	local Race = RaceAssets:FindFirstChild(tostring(Character:GetAttribute("Race")))
	local Variant = Race and Race:FindFirstChild(tostring(Character:GetAttribute("RaceVariant")))
	local Head = Variant and Variant:FindFirstChild("Head")

	return Head ~= nil and Head:GetAttribute("CustomFace") == true
end

-- Nothing that covers the nose fits a race variant whose whole face is a model (CustomFace on its Head).
function RaceTraits.CanWear(Character: Model?, ItemName: string): boolean
	if not Character or not HasCustomFace(Character) then
		return true
	end

	local Equipment = Equipables:FindFirstChild(ItemName, true)
	local Head = Equipment and Equipment:FindFirstChild("Head")
	return not Head or Head:GetAttribute("HidesNose") ~= true
end

-- What a shop charges the character for something that costs Price.
function RaceTraits.GetPrice(Character: Model?, Price: number): number
	local Multiplier = RaceTraits.GetApparent(Character).ShopPriceMultiplier
	return if Multiplier then math.round(Price * Multiplier) else Price
end

-- What an NPC charges the character for something sold in a talk: a lesson, a meal, a drink.
function RaceTraits.GetServicePrice(Character: Model?, Price: number): number
	local Multiplier = RaceTraits.GetApparent(Character).ServicePriceMultiplier
	return if Multiplier then math.round(Price * Multiplier) else Price
end

return RaceTraits
