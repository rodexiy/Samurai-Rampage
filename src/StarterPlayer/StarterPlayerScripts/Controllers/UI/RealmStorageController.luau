local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RealmStorageConfig = require(ReplicatedStorage.Shared.RealmStorageConfig)
local InventoryGrid = require(ReplicatedStorage.Shared.Utils.InventoryGrid)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)
local InventoryControllerModule = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.UI.InventoryController)

type ItemData = { [string]: any }
type Dimensions = RealmStorageConfig.Dimensions
type Snapshot = { Entries: { ItemData }, Positions: { [string]: InventoryGrid.Placement }, DisplayRows: number }
type RenderedItem = InventoryControllerModule.RenderedItem
type Selection = { Button: ImageButton, Item: ItemData, FromChest: boolean }
type PendingRequest = {
	Id: number,
	MovedItem: string?,
	Placement: InventoryGrid.Placement?,
	FinishTransfer: (() -> ())?,
	BackpackRevision: number?,
}

local RealmStorageController = Knit.CreateController({ Name = "RealmStorageController" })
local Player = Players.LocalPlayer
local StorageService, InventoryController, MenuController, InventoryDragController, AlertController
local Panel: Frame?
local Menu: ScreenGui
local Scroll: ScrollingFrame
local Canvas: Frame
local CellTemplate: Frame
local Title: TextLabel
local DimensionsLabel: TextLabel
local Hint: TextLabel
local Cells: Frame
local CellLayout: UIGridLayout
local Items: Frame
local Preview: Frame
local Entries: { [string]: RenderedItem } = {}
local Positions: { [string]: InventoryGrid.Placement } = {}
local Token: string?
local Chest: Model?
local Size: Dimensions
local DisplayRows: number
local Selected: Selection?
local Outline: UIStroke?
local SelectedZIndex: number?
local Pending: PendingRequest?
local RequestId = 0
local RenderedBackpackRevision: number? = nil

local function ResizeCanvas()
	InventoryController:ResizeGridCanvas(Scroll, Canvas, Size.Columns, DisplayRows)
end

local function SetSelection(Value: Selection?)
	if Outline then
		Outline:Destroy()
		Outline = nil
	end
	if Selected and SelectedZIndex then
		Selected.Button.ZIndex = SelectedZIndex
	end
	Selected = Value
	SelectedZIndex = nil
	if Value then
		SelectedZIndex = Value.Button.ZIndex
		Value.Button.ZIndex += 1
		Outline = InventoryController:CreateSelectionOutline(Value.Button)
		Hint.Text = Value.Item.DisplayName or Value.Item.Name
	else
		Hint.Text = "Select or drag an item"
	end
end

function RealmStorageController:IsOpen(): boolean
	return Token ~= nil
end

function RealmStorageController:IsTransferring(): boolean
	return Pending ~= nil and Pending.FinishTransfer ~= nil
end

local function FinishPending()
	local Request = Pending
	Pending = nil
	if Request and Request.FinishTransfer then
		Request.FinishTransfer()
	end
end

function RealmStorageController:BackpackRendered(Revision: number?)
	RenderedBackpackRevision = Revision
	if Revision and Pending and Pending.BackpackRevision and Revision >= Pending.BackpackRevision then
		FinishPending()
	end
end

function RealmStorageController:GetGrid(): ItemData?
	local DisplayPositions = Positions
	if Pending and Pending.MovedItem and Pending.Placement then
		DisplayPositions = table.clone(Positions)
		DisplayPositions[Pending.MovedItem] = Pending.Placement
	end
	return if Token then {
		Canvas = Canvas, Scroll = Scroll, Preview = Preview, Columns = Size.Columns, Rows = Size.Rows,
		DisplayRows = DisplayRows, Positions = DisplayPositions, Entries = Entries, ItemsLayer = Items,
	} else nil
end

function RealmStorageController:SelectItem(Button: ImageButton, Item: ItemData, FromChest: boolean)
	if Token then
		SetSelection(if Selected and Selected.Button == Button then nil else {
			Button = Button, Item = Item, FromChest = FromChest,
		})
	end
end

function RealmStorageController:Submit(
	Kind: string, Item: ItemData, Placement: InventoryGrid.Placement?, Target: ItemData?, ShowTransfer: (() -> (() -> ())?)?
): (boolean, boolean?)
	if not Token or Pending then
		return false
	end
	RequestId += 1
	local Id = RequestId
	local ItemId = InventoryStacks.Key(Item)
	local Request: PendingRequest = { Id = Id, FinishTransfer = if ShowTransfer then ShowTransfer() else nil }
	Pending = Request
	local Entry = Entries[ItemId]
	if Kind == "Move" and Placement and Entry then
		Request.MovedItem = ItemId
		Request.Placement = Placement
		InventoryController:ApplyEntryPlacement(Entry.Button, Placement, Size.Columns, DisplayRows)
	end
	StorageService.Request:Fire({
		Token = Token,
		RequestId = Id,
		Kind = Kind,
		Id = ItemId,
		Stack = Item.Stack,
		Column = Placement and Placement.Column,
		Row = Placement and Placement.Row,
		Rotated = Placement and Placement.Rotated,
		Target = Target and InventoryStacks.Key(Target),
		TargetStack = Target and Target.Stack,
	})
	task.delay(6, function()
		if Pending == Request then
			FinishPending()
			if Request.FinishTransfer then
				InventoryController:UpdateContent(true)
			end
			local MovedItem = Request.MovedItem
			local Previous = MovedItem and Positions[MovedItem]
			if MovedItem and Previous and Entries[MovedItem] then
				InventoryController:ApplyEntryPlacement(Entries[MovedItem].Button, Previous, Size.Columns, DisplayRows)
			end
			AlertController:Alert("The storage request timed out. Try again.", "Warn")
		end
	end)
	return true, Request.FinishTransfer ~= nil
