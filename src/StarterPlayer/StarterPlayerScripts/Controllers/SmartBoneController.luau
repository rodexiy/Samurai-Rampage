local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local SmartBone = require(ReplicatedStorage.Shared.SmartBone)

-- Runs the SmartBone cloth and hair physics while the player's "SmartBone" setting is on.
local SmartBoneController = Knit.CreateController({ Name = "SmartBoneController" })

local SETTING_KEY = "SmartBone"

local Player = Players.LocalPlayer
local Runtime: { Stop: () -> () }? = nil

local function IsEnabled(): boolean
	return SettingsConfig.Read(Player, SETTING_KEY) ~= false
end

local function Update()
	local Enabled = IsEnabled()

	if Enabled and not Runtime then
		Runtime = SmartBone.Start()
	elseif not Enabled and Runtime then
		Runtime.Stop()
		Runtime = nil
	end
end

function SmartBoneController.KnitStart()
	Player:GetAttributeChangedSignal(SETTING_KEY):Connect(Update)
	Update()
end

return SmartBoneController
