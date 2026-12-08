local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)
local Resources = require(ReplicatedStorage.Shared.RealmResources)

local RealmPlacementController = Knit.CreateController({ Name = "RealmPlacementController" })
local Finished = Instance.new("BindableEvent")
local Started = Instance.new("BindableEvent")
local Placed = Instance.new("BindableEvent")
RealmPlacementController.Finished = Finished.Event
RealmPlacementController.Started = Started.Event
RealmPlacementController.Placed = Placed.Event

local Player = Players.LocalPlayer
local Editor, Pointer, ResourceController, Service, InventoryService, AlertController, Settings, Grid, Selection
local RENDER = "RealmPlacementPreview"
local DUPLICATE_ACTION = "RealmPlacementDuplicate"
local SMOOTHING = 30
local VALID_COLOR = Color3.fromRGB(70, 200, 125)
local INVALID_COLOR = Color3.fromRGB(235, 55, 55)
local Preview: PVInstance? = nil
local Anchor: BasePart? = nil
local Highlight: Highlight? = nil
local Selected: Building.AssetKey? = nil
local Bounds: Building.Bounds? = nil
local Angle = 0
local MoveOrientation: CFrame? = nil
local Hit: RaycastResult? = nil
local DisplayFrame: CFrame? = nil
local Valid = false
local Pending = false
local RequestId = 0
local Moving: PVInstance? = nil
local HiddenParts: { [BasePart]: number } = {}
local IgnoredInput: InputObject? = nil
local TouchPlacement = false
local PreviewCost: Resources.Cost? = nil
local OwnedResources: { [string]: number } = {}
local InventoryVersion = 0
local LastValidity: boolean? = nil
local Params = RaycastParams.new()
Params.FilterType = Enum.RaycastFilterType.Exclude

function RealmPlacementController:IsPending(): boolean
	return Pending
end

function RealmPlacementController:IsActive(): boolean
	return Preview ~= nil
end

function RealmPlacementController:IsTouchPlacement(): boolean
	return Preview ~= nil and TouchPlacement
end

function RealmPlacementController:GetAnchor(): BasePart?
	return Anchor
end

function RealmPlacementController:Cancel()
	if not Preview then
		return
	end

	RunService:UnbindFromRenderStep(RENDER)
	Grid:Hide()
	Preview:Destroy()
	if Anchor then
		Anchor:Destroy()
	end
	for Part, Transparency in HiddenParts do
		if Part.Parent then
			Part.LocalTransparencyModifier = Transparency
		end
	end
	table.clear(HiddenParts)
	Moving, IgnoredInput = nil, nil
	Preview, Anchor, Highlight, Selected, Bounds, Hit = nil, nil, nil, nil, nil, nil
	DisplayFrame = nil
	Pending, Valid = false, false
	PreviewCost, LastValidity = nil, nil
	MoveOrientation = nil
	Finished:Fire()
end

local function CanAfford(): boolean
	if not PreviewCost then
		return false
	end
	if not ResourceController:AreResourcesRequired() then
		return true
	end

	for Name, Amount in PreviewCost do
		if (OwnedResources[Name] or 0) < Amount then
			return false
		end
	end

	return true
end

-- The preview glides toward the validated frame; a nil DeltaTime jumps straight to it.
local function Display(Frame: CFrame, DeltaTime: number?)
	if not Preview then
		return
	end
	if not DisplayFrame or not DeltaTime then
		DisplayFrame = Frame
	else
		DisplayFrame = DisplayFrame:Lerp(Frame, 1 - math.exp(-SMOOTHING * DeltaTime))
	end
	Preview:PivotTo(DisplayFrame)
end

local function SetValidity(IsValid: boolean)
	if not Highlight or LastValidity == IsValid then
		return
	end

	LastValidity = IsValid
	local Color = if IsValid then VALID_COLOR else INVALID_COLOR
	Highlight.FillColor = Color
	Highlight.OutlineColor = Color
	Highlight.FillTransparency = if IsValid then 0.75 else 0.35
	Highlight.OutlineTransparency = if IsValid then 0.3 else 0
