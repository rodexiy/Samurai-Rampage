export type Offer = { Name: string, Price: number }
-- Name is also the name of the tab in StarterGui.ClothingShop.
export type Category = { Name: string, Slots: { string } }
export type State = {
	Tetsu: number,
	-- What the shop sells, at the price this player pays.
	Offers: { Offer },
	-- Clothes the player has, sold here or not.
	Owned: { [string]: boolean },
	-- What the player has on in each slot, the default clothes included.
	Worn: { [string]: string },
	-- The player's default clothes by slot.
	Defaults: { [string]: string },
}

-- Clothing shops are folders in the Workspace with the ClothingShop tag. Their Shop attribute names one
-- of the Shops below, and they hold two parts: CharacterCFrame, where the customer stands, and Camera.
local ClothingShopConfig = {}

ClothingShopConfig.Tag = "ClothingShop"
ClothingShopConfig.ShopAttribute = "Shop"

ClothingShopConfig.Categories = {
	{ Name = "Shirts", Slots = { "Torso" } },
	{ Name = "Pants", Slots = { "Legs" } },
	{ Name = "Hats", Slots = { "Head" } },
	{ Name = "Extras", Slots = { "Face", "Eyes", "Back", "Waist" } },
} :: { Category }

-- What everyone has for free, worn when nothing else is. A race may have its own (DefaultClothes in Index/Races).
ClothingShopConfig.Defaults = {
	Torso = "VillagerShirt",
	Legs = "VillagerPants",
} :: { [string]: string }

-- Items with the same Variant.Group share one place in the shop, with their colors to pick from.
ClothingShopConfig.Shops = {
	MibuVillage = {
		{ Name = "NobleShirt", Price = 220 },
		{ Name = "Haori", Price = 350 },
		{ Name = "AmberHaori", Price = 350 },
		{ Name = "CrimsonHaori", Price = 350 },
		{ Name = "BlackHaori", Price = 350 },
		{ Name = "WhiteHaori", Price = 350 },
		{ Name = "WineHaori", Price = 350 },
		{ Name = "NavyHaori", Price = 350 },
		{ Name = "ForestHaori", Price = 350 },
		{ Name = "BrownHaori", Price = 350 },
		{ Name = "RoseHaori", Price = 350 },
		{ Name = "SnowHaori", Price = 350 },
		{ Name = "MidnightHaori", Price = 350 },
		{ Name = "OchreHaori", Price = 350 },
		{ Name = "PoppyHaori", Price = 500 },
		{ Name = "SpringHaori", Price = 500 },
		{ Name = "GreatWaveHaori", Price = 500 },
		{ Name = "NightBlossomHaori", Price = 500 },
		{ Name = "ScriptureHaori", Price = 500 },
		{ Name = "OceanHaori", Price = 500 },
		{ Name = "PeonyHaori", Price = 500 },
		{ Name = "DragonHaori", Price = 600 },
		{ Name = "HeavenHaori", Price = 600 },
		{ Name = "SplitHaori", Price = 600 },
		{ Name = "NoblePants", Price = 180 },
		{ Name = "BlackPants", Price = 180 },
		{ Name = "WhitePants", Price = 180 },
		{ Name = "NavyPants", Price = 180 },
		{ Name = "WinePants", Price = 180 },
		{ Name = "ForestPants", Price = 180 },
		{ Name = "BrownPants", Price = 180 },
		{ Name = "StrawHat", Price = 80 },
		{ Name = "RustScarf", Price = 150 },
		{ Name = "CrimsonScarf", Price = 150 },
		{ Name = "NavyScarf", Price = 150 },
		{ Name = "ForestScarf", Price = 150 },
		{ Name = "BlackScarf", Price = 150 },
		{ Name = "KhakiRaggedScarf", Price = 150 },
		{ Name = "IvoryRaggedScarf", Price = 150 },
		{ Name = "WineRaggedScarf", Price = 150 },
		{ Name = "OchreRaggedScarf", Price = 150 },
		{ Name = "SlateRaggedScarf", Price = 150 },
	},
} :: { [string]: { Offer } }

-- Shirts always come off; the default pants never do.
function ClothingShopConfig.CanTakeOff(Defaults: { [string]: string }, Slot: string, ItemName: string): boolean
	return Slot == "Torso" or Defaults[Slot] ~= ItemName
end

function ClothingShopConfig.IsClothing(Slot: any): boolean
	for _, Category in ClothingShopConfig.Categories do
		if table.find(Category.Slots, Slot) then
			return true
		end
	end

	return false
end

return ClothingShopConfig
