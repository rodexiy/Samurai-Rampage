local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)

local RealmBuildSettingsController = Knit.CreateController({ Name = "RealmBuildSettingsController" })
local Changed = Instance.new("BindableEvent")
RealmBuildSettingsController.Changed = Changed.Event

local ACTION = "RealmBuildSettingsShortcuts"
local Editor
local Grid = 0
local RotationStep = Building.RotationSteps[1]

-- Grid size in studs; 0 means free placement.
function RealmBuildSettingsController:GetGrid(): number
	return Grid
end

function RealmBuildSettingsController:GetRotationStep(): number
	return RotationStep
end

function RealmBuildSettingsController:SetGrid(Value: number)
	if Value == Grid or not Building.IsGridSize(Value) then
		return
	end

	Grid = Value
	Changed:Fire()
end

function RealmBuildSettingsController:SetRotationStep(Value: number)
	if Value == RotationStep or not table.find(Building.RotationSteps, Value) then
		return
	end

	RotationStep = Value
	Changed:Fire()
end

-- Off -> each grid size -> Off.
function RealmBuildSettingsController:CycleGrid()
	local Index = table.find(Building.GridSizes, Grid) or 0
	self:SetGrid(Building.GridSizes[Index + 1] or 0)
end

function RealmBuildSettingsController:CycleRotationStep()
	local Index = table.find(Building.RotationSteps, RotationStep) or 0
	self:SetRotationStep(Building.RotationSteps[Index + 1] or Building.RotationSteps[1])
end

-- Rounds a distance to the active grid; free placement keeps it unchanged.
function RealmBuildSettingsController:SnapDistance(Distance: number): number
	if Grid <= 0 then
		return Distance
	end

	return math.round(Distance / Grid) * Grid
end

local function Shortcut(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if not Editor:IsOpen() or UserInputService:GetFocusedTextBox() then
		return Enum.ContextActionResult.Pass
	end
	if State == Enum.UserInputState.Begin then
		if Input.KeyCode == Enum.KeyCode.G then
			RealmBuildSettingsController:CycleGrid()
		elseif Input.KeyCode == Enum.KeyCode.T then
			RealmBuildSettingsController:CycleRotationStep()
		end
	end

	return Enum.ContextActionResult.Sink
end

local function BindShortcuts(Open: boolean)
	if Open then
		ContextActionService:BindActionAtPriority(ACTION, Shortcut, false, Enum.ContextActionPriority.High.Value + 200,
			Enum.KeyCode.G, Enum.KeyCode.T)
	else
		ContextActionService:UnbindAction(ACTION)
	end
end

function RealmBuildSettingsController.KnitInit()
	Editor = Knit.GetController("RealmEditorController")
end

function RealmBuildSettingsController.KnitStart()
	Editor.Changed:Connect(BindShortcuts)
	BindShortcuts(Editor:IsOpen())
end

return RealmBuildSettingsController
