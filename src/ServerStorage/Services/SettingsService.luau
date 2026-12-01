local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ClothCutConfig = require(ReplicatedStorage.Shared.ClothCutConfig)
local ProfileTemplate = require(ServerStorage.Services.Services.Data.ProfileTemplate)

local SettingsService = Knit.CreateService({
	Name = "SettingsService",
	Client = {},
})

local DataService

local function ReconcileSettings(PlayerData)
	PlayerData.Settings = PlayerData.Settings or {}

	for SettingName, SettingValue in ProfileTemplate.Settings do
		if PlayerData.Settings[SettingName] == nil then
			PlayerData.Settings[SettingName] = SettingValue
		end
	end
end

function SettingsService:LoadSettings(Player: Player)
	if not ClothCutConfig.Enabled then
		Player:SetAttribute("ClothCut", nil)
	end

	for SettingName, SettingValue in self:GetSettings(Player) do
		Player:SetAttribute(SettingName, SettingValue)
	end
end

function SettingsService:Toggle(Player: Player, Setting: string)
	if Setting == "ClothCut" and not ClothCutConfig.Enabled then
		return
	end

	local PlayerData = DataService:GetData(Player)
	ReconcileSettings(PlayerData)
	if PlayerData.Settings[Setting] == nil then
		return
	end

	PlayerData.Settings[Setting] = not PlayerData.Settings[Setting]
	Player:SetAttribute(Setting, PlayerData.Settings[Setting])
end

function SettingsService.Client:Toggle(Player: Player, Setting: string)
	self.Server:Toggle(Player, Setting)
end

function SettingsService:GetSettings(Player: Player)
	local PlayerData = DataService:GetData(Player)
	ReconcileSettings(PlayerData)

	if ClothCutConfig.Enabled then
		return PlayerData.Settings
	end

	local Settings = table.clone(PlayerData.Settings)
	Settings.ClothCut = nil
	return Settings
end

function SettingsService.Client:GetSettings(Player: Player)
	return self.Server:GetSettings(Player)
end

function SettingsService.KnitInit()
	DataService = Knit.GetService("DataService")
end

function SettingsService.KnitStart() end

return SettingsService
