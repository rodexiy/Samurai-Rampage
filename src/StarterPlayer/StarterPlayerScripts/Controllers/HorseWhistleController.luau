local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local AudioController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController)

-- Plays the whistle a player gives when calling their horse, shaped by where they stand:
-- a room gets a tight reverb, walls or cliffs under open sky echo back, an open field rings out wide.
local HorseWhistleController = Knit.CreateController({ Name = "HorseWhistleController" })

type EnvironmentName = "Indoor" | "Enclosed" | "Open"

local Settings = HorseConfig.Whistle
local EMPTY_SOUND = "rbxassetid://0"

local function GetRayParams(Character: Model): RaycastParams
	local Ignored: { Instance } = { Character }
	for _, Name in { "Entity", "Horses" } do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Ignored, Folder)
		end
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Ignored
	Params.IgnoreWater = true

	return Params
end

-- Checks for a roof above and walls around the position.
-- Returns the kind of place and the average distance to the walls that were hit.
local function ProbeEnvironment(Origin: Vector3, Params: RaycastParams): (EnvironmentName, number)
	local Roof = workspace:Raycast(Origin, Vector3.yAxis * Settings.RoofDistance, Params)

	local Hits = 0
	local TotalDistance = 0
	for Index = 1, Settings.WallRays do
		local Angle = Index / Settings.WallRays * math.pi * 2
		-- Tilted slightly up so flat ground right next to the player is not a wall.
		local Direction = Vector3.new(math.cos(Angle), 0.15, math.sin(Angle)).Unit * Settings.WallDistance
		local Result = workspace:Raycast(Origin, Direction, Params)
		if Result then
			Hits += 1
			TotalDistance += Result.Distance
		end
	end

	local AverageDistance = if Hits > 0 then TotalDistance / Hits else Settings.WallDistance
	local Enclosed = Hits / Settings.WallRays >= Settings.EnclosedRatio
	if Enclosed and Roof then
		return "Indoor", AverageDistance
	elseif Enclosed then
		return "Enclosed", AverageDistance
	end

	return "Open", AverageDistance
end

-- Reverb then echo, tuned for the place. Enclosed places echo later when the walls are farther.
local function GetEffects(Environment: EnvironmentName, WallDistance: number): { AudioController.Effect }
	local Preset = Settings.Environments[Environment]
	local Echo = table.clone(Preset.Echo) :: { [string]: any }
	if Echo.DelayTime == nil then
		Echo.DelayTime = math.clamp(WallDistance * Settings.EchoDelayPerStud, Settings.EchoDelayMinimum,
			Settings.EchoDelayMaximum)
	end

	return {
		{ ClassName = "AudioReverb", Properties = Preset.Reverb },
		{ ClassName = "AudioEcho", Properties = Echo },
	}
end

local function PlayWhistle(Character: Model, Index: number)
	local Asset = Settings.Sounds[Index]
	local Head = (Character:FindFirstChild("Head") :: BasePart?) or Character.PrimaryPart
	if not Asset or Asset == EMPTY_SOUND or not Head then
		return
	end

	local Environment, WallDistance = ProbeEnvironment(Head.Position, GetRayParams(Character))
	AudioController:Play3D(Asset, Head, {
		Volume = Settings.Volume,
		PlaybackSpeed = 1 + (math.random() * 2 - 1) * Settings.PitchVariation,
		Effects = GetEffects(Environment, WallDistance),
		Tail = Settings.Tail,
		MinDistance = Settings.MinDistance,
		MaxDistance = Settings.MaxDistance,
	})
end

function HorseWhistleController.KnitStart()
	Knit.GetService("HorseService").Whistle:Connect(function(Character: Model, Index: number)
		if typeof(Character) == "Instance" and Character:IsA("Model") and typeof(Index) == "number" then
			PlayWhistle(Character, Index)
		end
	end)
end

return HorseWhistleController
