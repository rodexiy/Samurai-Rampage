return {
	Name = "set-horse-coat",
	Aliases = { "sethorsecoat", "set-horse-texture" },
	Description = "Sets the player's saved horse coat. A summoned horse changes right away.",
	Group = "Admin",

	Args = {
		{
			Type = "horseCoat",
			Name = "coat",
			Description = "Horse coat. Default uses the look of the horse level.",
		},
		{
			Type = "players",
			Name = "players",
			Description = "Players to update. Defaults to you.",
			Optional = true,
		},
	},
}
