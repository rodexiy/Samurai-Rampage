local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local FishingMinigame = require(ReplicatedStorage.Shared.FishingMinigame)
local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- Draws the fishing UI (ReplicatedStorage.Assets.UIS.Fishing): the cast power meter, the bite
-- alert, the reeling minigame, hints, results and the touch button. It holds no fishing logic;
-- FishingController tells it what to show.
local FishingUIController = Knit.CreateController({ Name = "FishingUIController" })

type View = {
	Gui: ScreenGui,
	Root: Frame,
	Fit: UIScale,
	Power: Frame,
	PowerFill: Frame,
	Alert: TextLabel,
	Panel: Frame,
	Bar: Frame,
	Fish: TextLabel,
	FishScale: UIScale,
	ProgressFill: Frame,
	FishName: TextLabel,
	Hint: TextLabel,
	Result: TextLabel,
	UseButton: TextButton,
	UseLabel: TextLabel,
}

local REFERENCE_HEIGHT = 1080
local TOUCH_REFERENCE_HEIGHT = 760
local RESULT_TIME = 2.2
local LOW_PROGRESS = Color3.fromRGB(235, 87, 87)
local MID_PROGRESS = Color3.fromRGB(240, 200, 80)
local HIGH_PROGRESS = Color3.fromRGB(110, 210, 95)
local CAUGHT_COLOR = Color3.fromRGB(150, 230, 120)
local ESCAPED_COLOR = Color3.fromRGB(235, 120, 110)
local SHAKE_DEGREES = 12

local Player = Players.LocalPlayer
local InputGlyphController

local View: View
local ResultToken = 0

local function GetScale(Object: Instance): UIScale
	return Object:FindFirstChildWhichIsA("UIScale") :: UIScale
end

-- Scales the centered root from a reference height and sizes it so it still covers the screen.
local function Fit()
	local Camera = workspace.CurrentCamera
	local Screen = if Camera then Camera.ViewportSize else View.Gui.AbsoluteSize
	if Screen.Y <= 0 then
		return
	end

	local Touch = InputGlyphController:GetDevice() == "Touch"
	local Scale = Screen.Y / (if Touch then TOUCH_REFERENCE_HEIGHT else REFERENCE_HEIGHT)
	View.Fit.Scale = Scale
	View.Root.Size = UDim2.fromOffset(Screen.X / Scale, Screen.Y / Scale)
end

local function ProgressColor(Progress: number): Color3
	if Progress < 0.5 then
		return LOW_PROGRESS:Lerp(MID_PROGRESS, Progress / 0.5)
	end

	return MID_PROGRESS:Lerp(HIGH_PROGRESS, (Progress - 0.5) / 0.5)
end

local function Bind(Gui: ScreenGui): View
	local Root = Gui:WaitForChild("Root") :: Frame
	local Power = Root:WaitForChild("Power") :: Frame
	local Panel = Root:WaitForChild("Minigame") :: Frame
	local Track = Panel:WaitForChild("Track") :: Frame
	local Fish = Track:WaitForChild("Fish") :: TextLabel
	local Button = Root:WaitForChild("UseButton") :: TextButton

	return {
		Gui = Gui,
		Root = Root,
		Fit = Root:WaitForChild("Fit") :: UIScale,
		Power = Power,
		PowerFill = (Power:WaitForChild("Track") :: Frame):WaitForChild("Fill") :: Frame,
		Alert = Root:WaitForChild("Alert") :: TextLabel,
		Panel = Panel,
		Bar = Track:WaitForChild("Bar") :: Frame,
		Fish = Fish,
		FishScale = GetScale(Fish),
		ProgressFill = (Panel:WaitForChild("Progress") :: Frame):WaitForChild("Fill") :: Frame,
		FishName = Panel:WaitForChild("FishName") :: TextLabel,
		Hint = Root:WaitForChild("Hint") :: TextLabel,
		Result = Root:WaitForChild("Result") :: TextLabel,
		UseButton = Button,
		UseLabel = Button:WaitForChild("Label") :: TextLabel,
	}
