local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local Animations = ReplicatedStorage.Assets.Animations.Misc.NpcRoutines

local Meditate = ReplicatedStorage.Assets.Animations.Misc.Meditate :: Animation
local Sitting = ReplicatedStorage.Assets.Animations.Emotes.Sitting
local Resting: Types.Sitting = { Start = Sitting.Start, Loop = Sitting.Loop, Duration = 1.17 }

local Definition: Types.Definition = {
	ModelNames = { "Yagyu" },
	MarkerFolder = "Yagyu",
	WalkSpeed = 10,
	CanRun = false,
	Animations = {
		Meditating = Meditate.AnimationId,
		Sleeping = Animations.Sleeping.AnimationId,
	},
	Stages = {
		{ Minute = 5 * 60, Activity = "Resting", Marker = "Resting", Sitting = Resting },
		{ Minute = 6 * 60, Activity = "Meditating", Marker = "Meditating" },
		{ Minute = 12 * 60, Activity = "Resting", Marker = "Resting", Sitting = Resting },
		{ Minute = 13 * 60, Activity = "Meditating", Marker = "Meditating" },
		{
			Minute = 22 * 60,
			Activity = "Sleeping",
			Marker = "Bed",
			LocalOffset = CFrame.new(0, 0, 4),
			SleepOffset = Vector3.new(0, 1.5, 0),
		},
	},
}

return Definition
