local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Animations = ReplicatedStorage.Assets.Animations.Horse
local Sounds = SoundService.SoundServicePackage.Misc.Horse

export type HorseStats = {
	ModelName: string,
	Speed: number,
	Acceleration: number,
	TurnSpeed: number,
}

-- A coat borrows the surfaces of a model in Assets.Models.Horses, so every tier can wear any coat.
export type HorseCoat = {
	Name: string,
	ModelName: string,
}

local HorseConfig = {
	DefaultTier = 1,
	-- Keeps the look of the horse's own tier model.
	DefaultCoat = "Default",
	DismountKey = Enum.KeyCode.F,
	JumpKey = Enum.KeyCode.Space,
	JumpButton = Enum.KeyCode.ButtonY,
	SpawnDistance = 14,
	SpawnCooldown = 2,
	MountDistance = 12,
	-- The horse's PassengerUserId while an NPC rides behind its owner.
	NpcPassengerId = 0,
	GroundProbeHeight = 12,
	GroundProbeDepth = 64,
	MinimumGroundNormal = 0.5,
	Braking = 65,
	HitDismount = {
		KnockbackSpeed = 25,
		UpwardSpeed = 5,
		CoastingDeceleration = 12,
	},
	PhysicsAcceleration = 180,
	Gaits = {
		TrotSpeed = 17.6,
		GallopMultiplier = 0.72,
		TapGain = 0.25,
		TapWindow = 0.65,
		MinimumTapInterval = 0.12,
		TapGrace = 0.7,
		BoostDecay = 0.3,
		TransitionUp = 1.2,
		TransitionDown = 0.18,
		-- Without stick input, the horse keeps going forward this long after the gallop button was pressed.
		UrgeDuration = 1.5,
		AnimationStartRatio = 0.44,
		AnimationFullRatio = 0.7,
	},
	Steering = {
		MinimumRadius = 6,
		LateralAcceleration = 90,
		LowSpeed = 10,
		MaximumTurnRate = math.rad(135),
		PivotTurnRate = math.rad(150),
		TurnAcceleration = math.rad(240),
		MaximumBank = math.rad(5),
		BankStrength = 0.35,
		BankResponse = 6,
		Avoidance = {
			LookAheadTime = 1.4,
			MinimumDistance = 14,
			MaximumDistance = 90,
			MinimumObstacleSlope = math.rad(60),
			PathSampleDistance = 3,
			ScanInterval = 0.1,
			Response = 7,
			ManualTurnAngle = math.rad(15),
			MinimumSteeringWeight = 0.3,
			MaximumSteeringWeight = 0.72,
			SidePreference = 0.17,
			MinimumSpeedMultiplier = 0.35,
		},
	},
	-- Jumping: the player asks for it, or the horse does it alone over an obstacle ahead at high speed.
	Jump = {
		-- How high the hooves rise. The lowest one that clears the obstacle is used.
		Heights = { 3.6, 4.8, 6, 6.8 },
		-- Lower than the world's gravity, so the jump hangs a little longer.
		Gravity = 130,
		MaximumDuration = 1.4,
		-- A trotting horse never jumps on its own.
		AutomaticSpeed = 24,
		-- A slow horse still leaps forward this fast.
		MinimumSpeed = 14,
		-- How far the horse may be turned away from the obstacle, and the stick from the horse.
		MaximumApproachAngle = math.rad(50),
		MaximumInputAngle = math.rad(35),
		-- Takeoff distance, as a fraction of the way to the top of the jump.
		TakeoffLeads = { 1, 0.75 },
		TakeoffProbe = 4,
		SampleTime = 0.05,
		-- The tucked legs hang this far below the body.
		LegClearance = 1.1,
		FloorTolerance = 1,
		-- Landing: how much higher or lower than the takeoff, and the free way needed after it.
		MaximumRise = 3,
		MaximumDrop = 8,
		MinimumRunOut = 4,
		RunOutTime = 0.2,
		-- A press this early still counts, and waits for the right spot before the obstacle.
		InputBuffer = 0.35,
		Cooldown = 0.25,
		-- A fall this long after a jump is no longer a jump.
		Timeout = 3,
		LandingTolerance = 0.3,
		FootingTolerance = 1.5,
		-- Limits for what the driver reports to the server.
		ReportInterval = 0.3,
	},
	ValidationInterval = 0.5,
	PositionTolerance = 12,
	Tag = "HorseMount",
	-- Offset from the center of the horse's world-aligned bounding box to the rider's root.
	RiderOffset = CFrame.new(0, 3.2, 0.5),
	PassengerOffset = CFrame.new(0, 3.2, 2.75),
	MountedAim = {
		MaximumYaw = math.rad(75),
		TorsoResponse = 14,
	},
	-- Reins: pulling the left stick back (or holding S) slows the horse down, then backs it up once it stops.
	Rein = {
		Deadzone = 0.3,
		BackRatio = 0.7,
		-- A light pull still brakes this hard (fraction of HorseConfig.Braking).
		MinimumBrake = 0.35,
		SteerAngle = math.rad(60),
		-- Back input within this angle of straight back reads as straight back.
		StraightAngle = math.rad(25),
		ReverseSpeed = 5,
		ReverseAcceleration = 10,
		-- Below this forward speed, sideways input steers as if backing up.
		ReverseStartSpeed = 0.5,
		BackKeys = { Enum.KeyCode.S, Enum.KeyCode.Down },
		LeftKeys = { Enum.KeyCode.A, Enum.KeyCode.Left },
		RightKeys = { Enum.KeyCode.D, Enum.KeyCode.Right },
	},
	-- Calling the horse from the action wheel: it appears out of the way and runs to the owner.
	Call = {
		SpawnMinimumDistance = 45,
		SpawnMaximumDistance = 70,
		SpawnAttempts = 8,
		SpawnProbeHeight = 60,
		SpawnProbeDepth = 160,
		CallRange = 300,
		DismissDistance = 12,
		ArriveDistance = 7,
		WaypointReach = 5,
		WaypointSpacing = 6,
		RepathDistance = 12,
		RepathInterval = 1,
		StuckTime = 2,
		StuckDistance = 2,
		MaximumFailures = 3,
		Timeout = 40,
		SpeedRatio = 0.85,
		SlowdownDistance = 18,
		MinimumSpeed = 8,
		MinimumAlignment = 0.25,
	},
	-- The owner whistles when calling the horse. The whistle uses a short, quiet reverb.
	Whistle = {
		Sounds = {
			Sounds.Whistle.Whistle01.SoundId,
			Sounds.Whistle.Whistle02.SoundId,
			Sounds.Whistle.Whistle03.SoundId,
		},
		Volume = 0.8,
		-- Heard at full volume up to MinDistance, fading out until MaxDistance.
		MinDistance = 12,
		MaxDistance = 260,
		PitchVariation = 0.04,
		Reverb = { DecayTime = 0.35, DryLevel = 0, WetLevel = -26 },
	},
	-- Walking up to the horse before mounting it.
	Approach = {
		-- How far from the horse's body the player passes, and how early the corner counts as turned.
		BodyClearance = 1.4,
		CornerReach = 0.3,
		SideClearance = 1,
		SlowDistance = 2.5,
		MinimumSpeedRatio = 0.3,
		AlignDistance = 1.4,
		TurnResponse = 14,
		ArriveDistance = 0.15,
		ArriveAngle = math.rad(5),
		-- Without getting this much closer in StuckTime, the player mounts from where they are.
		ProgressDistance = 0.6,
		StuckTime = 0.5,
		Timeout = 3,
		CancelDistance = 18,
		ReplyTimeout = 1,
		-- A horse someone rides faster than this is mounted at once, for nobody could walk up to it.
		MovingSpeed = 3,
	},
	-- The pose the mounting animations start in: the torso from the root, standing beside the horse.
	MountStartPoses = {
		Left = CFrame.new(-2.0992, -0.7273, 0.3732) * CFrame.fromOrientation(math.rad(-11.067), math.rad(-91.515), math.rad(0.291)),
		Right = CFrame.new(2.0992, -0.7273, 0.3732) * CFrame.fromOrientation(math.rad(-11.067), math.rad(91.515), math.rad(-0.291)),
	},
	-- The player's own pose melts into that one before the animation runs: longer from farther away.
	MountSettle = {
		MinimumTime = 0.12,
		MaximumTime = 0.35,
		GlideSpeed = 24,
		Timeout = 1,
		EntryTolerance = 5,
	},
	-- Camera that swings back behind the horse while riding.
	CameraFollow = {
		MinimumSpeed = 4,
		FullSpeed = 28,
		Response = 3,
		ManualDelay = 1.5,
		ManualThreshold = math.rad(0.05),
	},
	RiderAnimations = {
		Idle = Animations.HorseMountedIdle.AnimationId,
		Running = Animations.HorseMountedRunning.AnimationId,
		-- Authored RootJoint poses; weapon torso animations must not move the seated legs.
		TorsoTransforms = {
			Idle = CFrame.new(0, 0.166986346, -0.161163926) * CFrame.Angles(math.rad(8.511150805), 0, 0),
			Running = CFrame.new(0, -0.096718252, -0.161164880) * CFrame.Angles(math.rad(41.816958929), 0, 0),
		},
		RunningStartSpeed = 30,
		RunningStopSpeed = 26,
		FadeTime = 0.2,
	},
	Grounding = {
		CollisionGroup = "HorseMount",
		-- Avoidance only steers around slopes above its MinimumObstacleSlope; keep both equal, or the horse
		-- stops in front of the slopes in between.
		MaximumSlope = math.rad(60),
		MaximumSupportSlope = math.rad(70),
		ObstacleSkin = 0.2,
		ObstacleQueryGroup = "Entity",
		ObstacleSweepDistance = 256,
		CharacterGroups = { "Entity", "BigEntity", "ForceField", "Carried" },
		ProbeInterval = 1 / 30,
		StepHeight = 3,
		-- Staircases: how far around the horse the treads are sampled, and how much of it sets the height.
		StairSpacing = 1,
		StairSamples = 5,
		StairHeightSamples = 2,
		StairMinimumRise = 0.1,
		StairMinimumSteps = 2,
		StepOverHeight = 1.25,
		StepOverLength = 3.5,
		DropDistance = 1.5,
		MaximumSupportGap = 1,
		RecoveryHeight = 18,
		RecoveryTravel = 12,
		PenetrationTolerance = 0.25,
		PlaneTolerance = 0.6,
		ProbeTravel = 0.65,
		HeightResponse = 16,
		MaximumCorrectionSpeed = 12,
		MaximumVerticalSpeed = 80,
		SupportAcceleration = 1000,
		MaximumReleaseSpeed = 4,
		MaximumPitch = math.rad(60),
		MaximumRoll = math.rad(8),
		RollInfluence = 0.25,
		TiltResponse = 10,
	},
	HoofSounds = {
		SoftEnabled = false,
		Soft = {
			Sounds.SoftHooves.SoftHoof01.SoundId, Sounds.SoftHooves.SoftHoof02.SoundId,
			Sounds.SoftHooves.SoftHoof03.SoundId, Sounds.SoftHooves.SoftHoof04.SoundId,
			Sounds.SoftHooves.SoftHoof05.SoundId, Sounds.SoftHooves.SoftHoof06.SoundId,
		},
		Hard = { Sounds.HardHooves.HardHoof01.SoundId, Sounds.HardHooves.HardHoof02.SoundId, Sounds.HardHooves.HardHoof03.SoundId, Sounds.HardHooves.HardHoof04.SoundId, Sounds.HardHooves.HardHoof05.SoundId },
		SoftMaterials = {
			[Enum.Material.Grass] = true, [Enum.Material.LeafyGrass] = true,
			[Enum.Material.Snow] = true, [Enum.Material.Sand] = true,
			[Enum.Material.Ground] = true, [Enum.Material.Mud] = true,
		},
		Volume = 0.55,
		RunningVolume = 0.8,
		RetainedVoicesPerHoof = 2,
		RollOffMinDistance = 8,
		RollOffMaxDistance = 80,
		MinimumInterval = 0,
	},
	Animation = {
		StartStepDuration = 0.25,
		SmoothLocalRider = true,
		LocalNormalResponse = 18,
		Balance = {
			MaximumBodyDrop = 1.25,
			HeightTolerance = 0.15,
			ReleaseTolerance = 0.1,
			ContactGrace = 0.2,
			Frequency = 4,
			MaximumLegBend = math.rad(85),
		},
		PoseSeedResponse = 0.6,
		-- Hooves during a jump: { time, up, forward } from where they stand, from takeoff (0) to landing (1).
		Jump = {
			Front = {
				{ 0, 0.5, 0.2 }, { 0.2, 2.6, 0.6 }, { 0.5, 2.9, 1 }, { 0.78, 1.1, 2.2 }, { 1, 0.1, 1.2 },
			},
			Back = {
				{ 0, 0, -1.4 }, { 0.2, 0.3, -2.6 }, { 0.5, 1.6, -2.4 }, { 0.78, 2.1, -1 }, { 1, 0.8, 0.5 },
			},
			-- One side leads the other a little.
			SideDelay = 0.05,
			FootResponse = 20,
			FrontFold = 0.95,
			TakeoffPitch = math.rad(15),
			LandingPitch = math.rad(-12),
			NeckPitch = math.rad(-12),
			PitchResponse = 14,
			-- The ground is only looked for in the last part of the jump.
			LandingStart = 0.55,
			LandingHeight = 0.7,
			LandingDip = 0.6,
			LandingDuration = 0.32,
			FrontStepDuration = 0.16,
			BackStepDuration = 0.24,
			-- A horse that stopped falling is on something, even if there is no ground under both of its ends.
			RestStart = 0.8,
			RestSpeed = 4,
			MaximumFall = 3,
			-- Animations.Horse: the push, a loop for as long as the fall lasts, and the landing.
			Clips = {
				Horse = { Rise = "HorseJumpRise", Fall = "HorseJumpFall", Land = "HorseJumpLand" },
				Rider = { Rise = "HorseMountedJumpRise", Fall = "HorseMountedJumpFall", Land = "HorseMountedJumpLand" },
				FadeTimes = { Rise = 0.09, Fall = 0.2, Land = 0.07 },
				-- The fall starts this far into the way to the top.
				RiseEnd = 0.9,
				LandTime = 0.2,
				FadeInTime = 0.09,
				FadeOutTime = 0.22,
				LegFadeOutTime = 0.12,
			},
		},
		NeckTurn = {
			MaximumAngle = math.rad(22),
			LookAhead = 0.25,
			Response = 8,
		},
		HeadMotion = {
			TrotPitch = math.rad(3),
			GallopPitch = math.rad(4.5),
			RunningPitch = math.rad(6),
			NeckFraction = 0.35,
			PhaseLag = 0.3,
			Sway = math.rad(0.4),
			Frequency = 5.5,
			Damping = 0.82,
		},
		RiderLook = {
			MaximumSpeed = 1.5,
			MaximumYaw = math.rad(40),
			MaximumPitch = math.rad(18),
			Interval = 0.1,
			KeepAlive = 0.5,
			Timeout = 1,
			MinimumChange = math.rad(1.5),
			Response = 7,
		},
		Tail = {
			Enabled = false,
			Frequency = 2.2,
			Damping = 0.75,
			MaximumYaw = math.rad(22),
			MaximumLift = math.rad(22),
			MaximumDrop = math.rad(10),
			RunningLift = math.rad(12),
			TurnInfluence = 0.12,
			AccelerationInfluence = 0.002,
			MaximumAcceleration = 100,
			IdleSway = math.rad(4),
			GaitSway = math.rad(6),
			MovementSway = math.rad(7),
			SwishAngle = math.rad(18),
			SwishPeriod = 6,
			SwishDuration = 1.8,
		},
		FrontLeg = {
			ShoulderMaximumAngle = math.rad(7),
			ShoulderFollow = 0.45,
			ShoulderResponse = 16,
			PlantReach = 1.7,
			MaximumForwardReach = 2.4,
			SwingReach = 0.35,
			SwingTangentRatio = 0.75,
			SupportBend = math.rad(10),
			TerrainBend = math.rad(35),
			SwingBend = math.rad(65),
			RunningSwingBend = math.rad(45),
			RunningLiftMultiplier = 0.8,
			RunningFoldEnd = 0.16,
			RunningExtendStart = 0.4,
			RunningExtendEnd = 0.72,
			FoldEnd = 0.3,
			ExtendStart = 0.45,
			ExtendEnd = 0.82,
			Response = 16,
		},
		Spine = {
			TrotPitch = math.rad(1.4),
			GallopPitch = math.rad(4.5),
			RunningPitch = math.rad(7),
			PhaseLag = 0.28,
			Frequency = 6.5,
			Damping = 0.85,
			TrotSway = math.rad(0.35),
			GallopSway = math.rad(0.65),
			RunningSway = math.rad(0.9),
			Weights = { 1, -0.75, -0.35, 0.1 },
		},
		Idle = {
			BlendSpeed = 3,
			Response = 7,
			PoseResponse = 10,
			FootTolerance = 0.16,
			FootDuration = 0.18,
			StepHeight = 0.25,
			BreathingPeriod = 4.8,
			BreathingLift = 0.02,
			WeightShift = math.rad(0.12),
			NeckPitch = math.rad(0.7),
			EarFlick = math.rad(7),
			EarPeriod = 7.5,
		},
		Gallop = {
			StrideLength = 18,
			MinimumFrequency = 1.3,
			MaximumFrequency = 2.2,
			StanceFraction = 0.32,
			PlantDistance = 2.7,
			StepHeight = 1.6,
			FrontStepHeight = 2.2,
			FrontSwingPeak = 0.5,
			FrontSwingBend = math.rad(78),
			SwingPeak = 0.4,
			BodyBounce = 0.34,
			BodyPitch = math.rad(3.6),
			BodyDrop = 0.13,
			NeckPitch = math.rad(3),
		},
		FullDistance = 90,
		MaxDistance = 240,
		FullInterval = 1 / 30,
		DistantInterval = 1 / 15,
		Clips = {
			FadeTime = 0.18,
			Walk = {
				Asset = Animations.Walk.AnimationId,
				Speed = 4.25,
				Footfalls = { SK_L_B_leg_ = 0, SK_L_F_leg_ = 0.25, SK_R_B_leg_ = 0.5, SK_R_F_leg_ = 0.75 },
			},
			Run = {
				Asset = Animations.Run.AnimationId,
				Speed = 26.3,
				Footfalls = { SK_L_B_leg_ = 0.14, SK_L_F_leg_ = 0.54, SK_R_B_leg_ = 0.015, SK_R_F_leg_ = 0.39 },
			},
			Grazing = {
				Asset = Animations.Grazing.AnimationId,
				MinimumDelay = 12,
				MaximumDelay = 28,
				RetryInterval = 2,
				GroundCheckInterval = 0.4,
				GroundTolerance = 1,
				LowerHeadTime = 1.4,
				RaiseHeadTime = 1.2,
			},
		},
		Prediction = {
			Enabled = true,
			Interval = 1 / 12,
			MaximumTime = 0.45,
			MaximumDistance = 24,
			MaximumAcceleration = 60,
			ProbeHeight = 4,
			ProbeDepth = 6,
			MaximumSurfaceRise = 2.5,
			MaximumFootRaise = 1.5,
			MaximumFootLower = 1.2,
			MaximumExtraLift = 0.9,
			MaximumLift = 2.4,
			LandingBlendTime = 0.12,
			Response = 10,
			MaximumBodyPitch = math.rad(4),
			MaximumBodyLift = 0.18,
		},
		StrideLength = 10,
		MinimumFrequency = 0.8,
		MaximumFrequency = 3.8,
		Running = {
			SuspensionPhase = 0.9,
			BodyLift = 0.25,
			StartSpeed = 18,
			FullSpeed = 30,
			BlendResponse = 5,
			StrideLength = 24,
			MinimumFrequency = 1.3,
			MaximumFrequency = 2.6,
			StanceFraction = 0.24,
			PlantDistance = 3,
			StepHeight = 2,
			FrontSwingReach = 3.1,
			FrontRetractionReach = 1.4,
			FrontRetractionPeak = 0.18,
			FrontRetractionEnd = 0.42,
			FrontExtensionStart = 0.38,
			FrontExtensionPeak = 0.72,
			FrontExtensionLift = 0.85,
			BackSwingReach = 1,
			MaximumForwardReach = 3.8,
			MaximumBackwardReach = 3.8,
			SwingPeak = 0.32,
			BodyBounce = 0.35,
			BodyPitch = math.rad(5),
			BodyDrop = 0.1,
			NeckPitch = math.rad(11),
			IKIterations = 20,
			MaximumJointSpeed = 14,
			StartRatio = 0.77,
			FullRatio = 0.97,
		},
		StanceFraction = 0.58,
		PlantDistance = 2.2,
		StepHeight = 1.3,
		SwingPeak = 0.43,
		HoofClearance = 0.08,
		ProbeHeight = 2.5,
		ProbeDepth = 2.5,
		MaximumLegExtension = 0.985,
		SettleDuration = 0.2,
		MinimumSwingDuration = 0.16,
		MaximumForwardReach = 2,
		MaximumBackwardReach = 2.8,
		MaximumJointSpeed = 12,
		MaximumHipSpeed = 5,
		BodyDrop = 0.15,
		BodyBounce = 0.21,
		BodyPitch = math.rad(1.2),
		MaximumTilt = math.rad(10),
		MoveThreshold = 0.6,
		IKIterations = 16,
		HoofPitchLimit = math.rad(35),
		-- Degrees relative to the bind pose, around the horse's side axis.
		-- The first foreleg bone stays neutral during IK; its skin motion is applied with a stable shoulder pivot afterward.
		-- The second also influences the chest mesh; preserve its silhouette as the lower joints stride.
		FrontJointLimits = { { 0, 0 }, { -15, 16 }, { -90, 40 }, { -85, 8 }, { -15, 15 }, { -15, 15 }, { -35, 35 } },
		BackJointLimits = { { -35, 35 }, { -65, 25 }, { -8, 80 }, { -15, 15 }, { -15, 15 }, { -35, 35 } },
		Legs = {
			-- Running touchdown order: rear left (0), rear right (0.18), front left (0.40), front right (0.63).
			-- Keep the leading leg distinct from its partner instead of bounding in front/rear pairs.
			{ Prefix = "SK_L_F_leg_", Hoof = 7, Phase = 0, GallopPhase = -0.2, RunPhase = 0.6, Front = true },
			{ Prefix = "SK_R_F_leg_", Hoof = 7, Phase = 0.5, GallopPhase = 0.48, RunPhase = 0.37, Front = true },
			{ Prefix = "SK_L_B_leg_", Hoof = 6, Phase = 0.5, GallopPhase = 0, RunPhase = 0, Front = false },
			{ Prefix = "SK_R_B_leg_", Hoof = 6, Phase = 0, GallopPhase = -0.2, RunPhase = -0.18, Front = false },
		},
	},
	BlockedAttributes = {
		"EgoActive", "EgoCutscene",
		"Died", "Downed", "Ragdoll", "Carried", "Carrying", "InCell", "InLabor",
		"Meditating", "Climbing", "WallRunning", "Vaulting", "Rolling", "PostureBreak",
		"HeavyDeflect", "BeenDeflected", "RealmTeleporting", "CameraCutscene",
		"Attacking", "Attack", "Blocking", "UsingSkillCantAttack", "SkillLockMovement", "InWater",
	},
	Tiers = {
		{ ModelName = "Horse1", Speed = 44, Acceleration = 24, TurnSpeed = 5 },
		{ ModelName = "Horse2", Speed = 52, Acceleration = 28, TurnSpeed = 5.5 },
		{ ModelName = "Horse3", Speed = 60, Acceleration = 32, TurnSpeed = 6 },
		{ ModelName = "Horse4", Speed = 70, Acceleration = 36, TurnSpeed = 6.5 },
		{ ModelName = "Horse5", Speed = 80, Acceleration = 40, TurnSpeed = 7 },
	} :: { HorseStats },
	Coats = {
		{ Name = "Gray", ModelName = "Horse1" },
		{ Name = "Brown", ModelName = "Horse2" },
		{ Name = "Black", ModelName = "Horse3" },
		{ Name = "White", ModelName = "Horse4" },
		{ Name = "Chestnut", ModelName = "Horse5" },
	} :: { HorseCoat },
	-- Parts of the horse whose SurfaceAppearance changes with the coat.
	CoatParts = { "Body", "Hair" },
	-- Holds the skinned meshes of a spawned horse, apart from its rig.
	MeshModelName = "Meshes",
}

function HorseConfig.GetTier(Tier: number): HorseStats?
	return HorseConfig.Tiers[Tier]
end

function HorseConfig.GetCoat(Name: string): HorseCoat?
	for _, Coat in HorseConfig.Coats do
		if Coat.Name == Name then
			return Coat
		end
	end
	return nil
end

function HorseConfig.IsMounted(Character: Model?): boolean
	return Character ~= nil and (Character:GetAttribute("InHorse") == true or Character:GetAttribute("Mounted") == true)
end

function HorseConfig.CanMount(Character: Model): boolean
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Character.Parent or not Character.PrimaryPart or not Humanoid or Humanoid.Health <= 0 then
		return false
	end

	if Character.PrimaryPart.Anchored or Humanoid.Sit or Humanoid.PlatformStand then
		return false
	end

	for _, Attribute in HorseConfig.BlockedAttributes do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	local SkillState = Character:GetAttribute("SkillState")
	return SkillState ~= "Charge" and SkillState ~= "Charged"
end

return HorseConfig
