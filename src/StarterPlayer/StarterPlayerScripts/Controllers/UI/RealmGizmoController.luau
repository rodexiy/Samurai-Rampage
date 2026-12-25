local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RealmGizmoController = Knit.CreateController({ Name = "RealmGizmoController" })
local Began = Instance.new("BindableEvent")
local Dragged = Instance.new("BindableEvent")
RealmGizmoController.Began = Began.Event
RealmGizmoController.Dragged = Dragged.Event

type Piece = { Part: BasePart, Local: CFrame }
type Handle = {
	Axis: number, Sign: number, Model: Model,
	Pieces: { Piece }, Samples: { Vector3 }, Reach: number,
}
type DragState = {
	Input: InputObject, Handle: Handle, Direction: Vector3, Center: Vector3, Start: Vector2,
	ScreenDirection: Vector2, PixelsPerStud: number, Coordinate: number?,
	Radial: Vector3?, LastAngle: number, Angle: number,
}

-- Studio-style handles: arrows (move), balls (scale) and rings (rotate), built from local parts.
-- HANDLE_SCALE is the handle size per stud of camera distance, which keeps them the same size on screen.
-- A hovered or dragged handle gets darker and ACTIVE_GROW times thicker.
local HANDLE_SCALE = 0.045
local MIN_UNIT = 0.12
local RING_SEGMENTS = 36
local ACTIVE_GROW = 1.3
local ACTIVE_DARKEN = 0.3
local PICK_ACTION = "RealmGizmoPick"
local COLORS = { Color3.fromRGB(235, 70, 70), Color3.fromRGB(80, 210, 105), Color3.fromRGB(70, 140, 245) }
local LOCAL_AXES = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
-- Roblox has no cone part, so the arrow tip uses a cone mesh pointing up its Y axis.
local CONE_MESH = "rbxassetid://1033714"
local CONE_SIZE = Vector3.new(2.00932, 0.75, 2.00932)

local Mode = "Move"
local Container: Folder? = nil
local Handles: { Handle } = {}
local Hovered: Handle? = nil
local Drag: DragState? = nil
local Frame = CFrame.identity
local Directions = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
local LastLayout = ""
local LastFrame: CFrame? = nil
local Extents = { 0, 0, 0 }
local Unit = MIN_UNIT
local Pointer

local function GetRay(Position: Vector2): Ray?
	local Camera = workspace.CurrentCamera

	return if Camera then Camera:ViewportPointToRay(Position.X, Position.Y) else nil
end

local function Project(Point: Vector3): Vector2
	local Camera = workspace.CurrentCamera
	if not Camera then
		return Vector2.zero
	end
	local Screen = Camera:WorldToViewportPoint(Point)

	return Vector2.new(Screen.X, Screen.Y)
end

-- Position along the axis line closest to the pointer ray.
local function AxisCoordinate(Ray: Ray, Center: Vector3, Direction: Vector3): number?
	local Dot = Ray.Direction:Dot(Direction)
	local Denominator = 1 - Dot * Dot
	if Denominator < 0.01 then
		return nil
	end
	local Offset = Ray.Origin - Center

	return (Offset:Dot(Direction) - Offset:Dot(Ray.Direction) * Dot) / Denominator
end

-- Direction from the center to where the pointer ray crosses the ring's plane.
local function PlaneRadial(Ray: Ray, Center: Vector3, Normal: Vector3): Vector3?
	local Dot = Ray.Direction:Dot(Normal)
	if math.abs(Dot) < 0.03 then
		return nil
	end
	local Distance = (Center - Ray.Origin):Dot(Normal) / Dot
	local Radial = Ray.Origin + Ray.Direction * Distance - Center

	return if Distance > 0 and Radial.Magnitude > 0.01 then Radial.Unit else nil
end

local function IsActive(Handle: Handle): boolean
	return Hovered == Handle or (Drag ~= nil and Drag.Handle == Handle)
end