end

function RealmStorageController:GetSelected(): (ImageButton?, boolean?)
	return Selected and Selected.Button, Selected and Selected.FromChest
end

function RealmStorageController:RotateSelected(): boolean
	if not Selected or not Selected.FromChest then
		return false
	end
	if Pending then
		return true
	end
	local Item = Selected.Item
	local Id = InventoryStacks.Key(Item)
	local Placement = Positions[Id]
	if Placement then
		local Candidate = InventoryGrid.Placement(Item, Placement.Column, Placement.Row, not Placement.Rotated)
		if InventoryGrid.Fits(Positions, Candidate, Size.Columns, Size.Rows, Id) then
			self:Submit("Move", Item, Candidate)
		else
			AlertController:Alert("Not enough space to rotate", "Warn")
		end
	end
	return true
end

local function DrawItems(Snapshot: Snapshot)
	Positions = Snapshot.Positions
	local Seen = {}
	for _, Item in Snapshot.Entries do
		local Id = InventoryStacks.Key(Item)
		local Placement = if Pending and Pending.MovedItem == Id then Pending.Placement else Positions[Id]
		if not Placement then
			continue
		end
		Seen[Id] = true
		local Entry = Entries[Id]
		if not Entry then
			Entry = InventoryController:CreateGridEntry(Id, function(Button: ImageButton, Data: ItemData)
				RealmStorageController:SelectItem(Button, Data, true)
			end)
			Entries[Id] = Entry
			local Button = Entry.Button
			Button.Visible = true
			Button.Parent = Items
			Button.InputBegan:Connect(function(Input: InputObject)
				InventoryDragController:BeginDrag(Button, Entry.Item, Input, nil, true)
			end)
		end
		InventoryController:UpdateEntry(Entry, Item, Placement, Size.Columns, DisplayRows)
	end
	for Id, Entry in Entries do
		if not Seen[Id] then
			if Selected and Selected.Button == Entry.Button then
				SetSelection(nil)
			end
			Entry.Button:Destroy()
			Entries[Id] = nil
		end
	end
end

local function DrawGrid()
	DimensionsLabel.Text = string.format("%dx%d", Size.Columns, Size.Rows)
	CellLayout.CellSize = UDim2.fromScale(1 / Size.Columns, 1 / DisplayRows)
	CellLayout.FillDirectionMaxCells = Size.Columns
	for _, Child in Cells:GetChildren() do
		if Child:IsA("Frame") then
			Child:Destroy()
		end
	end
	for Row = 1, Size.Rows do
		for Column = 1, Size.Columns do
			local Cell = CellTemplate:Clone()
			Cell.LayoutOrder = (Row - 1) * Size.Columns + Column
			Cell.Visible = true
			Cell.Parent = Cells
		end
	end
	ResizeCanvas()
end

function RealmStorageController:Close(NotifyServer: boolean?)
	if not Panel or not Token then
		return
	end
	local Previous = Token
	Preview.Visible = false
	Scroll.ScrollingEnabled = true
	Token, Chest = nil, nil
	FinishPending()
	InventoryDragController:Cancel()
	SetSelection(nil)
	Panel.Visible = false
	InventoryController:SetStorageMode(false)
	table.clear(Entries)
	Items:ClearAllChildren()
	if NotifyServer then
		StorageService.Request:Fire({ Kind = "Close", Token = Previous })
	end
end

local function GetLayer(Name: string, ZIndex: number): Frame
	local Layer = Canvas:FindFirstChild(Name) :: Frame?
	if not Layer then
		Layer = Instance.new("Frame")
		Layer.Name = Name
		Layer.BackgroundTransparency = 1
		Layer.Size = UDim2.fromScale(1, 1)
		Layer.Parent = Canvas
	end
	Layer.ZIndex = ZIndex
	return Layer
end

