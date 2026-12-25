local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)

-- Aim-and-confirm editing for touch and gamepad: a reticle picks objects and a button bar edits them.
local RealmReticleController = Knit.CreateController({ Name = "RealmReticleController" })
local ModeChanged = Instance.new("BindableEvent")
RealmReticleController.ModeChanged = ModeChanged.Event
local Player = Players.LocalPlayer
local Editor, Placement, Deletion, Transform, Pointer, AlertController, Settings
local Reticle: ScreenGui? = nil
local BarGui: ScreenGui? = nil
local Bar: Frame? = nil
local Hint: TextLabel? = nil
local SelectionGui: ScreenGui? = nil
local Effects: Folder? = nil
local Selection: Highlight? = nil
local Target: PVInstance? = nil
local TargetConnection: RBXScriptConnection? = nil
local Mode: string? = nil
local Buttons: { [string]: GuiButton } = {}
local Actions: { [string]: () -> () } = {}

local BAR_RENDER = "RealmObjectControls"
-- Pixels of the button bar under the selected object: small enough for small objects, still easy to tap
local BUTTON_SIZE = 32
local BUTTON_GAP = 6
local OBJECT_GAP = 12
local HINT_WIDTH = 280
local HINT_HEIGHT = 24
local SCREEN_MARGIN = 12

local MODES = {
	Select = { "Delete", "Color", "Move", "Transform", "Close" },
	Delete = { "Apply", "Close" },
	Place = { "Apply", "Rotate", "Close" },
	Transform = { "Move", "Rotate", "Apply", "Close" },
}

local function Clear()
	local Previous = Mode
	Mode, Target = nil, nil
	RunService:UnbindFromRenderStep(BAR_RENDER)
	if SelectionGui then
		SelectionGui:Destroy()
		SelectionGui = nil
	end
	if BarGui then
		BarGui:Destroy()
		BarGui, Bar, Hint = nil, nil, nil
	end
	if TargetConnection then
		TargetConnection:Disconnect()
		TargetConnection = nil
	end
	if Reticle then
		Reticle:Destroy()
		Reticle = nil
	end
	if Effects then
		Effects:Destroy()
		Effects, Selection = nil, nil
	end
	table.clear(Buttons)
	if Previous then
		ModeChanged:Fire(nil)
	end
end

function RealmReticleController:GetMode(): string?
	return Mode
end

function RealmReticleController:GetTarget(): PVInstance?
	return Target
end

function RealmReticleController:GetButton(Name: string): GuiButton?
	return Buttons[Name]
end

-- Runs a bar button by name, as if it was tapped. Only buttons shown in the current mode run.
function RealmReticleController:Activate(Name: string): boolean
	local Button = Buttons[Name]
	local Action = Actions[Name]
	if not Button or not Button.Visible or not Action then
		return false
	end
	Action()

	return true
end

function RealmReticleController:Close()
	if Mode == "Place" then
		Placement:Cancel()
	end
	if Transform:IsActive() then
		Transform:Cancel()
	end
	if Deletion:IsActive() then
		Deletion:Stop()
	end
	Clear()
end

local function ShowToolSelection()
	if SelectionGui then
		SelectionGui:Destroy()
		SelectionGui = nil
	end
	if Mode or not Pointer:UsesReticle() or not Editor:IsOpen() or (not Deletion:IsActive() and not Transform:IsActive()) then
		return
	end
	local Template = ReplicatedStorage.Assets.Billboards:FindFirstChild("MobileBillboard")
	local Close = Template and Template:FindFirstChild("Close")
	if not Close or not Close:IsA("GuiButton") then
		return
	end

	SelectionGui = Instance.new("ScreenGui")
	SelectionGui.Name = "RealmToolSelection"
	SelectionGui.ResetOnSpawn = false
	SelectionGui.DisplayOrder = 31
	local Content = Instance.new("Frame")
	Content.AnchorPoint = Vector2.new(0.5, 1)
	Content.Position = UDim2.new(0.5, 0, 1, -24)
	Content.Size = UDim2.new(0.9, 0, 0, 56)
	Content.BackgroundTransparency = 1
	Content.Parent = SelectionGui
	local Constraint = Instance.new("UISizeConstraint")
	Constraint.MaxSize = Vector2.new(360, 56)
	Constraint.Parent = Content
	local Label = Instance.new("TextLabel")
	Label.Size = UDim2.new(1, -56, 1, 0)
	Label.BackgroundTransparency = 1
	Label.Font = Enum.Font.GothamBold
	Label.TextSize = 16
	Label.TextWrapped = true
	Label.TextColor3 = Color3.new(1, 1, 1)
	Label.TextStrokeTransparency = 0.3
	Label.Text = if Transform:IsActive() then "Select an object to transform" else "Select an object to delete"
	Label.Parent = Content
	local Button = Close:Clone()
	Button.AnchorPoint = Vector2.new(0, 0.5)
	Button.Position = UDim2.new(1, -48, 0.5, 0)
	Button.Size = UDim2.fromOffset(48, 48)
	Button.Visible = true
	Button.Activated:Connect(function()
		RealmReticleController:Close()
	end)
	Button.Parent = Content
	SelectionGui.Parent = Player:WaitForChild("PlayerGui") :: PlayerGui
