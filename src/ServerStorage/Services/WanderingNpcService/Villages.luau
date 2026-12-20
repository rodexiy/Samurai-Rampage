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

export type Village = {
	-- How the villagers call their village when they talk.
	DisplayName: string,
	MaxNpcs: number,
	Mobs: { string },
	Config: string,
	Runner: string,
	Guards: VillageGuards?,
}

-- Each key is the name of a folder inside NPCPaths holding the areas the villagers walk on.
local Villages: { [string]: Village } = {
	MibuVillage = {
		DisplayName = "Mibu",
		MaxNpcs = 30,
		Mobs = { "KaisoraVillager" },
		Config = "KaisoraVillager",
		Runner = "Villager",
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
