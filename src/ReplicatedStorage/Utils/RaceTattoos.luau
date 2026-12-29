local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Races = require(ReplicatedStorage.Shared.Index.Races)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)

-- Tattoos a character was born with, apart from its race variant. Assets.RaceTattoos.<Race>.<Slot> holds
-- the designs of a part of the body, named by the BodyPart attribute of the slot. The RaceTattoos
-- attribute of the character lists the ones it has, as "Slot/Design" separated by commas.
local RaceTattoos = {}

RaceTattoos.Attribute = "RaceTattoos"

local function GetSlots(RaceName: any): Instance?
	local Tattoos = ReplicatedStorage.Assets:FindFirstChild("RaceTattoos")
	return if Tattoos and typeof(RaceName) == "string" then Tattoos:FindFirstChild(RaceName) else nil
end

-- Random tattoos for someone of the race: each part of the body may get one of its designs, or none.
function RaceTattoos.Roll(RaceName: string): string
	local Slots = GetSlots(RaceName)
	local Race = Races[RaceName]
	local Names: { string } = {}
	for SlotName, Chance in if Slots and Race and Race.Tattoos then Race.Tattoos else {} do
		local Slot = (Slots :: Instance):FindFirstChild(SlotName)
		local Designs = if Slot then Slot:GetChildren() else {}
		if #Designs > 0 and math.random() < Chance then
			table.insert(Names, SlotName .. "/" .. Designs[math.random(1, #Designs)].Name)
		end
	end

	table.sort(Names)
	return table.concat(Names, ",")
end

-- Decals to clone onto the body part, for the race and tattoos others see.
function RaceTattoos.GetDecals(Character: Model, BodyPart: string): { Decal }
	local Decals: { Decal } = {}
	local Slots = GetSlots(Appearance.GetAttribute(Character, "Race"))
	local Names = Appearance.GetAttribute(Character, RaceTattoos.Attribute)
	if not Slots or typeof(Names) ~= "string" then
		return Decals
	end

	for SlotName, DesignName in Names:gmatch("([^/,]+)/([^/,]+)") do
		local Slot = Slots:FindFirstChild(SlotName)
		local Design = Slot and Slot:GetAttribute("BodyPart") == BodyPart and Slot:FindFirstChild(DesignName)
		for _, Decal in if Design then Design:GetChildren() else {} do
			if Decal:IsA("Decal") then
				table.insert(Decals, Decal)
			end
		end
	end

	return Decals
end

return RaceTattoos
