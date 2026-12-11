local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- Steps through a short list of choices with arrows on either side, wrapping around at both ends.
-- The value slides out the way it was pushed while the next one slides in, and the active dot stretches.
local Carousel = {}
Carousel.__index = Carousel

local SLIDE = 0.6
local ACTIVE_DOT_WIDTH = 22

export type Option = { Value: string, Label: string }
export type Props = { Value: string, Options: { Option } }

export type Carousel = typeof(setmetatable(
	{} :: {
		Instance: Frame,
		Options: { Option },
		Index: number,
		Label: TextLabel,
		Previous: TextButton,
		Next: TextButton,
		Dots: { Frame },
		DotSize: number,
		OnChanged: (string) -> (),
	},
	Carousel
))

local function FindIndex(Options: { Option }, Value: string): number
	for Index, Option in Options do
		if Option.Value == Value then
			return Index
		end
	end

	return 1
end

local function CreateDots(Container: Frame, Count: number): ({ Frame }, number)
	local Row = Container:WaitForChild("Dots") :: Frame
	local Template = Row:WaitForChild("Dot") :: Frame
	Template.Parent = nil

	local Dots = {}
	for Index = 1, Count do
		local Dot = Template:Clone()
		Dot.LayoutOrder = Index
		Dot.Parent = Row
		table.insert(Dots, Dot)
	end

	local Size = Template.Size.X.Offset
	Template:Destroy()

	return Dots, Size
end

function Carousel.new(Props: Props, OnChanged: (string) -> ()): Carousel
	local Container = Theme.Clone("Carousel") :: Frame
	local Viewport = Container:WaitForChild("Viewport") :: Frame
	local Dots, DotSize = CreateDots(Container, #Props.Options)

	local self = setmetatable({
		Instance = Container,
		Options = Props.Options,
		Index = FindIndex(Props.Options, Props.Value),
		Label = Viewport:WaitForChild("Value") :: TextLabel,
		Previous = Container:WaitForChild("Previous") :: TextButton,
		Next = Container:WaitForChild("Next") :: TextButton,
		Dots = Dots,
		DotSize = DotSize,
		OnChanged = OnChanged,
	}, Carousel)

	self.Previous.Activated:Connect(function()
		self:Step(-1)
	end)
	self.Next.Activated:Connect(function()
		self:Step(1)
	end)
	self:Render(0)

	return self
end

-- Slides the old label out and the new one in. Direction 0 swaps without moving.
function Carousel.SlideLabel(self: Carousel, Direction: number)
	local Text = self.Options[self.Index].Label
	if Direction == 0 then
		self.Label.Text = Text
		return
	end

	local Outgoing = self.Label:Clone()
	Outgoing.Parent = self.Label.Parent
	Theme.Tween(Outgoing, Theme.Smooth, {
		Position = UDim2.fromScale(-SLIDE * Direction, 0),
		TextTransparency = 1,
	}).Completed:Once(function()
		Outgoing:Destroy()
	end)

	self.Label.Text = Text
	self.Label.Position = UDim2.fromScale(SLIDE * Direction, 0)
	self.Label.TextTransparency = 1
	Theme.Tween(self.Label, Theme.Smooth, { Position = UDim2.fromScale(0, 0), TextTransparency = 0 })
end

function Carousel.Render(self: Carousel, Direction: number)
	self:SlideLabel(Direction)

	for Index, Dot in self.Dots do
		local Active = Index == self.Index
		local Goal = {
			BackgroundColor3 = if Active then Theme.Accent else Theme.Track,
			Size = UDim2.fromOffset(if Active then ACTIVE_DOT_WIDTH else self.DotSize, self.DotSize),
		}
		if Direction == 0 then
			Dot.BackgroundColor3 = Goal.BackgroundColor3
			Dot.Size = Goal.Size
		else
			Theme.Tween(Dot, Theme.Smooth, Goal)
		end
	end
end

function Carousel.Set(self: Carousel, Value: string)
	local Index = FindIndex(self.Options, Value)
	if Index ~= self.Index then
		self.Index = Index
		self:Render(0)
	end
end

function Carousel.Step(self: Carousel, Direction: number)
	local Sign = math.sign(Direction)
	local Count = #self.Options
	self.Index = (self.Index - 1 + Sign) % Count + 1
	self:Render(Sign)

	local Arrow = if Sign > 0 then self.Next else self.Previous
	Theme.Pop(Arrow:FindFirstChildWhichIsA("UIScale") :: UIScale)

	self.OnChanged(self.Options[self.Index].Value)
end

function Carousel.Activate(self: Carousel)
	self:Step(1)
end

function Carousel.SetFocused(self: Carousel, Focused: boolean)
	local Color = if Focused then Theme.Accent else Theme.Text
	Theme.Tween(self.Previous, Theme.Fast, { TextColor3 = Color })
	Theme.Tween(self.Next, Theme.Fast, { TextColor3 = Color })
end

return Carousel
