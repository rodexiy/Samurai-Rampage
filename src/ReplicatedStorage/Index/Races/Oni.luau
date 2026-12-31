return {
	Name = "Oni",
	Description = "A fierce demon that devours the fallen and never crawls. The strong enrage it, but daylight slows it down.",
	Weight = 20,
	BaseStats = {
		MaxHealth = 110,
	},
	-- Worn when nothing else is (EquipmentService).
	DefaultClothes = { Legs = "OniKappaPants" },
	BareChested = true,
	Traits = {
		DevourHeal = 0.25,
		DevourHungerRestore = 20,
		StrongerFoeDamageMultiplier = 1.15,
		LowHealthStrongAttackBonus = 0.1,
		PresenceMultiplier = 1.25,
		DaySpeedMultiplier = 0.9,
		ShopPriceMultiplier = 1.75,
		ServicePriceMultiplier = 1.75,
		FightsToDeath = true,
		BlackEyes = true,
	},
	-- Chance of having a tattoo on each part of the body. The designs are in Assets.RaceTattoos.
	Tattoos = {
		Chest = 0.5,
		Back = 0.5,
		Trapezius = 0.4,
		RightArm = 0.35,
		LeftArm = 0.35,
		Face = 0.5,
	},
}
