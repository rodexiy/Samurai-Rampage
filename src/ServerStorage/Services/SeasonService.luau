local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local SeasonService = Knit.CreateService({
	Name = "SeasonService",
	Client = {},
})

local SEASON_DURATION = 8 * 60 * 60
local AUTUMN_SNOW_DURATION = 60 * 60
local WINTER_SNOW_DURATION = 30 * 60

local Seasons = {
	"Spring",
	"Summer",
	"Autumn",
	"Winter",
}

local WeatherService
local CurrentSeason = "Spring"
local SeasonTimer: thread?
local SnowTimer: thread?

function SeasonService:GetRandomSeason(): string
	return Seasons[math.random(1, #Seasons)]
end

function SeasonService:NextSeason()
	local Index = table.find(Seasons, CurrentSeason)
	if Index then
		self:SetSeason(Seasons[Index % #Seasons + 1])
	end
end

function SeasonService:SetSeason(SeasonName: string)
	if SeasonTimer then
		task.cancel(SeasonTimer)
	end
	if SnowTimer then
		task.cancel(SnowTimer)
		SnowTimer = nil
	end

	CurrentSeason = SeasonName
	workspace:SetAttribute("Season", CurrentSeason)
	WeatherService:SetSeasonalSnow(SeasonName == "Winter")
	if SeasonName == "Autumn" then
		SnowTimer = task.delay(SEASON_DURATION - AUTUMN_SNOW_DURATION, function()
			SnowTimer = nil
			WeatherService:SetSeasonalSnow(true)
		end)
	elseif SeasonName == "Winter" then
		SnowTimer = task.delay(WINTER_SNOW_DURATION, function()
			SnowTimer = nil
			WeatherService:SetSeasonalSnow(false)
		end)
	end

	SeasonTimer = task.delay(SEASON_DURATION, function()
		SeasonTimer = nil
		self:NextSeason()
	end)
end

function SeasonService.KnitInit()
	WeatherService = Knit.GetService("WeatherService")
end

function SeasonService.KnitStart()
	SeasonService:SetSeason(SeasonService:GetRandomSeason())
end

return SeasonService