end

local function ShowGrid(Realm: Model, Result: RaycastResult, Focus: Vector3)
	if not Preview then
		return
	end

	local Normal = Building.GetSurfaceNormal(Preview, Result)
	local Plane = Building.GetGridPlane(Normal, Result.Position, Realm:GetPivot().Position)
	Grid:Show(Plane, Normal, Focus, Settings:GetGrid())
end

local function Step(DeltaTime: number?)
	local Realm = Editor:GetRealm()
	local Camera = workspace.CurrentCamera
	if not Preview or not Bounds or not Anchor or not Camera or not Realm or not Editor:IsOpen() or (Moving and not Moving.Parent) then
		RealmPlacementController:Cancel()
		return
	end

	local Ray = Pointer:GetRay(nil, TouchPlacement)
	if not Ray then
		return
	end
	Hit = workspace:Raycast(Ray.Origin, Ray.Direction * 2048, Params)
	Valid = false
	if Hit then
		local Frame = Building.GetPlacement(Preview, Bounds, Hit, Angle, Realm:GetPivot().Position, MoveOrientation,
			Settings:GetGrid())
		Display(Frame, DeltaTime)
		local Box = Frame * Bounds.Offset
		Anchor.Position = Box.Position - Vector3.yAxis * (Bounds.Size.Y / 2 + 1)
		ShowGrid(Realm, Hit, Box.Position)

		local Exclude: { Instance } = { Preview, Anchor }
		if Moving then
			table.insert(Exclude, Moving)
		end
		if Player.Character then
			table.insert(Exclude, Player.Character)
		end
		Valid = CanAfford() and Building.CanUseSurface(Realm, Hit, Preview) and Building.IsClear(Realm, Bounds, Frame, Exclude)
	else
		Grid:Hide()
		Display(CFrame.new(Ray.Origin + Ray.Direction * 32), DeltaTime)
		Anchor.Position = Preview:GetPivot().Position - Vector3.yAxis * (Bounds.Size.Y / 2 + 1)
	end

	SetValidity(Valid)
end

local function CreateHint(): BasePart
	local Part = Instance.new("Part")
	Part.Name = "RealmPlacementHint"
	Part.Anchored = true
	Part.Transparency = 1
	Part.CanCollide, Part.CanQuery, Part.CanTouch = false, false, false
	Part.Size = Vector3.one * 0.1
	Part.Parent = workspace

	if TouchPlacement then
		return Part
	end

	local Billboard = Instance.new("BillboardGui")
	Billboard.Name = "Controls"
	Billboard.AlwaysOnTop = true
	Billboard.Size = UDim2.fromOffset(260, 80)
	Billboard.Adornee = Part
	Billboard.Parent = Part
	local Label = Instance.new("TextLabel")
	Label.BackgroundTransparency = 1
	Label.Size = UDim2.fromScale(1, 1)
	Label.FontFace = Font.fromId(12187366657, Enum.FontWeight.Bold)
	Label.TextSize = 20
	Label.TextColor3 = Color3.new(1, 1, 1)
	Label.TextStrokeTransparency = 0.3
	Label.Text = "X: Cancel   R: Rotate\nG: Grid   T: Rotation step\nF: Duplicate"
	Label.Parent = Billboard

	return Part
end

function RealmPlacementController:CreatePreview(Asset: PVInstance): Model
	local Clone = Building.Clone(Asset)
	local Model: Model
	if Clone:IsA("Model") then
		Model = Clone
	else
		Model = Instance.new("Model")
		Model.WorldPivot = Clone:GetPivot()
		for Name, Value in Clone:GetAttributes() do
			Model:SetAttribute(Name, Value)
		end
		Clone.Parent = Model
	end
	Building.Prepare(Model, true)
	for _, Object in Model:QueryDescendants("Humanoid, Highlight") do
		Object:Destroy()
	end
	-- Transparent parts only enter the highlight pass inside a humanoid model.
	-- Nested models need their parts in that same render group, including unions.
	for _, Part in Building.GetParts(Model) do
		Part.Parent = Model
	end
	local Renderer = Instance.new("Humanoid")
	Renderer.Name = "PreviewRenderer"
	Renderer.EvaluateStateMachine = false
	Renderer.AutomaticScalingEnabled = false
	Renderer.RequiresNeck = false
	Renderer.BreakJointsOnDeath = false
	Renderer.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	Renderer.Parent = Model

	return Model
