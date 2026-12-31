return {
	Name = "Kappa",
	Description = "A river spirit whose shell guards its back. Water heals and strengthens it, but fire burns it deeply.",
	Weight = 3,
	BaseStats = {
		MaxHealth = 100,
	},
	-- Worn when nothing else is (EquipmentService).
	DefaultClothes = { Legs = "OniKappaPants" },
	BareChested = true,
	Traits = {
		WaterRegeneration = 0.01,
		WetDamageMultiplier = 1.15,
		FireDamageMultiplier = 1.5,
		ShopPriceMultiplier = 1.2,
		GuardsBack = true,
		ReturnsBow = true,
		ShunnedByHumans = true,
		ForbiddenItems = { "Gourd" },
	},
}
