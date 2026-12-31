local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local WeatherService = Knit.CreateService({
	Name = "WeatherService",
	Client = {
		HumidityChanged = Knit.CreateSignal(),
	},
})

-- Each 30-minute slot independently has a 20% chance of precipitation.
local WEATHER_INTERVAL = 30 * 60
local RAIN_CHANCE = 0.2
-- How long before the rain starts it can be felt coming (see IsRainComing).
local RAIN_NOTICE = 10 * 60

local WeatherRandom = Random.new()
local CurrentHumidity = 0.5
local WeatherOverride: string? = nil
local SeasonalSnow = false
local WeatherTimer: thread? = nil
local NextHasPrecipitation = false
local NextWeatherAt = 0

local Presets = {
	clear = "Clear",
	rain = "Rain",
	snow = "Snow",
}

local function getWeatherOverride(): string?
	return WeatherOverride or (if SeasonalSnow then "Snow" else nil)
end

local function changeWeather(HasPrecipitation: boolean)
	if HasPrecipitation then
		CurrentHumidity = WeatherRandom:NextNumber(0.85, 1)
	else
		CurrentHumidity = WeatherRandom:NextNumber(0.25, 0.7)
	end

	workspace:SetAttribute("Humidity", CurrentHumidity)
	WeatherService.Client.HumidityChanged:FireAll(CurrentHumidity, getWeatherOverride())
end

local function rollPrecipitation(): boolean
	return WeatherRandom:NextNumber() < RAIN_CHANCE
end

-- The next slot is decided as soon as the current one starts, so that it can be foretold.
local function scheduleWeather()
	NextHasPrecipitation = rollPrecipitation()
	NextWeatherAt = os.clock() + WEATHER_INTERVAL

	WeatherTimer = task.delay(WEATHER_INTERVAL, function()
		changeWeather(NextHasPrecipitation)
		scheduleWeather()
	end)
end

function WeatherService.Client:GetHumidity(_Player: Player): number
	return CurrentHumidity
end

function WeatherService.Client:GetWeather(_Player: Player): { Humidity: number, Override: string? }
	return { Humidity = CurrentHumidity, Override = getWeatherOverride() }
end

function WeatherService:IsRaining(): boolean
	local Override = getWeatherOverride()
	if Override then
		return Override == "Rain"
	end

	return CurrentHumidity > 0.8 and workspace:GetAttribute("Season") ~= "Winter"
end

-- Whether it is dry now but will rain soon.
function WeatherService:IsRainComing(): boolean
	return WeatherTimer ~= nil and NextHasPrecipitation and NextWeatherAt - os.clock() <= RAIN_NOTICE
		and self:GetWeather() == "Clear" and workspace:GetAttribute("Season") ~= "Winter"
end

-- What falls from the sky right now: "Clear", "Rain" or "Snow", the same way the clients decide it.
function WeatherService:GetWeather(): string
	local Override = getWeatherOverride()
	if Override then
		return Override
	end
	if CurrentHumidity <= 0.8 then
		return "Clear"
	end

	return if workspace:GetAttribute("Season") == "Winter" then "Snow" else "Rain"
end

local function stopWeatherTimer()
	if WeatherTimer then
		task.cancel(WeatherTimer)
		WeatherTimer = nil
	end
end

function WeatherService:SetSeasonalSnow(Enabled: boolean)
	if SeasonalSnow == Enabled then
		return
	end

	SeasonalSnow = Enabled
	if WeatherOverride then
		return
	end

	stopWeatherTimer()
	if Enabled then
		changeWeather(true)
	else
		changeWeather(rollPrecipitation())
		scheduleWeather()
	end
end

function WeatherService:BindWeather()
	stopWeatherTimer()
	WeatherOverride = nil
	changeWeather(SeasonalSnow)
	if not SeasonalSnow then
		scheduleWeather()
	end
end

function WeatherService:SetWeather(Mode: string): boolean
	local Name = string.lower(Mode)
	if Name == "auto" then
		self:BindWeather()
		return true
	end

	local Preset = Presets[Name]
	if not Preset then
		return false
	end

	stopWeatherTimer()
	WeatherOverride = Preset
	changeWeather(Preset ~= "Clear")
	return true
end

function WeatherService.KnitInit() end

function WeatherService.KnitStart()
	WeatherService:BindWeather()
end

return WeatherService
