local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- Shows the input bound to an action. Activating it asks for a new input: the outline pulses until
-- the player presses one, and a refused input shakes the button.
local KeybindButton = {}
KeybindButton.__index = KeybindButton

export type Input = Enum.KeyCode | Enum.UserInputType
export type Params = {
	Value: Input?,
	-- Draws an input's icon, so the component does not need to know the input atlas.
	Render: (Image: ImageLabel, Input: Input) -> (),
}

local PULSE = TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local SHAKE = TweenInfo.new(0.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true)
local SHAKE_OFFSET = 8
local REJECT_TIME = 0.9
local LISTEN_TEXT = "PRESS A KEY"
local IDLE_COLOR = Color3.fromRGB(52, 52, 52)
local FOCUSED_COLOR = Color3.fromRGB(70, 70, 70)

export type KeybindButton = typeof(setmetatable(
	{} :: {
		Instance: Frame,
		Value: Input?,
		Button: TextButton,
		Stroke: UIStroke,
		Icon: ImageLabel,
		Label: TextLabel,
		Render: (ImageLabel, Input) -> (),
		OnActivate: () -> (),
		OnCancel: (() -> ())?,
		Listening: boolean,
		Focused: boolean,
		Pulse: Tween?,
		RejectToken: number,
	},
	KeybindButton
))

function KeybindButton.new(Params: Params, OnActivate: () -> ()): KeybindButton
	local Container = Theme.Clone("Keybind") :: Frame
	local Button = Container:WaitForChild("Button") :: TextButton

	local self = setmetatable({
		Instance = Container,
		Value = Params.Value,
		Button = Button,
		Stroke = Button:FindFirstChildWhichIsA("UIStroke") :: UIStroke,
		Icon = Button:WaitForChild("Icon") :: ImageLabel,
		Label = Button:WaitForChild("Label") :: TextLabel,
		Render = Params.Render,
		OnActivate = OnActivate,
		OnCancel = nil,
		Listening = false,
		Focused = false,
		Pulse = nil,
		RejectToken = 0,
	}, KeybindButton)

	Button.Activated:Connect(function()
		if not self.Listening then
			self:Activate()
		end
	end)
	Button.MouseEnter:Connect(function()
		self:RenderColor(true)
	end)
	Button.MouseLeave:Connect(function()
		self:RenderColor(self.Focused)
	end)
	self:RenderValue()

	return self
end

function KeybindButton.RenderValue(self: KeybindButton)
	if self.Value then
		self.Render(self.Icon, self.Value)
	else
		self.Icon.Image = ""
	end
end

function KeybindButton.RenderColor(self: KeybindButton, Highlighted: boolean)
	local Color = if self.Listening or Highlighted then FOCUSED_COLOR else IDLE_COLOR
	Theme.Tween(self.Button, Theme.Fast, { BackgroundColor3 = Color })
end

-- Swaps the icon for a text, or back when Text is nil.
function KeybindButton.ShowText(self: KeybindButton, Text: string?, Color: Color3?)
	if Text then
		self.Label.Text = Text
		self.Label.TextColor3 = Color or Theme.Accent
	end

	local Transparency = if Text then 0 else 1
	Theme.Tween(self.Label, Theme.Fast, { TextTransparency = Transparency })
	for _, Child in self.Label:GetChildren() do
		if Child:IsA("UIStroke") and Child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			Theme.Tween(Child, Theme.Fast, { Transparency = Transparency })
		end
	end
	Theme.Tween(self.Icon, Theme.Fast, { ImageTransparency = 1 - Transparency })
end

function KeybindButton.Set(self: KeybindButton, Value: Input?)
	if self.Value == Value then
		return
	end

	self.Value = Value
	self:RenderValue()
end

function KeybindButton.Step(_self: KeybindButton, _Direction: number) end

function KeybindButton.Activate(self: KeybindButton)
	self.OnActivate()
end

-- Shows the waiting state: a pulsing outline and a prompt in place of the icon.
function KeybindButton.SetListening(self: KeybindButton, Listening: boolean)
	if self.Listening == Listening then
		return
	end

	self.Listening = Listening
	self.RejectToken += 1
	if self.Pulse then
		self.Pulse:Cancel()
		self.Pulse = nil
	end

	self:RenderColor(self.Focused)
	self:ShowText(if Listening then LISTEN_TEXT else nil)
	self.Stroke.Color = Theme.Accent
	if Listening then
		self.Stroke.Transparency = 0
		self.Pulse = Theme.Tween(self.Stroke, PULSE, { Transparency = 0.75 })
	else
		Theme.Tween(self.Stroke, Theme.Fast, { Transparency = 1 })
	end
end

-- Shakes the button and shows why an input was refused, then goes back to what it showed before.
function KeybindButton.Reject(self: KeybindButton, Text: string)
	self.RejectToken += 1
	local Token = self.RejectToken
	self:ShowText(Text, Theme.Danger)
	self.Stroke.Color = Theme.Danger

	local Button = self.Button
	Button.Position = UDim2.new(1, -SHAKE_OFFSET, 0.5, 0)
	Theme.Tween(Button, SHAKE, { Position = UDim2.new(1, SHAKE_OFFSET, 0.5, 0) }).Completed:Once(function()
		Button.Position = UDim2.fromScale(1, 0.5)
	end)

	task.delay(REJECT_TIME, function()
		if Token == self.RejectToken then
			self.Stroke.Color = Theme.Accent
			self:ShowText(if self.Listening then LISTEN_TEXT else nil)
		end
	end)
end

-- Whether a screen position is over the button.
function KeybindButton.Contains(self: KeybindButton, Position: Vector2): boolean
	local Min = self.Button.AbsolutePosition
	local Max = Min + self.Button.AbsoluteSize

	return Position.X >= Min.X and Position.Y >= Min.Y and Position.X <= Max.X and Position.Y <= Max.Y
end

function KeybindButton.SetFocused(self: KeybindButton, Focused: boolean)
	self.Focused = Focused
	self:RenderColor(Focused)
end

-- The back button, or focus moving away, stops waiting for an input.
function KeybindButton.Cancel(self: KeybindButton): boolean
	if not self.Listening then
		return false
	end

	if self.OnCancel then
		self.OnCancel()
	end
	self:SetListening(false)
	return true
end

return KeybindButton
