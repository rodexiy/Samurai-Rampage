local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: any, Mode: string): string
	local WeatherService = Knit.GetService("WeatherService")
	if not WeatherService:SetWeather(Mode) then
		return "Choose clear, rain, snow, or auto."
	end

	if string.lower(Mode) == "auto" then
		return "Automatic weather restored."
	end

	return string.format("Weather set to %s for this server.", string.lower(Mode))
end