local function LayoutArrow(Handle: Handle, Grow: number)
	local Direction = LOCAL_AXES[Handle.Axis] * Handle.Sign
	local Side = LOCAL_AXES[Handle.Axis % 3 + 1]
	local Base = Direction * (Extents[Handle.Axis] + Unit * 0.6)
	local Length, Thickness = Unit * 3.2, Unit * 0.26 * Grow
	local TipHeight, TipWidth = Unit * 1.2 * Grow, Unit * 0.9 * Grow
	local Shaft = Handle.Pieces[1]
	Shaft.Part.Size = Vector3.new(Length, Thickness, Thickness)
	Shaft.Local = CFrame.fromMatrix(Base + Direction * Length / 2, Direction, Side)

	-- The cone sits on the end of the shaft with its point along the axis.
	local Tip = Handle.Pieces[2]
	local Mesh = Tip.Part:FindFirstChildWhichIsA("SpecialMesh") :: SpecialMesh
	Mesh.Scale = Vector3.new(TipWidth, TipHeight, TipWidth) / CONE_SIZE
	Tip.Local = CFrame.fromMatrix(Base + Direction * (Length + TipHeight / 2), Side, Direction)

	table.clear(Handle.Samples)
	for Step = 0, 8 do
		table.insert(Handle.Samples, Base + Direction * (Length + TipHeight) * Step / 8)
	end
	Handle.Reach = Unit * 0.6 * Grow
end

local function LayoutBall(Handle: Handle, Grow: number)
	local Direction = LOCAL_AXES[Handle.Axis] * Handle.Sign
	local Center = Direction * (Extents[Handle.Axis] + Unit * 1.4)
	Handle.Pieces[1].Part.Size = Vector3.one * Unit * 1.2 * Grow
	Handle.Pieces[1].Local = CFrame.new(Center)
	Handle.Samples = { Center }
	Handle.Reach = Unit * 0.85 * Grow
end

local function LayoutRing(Handle: Handle, Grow: number)
	local Axis = LOCAL_AXES[Handle.Axis]
	local U = LOCAL_AXES[Handle.Axis % 3 + 1]
	local V = Axis:Cross(U)
	local Radius, Thickness = Unit * 3.4, Unit * 0.2 * Grow
	table.clear(Handle.Samples)
	for Index, Piece in Handle.Pieces do
		local From = (Index - 1) / RING_SEGMENTS * math.pi * 2
		local To = Index / RING_SEGMENTS * math.pi * 2
		local First = (U * math.cos(From) + V * math.sin(From)) * Radius
		local Last = (U * math.cos(To) + V * math.sin(To)) * Radius
		local Middle = (First + Last) / 2
		Piece.Part.Size = Vector3.new((Last - First).Magnitude + Thickness * 0.5, Thickness, Thickness)
		Piece.Local = CFrame.fromMatrix(Middle, (Last - First).Unit, Axis)
		table.insert(Handle.Samples, Middle)
	end
	Handle.Reach = Unit * 0.45 * Grow
end

local function LayoutHandle(Handle: Handle)
	local Grow = if IsActive(Handle) then ACTIVE_GROW else 1
	if Mode == "Rotate" then
		LayoutRing(Handle, Grow)
	elseif Mode == "Scale" then
		LayoutBall(Handle, Grow)
	else
		LayoutArrow(Handle, Grow)
	end
end

