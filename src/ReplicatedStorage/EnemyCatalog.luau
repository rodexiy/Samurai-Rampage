-- Enemies that can be spawned by name (for example with the spawn-enemy command).
-- Model is the mob in ServerStorage.ServerAssets.Mobs; Runner and Config are AIService modules.
export type Enemy = {
	Model: string,
	Runner: string,
	Config: string,
	-- A yokai or someone corrupted.
	Yokai: boolean?,
}

local EnemyCatalog: { [string]: Enemy } = {
	Bandit = { Model = "Bandit", Runner = "Bandit", Config = "Bandit" },
	DrunkBandit = { Model = "Bandit", Runner = "Bandit", Config = "DrunkBandit" },
	Hanzo = { Model = "Hanzo", Runner = "Bandit", Config = "Hanzo" },
	Undead = { Model = "Undead", Runner = "Undead", Config = "Undead", Yokai = true },
	Yamarashi = { Model = "Yamarashi", Runner = "Yamarashi", Config = "Yamarashi", Yokai = true },
	Gashadokuro = { Model = "Gashadokuro", Runner = "Gashadokuro", Config = "Gashadokuro", Yokai = true },
	Dummy = { Model = "Dummy", Runner = "Dummy", Config = "Dummy" },
}

local Names = {}
for Name in EnemyCatalog do
	table.insert(Names, Name)
end
table.sort(Names)

return {
	Enemies = EnemyCatalog,
	Names = Names,
}
