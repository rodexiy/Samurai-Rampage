local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- A button that opens a list of choices below it. The list unrolls and pushes the content under it
-- down, so it works inside scrolling lists without an overlay; its options fade in one after another.
local Dropdown = {}
Dropdown.__index = Dropdown

local OPTION_STAGGER = 0.03

export type Option = { Value: string, Label: string }
export type Props = { Value: string, Options: { Option } }

export type Dropdown = typeof(setmetatable(
	{} :: {
		Instance: Frame,
		Options: { Option },
		Index: number,
		Highlighted: number,
		Open: boolean,
		Revision: number,
		Button: TextButton,
		Label: TextLabel,
		Chevron: TextLabel,
		List: Frame,
		OpenHeight: number,
		Items: { TextButton },
		OnChanged: (string) -> (),
	},
	Dropdown
))

local function FindIndex(Options: { Option }, Value: string): number
	for Index, Option in Options do
		if Option.Value == Value then
			return Index
		end
	end

	return 1
end

-- Fills the list from the Option template and returns the items with the list's full height.
local function CreateItems(List: Frame, Options: { Option }): ({ TextButton }, number)
	local Holder = List:WaitForChild("Options") :: Frame
	local Template = Holder:WaitForChild("Option") :: TextButton
	Template.Parent = nil

	local Items = {}
	for Index, Option in Options do
		local Item = Template:Clone()
		Item.Name = Option.Value
		Item.LayoutOrder = Index
		Item.Text = Option.Label
		Item.Parent = Holder
		table.insert(Items, Item)
	end

	local Padding = Holder:FindFirstChildWhichIsA("UIPadding")
	local Extra = if Padding then Padding.PaddingTop.Offset + Padding.PaddingBottom.Offset else 0
	local Height = Template.Size.Y.Offset * #Options + Extra
	Template:Destroy()

	return Items, Height
end

function Dropdown.new(Props: Props, OnChanged: (string) -> ()): Dropdown
	local Container = Theme.Clone("Dropdown") :: Frame
	local Button = Container:WaitForChild("Button") :: TextButton
	local List = Container:WaitForChild("List") :: Frame
	local Items, OpenHeight = CreateItems(List, Props.Options)

	local self = setmetatable({
		Instance = Container,
		Options = Props.Options,
		Index = FindIndex(Props.Options, Props.Value),
		Highlighted = 1,
		Open = false,
		Revision = 0,
		Button = Button,
		Label = Button:WaitForChild("Label") :: TextLabel,
		Chevron = Button:WaitForChild("Chevron") :: TextLabel,
		List = List,
		OpenHeight = OpenHeight,
		Items = Items,
		OnChanged = OnChanged,
	}, Dropdown)

	for Index, Item in Items do
		Item.MouseEnter:Connect(function()
			self.Highlighted = Index
			self:RenderItems()
		end)
		Item.Activated:Connect(function()
			self:Choose(Index)
		end)
	end
	Button.Activated:Connect(function()
		self:SetOpen(not self.Open)
	end)
	Button.MouseEnter:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Theme.Track })
	end)
	Button.MouseLeave:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Theme.SurfaceRaised })
	end)

	self.Label.Text = Props.Options[self.Index].Label
	self:RenderItems()

	return self
end

function Dropdown.RenderItems(self: Dropdown)
	for Index, Item in self.Items do
		local Highlighted = Index == self.Highlighted
		Theme.Tween(Item, Theme.Fast, {
			BackgroundTransparency = if Highlighted then 0 else 1,
			TextColor3 = if Highlighted then Theme.AccentText elseif Index == self.Index then Theme.Accent else Theme.Text,
		})
	end
end

function Dropdown.SetOpen(self: Dropdown, Open: boolean)
	if self.Open == Open then
		return
	end

	self.Open = Open
	self.Revision += 1
	self.Highlighted = self.Index
	self:RenderItems()

	Theme.Tween(self.Chevron, Theme.Spring, { Rotation = if Open then 180 else 0 })
	if Open then
		self.List.Visible = true
		Theme.Tween(self.List, Theme.Smooth, { Size = UDim2.new(1, 0, 0, self.OpenHeight) })
		for Index, Item in self.Items do
			Item.TextTransparency = 1
			task.delay((Index - 1) * OPTION_STAGGER, function()
				Theme.Tween(Item, Theme.Smooth, { TextTransparency = 0 })
			end)
		end
		return
	end

	local Revision = self.Revision
	Theme.Tween(self.List, Theme.Fast, { Size = UDim2.fromScale(1, 0) }).Completed:Once(function()
		if self.Revision == Revision then
			self.List.Visible = false
		end
	end)
end

function Dropdown.Choose(self: Dropdown, Index: number)
	local Changed = Index ~= self.Index
	self.Index = Index
	self:SetOpen(false)
	if not Changed then
		return
	end

	self.Label.Text = self.Options[Index].Label
	self.Label.TextTransparency = 1
	Theme.Tween(self.Label, Theme.Smooth, { TextTransparency = 0 })
	self.OnChanged(self.Options[Index].Value)
end

function Dropdown.Set(self: Dropdown, Value: string)
	self.Index = FindIndex(self.Options, Value)
	self.Label.Text = self.Options[self.Index].Label
	self:RenderItems()
end

function Dropdown.Step(self: Dropdown, Direction: number)
	if self.Open then
		return
	end

	local Count = #self.Options
	self:Choose((self.Index - 1 + math.sign(Direction)) % Count + 1)
end

function Dropdown.Activate(self: Dropdown)
	if self.Open then
		self:Choose(self.Highlighted)
	else
		self:SetOpen(true)
	end
end

function Dropdown.Navigate(self: Dropdown, Direction: number): boolean
	if not self.Open then
		return false
	end

	self.Highlighted = math.clamp(self.Highlighted + math.sign(Direction), 1, #self.Options)
	self:RenderItems()

	return true
end

function Dropdown.Cancel(self: Dropdown): boolean
	if not self.Open then
		return false
	end

	self:SetOpen(false)

	return true
end

return Dropdown