end

local function StartPreview(Asset: PVInstance, Key: Building.AssetKey?, Object: PVInstance?, Rotation: number)
	RealmPlacementController:Cancel()

	Selected = Key
	Moving = Object
	MoveOrientation = if Object and typeof(Object:GetAttribute("PlacementAngle")) ~= "number" then Object:GetPivot().Rotation else nil
	PreviewCost = if Object then {} else Resources.GetCost(Asset)
	TouchPlacement = Pointer:IsTouch()
	Preview = RealmPlacementController:CreatePreview(Asset)
	Bounds = Building.GetBounds(Asset)
	Preview.Name = "RealmPlacementPreview"
	Preview.Parent = workspace
	Anchor = CreateHint()
	Highlight = Instance.new("Highlight")
	Highlight.Name = "RealmPlacementHighlight"
	Highlight.Adornee = Preview
	Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	Highlight.Parent = Preview
	Angle = Rotation
	local Exclude: { Instance } = { Preview, Anchor }
	if Player.Character then
		table.insert(Exclude, Player.Character)
	end
	if Moving then
		table.insert(Exclude, Moving)
		for _, Part in Building.GetParts(Moving) do
			HiddenParts[Part] = Part.LocalTransparencyModifier
			Part.LocalTransparencyModifier = 1
		end
	end
	Params.FilterDescendantsInstances = Exclude
	Params.RespectCanCollide = true
	Step()
	RunService:BindToRenderStep(RENDER, Enum.RenderPriority.Last.Value + 2, Step)
	Started:Fire()
end

function RealmPlacementController:Start(Key: Building.AssetKey, Rotation: number?): boolean
	local Asset = Building.Resolve(Key)
	if not Asset or not Editor:IsOpen() or #Building.GetParts(Asset) == 0 then
		return false
	end
	local Initial = if typeof(Rotation) == "number" and Rotation % Building.RotationStep == 0 then Rotation % 360 else 0
	StartPreview(Asset, Key, nil, Initial)

	return true
end

-- Starts placing a new copy of an existing object with its rotation. It costs like any placement.
function RealmPlacementController:StartCopy(Object: PVInstance): boolean
	local Realm = Editor:GetRealm()
	if Pending or not Realm or not Building.IsEditableObject(Realm, Object, Player.UserId) then
		return false
	end
	local Key = Building.GetAssetKey(Object)
	if not Key then
		AlertController:Alert("This object cannot be duplicated.", "Warn")
		return false
	end

	return self:Start(Key, Object:GetAttribute("PlacementAngle"))
end

function RealmPlacementController:StartMoving(Object: PVInstance, Input: InputObject?): boolean
	local Realm = Editor:GetRealm()
	if not Editor:IsOpen() or not Realm or not Building.IsEditableObject(Realm, Object, Player.UserId)
		or #Building.GetParts(Object) == 0 then
		return false
	end
	local Rotation = Object:GetAttribute("PlacementAngle")
	if typeof(Rotation) ~= "number" then
		Rotation = 0
	end
	StartPreview(Object, nil, Object, Rotation)
	IgnoredInput = Input
	task.defer(function()
		if IgnoredInput == Input then
			IgnoredInput = nil
		end
	end)

	return true
end

function RealmPlacementController:Rotate()
	if Preview and not Pending then
		Angle = (Angle + Settings:GetRotationStep()) % 360
		Step(0)
	end
end

