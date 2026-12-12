local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- Finds the parts of the settings menu built in Studio (ReplicatedStorage.Assets.UIS.Menu.Settings),
-- clones its templates and plays its transitions. Sizes are in pixels at the reference height and
-- a UIScale fits them to the screen.
local SettingsLayout = {}

export type Layout = {
	Gui: ScreenGui,
	Root: CanvasGroup,
	Scale: UIScale,
	Content: Frame,
	Close: TextButton,
	CloseIcon: Frame,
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

local REFERENCE_HEIGHT = 1080
local TOUCH_REFERENCE_HEIGHT = 620
local MIN_WIDTH = 1300
local ICON_SIZE = 36
local PAGE_SLIDE = 60
local ROW_SLIDE = 40
local ROW_STAGGER = 0.025
local OPEN_RISE = 40
local MARKER_OVERHANG = 36
local BODY_TRANSPARENCY = 0.3

-- Templates are hidden in Studio so they never draw; clones are shown.
local function CloneTemplate(Layout: Layout, Name: string): GuiObject
	local Clone = (Layout.Templates:WaitForChild(Name) :: GuiObject):Clone()
	Clone.Visible = true

	return Clone
end

-- Gives a pill button a hover tint and a squash when pressed.
local function AnimateButton(Button: TextButton)
	local Scale = Button:FindFirstChildWhichIsA("UIScale") :: UIScale
	Button.MouseEnter:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Theme.Track })
	end)
	Button.MouseLeave:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Theme.SurfaceRaised })
	end)
	Button.Activated:Connect(function()
		Theme.Pop(Scale, 0.9)
	end)
end

function SettingsLayout.Bind(Gui: ScreenGui): Layout
	local Root = Gui:WaitForChild("Root") :: CanvasGroup
	local Content = Root:WaitForChild("Content") :: Frame
	local TabBar = Content:WaitForChild("TabBar") :: Frame
	local Page = Content:WaitForChild("Page") :: CanvasGroup
	local Footer = Content:WaitForChild("Footer") :: Frame
	local Close = Content:WaitForChild("Close") :: TextButton
	local Reset = Footer:WaitForChild("Reset") :: TextButton

	AnimateButton(Close)
	AnimateButton(Reset)

	return {
		Gui = Gui,
		Root = Root,
		Scale = Root:FindFirstChildWhichIsA("UIScale") :: UIScale,
		Content = Content,
		Close = Close,
		CloseIcon = Close:WaitForChild("Icon") :: Frame,
		Tabs = TabBar:WaitForChild("Tabs") :: Frame,
		Indicator = Content:WaitForChild("Indicator") :: Frame,
		PreviousTabIcon = TabBar:WaitForChild("PreviousIcon") :: Frame,
		NextTabIcon = TabBar:WaitForChild("NextIcon") :: Frame,
		Page = Page,
		List = Page:WaitForChild("List") :: ScrollingFrame,
		Hints = Footer:WaitForChild("Hints") :: Frame,
		Reset = Reset,
		ResetIcon = Reset:WaitForChild("Icon") :: Frame,
		ResetLabel = Reset:WaitForChild("Label") :: TextLabel,
		Templates = Gui:WaitForChild("Templates") :: Folder,
	}
end

-- Fits the menu to the screen: touch screens use a smaller reference so everything is bigger.
function SettingsLayout.Fit(Layout: Layout, Touch: boolean)
	local Screen = Layout.Gui.AbsoluteSize
	if Screen.X <= 0 or Screen.Y <= 0 then
		return
	end

	local Reference = if Touch then TOUCH_REFERENCE_HEIGHT else REFERENCE_HEIGHT
	local Scale = math.min(Screen.Y / Reference, Screen.X / MIN_WIDTH)
	Layout.Scale.Scale = Scale
	Layout.Root.Size = UDim2.fromOffset(Screen.X / Scale, Screen.Y / Scale)
end

-- Fades the menu in while its content rises into place.
function SettingsLayout.PlayOpen(Layout: Layout)
	local Content = Layout.Content
	Layout.Root.GroupTransparency = 1
	Content.Position = UDim2.new(0.5, 0, 0, OPEN_RISE)

	Theme.Tween(Layout.Root, Theme.Smooth, { GroupTransparency = 0 })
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

	local Scale = math.max(Layout.Scale.Scale, 0.01)
	local X = (Tab.AbsolutePosition.X - Layout.Content.AbsolutePosition.X) / Scale
	local Width = Tab.AbsoluteSize.X / Scale
	local Goal = {
		Position = UDim2.fromOffset(X, Indicator.Position.Y.Offset),
		Size = UDim2.fromOffset(Width, Indicator.Size.Y.Offset),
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
	local DescriptionLabel = Text:WaitForChild("Description") :: TextLabel;
	(Text:WaitForChild("Label") :: TextLabel).Text = Label
	if Description then
		DescriptionLabel.Text = Description
	else
		DescriptionLabel:Destroy()
	end
	Button.Parent = Layout.List

	return {
		Button = Button,
		Body = Body,
		Marker = Body:WaitForChild("Marker") :: Frame,
		ControlSlot = Body:WaitForChild("Control") :: Frame,
	}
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
		Size = if Focused then UDim2.new(0, 5, 1, MARKER_OVERHANG) else UDim2.fromOffset(5, 0),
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
