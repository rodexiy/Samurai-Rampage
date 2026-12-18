local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local QuestController = Knit.CreateController({ Name = "QuestController" })

local TAG = "FirstMissionTarget"
type Target = { Role: string, Label: string, Position: Vector3, Highlight: boolean? }
type State = { Name: string, Targets: { Target }, EquipItem: string? }
type Display = { Name: string, Source: Instance?, Highlight: Highlight? }

local Player = Players.LocalPlayer
local Displays: { [string]: Display } = {}
local State: State?
local QuestTargets
local Inventory
local MenuTutorial

local function RemoveDisplay(Role: string)
	local Display = Displays[Role]
	if Display then
		QuestTargets:RemoveTarget(Display.Name)
		if Display.Highlight then
			Display.Highlight:Destroy()
		end
		Displays[Role] = nil
	end
end

local function FindSource(Role: string): Instance?
	for _, Model in CollectionService:GetTagged(TAG) do
		if Model:GetAttribute("FirstMissionRole") == Role and Model:IsDescendantOf(workspace)
			and LayerUtil.CanLocalPlayerSee(Model) then
			return Model
		end
	end
	return nil
end

local function RefreshTargets()
	if not State then
		return
	end

	for _, Target in State.Targets do
		local Role = Target.Role
		local Source = FindSource(Role)
		local Display = Displays[Role]
		if Display and Display.Source == Source then
			continue
		end
		RemoveDisplay(Role)

		local Name = State.Name .. "_" .. Role
		local Options = {
			Group = State.Name,
			WorldIconOnly = true,
			CompassLabel = Target.Label,
			WorldStudsOffset = Vector3.yAxis * 3,
		}
		if Source then
			local Adornee = if Source:IsA("Model") then Source.PrimaryPart else Source
			if Adornee then
				QuestTargets:CreateTarget(Name, Adornee, Options)
			else
				QuestTargets:CreateTargetAtPosition(Name, Target.Position, Options)
			end
		else
			QuestTargets:CreateTargetAtPosition(Name, Target.Position, Options)
		end

		local Highlight: Highlight? = nil
		if Target.Highlight and Source then
			Highlight = Instance.new("Highlight")
			Highlight.Adornee = Source
			Highlight.FillTransparency = 0.7
			Highlight.OutlineColor = Color3.fromRGB(255, 220, 140)
			Highlight.Parent = Source
		end
		Displays[Role] = { Name = Name, Source = Source, Highlight = Highlight }
	end
end

local function ShowInventoryLesson(ItemId: string)
	MenuTutorial:Start("FirstMission", {
		{
			Text = function(): string
				local Device = UserInputService.PreferredInput
				if Device == Enum.PreferredInput.Touch then
					return "Tap Actions and choose Inventory."
				elseif Device == Enum.PreferredInput.Gamepad then
					return "Hold L1 / LB, choose Inventory, then release the button."
				end
				return "Press Tab to open the action wheel, then choose Inventory."
			end,
			When = function(): boolean
				return not Inventory:IsOpen()
			end,
		},
		{
			Text = "Open the Items tab.",
			When = function(): boolean
				return Inventory:GetCurrentTab() ~= "Items"
			end,
			Target = function(): GuiObject?
				return Inventory:GetTutorialTarget("Items")
			end,
		},
		{
			Text = "Select the Basic Katana you recovered.",
			When = function(): boolean
				return Inventory:GetSelected() ~= Inventory:GetTutorialTarget(ItemId) or Inventory:GetSelected() == nil
			end,
			Target = function(): GuiObject?
				return Inventory:GetTutorialTarget(ItemId)
			end,
		},
		{
			Text = "Select Equip to put the katana in your weapon slot.",
			When = function(): boolean
				return true
			end,
			Target = function(): GuiObject?
				return Inventory:GetTutorialTarget("Equip")
			end,
		},
	})
end

local function Apply(StateUpdate: State?)
	for Role in Displays do
		RemoveDisplay(Role)
	end
	State = StateUpdate
	RefreshTargets()

	MenuTutorial:Stop("FirstMission")
	if State and State.EquipItem then
		ShowInventoryLesson(State.EquipItem)
	end
end

function QuestController.KnitStart()
	local Service = Knit.GetService("QuestService")
	QuestTargets = Knit.GetController("QuestTargetController")
	Inventory = Knit.GetController("InventoryController")
	MenuTutorial = Knit.GetController("MenuTutorialController")

	local Received = false
	Service.StoryChanged:Connect(function(Update: State?)
		Received = true
		Apply(Update)
	end)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(RefreshTargets)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function()
		task.defer(RefreshTargets)
	end)
	Player:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(RefreshTargets)

	local Initial = Service:GetStory()
	if not Received then
		Apply(Initial)
	end
end

return QuestController