end

local function OnToolsChanged()
	if (Mode == "Transform" and not Transform:IsActive()) or (Mode == "Delete" and not Deletion:IsActive()) then
		Clear()
	end
	ShowToolSelection()
end

local function Render(NextMode: string)
	Mode = NextMode
	local Names = MODES[NextMode]
	for Name, Button in Buttons do
		local Index = table.find(Names, Name)
		Button.Visible = Index ~= nil
		Button.LayoutOrder = Index or 0
	end
	if Bar then
		Bar.Size = UDim2.fromOffset(#Names * (BUTTON_SIZE + BUTTON_GAP) - BUTTON_GAP, BUTTON_SIZE)
	end
	if Selection then
		Selection.FillColor = if NextMode == "Delete" then Color3.fromRGB(235, 55, 55) else Color3.fromRGB(65, 145, 255)
		Selection.OutlineColor = Selection.FillColor
	end
	ModeChanged:Fire(NextMode)
end

local function OnApply()
	if Mode == "Place" then
		Placement:Apply()
	elseif Mode == "Delete" and Target then
		Deletion:Delete(Target)
	elseif Mode == "Transform" then
		Transform:Apply()
	end
end

local function OnMove()
	if Mode == "Transform" then
		Transform:SetMode("Move")
		return
	end
	if Mode ~= "Select" or not Target or Deletion:IsPending() then
		return
	end

	local Object = Target
	Placement:StartMoving(Object, nil)
end

Actions.Delete = function()
	if Mode == "Select" and not Deletion:IsPending() and Deletion:Start() then
		Render("Delete")
	end
end
Actions.Color = function()
	AlertController:Alert("Color editing is coming later.", "Warn")
end
Actions.Move = OnMove
Actions.Transform = function()
	if Mode == "Select" and Target then
		local Object = Target
		Transform:Toggle()
		Transform:Start(Object)
	end
end
Actions.Close = function()
	RealmReticleController:Close()
end
Actions.Apply = OnApply
Actions.Rotate = function()
	if Mode == "Place" then
		Placement:Rotate()
	elseif Mode == "Transform" then
		-- The rotate button alternates between rotation and scale handles.
		Transform:SetMode(if Transform:GetMode() == "Rotate" and Transform:CanScale() then "Scale" else "Rotate")
	end
end

local function GetTransformHint(): string
	local TransformMode = Transform:GetMode()
	if TransformMode == "Rotate" then
		return string.format("Rotate · %d°", Settings:GetRotationStep())
	elseif TransformMode == "Scale" then
		return string.format("Scale · %.1fx", Transform:GetScale())
	end

	return "Move"
end

-- The lowest pixel of the anchor's box on screen, and the pixel column of its center. Nil when it is behind the camera.
local function GetBottomOnScreen(Camera: Camera, Anchor: BasePart): Vector2?
	local Center = Camera:WorldToViewportPoint(Anchor.Position)
	if Center.Z <= 0 then
		return nil
	end

	local Half = Anchor.Size / 2
	local Bottom = Center.Y
	for X = -1, 1, 2 do
		for Y = -1, 1, 2 do
			for Z = -1, 1, 2 do
				local Corner = Camera:WorldToViewportPoint(Anchor.CFrame * (Half * Vector3.new(X, Y, Z)))
				-- A corner behind the camera belongs to an object that goes past the bottom of the screen
				if Corner.Z <= 0 then
					return Vector2.new(Center.X, Camera.ViewportSize.Y)
				end
				Bottom = math.max(Bottom, Corner.Y)
			end
		end
	end

	return Vector2.new(Center.X, Bottom)
end

-- Keeps the bar right below the object, inside the screen
local function StepBar(Anchor: BasePart)
	local Camera = workspace.CurrentCamera
	if not Camera or not Bar then
		return
	end

	local Point = GetBottomOnScreen(Camera, Anchor)
	Bar.Visible = Point ~= nil
	if Hint then
		Hint.Visible = Bar.Visible
	end
	if not Point then
		return
	end

	local View = Camera.ViewportSize
	local HalfWidth = math.max(if Hint then HINT_WIDTH else 0, Bar.AbsoluteSize.X) / 2 + SCREEN_MARGIN
	local Height = BUTTON_SIZE + (if Hint then BUTTON_GAP + HINT_HEIGHT else 0) + SCREEN_MARGIN
	Bar.Position = UDim2.fromOffset(
		math.clamp(Point.X, HalfWidth, math.max(HalfWidth, View.X - HalfWidth)),
		math.clamp(Point.Y + OBJECT_GAP, SCREEN_MARGIN, math.max(SCREEN_MARGIN, View.Y - Height)))
	if Hint then
		Hint.Position = Bar.Position + UDim2.fromOffset(0, BUTTON_SIZE + BUTTON_GAP)
		Hint.Text = GetTransformHint()
	end
end

-- The bar has the buttons of the MobileBillboard, in screen space so they never cover the object, stay easy to tap
-- and remain reachable at the screen edges. Anchor has the bounds of the object.
local function CreateBar(Anchor: BasePart): boolean
	local Assets = ReplicatedStorage:FindFirstChild("Assets")
	local Billboards = Assets and Assets:FindFirstChild("Billboards")
	local Template = Billboards and Billboards:FindFirstChild("MobileBillboard")
	if not Template or not Template:IsA("BillboardGui") then
		AlertController:Alert("MobileBillboard is missing.", "Warn")
		return false
	end

	local Gui = Instance.new("ScreenGui")
	Gui.Name = "RealmObjectControls"
	Gui.IgnoreGuiInset = true
	Gui.ScreenInsets = Enum.ScreenInsets.None
	Gui.ResetOnSpawn = false
	Gui.DisplayOrder = 31
	local Frame = Instance.new("Frame")
	Frame.Name = "Buttons"
	Frame.AnchorPoint = Vector2.new(0.5, 0)
	Frame.BackgroundTransparency = 1
	Frame.Parent = Gui

	for _, TemplateChild in Template:GetChildren() do
		local Child = TemplateChild:Clone()
		if Child:IsA("UIListLayout") then
			Child.Padding = UDim.new(0, BUTTON_GAP)
			Child.SortOrder = Enum.SortOrder.LayoutOrder
		elseif Child:IsA("GuiButton") then
			Child.Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
			Child.Active = true
			Child.Activated:Connect(function()
				local Action = Actions[Child.Name]
				if Action then
					Action()
				end
			end)
			Buttons[Child.Name] = Child
		end
		Child.Parent = Frame
	end

	BarGui, Bar = Gui, Frame
	Gui.Parent = Player:WaitForChild("PlayerGui") :: PlayerGui
	-- After the camera and the previews moved in this frame
	RunService:BindToRenderStep(BAR_RENDER, Enum.RenderPriority.Last.Value + 5, function()
		StepBar(Anchor)
	end)

	return true
end

local function ShowPlacement()
	Clear()
	if not Placement:IsTouchPlacement() then
		return
	end
	local Anchor = Placement:GetAnchor()
	if not Anchor or not CreateBar(Anchor) then
		Placement:Cancel()
		return
	end
	Render("Place")
	Reticle = Instance.new("ScreenGui")
	Reticle.Name = "RealmPlacementReticle"
	Reticle.ResetOnSpawn = false
	Reticle.IgnoreGuiInset = true
	Reticle.ScreenInsets = Enum.ScreenInsets.None
	Reticle.DisplayOrder = 20
	local Dot = Instance.new("Frame")
	Dot.Name = "Cursor"
	Dot.AnchorPoint = Vector2.one / 2
	Dot.Position = UDim2.fromScale(0.5, 0.5)
	Dot.Size = UDim2.fromOffset(8, 8)
	Dot.BackgroundColor3 = Color3.new(1, 1, 1)
	Dot.Active = false
	Dot.Parent = Reticle
	local Corner = Instance.new("UICorner")
	Corner.CornerRadius = UDim.new(1, 0)
	Corner.Parent = Dot
	local Stroke = Instance.new("UIStroke")
	Stroke.Color = Color3.new(0, 0, 0)
	Stroke.Thickness = 1.5
	Stroke.Parent = Dot
	Reticle.Parent = Player.PlayerGui
end

local function ShowTransform()
	Clear()
	local Anchor = Transform:GetAnchor()
	if not Anchor or not CreateBar(Anchor) then
		Transform:Cancel()
		return
	end

	Render("Transform")
	local Label = Instance.new("TextLabel")
	Label.Name = "TransformMode"
	Label.BackgroundTransparency = 1
	Label.AnchorPoint = Vector2.new(0.5, 0)
	Label.Size = UDim2.fromOffset(HINT_WIDTH, HINT_HEIGHT)
	Label.Font = Enum.Font.GothamBold
	Label.TextSize = 16
	Label.TextColor3 = Color3.new(1, 1, 1)
	Label.TextStrokeTransparency = 0.3
	Label.Parent = BarGui
	Hint = Label
end

function RealmReticleController:Select(Object: PVInstance): boolean
	local Realm = Editor:GetRealm()
	if not Pointer:UsesReticle() or not Editor:IsOpen() or Placement:IsActive() or Deletion:IsPending() or Transform:IsActive()
		or not Realm or not Building.IsEditableObject(Realm, Object, Player.UserId) then
		return false
	end
	Clear()
	Target = Object
	Effects = Instance.new("Folder")
	Effects.Name = "RealmMobileEffects"
	Effects.Parent = workspace
	local Bounds = Building.GetBounds(Object)
	local Anchor = Instance.new("Part")
	Anchor.Name = "ControlsAnchor"
	Anchor.Anchored = true
	Anchor.Transparency = 1
	Anchor.CanCollide, Anchor.CanQuery, Anchor.CanTouch = false, false, false
	Anchor.Size, Anchor.CFrame = Bounds.Size, Object:GetPivot() * Bounds.Offset
	Anchor.Parent = Effects
	Selection = Instance.new("Highlight")
	Selection.Name = "Selection"
	Selection.Adornee = Object
	Selection.DepthMode = Enum.HighlightDepthMode.Occluded
	Selection.FillTransparency = 0.5
	Selection.Parent = Effects
	if not CreateBar(Anchor) then
		Clear()
		return false
	end
	Render(if Deletion:IsActive() then "Delete" else "Select")
	TargetConnection = Object.AncestryChanged:Connect(function()
		if not Building.IsEditableObject(Realm, Object, Player.UserId) then
			Clear()
			ShowToolSelection()
		end
	end)

	return true
end

-- Picks the object under a screen point (or the reticle when nil) to select or transform it.
function RealmReticleController:PickAt(Position: Vector2?): boolean
	local Realm = Editor:GetRealm()
	if Mode == "Delete" or Mode == "Transform" or Mode == "Place" or not Pointer:UsesReticle() or not Realm
		or not Editor:IsOpen() or Placement:IsActive() or Deletion:IsPending() or UserInputService:GetFocusedTextBox() then
		return false
	end
	local Object = Pointer:GetTarget(Realm, Position)
	if Transform:IsActive() then
		return Object ~= nil and not Transform:GetAnchor() and Transform:Start(Object)
	end
	if Object then
		return self:Select(Object)
	end
	Clear()
	ShowToolSelection()

	return false
end

function RealmReticleController.KnitInit()
	Editor = Knit.GetController("RealmEditorController")
	Placement = Knit.GetController("RealmPlacementController")
	Deletion = Knit.GetController("RealmDeletionController")
	Transform = Knit.GetController("RealmTransformController")
	Pointer = Knit.GetController("RealmPointerController")
	AlertController = Knit.GetController("AlertController")
	Settings = Knit.GetController("RealmBuildSettingsController")
end

function RealmReticleController.KnitStart()
	Transform.Selected:Connect(ShowTransform)
	Transform.Changed:Connect(OnToolsChanged)
	Deletion.Changed:Connect(OnToolsChanged)
	Transform.Deselected:Connect(function()
		if Transform:GetAnchor() then
			return
		end
		if Mode == "Transform" then
			Clear()
		end
		ShowToolSelection()
	end)
	Placement.Started:Connect(ShowPlacement)
	Placement.Finished:Connect(function()
		if Mode == "Place" then
			Clear()
		end
	end)
	Editor.Changed:Connect(function(Open: boolean)
		if not Open then
			Clear()
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if not Pointer:UsesReticle() and (Mode == "Select" or (Mode == "Delete" and not Deletion:IsPending())) then
			Clear()
		elseif Pointer:UsesReticle() and not Mode then
			ShowToolSelection()
		end
	end)
	Deletion.Completed:Connect(function(Success: boolean)
		if Success then
			if Mode == "Delete" then
				Clear()
			end
			ShowToolSelection()
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(Position: Vector2, Processed: boolean)
		if not Processed and Pointer:IsTouch() then
			RealmReticleController:PickAt(Position)
		end
	end)
end

return RealmReticleController
