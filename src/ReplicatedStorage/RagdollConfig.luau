return {
	FallImpulse = 100,
	RecoveryMaxSpeed = 3, -- Studs per second, including vertical movement.
	RecoveryMaxAngularSpeed = 2, -- Radians per second.
	RecoveryStableTime = 0.25,
	JointFrictionTorque = 5,
	RecoverySyncTimeout = 1,

	ImpactSounds = {
		"rbxassetid://83123564520089",
		"rbxassetid://125172888675723",
		"rbxassetid://91358197736651",
		"rbxassetid://4979513906",
	},
	ImpactMinSpeed = 6,
	ImpactSoundCooldown = 0.35,
	ImpactVolume = 0.8,
	ImpactMaxDistance = 90,
}
