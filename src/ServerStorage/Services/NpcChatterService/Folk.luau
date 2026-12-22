-- Who the villagers are: the trades they live from and the names of the people everybody in a
-- village knows. NpcChatterService rolls a trade and a family for each villager, and one set of
-- village figures per village, so the same names come back in every conversation.
export type Job = {
	-- "a carpenter": the trade itself.
	Title: string,
	-- "the temple roof": where the work is, as in "how is it at the temple roof?".
	Workplace: string,
	-- Only villagers of this gender take up the trade; nil for trades anyone works.
	Gender: string?,
}

export type Folk = {
	Jobs: { Job },
	GuardJob: Job,
	RoninJob: Job,
	Headmen: { string },
	Priests: { string },
	Doctors: { string },
	Magistrates: { string },
	Lenders: { string },
}

local Folk: Folk = {
	Jobs = {
		{ Title = "rice farmer", Workplace = "the paddies" },
		{ Title = "carpenter", Workplace = "the temple roof", Gender = "Male" },
		{ Title = "fisherman", Workplace = "the river", Gender = "Male" },
		{ Title = "blacksmith", Workplace = "the forge", Gender = "Male" },
		{ Title = "tofu maker", Workplace = "the tofu shop" },
		{ Title = "silk farmer", Workplace = "the silkworm sheds" },
		{ Title = "sake brewer", Workplace = "the brewery", Gender = "Male" },
		{ Title = "charcoal burner", Workplace = "the kilns up the hill", Gender = "Male" },
		{ Title = "peddler", Workplace = "the market road" },
		{ Title = "cooper", Workplace = "the barrel shop", Gender = "Male" },
		{ Title = "sandal maker", Workplace = "the straw workshop" },
		{ Title = "ferryman", Workplace = "the crossing", Gender = "Male" },
		{ Title = "porter", Workplace = "the highway", Gender = "Male" },
		{ Title = "woodcutter", Workplace = "the cedar grove", Gender = "Male" },
		{ Title = "potter", Workplace = "the kiln" },
		{ Title = "umbrella maker", Workplace = "the paper shop" },
		{ Title = "lantern maker", Workplace = "the paper shop" },
		{ Title = "cook", Workplace = "the teahouse kitchen" },
		{ Title = "weaver", Workplace = "the loom house", Gender = "Female" },
		{ Title = "seamstress", Workplace = "the sewing room", Gender = "Female" },
		{ Title = "teahouse maid", Workplace = "the teahouse", Gender = "Female" },
		{ Title = "herb seller", Workplace = "the herb stall", Gender = "Female" },
	},

	GuardJob = { Title = "guard", Workplace = "the guard post" },
	RoninJob = { Title = "ronin", Workplace = "the highway" },

	-- The village headman (nanushi), always from the richest family.
	Headmen = { "Gonzaemon", "Tokuemon", "Jinbei", "Kyūbei", "Sōbei", "Rokuemon" },
	-- The priest of the village temple.
	Priests = { "Eishō", "Jōkei", "Kaiun", "Sōtetsu", "Ryōnen" },
	-- The village doctor, who brews herbal medicine and burns moxa.
	Doctors = { "Ryōan", "Sōhaku", "Junsai", "Gensai" },
	-- The magistrate (daikan) who collects the rice tax for the lord.
	Magistrates = { "Arimori", "Kageyama", "Shinonome", "Hosokura" },
	-- The moneylender and pawnbroker half the village owes money to.
	Lenders = { "Ebisuya", "Kanaya", "Daikokuya", "Masuya" },
}

return Folk
