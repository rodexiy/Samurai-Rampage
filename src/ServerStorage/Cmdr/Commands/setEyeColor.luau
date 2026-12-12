return {
	Name = "Set-Eye-Color",
	Description = "Sets and saves the color of one eye.",
	Group = "Admin",
	Args = {
		{
			Type = "player",
			Name = "player",
			Description = "Player whose eye color will change.",
		},
		{
			Type = "eyeSide",
			Name = "eye",
			Description = "Which eye to change: left or right.",
		},
		{
			Type = "color3",
			Name = "color",
			Description = "RGB color, such as 0,100,255.",
		},
	},
}
