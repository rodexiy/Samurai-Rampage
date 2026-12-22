export type LootEntry = {
	Name: string,
	Amount: { number },
	Weight: number,
}

export type RegionConfig = {
	MaxActive: number,
	RespawnTime: number,
	LootPool: { LootEntry },
}

local Regions: { [string]: RegionConfig } = {
	MibuVillage = {
		MaxActive = 4,
		RespawnTime = 5 * 60,
		LootPool = {
			-- The pool totals 1000. A weight of 5 gives the mask a 0.5% chance per box.
			{ Name = "Tetsu", Weight = 125, Amount = { 1, 3 } },
			{ Name = "Cloth", Weight = 175, Amount = { 1, 1 } },
			{ Name = "StrongRope", Weight = 100, Amount = { 1, 1 } },
			{ Name = "PlantFiber", Weight = 150, Amount = { 1, 2 } },
			{ Name = "RicePaper", Weight = 75, Amount = { 1, 2 } },

			-- More valuable trinkets have lower weights.
			{ Name = "BronzeEaring", Weight = 55, Amount = { 1, 1 } },
			{ Name = "MarbleTeaCup", Weight = 49, Amount = { 1, 1 } },
			{ Name = "OldTsuba", Weight = 43, Amount = { 1, 1 } },
			{ Name = "SilverRing", Weight = 38, Amount = { 1, 1 } },
			{ Name = "NobleFabric", Weight = 34, Amount = { 1, 1 } },
			{ Name = "SilverChalice", Weight = 30, Amount = { 1, 1 } },
			{ Name = "GoldRing", Weight = 26, Amount = { 1, 1 } },
			{ Name = "MarbleTeapot", Weight = 23, Amount = { 1, 1 } },
			{ Name = "SilverJar", Weight = 20, Amount = { 1, 1 } },
			{ Name = "GoldBell", Weight = 16, Amount = { 1, 1 } },
			{ Name = "GoldChalice", Weight = 14, Amount = { 1, 1 } },
			{ Name = "GoldJar", Weight = 12, Amount = { 1, 1 } },
			{ Name = "NobunagaTsuba", Weight = 10, Amount = { 1, 1 } },

			{ Name = "WhiteOniMask", Weight = 5, Amount = { 1, 1 } },
		},
	},
}

return {
	Regions = Regions,
	Tag = "ActiveRewardBox",
	StateAttribute = "RewardBoxState",
	OpeningTimeAttribute = "RewardBoxOpeningAt",
	OpenedTimeAttribute = "RewardBoxOpenedAt",
	OpenPlayerAnimation = "rbxassetid://115234150887411",
	OpenBoxAnimation = "rbxassetid://107113957835835",
	OpenedBoxAnimation = "rbxassetid://100753637231172",
	OpenSound = "rbxassetid://104264437349046",
	LootLoopSound = "rbxassetid://108712197272883",
	LidDelay = 0.15,
	OpeningDuration = 1.77,
	UnclaimedLifetime = 60,
	LootedLifetime = 15,
	OpeningDistance = 2,
	InteractionDistance = 8,
}
