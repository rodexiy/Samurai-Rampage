local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- An on/off switch. The knob springs across and stretches while it moves.
local Toggle = {}
Toggle.__index = Toggle

local PADDING = 5
local STRETCH = 12

export type Toggle = typeof(setmetatable(
	{} :: {
		Instance: Frame,
		Value: boolean,
		Track: Frame,
		Knob: Frame,
		KnobSize: Vector2,
		State: TextLabel,
		OnChanged: (boolean) -> (),
	},
	Toggle
))

function Toggle.new(Value: boolean, OnChanged: (boolean) -> ()): Toggle
	local Container = Theme.Clone("Toggle") :: Frame
	local Track = Container:WaitForChild("Track") :: Frame
	local Knob = Track:WaitForChild("Knob") :: Frame

	local self = setmetatable({
		Instance = Container,
		Value = Value,
		Track = Track,
		Knob = Knob,
		KnobSize = Vector2.new(Knob.Size.X.Offset, Knob.Size.Y.Offset),
		State = Container:WaitForChild("State") :: TextLabel,
		OnChanged = OnChanged,
	}, Toggle)

	local HitArea = Track:WaitForChild("HitArea") :: TextButton
	HitArea.Activated:Connect(function()
		self:Activate()
	end)
	self:Render(false)

	return self
end

function Toggle.GetKnobPosition(self: Toggle): UDim2
	local Width = self.Track.Size.X.Offset
	local X = if self.Value then Width - self.KnobSize.X - PADDING else PADDING

	return UDim2.new(0, X, 0.5, 0)
end

function Toggle.Render(self: Toggle, Animate: boolean)
	local TrackColor = if self.Value then Theme.Accent else Theme.Track
	self.State.Text = if self.Value then "ON" else "OFF"
	self.State.TextColor3 = if self.Value then Theme.Text else Theme.SubText

	if not Animate then
		self.Knob.Position = self:GetKnobPosition()
		self.Track.BackgroundColor3 = TrackColor
		return
	end

	local Size = self.KnobSize
	local Stretched = UDim2.fromOffset(Size.X + STRETCH, Size.Y - 4)
	Theme.Tween(self.Knob, Theme.Fast, { Size = Stretched }).Completed:Once(function()
		Theme.Tween(self.Knob, Theme.Spring, { Size = UDim2.fromOffset(Size.X, Size.Y) })
	end)
	Theme.Tween(self.Knob, Theme.Spring, { Position = self:GetKnobPosition() })
	Theme.Tween(self.Track, Theme.Smooth, { BackgroundColor3 = TrackColor })

	self.State.TextTransparency = 1
	Theme.Tween(self.State, Theme.Smooth, { TextTransparency = 0 })
end

function Toggle.Set(self: Toggle, Value: boolean)
	if self.Value ~= Value then
		self.Value = Value
		self:Render(true)
	end
end

function Toggle.Change(self: Toggle, Value: boolean)
	if self.Value == Value then
		return
	end

	self:Set(Value)
	self.OnChanged(Value)
end

function Toggle.Step(self: Toggle, Direction: number)
	self:Change(Direction > 0)
end

function Toggle.Activate(self: Toggle)
	self:Change(not self.Value)
end

return Toggle
