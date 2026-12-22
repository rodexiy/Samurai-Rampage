local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- Binds the settings menu built in Studio, clones its templates and plays its transitions.
local SettingsLayout = {}

export type Layout = {
	Gui: ScreenGui,
	Root: GuiObject,
	Content: Frame,
	Close: GuiButton,
	CloseIcon: GuiObject,
	Tabs: Frame,
	Indicator: Frame,
	PreviousTabIcon: Frame,
	NextTabIcon: Frame,
	Page: CanvasGroup,
	List: ScrollingFrame,
	Hints: Frame,
	Reset: TextButton,
	ResetIcon: Frame,
	ResetLabel: TextLabel,
	Templates: Folder,
}

export type Row = {
	Button: TextButton,
	Body: Frame,
	Marker: Frame,
	ControlSlot: Frame,
}

local MENU_WIDTH = 1024
local MAX_SCREEN_FRACTION = Vector2.new(0.8, 0.86)
local CORNER_BORDER_INSET = 56
local CONTROL_WIDTH = 280
local COLUMN_GAP = 24
local ICON_SIZE = 36
local PAGE_SLIDE = 60
local ROW_SLIDE = 40
local ROW_STAGGER = 0.025
local OPEN_RISE = 40
local FOCUSED_MARKER_HEIGHT = 48
local BODY_TRANSPARENCY = 0.3
local TEXT_STROKE_COLOR = Color3.fromRGB(12, 12, 12)
local TEXT_STROKE_THICKNESS = 0.05

local function ApplyTextStroke(Label: TextLabel | TextButton | TextBox)
	local Stroke: UIStroke? = nil
	for _, Child in Label:GetChildren() do
		if Child:IsA("UIStroke") and Child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			Stroke = Child
			break
		end
	end

	local Outline = Stroke or Instance.new("UIStroke")
	Outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	Outline.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	Outline.Thickness = TEXT_STROKE_THICKNESS
	Outline.Color = TEXT_STROKE_COLOR
	Outline.Transparency = Label.TextTransparency
	Outline.Enabled = true
	Outline.Parent = Label
	Label.TextStrokeTransparency = 1
end

-- Templates are hidden in Studio so they never draw; clones are shown.
local function CloneTemplate(Layout: Layout, Name: string): GuiObject
	local Clone = (Layout.Templates:WaitForChild(Name) :: GuiObject):Clone()
	Clone.Visible = true

	return Clone
end

local function BindButtonHover(Button: GuiButton)
	Button.MouseEnter:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Theme.Track })
	end)
	Button.MouseLeave:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Theme.SurfaceRaised })
	end)
end

-- Keep the templates' pixel offsets and the panel in the same coordinate space.
local function FitMenu(Gui: ScreenGui, Root: GuiObject)
	local Aspect = Root:WaitForChild("UIAspectRatioConstraint") :: UIAspectRatioConstraint
	local Height = MENU_WIDTH / Aspect.AspectRatio
	Aspect.AspectType = Enum.AspectType.FitWithinMaxSize
	Root.AnchorPoint = Vector2.new(0.5, 0.5)
	Root.Position = UDim2.fromScale(0.5, 0.5)
	Root.Size = UDim2.fromOffset(MENU_WIDTH, Height)

	local Scale = Root:FindFirstChildWhichIsA("UIScale") or Instance.new("UIScale")
	Scale.Parent = Root

	local function Resize()
		local Size = Gui.AbsoluteSize * MAX_SCREEN_FRACTION
		if Size.X > 0 and Size.Y > 0 then
			Scale.Scale = math.min(Size.X / MENU_WIDTH, Size.Y / Height)
		end
	end

	Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(Resize)
	Resize()
end

local function FitCorner(Gui: ScreenGui, Root: GuiObject)
	local Corner = Root:FindFirstChild("Corner")
	if not Corner or not Corner:IsA("ImageLabel") then
		return
	end

	-- SliceScaleController already scales this border for the viewport.
	Corner.Parent = Gui
	Corner.AnchorPoint = Root.AnchorPoint

	local function Resize()
		local Margin = CORNER_BORDER_INSET * Corner.SliceScale
		local Size = Root.AbsoluteSize + Vector2.one * (2 * Margin)
		Corner.Position = Root.Position
		Corner.Size = UDim2.fromOffset(Size.X, Size.Y)
	end

	Root:GetPropertyChangedSignal("AbsoluteSize"):Connect(Resize)
	Root:GetPropertyChangedSignal("Position"):Connect(Resize)
	Corner:GetPropertyChangedSignal("SliceScale"):Connect(Resize)
	Resize()
