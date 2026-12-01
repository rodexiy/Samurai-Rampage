return {
	Name = "set-weather",
	Aliases = { "setweather" },
	Description = "Sets the weather for this server until automatic weather is restored.",
	Group = "Admin",

	Args = {
		{
			Type = "string",
			Name = "weather",
			Description = "clear, rain, snow, or auto.",
		},
	},
}
