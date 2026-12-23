return {
	Name = "tp-npc",
	Aliases = { "tpnpc" },
	Description = "Teleport to the nearest matching NPC in your layer.",
	Group = "Admin",
	Args = {
		{
			Type = "npcName",
			Name = "npc",
			Description = "NPC name or part of its name.",
		},
	},
}
