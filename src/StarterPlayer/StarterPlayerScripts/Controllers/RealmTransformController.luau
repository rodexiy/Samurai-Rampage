local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)
local RealmTransformController = Knit.CreateController({ Name = "RealmTransformController" })
local Changed = Instance.new("BindableEvent")
local Selected = Instance.new("BindableEvent")
local Deselected = Instance.new("BindableEvent")
local ModeChanged = Instance.new("BindableEvent")
RealmTransformController.Changed = Changed.Event
RealmTransformController.ModeChanged = ModeChanged.Event
RealmTransformController.Selected = Selected.Event
RealmTransformController.Deselected = Deselected.Event

local Player = Players.LocalPlayer
local Editor, Placement, Deletion, Pointer, Gizmo, Service, AlertController, Settings, Grid
local VALID_COLOR = Color3.fromRGB(70, 200, 125)
local INVALID_COLOR = Color3.fromRGB(235, 55, 55)
local RENDER = "RealmTransformPreview"
local Active, Pending, Valid = false, false, false
local RequestId = 0
local Mode = "Move"
local Object: PVInstance? = nil
local Preview: Model? = nil
local Effects: Folder? = nil
local Highlight: Highlight? = nil
local Anchor: Part? = nil
local Bounds: Building.Bounds? = nil
local BaseBounds: Building.Bounds? = nil
local Origin = CFrame.identity
local Position, DragPosition = Vector3.zero, Vector3.zero
local Rotation, DragRotation = CFrame.identity, CFrame.identity
-- Scale is the factor relative to the catalog asset, BaseScale is the object's saved factor.
local Scale, BaseScale, DragScale, PreviewScale = 1, 1, 1, 1
local DragSize = Vector3.one
local DragBottom = 0
local DragCenter = Vector3.zero
local MODES = { "Move", "Rotate", "Scale" }
local HiddenParts: { [BasePart]: number } = {}
local WORLD_AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }

function RealmTransformController:IsActive(): boolean
	return Active
end

function RealmTransformController:IsPending(): boolean
	return Pending
end

function RealmTransformController:GetMode(): string
	return Mode
end

function RealmTransformController:GetAnchor(): BasePart?
	return Anchor
end

local function ClearSelection()
	Pending, Valid = false, false
	Gizmo:Hide()
	Grid:Hide()
	if Preview then
		Preview:Destroy()
	end
	if Effects then
		Effects:Destroy()
	end
	for Part, Transparency in HiddenParts do
		if Part.Parent then
			Part.LocalTransparencyModifier = Transparency
		end
	end
	table.clear(HiddenParts)
	Object, Preview, Effects, Highlight, Anchor, Bounds, BaseBounds = nil, nil, nil, nil, nil, nil, nil
end

local function CreateSelectionEffects()
	Effects = Instance.new("Folder")
	Effects.Name = "RealmTransformEffects"
	Effects.Parent = workspace
	Highlight = Instance.new("Highlight")
	Highlight.FillColor = Color3.fromRGB(65, 145, 255)
	Highlight.OutlineColor = Highlight.FillColor
	Highlight.FillTransparency = 0.5
	Highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	Highlight.Parent = Effects
end

function RealmTransformController:Cancel()
	if not Active then
		return
	end
	Active = false
	RunService:UnbindFromRenderStep(RENDER)
	ClearSelection()
	Changed:Fire(false)
end

function RealmTransformController:Deselect()
	if not Active or not Editor:IsOpen() then
		self:Cancel()
		return
	end

	ClearSelection()
	CreateSelectionEffects()
	Deselected:Fire()
end

-- Height of the box's lowest point relative to the pivot, at the current scale.
local function GetBottom(Frame: CFrame, Box: Building.Bounds): number
	local World = Frame * Box.Offset
	local Half = Box.Size / 2
	local Height = math.abs(World.RightVector.Y) * Half.X + math.abs(World.UpVector.Y) * Half.Y
		+ math.abs(World.LookVector.Y) * Half.Z

	return World.Position.Y - Height - Frame.Position.Y
end

