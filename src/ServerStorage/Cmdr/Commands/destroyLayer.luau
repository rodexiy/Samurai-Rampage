return {
	Name = "destroy-layer",
	Aliases = { "destroylayer" },
	Description = "Closes a temporary Layer: players return to Layer 0 and its temporary objects are removed.",
	Group = "Admin",
	Args = {
		{
			Type = "integer",
			Name = "id",
			Description = "Layer ID. Layer 0 is permanent.",
		},
	},
}
