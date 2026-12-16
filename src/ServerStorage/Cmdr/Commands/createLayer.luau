return {
	Name = "create-layer",
	Aliases = { "createlayer" },
	Description = "Creates a temporary Layer and shows its ID.",
	Group = "Admin",
	Args = {
		{
			Type = "string",
			Name = "name",
			Description = "Name of the Layer. Use quotes for more than one word.",
		},
	},
}
