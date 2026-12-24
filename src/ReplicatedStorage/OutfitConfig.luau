--!strict
-- Dyes for villagers' clothes, so no two commoners in a street look alike.
-- The server only stores a seed on the NPC; every client turns it into the same colours.

local OutfitConfig = {}

OutfitConfig.SeedAttribute = "OutfitSeed"

-- Small dark cloth keeps its colour: belts, collars and trims stay dark and frame the dyed cloth.
-- A dark piece as large as the garment itself (a black coat, black trousers) is dyed like the rest.
OutfitConfig.TrimLuminance = 0.18
OutfitConfig.TrimShare = 0.3

-- Colours a village dyer of the period could make: indigo, tannin, chestnut, ash, moss, safflower.
OutfitConfig.Dyes = {
	Color3.fromRGB(38, 52, 84), -- deep indigo
	Color3.fromRGB(52, 86, 120), -- hanada blue
	Color3.fromRGB(72, 118, 140), -- asagi pale blue
	Color3.fromRGB(110, 78, 52), -- tea brown
	Color3.fromRGB(150, 88, 56), -- persimmon tannin
	Color3.fromRGB(92, 58, 44), -- chestnut
	Color3.fromRGB(120, 118, 112), -- ash grey
	Color3.fromRGB(110, 112, 86), -- rikyu grey-green
	Color3.fromRGB(104, 122, 64), -- sprout green
	Color3.fromRGB(82, 94, 58), -- moss
	Color3.fromRGB(186, 150, 80), -- ochre
	Color3.fromRGB(214, 200, 172), -- undyed hemp
	Color3.fromRGB(176, 150, 118), -- pale brown
	Color3.fromRGB(128, 50, 50), -- sappanwood red
	Color3.fromRGB(100, 46, 52), -- shrimp maroon
	Color3.fromRGB(132, 112, 150), -- wisteria
	Color3.fromRGB(166, 80, 56), -- rust
}

-- Weighted: most heads are black, some brown, the old ones grey or white.
OutfitConfig.HairColors = {
	{ Color = Color3.fromRGB(20, 18, 18), Weight = 8 },
	{ Color = Color3.fromRGB(48, 32, 24), Weight = 3 },
	{ Color = Color3.fromRGB(70, 46, 30), Weight = 1 },
	{ Color = Color3.fromRGB(128, 124, 120), Weight = 2 },
	{ Color = Color3.fromRGB(205, 200, 192), Weight = 1 },
}

-- Bright enough to be told apart from a few steps away, since the iris is small.
OutfitConfig.EyeColors = {
	Color3.fromRGB(116, 86, 17), -- brown
	Color3.fromRGB(173, 132, 66), -- honey
	Color3.fromRGB(171, 148, 58), -- gold
	Color3.fromRGB(171, 72, 47), -- rust
	Color3.fromRGB(171, 100, 100), -- faded red
	Color3.fromRGB(131, 171, 93), -- green
	Color3.fromRGB(92, 171, 142), -- jade
	Color3.fromRGB(42, 143, 171), -- blue
	Color3.fromRGB(96, 112, 176), -- indigo
	Color3.fromRGB(171, 146, 168), -- lilac
	Color3.fromRGB(150, 154, 160), -- grey
}

-- Each slot shuffles the dyes its own way, so the shirt and the trousers rarely match.
local SlotOffsets: { [string]: number } = {
	Torso = 1,
	Legs = 2,
	Head = 3,
	Waist = 4,
	Back = 5,
}

local function GetLuminance(Color: Color3): number
	return 0.299 * Color.R + 0.587 * Color.G + 0.114 * Color.B
end

local function CanDye(Part: Instance): boolean
	if not Part:IsA("BasePart") or Part.Material ~= Enum.Material.Fabric or Part.Transparency >= 1 then
		return false
	end

	if Part:IsA("MeshPart") and Part.TextureID ~= "" then
		return false
	end

	return Part:FindFirstChildWhichIsA("SurfaceAppearance") == nil
end

local function GetVolume(Part: BasePart): number
	return Part.Size.X * Part.Size.Y * Part.Size.Z
end

-- The cloth colours of a garment worth dyeing, in a fixed order so every client dyes them alike.
local function GetClothColors(Garment: Instance): { string }
	local Volumes: { [string]: number } = {}
	local Shades: { [string]: Color3 } = {}
	local Largest = 0
	for _, Part in Garment:GetDescendants() do
		if not CanDye(Part) then
			continue
		end

		local Color = (Part :: BasePart).Color
		local Hex = Color:ToHex()
		Volumes[Hex] = (Volumes[Hex] or 0) + GetVolume(Part :: BasePart)
		Shades[Hex] = Color
		Largest = math.max(Largest, Volumes[Hex])
	end

	local Colors: { string } = {}
	for Hex, Volume in Volumes do
		local IsTrim = GetLuminance(Shades[Hex]) <= OutfitConfig.TrimLuminance and Volume < Largest * OutfitConfig.TrimShare
		if not IsTrim then
			table.insert(Colors, Hex)
		end
	end

	table.sort(Colors)
	return Colors
end

local function ShuffleDyes(Seed: number, Slot: string): { Color3 }
	local Dyes = table.clone(OutfitConfig.Dyes)
	local Picker = Random.new(Seed * 16 + (SlotOffsets[Slot] or 0))
	for Index = #Dyes, 2, -1 do
		local Other = Picker:NextInteger(1, Index)
		Dyes[Index], Dyes[Other] = Dyes[Other], Dyes[Index]
	end

	return Dyes
end

-- Maps each cloth colour of the garment (as hex) to the dye this NPC wears instead.
function OutfitConfig.GetDyeMap(Garment: Instance, Seed: number, Slot: string): { [string]: Color3 }
	local Dyes = ShuffleDyes(Seed, Slot)
	local Map: { [string]: Color3 } = {}
	for Index, Hex in GetClothColors(Garment) do
		Map[Hex] = Dyes[(Index - 1) % #Dyes + 1]
	end

	return Map
end

function OutfitConfig.Dye(Clone: Instance, Map: { [string]: Color3 })
	local Parts = Clone:GetDescendants()
	table.insert(Parts, Clone)

	for _, Part in Parts do
		if CanDye(Part) then
			local Dye = Map[(Part :: BasePart).Color:ToHex()]
			if Dye then
				(Part :: BasePart).Color = Dye
			end
		end
	end
end

function OutfitConfig.PickHairColor(Picker: Random): Color3
	local Total = 0
	for _, Entry in OutfitConfig.HairColors do
		Total += Entry.Weight
	end

	local Roll = Picker:NextNumber(0, Total)
	for _, Entry in OutfitConfig.HairColors do
		Roll -= Entry.Weight
		if Roll <= 0 then
			return Entry.Color
		end
	end

	return OutfitConfig.HairColors[1].Color
end

function OutfitConfig.PickEyeColor(Picker: Random): Color3
	return OutfitConfig.EyeColors[Picker:NextInteger(1, #OutfitConfig.EyeColors)]
end

return OutfitConfig
