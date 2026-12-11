local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

-- Applies the Music Volume setting. Every soundtrack plays through the Music sound group;
-- other groups, like combat music, nest under it so its volume scales them too.
local AudioSettingsController = Knit.CreateController({ Name = "AudioSettingsController" })

local Player = Players.LocalPlayer

local MusicGroup = Instance.new("SoundGroup")
MusicGroup.Name = "Music"
MusicGroup.Parent = SoundService

local function ApplyMusicVolume()
	MusicGroup.Volume = (SettingsConfig.Read(Player, "MusicVolume") :: number) / 100
end

local function AssignToMusic(Object: Instance)
	if Object:IsA("Sound") and not Object.SoundGroup then
		Object.SoundGroup = MusicGroup
	end
end

function AudioSettingsController:GetMusicGroup(): SoundGroup
	return MusicGroup
end

function AudioSettingsController.KnitStart()
	Player:GetAttributeChangedSignal("MusicVolume"):Connect(ApplyMusicVolume)
	ApplyMusicVolume()

	-- Region soundtracks are cloned from this folder, and clones keep the group they had here.
	local Package = SoundService:WaitForChild("SoundServicePackage")
	local Soundtracks = Package:WaitForChild("OST")
	Soundtracks.DescendantAdded:Connect(AssignToMusic)
	for _, Sound in Soundtracks:QueryDescendants("Sound") do
		AssignToMusic(Sound)
	end
end

return AudioSettingsController