local function Refresh()
	local Realm = Editor:GetRealm()
	if not Preview or not BaseBounds or not Anchor or not Realm then
		return
	end
	local Ratio = Scale / BaseScale
	local Target = PreviewScale * Ratio
	if math.abs(Preview:GetScale() - Target) > 0.0001 then
		Preview:ScaleTo(Target)
	end
	Bounds = Building.ScaleBounds(BaseBounds, Ratio)
	local Frame = Building.GetTransform(Origin, Position, Rotation)
	Preview:PivotTo(Frame)
	local Box = Frame * Bounds.Offset
	local Half = Bounds.Size / 2
	local Height = math.abs(Box.RightVector.Y) * Half.X + math.abs(Box.UpVector.Y) * Half.Y + math.abs(Box.LookVector.Y) * Half.Z
	Anchor.Position = Box.Position - Vector3.yAxis * (Height + 1.5)
	local Exclude: { Instance } = { Preview, Effects }
	if Object then
		table.insert(Exclude, Object)
	end
	if Player.Character then
		table.insert(Exclude, Player.Character)
	end
	Valid = Building.IsClear(Realm, Bounds, Frame, Exclude, true)
	if Highlight then
		local Color = if Valid then VALID_COLOR else INVALID_COLOR
		Highlight.Enabled = true
		Highlight.FillColor, Highlight.OutlineColor = Color, Color
		Highlight.FillTransparency = if Valid then 0.75 else 0.35
		Highlight.OutlineTransparency = if Valid then 0.3 else 0
	end
end

-- While moving, the snap grid lies under the object's base as a reference.
local function ShowGrid(Realm: Model, Pivot: CFrame, Box: Building.Bounds)
	local Size = Settings:GetGrid()
	if Mode ~= "Move" or Size <= 0 or Pending then
		Grid:Hide()
		return
	end
	local Center = (Pivot * Box.Offset).Position
	local Base = Vector3.new(Center.X, Pivot.Position.Y + GetBottom(Pivot, Box), Center.Z)
	local Plane = Building.GetGridPlane(Vector3.yAxis, Base, Realm:GetPivot().Position)
	Grid:Show(Plane, Vector3.yAxis, Base, Size)
end

local function Step()
	local Realm = Editor:GetRealm()
	if not Editor:IsOpen() or not Realm or (Object and not Building.IsEditableObject(Realm, Object, Player.UserId)) then
		RealmTransformController:Cancel()
		return
	end
	if Preview and Bounds then
		local Axes = if Mode == "Move" then WORLD_AXES else Building.GetTransformAxes(Origin, Rotation)
		Gizmo:Render(Preview:GetPivot() * Bounds.Offset, Bounds.Size, Axes)
		ShowGrid(Realm, Preview:GetPivot(), Bounds)
	elseif Highlight then
		Highlight.Adornee = if Pointer:IsTouch() then nil else Pointer:GetTarget(Realm)
	end
end

function RealmTransformController:CanScale(): boolean
	return Object ~= nil and Building.CanScale(Object)
end

function RealmTransformController:GetScale(): number
	return Scale
end

function RealmTransformController:SetMode(NextMode: string)
	if not Preview or not Bounds or Pending or not table.find(MODES, NextMode)
		or (NextMode == "Scale" and not self:CanScale()) then
		return
	end
	Mode = NextMode
	Gizmo:Show(Mode)
	Step()
	ModeChanged:Fire(Mode)
end

