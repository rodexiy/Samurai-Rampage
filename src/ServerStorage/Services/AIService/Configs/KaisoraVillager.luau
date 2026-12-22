return {
	Lifes = {
		["1"] = {
			AttackDistance = 6,
			TargetOffset = 3,
			DetectionDistance = 25,
			MaintainDistance = 45,
			RunDistance = 10,

			MaxDistanceFromSpawn = 50,

			ActionDistance = 11,
			ActionChance = 30,
			DeflectChance = 70,
			RollChance = 30,

			CanRun = true,
		},
	},

	Wander = {
		MinTripDistance = 180,
		RestSeconds = NumberRange.new(6, 18),
		WalkSpeed = NumberRange.new(7, 10),
		-- Used when fleeing; always ends up faster than the walking speed.
		RunSpeed = NumberRange.new(16, 19),
		ActiveDistance = 450,
		RetrySeconds = 3,
		LaneSpread = NumberRange.new(-0.2, 0.85),
	},

	Equipment = {
		Weapon = {"None"},
		Head = { "None", "None", "None", "None", "StrawHat", "SantaHat" },
		Torso = { "VillagerShirt", "VillagerShirt", "NobleShirt" },
		Legs = { "VillagerPants", "NoblePants" },
	},
}
