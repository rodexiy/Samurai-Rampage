local DayNightCycleConfig = {
	DayStartMinutes = 6 * 60,
	NightStartMinutes = 18 * 60,
	DayDuration = 40 * 60,
	NightDuration = 20 * 60,
	UpdateInterval = 0.25,
}

local MINUTES_PER_DAY = 24 * 60

local function GetCycleSeconds(Minutes: number): number
	local DayMinutes = DayNightCycleConfig.NightStartMinutes - DayNightCycleConfig.DayStartMinutes
	local NightMinutes = MINUTES_PER_DAY - DayMinutes
	local MinutesFromDawn = (Minutes - DayNightCycleConfig.DayStartMinutes) % MINUTES_PER_DAY
	if MinutesFromDawn < DayMinutes then
		return MinutesFromDawn / DayMinutes * DayNightCycleConfig.DayDuration
	end
	return DayNightCycleConfig.DayDuration + (MinutesFromDawn - DayMinutes) / NightMinutes * DayNightCycleConfig.NightDuration
end

function DayNightCycleConfig.IsDay(Minutes: number): boolean
	return Minutes >= DayNightCycleConfig.DayStartMinutes and Minutes < DayNightCycleConfig.NightStartMinutes
end

function DayNightCycleConfig.GetSecondsUntil(CurrentMinutes: number, TargetMinutes: number): number
	local CycleDuration = DayNightCycleConfig.DayDuration + DayNightCycleConfig.NightDuration
	return (GetCycleSeconds(TargetMinutes) - GetCycleSeconds(CurrentMinutes)) % CycleDuration
end

function DayNightCycleConfig.GetMinutesAfterMidnight(StartMinutes: number, Elapsed: number): number
	local DayMinutes = DayNightCycleConfig.NightStartMinutes - DayNightCycleConfig.DayStartMinutes
	local NightMinutes = MINUTES_PER_DAY - DayMinutes
	local CycleDuration = DayNightCycleConfig.DayDuration + DayNightCycleConfig.NightDuration
	local CycleSeconds = (GetCycleSeconds(StartMinutes) + math.max(0, Elapsed)) % CycleDuration

	if CycleSeconds < DayNightCycleConfig.DayDuration then
		return (DayNightCycleConfig.DayStartMinutes + CycleSeconds / DayNightCycleConfig.DayDuration * DayMinutes)
			% MINUTES_PER_DAY
	end

	return (DayNightCycleConfig.NightStartMinutes
		+ (CycleSeconds - DayNightCycleConfig.DayDuration) / DayNightCycleConfig.NightDuration * NightMinutes)
		% MINUTES_PER_DAY
end

return DayNightCycleConfig
