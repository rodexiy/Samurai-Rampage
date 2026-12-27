-- Where the gamepad focus goes in the inventory: stepping through a grid, and jumping between what is outside of it.
export type Cell = { Column: number, Row: number }
export type Area = { Column: number, Row: number, Width: number, Height: number }
-- Something outside of the grids that can be focused.
export type Target = {
	Object: GuiObject,
	Kind: string,
	Activate: (() -> ())?,
	-- Left and right change a value instead of leaving the object.
	Adjust: ((Amount: number) -> ())?,
	Focused: ((Active: boolean) -> ())?,
}

local InventoryFocus = {}

local SIDE_WEIGHT = 3
local CENTER_WEIGHT = 0.3

function InventoryFocus.IsVisible(Object: GuiObject): boolean
	local Ancestor: Instance? = Object
	while Ancestor do
		if Ancestor:IsA("GuiObject") and not Ancestor.Visible then
			return false
		end
		if Ancestor:IsA("ScreenGui") then
			return Ancestor.Enabled
		end
		Ancestor = Ancestor.Parent
	end

	return false
end

function InventoryFocus.GetRect(Object: GuiObject): Rect
	return Rect.new(Object.AbsolutePosition, Object.AbsolutePosition + Object.AbsoluteSize)
end

-- The next cell past Area. Nil when that leaves the grid.
function InventoryFocus.Step(Area: Area, Direction: Vector2, Columns: number, Rows: number, From: Cell): Cell?
	local Column, Row = From.Column, From.Row
	if Direction.X > 0 then
		Column = Area.Column + Area.Width
	elseif Direction.X < 0 then
		Column = Area.Column - 1
	elseif Direction.Y > 0 then
		Row = Area.Row + Area.Height
	else
		Row = Area.Row - 1
	end

	if
		(Direction.X < 0 and Column < 1)
		or (Direction.X > 0 and Column > Columns)
		or (Direction.Y < 0 and Row < 1)
		or (Direction.Y > 0 and Row > Rows)
	then
		return nil
	end
	return { Column = Column, Row = Row }
end

-- Keeps something of this size inside of the grid.
function InventoryFocus.Clamp(Cell: Cell, Width: number, Height: number, Columns: number, Rows: number): Cell
	return {
		Column = math.clamp(Cell.Column, 1, math.max(1, Columns - Width + 1)),
		Row = math.clamp(Cell.Row, 1, math.max(1, Rows - Height + 1)),
	}
end

-- Gap between two spans on the same axis; negative when they overlap.
local function GetGap(FromMin: number, FromMax: number, ToMin: number, ToMax: number): number
	return math.max(ToMin - FromMax, FromMin - ToMax)
end

-- The closest rect in Direction, preferring the ones straight ahead.
function InventoryFocus.FindNearest(From: Rect, Direction: Vector2, Rects: { Rect }): number?
	local Horizontal = Direction.X ~= 0
	local FromCenter = (From.Min + From.Max) / 2
	local Best: number? = nil
	local BestScore = math.huge

	for Index, To in Rects do
		local Offset = (To.Min + To.Max) / 2 - FromCenter
		local Ahead = Offset:Dot(Direction)
		local GapX = GetGap(From.Min.X, From.Max.X, To.Min.X, To.Max.X)
		local GapY = GetGap(From.Min.Y, From.Max.Y, To.Min.Y, To.Max.Y)
		local Gap, SideGap = if Horizontal then GapX else GapY, if Horizontal then GapY else GapX
		local Tolerance = (if Horizontal then math.min(From.Width, To.Width) else math.min(From.Height, To.Height)) / 2
		if Ahead <= 0 or Gap < -Tolerance then
			continue
		end

		local Side = math.abs(if Horizontal then Offset.Y else Offset.X)
		local Score = math.max(Gap, 0) + math.max(SideGap, 0) * SIDE_WEIGHT + Side * CENTER_WEIGHT
		if Score < BestScore then
			Best, BestScore = Index, Score
		end
	end

	return Best
end

return InventoryFocus
