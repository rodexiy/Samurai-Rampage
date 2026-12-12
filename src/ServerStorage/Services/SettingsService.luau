local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

-- Saves the player's settings in their profile and mirrors each one to a Player attribute.
local SettingsService = Knit.CreateService({
	Name = "SettingsService",
	Client = {
		SetSetting = Knit.CreateSignal(),
	},
})

local DataService

-- Fills in missing settings and replaces values that no longer fit their setting.
local function ReconcileSettings(PlayerData: { [string]: any }): { [string]: SettingsConfig.Value }
	local Settings = PlayerData.Settings or {}
	PlayerData.Settings = Settings

	for Key, Default in SettingsConfig.GetDefaults() do
		local Value = SettingsConfig.Sanitize(Key, Settings[Key])
		Settings[Key] = if Value == nil then Default else Value
	end

	return Settings
end

function SettingsService:LoadSettings(Player: Player)
	for Key, Value in self:GetSettings(Player) do
		Player:SetAttribute(Key, Value)
	end
end

function SettingsService:Set(Player: Player, Key: string, Value: any)
	local Sanitized = SettingsConfig.Sanitize(Key, Value)
	local PlayerData = DataService:GetData(Player)
	if Sanitized == nil or not PlayerData then
		return
	end

	ReconcileSettings(PlayerData)[Key] = Sanitized
	Player:SetAttribute(Key, Sanitized)
end

function SettingsService:GetSettings(Player: Player): { [string]: SettingsConfig.Value }
	local Saved = ReconcileSettings(DataService:GetData(Player))

	-- Copy only the enabled settings, so a turned-off one never reaches the player.
	local Settings = {}
	for Key in SettingsConfig.GetDefaults() do
		Settings[Key] = Saved[Key]
	end

	return Settings
end

function SettingsService.KnitInit()
	DataService = Knit.GetService("DataService")
end

function SettingsService.KnitStart()
	SettingsService.Client.SetSetting:Connect(function(Player: Player, Key: any, Value: any)
		if typeof(Key) == "string" then
			SettingsService:Set(Player, Key, Value)
		end
	end)
end

return SettingsService
