return {
	-- The men of the watch (ServerAssets.Mobs.CustomSkins), each with his own face, hair and uniform.
	Skin = {
		"MibuGuard1", "MibuGuard2", "MibuGuard3", "MibuGuard4", "MibuGuard5",
		"MibuGuard6", "MibuGuard7", "MibuGuard8", "MibuGuard9", "MibuGuard10",
	},
	Lifes = {
		["1"] = {
			Posture = { Max = 120, Recovery = 0.05, RecoveryDelay = 4 },
			AttackDistance = 6,
			-- The watch steps up fast when a fight drags on (PressureConfigs).
			Pressure = "Guard",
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

	-- Village duty, read by the Guard runner.
	Duty = {
		-- How long a post guard stays on a post before moving to the one empty the longest.
		PostSeconds = NumberRange.new(60, 120),
		WalkSpeed = NumberRange.new(8, 10),
		-- Used when answering an alarm or chasing; always ends up faster than the walking speed.
		RunSpeed = NumberRange.new(18, 21),
		-- Patrollers walk at least this far each trip, then rest.
		MinTripDistance = 180,
		RestSeconds = NumberRange.new(4, 10),
		-- Guards only move on their own while a player is this close to the village streets.
		ActiveDistance = 450,
		RetrySeconds = 3,
		LaneSpread = NumberRange.new(-0.2, 0.85),
		-- How far a guard spots an attacker it has heard about, with a clear line of sight.
		SightDistance = 60,
		-- How long a guard keeps looking around the last known spot before going back to duty.
		SearchSeconds = 20,
	},

	-- The clothes are for a place without the skins above, where a guard is a villager in uniform.
	Equipment = {
		Weapon = { "BasicKatana" },
		Head = { "None", "None", "None", "PoliceHat" },
		Torso = { "PoliceShirt" },
		Legs = { "PolicePants" },
	},
}
