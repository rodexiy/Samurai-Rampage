return {
	Name = "Raijin",
	Description = "A child of the storm whose blows shock its foes. It fights yokai and the corrupted, and runs faster in the rain, but lightning hurts it.",
	Weight = 3,
	BaseStats = {
		MaxHealth = 100,
	},
	Traits = {
		LightningDash = true,
		StormSpeedMultiplier = 1.15,
		YokaiDamageMultiplier = 1.15,
		Shock = {
			Chance = 0.15,
			DamagePortion = 0.2,
			StunSeconds = 0.1,
		},
		ElectricDamageMultiplier = 1.5,
		ShopPriceMultiplier = 0.9,
		ThankedByHumans = true,
	},
}