end

function FishingUIController:GetUseButton(): TextButton
	return View.UseButton
end

function FishingUIController:SetHint(Text: string?)
	View.Hint.Visible = Text ~= nil
	View.Hint.Text = Text or ""
end

-- The touch button only shows on touch devices, with the action it will take.
function FishingUIController:SetUseButton(Label: string?)
	local Visible = Label ~= nil and InputGlyphController:GetDevice() == "Touch"
	if Visible and not View.UseButton.Visible then
		Theme.Pop(GetScale(View.UseButton))
	end
	View.UseButton.Visible = Visible
	View.UseLabel.Text = Label or ""
end

function FishingUIController:PressUseButton()
	if View.UseButton.Visible then
		Theme.Pop(GetScale(View.UseButton), 0.9)
	end
end

-- Shows the cast meter filled to Power (0-1), or hides it with nil.
function FishingUIController:SetPower(Power: number?)
	if Power and not View.Power.Visible then
		Theme.Pop(GetScale(View.Power))
	end
	View.Power.Visible = Power ~= nil
	View.PowerFill.Size = UDim2.fromScale(1, Power or 0)
end

function FishingUIController:SetAlert(Visible: boolean)
	if Visible and not View.Alert.Visible then
		Theme.Pop(GetScale(View.Alert), 0.3)
	end
	View.Alert.Visible = Visible
end

function FishingUIController:OpenMinigame(FishName: string)
	View.FishName.Text = FishName
	View.Panel.Visible = true
	View.Fish.Size = UDim2.fromScale(1, FishingConfig.Minigame.FishSize)
	View.Bar.Size = UDim2.new(1, -8, FishingConfig.Minigame.BarSize, 0)
	Theme.Pop(GetScale(View.Panel), 0.6)
end

function FishingUIController:UpdateMinigame(State: FishingMinigame.State)
	local Fish = FishingMinigame.GetFishPosition(State)
	View.Bar.Position = UDim2.fromScale(0.5, 1 - State.BarPosition)
	View.Fish.Position = UDim2.fromScale(0.5, 1 - Fish)
	-- The fish wriggles harder while it is outside the bar.
	local Wiggle = math.sin(State.Elapsed * (if State.InBar then 10 else 24))
	View.Fish.Rotation = Wiggle * (if State.InBar then SHAKE_DEGREES * 0.4 else SHAKE_DEGREES)
	View.FishScale.Scale = if State.InBar then 1.1 else 1
	View.ProgressFill.Size = UDim2.fromScale(1, State.Progress)
	View.ProgressFill.BackgroundColor3 = ProgressColor(State.Progress)
end

function FishingUIController:CloseMinigame()
	View.Panel.Visible = false
end

function FishingUIController:ShowResult(Caught: boolean, FishName: string?)
	ResultToken += 1
	local Token = ResultToken
	View.Result.Text = if Caught then `You caught a {FishName or "fish"}!` else "The fish got away..."
	View.Result.TextColor3 = if Caught then CAUGHT_COLOR else ESCAPED_COLOR
	View.Result.Visible = true
	Theme.Pop(GetScale(View.Result), 0.5)

	task.delay(RESULT_TIME, function()
		if ResultToken == Token then
			View.Result.Visible = false
		end
	end)
end

-- Hides everything except a result message that is still showing.
function FishingUIController:HideAll()
	self:SetHint(nil)
	self:SetUseButton(nil)
	self:SetPower(nil)
	self:SetAlert(false)
	self:CloseMinigame()
end

-- The view is bound here so other controllers can use it from their KnitStart.
function FishingUIController.KnitInit()
	InputGlyphController = Knit.GetController("InputGlyphController")

	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	View = Bind(PlayerGui:WaitForChild("Fishing") :: ScreenGui)
end

function FishingUIController.KnitStart()
	Fit()
	local Camera = workspace.CurrentCamera
	if Camera then
		Camera:GetPropertyChangedSignal("ViewportSize"):Connect(Fit)
	end
	InputGlyphController.Changed:Connect(Fit)
end

return FishingUIController
