local SoundService = game:GetService("SoundService")
local SoundTemplates = SoundService.SoundServicePackage.Misc.Fishing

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

export type SoundName = "Cast" | "Splash" | "Reel" | "Bad" | "ShakePop" | "Catch"

-- Cast: the rod is thrown. Splash: the bobber lands. Reel: loops while holding in the minigame.
-- ShakePop: a fish bites. Catch: the catch is confirmed. Bad: the catch fails.
local Sounds: { read [SoundName]: string } = {
	Cast = SoundTemplates.FishingCast.SoundId,
	Splash = SoundTemplates.FishingSplash.SoundId,
	Reel = SoundTemplates.FishingReel.SoundId,
	Bad = SoundTemplates.FishingFailed.SoundId,
	ShakePop = SoundTemplates.FishingShakePop.SoundId,
	Catch = SoundTemplates.FishingCatch.SoundId,
}
FishingConfig.Sounds = Sounds

FishingConfig.ToolName = "FishingRod"
FishingConfig.CatchDisplayTime = 1.2
-- The visible rod part holds the attachment where the line leaves the rod.
FishingConfig.RodPartName = "Main"
FishingConfig.LineAttachmentName = "End"
-- The visible rod part's resting transform relative to the Right Arm.
FishingConfig.RodGrip = CFrame.new(-0.160919189, -0.971358061, 0) * CFrame.Angles(math.rad(90), 0, math.rad(90))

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
}

-- A reel ends if the client doesn't submit its inputs within this time.
FishingConfig.MinigameTimeout = 90

FishingConfig.Fish = {
	{ Name = "CommonCarp", Difficulty = 15, Motion = "Mixed", Weight = 18 },
	{ Name = "BloodfinTetra", Difficulty = 25, Motion = "Dart", Weight = 13 },
	{ Name = "RedSnapper", Difficulty = 38, Motion = "Smooth", Weight = 12 },
	{ Name = "GoldSeverum", Difficulty = 35, Motion = "Smooth", Weight = 10 },
	{ Name = "Knifejaw", Difficulty = 70, Motion = "Mixed", Weight = 10 },
	{ Name = "Salmon", Difficulty = 40, Motion = "Mixed", Weight = 8 },
	{ Name = "SailfinTang", Difficulty = 45, Motion = "Floater", Weight = 6 },
	{ Name = "RedParrotfish", Difficulty = 55, Motion = "Mixed", Weight = 5 },
	{ Name = "OrangeAndWhiteKoi", Difficulty = 70, Motion = "Smooth", Weight = 5 },
	{ Name = "Damselfish", Difficulty = 30, Motion = "Mixed", Weight = 4 },
	{ Name = "Barramundi", Difficulty = 65, Motion = "Dart", Weight = 3 },
	{ Name = "Sheephead", Difficulty = 60, Motion = "Sinker", Weight = 3 },
	{ Name = "RedAndWhiteKoi", Difficulty = 60, Motion = "Smooth", Weight = 2 },
	{ Name = "Swordfish", Difficulty = 95, Motion = "Dart", Weight = 1 },
} :: { Fish }

function FishingConfig.GetFish(Name: string): Fish?
	for _, Fish in FishingConfig.Fish do
		if Fish.Name == Name then
			return Fish
		end
	end

	return nil
end

return FishingConfig
