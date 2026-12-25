local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local Knit = require(ReplicatedStorage.Packages.Knit)
local ShrineOffering = {}

local Player = Players.LocalPlayer
local QUEST = "ShrineOffering"
local CHEST = { Tab = "Utility", Category = "Storage", Name = "SimpleChest" }
local Lessons = {
	{ Target = "OpenSkillTree", Text = "Spend skill points to unlock techniques." },
	{ Target = "FastTravelBackground", Text = "Travel to rugs where you've meditated." },
	{ Target = "MentalRealm", Text = "Build and store supplies in your private realm." },
}

local Menu, Tutorial, Editor, BuildMenu, Placement, TopBar, ActionWheel, Storage
local Page = 1
local EditorOpen = { { Label = "Open editor", Gamepad = { Enum.KeyCode.ButtonSelect }, Hold = true } }
local EditorExit = { ControlBindings.Realm.Exit }
local CatalogOpen = { ControlBindings.Realm.Catalog }
local Meditate = { ControlBindings.Menus.ActionWheel }
local Gamepad

local TAG = "OfferingBasket"
local BAG_SCALE = 0.6
local BAG_OFFSET = CFrame.new(0, -0.18, 1.28)
local Baskets: { [Instance]: Model } = {}

local function Attach(Character: Instance)
	local Torso = Character:FindFirstChild("Torso") :: BasePart?
	if not Torso or Baskets[Character] then
		return
	end

	local Basket = ReplicatedStorage.Assets.Models.FishBag:Clone() :: Model
	local Root = Basket.PrimaryPart
	if not Root then
		Basket:Destroy()
		return
	end

	Basket.Name = TAG
	Basket:ScaleTo(BAG_SCALE)
	Basket:PivotTo(Torso.CFrame * BAG_OFFSET)

	for _, Descendant in Basket:QueryDescendants("BasePart") do
		local Part = Descendant :: BasePart
		Part.Anchored = false
		Part.CanCollide = false
		Part.CanQuery = false
		Part.CanTouch = false
		Part.Massless = true
	end

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Torso
	Weld.Part1 = Root
	Weld.Parent = Root

	Baskets[Character] = Basket
	Basket.Parent = Character
end

local function ObserveBaskets()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(Attach)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(Character: Instance)
		local Basket = Baskets[Character]
		if Basket then
			Basket:Destroy()
			Baskets[Character] = nil
		end
	end)

	for _, Character in CollectionService:GetTagged(TAG) do
		Attach(Character)
	end
end

local function MeditateHint(Leaving: boolean): string
	local Prefix = if Leaving then "To leave, " else "On the rug, "
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		return Prefix .. "tap Actions, then Meditate."
	elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return Prefix .. "open Actions, pick Meditate, and release."
	end

	return Prefix .. "press Tab, then choose Meditate."
end

local function BuildLesson(): (string, GuiObject?)
	if not Editor:IsOpen() then
		return "Customize your base with Edit Realm.", TopBar:GetRealmEditorButton()
	elseif Placement:IsPlacing(CHEST) then
		return "Place the chest when it turns green.", nil
	elseif Placement:IsActive() then
		return "Cancel the preview and pick Simple Chest.", nil
	end

	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and not Gamepad:IsCatalogOpen() then
		return "Open the build menu to find Simple Chest.", nil
	end
	local Button = BuildMenu:GetTutorialTarget(CHEST)
	if Button and Button.Name == CHEST.Category then
		return "Open Storage.", Button
	elseif Button and Button.Name == CHEST.Name then
		return "Choose the free Simple Chest.", Button
	end

	return "Open Utility.", Button
end

local function CanShow(): boolean
	local Character = Player.Character
	return Character ~= nil and not Character:GetAttribute("Died") and not Character:GetAttribute("RealmTeleporting")
		and not Player:GetAttribute("InDialog")
end

