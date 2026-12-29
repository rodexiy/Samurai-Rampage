export type Definition = {
	Aura: string,
	ActivationSound: string?,
	LoopSound: string?,
	ActivationVolume: number?,
	LoopVolume: number?,
}

local EgoConfig = {
	Definitions = {
		["1"] = {
			Aura = "1",
			ActivationSound = "EgoActivateOne",
			LoopSound = "EgoLoop",
			ActivationVolume = 1.5,
			LoopVolume = 1,
		},
		["2"] = {
			Aura = "2",
			ActivationSound = "EgoActivateTwo",
			LoopSound = "EgoLoop",
			ActivationVolume = 1.5,
			LoopVolume = 1,
		},
	} :: { [string]: Definition },
	RequiredStatLevel = 3,
	Radius = 50,
	SoundMinDistance = 10,
	SoundMaxDistance = 50,
	SampleInterval = 0.25,
	ToggleCooldown = 0.5,
	CutsceneDuration = 2,
	CutsceneCooldown = 30,
	CutsceneDistance = 20,
	CutscenePowerRatio = 2.5,
	CutsceneLevelGap = 12,
	CutsceneFov = 35,
	CancelStates = {
		Attack = true, Attacking = true, StrongAttack = true, Running = true, Blocking = true, Rolling = true,
		ClientAttacking = true, ClientStrongAttack = true, ClientBlocking = true, BowDrawing = true,
	},
	BlockedActions = {
		Kick = true, Skill = true, Climb = true, WallRun = true, Vault = true,
	},
}

-- The level that makes the power ratio of an ego Multiplier times larger.
function EgoConfig.GetPresence(Level: number, Multiplier: number): number
	return (Level + 6) * Multiplier - 6
end

function EgoConfig.GetPressure(SourceLevel: number, TargetLevel: number, Distance: number): (number, number)
	local Proximity = math.clamp(1 - Distance / EgoConfig.Radius, 0, 1)
	local Ratio = (SourceLevel + 6) / (TargetLevel + 6)
	local Ceiling = math.clamp(40 * Ratio, 0, if TargetLevel > SourceLevel then 20 else 100)
	local GainPerSecond = 10 + 20 * math.clamp((Ratio - 1) / 3, 0, 1)

	return Ceiling * Proximity, GainPerSecond * Proximity
end

function EgoConfig.ShouldPlayCutscene(SourceLevel: number, TargetLevel: number, Distance: number): boolean
	return Distance <= EgoConfig.CutsceneDistance
		and SourceLevel - TargetLevel >= EgoConfig.CutsceneLevelGap
		and (SourceLevel + 6) / (TargetLevel + 6) >= EgoConfig.CutscenePowerRatio
end

return EgoConfig
