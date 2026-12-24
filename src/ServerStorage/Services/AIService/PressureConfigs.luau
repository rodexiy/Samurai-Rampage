-- How each kind of enemy steps up while the player holds its ground, defending and hurting them. An AI's config names its kind in
-- Pressure; the ones that name none are as patient as a Ronin.
export type Pressure = {
	-- How many blocks or parries in a row take the group from its calm pace to its fastest one.
	DefensesToPeak: number,
	-- The same for the damage dealt to the group, in enemies' worth of health. Hurting them should count
	-- for more than defending.
	HealthToPeak: number,
	-- Seconds the player has to stay out of reach for the group to go from its fastest pace back to calm.
	CoolSeconds: number,
}

local PressureConfigs: { [string]: Pressure } = {
	Ronin = { DefensesToPeak = 45, HealthToPeak = 2.5, CoolSeconds = 6 },
	Guard = { DefensesToPeak = 14, HealthToPeak = 0.8, CoolSeconds = 10 },
}

return PressureConfigs
