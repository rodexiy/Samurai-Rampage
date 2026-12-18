local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local Visibility = require(ReplicatedStorage.Shared.Utils.Visibility)
local VisibilityScanner = require(ReplicatedStorage.Shared.Utils.VisibilityScanner)

-- Hides the detail decals (the wood grain and wear laid over houses and props, tens of thousands of copies) where
-- the camera cannot see them: off screen, behind terrain or buildings, or far away. They are grouped in cells of
-- the map, and a whole cell shows or hides at once. The player's "SurfaceDetail" setting hides them all.
-- Hiding uses LocalTransparencyModifier, so nothing is reparented and the authored Transparency is kept.
local DecalCullingController = Knit.CreateController({ Name = "DecalCullingController" })

local SETTING_KEY = "SurfaceDetail"
-- Textures of the detail decals
local DETAIL_TEXTURES: { [string]: true } = {
	["rbxassetid://15390000164"] = true,
}
local CELL_SIZE = 32
-- Added to a cell's bounds for the view test and for the rays, so an edge peeking out still counts
local CELL_MARGIN = 4
-- Past this distance the detail is too small to see
local MAX_DISTANCE = 400
local HIDE_DELAY = 1
local CELLS_PER_STEP = 24
-- Rays aim at points this far towards a cell's edges
local SAMPLE_SPREAD = 0.8

type Cell = { Min: Vector3, Max: Vector3, Decals: { Decal } }

local Player = Players.LocalPlayer
local Cells: { [Vector3]: Cell } = {}
local CellOf: { [Decal]: Cell } = {}
local Scanner: VisibilityScanner.Scanner<Cell>? = nil
local Enabled = true

local Params = RaycastParams.new()
Params.FilterType = Enum.RaycastFilterType.Exclude
Params.IgnoreWater = true

local function GetCenter(Cell: Cell): Vector3
	return (Cell.Min + Cell.Max) * 0.5
end

local function IsInside(Point: Vector3, Cell: Cell): boolean
	local Min = Cell.Min - Vector3.one * CELL_MARGIN
	local Max = Cell.Max + Vector3.one * CELL_MARGIN
	return Point.X >= Min.X and Point.Y >= Min.Y and Point.Z >= Min.Z
		and Point.X <= Max.X and Point.Y <= Max.Y and Point.Z <= Max.Z
end

-- The centre of the cell, the four corners at mid-height and the four corners near the top
local function GetSamplePoints(Cell: Cell): { Vector3 }
	local Center = GetCenter(Cell)
	local Half = (Cell.Max - Cell.Min) * 0.5 * SAMPLE_SPREAD
	local Points = { Center }

	for _, Height in { 0, Half.Y } do
		for _, X in { -Half.X, Half.X } do
			for _, Z in { -Half.Z, Half.Z } do
				table.insert(Points, Center + Vector3.new(X, Height, Z))
			end
		end
	end

	return Points
end

-- Seen when a ray reaches one of its sample points, or stops on something inside the cell itself
local function IsCellVisible(Cell: Cell, Camera: Camera): boolean
	local Eye = Camera.CFrame.Position
	local Center = GetCenter(Cell)
	local Half = (Cell.Max - Cell.Min) * 0.5 + Vector3.one * CELL_MARGIN

	if (Center - Eye).Magnitude > MAX_DISTANCE + Half.Magnitude then
		return false
	end
	if IsInside(Eye, Cell) then
		return true
	end
	if not Visibility.IsBoxInView(Camera, CFrame.new(Center), -Half, Half) then
		return false
	end

	local Excluded: { Instance } = {}
	if Player.Character then
		table.insert(Excluded, Player.Character)
	end

	for _, Point in GetSamplePoints(Cell) do
		local Hit = Visibility.GetBlockingHit(Eye, Point, Params, Excluded)
		if not Hit or IsInside(Hit.Position, Cell) then
			return true
		end
	end

	return false
end

local function IsCellShown(Cell: Cell): boolean
	return Enabled and not (Scanner and Scanner.IsHidden(Cell))
end

local function SetCellShown(Cell: Cell, Shown: boolean)
	local Modifier = if Shown then 0 else 1
	for _, Decal in Cell.Decals do
		Decal.LocalTransparencyModifier = Modifier
	end
end

local function Track(Decal: Decal)
	local Part = Decal.Parent
	if CellOf[Decal] or not DETAIL_TEXTURES[Decal.Texture] or not Part or not Part:IsA("BasePart") then
		return
	end

	local Position = Part.Position
	local Half = Part.Size * 0.5
	local Key = Vector3.new(
		math.floor(Position.X / CELL_SIZE),
		math.floor(Position.Y / CELL_SIZE),
		math.floor(Position.Z / CELL_SIZE)
	)

	local Cell = Cells[Key]
	if not Cell then
		Cell = { Min = Position - Half, Max = Position + Half, Decals = {} }
		Cells[Key] = Cell
		if Scanner then
			Scanner.Add(Cell)
		end
	end

	Cell.Min = Cell.Min:Min(Position - Half)
	Cell.Max = Cell.Max:Max(Position + Half)
	table.insert(Cell.Decals, Decal)
	CellOf[Decal] = Cell
	Decal.LocalTransparencyModifier = if IsCellShown(Cell) then 0 else 1
end

local function Untrack(Decal: Decal)
	local Cell = CellOf[Decal]
	if not Cell then
		return
	end

	CellOf[Decal] = nil
	local Index = table.find(Cell.Decals, Decal)
	if Index then
		table.remove(Cell.Decals, Index)
	end
end

local function StartScanner()
	local NewScanner = VisibilityScanner.new({
		IsVisible = IsCellVisible,
		GetPosition = GetCenter,
		OnHidden = function(Cell: Cell)
			SetCellShown(Cell, false)
		end,
		OnShown = function(Cell: Cell)
			SetCellShown(Cell, Enabled)
		end,
		HideDelay = HIDE_DELAY,
		ChangesPerStep = CELLS_PER_STEP,
	})

	for _, Cell in Cells do
		NewScanner.Add(Cell)
	end

	Scanner = NewScanner
end

local function UpdateSetting()
	local On = SettingsConfig.Read(Player, SETTING_KEY) == true
	if On == Enabled then
		return
	end

	Enabled = On

	if Scanner then
		Scanner.Destroy()
		Scanner = nil
	end

	if Enabled then
		StartScanner()
	end

	for _, Cell in Cells do
		SetCellShown(Cell, Enabled)
	end
end

function DecalCullingController.KnitStart()
	workspace.DescendantAdded:Connect(function(Object: Instance)
		if Object:IsA("Decal") then
			Track(Object)
		end
	end)
	workspace.DescendantRemoving:Connect(function(Object: Instance)
		if Object:IsA("Decal") then
			Untrack(Object)
		end
	end)

	for _, Decal in workspace:QueryDescendants("Decal") do
		Track(Decal :: Decal)
	end

	Enabled = SettingsConfig.Read(Player, SETTING_KEY) == true
	Player:GetAttributeChangedSignal(SETTING_KEY):Connect(UpdateSetting)
	if Enabled then
		StartScanner()
	else
		for _, Cell in Cells do
			SetCellShown(Cell, false)
		end
	end
end

return DecalCullingController
