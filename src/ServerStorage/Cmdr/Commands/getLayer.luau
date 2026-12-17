return {
	Name = "get-layer",
	Aliases = { "getlayer" },
	Description = "Shows the Layer a player is in.",
	Group = "Admin",
	Args = {
		{
			Type = "player",
			Name = "player",
			Description = "Player to check.",
		},
	},
}
