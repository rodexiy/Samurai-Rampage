local TerrainGroundPatch = {}

local Terrain = workspace.Terrain
local RESOLUTION = 4
local CELL_SIZE = Vector3.one * RESOLUTION
local GROUND_SLOT = 14
local SAMPLE_OFFSETS = { -0.42, 0, 0.42 }
local PROBE_RISE = Vector3.yAxis * 1.25
local PROBE_DELTA = -Vector3.yAxis * 3.75
local CHANNELS = { "SolidMaterialIndex", "SolidOccupancy" }

type Patch = { OriginalSlot: number, Occupancy: number, Count: number }
local Painted: { [Vector3]: Patch } = {}

local function GetRegion(Cell: Vector3): Region3
	local Minimum = Cell * RESOLUTION
	return Region3.new(Minimum, Minimum + CELL_SIZE)
end

local function ReadCell(Region: Region3): (number, number)
	local Voxels = Terrain:ReadVoxelChannels(Region, RESOLUTION, CHANNELS)
	return Voxels.SolidMaterialIndex[1][1][1], Voxels.SolidOccupancy[1][1][1]
end

local function WriteMaterial(Region: Region3, Slot: number)
	Terrain:WriteVoxelChannels(Region, RESOLUTION, { SolidMaterialIndex = { { { Slot } } } })
end

local function Claim(Cell: Vector3, Claims: { [Vector3]: Patch }): boolean
	if Claims[Cell] then
		return true
	end

	local Region = GetRegion(Cell)
	local Slot, Occupancy = ReadCell(Region)
	local Patch = Painted[Cell]
	if Patch and Slot == GROUND_SLOT and Occupancy == Patch.Occupancy then
		Patch.Count += 1
	else
		local Material = Terrain:GetMaterialSlot(Slot)
		if Occupancy <= 0 or (Material ~= Enum.Material.Grass and Material ~= Enum.Material.LeafyGrass) then
			return false
		end

		WriteMaterial(Region, GROUND_SLOT)
		Patch = { OriginalSlot = Slot, Occupancy = Occupancy, Count = 1 }
		Painted[Cell] = Patch
	end

	Claims[Cell] = Patch
	return true
end

-- Paints the exposed grass beneath a footprint and returns its cleanup.
function TerrainGroundPatch.Apply(Footprint: BasePart, Params: RaycastParams): () -> ()
	local Claims: { [Vector3]: Patch } = {}
	local Size = Footprint.Size
	for _, X in SAMPLE_OFFSETS do
		for _, Z in SAMPLE_OFFSETS do
			local Point = Footprint.CFrame:PointToWorldSpace(Vector3.new(Size.X * X, Size.Y * 0.5, Size.Z * Z))
			local Hit = workspace:Raycast(Point + PROBE_RISE, PROBE_DELTA, Params)
			if not Hit or Hit.Instance ~= Terrain then
				continue
			end

			local Material = Hit.Material
			if Material ~= Enum.Material.Grass and Material ~= Enum.Material.LeafyGrass and Material ~= Enum.Material.Ground then
				continue
			end

			if not Claim(Terrain:WorldToCellPreferSolid(Hit.Position), Claims) then
				-- Smooth terrain can put the surface above the solid cell that supplies its material.
				Claim(Terrain:WorldToCellPreferSolid(Hit.Position - Hit.Normal * (RESOLUTION * 0.5)), Claims)
			end
		end
	end

	return function()
		for Cell, Patch in Claims do
			Patch.Count -= 1
			if Patch.Count > 0 or Painted[Cell] ~= Patch then
				continue
			end

			Painted[Cell] = nil
			local Region = GetRegion(Cell)
			local Slot, Occupancy = ReadCell(Region)
			if Slot == GROUND_SLOT and Occupancy == Patch.Occupancy then
				WriteMaterial(Region, Patch.OriginalSlot)
			end
		end
		table.clear(Claims)
	end
end

return TerrainGroundPatch
