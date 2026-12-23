local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

local FirstMission = {}
local QUEST = "FirstMission"
local TAG = "FirstMissionTarget"
local Inventory
local MenuTutorial
local ActionWheel
local Device

type Cloud = { Part: BasePart, Textures: { Texture }, Speed: number }

local Player = Players.LocalPlayer
local Folder: Folder?
local Shipwreck: Folder?
local Update: RBXScriptConnection?

local function RefreshShipwreck()
	if Player:GetAttribute("FirstMissionShipwreckVisible") ~= true then
		if Shipwreck then
			Shipwreck:Destroy()
			Shipwreck = nil
		end
		return
	end
	if Shipwreck then
		return
	end

	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	local Template = Quests and Quests:FindFirstChild("Shipwreck")
	if not Template or not Template:IsA("Folder") then
		return
	end

	local Clone = Template:Clone()
	Clone.Name = "FirstMissionShipwreck"
	for _, Instance in Clone:QueryDescendants("BasePart") do
		local Part = Instance :: BasePart
		Part.Anchored = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
	end
	Clone.Parent = workspace
	Shipwreck = Clone
end

local function Render(Clouds: { Cloud }, Position: Vector3, Delta: number)
	for _, Cloud in Clouds do
		local Part = Cloud.Part
		local Offset = (Part.Position - Position) * Vector3.new(1, 0, 1)
		local Alpha = math.clamp((Offset.Magnitude - 50) / 78, 0, 1)
		Part.Transparency = if Part.Name == "Cloud" then 0.65 + 0.35 * Alpha else 1
		for _, Texture in Cloud.Textures do
			Texture.Transparency = if Texture.Name == "Clouds" then 0.4 + 0.6 * Alpha else Alpha
			if Alpha < 1 then
				Texture.OffsetStudsU += Delta * Cloud.Speed
			end
		end
	end
end

local function RefreshFog()
	if not Player:GetAttribute("FirstMissionActive") then
		if Update then
			Update:Disconnect()
			Update = nil
		end
		if Folder then
			Folder:Destroy()
			Folder = nil
		end
		return
	end
	if Folder then
		return
	end

	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	local Assets = Quests and Quests:FindFirstChild("FirstMission")
	local Template = Assets and Assets:FindFirstChild("VisibleFog") :: Folder?
	if not Template then
		return
	end

	local Clone = Template:Clone()
	local Clouds: { Cloud } = {}
	for _, Instance in Clone:QueryDescendants("BasePart") do
		local Part = Instance :: BasePart
		CollectionService:RemoveTag(Part, "CloudZone")
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
		Part.Anchored = true
		Part.Transparency = 1
		local Textures = {} :: { Texture }
		for _, Child in Part:GetChildren() do
			if Child:IsA("Texture") then
				Child.Transparency = 1
				Child.OffsetStudsU = math.random(1, 999999)
				table.insert(Textures, Child)
			end
		end
		local Speed = if Part.Name == "Cloud2" then 1.5 elseif Part.Name == "Cloud3" then 0.5 else 3
		table.insert(Clouds, { Part = Part, Textures = Textures, Speed = Speed })
	end
	Clone.Parent = workspace
	Folder = Clone

	Update = RunService.PreRender:Connect(function(Delta: number)
		local Camera = workspace.CurrentCamera
		if Camera then
			Render(Clouds, Camera.CFrame.Position, Delta)
		end
	end)
end

local function GetInventoryStep(ItemId: string): (string?, GuiObject?)
	local Character = Player.Character
	if not Character or not Character:GetAttribute("Loaded") or Character:GetAttribute("Died")
		or Character:GetAttribute("Downed") or Player:GetAttribute("InDialog")
		or Player:GetAttribute("InIntroCutscene") or Player:GetAttribute("EditingMobileControls") then
		return nil, nil
	end

	if not Inventory:IsOpen() then
		local Input = UserInputService.PreferredInput
		if ActionWheel:IsOpen() then
			local Icon = ActionWheel:GetTutorialTarget("Inventory")
			if Input == Enum.PreferredInput.Gamepad then
				return "Aim the right stick at Inventory, then release L1 / LB.", Icon
			end
			return if Input == Enum.PreferredInput.Touch then "Tap Inventory." else "Click Inventory.", Icon
		elseif Input == Enum.PreferredInput.Touch then
			return "Tap Actions.", Device:GetActionButton("ActionWheel")
		elseif Input == Enum.PreferredInput.Gamepad then
			return "Hold L1 / LB to open the action wheel.", nil
		end
		return "Press Tab to open the action wheel.", nil
	end

	if Inventory:GetCurrentTab() ~= "Items" then
		return "Open the Items tab.", Inventory:GetTutorialTarget("Items")
	end

	local Katana = Inventory:GetTutorialTarget(ItemId) :: GuiObject?
	if not Katana then
		return "Find the Basic Katana in Items.", nil
	end
	if Inventory:GetSelected() ~= Katana then
		local Scroll = Katana:FindFirstAncestorWhichIsA("ScrollingFrame")
		if Scroll then
			local Top, Height = Scroll.AbsolutePosition.Y, Scroll.AbsoluteWindowSize.Y
			local ItemTop, ItemHeight = Katana.AbsolutePosition.Y, Katana.AbsoluteSize.Y
			if Height > 0 and (ItemTop + ItemHeight <= Top or ItemTop >= Top + Height) then
				return "Scroll to the Basic Katana.", nil
			end
		end
		return "Select the Basic Katana.", Katana
	end

	return "Choose Equip.", Inventory:GetTutorialTarget("Equip")
end

local function ShowInventoryLesson(ItemId: string)
	local Text: string?
	local Target: GuiObject?
	MenuTutorial:Start(QUEST, {
		{
			When = function(): boolean
				Text, Target = GetInventoryStep(ItemId)
				return Text ~= nil
			end,
			Text = function(): string
				return Text or ""
			end,
			Target = function(): GuiObject?
				return Target
			end,
		},
	})
end

function FirstMission.FindSource(Role: string): Instance?
	for _, Model in CollectionService:GetTagged(TAG) do
		if Model:GetAttribute("FirstMissionRole") == Role and Model:IsDescendantOf(workspace)
			and LayerUtil.CanLocalPlayerSee(Model) then
			return Model
		end
	end
	return nil
end

function FirstMission.Init(RefreshTargets: () -> ())
	Inventory = Knit.GetController("InventoryController")
	MenuTutorial = Knit.GetController("MenuTutorialController")
	ActionWheel = Knit.GetController("ActionWheelController")
	Device = Knit.GetController("DeviceController")

	CollectionService:GetInstanceAddedSignal(TAG):Connect(RefreshTargets)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function()
		task.defer(RefreshTargets)
	end)
	Player:GetAttributeChangedSignal("FirstMissionActive"):Connect(RefreshFog)
	RefreshFog()
	Player:GetAttributeChangedSignal("FirstMissionShipwreckVisible"):Connect(RefreshShipwreck)
	RefreshShipwreck()
end

function FirstMission.Update(State: { EquipItem: string? })
	FirstMission.Stop()
	if State.EquipItem then
		ShowInventoryLesson(State.EquipItem)
	end
end

function FirstMission.Stop()
	MenuTutorial:Stop(QUEST)
end

return FirstMission