local function MeditationStep(Target: string, Text: string, Index: number?): { [string]: any }
	local Step = {
		Text = Text,
		-- The brush images have transparent margins that overlap on wide screens.
		VerticalInset = if Target == "FastTravelBackground" then nil else 0.1,
		When = function(): boolean
			if Index and Page ~= Index then
				return false
			end
			local Screen = Menu:GetMenu("Meditate")
			return CanShow() and Screen ~= nil and Screen.Enabled
		end,
		Target = function(): GuiObject?
			return Menu:GetMenu("Meditate"):FindFirstChild(Target) :: GuiObject?
		end,
	}

	if Index then
		Step.Advance = function()
			Page = Index + 1
		end
	end
	return Step
end

local function GetHint(Stage: string): (string?, GuiObject?)
	local Character = Player.Character
	if not Character or not CanShow() then
		return nil, nil
	end

	if Character:GetAttribute("Meditating") then
		return nil, nil
	elseif Stage == "Build" then
		return BuildLesson()
	elseif (Stage == "OpenChest" or Stage == "Leave") and Editor:IsOpen() then
		return "Choose Exit editor.", TopBar:GetRealmEditorButton()
	elseif Stage == "OpenChest" then
		return "Open the chest you placed.", nil
	elseif Stage == "Leave" and Storage:IsOpen() then
		return "Store items here. Close the chest when ready.", nil
	elseif Stage == "Meditate" or Stage == "Leave" then
		return MeditateHint(Stage == "Leave"), ActionWheel:GetTutorialTarget("Meditate")
	end
	return "Meditate on a rug to enter.", nil
end

function ShrineOffering.Update(State: { Stage: string })
	local Stage = State.Stage
	Tutorial:Stop(QUEST)
	if Stage == "OpenChest" and Placement:IsPlacing(CHEST) then
		Placement:Cancel()
	end

	if Stage ~= "Meditate" and Stage ~= "Enter" and Stage ~= "Build" and Stage ~= "OpenChest" and Stage ~= "Leave" then
		return
	end

	local Steps = {}
	if Stage == "Enter" then
		for Index, Lesson in Lessons do
			table.insert(Steps, MeditationStep(Lesson.Target, Lesson.Text, Index))
		end
		table.insert(Steps, MeditationStep("MentalRealm", "Choose Realm to enter.", nil))
	elseif Stage == "Leave" then
		table.insert(Steps, MeditationStep("MentalRealm", "Choose Realm to leave, then return to me.", nil))
	end

	local Text: string?
	local Target: GuiObject?
	table.insert(Steps, {
		When = function(): boolean
			Text, Target = GetHint(Stage)
			return Text ~= nil
		end,
		Text = function(): string
			return Text or ""
		end,
		Target = function(): GuiObject?
			return Target
		end,
		Controls = function(): { ControlBindings.Binding }?
			if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
				return nil
			end
			if Stage == "Build" and not Editor:IsOpen() then
				return EditorOpen
			elseif Stage == "Build" and not Placement:IsActive() and not Gamepad:IsCatalogOpen() then
				return CatalogOpen
			elseif (Stage == "OpenChest" or Stage == "Leave") and Editor:IsOpen() then
				return EditorExit
			elseif Stage == "Meditate" and not ActionWheel:IsOpen() then
				return Meditate
			end
			return nil
		end,
	})
	Tutorial:Start(QUEST, Steps)
end

function ShrineOffering.Init()
	Menu = Knit.GetController("MenuController")
	Tutorial = Knit.GetController("MenuTutorialController")
	Editor = Knit.GetController("RealmEditorController")
	BuildMenu = Knit.GetController("RealmBuildMenuController")
	Placement = Knit.GetController("RealmPlacementController")
	TopBar = Knit.GetController("TopBarController")
	ActionWheel = Knit.GetController("ActionWheelController")
	Storage = Knit.GetController("RealmStorageController")
	Gamepad = Knit.GetController("RealmGamepadController")

	ObserveBaskets()
end

function ShrineOffering.Stop()
	Tutorial:Stop(QUEST)
	Page = 1
end

return ShrineOffering
