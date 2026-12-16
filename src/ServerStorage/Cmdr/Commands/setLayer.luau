return {
	Name = "set-layer",
	Aliases = { "setlayer" },
	Description = "Moves a player to an existing Layer. ID 0 returns the player to the public world.",
	Group = "Admin",
	Args = {
		{
			Type = "player",
			Name = "player",
			Description = "Player to move.",
		},
		{
			Type = "integer",
			Name = "id",
			Description = "Layer ID. 0 is the public world.",
		},
	},
}
