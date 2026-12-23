local SoundService = game:GetService("SoundService")
local Sounds = SoundService.SoundServicePackage.Lightning.Thunder

local LightningConfig = {
	Storm = {
		MinimumInterval = 14,
		MaximumInterval = 24,
		MinimumRadius = 700,
		MaximumRadius = 1100,
	},

	Bolt = {
		Color = Color3.new(1, 1, 1),
		MinimumHeight = 450,
		MaximumHeight = 650,
		CloudOffset = 65,
		Segments = 40,
		Thickness = 2.5,
		JitterRadius = 18,
		Lifetime = 0.05,
		BranchCount = 2,
		BranchSegments = 12,
		BranchLength = 110,
	},

	Flash = {
		CloudColor = Color3.new(1, 1, 1),
		Brightness = 0.22,
		HoldTime = 0.045,
		FadeTime = 0.3,
	},

	Thunder = {
		SoundIds = {
			Sounds.Thunder01.SoundId,
			Sounds.Thunder02.SoundId,
			Sounds.Thunder03.SoundId,
			Sounds.Thunder04.SoundId,
			Sounds.Thunder05.SoundId,
		},
		-- Standard Roblox scale and the speed of sound in air at roughly 20 degrees C.
		MetersPerStud = 0.28,
		SpeedOfSound = 343,
		MaximumVolume = 1.4,
		ReferenceDistance = 150,
		MaximumDistance = 5000,
		MaximumLifetime = 45,
	},
}

return LightningConfig
