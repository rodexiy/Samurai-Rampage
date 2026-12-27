local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local InventoryFocus = require(ReplicatedStorage.Shared.Utils.InventoryFocus)

type ItemData = { [string]: any }
type Cell = InventoryFocus.Cell
type Target = InventoryFocus.Target
type Grid = { Scroll: ScrollingFrame, Canvas: Frame, Columns: number, Rows: number, DisplayRows: number }
-- Either a cell of a grid (the chest's when Storage is set) or a target outside of them.
type Focus = { Cell: Cell?, Storage: boolean?, Target: Target? }

-- What the gamepad points at in the inventory, without the Roblox cursor: the focus jumps from slot to slot,
-- and a picked up item goes along with it. InventoryGamepadController sends the inputs here, and
-- InventoryDragController still decides what each place accepts.
local InventoryFocusController = Knit.CreateController({ Name = "InventoryFocusController" })

local HINTS = "InventoryGamepad"
local HINT_PRIORITY = 11
local FOLLOW_SPEED = 28
local PULSE_SPEED = 5
local IDLE_COLOR = Color3.fromRGB(241, 234, 215)
local HELD_COLOR = Color3.fromRGB(255, 205, 90)
local INVALID_COLOR = Color3.fromRGB(240, 65, 65)
local IDLE_FILL = 0.92
local HELD_FILL = 0.82

local Menus = ControlBindings.Menus

local ControlHintsController
local HapticsController
local HotbarController
local InventoryController
local InventoryDragController
local InventoryModalController
local InventoryService
local RealmStorageController
local StatsController

local Active = false
local Cursor: ImageLabel? = nil
local Outline: UIStroke? = nil
local Current: Focus = { Cell = { Column = 1, Row = 1 } }
-- Where to go back to after leaving the grid for a popup or the details.
local LastCell: Focus = Current
-- Where the held item came from.
local Origin: Focus? = nil
local Screen: any = nil
local ShownHints = ""
local ShownMin: Vector2? = nil
local ShownMax: Vector2? = nil

local function GetGrid(Storage: boolean?): Grid?
	local Grid = if Storage then RealmStorageController:GetGrid() else InventoryController:GetGrid()
	if not Grid or not InventoryFocus.IsVisible(Grid.Scroll) or Grid.Canvas.AbsoluteSize.X <= 0 then
		return nil
	end
	return Grid
end

-- A held item only fits in the real rows, not in the ones of the extra items.
local function GetRows(Grid: Grid): number
	return if InventoryDragController:IsDragging() then Grid.Rows else Grid.DisplayRows
end

local function GetHeldSize(): (number, number)
	return InventoryDragController:GetHeldSize()
end

-- The item over the cell, or the cell alone. A held item covers its own size.
local function GetArea(Focused: Focus): InventoryFocus.Area
	local Cell = Focused.Cell :: Cell
	if InventoryDragController:IsDragging() then
		local Width, Height = GetHeldSize()
		return { Column = Cell.Column, Row = Cell.Row, Width = Width, Height = Height }
	end

	local Button = InventoryDragController:GetItemAtCell(Focused.Storage == true, Cell.Column, Cell.Row)
	if Button then
		return {
			Column = Button:GetAttribute("Column"), Row = Button:GetAttribute("Row"),
			Width = Button:GetAttribute("Width"), Height = Button:GetAttribute("Height"),
		}
	end
	return { Column = Cell.Column, Row = Cell.Row, Width = 1, Height = 1 }
end

local function GetFocusRect(Focused: Focus): Rect?
	if Focused.Target then
		return InventoryFocus.GetRect(Focused.Target.Object)
	end

	local Grid = GetGrid(Focused.Storage)
	if not Grid then
		return nil
	end
	local Area = GetArea(Focused)
	local Size = Grid.Canvas.AbsoluteSize.X / Grid.Columns
	local Min = Grid.Canvas.AbsolutePosition + Vector2.new(Area.Column - 1, Area.Row - 1) * Size
	return Rect.new(Min, Min + Vector2.new(Area.Width, Area.Height) * Size)
end

local function AddTarget(Targets: { Target }, Target: Target)
	if InventoryFocus.IsVisible(Target.Object) then
		table.insert(Targets, Target)
	end
end

local function AddDetails(Targets: { Target })
	local Equip, EquipLeft = InventoryController:GetEquipButtons()
	AddTarget(Targets, { Object = Equip, Kind = "Button", Activate = function()
		if InventoryController:NeedsHotbarSlot() then
			InventoryFocusController:PickUpForHotbar()
		else
			InventoryController:EquipItem()
		end
	end })
	AddTarget(Targets, { Object = EquipLeft, Kind = "Button", Activate = function()
		InventoryController:EquipLeftItem()
	end })
end

local function GetTargets(): { Target }
	local Targets: { Target } = {}
	if InventoryModalController:IsOpen() then
		for _, Target in InventoryModalController:GetTargets() do
			AddTarget(Targets, Target)
		end
		return Targets
	elseif InventoryController:GetCurrentTab() == "Stats" then
		for _, Target in StatsController:GetTargets() do
			AddTarget(Targets, Target)
		end
		return Targets
	end

	local Held = InventoryDragController:IsDragging()
	for _, Button in HotbarController:GetSlotButtons() do
		if not Held or InventoryDragController:AcceptsHeld(Button) then
			AddTarget(Targets, { Object = Button, Kind = "Hotbar" })
		end
	end
	for Slot, Button in InventoryController:GetEquipmentButtons() do
		if Held and not InventoryDragController:AcceptsHeld(Button) then
			continue
		end
		AddTarget(Targets, { Object = Button, Kind = "Equipment", Activate = function()
			InventoryController:UnequipEquipmentSlot(Slot)
		end })
	end
	if Held then
		for _, Object in InventoryDragController:GetDropZones() do
			AddTarget(Targets, { Object = Object, Kind = "Zone" })
		end
	else
		AddDetails(Targets)
	end
	return Targets
end

local function ScrollTo(Focused: Focus)
	local Area = GetFocusRect(Focused)
	local Grid = if Focused.Cell then GetGrid(Focused.Storage) else nil
	local Scroll = if Grid then Grid.Scroll
		elseif Focused.Target then Focused.Target.Object:FindFirstAncestorWhichIsA("ScrollingFrame")
		else nil
	if not Area or not Scroll then
		return
	end

	local Top, Bottom = Scroll.AbsolutePosition.Y, Scroll.AbsolutePosition.Y + Scroll.AbsoluteWindowSize.Y
	local Move = if Area.Min.Y < Top then Area.Min.Y - Top elseif Area.Max.Y > Bottom then Area.Max.Y - Bottom else 0
	if Move ~= 0 then
		Scroll.CanvasPosition += Vector2.new(0, Move)
	end
end

local function GetHints(): (string, { ControlBindings.Binding })
	local Target = Current.Target
	local Kind = if Target then Target.Kind else "Cell"
	if InventoryDragController:IsDragging() then
		if InventoryDragController:CanRotate() then
			return "Held", { Menus.MoveFocus, Menus.PlaceItem, Menus.RotateItem, Menus.Cancel }
		end
		return "HeldSlot", { Menus.MoveFocus, Menus.PlaceItem, Menus.Cancel }
	elseif Kind == "Amount" then
		return Kind, { Menus.ChangeAmount, Menus.Confirm, Menus.Cancel }
	elseif Kind == "Button" then
		return Kind, { Menus.MoveFocus, Menus.Select, Menus.Back }
	end

	local Entries = { Menus.MoveFocus }
	if Target and Kind == "Equipment" then
		if Target.Object:GetAttribute("ItemName") then
			table.insert(Entries, Menus.Unequip)
		else
			Kind = "Empty"
		end
	elseif not InventoryDragController:GetFocusedItem() then
		Kind = "Empty"
	elseif Kind == "Hotbar" then
		table.insert(Entries, Menus.PickUp)
		table.insert(Entries, Menus.RemoveItem)
	elseif InventoryController:CanDragItems() then
		table.insert(Entries, Menus.PickUp)
		table.insert(Entries, Menus.Details)
	else
		Kind = "View"
		table.insert(Entries, Menus.Details)
	end

	local HasTabs = InventoryController:HasTabs()
	if HasTabs then
		table.insert(Entries, Menus.Tabs)
	end
	table.insert(Entries, Menus.Close)
	return Kind .. tostring(HasTabs), Entries
end

local function RefreshHints()
	local Id, Entries = GetHints()
	if ShownHints ~= Id then
		ShownHints = Id
		ControlHintsController:Set(HINTS, Entries, { Priority = HINT_PRIORITY })
	end
end

local function LeaveTarget()
	local Target = Current.Target
	if Target and Target.Focused then
		Target.Focused(false)
	end
end

local function SetFocus(Next: Focus, Silent: boolean?)
	LeaveTarget()
	Current = Next
	if Next.Cell then
		LastCell = Next
	end
	ScrollTo(Next)
	if Next.Target and Next.Target.Focused then
		Next.Target.Focused(true)
	end
	if not Silent then
		HapticsController:Play("UIHover")
	end
end

local function FocusCell(Storage: boolean?, Cell: Cell, Silent: boolean?)
	local Grid = GetGrid(Storage)
	if not Grid then
		return
	end

	local Width, Height = 1, 1
	if InventoryDragController:IsDragging() then
		Width, Height = GetHeldSize()
	end
	SetFocus({ Storage = Storage, Cell = InventoryFocus.Clamp(Cell, Width, Height, Grid.Columns, GetRows(Grid)) }, Silent)
end

-- Back to the last cell, or to the first target of a screen without a grid.
local function ResetFocus()
	if InventoryModalController:IsOpen() or InventoryController:GetCurrentTab() == "Stats" then
		local First = GetTargets()[1]
		if First then
			SetFocus({ Target = First }, true)
		end
		return
	end

	-- Right after opening, the grid can take a moment to show up.
	LeaveTarget()
	Current = LastCell
	FocusCell(LastCell.Storage and GetGrid(true) ~= nil, LastCell.Cell :: Cell, true)
end

local function IsFocusValid(): boolean
	if Current.Target then
		return InventoryFocus.IsVisible(Current.Target.Object)
	end
	return GetGrid(Current.Storage) ~= nil
end

-- The cell of the grid closest to where the focus is coming from.
local function EnterGrid(Storage: boolean, Grid: Grid, From: Rect)
	local Size = Grid.Canvas.AbsoluteSize.X / Grid.Columns
	local Top = Grid.Scroll.AbsolutePosition
	local Bottom = Top + Grid.Scroll.AbsoluteWindowSize
	local Center = (From.Min + From.Max) / 2
	local Point = Center:Max(Top + Vector2.one):Min(Bottom - Vector2.one) - Grid.Canvas.AbsolutePosition
	FocusCell(Storage, { Column = math.floor(Point.X / Size) + 1, Row = math.floor(Point.Y / Size) + 1 })
end

-- Slots scrolled out of sight can only be reached from the same list.
local function GetReachableRect(Object: GuiObject): Rect?
	local Area = InventoryFocus.GetRect(Object)
	local Scroll = Object:FindFirstAncestorWhichIsA("ScrollingFrame")
	if not Scroll or (Current.Target and Current.Target.Object:IsDescendantOf(Scroll)) then
		return Area
	end

	local Top = Scroll.AbsolutePosition
	local Min, Max = Area.Min:Max(Top), Area.Max:Min(Top + Scroll.AbsoluteWindowSize)
	return if Min.X < Max.X and Min.Y < Max.Y then Rect.new(Min, Max) else nil
end

local function MoveOut(Direction: Vector2)
	local From = GetFocusRect(Current)
	if not From then
		return
	end

	local Targets: { Target } = {}
	local Rects: { Rect } = {}
	for _, Target in GetTargets() do
		local Area = GetReachableRect(Target.Object)
		if Area then
			table.insert(Targets, Target)
			table.insert(Rects, Area)
		end
	end
	local Grids: { { Storage: boolean, Grid: Grid } } = {}
	if not InventoryModalController:IsOpen() and InventoryDragController:FitsInGrid() then
		for _, Storage in { false, true } do
			local Grid = GetGrid(Storage)
			if Grid and not (Current.Cell and (Current.Storage == true) == Storage) then
				table.insert(Grids, { Storage = Storage, Grid = Grid })
				table.insert(Rects, InventoryFocus.GetRect(Grid.Scroll))
			end
		end
	end

	local Index = InventoryFocus.FindNearest(From, Direction, Rects)
	if not Index then
		return
	end
	local Entry = Grids[Index - #Targets]
	if Entry then
		EnterGrid(Entry.Storage, Entry.Grid, From)
	else
		SetFocus({ Target = Targets[Index] })
	end
end

function InventoryFocusController:Move(Direction: Vector2, Amount: number)
	local Target = Current.Target
	if Target and Target.Adjust and Direction.X ~= 0 then
		Target.Adjust(Direction.X * Amount)
		return
	end

	local Grid = if Current.Cell then GetGrid(Current.Storage) else nil
	if not Grid or not InventoryDragController:FitsInGrid() then
		MoveOut(Direction)
		return
	end

	local Cell = Current.Cell :: Cell
	local Width, Height = GetHeldSize()
	local Held = InventoryDragController:IsDragging()
	-- A held item moves one cell at a time; without one, the focus skips the whole item under it.
	local Area = if Held then { Column = Cell.Column, Row = Cell.Row, Width = 1, Height = 1 } else GetArea(Current)
	local Columns = if Held then Grid.Columns - Width + 1 else Grid.Columns
	local Rows = if Held then Grid.Rows - Height + 1 else GetRows(Grid)
	local Next = InventoryFocus.Step(Area, Direction, Columns, Rows, Cell)
	if Next then
		FocusCell(Current.Storage, Next)
	else
		MoveOut(Direction)
	end
end

function InventoryFocusController:IsHolding(): boolean
	return InventoryDragController:IsDragging()
end

function InventoryFocusController:PickUp()
	local Button = InventoryDragController:GetFocusedItem()
	local From: Focus = Current
	if Button and Current.Cell then
		From = { Storage = Current.Storage, Cell = { Column = Button:GetAttribute("Column"), Row = Button:GetAttribute("Row") } }
	end

	if not InventoryDragController:PickUp() then
		return
	end
	Origin = From
	SetFocus(From, true)
	HapticsController:Play("UIClick")
end

-- "Equip" on something that goes in the hotbar: hold it over the first slot that takes it.
function InventoryFocusController:PickUpForHotbar()
	local Selected = InventoryController:GetSelected()
	if not Selected then
		return
	end
	FocusCell(false, { Column = Selected:GetAttribute("Column"), Row = Selected:GetAttribute("Row") }, true)
	self:Update(0)
	self:PickUp()
	if not self:IsHolding() then
		return
	end

	local Button = InventoryDragController:GetFreeHotbarButton()
	if Button then
		SetFocus({ Target = { Object = Button, Kind = "Hotbar" } }, true)
	end
end

function InventoryFocusController:Place()
	if not InventoryDragController:CanPlace() then
		HapticsController:Play("UIHover")
		return
	end

	-- Closing the popup of the drop and delete zones goes back to the item.
	if Origin and Origin.Cell and not Current.Cell then
		LastCell = Origin
	end
	Origin = nil
	HapticsController:Play("UIClick")
	InventoryDragController:Drop()
end

-- Puts the held item back where it was.
function InventoryFocusController:CancelHold()
	InventoryDragController:Cancel()
	if Origin then
		SetFocus(Origin)
		Origin = nil
	end
end

function InventoryFocusController:Rotate()
	if not InventoryDragController:CanRotate() then
		return
	end
	InventoryDragController:Rotate()
	if Current.Cell then
		FocusCell(Current.Storage, Current.Cell, true)
	end
	HapticsController:Play("UIHover")
end

function InventoryFocusController:Activate()
	local Target = Current.Target
	if Target and Target.Activate then
		HapticsController:Play("UIClick")
		Target.Activate()
	elseif not InventoryController:CanDragItems() then
		self:ShowDetails()
	else
		self:PickUp()
	end
end

-- Opens the details of the focused item and goes to "Equip"; on the hotbar, takes the item out of it.
function InventoryFocusController:ShowDetails()
	local Button, Item, Index = InventoryDragController:GetFocusedItem()
	if not Button or not Item then
		return
	end

	HapticsController:Play("UIClick")
	if Index then
		InventoryService:RemoveItemFromHotbar(Index)
	elseif Current.Storage then
		RealmStorageController:SelectItem(Button, Item, true)
	else
		if InventoryController:GetSelected() ~= Button then
			InventoryController:Select(Button, Item)
		end
		local Equip = InventoryController:GetEquipButtons()
		for _, Target in GetTargets() do
			if Target.Object == Equip then
				SetFocus({ Target = Target }, true)
				break
			end
		end
	end
end

function InventoryFocusController:CloseDetails()
	InventoryController:Unselect()
	ResetFocus()
end

local function Hide()
	ShownMin, ShownMax = nil, nil
	if Cursor then
		Cursor.Visible = false
	end
end

local function Draw(Area: Rect?, DeltaTime: number)
	if not Cursor or not Outline or not Area then
		Hide()
		return
	end

	local Alpha = 1 - math.exp(-FOLLOW_SPEED * DeltaTime)
	local Min = if ShownMin then ShownMin:Lerp(Area.Min, Alpha) else Area.Min
	local Max = if ShownMax then ShownMax:Lerp(Area.Max, Alpha) else Area.Max
	ShownMin, ShownMax = Min, Max
	local Layer = Cursor.Parent :: ScreenGui
	local Offset, Size = Min - Layer.AbsolutePosition, Max - Min
	Cursor.Position = UDim2.fromOffset(Offset.X, Offset.Y)
	Cursor.Size = UDim2.fromOffset(Size.X, Size.Y)
	Cursor.Visible = true

	local Held = InventoryDragController:IsDragging()
	local Color = if not Held then IDLE_COLOR elseif InventoryDragController:CanPlace() then HELD_COLOR else INVALID_COLOR
	Cursor.BackgroundColor3 = Color
	Cursor.BackgroundTransparency = if Held then HELD_FILL else IDLE_FILL
	Outline.Color = Color
	Outline.Transparency = if Held then 0.2 + 0.2 * math.sin(os.clock() * PULSE_SPEED) else 0
end

-- Runs every frame while the gamepad controls the inventory, since the menu also scrolls, resizes and
-- changes screens on its own.
function InventoryFocusController:Update(DeltaTime: number)
	local NextScreen = InventoryModalController:GetPanel() or InventoryController:GetCurrentTab()
	if NextScreen ~= Screen then
		Screen = NextScreen
		ResetFocus()
	end
	if not IsFocusValid() then
		ResetFocus()
	end
	if Origin and not InventoryDragController:IsDragging() then
		Origin = nil
	end

	local Area = if IsFocusValid() then GetFocusRect(Current) else nil
	if Area then
		local Grid = if Current.Cell then GetGrid(Current.Storage) else nil
		local Half = if Grid then Vector2.one * (Grid.Canvas.AbsoluteSize.X / Grid.Columns / 2) else nil
		local Held = InventoryDragController:IsDragging()
		-- Over a grid, a held item is pointed at by its first cell.
		local Point = if Half and Held then Area.Min + Half else (Area.Min + Area.Max) / 2
		InventoryDragController:SetFocusPoint(Point, Half ~= nil)
	end
	Draw(Area, DeltaTime)
	RefreshHints()
end

function InventoryFocusController:SetActive(Enabled: boolean)
	if Active == Enabled then
		return
	end

	Active = Enabled
	Screen = nil
	Origin = nil
	ShownHints = ""
	if Enabled then
		LastCell = { Cell = { Column = 1, Row = 1 } }
		Current = LastCell
		return
	end

	LeaveTarget()
	Hide()
	ControlHintsController:Clear(HINTS)
end

function InventoryFocusController.KnitInit()
	ControlHintsController = Knit.GetController("ControlHintsController")
	HapticsController = Knit.GetController("HapticsController")
	HotbarController = Knit.GetController("HotbarController")
	InventoryController = Knit.GetController("InventoryController")
	InventoryDragController = Knit.GetController("InventoryDragController")
	InventoryModalController = Knit.GetController("InventoryModalController")
	InventoryService = Knit.GetService("InventoryService")
	RealmStorageController = Knit.GetController("RealmStorageController")
	StatsController = Knit.GetController("StatsController")
end

function InventoryFocusController:Configure(MainMenu: ScreenGui)
	Cursor = MainMenu:FindFirstChild("SlotCursor") :: ImageLabel?
	Outline = Cursor and Cursor:FindFirstChildWhichIsA("UIStroke")
	if not Cursor then
		warn("Inventory gamepad cursor missing: Assets.UIS.MainMenu.SlotCursor")
	end
end

return InventoryFocusController
