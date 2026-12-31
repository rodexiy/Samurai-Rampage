local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryConfig = require(ReplicatedStorage.Shared.InventoryConfig)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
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
	-- Goes bare-chested instead of wearing the default shirt when no other is equipped.
	Shirtless = false,
	-- For the races that go bare-chested by default: wears the default shirt anyway.
	WearsDefaultShirt = false,

	IntroCutsceneCompleted = false,
	FirstMission = {},
	SecondMission = {},
	ShipwreckCleanup = { Cleaned = {}, Completed = false },
	CompletedTriggers = {},

	RaceVariant = 1,
	EgoId = "",

	Bounty = 0,
	Reputation = 50,
	HasNpcReputation = true,

	UnlockedRugs = {},
	SpawnRug = "",

	NPCs = {},

	UnlockedBlueprints = {},
	Quest = {},
	MibuVillageUnlocked = false,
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
	HorseCoat = HorseConfig.DefaultCoat,

	SelectedStance = nil,
	Stances = {
	
	},

	MobileControlPositions = {},

	Settings = SettingsConfig.GetDefaults(),
	Keybinds = { Keyboard = {}, Gamepad = {} },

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
