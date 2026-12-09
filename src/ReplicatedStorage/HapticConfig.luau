--[[
	Every vibration the game plays, by name. HapticsController plays them on the player's gamepad.

	Keys is the waveform: { TimeInMilliseconds, Intensity } pairs, Intensity from 0 to 1.
	Every effect is Custom so the whole waveform can be scaled by distance or impact strength.
	Cooldown (seconds) keeps the same vibration from stacking during combos or bursts.
]]

export type Key = { number }

export type Preset = {
	Keys: { Key },
	Cooldown: number?,
}

local Presets: { [string]: Preset } = {
	-- Combat
	-- Taking a hit and blocking share the same strength; a parry is clearly stronger than both.
	HitTaken = { Keys = { { 0, 0.6 }, { 40, 0.55 }, { 150, 0 } }, Cooldown = 0.08 },
	RangedHitTaken = { Keys = { { 0, 0.6 }, { 130, 0 } }, Cooldown = 0.08 },
	HitDealt = { Keys = { { 0, 0.45 }, { 60, 0 } }, Cooldown = 0.05 },
	Block = { Keys = { { 0, 0.6 }, { 40, 0.55 }, { 150, 0 } }, Cooldown = 0.06 },
	BlockAttacker = { Keys = { { 0, 0.25 }, { 70, 0 } }, Cooldown = 0.06 },
	Parry = { Keys = { { 0, 1 }, { 70, 0.9 }, { 110, 0.4 }, { 150, 1 }, { 350, 0 } }, Cooldown = 0.1 },
	Deflected = { Keys = { { 0, 0.8 }, { 60, 0.2 }, { 100, 0.5 }, { 260, 0 } }, Cooldown = 0.1 },
	HeavyDeflect = { Keys = { { 0, 1 }, { 80, 0.8 }, { 320, 0 } }, Cooldown = 0.1 },
	PostureBroken = { Keys = { { 0, 1 }, { 150, 0.8 }, { 600, 0 } }, Cooldown = 0.3 },
	PostureBreakEnemy = { Keys = { { 0, 0.8 }, { 100, 0.5 }, { 350, 0 } }, Cooldown = 0.3 },
	Dodge = { Keys = { { 0, 0.35 }, { 80, 0 } }, Cooldown = 0.1 },
	IncomingHit = { Keys = { { 0, 0.4 }, { 50, 0 }, { 110, 0.4 }, { 160, 0 } }, Cooldown = 0.3 },

	-- Impacts
	FallImpact = { Keys = { { 0, 1 }, { 60, 0.8 }, { 260, 0 } }, Cooldown = 0.2 },
	RagdollImpact = { Keys = { { 0, 0.4 }, { 90, 0 } }, Cooldown = 0.15 },
	Ego = { Keys = { { 0, 0.2 }, { 400, 0.8 }, { 1200, 0.6 }, { 2900, 0 } }, Cooldown = 1 },
	Rumble = { Keys = { { 0, 0.8 }, { 150, 0.7 }, { 850, 0.5 }, { 1000, 0 } }, Cooldown = 0.5 },
	Explosion = { Keys = { { 0, 1 }, { 120, 0.8 }, { 600, 0 } }, Cooldown = 0.1 },
	Lightning = { Keys = { { 0, 0.9 }, { 100, 0.5 }, { 700, 0 } }, Cooldown = 0.2 },
	Death = { Keys = { { 0, 1 }, { 300, 0.7 }, { 1500, 0 } }, Cooldown = 2 },

	-- Ranged
	BowCharge = { Keys = { { 0, 0.05 }, { 1000, 0.3 } } },
	BowCharged = { Keys = { { 0, 0.6 }, { 50, 0 } }, Cooldown = 0.1 },
	ArrowRelease = { Keys = { { 0, 0.5 }, { 70, 0 } }, Cooldown = 0.1 },
	FirearmShot = { Keys = { { 0, 1 }, { 50, 0.9 }, { 250, 0 } }, Cooldown = 0.1 },
	WeaponReady = { Keys = { { 0, 0.4 }, { 40, 0 } }, Cooldown = 0.1 },

	-- World
	ToolImpact = { Keys = { { 0, 0.55 }, { 90, 0 } }, Cooldown = 0.08 },
	Mount = { Keys = { { 0, 0.4 }, { 120, 0 } }, Cooldown = 0.3 },
	Hoof = { Keys = { { 0, 0.12 }, { 40, 0 } }, Cooldown = 0.05 },

	-- Mental Realm
	RealmPlace = { Keys = { { 0, 0.4 }, { 40, 0 } }, Cooldown = 0.04 },
	RealmDelete = { Keys = { { 0, 0.6 }, { 80, 0 } }, Cooldown = 0.04 },
	RealmError = { Keys = { { 0, 0.5 }, { 50, 0 }, { 100, 0.5 }, { 150, 0 } }, Cooldown = 0.2 },
	RealmStep = { Keys = { { 0, 0.2 }, { 30, 0 } }, Cooldown = 0.03 },

	-- Interface
	UIHover = { Keys = { { 0, 0.15 }, { 25, 0 } }, Cooldown = 0.03 },
	UIClick = { Keys = { { 0, 0.4 }, { 40, 0 } }, Cooldown = 0.05 },
	Alert = { Keys = { { 0, 0.5 }, { 60, 0 }, { 120, 0.5 }, { 180, 0 } }, Cooldown = 0.3 },
	LevelUp = { Keys = { { 0, 0.6 }, { 60, 0 }, { 140, 0.6 }, { 200, 0 }, { 280, 0.9 }, { 450, 0 } }, Cooldown = 1 },
	BossAppear = { Keys = { { 0, 0.3 }, { 500, 0.8 }, { 1200, 0 } }, Cooldown = 2 },
	BossLifeLost = { Keys = { { 0, 1 }, { 200, 0.6 }, { 800, 0 } }, Cooldown = 0.5 },
}

return Presets
