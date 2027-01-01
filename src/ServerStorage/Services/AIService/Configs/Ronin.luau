return {
	Lifes = {
		["1"] = {
			Health = 120,
			Posture = { Max = 150, Recovery = 0.07, RecoveryDelay = 3.5 },
			AttackDistance = 6,
			TargetOffset = 3,
			CanRun = true,
			RunDistance = 10,
			RunSpeed = 20,
			ActionDistance = 11,
			ActionChance = 55,
			DeflectChance = 70,
			RollChance = 30,
			-- Each ronin draws its own skill (see EnemyReactionService): some are clumsy, some are masters.
			Defense = {
				Parry = NumberRange.new(20, 43),
				BlockMargin = NumberRange.new(5, 14),
			},
			Actions = { "Roll" },
		},
	},
	Duel = {
		ScaledStats = { "Strength", "Resistance", "Agility" },
		StatScale = 0.8,
		MinHealth = 90,
		MaxHealth = 220,
	},
	Surrender = {
		HealthFraction = 0.15,
		YieldDuration = 1.5,
		RagdollDuration = 1,
	},
	Equipment = {
		Weapon = { "BasicKatana", "Origin" },
		Head = { "RoninKasa" },
		Torso = { "Kimono", "VillagerShirt" },
		Legs = { "VillagerPants", "NoblePants" },
	},
}
