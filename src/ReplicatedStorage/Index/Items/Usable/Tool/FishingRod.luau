return {
	Name = "FishingRod",
	Class = "Usable",
	Type = "Tool",

	DisplayName = "Fishing Rod",
	Description = "Cast it into water and wait for a bite.",

	MaxStack = 1,
	BlueprintRequired = true,
	RecipeType = "Crafting",
	CraftingRequirements = {
		{ { WoodLog = 2 } },
		{ { StrongRope = 5 } },
	},
}
