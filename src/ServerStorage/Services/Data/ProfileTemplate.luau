local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryConfig = require(ReplicatedStorage.Shared.InventoryConfig)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local ClothCutConfig = require(ReplicatedStorage.Shared.ClothCutConfig)
local HungerConfig = require(ReplicatedStorage.Shared.HungerConfig)

return {
	FreePoints = 0,
	SkillPoints = {},
	SkillTreeVersion = 0,
	SwordStyle = "Beginner",
	FightingStyle = "",
	UnlockedNodes = {},
	RetiredSkillNodes = {},

	OtherSkills = {},

	Stats = {},
	StatProgressionVersion = 0,
	LegacySkillPointCredits = 0,
	Tetsu = 0,
	Wisdom = 0,
	KillStreak = 0,
	Hunger = HungerConfig.FullHunger,
	WellFed = false,

	Gamepass = {},

	Prison = {
		Labor = {
			AmountToCollect = 0,
			Collected = 0,
		},

		PrisonTime = 0,
	},

	Equipped = {
		Weapon = nil,
		LeftWeapon = nil,
		Bow = nil,
		Head = nil,
		Face = nil,
		Torso = nil,
		Legs = nil,
		Back = nil,
		Waist = nil,
		Prosthetic = nil,
	},

	Story = {},
	IntroCutsceneCompleted = false,
	CompletedTriggers = {},

	RaceVariant = 1,
	EgoId = "",

	Bounty = 0,
	Reputation = 0,

	UnlockedRugs = {},
	SpawnRug = "",

	NPCs = {},

	UnlockedBlueprints = {},
	Quest = {},
	Hotbar = {},
	Inventory = {},
	Backpack = {
		Version = 0,
		Tier = InventoryConfig.DefaultBackpackTier,
		Columns = InventoryConfig.Columns,
		Rows = InventoryConfig.Rows,
		Revision = 0,
		Positions = {},
	},

	HorseTier = HorseConfig.DefaultTier,

	SelectedStance = nil,
	Stances = {
	
	},

	MobileControlPositions = {},

	Settings = {
		Shadows = true,
		LowGraphics = false,
		AnimationsInfluence = true,
		CameraShake = true,
		Vibration = true,
		CameraTilt = true,
		Waves = true,
		FovEffects = true,
		ScreenParticles = true,
		FollowCamera = true,
		LagCompensation = true,
		BloodFX = true,
		Birds = true,
		ClothCut = if ClothCutConfig.Enabled then true else nil,
		SmartBone = true,

		Ambience = true,
		OST = true,
	},

	Realm = {
		RemovedRocks = {},
		RemovedTrees = {},
		PlacedObjects = {},
		TemplateStructures = {},
		Spawn = {},
		Storage = {},
		PendingResourceRefunds = {},
	},
}