function RealmPlacementController:Apply(): boolean
	if not Preview or Pending then
		return false
	end
	Step(0)
	if not Valid or not Hit then
		return false
	end
	Pending = true
	RequestId += 1
	local Id = RequestId
	local Request = {
		Id = Id, Asset = Selected, Position = Hit.Position, Normal = Hit.Normal, Angle = Angle, Grid = Settings:GetGrid(),
	}
	if Moving then
		Request.PlacementId = Moving:GetAttribute("PlacementId")
		Service.Move:Fire(Request)
	else
		Service.Place:Fire(Request)
	end
	task.delay(8, function()
		if Pending and RequestId == Id then
			Pending = false
			AlertController:Alert("Placement timed out. Please try again.", "Warn")
		end
	end)

	return true
end

local function PlacementResult(Id: number, Success: boolean, Reason: string?)
	if not Pending or Id ~= RequestId then
		return
	end
	Pending = false
	if Success then
		if Moving then
			RealmPlacementController:Cancel()
		else
			if Preview and Selected then
				Placed:Fire(Preview, Selected.Category)
			end
			Step(0)
		end
	else
		AlertController:Alert(Reason or "Unable to place object.", "Warn")
	end
end

function RealmPlacementController.KnitInit()
	Editor = Knit.GetController("RealmEditorController")
	Pointer = Knit.GetController("RealmPointerController")
	ResourceController = Knit.GetController("RealmResourceController")
	AlertController = Knit.GetController("AlertController")
	Service = Knit.GetService("RealmBuildingService")
	InventoryService = Knit.GetService("InventoryService")
	Settings = Knit.GetController("RealmBuildSettingsController")
	Grid = Knit.GetController("RealmGridController")
	Selection = Knit.GetController("RealmSelectionController")
end

local function DuplicateShortcut(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	if not Editor:IsOpen() or UserInputService:GetFocusedTextBox() then
		return Enum.ContextActionResult.Pass
	end
	if State == Enum.UserInputState.Begin then
		local Source = Moving or Selection:GetTarget()
		if Source then
			RealmPlacementController:StartCopy(Source)
		end
	end

	return Enum.ContextActionResult.Sink
end

function RealmPlacementController.KnitStart()
	local function UpdateResources(Entries: { any })
		InventoryVersion += 1
		table.clear(OwnedResources)
		for _, Item in Entries do
			OwnedResources[Item.Name] = (OwnedResources[Item.Name] or 0) + (Item.Stack or 0)
		end
	end
	InventoryService.InventoryUpdated:Connect(UpdateResources)
	local Version = InventoryVersion
	task.spawn(function()
		local Success, Entries = pcall(function(): { any }
			return InventoryService:GetInventory()
		end)
		if Success and InventoryVersion == Version then
			UpdateResources(Entries)
		end
	end)

	Editor.Changed:Connect(function(Active: boolean)
		Service.Editing:Fire(Active)
		if Active then
			ContextActionService:BindActionAtPriority(DUPLICATE_ACTION, DuplicateShortcut, false,
				Enum.ContextActionPriority.High.Value + 200, Enum.KeyCode.F)
		else
			ContextActionService:UnbindAction(DUPLICATE_ACTION)
			RealmPlacementController:Cancel()
		end
	end)
	Settings.Changed:Connect(function()
		if Preview and not Pending then
			Step(0)
		end
	end)
	Service.PlacementResult:Connect(PlacementResult)
	Service.MovementResult:Connect(PlacementResult)
	UserInputService.InputBegan:Connect(function(Input: InputObject, Processed: boolean)
		if not Preview or TouchPlacement or Processed or Input == IgnoredInput or UserInputService:GetFocusedTextBox() then
			return
		end
		if Input.KeyCode == Enum.KeyCode.X and not Pending then
			RealmPlacementController:Cancel()
		elseif Input.KeyCode == Enum.KeyCode.R and not Pending then
			RealmPlacementController:Rotate()
		elseif Input.UserInputType == Enum.UserInputType.MouseButton1 and not Pending and not Pointer:IsOverUI() then
			RealmPlacementController:Apply()
		end
	end)
end

return RealmPlacementController
