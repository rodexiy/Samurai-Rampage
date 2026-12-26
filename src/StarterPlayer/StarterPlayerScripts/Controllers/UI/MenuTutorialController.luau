local GamepadService = game:GetService("GamepadService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local MenuTutorialController = Knit.CreateController({ Name = "MenuTutorialController" })

export type Step = {
	Text: string | (() -> string),
	When: () -> boolean,
	Target: (() -> GuiObject?)?,
	VerticalInset: number?,
	Advance: (() -> ())?,
	Controls: (() -> { ControlBindings.Binding }?)?,
}

local Gui: ScreenGui?
local Card: Frame
local Hint: TextLabel
local HintSize: UDim2
local NextButton: TextButton
local Shade: Frame
local Outline: Frame
local Stroke: UIStroke?
local ActiveId: string?
local Current: Step?
local Connection: RBXScriptConnection?
local PreviousSelection: GuiObject?
local Controls: { ControlBindings.Binding }?
local Hints
local Localization

local function SetRect(Frame: Frame, X: number, Y: number, Width: number, Height: number)
	Frame.Position = UDim2.fromOffset(X, Y)
	Frame.Size = UDim2.fromOffset(Width, Height)
end

local function Focus(Target: GuiObject?, Step: Step)
	local Screen = Gui :: ScreenGui
	local View = Screen.AbsoluteSize
	local Width, Height = Card.AbsoluteSize.X, Card.AbsoluteSize.Y
	local X, Y = View.X / 2, math.max(48, View.Y * 0.12)
	if not Target or not Target.Visible or Target.AbsoluteSize.X <= 0 or Target.AbsoluteSize.Y <= 0 then
		Shade.Visible = false
		Card.Position = UDim2.fromOffset(X, Y)
		return
	end

	-- Menu, editor and topbar use different screen insets.
	local Position = Target.AbsolutePosition - Screen.AbsolutePosition
	local Size = Target.AbsoluteSize
	local PaddingY = if Step.VerticalInset then -Size.Y * Step.VerticalInset else 4
	local Left = math.clamp(math.floor(Position.X) - 4, 0, View.X)
	local Top = math.clamp(math.floor(Position.Y - PaddingY), 0, View.Y)
	local Right = math.clamp(math.ceil(Position.X + Size.X) + 4, 0, View.X)
	local Bottom = math.clamp(math.ceil(Position.Y + Size.Y + PaddingY), 0, View.Y)
	if Left >= Right or Top >= Bottom then
		Shade.Visible = false
		Card.Position = UDim2.fromOffset(X, Y)
		return
	end

	SetRect(Shade.Top, 0, 0, View.X, Top)
	SetRect(Shade.Bottom, 0, Bottom, View.X, View.Y - Bottom)
	SetRect(Shade.Left, 0, Top, Left, Bottom - Top)
	SetRect(Shade.Right, Right, Top, View.X - Right, Bottom - Top)
	SetRect(Outline, Left, Top, Right - Left, Bottom - Top)
	if Stroke then
		Stroke.Thickness = 2 / math.min(Right - Left, Bottom - Top)
	end
	Shade.Active = Step.Advance ~= nil
	Shade.Visible = true

	if Y + Height + 10 > Top and Y < Bottom + 10 and X + Width / 2 > Left and X - Width / 2 < Right then
		if Left >= Width + 20 then
			X = Left / 2
		elseif View.X - Right >= Width + 20 then
			X = (Right + View.X) / 2
		elseif Top >= Height + 16 then
			Y = Top - Height - 10
		else
			Y = math.min(Bottom + 10, View.Y - Height - 6)
		end
	end
	Card.Position = UDim2.fromOffset(X, Y)
end

local function Show(Step: Step?)
	if not Gui then
		return
	end

	Current = Step
	local Manual = Step ~= nil and Step.Advance ~= nil
	local WantFocus = Manual and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		and not GamepadService.GamepadCursorEnabled and not GuiService.MenuIsOpen
	if WantFocus and GuiService.SelectedObject ~= NextButton then
		PreviousSelection = GuiService.SelectedObject
		NextButton.Visible = true
		NextButton.Selectable = true
		Gui.Enabled = true
		GuiService.SelectedObject = NextButton
	elseif not WantFocus and GuiService.SelectedObject == NextButton then
		GuiService.SelectedObject = if PreviousSelection and PreviousSelection.Parent then PreviousSelection else nil
		PreviousSelection = nil
	end
	local NextControls = if Step and Step.Controls then Step.Controls() else nil
	if Controls ~= NextControls then
		Controls = NextControls
		if Controls then
			Hints:Set("MenuTutorial", Controls, { Priority = 21 })
		else
			Hints:Clear("MenuTutorial")
		end
	end
	Gui.Enabled = Step ~= nil
	if not Step then
		return
	end

	NextButton.Visible = Manual
	Hint.Size = HintSize - UDim2.fromOffset(if Manual then NextButton.Size.X.Offset + 14 else 0, 0)
	Hint.Text = Localization:Translate(if typeof(Step.Text) == "function" then Step.Text() else Step.Text)
	Focus(if Step.Target then Step.Target() else nil, Step)
end

function MenuTutorialController:Stop(Id: string)
	if Id ~= ActiveId then
		return
	end

	ActiveId = nil
	if Connection then
		Connection:Disconnect()
		Connection = nil
	end
	Show(nil)
end

function MenuTutorialController:Start(Id: string, Steps: { Step })
	if ActiveId then
		self:Stop(ActiveId)
	end

	ActiveId = Id
	Connection = RunService.PreRender:Connect(function()
		for _, Step in Steps do
			if Step.When() then
				Show(Step)
				return
			end
		end
		Show(nil)
	end)
end

local function BindGui()
	local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local Screen = PlayerGui:WaitForChild("MenuTutorial") :: ScreenGui
	Card = Screen:WaitForChild("Card") :: Frame
	Hint = Card:WaitForChild("Hint") :: TextLabel
	HintSize = Hint.Size
	NextButton = Card:WaitForChild("Next") :: TextButton
	Shade = Screen:WaitForChild("Shade") :: Frame
	Outline = Shade:WaitForChild("Outline") :: Frame
	Stroke = Outline:FindFirstChildWhichIsA("UIStroke")

	NextButton.Activated:Connect(function()
		local Step = Current
		if Step and Step.Advance and Step.When() then
			Current = nil
			Step.Advance()
		end
	end)

	Screen.Enabled = false
	Gui = Screen
end

function MenuTutorialController.KnitInit()
	Hints = Knit.GetController("ControlHintsController")
	Localization = Knit.GetController("LocalizationController")
end

function MenuTutorialController.KnitStart()
	-- StarterGui copies the tutorial after the first character spawns.
	task.defer(BindGui)
end

return MenuTutorialController
