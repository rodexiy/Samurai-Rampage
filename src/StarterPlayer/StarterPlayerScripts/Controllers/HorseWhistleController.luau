local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

-- Plays the whistle a player gives when calling their horse, from that player's head.
-- The acoustic simulation and AudioController give it the reverb and echo of the place.
local HorseWhistleController = Knit.CreateController({ Name = "HorseWhistleController" })

local Settings = HorseConfig.Whistle
local EMPTY_SOUND = "rbxassetid://0"

local AudioController

-- AudioPlayers load their asset as soon as it is set; keeping one per whistle loaded means
-- the first call of each variation plays without a delay.
local function Preload()
	local Folder = Instance.new("Folder")
	Folder.Name = "WhistlePreload"
	for _, Asset in Settings.Sounds do
		local Player = Instance.new("AudioPlayer")
		Player.Asset = Asset
		Player.Parent = Folder
	end
	Folder.Parent = SoundService
end

local function PlayWhistle(Character: Model, Index: number)
	local Asset = Settings.Sounds[Index]
	local Head = (Character:FindFirstChild("Head") :: BasePart?) or Character.PrimaryPart
	if not Asset or Asset == EMPTY_SOUND or not Head then
		return
	end

	AudioController:Play3D(Asset, Head, {
		Volume = Settings.Volume,
		PlaybackSpeed = 1 + (math.random() * 2 - 1) * Settings.PitchVariation,
		Category = Settings.Category,
		MinDistance = Settings.MinDistance,
		MaxDistance = Settings.MaxDistance,
	})
end

function HorseWhistleController.KnitStart()
	AudioController = Knit.GetController("AudioController")
	Preload()

	Knit.GetService("HorseService").Whistle:Connect(function(Character: Model, Index: number)
		if typeof(Character) == "Instance" and Character:IsA("Model") and typeof(Index) == "number" then
			PlayWhistle(Character, Index)
		end
	end)
end

return HorseWhistleController