end

function SettingsLayout.Bind(Gui: ScreenGui): Layout
	local Root = Gui:WaitForChild("Root") :: GuiObject
	local Content = Root:WaitForChild("Content") :: Frame
	local TabBar = Content:WaitForChild("TabBar") :: Frame
	local Page = Content:WaitForChild("Page") :: CanvasGroup
	local Footer = Content:WaitForChild("Footer") :: Frame
	local Close = Content:WaitForChild("Close") :: GuiButton
	local Reset = Footer:WaitForChild("Reset") :: TextButton
	local ResetLabel = Reset:WaitForChild("Label") :: TextLabel

	FitMenu(Gui, Root)
	FitCorner(Gui, Root)
	Reset.AutomaticSize = Enum.AutomaticSize.X
	ResetLabel.Size = UDim2.fromScale(0, 1)
	ResetLabel.TextScaled = false
	ResetLabel.TextWrapped = false

	for _, Label in Gui:QueryDescendants("TextLabel, TextButton, TextBox") do
		if Label ~= Close and not Label:IsDescendantOf(Close) then
			ApplyTextStroke(Label :: TextLabel | TextButton | TextBox)
		end
	end

	BindButtonHover(Close)
	BindButtonHover(Reset)

	return {
		Gui = Gui,
		Root = Root,
		Content = Content,
		Close = Close,
		CloseIcon = Close:WaitForChild("Icon") :: GuiObject,
		Tabs = TabBar:WaitForChild("Tabs") :: Frame,
		Indicator = Content:WaitForChild("Indicator") :: Frame,
		PreviousTabIcon = TabBar:WaitForChild("PreviousIcon") :: Frame,
		NextTabIcon = TabBar:WaitForChild("NextIcon") :: Frame,
		Page = Page,
		List = Page:WaitForChild("List") :: ScrollingFrame,
		Hints = Footer:WaitForChild("Hints") :: Frame,
		Reset = Reset,
		ResetIcon = Reset:WaitForChild("Icon") :: Frame,
		ResetLabel = ResetLabel,
		Templates = Gui:WaitForChild("Templates") :: Folder,
	}
end

-- Slides the content into place and fades the root when it is a CanvasGroup.
function SettingsLayout.PlayOpen(Layout: Layout)
	local Root = Layout.Root
	local Content = Layout.Content
	Content.Position = UDim2.new(0.5, 0, 0, OPEN_RISE)

	if Root:IsA("CanvasGroup") then
		Root.GroupTransparency = 1
		Theme.Tween(Root, Theme.Smooth, { GroupTransparency = 0 })
	end
	Theme.Tween(Content, Theme.Smooth, { Position = UDim2.fromScale(0.5, 0) })
end

-- Slides the page in from the side the player moved toward. Direction 0 only fades it in.
function SettingsLayout.PlayPageTransition(Layout: Layout, Direction: number)
	local Page = Layout.Page
	Page.GroupTransparency = 1
	Page.Position = UDim2.new(0, PAGE_SLIDE * Direction, Page.Position.Y.Scale, Page.Position.Y.Offset)

	Theme.Tween(Page, Theme.Smooth, {
		GroupTransparency = 0,
		Position = UDim2.new(0, 0, Page.Position.Y.Scale, Page.Position.Y.Offset),
	})
end

function SettingsLayout.CreateTab(Layout: Layout, Label: string, Order: number): TextButton
	local Tab = CloneTemplate(Layout, "Tab") :: TextButton
	Tab.Name = Label
	Tab.LayoutOrder = Order
	Tab.Text = string.upper(Label)
	Tab.Size = UDim2.fromScale(0, 1)
	Tab.TextScaled = false
	Tab.TextWrapped = false

	local Padding = Tab:WaitForChild("UIPadding") :: UIPadding
	Padding.PaddingLeft = UDim.new(0, 8)
	Padding.PaddingRight = UDim.new(0, 8)
	Tab.Parent = Layout.Tabs

	Tab.MouseEnter:Connect(function()
		if Tab:GetAttribute("Selected") ~= true then
			Theme.Tween(Tab, Theme.Fast, { TextColor3 = Theme.Text })
		end
	end)
	Tab.MouseLeave:Connect(function()
		if Tab:GetAttribute("Selected") ~= true then
			Theme.Tween(Tab, Theme.Fast, { TextColor3 = Theme.SubText })
		end
	end)

	return Tab
end

