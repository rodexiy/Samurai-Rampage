local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HungerConfig = require(ReplicatedStorage.Shared.HungerConfig)

return {
	Name = "set-hunger",
	Aliases = { "sethunger" },
	Description = "Sets a player's hunger.",
	Group = "Admin",
	Args = {
		{
			Type = "number",
			Name = "amount",
			Description = string.format("Whole-number hunger value from 0 to %d.", HungerConfig.MaxHunger),
		},
		{
			Type = "players",
			Name = "players",
			Description = "Players to update. Defaults to you.",
			Optional = true,
		},
	},
}