local function PlaceParts(Targets: { Handle })
	local Parts: { BasePart } = {}
	local Frames: { CFrame } = {}
	for _, Handle in Targets do
		for _, Piece in Handle.Pieces do
			table.insert(Parts, Piece.Part)
			table.insert(Frames, Frame * Piece.Local)
		end
	end
	workspace:BulkMoveTo(Parts, Frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Darkens and enlarges the handle while it is hovered or dragged.
local function Paint(Handle: Handle)
	local Color = COLORS[Handle.Axis]
	if IsActive(Handle) then
		Color = Color:Lerp(Color3.new(0, 0, 0), ACTIVE_DARKEN)
	end
	for _, Piece in Handle.Pieces do
		Piece.Part.Color = Color
	end
	if LastFrame then
		LayoutHandle(Handle)
		PlaceParts({ Handle })
	end
end

-- Picks the handle whose shape passes closest to the pointer ray, even when it is behind other geometry.
local function Pick(Position: Vector2): Handle?
	local Ray = GetRay(Position)
	if not Ray then
		return nil
	end
	local Best: Handle?, BestScore = nil, math.huge
	for _, Handle in Handles do
		for _, Sample in Handle.Samples do
			local Point = Frame * Sample
			local Depth = (Point - Ray.Origin):Dot(Ray.Direction)
			if Depth > 0 then
				local Score = (Point - (Ray.Origin + Ray.Direction * Depth)).Magnitude / Handle.Reach
				if Score < 1 and Score < BestScore then
					Best, BestScore = Handle, Score
				end
			end
		end
	end

	return Best
end

local function SetHovered(Handle: Handle?)
	if Hovered == Handle then
		return
	end
	local Previous = Hovered
	Hovered = Handle
	if Previous then
		Paint(Previous)
	end
	if Handle then
		Paint(Handle)
	end
end

function RealmGizmoController:IsDragging(): boolean
	return Drag ~= nil
end

function RealmGizmoController:Hide()
	Drag, Hovered, LastFrame = nil, nil, nil
	LastLayout = ""
	ContextActionService:UnbindAction(PICK_ACTION)
	if Container then
		Container:Destroy()
	end
	Container = nil
	table.clear(Handles)
end

local function BeginDrag(Handle: Handle, Position: Vector2, Input: InputObject)
	local Ray = GetRay(Position)
	if Drag or not Ray then
		return
	end
	local Direction = Directions[Handle.Axis]
	local Center = Frame.Position
	local ScreenDirection = Project(Center + Direction) - Project(Center)
	Drag = {
		Input = Input,
		Handle = Handle, Direction = Direction, Center = Center, Start = Position,
		ScreenDirection = if ScreenDirection.Magnitude > 0.01 then ScreenDirection.Unit else Vector2.xAxis,
		PixelsPerStud = math.max(ScreenDirection.Magnitude, 1),
		Coordinate = AxisCoordinate(Ray, Center, Direction),
		Radial = PlaneRadial(Ray, Center, Direction), LastAngle = 0, Angle = 0,
	}
	Paint(Handle)
	Began:Fire(Handle.Axis)
end

local function UpdateRotation(Current: DragState, Ray: Ray, Position: Vector2)
	local Radial = PlaneRadial(Ray, Current.Center, Current.Direction)
	if Radial and Current.Radial then
		-- Accumulate the signed angle so dragging past 180 degrees keeps turning the same way.
		local Angle = math.atan2(Current.Direction:Dot(Current.Radial:Cross(Radial)), Current.Radial:Dot(Radial))
		Current.Angle += (Angle - Current.LastAngle + math.pi) % (math.pi * 2) - math.pi
		Current.LastAngle = Angle
	else
		-- The ring is edge-on, so fall back to horizontal pointer travel.
		Current.Angle = (Position.X - Current.Start.X) / 100
	end
	Dragged:Fire(Current.Handle.Axis, math.deg(Current.Angle))
end

local function UpdateDrag(Position: Vector2)
	local Current = Drag
	local Ray = GetRay(Position)
	if not Current or not Ray then
		return
	end
	if Mode == "Rotate" then
		UpdateRotation(Current, Ray, Position)
		return
	end

	local Coordinate = AxisCoordinate(Ray, Current.Center, Current.Direction)
	local Distance = if Coordinate and Current.Coordinate then Coordinate - Current.Coordinate
		else (Position - Current.Start):Dot(Current.ScreenDirection) / Current.PixelsPerStud
	-- Move reports a signed distance along the axis; scale reports how far the grabbed face moved outward.
	Dragged:Fire(Current.Handle.Axis, if Mode == "Move" then Distance else Distance * Current.Handle.Sign)
end

local function EndDrag()
	local Current = Drag
	Drag = nil
	if Current then
		Paint(Current.Handle)
	end
end

local function GetPosition(Input: InputObject): Vector2
	return if Input.UserInputType == Enum.UserInputType.Touch
		then Vector2.new(Input.Position.X, Input.Position.Y) else UserInputService:GetMouseLocation()
end

-- Clicks on a handle are sunk so the camera and other tools ignore them; anything else passes through.
local function HandlePick(_Action: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if State ~= Enum.UserInputState.Begin then
		if Drag and Drag.Input == Input then
			if State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
				EndDrag()
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end
	if Drag or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox()
		or (Pointer:IsGamepad() and Pointer:IsNavigatingUi()) then
		return Enum.ContextActionResult.Pass
	end
	local Position = GetPosition(Input)
	local Handle = Pick(Position)
	if not Handle then
		return Enum.ContextActionResult.Pass
	end
	BeginDrag(Handle, Position, Input)

	return Enum.ContextActionResult.Sink
end

local function AddPart(Handle: Handle, ClassName: string): BasePart
	local Part = Instance.new(ClassName) :: BasePart
	Part.Anchored = true
	Part.CanCollide, Part.CanTouch, Part.CanQuery = false, false, false
	Part.CastShadow = false
	Part.Material = Enum.Material.SmoothPlastic
	Part.Color = COLORS[Handle.Axis]
	Part.Parent = Handle.Model
	table.insert(Handle.Pieces, { Part = Part, Local = CFrame.identity })

	return Part
end

local function AddHandle(Axis: number, Sign: number): Handle
	local Model = Instance.new("Model")
	Model.Name = "Axis" .. Axis .. (if Sign > 0 then "Positive" else "Negative")
	Model.Parent = Container
	local Handle: Handle = { Axis = Axis, Sign = Sign, Model = Model, Pieces = {}, Samples = {}, Reach = 1 }
	if Mode == "Rotate" then
		for _ = 1, RING_SEGMENTS do
			(AddPart(Handle, "Part") :: Part).Shape = Enum.PartType.Cylinder
		end
	elseif Mode == "Scale" then
		(AddPart(Handle, "Part") :: Part).Shape = Enum.PartType.Ball
	else
		(AddPart(Handle, "Part") :: Part).Shape = Enum.PartType.Cylinder
		local Mesh = Instance.new("SpecialMesh")
		Mesh.MeshType = Enum.MeshType.FileMesh
		Mesh.MeshId = CONE_MESH
		Mesh.Parent = AddPart(Handle, "Part")
	end
	Paint(Handle)
	table.insert(Handles, Handle)

	return Handle
end

function RealmGizmoController:Show(NextMode: string)
	self:Hide()
	Mode = NextMode
	local Folder = Instance.new("Folder")
	Folder.Name = "RealmTransformGizmo"
	-- Inside the camera the parts stay local and out of the way of world queries.
	Folder.Parent = workspace.CurrentCamera
	Container = Folder
	for Axis = 1, 3 do
		if Mode == "Rotate" then
			AddHandle(Axis, 1)
		else
			AddHandle(Axis, -1)
			AddHandle(Axis, 1)
		end
	end
	ContextActionService:BindActionAtPriority(PICK_ACTION, HandlePick, false, Enum.ContextActionPriority.High.Value + 300,
		Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch)
end

-- Places the handles around the object's box, oriented to the given axes.
function RealmGizmoController:Render(Box: CFrame, Size: Vector3, NextDirections: { Vector3 })
	local Camera = workspace.CurrentCamera
	if not Container or not Camera then
		return
	end
	Directions = NextDirections
	local Half = Size / 2
	for Index, Direction in NextDirections do
		Extents[Index] = math.abs(Direction:Dot(Box.RightVector)) * Half.X + math.abs(Direction:Dot(Box.UpVector)) * Half.Y
			+ math.abs(Direction:Dot(Box.LookVector)) * Half.Z
	end
	Unit = math.max((Camera.CFrame.Position - Box.Position).Magnitude * HANDLE_SCALE, MIN_UNIT)
	Frame = CFrame.fromMatrix(Box.Position, NextDirections[1], NextDirections[2], NextDirections[3])

	local Layout = string.format("%.3f|%.3f|%.3f|%.3f", Extents[1], Extents[2], Extents[3], Unit)
	local Relayout = Layout ~= LastLayout
	if Relayout then
		LastLayout = Layout
		for _, Handle in Handles do
			LayoutHandle(Handle)
		end
	end
	if Relayout or LastFrame ~= Frame then
		LastFrame = Frame
		PlaceParts(Handles)
	end
end

function RealmGizmoController.KnitInit()
	Pointer = Knit.GetController("RealmPointerController")
end

function RealmGizmoController.KnitStart()
	UserInputService.InputChanged:Connect(function(Input: InputObject)
		if not Container then
			return
		end
		if Input.UserInputType == Enum.UserInputType.MouseMovement then
			local Position = UserInputService:GetMouseLocation()
			if Drag and Drag.Input.UserInputType == Enum.UserInputType.MouseButton1 then
				UpdateDrag(Position)
			else
				SetHovered(Pick(Position))
			end
		elseif Input.UserInputType == Enum.UserInputType.Touch and Drag and Drag.Input == Input then
			UpdateDrag(Vector2.new(Input.Position.X, Input.Position.Y))
		end
	end)
	UserInputService.InputEnded:Connect(function(Input: InputObject)
		if Drag and Drag.Input == Input then
			EndDrag()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(EndDrag)
	UserInputService.TextBoxFocused:Connect(EndDrag)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(EndDrag)
	GuiService.MenuOpened:Connect(EndDrag)
end

return RealmGizmoController
