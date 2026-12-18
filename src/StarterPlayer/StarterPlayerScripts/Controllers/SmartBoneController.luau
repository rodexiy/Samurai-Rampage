local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local SmartBone = require(ReplicatedStorage.Shared.SmartBone)

-- Runs the SmartBone cloth and hair physics at the quality of the player's "SmartBone" setting: Off, Low or High.
local SmartBoneController = Knit.CreateController({ Name = "SmartBoneController" })

local SETTING_KEY = "SmartBone"
local OFF = "Off"

local Player = Players.LocalPlayer
local Runtime: { Stop: () -> (), SetQuality: (Quality: string) -> () }? = nil

local function GetQuality(): string
	return SettingsConfig.Read(Player, SETTING_KEY) :: string
end

local function Update()
	local Quality = GetQuality()

	if Quality == OFF then
		if Runtime then
			Runtime.Stop()
			Runtime = nil
		end

		return
	end

	if Runtime then
		Runtime.SetQuality(Quality)
	else
		Runtime = SmartBone.Start(Quality)
	end
end

function SmartBoneController.KnitStart()
	Player:GetAttributeChangedSignal(SETTING_KEY):Connect(Update)
	Update()
end

return SmartBoneController
