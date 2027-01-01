return {
	Lifes = {
		["1"] = {
			Health = 100,
			Posture = { Max = 80, Recovery = 0.04, RecoveryDelay = 5 },
			AttackDistance = 6,
			TargetOffset = 3,
			CanRun = true,
			RunDistance = 10,

			MaintainDistance = 65,
			DetectionDistanceFromSpawn = 45,
			MaxDistanceFromSpawn = 100,

			ActionDistance = 11,
			ActionChance = 55,
			DeflectChance = 70,
			RollChance = 30,
			KickChance = 25,

			RunSpeed = 15,

			Actions = {
				"Roll",
			},
		},
	},

	Equipment = {
		Weapon = { "BasicKatana", "Origin" },
		Head = { "None", "None", "RoninKasa" },
		Torso = { "CrimsonArmorChestplate", "VillagerShirt" },
		Legs = { "CrimsonArmorLegplate", "VillagerPants", "NoblePants" },
	},

	Stance = "Drunk",
}
