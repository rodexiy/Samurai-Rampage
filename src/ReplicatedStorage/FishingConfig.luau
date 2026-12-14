-- Tuning for the fishing rod: casting, bites and the reeling minigame.
-- The minigame values follow Stardew Valley's bobber bar, converted from 60 fps frames to seconds
-- and from pixels to a 0-1 track.
local FishingConfig = {}

export type Motion = "Mixed" | "Dart" | "Smooth" | "Sinker" | "Floater"

export type Fish = {
	Name: string,
	-- 0-100: how often and how far the fish moves.
	Difficulty: number,
	Motion: Motion,
	-- Relative chance of this fish biting.
	Weight: number,
}

export type Phase = "Waiting" | "Bite" | "Reeling"

export type SoundName = "Cast" | "Splash" | "Reel" | "Bad" | "Perfect" | "ShakePop" | "ShakeClick" | "Catch"

-- Cast: the rod is thrown. Splash: the bobber lands. Reel: loops while holding in the minigame.
-- ShakePop: a fish bites. ShakeClick: the fish is hooked. Catch / Perfect / Bad: the minigame
-- ends caught / caught without the fish ever leaving the bar / escaped.
local Sounds: { read [SoundName]: string } = {
	Cast = "rbxassetid://119135010875996",
	Splash = "rbxassetid://9125703162",
	Reel = "rbxassetid://79404754846319",
	Bad = "rbxassetid://89595839127625",
	Perfect = "rbxassetid://124743961969068",
	ShakePop = "rbxassetid://114423989561011",
	ShakeClick = "rbxassetid://135202593848667",
	Catch = "rbxassetid://86740905540872",
}
FishingConfig.Sounds = Sounds

FishingConfig.ToolName = "FishingRod"
-- The rod mesh inside the tool. Its animations pose a joint of this name under the Right Arm,
-- and its "End" attachment is where the line leaves the rod.
FishingConfig.RodPartName = "StylizedFishingRod"
FishingConfig.LineAttachmentName = "End"
-- The rod joint's C0 relative to the Right Arm, taken from the rig the animations were made on.
FishingConfig.RodGrip = CFrame.new(-0.160919189, -0.971358061, -2.32939148) * CFrame.Angles(0, math.pi, 0)

FishingConfig.Cast = {
	MinDistance = 8,
	MaxDistance = 32,
	-- Seconds for the power meter to go from empty to full; it then falls back and repeats.
	ChargeTime = 1,
	-- How far below the rod tip the cast looks for water.
	WaterSearchDepth = 40,
	-- Seconds the cast animation takes before the bobber lands.
	LandDelay = 0.55,
}

FishingConfig.Bite = {
	MinWait = 4,
	MaxWait = 12,
	-- Seconds the player has to hook the fish after it bites.
	HookWindow = 1.2,
}

FishingConfig.Minigame = {
	-- Height of the green catch zone as a share of the track.
	BarSize = 0.26,
	-- Track lengths per second squared pushed up while holding and down while released.
	Lift = 1.6,
	Gravity = 1.6,
	-- Share of the speed kept when the bar bounces off the bottom.
	Bounce = 0.66,
	-- Progress starts here; 1 catches the fish and 0 loses it.
	StartProgress = 0.3,
	GainPerSecond = 0.12,
	LossPerSecond = 0.18,
	-- Size of the fish icon as a share of the track. The fish counts as inside the bar by its center.
	FishSize = 0.1,
}

-- The server refuses a catch reported faster than a perfect run allows, minus this margin.
FishingConfig.CatchTimeMargin = 0.75
-- The server drops a minigame the client never reports back on.
FishingConfig.MinigameTimeout = 90

FishingConfig.Fish = {
	{ Name = "Carp", Difficulty = 15, Motion = "Mixed", Weight = 30 },
	{ Name = "Sunfish", Difficulty = 30, Motion = "Mixed", Weight = 25 },
	{ Name = "Bream", Difficulty = 35, Motion = "Smooth", Weight = 20 },
	{ Name = "Catfish", Difficulty = 75, Motion = "Mixed", Weight = 10 },
	{ Name = "Eel", Difficulty = 70, Motion = "Smooth", Weight = 8 },
	{ Name = "Pufferfish", Difficulty = 80, Motion = "Floater", Weight = 4 },
	{ Name = "Octopus", Difficulty = 95, Motion = "Sinker", Weight = 3 },
} :: { Fish }

-- The fastest a fish can be caught: progress only fills while it stays inside the bar.
function FishingConfig.GetMinimumCatchTime(): number
	local Settings = FishingConfig.Minigame

	return (1 - Settings.StartProgress) / Settings.GainPerSecond
end

function FishingConfig.GetFish(Name: string): Fish?
	for _, Fish in FishingConfig.Fish do
		if Fish.Name == Name then
			return Fish
		end
	end

	return nil
end

return FishingConfig
