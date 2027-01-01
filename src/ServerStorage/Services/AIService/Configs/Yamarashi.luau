return {
	ModelScale = 1.4,
	OutgoingDamageMultiplier = 0.8, -- Optional multiplier for direct damage.

	Lifes = {
		["2"] = {
			Health = 1000,
			Posture = {
				Max = 200,
				Recovery = 0.08,
				BlockRecovery = 0.12,
				RecoveryDelay = 4,
			},
			AttackDistance = 6,
			TargetOffset = 3,
			CanRun = true,
			RunDistance = 10,

			MaintainDistance = 95,
			DetectionDistanceFromSpawn = 70,
			MaxDistanceFromSpawn = 140,

			ActionDistance = 11,
			ActionChance = 70,
			DeflectChance = 100,
			RollChance = 0,

			SkillChance = 10,

			Actions = {},
			Skills = {
				"Barrage",
				"FloatingPassage",
				"MoltenSmash",
			},
		},

		["1"] = {
			Health = 750,
			Posture = {
				Max = 250,
				Recovery = 0.10,
				BlockRecovery = 0.15,
				RecoveryDelay = 3,
			},
			AttackDistance = 6,
			TargetOffset = 3,
			CanRun = true,
			RunDistance = 10,

			MaintainDistance = 95,
			DetectionDistanceFromSpawn = 70,
			MaxDistanceFromSpawn = 140,

			ActionDistance = 11,
			ActionChance = 85,
			DeflectChance = 100,
			RollChance = 0,

			SkillChance = 40,

			Actions = {},

			Skills = {
				"FloatingPassage",
				"Barrage",
				"MoltenSmash",
			},
		},
	},

	Equipment = {
		Weapon = { "Everflame" },
		Torso = { "InfernalChestguard" },
		Legs = { "InfernalLegguard" },
	},
}
