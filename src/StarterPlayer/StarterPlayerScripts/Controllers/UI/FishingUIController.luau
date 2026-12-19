local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local FishingMinigame = require(ReplicatedStorage.Shared.FishingMinigame)
local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- Draws the cast meter, bite alert, reeling minigame, hints and results from StarterGui.Fishing.
local FishingUIController = Knit.CreateController({ Name = "FishingUIController" })

type View = {
	Power: Frame,
	PowerFill: Frame,
	Alert: TextLabel,
	Panel: Frame,
	Bar: Frame,
	FishMarker: Frame,
	FishIcon: ImageLabel,
	ProgressFill: Frame,
	Hint: TextLabel,
	Result: TextLabel,
}

local RESULT_TIME = 2.2
local LOW_PROGRESS = Color3.fromRGB(235, 87, 87)
local MID_PROGRESS = Color3.fromRGB(240, 200, 80)
local HIGH_PROGRESS = Color3.fromRGB(110, 210, 95)
local CAUGHT_COLOR = Color3.fromRGB(150, 230, 120)
local ESCAPED_COLOR = Color3.fromRGB(235, 120, 110)
local SHAKE_DEGREES = 12

local Player = Players.LocalPlayer

local View: View
local RestingSizes: { [GuiObject]: UDim2 } = {}
local ResultToken = 0
local PreviousFishPosition: number?
local FishFacingDown = false

local function ScaleSize(Size: UDim2, Scale: number): UDim2
	return UDim2.fromScale(Size.X.Scale * Scale, Size.Y.Scale * Scale)
end

local function Pop(Object: GuiObject, From: number)
	local Size = RestingSizes[Object]
	Object.Size = ScaleSize(Size, From)
	Theme.Tween(Object, Theme.Spring, { Size = Size })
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
	local FishMarker = Track:WaitForChild("Fish") :: Frame

	return {
		Power = Power,
		PowerFill = (Power:WaitForChild("Track") :: Frame):WaitForChild("Fill") :: Frame,
		Alert = Root:WaitForChild("Alert") :: TextLabel,
		Panel = Panel,
		Bar = Track:WaitForChild("Bar") :: Frame,
		FishMarker = FishMarker,
		FishIcon = FishMarker:WaitForChild("Fish") :: ImageLabel,
		ProgressFill = (Panel:WaitForChild("Progress") :: Frame):WaitForChild("Fill") :: Frame,
		Hint = Root:WaitForChild("Hint") :: TextLabel,
		Result = Root:WaitForChild("Result") :: TextLabel,
	}
end

function FishingUIController:SetHint(Text: string?)
	View.Hint.Visible = Text ~= nil
	View.Hint.Text = Text or ""
end

-- Shows the cast meter filled to Power (0-1), or hides it with nil.
function FishingUIController:SetPower(Power: number?)
	if Power and not View.Power.Visible then
		Pop(View.Power, 0.85)
	end
	View.Power.Visible = Power ~= nil
	View.PowerFill.Size = UDim2.fromScale(1, Power or 0)
end

function FishingUIController:SetAlert(Visible: boolean)
	if Visible and not View.Alert.Visible then
		Pop(View.Alert, 0.3)
	end
	View.Alert.Visible = Visible
end

function FishingUIController:OpenMinigame()
	View.Bar.Size = UDim2.fromScale(View.Bar.Size.X.Scale, FishingConfig.Minigame.BarSize)
	View.Panel.Visible = true
	Pop(View.Panel, 0.6)
end

function FishingUIController:UpdateMinigame(State: FishingMinigame.State)
	local Fish = FishingMinigame.GetFishPosition(State)
	if PreviousFishPosition and Fish ~= PreviousFishPosition then
		FishFacingDown = Fish < PreviousFishPosition
	end
	PreviousFishPosition = Fish

	local Marker = View.FishMarker
	local MarkerOffset = Marker.Size.Y.Scale * (0.5 - Marker.AnchorPoint.Y)
	View.Bar.Position = UDim2.fromScale(View.Bar.Position.X.Scale, 1 - State.BarPosition)
	Marker.Position = UDim2.fromScale(Marker.Position.X.Scale, 1 - Fish - MarkerOffset)

	-- The fish wriggles harder while it is outside the bar.
	local Wiggle = math.sin(State.Elapsed * (if State.InBar then 10 else 24))
	local Facing = if FishFacingDown then 180 else 0
	View.FishIcon.Rotation = Facing + Wiggle * (if State.InBar then SHAKE_DEGREES * 0.4 else SHAKE_DEGREES)
	View.FishIcon.Size = ScaleSize(RestingSizes[View.FishIcon], if State.InBar then 1.1 else 1)
	View.ProgressFill.Size = UDim2.fromScale(1, State.Progress)
	View.ProgressFill.BackgroundColor3 = ProgressColor(State.Progress)
end

function FishingUIController:CloseMinigame()
	View.Panel.Visible = false
	PreviousFishPosition = nil
	FishFacingDown = false
end

function FishingUIController:ShowResult(Outcome: FishingMinigame.CatchOutcome, FishName: string?)
	ResultToken += 1
	local Token = ResultToken
	View.Result.Text = if Outcome == "Caught" then `You caught {FishName or "a fish"}!`
		elseif Outcome == "InventoryFull" then "Inventory full. Couldn't keep the fish."
		else "The fish got away..."
	View.Result.TextColor3 = if Outcome == "Caught" then CAUGHT_COLOR else ESCAPED_COLOR
	View.Result.Visible = true
	Pop(View.Result, 0.5)

	task.delay(RESULT_TIME, function()
		if ResultToken == Token then
			View.Result.Visible = false
		end
	end)
end

-- Hides everything except a result message that is still showing.
function FishingUIController:HideAll()
	self:SetHint(nil)
	self:SetPower(nil)
	self:SetAlert(false)
	self:CloseMinigame()
end

function FishingUIController:BindUI()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	View = Bind(PlayerGui:WaitForChild("Fishing") :: ScreenGui)
	for _, Object in { View.Power, View.Alert, View.Panel, View.Result, View.FishIcon } do
		RestingSizes[Object] = Object.Size
	end

	self:HideAll()
end

return FishingUIController
