export type VillageGuards = {
	-- Folder inside the village's NPCPaths folder whose parts are the posts, facing where the guard looks.
	PostsFolder: string,
	-- Posts left without a guard, so the post guards keep moving to check on the empty ones.
	EmptyPosts: number,
	-- Guards that walk the streets instead of holding posts.
	Patrollers: number,
	Mobs: { string },
	Config: string,
	Runner: string,
}

-- Villagers and the like: they spawn anywhere on the streets.
export type Folk = {
	MaxNpcs: number,
	Mobs: { string },
	Config: string,
	Runner: string,
	-- Only men, instead of the usual mix.
	MenOnly: boolean?,
}

export type Village = {
	-- How the villagers call their village when they talk.
	DisplayName: string,
	Villagers: Folk,
	-- Masterless swordsmen, who take offence sword in hand (NpcRoninService).
	Ronins: Folk?,
	Guards: VillageGuards?,
}

-- Each key is the name of a folder inside NPCPaths holding the areas the villagers walk on.
local Villages: { [string]: Village } = {
	MibuVillage = {
		DisplayName = "Mibu",
		Villagers = {
			MaxNpcs = 24,
			Mobs = { "KaisoraVillager" },
			Config = "KaisoraVillager",
			Runner = "Villager",
		},
		Ronins = {
			MaxNpcs = 6,
			Mobs = { "KaisoraVillager" },
			Config = "VillageRonin",
			Runner = "Guard",
			MenOnly = true,
		},
		Guards = {
			PostsFolder = "GuardsPosts",
			EmptyPosts = 3,
			Patrollers = 5,
			Mobs = { "KaisoraVillager" },
			Config = "Guard",
			Runner = "Guard",
		},
	},
}

return Villages
