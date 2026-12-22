-- A ronin living in a village: walks its streets like anyone else and fights like the ronin of the
-- road (see the Guard runner and NpcRoninService).
return {
	Kind = "Ronin",

	Lifes = {
		["1"] = {
			AttackDistance = 6,
			TargetOffset = 3,
			RunDistance = 10,
			ActionDistance = 11,
			ActionChance = 55,
			DeflectChance = 70,
			RollChance = 30,
			-- Each ronin draws its own skill (see EnemyReactionService): some are clumsy, some are masters.
			Defense = {
				Parry = NumberRange.new(20, 43),
				BlockMargin = NumberRange.new(5, 14),
			},
			CanRun = true,
			Actions = { "Roll" },
		},
	},

	Duty = {
		PostSeconds = NumberRange.new(60, 120),
		WalkSpeed = NumberRange.new(7, 9),
		RunSpeed = NumberRange.new(18, 21),
		MinTripDistance = 150,
		RestSeconds = NumberRange.new(8, 24),
		ActiveDistance = 450,
		RetrySeconds = 3,
		LaneSpread = NumberRange.new(-0.2, 0.85),
		SightDistance = 60,
		SearchSeconds = 12,
	},

	Equipment = {
		Weapon = { "BasicKatana", "BasicKatana", "Origin" },
		Head = { "RoninKasa", "RoninKasa", "RoninKasa", "StrawHat", "None" },
		Torso = { "VillagerShirt", "VillagerShirt", "Haori", "NobleShirt" },
		Legs = { "VillagerPants", "NoblePants" },
	},
}