function RealmStorageController:Configure(Main: ScreenGui, Inventory: Frame, BackpackPreview: Frame, BackpackCell: Frame)
	local Storage = Inventory:FindFirstChild("StoragePanel") :: Frame?
	if not Storage then
		return
	end
	Panel, Menu = Storage, Main
	Title = Storage.Title :: TextLabel
	DimensionsLabel = Storage.Dimensions :: TextLabel
	Hint = Storage.RotateHint :: TextLabel
	local LegacyButton = Storage:FindFirstChild("RotateButton")
	if LegacyButton then
		LegacyButton:Destroy()
	end
	Scroll = Storage.ScrollWrapper.Scroll :: ScrollingFrame
	Canvas = Scroll.GridCanvas :: Frame
	CellTemplate = BackpackCell
	Cells = GetLayer("CellsLayer", BackpackCell.ZIndex)
	Items = GetLayer("ItemsLayer", Cells.ZIndex + 2)
	CellLayout = Cells:FindFirstChildWhichIsA("UIGridLayout") or Instance.new("UIGridLayout")
	CellLayout.SortOrder = Enum.SortOrder.LayoutOrder
	CellLayout.CellPadding = UDim2.fromOffset(0, 0)
	CellLayout.Parent = Cells
	Preview = Canvas:FindFirstChild("PlacementPreview") :: Frame? or BackpackPreview:Clone()
	Preview.ZIndex = BackpackPreview.ZIndex
	Preview.Visible = false
	Preview.Parent = Canvas
	local GridRatio = Canvas:FindFirstChildWhichIsA("UIAspectRatioConstraint")
	if GridRatio then
		GridRatio:Destroy()
	end
	Canvas.AnchorPoint = Vector2.zero
	Canvas.Position = UDim2.fromScale(0, 0)
	Hint.Size = UDim2.new(0.89, 0, Hint.Size.Y.Scale, Hint.Size.Y.Offset)
	Hint.TextTruncate = Enum.TextTruncate.AtEnd
	Hint.Visible = true
	Scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	Scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	Scroll.ClipsDescendants = true
	Storage.Visible = false
	SetSelection(nil)
	Scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(function()
		if Token then
			ResizeCanvas()
		end
	end)
	Menu:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Menu.Enabled then
			self:Close(true)
		end
	end)
end

function RealmStorageController.KnitInit()
	StorageService = Knit.GetService("RealmStorageService")
	InventoryController = Knit.GetController("InventoryController")
	InventoryDragController = Knit.GetController("InventoryDragController")
	MenuController = Knit.GetController("MenuController")
	AlertController = Knit.GetController("AlertController")
end

function RealmStorageController.KnitStart()
	StorageService.Opened:Connect(function(NewToken: string, Object: Model, Name: string, NewSize: Dimensions, Snapshot: Snapshot)
		if not Panel or not Object then
			StorageService.Request:Fire({ Kind = "Close", Token = NewToken })
			return
		end
		MenuController:OpenMenu("MainMenu", true)
		if not Menu.Enabled then
			StorageService.Request:Fire({ Kind = "Close", Token = NewToken })
			return
		end
		RealmStorageController:Close(false)
		Token, Chest, Size = NewToken, Object, NewSize
		DisplayRows = Snapshot.DisplayRows
		Title.Text = Name
		Panel.Visible = true
		InventoryController:SetStorageMode(true)
		DrawGrid()
		Scroll.CanvasPosition = Vector2.zero
		DrawItems(Snapshot)
	end)
	StorageService.Updated:Connect(function(Current: string, Id: number, Snapshot: Snapshot, Reason: string?, BackpackRevision: number?)
		if Current ~= Token then
			return
		end
		local Request = Pending
		local Matching = Request ~= nil and Request.Id == Id
		if Matching and not Request.FinishTransfer then
			Pending = nil
		end
		if not Pending then
			InventoryDragController:Cancel()
		end
		if DisplayRows ~= Snapshot.DisplayRows then
			DisplayRows = Snapshot.DisplayRows
			DrawGrid()
		end
		DrawItems(Snapshot)
		if Matching and Request.FinishTransfer then
			if Reason or not BackpackRevision or (RenderedBackpackRevision and RenderedBackpackRevision >= BackpackRevision) then
				FinishPending()
			else
				Request.BackpackRevision = BackpackRevision
			end
		end
		if Selected and not Selected.FromChest then
			SetSelection(nil)
		end
		if Reason then
			AlertController:Alert(Reason, "Warn")
		end
	end)
	StorageService.Closed:Connect(function(Current: string)
		if Current == Token then
			RealmStorageController:Close(false)
			Menu.Enabled = false
		end
	end)
	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		if not Token or not Chest then
			return
		end
		Elapsed += DeltaTime
		if Elapsed < 0.25 then
			return
		end
		Elapsed = 0
		local Character = Player.Character
		local Root = Character and Character.PrimaryPart
		local ChestRoot = Chest.PrimaryPart
		if not Chest.Parent or not Character or not Root or not ChestRoot or not Character:GetAttribute("InRealm")
			or Character:GetAttribute("RealmEditing") or Character:GetAttribute("Died")
			or (Root.Position - ChestRoot.Position).Magnitude > RealmStorageConfig.Range then
			RealmStorageController:Close(true)
			Menu.Enabled = false
		end
	end)
end

return RealmStorageController
