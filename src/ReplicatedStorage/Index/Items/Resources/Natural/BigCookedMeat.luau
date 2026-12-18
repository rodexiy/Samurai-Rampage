return {
	Name = "Big Cooked Meat",
	DisplayName = "Big Cooked Meat",
	Class = "Usable",
	Type = "Food",
	Description = "A large cut of cooked meat that restores 60 hunger.",
	MaxStack = 99,
	HungerRestore = 60,

	RecipeType = "FirePit",
	CookingTime = 30,
	CraftingRequirements = { ["Big Raw Meat"] = 1 },
	UsesCookingPot = true,
}
