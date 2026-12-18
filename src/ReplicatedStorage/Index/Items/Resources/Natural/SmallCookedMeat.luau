return {
	Name = "Small Cooked Meat",
	DisplayName = "Small Cooked Meat",
	Class = "Usable",
	Type = "Food",
	Description = "A small cut of cooked meat that restores 25 hunger.",
	MaxStack = 99,
	HungerRestore = 25,

	RecipeType = "FirePit",
	CookingTime = 10,
	CraftingRequirements = { ["Small Raw Meat"] = 1 },
	UsesCookingPot = true,
}
