local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WaveFunction = require(ReplicatedStorage.Shared.WaveFunction)

local Water = {}
local MAX_WAVE_HEIGHT = 16
local OceanRestY: number?

local TerrainParams = RaycastParams.new()
TerrainParams.FilterType = Enum.RaycastFilterType.Include
TerrainParams.FilterDescendantsInstances = { workspace.Terrain }

function Water.BlocksActions(Character: Model?): boolean
	if not Character then
		return false
	end
	if Character:GetAttribute("InWater") == true then
		return true
	end
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	return Humanoid ~= nil and Humanoid:GetState() == Enum.HumanoidStateType.Swimming
end

function Water.GetSurfaceY(Position: Vector3, Params: RaycastParams, Depth: number): number?
	local Hit = workspace:Raycast(Position + Vector3.yAxis * 8, -Vector3.yAxis * (8 + math.max(Depth, 4)), Params)
	local Surface = if Hit and Hit.Material == Enum.Material.Water then Hit.Position.Y else nil
	if Surface and Surface <= Position.Y + 2 then
		return if Surface >= Position.Y - Depth then Surface else nil
	end

	-- Rays starting inside Terrain water do not hit its surface.
	local Cell = Vector3.new(math.floor(Position.X / 4), math.floor(Position.Y / 4), math.floor(Position.Z / 4)) * 4
	local Region = Region3.new(Cell, Cell + Vector3.one * 4)
	local Occupancy = workspace.Terrain:ReadVoxelChannels(Region, 4, { "LiquidOccupancy" }).LiquidOccupancy[1][1][1]
	local CellSurface = Cell.Y + Occupancy * 4
	if Occupancy <= 0 or Position.Y >= CellSurface then
		return nil
	end
	if Surface then
		return Surface
	end
	local FromAbove = workspace:Raycast(Position + Vector3.yAxis * 96, -Vector3.yAxis * 96, TerrainParams)
	return if FromAbove and FromAbove.Material == Enum.Material.Water then FromAbove.Position.Y else CellSurface
end

function Water.GetWaveSurfaceY(Position: Vector3, Depth: number, Ground: RaycastResult?): number?
	local RestY = OceanRestY
	if RestY == nil then
		local Ocean = ReplicatedFirst:FindFirstChild("Ocean")
		local Tiles = Ocean and Ocean:FindFirstChild("Tiles")
		local Surface = Tiles and Tiles:FindFirstChildWhichIsA("BasePart")
		if not Ocean or not Ocean:IsA("Model") or not Surface then
			return nil
		end
		RestY = WaveFunction.OceanPivotY + Surface.Position.Y - Ocean:GetPivot().Position.Y
		OceanRestY = RestY
	end

	local MinimumY = Position.Y - Depth
	-- Solid ground and bridge decks above the normal sea level remain traversable through crests.
	if MinimumY > RestY + MAX_WAVE_HEIGHT or (Ground and Ground.Position.Y >= RestY) then
		return nil
	end

	local Sample = Vector3.new(Position.X, RestY, Position.Z)
	local SurfaceY = RestY + WaveFunction:GetDisplacement(Sample, workspace:GetServerTimeNow()).Y
	return if SurfaceY >= MinimumY and (not Ground or SurfaceY > Ground.Position.Y) then SurfaceY else nil
end

function Water.GetWaveContactY(Position: Vector3, Params: RaycastParams, Depth: number, GroundDepth: number): number?
	local SurfaceY = Water.GetWaveSurfaceY(Position, Depth, nil)
	if SurfaceY == nil then
		return nil
	end

	local Ground = workspace:Raycast(Position + Vector3.yAxis * 0.5, -Vector3.yAxis * (GroundDepth + 0.5), Params)
	local RestY = OceanRestY or SurfaceY
	if Ground and Ground.Material ~= Enum.Material.Water and Ground.Position.Y >= math.min(RestY, SurfaceY) then
		return nil
	end

	-- Terrain water can overlap the procedural sea level, including when the probe starts submerged.
	return if Water.GetSurfaceY(Position, TerrainParams, Depth) then nil else SurfaceY
end

return Water
