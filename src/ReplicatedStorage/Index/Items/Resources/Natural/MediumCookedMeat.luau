return {
	Name = "Medium Cooked Meat",
	DisplayName = "Medium Cooked Meat",
	Class = "Usable",
	Type = "Food",
	Description = "A medium cut of cooked meat that restores 40 hunger.",
	MaxStack = 99,
	HungerRestore = 40,

	RecipeType = "FirePit",
	CookingTime = 20,
	CraftingRequirements = { ["Medium Raw Meat"] = 1 },
	UsesCookingPot = true,
}
