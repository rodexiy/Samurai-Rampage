local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local MenuTutorialController = Knit.CreateController({ Name = "MenuTutorialController" })

export type Step = {
	Text: string | (() -> string),
	When: () -> boolean,
	Target: (() -> GuiObject?)?,
}

local Gui: ScreenGui?
local Hint: TextLabel
local Outline: Frame
local ActiveId: string?
local Connection: RBXScriptConnection?

local function CreateGui()
	local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local Screen = Instance.new("ScreenGui")
	Screen.Name = "MenuTutorial"
	Screen.DisplayOrder = 100
	Screen.ResetOnSpawn = false
	Screen.Enabled = false

	Hint = Instance.new("TextLabel")
	Hint.AnchorPoint = Vector2.new(0.5, 0)
	Hint.Position = UDim2.fromScale(0.5, 0.12)
	Hint.Size = UDim2.new(0.86, 0, 0, 52)
	Hint.BackgroundColor3 = Color3.fromRGB(24, 21, 18)
	Hint.BackgroundTransparency = 0.1
	Hint.Font = Enum.Font.GothamMedium
	Hint.TextColor3 = Color3.fromRGB(255, 238, 198)
	Hint.TextSize = 16
	Hint.TextWrapped = true
	Hint.Parent = Screen

	local Limit = Instance.new("UISizeConstraint")
	Limit.MaxSize = Vector2.new(450, 65)
	Limit.Parent = Hint

	Outline = Instance.new("Frame")
	Outline.BackgroundTransparency = 1
	Outline.Visible = false
	Outline.Parent = Screen

	local Stroke = Instance.new("UIStroke")
	Stroke.Color = Color3.fromRGB(245, 197, 98)
	Stroke.Thickness = 3
	Stroke.Parent = Outline

	Screen.Parent = PlayerGui
	Gui = Screen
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
	if Gui then
		Gui.Enabled = false
	end
end

function MenuTutorialController:Start(Id: string, Steps: { Step })
	if ActiveId then
		self:Stop(ActiveId)
	end
	if not Gui then
		CreateGui()
	end

	local Screen = assert(Gui, "Menu tutorial GUI was not created")
	ActiveId = Id
	Connection = RunService.PreRender:Connect(function()
		local Step: Step? = nil
		for _, Candidate in Steps do
			if Candidate.When() then
				Step = Candidate
				break
			end
		end
		Screen.Enabled = Step ~= nil
		if not Step then
			return
		end

		Hint.Text = if typeof(Step.Text) == "function" then Step.Text() else Step.Text
		local Target = Step.Target and Step.Target()
		Outline.Visible = Target ~= nil and Target.Visible and Target.AbsoluteSize.Magnitude > 0
		if Target and Outline.Visible then
			local Position, Size = Target.AbsolutePosition, Target.AbsoluteSize
			Outline.Position = UDim2.fromOffset(Position.X - 2, Position.Y - 2)
			Outline.Size = UDim2.fromOffset(Size.X + 4, Size.Y + 4)
		end
	end)
end

return MenuTutorialController
