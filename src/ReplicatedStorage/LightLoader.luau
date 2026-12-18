local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

local LightLoader = {}

-- The shadows of the last preset applied; the player's "Shadows" setting can still turn them off
local PRESET_SHADOWS_ATTRIBUTE = "PresetGlobalShadows"

-- Shadows are on when the current preset has them and the player's setting allows them
function LightLoader.ApplyShadows()
	local PresetShadows = Lighting:GetAttribute(PRESET_SHADOWS_ATTRIBUTE)
	if PresetShadows == nil then
		PresetShadows = true
	end

	Lighting.GlobalShadows = PresetShadows and SettingsConfig.Read(Players.LocalPlayer, "Shadows") == true
end

function LightLoader:Apply(Settings)
	if Settings:IsA("Configuration") and Settings:GetAttribute("Ambient") ~= nil then
		for _, Obj in pairs(Lighting:GetChildren()) do
			if
				not Obj:IsA("Configuration")
				and Obj:GetAttribute("Ambient") == nil
				and Obj:GetAttribute("Core") == nil
				and Obj:GetAttribute("Atmosphere") == nil
			then
				if Obj.Name ~= "DeflectedCC" and Obj.Name ~= "DeathBlur" and Obj.Name ~= "DeflectedBlur" then
					Obj:Destroy()
				end
			end
		end

		for _, Obj in pairs(Settings:GetChildren()) do
			Obj:Clone().Parent = Lighting
		end

		Lighting.Ambient = Settings:GetAttribute("Ambient")
		Lighting.Brightness = Settings:GetAttribute("Brightness")
		Lighting.ColorShift_Bottom = Settings:GetAttribute("ColorShift_Bottom")
		Lighting.ColorShift_Top = Settings:GetAttribute("ColorShift_Top")
		Lighting.EnvironmentDiffuseScale = Settings:GetAttribute("EnvironmentDiffuseScale")
		Lighting.EnvironmentSpecularScale = Settings:GetAttribute("EnvironmentSpecularScale")
		Lighting:SetAttribute(PRESET_SHADOWS_ATTRIBUTE, Settings:GetAttribute("GlobalShadows") == true)
		LightLoader.ApplyShadows()
		Lighting.OutdoorAmbient = Settings:GetAttribute("OutdoorAmbient")
		Lighting.ShadowSoftness = Settings:GetAttribute("ShadowSoftness")

		Lighting.ExposureCompensation = Settings:GetAttribute("ExposureCompensation")
	end
end

return LightLoader