function RealmTransformController:CycleMode()
	local Index = table.find(MODES, Mode) or 1
	local NextMode = MODES[Index % #MODES + 1]
	if NextMode == "Scale" and not self:CanScale() then
		NextMode = MODES[1]
	end
	self:SetMode(NextMode)
end

-- Step edits for inputs without a drag gizmo (gamepad). Free placement moves one stud per step.
function RealmTransformController:Nudge(Direction: Vector3)
	if not Preview or Pending then
		return
	end
	local Size = Settings:GetGrid()
	Position += Direction * (if Size > 0 then Size else 1)
	Refresh()
	Knit.GetController("HapticsController"):Play("RealmStep")
end

function RealmTransformController:Turn(Steps: number)
	if not Preview or Pending then
		return
	end
	-- Turn about the world's up axis, so the result does not depend on the object's tilt.
	local Spin = CFrame.Angles(0, math.rad(Settings:GetRotationStep() * Steps), 0)
	Rotation = Origin.Rotation:Inverse() * Spin * Origin.Rotation * Rotation
	Refresh()
	Knit.GetController("HapticsController"):Play("RealmStep")
end

function RealmTransformController:Resize(Steps: number)
	if not Preview or not Bounds or Pending or not self:CanScale() then
		return
	end
	local Previous = Scale
	Scale = Building.SnapScale(Scale + Building.ScaleStep * Steps)
	if Scale == Previous then
		return
	end
	-- Keep the base on its surface, like the scale handles do.
	Position += Vector3.yAxis * GetBottom(Preview:GetPivot(), Bounds) * (1 - Scale / Previous)
	Refresh()
	Knit.GetController("HapticsController"):Play("RealmStep")
end

function RealmTransformController:Start(ObjectToEdit: PVInstance): boolean
	local Realm = Editor:GetRealm()
	if not Active or Pending or Placement:IsPending() or Deletion:IsPending() or not Editor:IsOpen()
		or not Realm or not Building.IsEditableObject(Realm, ObjectToEdit, Player.UserId)
		or #Building.GetParts(ObjectToEdit) == 0 then
		return false
	end
	ClearSelection()
	Placement:Cancel()
	Deletion:Stop()
	Object = ObjectToEdit
	Origin = ObjectToEdit:GetPivot()
	Position, Rotation = Origin.Position, CFrame.identity
	BaseScale = Building.GetScale(ObjectToEdit)
	Scale = BaseScale
	Effects = Instance.new("Folder")
	Effects.Name = "RealmTransformEffects"
	Effects.Parent = workspace
	Preview = Placement:CreatePreview(ObjectToEdit)
	Preview.Name = "RealmTransformPreview"
	Preview:PivotTo(Origin)
	Preview.Parent = Effects
	PreviewScale = Preview:GetScale()
	BaseBounds = Building.GetBounds(ObjectToEdit)
	Bounds = BaseBounds
	Anchor = Instance.new("Part")
	Anchor.Name = "ControlsAnchor"
	Anchor.Anchored = true
	Anchor.Transparency = 1
	Anchor.CanCollide, Anchor.CanTouch, Anchor.CanQuery = false, false, false
	Anchor.Size = Vector3.one * 0.1
	Anchor.Parent = Effects
	Highlight = Instance.new("Highlight")
	Highlight.Adornee = Preview
	Highlight.Enabled = false
	Highlight.FillColor = Color3.fromRGB(235, 55, 55)
	Highlight.OutlineColor = Highlight.FillColor
	Highlight.FillTransparency = 0.35
	Highlight.OutlineTransparency = 0
	Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	Highlight.Parent = Preview
	for _, Part in Building.GetParts(ObjectToEdit) do
		HiddenParts[Part] = Part.LocalTransparencyModifier
		Part.LocalTransparencyModifier = 1
	end
	Refresh()
	self:SetMode(if Mode == "Scale" and not self:CanScale() then "Move" else Mode)
	Selected:Fire()

	return true
end

function RealmTransformController:Toggle()
	if Active then
		self:Cancel()
		return
	end
	if not Editor:IsOpen() or Placement:IsPending() or Deletion:IsPending() then
		return
	end
	Placement:Cancel()
	Deletion:Stop()
	Active = true
	Mode = "Move"
	CreateSelectionEffects()
	RunService:BindToRenderStep(RENDER, Enum.RenderPriority.Last.Value + 4, Step)
	Changed:Fire(true)
end

function RealmTransformController:Apply(): boolean
	if not Object or not Preview or Pending then
		return false
	end
	local Frame = Preview:GetPivot()
	if (Frame.Position - Origin.Position).Magnitude < 0.001 and Frame.LookVector:Dot(Origin.LookVector) > 0.999999
		and Frame.UpVector:Dot(Origin.UpVector) > 0.999999 and Scale == BaseScale then
		self:Deselect()
		return true
	end
	Refresh()
	if not Valid then
		AlertController:Alert("This space is blocked or outside your realm.", "Warn")
		return false
	end
	Pending = true
	Gizmo:Hide()
	RequestId += 1
	local Id = RequestId
	Service.Transform:Fire({
		Id = Id, PlacementId = Object:GetAttribute("PlacementId"), Origin = Origin, Position = Position, Rotation = Rotation,
		Scale = if self:CanScale() then Scale else nil,
	})
	task.delay(8, function()
		if Pending and RequestId == Id then
			-- A late result may still commit; end this preview before another edit starts.
			RealmTransformController:Cancel()
			AlertController:Alert("Transform timed out. Please select the object again.", "Warn")
		end
	end)

	return true
end

function RealmTransformController.KnitInit()
	Editor = Knit.GetController("RealmEditorController")
	Placement = Knit.GetController("RealmPlacementController")
	Deletion = Knit.GetController("RealmDeletionController")
	Pointer = Knit.GetController("RealmPointerController")
	Gizmo = Knit.GetController("RealmGizmoController")
	AlertController = Knit.GetController("AlertController")
	Service = Knit.GetService("RealmBuildingService")
	Settings = Knit.GetController("RealmBuildSettingsController")
	Grid = Knit.GetController("RealmGridController")
end

-- Horizontal moves land the object's center on the grid lines; vertical moves keep whole steps from the start.
local function GetMoveOffset(Axis: number, Direction: Vector3, Delta: number): number
	local Size = Settings:GetGrid()
	local Realm = Editor:GetRealm()
	if Size <= 0 or Axis == 2 or not Realm then
		return Settings:SnapDistance(Delta)
	end
	local Start = (DragCenter - Realm:GetPivot().Position):Dot(Direction)

	return math.round((Start + Delta) / Size) * Size - Start
end

function RealmTransformController.KnitStart()
	Gizmo.Began:Connect(function(_Axis: number)
		DragPosition, DragRotation, DragScale = Position, Rotation, Scale
		DragSize = if Bounds then Bounds.Size else Vector3.one
		DragBottom = if Bounds and Preview then GetBottom(Preview:GetPivot(), Bounds) else 0
		DragCenter = if Bounds and Preview then (Preview:GetPivot() * Bounds.Offset).Position else Position
	end)
	Gizmo.Dragged:Connect(function(Axis: number, Delta: number)
		if not Preview or Pending then
			return
		end
		local Direction = WORLD_AXES[Axis]
		if Mode == "Move" then
			Position = DragPosition + Direction * GetMoveOffset(Axis, Direction, Delta)
		elseif Mode == "Scale" then
			-- Scaling about the pivot moves each face by half its size times the change in factor.
			-- The bottom stays on its surface, so vertical handles move by the full height.
			local Length = ({ DragSize.X, DragSize.Y, DragSize.Z })[Axis]
			local Reach = math.max(if Axis == 2 then Length else Length / 2, 0.25)
			Scale = Building.SnapScale(DragScale * (1 + Delta / Reach))
			Position = DragPosition + Vector3.yAxis * DragBottom * (1 - Scale / DragScale)
		else
			local Increment = Settings:GetRotationStep()
			local Value = math.round(Delta / Increment) * Increment
			local Angles = Direction * math.rad(Value % 360)
			Rotation = DragRotation * CFrame.Angles(Angles.X, Angles.Y, Angles.Z)
		end
		Refresh()
	end)
	Editor.Changed:Connect(function(Open: boolean)
		if not Open then
			RealmTransformController:Cancel()
		end
	end)
	Placement.Started:Connect(function()
		RealmTransformController:Cancel()
	end)
	Deletion.Changed:Connect(function(Deleting: boolean)
		if Deleting then
			RealmTransformController:Cancel()
		end
	end)
	Service.TransformResult:Connect(function(Id: number, Success: boolean, Reason: string?)
		if not Pending or Id ~= RequestId then
			return
		end
		Pending = false
		if Success then
			RealmTransformController:Deselect()
		else
			RealmTransformController:SetMode(Mode)
			AlertController:Alert(Reason or "Unable to transform object.", "Warn")
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		RealmTransformController:Cancel()
	end)
	UserInputService.InputBegan:Connect(function(Input: InputObject, Processed: boolean)
		if not Active or Pending or Processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if Input.KeyCode == Enum.KeyCode.X then
			RealmTransformController:Cancel()
		elseif Input.KeyCode == Enum.KeyCode.Return then
			RealmTransformController:Apply()
		elseif Input.KeyCode == Enum.KeyCode.R then
			RealmTransformController:CycleMode()
		elseif not Object and Input.UserInputType == Enum.UserInputType.MouseButton1 then
			local Realm = Editor:GetRealm()
			local Target = Realm and Pointer:GetTarget(Realm)
			if Target then
				RealmTransformController:Start(Target)
			end
		end
	end)
end

return RealmTransformController
