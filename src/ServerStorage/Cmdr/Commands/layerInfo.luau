return {
	Name = "layer-info",
	Aliases = { "layerinfo" },
	Description = "Shows the players, entities and hidden shared NPCs of a Layer.",
	Group = "Admin",
	Args = {
		{
			Type = "integer",
			Name = "id",
			Description = "Layer ID.",
		},
	},
}
