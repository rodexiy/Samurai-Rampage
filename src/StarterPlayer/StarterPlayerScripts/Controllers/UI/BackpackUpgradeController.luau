local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BackpackUpgradeConfig = require(ReplicatedStorage.Shared.BackpackUpgradeConfig)
local InventoryConfig = require(ReplicatedStorage.Shared.InventoryConfig)
local Items = require(ReplicatedStorage.Shared.Index.Items)

type State = BackpackUpgradeConfig.State
type InventoryEntry = { Name: string, Stack: number }
type InventoryLayout = { Tier: number, Revision: number }
type RequirementRow = { Frame: Frame, Name: TextLabel, Quantity: TextLabel }

local BackpackUpgradeController = Knit.CreateController({ Name = "BackpackUpgradeController" })

local MENU_NAME = "BackpackUpgrade"
local AVAILABLE_IMAGE = "rbxassetid://78984466585333"
local UNAVAILABLE_IMAGE = "rbxassetid://126516688523227"
local SUFFICIENT_COLOR = Color3.fromRGB(129, 226, 112)
local MISSING_COLOR = Color3.fromRGB(226, 156, 137)
local Player = Players.LocalPlayer

local BackpackUpgradeService
local InventoryService
local InventoryController
local MenuController
local ViewportRotationController

local Gui: ScreenGui
local Dialog: ScreenGui
local Viewport: ViewportFrame
local Camera: Camera
local BagName: TextLabel
local BagSize: TextLabel
local Requirements: Frame
local UpgradeButton: ImageButton
local ButtonLabel: TextLabel
local Rows: { RequirementRow } = {}

local CurrentState: State? = nil
local Preview: Model? = nil
local PreviewName: string? = nil
local PreviewRadius = 0
local RequirementsTier: number? = nil
local Purchasing = false
local PendingOpen = false

local function FitPreview()
	if not Preview then
		return
	end

	local FrameSize = Viewport.AbsoluteSize
	local Aspect = if FrameSize.Y > 0 then math.max(FrameSize.X / FrameSize.Y, 0.1) else 1
	local VerticalAngle = math.rad(Camera.FieldOfView) / 2
	local HorizontalAngle = math.atan(math.tan(VerticalAngle) * Aspect)
	local Distance = PreviewRadius / math.sin(math.min(VerticalAngle, HorizontalAngle))
	local Direction = Vector3.new(0.56, 0.27, -1).Unit
	Camera.CFrame = CFrame.lookAt(Direction * Distance, Vector3.zero)
end

local function ShowPreview(Name: string)
	if PreviewName == Name then
		return
	end

	if Preview then
		ViewportRotationController:StopRotation(Viewport)
		Preview:Destroy()
		Preview = nil
		PreviewName = nil
	end

	local Source = ReplicatedStorage.Assets.Models.Backpacks:FindFirstChild(Name)
	if not Source or not Source:IsA("Model") then
		return
	end

	local Clone = Source:Clone()
	for _, Part in Clone:QueryDescendants("BasePart") do
		Part.Anchored = true
	end

	local Bounds, Size = Clone:GetBoundingBox()
	local CenterOffset = Clone:GetPivot():PointToObjectSpace(Bounds.Position)
	Clone:PivotTo(CFrame.new(-CenterOffset))
	Clone.Parent = Viewport
	Preview = Clone
	PreviewName = Name
	PreviewRadius = Size.Magnitude / 2
	FitPreview()
end

local function RenderState()
	local State = CurrentState
	if not State then
		return
	end

	local AtMax = State.Tier >= BackpackUpgradeConfig.MaxTier
	local Tier = math.min(State.Tier + 1, BackpackUpgradeConfig.MaxTier)
	local Upgrade = BackpackUpgradeConfig.Upgrades[Tier]
	BagName.Text = Upgrade.Name
	BagSize.Text = `{InventoryConfig.Columns}x{InventoryConfig.Backpacks[Tier].Rows}`
	ShowPreview(Upgrade.Name)

	Requirements.Visible = not AtMax
	for Index, Row in Rows do
		local Requirement = if AtMax then nil else Upgrade.Requirements[Index]
		Row.Frame.Visible = Requirement ~= nil
		if Requirement then
			local Item = Items[Requirement.Name]
			local Owned = State.Counts[Requirement.Name] or 0
			if RequirementsTier ~= Tier then
				Row.Name.Text = Item.DisplayName or Item.Name
				InventoryController:RenderItemVisual(Row.Frame, Item)
			end
			Row.Quantity.Text = `{Owned} / {Requirement.Amount}`
			Row.Quantity.TextColor3 = if Owned >= Requirement.Amount then SUFFICIENT_COLOR else MISSING_COLOR
		end
	end
	RequirementsTier = if AtMax then nil else Tier

	local Available = not Purchasing and BackpackUpgradeConfig.CanUpgrade(State)
	UpgradeButton.Image = if Available then AVAILABLE_IMAGE else UNAVAILABLE_IMAGE
	UpgradeButton.Interactable = Available
	ButtonLabel.Text = if AtMax then "MAX" else "UPGRADE"