function SettingsLayout.SetTabSelected(Tab: TextButton, Selected: boolean)
	Tab:SetAttribute("Selected", Selected)
	Theme.Tween(Tab, Theme.Fast, { TextColor3 = if Selected then Theme.Accent else Theme.SubText })
end

-- Moves the underline under a tab, sliding there unless Animate is false.
function SettingsLayout.MoveIndicator(Layout: Layout, Tab: TextButton?, Animate: boolean)
	local Indicator = Layout.Indicator
	Indicator.Visible = Tab ~= nil
	if not Tab then
		return
	end

	local ContentWidth = math.max(Layout.Content.AbsoluteSize.X, 1)
	local X = (Tab.AbsolutePosition.X - Layout.Content.AbsolutePosition.X) / ContentWidth
	local Width = Tab.AbsoluteSize.X / ContentWidth
	local Goal = {
		Position = UDim2.new(UDim.new(X, 0), Indicator.Position.Y),
		Size = UDim2.new(UDim.new(Width, 0), Indicator.Size.Y),
	}

	if Animate then
		Theme.Tween(Indicator, Theme.Spring, Goal)
	else
		Indicator.Position = Goal.Position
		Indicator.Size = Goal.Size
	end
end

function SettingsLayout.CreateRow(Layout: Layout, Label: string, Description: string?, Order: number): Row
	local Button = CloneTemplate(Layout, "Row") :: TextButton
	Button.Name = Label
	Button.LayoutOrder = Order

	local Body = Button:WaitForChild("Body") :: Frame
	local Text = Body:WaitForChild("Text") :: Frame
	local DescriptionLabel = Text:WaitForChild("Description") :: TextLabel
	local NameLabel = Text:WaitForChild("Label") :: TextLabel
	local ControlSlot = Body:WaitForChild("Control") :: Frame
	ControlSlot.Size = UDim2.fromOffset(CONTROL_WIDTH, 0)
	Text.Size = UDim2.new(1, -CONTROL_WIDTH - COLUMN_GAP, 0, 0)
	NameLabel.TextScaled = false
	DescriptionLabel.TextScaled = false

	NameLabel.Text = string.upper(Label)
	if Description then
		DescriptionLabel.Text = string.upper(Description)
	else
		DescriptionLabel:Destroy()
	end
	Button.Parent = Layout.List

	return {
		Button = Button,
		Body = Body,
		Marker = Body:WaitForChild("Marker") :: Frame,
		ControlSlot = ControlSlot,
	}
end

function SettingsLayout.AttachControl(Row: Row, Control: GuiObject)
	for _, Descendant in Control:QueryDescendants("TextLabel, TextButton, TextBox") do
		local Label = Descendant :: TextLabel | TextButton | TextBox
		local Face = Label.FontFace
		Label.FontFace = Font.new(Face.Family, Enum.FontWeight.Bold, Face.Style)
		ApplyTextStroke(Label)
	end

	Control.Size = UDim2.new(UDim.new(1, 0), Control.Size.Y)
	Control.Parent = Row.ControlSlot
end

-- Slides a new row in from the side the page came from, each row a moment after the one above.
function SettingsLayout.PlayRowIn(Row: Row, Order: number, Direction: number)
	if Direction == 0 then
		return
	end

	Row.Body.Position = UDim2.fromOffset(ROW_SLIDE * Direction, 0)
	task.delay((Order - 1) * ROW_STAGGER, function()
		Theme.Tween(Row.Body, Theme.Smooth, { Position = UDim2.new() })
	end)
end

function SettingsLayout.SetRowFocused(Row: Row, Focused: boolean)
	Theme.Tween(Row.Body, Theme.Fast, {
		BackgroundColor3 = if Focused then Theme.SurfaceRaised else Theme.Surface,
		BackgroundTransparency = if Focused then 0 else BODY_TRANSPARENCY,
	})
	Theme.Tween(Row.Marker, if Focused then Theme.Spring else Theme.Fast, {
		-- A relative height feeds the marker back into the row's AutomaticSize calculation.
		Size = UDim2.fromOffset(5, if Focused then FOCUSED_MARKER_HEIGHT else 0),
	})
end

function SettingsLayout.CreateHint(Layout: Layout, Text: string, Order: number): Frame
	local Hint = CloneTemplate(Layout, "Hint") :: Frame
	Hint.Name = Text
	Hint.LayoutOrder = Order;
	(Hint:WaitForChild("Label") :: TextLabel).Text = string.upper(Text)
	Hint.Parent = Layout.Hints

	return Hint
end

SettingsLayout.IconSize = ICON_SIZE

return SettingsLayout
