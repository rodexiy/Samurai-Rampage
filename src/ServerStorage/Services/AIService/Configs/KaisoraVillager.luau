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

			RunSpeed = 15,
			CanRun = true,
		},
	},

	Wander = {
		MinTripDistance = 180,
		RestSeconds = NumberRange.new(6, 18),
		WalkSpeed = NumberRange.new(7, 10),
		ActiveDistance = 450,
		RetrySeconds = 3,
		LaneSpread = NumberRange.new(-0.2, 0.85),
	},

	Equipment = {
		Weapon = {"None"},
		Head = { "None", "None", "None", "SantaHat" },
		Torso = { "VillagerShirt" },
		Legs = { "VillagerPants", "NoblePants" },
	},
}
