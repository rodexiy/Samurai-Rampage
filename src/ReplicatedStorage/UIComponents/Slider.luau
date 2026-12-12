local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- A bar that picks a number between Min and Max, dragged with the mouse or a finger.
-- The knob grows under the pointer and while dragged; gamepad steps glide to the new value.
local Slider = {}
Slider.__index = Slider

-- A gamepad or keyboard press moves the slider by this share of its range, at least one Step.
local KEY_STEP_SHARE = 0.05
local KNOB_SCALES = { Idle = 1, Hover = 1.15, Drag = 1.35 }

export type Props = {
	Value: number,
	Min: number,
	Max: number,
	Step: number,
	Suffix: string?,
}

export type Slider = typeof(setmetatable(
	{} :: {
		Instance: Frame,
		Props: Props,
		Value: number,
		Bar: Frame,
		Fill: Frame,
		Knob: Frame,
		KnobScale: UIScale,
		ValueLabel: TextLabel,
		ValueScale: UIScale,
		OnChanged: (number) -> (),
		Hovered: boolean,
		Focused: boolean,
		Dragging: InputObject?,
		DragConnections: { RBXScriptConnection },
	},
	Slider
))

local function IsPointer(Input: InputObject): boolean
	return Input.UserInputType == Enum.UserInputType.MouseButton1 or Input.UserInputType == Enum.UserInputType.Touch
end

function Slider.new(Props: Props, OnChanged: (number) -> ()): Slider
	local Container = Theme.Clone("Slider") :: Frame
	local Bar = Container:WaitForChild("Bar") :: Frame
	local Knob = Bar:WaitForChild("Knob") :: Frame
	local ValueLabel = Container:WaitForChild("Value") :: TextLabel

	local self = setmetatable({
		Instance = Container,
		Props = Props,
		Value = Props.Value,
		Bar = Bar,
		Fill = Bar:WaitForChild("Fill") :: Frame,
		Knob = Knob,
		KnobScale = Knob:FindFirstChildWhichIsA("UIScale") :: UIScale,
		ValueLabel = ValueLabel,
		ValueScale = ValueLabel:FindFirstChildWhichIsA("UIScale") :: UIScale,
		OnChanged = OnChanged,
		Hovered = false,
		Focused = false,
		Dragging = nil,
		DragConnections = {},
	}, Slider)

	local HitArea = Container:WaitForChild("HitArea") :: TextButton
	HitArea.InputBegan:Connect(function(Input: InputObject)
		if IsPointer(Input) and not self.Dragging then
			self:BeginDrag(Input)
		end
	end)
	HitArea.MouseEnter:Connect(function()
		self.Hovered = true
		self:RenderKnob()
	end)
	HitArea.MouseLeave:Connect(function()
		self.Hovered = false
		self:RenderKnob()
	end)
	Container.Destroying:Connect(function()
		self:EndDrag()
	end)

	self:Render(false)

	return self
end

function Slider.GetAlpha(self: Slider): number
	local Props = self.Props
	return if Props.Max > Props.Min then (self.Value - Props.Min) / (Props.Max - Props.Min) else 0
end

function Slider.Render(self: Slider, Animate: boolean)
	local Alpha = self:GetAlpha()
	local FillSize = UDim2.fromScale(Alpha, 1)
	local KnobPosition = UDim2.fromScale(Alpha, 0.5)
	self.ValueLabel.Text = tostring(self.Value) .. (self.Props.Suffix or "")

	if Animate then
		Theme.Tween(self.Fill, Theme.Smooth, { Size = FillSize })
		Theme.Tween(self.Knob, Theme.Smooth, { Position = KnobPosition })
		return
	end

	self.Fill.Size = FillSize
	self.Knob.Position = KnobPosition
end

function Slider.RenderKnob(self: Slider)
	local Scale = if self.Dragging then KNOB_SCALES.Drag
		elseif self.Hovered or self.Focused then KNOB_SCALES.Hover
		else KNOB_SCALES.Idle

	Theme.Tween(self.KnobScale, Theme.Spring, { Scale = Scale })
	Theme.Tween(self.ValueScale, Theme.Spring, { Scale = if self.Dragging then 1.12 else 1 })
end

function Slider.Snap(self: Slider, Value: number): number
	local Props = self.Props
	local Snapped = Props.Min + math.round((Value - Props.Min) / Props.Step) * Props.Step

	return math.clamp(Snapped, Props.Min, Props.Max)
end

function Slider.Set(self: Slider, Value: number)
	self.Value = self:Snap(Value)
	self:Render(self.Dragging == nil)
end

function Slider.Change(self: Slider, Value: number)
	local Snapped = self:Snap(Value)
	if Snapped == self.Value then
		return
	end

	self.Value = Snapped
	self:Render(self.Dragging == nil)
	if not self.Dragging then
		Theme.Pop(self.ValueScale, 1.15)
	end
	self.OnChanged(Snapped)
end

function Slider.Step(self: Slider, Direction: number)
	local Props = self.Props
	local Amount = math.max(Props.Step, (Props.Max - Props.Min) * KEY_STEP_SHARE)
	self:Change(self.Value + Amount * math.sign(Direction))
end

function Slider.SetFocused(self: Slider, Focused: boolean)
	self.Focused = Focused
	self:RenderKnob()
end

function Slider.DragTo(self: Slider, X: number)
	local Left = self.Bar.AbsolutePosition.X
	local Width = math.max(self.Bar.AbsoluteSize.X, 1)
	local Alpha = math.clamp((X - Left) / Width, 0, 1)
	local Props = self.Props

	self:Change(Props.Min + Alpha * (Props.Max - Props.Min))
end

function Slider.BeginDrag(self: Slider, Input: InputObject)
	self.Dragging = Input
	self:RenderKnob()
	self:DragTo(Input.Position.X)

	table.insert(self.DragConnections, UserInputService.InputChanged:Connect(function(Changed: InputObject)
		local IsMouse = Changed.UserInputType == Enum.UserInputType.MouseMovement
			and Input.UserInputType == Enum.UserInputType.MouseButton1
		if IsMouse or Changed == Input then
			self:DragTo(Changed.Position.X)
		end
	end))
	table.insert(self.DragConnections, UserInputService.InputEnded:Connect(function(Ended: InputObject)
		if Ended == Input or Ended.UserInputType == Input.UserInputType then
			self:EndDrag()
		end
	end))
end

function Slider.EndDrag(self: Slider)
	if not self.Dragging then
		return
	end

	self.Dragging = nil
	for _, Connection in self.DragConnections do
		Connection:Disconnect()
	end
	table.clear(self.DragConnections)

	if self.Knob.Parent then
		self:RenderKnob()
	end
end

return Slider
