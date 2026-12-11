local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

-- Colors, motion and helpers shared by the UI components. The components' look lives in
-- Studio, under ReplicatedStorage.Assets.UIComponents; the code only clones and animates it.
local Theme = {}

export type Control = {
	Instance: GuiObject,
	-- Shows a value without reporting a change.
	Set: (self: any, Value: any) -> (),
	-- Left or right on a gamepad or keyboard.
	Step: (self: any, Direction: number) -> (),
	-- The confirm button, or a tap on the row.
	Activate: ((self: any) -> ())?,
	-- Up or down while the control holds focus. Returns true when it used the input.
	Navigate: ((self: any, Direction: number) -> boolean)?,
	-- The back button. Returns true when it closed something.
	Cancel: ((self: any) -> boolean)?,
	-- The row holding the control gained or lost focus.
	SetFocused: ((self: any, Focused: boolean) -> ())?,
}

Theme.Surface = Color3.fromRGB(28, 28, 28)
Theme.SurfaceRaised = Color3.fromRGB(42, 42, 42)
Theme.Track = Color3.fromRGB(64, 64, 64)
Theme.Text = Color3.fromRGB(240, 240, 240)
Theme.SubText = Color3.fromRGB(150, 150, 150)
Theme.Accent = Color3.fromRGB(255, 205, 90)
Theme.AccentText = Color3.fromRGB(20, 20, 20)
Theme.Danger = Color3.fromRGB(235, 87, 87)

Theme.Fast = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
Theme.Smooth = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
Theme.Spring = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Clones a component's template from Studio.
function Theme.Clone(Name: string): GuiObject
	local Folder = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("UIComponents")

	return (Folder:WaitForChild(Name) :: GuiObject):Clone()
end

function Theme.Tween(Object: Instance, Info: TweenInfo, Goal: { [string]: any }): Tween
	local Tween = TweenService:Create(Object, Info, Goal)
	Tween:Play()

	return Tween
end

-- A quick squash that settles back to full size, for presses and value changes.
function Theme.Pop(Scale: UIScale, From: number?)
	Scale.Scale = From or 0.85
	Theme.Tween(Scale, Theme.Spring, { Scale = 1 })
end

return Theme
