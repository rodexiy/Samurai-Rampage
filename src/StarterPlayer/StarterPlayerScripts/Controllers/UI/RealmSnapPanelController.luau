local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local RealmSnapPanelController = Knit.CreateController({ Name = "RealmSnapPanelController" })
local Player = Players.LocalPlayer
local Settings
local ACTIVE_STROKE = Color3.fromRGB(65, 145, 255)
-- Scale of the panel relative to the Tools frame; it sits under the two visible rows of tools.
local PANEL_HEIGHT = 0.3
local PANEL_TOP = 0.62
local GridButton: ImageButton? = nil
local StepButton: ImageButton? = nil
local DefaultStroke = Color3.new(1, 1, 1)

local function SetLabel(Button: ImageButton?, Text: string, Active: boolean)
	if not Button then
		return
	end

	local Label = Button:FindFirstChild("Title") :: TextLabel?
	if Label then
		Label.Text = Text
	end
	local Stroke = Button:FindFirstChildWhichIsA("UIStroke")
	if Stroke then
		Stroke.Color = if Active then ACTIVE_STROKE else DefaultStroke
	end
end

local function Render()
	local Grid = Settings:GetGrid()
	SetLabel(GridButton, if Grid > 0 then "GRID\n" .. Grid else "GRID\nOFF", Grid > 0)
	SetLabel(StepButton, "ROT\n" .. Settings:GetRotationStep() .. "°", false)
end

local function CreateButton(Template: ImageButton, Name: string, Order: number, Parent: Instance): ImageButton
	local Button = Template:Clone()
	Button.Name = Name
	Button.LayoutOrder = Order
	-- Same scale as the Tools buttons, converted to the shorter panel.
	Button.Size = UDim2.new(Template.Size.X, UDim.new(Template.Size.Y.Scale / PANEL_HEIGHT, 0))
	Button.Visible = true
	local Icon = Button:FindFirstChild("Icon") :: GuiObject?
	if Icon then
		Icon.Visible = false
	end
	local Label = Button:FindFirstChild("Title") :: TextLabel?
	if Label then
		Label.Visible = true
		Label.Size = UDim2.fromScale(0.8, 0.7)
		Label.TextColor3 = Color3.new(1, 1, 1)
	end
	Button.Parent = Parent

	return Button
end

local function BuildPanel(Gui: ScreenGui)
	local Tools = Gui:WaitForChild("Tools") :: Frame
	local Content = Tools:WaitForChild("Content") :: Frame
	local Template = Content:WaitForChild("Delete") :: ImageButton
	local Reference = Content:WaitForChild("Back") :: ImageButton
	local ReferenceStroke = Reference:FindFirstChildWhichIsA("UIStroke")
	if ReferenceStroke then
		DefaultStroke = ReferenceStroke.Color
	end

	local Panel = Instance.new("Frame")
	Panel.Name = "Snap"
	Panel.BackgroundTransparency = 1
	Panel.Position = UDim2.fromScale(0, PANEL_TOP)
	Panel.Size = UDim2.fromScale(1, PANEL_HEIGHT)
	local Title = Tools:FindFirstChild("Title") :: TextLabel?
	if Title then
		local Copy = Title:Clone()
		Copy.Text = "SNAP"
		Copy.Size = UDim2.new(Title.Size.X, UDim.new(Title.Size.Y.Scale / PANEL_HEIGHT, 0))
		Copy.Position = UDim2.new(Title.Position.X, UDim.new(Title.Position.Y.Scale / PANEL_HEIGHT, 0))
		Copy.Parent = Panel
	end
	local Row = Instance.new("Frame")
	Row.Name = "Content"
	Row.BackgroundTransparency = 1
	Row.Size = UDim2.fromScale(1, 1)
	Row.Parent = Panel
	local Layout = (Content:FindFirstChildWhichIsA("UIListLayout") :: UIListLayout):Clone()
	Layout.Parent = Row

	GridButton = CreateButton(Template, "Grid", 1, Row)
	StepButton = CreateButton(Template, "RotationStep", 2, Row)
	;(GridButton :: ImageButton).Activated:Connect(function()
		Settings:CycleGrid()
	end)
	;(StepButton :: ImageButton).Activated:Connect(function()
		Settings:CycleRotationStep()
	end)
	Panel.Parent = Tools
	Render()
end

function RealmSnapPanelController.KnitInit()
	Settings = Knit.GetController("RealmBuildSettingsController")
end

function RealmSnapPanelController.KnitStart()
	Settings.Changed:Connect(Render)
	task.spawn(function()
		local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
		BuildPanel(PlayerGui:WaitForChild("RealmEdit") :: ScreenGui)
	end)
end

return RealmSnapPanelController
