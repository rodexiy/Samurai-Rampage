return {
	Skin = "Yagyu",
	Equipment = {
		Weapon = { "BasicKatana" },
	},

	SwordStyle = "Shinkage-ryu",
	Lessons = {
		{ Item = "Barrage", Name = "Barrage", Reward = "You learned Barrage." },
		{ Item = "ShinkageCounter", Name = "Shinkage Counter", Reward = "You learned Shinkage Counter." },
		{ Item = "FloatingPassage", Name = "Floating Passage", Reward = "You learned Floating Passage." },
	},

	Duel = {
		HealthMultiplier = 1.5,
		ReferenceHealth = 100,
		ReferenceStance = "Beginner",
		YieldHealthFraction = 0.1,
		ReadyDistance = 12,
		LeaveDistance = 300,
		Timeout = 180,
		ResultDuration = 2.5,
	},

	Combat = {
		AttackDistance = 4.5,
		KickDistance = 3.75,
		KickChance = 23,
		StrongAttackChance = 18,
		DodgeChance = 18,

		AttackInterval = 1.35,
		FirstAttackDelay = 1,
		SkillInterval = 5.5,
		FirstSkillDelay = 3,
		SkillRecovery = 1.2,

		Defense = { Parry = NumberRange.new(27, 32), BlockMargin = NumberRange.new(3, 5) },
		KickReaction = { ActionChance = 55, DeflectChance = 35, RollChance = 45, Actions = { "Roll" } },
		HitStunSeconds = 0.24,
		RecoveryGuardDuration = 1.1,
		RecoveryParryCooldown = 3,
	},

	Preparation = {
		MarkerTolerance = 4,
		StandDuration = 1.17,
		DrawDuration = 0.65,
	},
}
