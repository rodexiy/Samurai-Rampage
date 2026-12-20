return {
	Name = "reset-quest",
	Aliases = { "resetquest", "replayquest" },
	Description = "Makes a supported quest available again.",
	Group = "Admin",

	Args = {
		{
			Type = "quest",
			Name = "quest",
			Description = "Quest to reset.",
		},
		{
			Type = "players",
			Name = "players",
			Description = "Players to reset the quest for. Defaults to you.",
			Optional = true,
		},
	},
}