end

local function ReceiveState(State: State)
	if not CurrentState or State.Revision >= CurrentState.Revision then
		CurrentState = State
		RenderState()
	end
end

local function OpenWhenDialogCloses()
	if PendingOpen and not Dialog.Enabled then
		PendingOpen = false
		if not Gui.Enabled then
			MenuController:OpenMenu(MENU_NAME)
		end
	end
end

local function Purchase()
	local State = CurrentState
	if Purchasing or not State or not BackpackUpgradeConfig.CanUpgrade(State) then
		return
	end

	Purchasing = true
	RenderState()

	local Success, NewState = pcall(function(): State?
		return BackpackUpgradeService:Upgrade(State.Tier)
	end)
	Purchasing = false
	if not Success then
		warn("Backpack upgrade request failed", NewState)
	elseif NewState then
		ReceiveState(NewState)
	else
		MenuController:CloseMenu(MENU_NAME)
	end
	RenderState()
end

function BackpackUpgradeController.KnitInit()
	BackpackUpgradeService = Knit.GetService("BackpackUpgradeService")
	InventoryService = Knit.GetService("InventoryService")
	InventoryController = Knit.GetController("InventoryController")
	MenuController = Knit.GetController("MenuController")
	ViewportRotationController = Knit.GetController("ViewportRotationController")
end

function BackpackUpgradeController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	local Menus = PlayerGui:WaitForChild("Menu")
	Gui = PlayerGui:WaitForChild(MENU_NAME) :: ScreenGui
	Dialog = Menus:WaitForChild("Dialog") :: ScreenGui
	local Panel = Gui:WaitForChild("Inventory") :: Frame
	local ItemInfo = Panel:WaitForChild("ItemInfo") :: Frame
	local Display = ItemInfo:WaitForChild("Display") :: Frame
	local UpgradePanel = Panel:WaitForChild("UpgradePanel") :: Frame
	BagName = ItemInfo:WaitForChild("BackpackName") :: TextLabel
	BagSize = ItemInfo:WaitForChild("BackpackSize") :: TextLabel
	local Placeholder = Display:FindFirstChildWhichIsA("ImageLabel")
	if Placeholder then
		Placeholder.Visible = false
	end
	Viewport = InventoryController:ConfigureViewport(Display) :: ViewportFrame
	ViewportRotationController:BindViewport(Viewport)
	Camera = Viewport.CurrentCamera :: Camera
	Camera.FieldOfView = 32
	Requirements = UpgradePanel:WaitForChild("Requirements") :: Frame
	local Template = Requirements:WaitForChild("Template") :: Frame
	Template.Visible = false
	UpgradeButton = UpgradePanel:WaitForChild("Upgrade") :: ImageButton
	ButtonLabel = UpgradeButton:WaitForChild("ItemType") :: TextLabel

	for Index = 1, #BackpackUpgradeConfig.Upgrades[BackpackUpgradeConfig.MaxTier].Requirements do
		local Row = Template:Clone()
		Row.Name = `Row{Index}`
		Row.LayoutOrder = Index
		Row.Parent = Requirements
		Rows[Index] = {
			Frame = Row,
			Name = Row:WaitForChild("ItemName") :: TextLabel,
			Quantity = Row:WaitForChild("Amount") :: TextLabel,
		}
	end

	MenuController:BindCloseButton(Gui:WaitForChild("Close") :: ImageButton, function()
		MenuController:CloseMenu(MENU_NAME)
	end)
	UpgradeButton.Activated:Connect(Purchase)
	Viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitPreview)
	Gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not Gui.Enabled then
			ViewportRotationController:StopRotation(Viewport)
		end
	end)
	Dialog:GetPropertyChangedSignal("Enabled"):Connect(OpenWhenDialogCloses)
	Player.CharacterRemoving:Connect(function()
		PendingOpen = false
		MenuController:CloseMenu(MENU_NAME)
	end)

	BackpackUpgradeService.Opened:Connect(function(State: State)
		CurrentState = State
		RenderState()
		PendingOpen = true
		OpenWhenDialogCloses()
	end)

	InventoryService.InventoryUpdated:Connect(function(Entries: { InventoryEntry }, Layout: InventoryLayout)
		if not Gui.Enabled and not PendingOpen then
			return
		end

		local Counts = {}
		for _, Entry in Entries do
			Counts[Entry.Name] = (Counts[Entry.Name] or 0) + Entry.Stack
		end
		ReceiveState({ Tier = Layout.Tier, Counts = Counts, Revision = Layout.Revision })
	end)
end

return BackpackUpgradeController
