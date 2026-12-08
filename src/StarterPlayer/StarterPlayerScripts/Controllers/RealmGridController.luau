local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local RealmGridController = Knit.CreateController({ Name = "RealmGridController" })

local LINE_COLOR = Color3.fromRGB(255, 255, 255)
local LINE_TRANSPARENCY = 0.6
local LINE_THICKNESS = 1.5
local SURFACE_OFFSET = 0.05
local TARGET_RADIUS = 12
local Folder: Folder? = nil
local Anchor: Part? = nil
local Lines: { LineHandleAdornment } = {}
local LastKey: string? = nil

local function GetLine(Index: number): LineHandleAdornment
	local Line = Lines[Index]
	if Line then
		return Line
	end

	Line = Instance.new("LineHandleAdornment")
	Line.Name = "GridLine"
	Line.Thickness = LINE_THICKNESS
	Line.Color3 = LINE_COLOR
	Line.Transparency = LINE_TRANSPARENCY
	Line.AlwaysOnTop = true
	Line.Adornee = Anchor
	Line.Parent = Folder
	Lines[Index] = Line

	return Line
end

local function DrawLine(Index: number, From: Vector3, To: Vector3)
	local Line = GetLine(Index)
	Line.Length = (To - From).Magnitude
	Line.CFrame = (Anchor :: Part).CFrame:ToObjectSpace(CFrame.lookAt(From, To))
	Line.Visible = true
end

function RealmGridController:Hide()
	LastKey = nil
	if Folder then
		Folder.Parent = nil
	end
end

-- Draws the grid around Focus on Plane, whose local X and Y axes are the grid axes.
function RealmGridController:Show(Plane: CFrame, Normal: Vector3, Focus: Vector3, Grid: number)
	if Grid <= 0 then
		self:Hide()
		return
	end
	if not Folder then
		Folder = Instance.new("Folder")
		Folder.Name = "RealmGridOverlay"
		-- Handle adornments do not render on Terrain, so the lines hang from an invisible anchor at the grid center.
		local Part = Instance.new("Part")
		Part.Name = "GridAnchor"
		Part.Anchored = true
		Part.Transparency = 1
		Part.CanCollide, Part.CanTouch, Part.CanQuery = false, false, false
		Part.CastShadow = false
		Part.Size = Vector3.one * 0.1
		Part.Parent = Folder
		Anchor = Part
	end
	Folder.Parent = workspace

	local Local = Plane:PointToObjectSpace(Focus)
	local CenterX, CenterY = math.round(Local.X / Grid), math.round(Local.Y / Grid)
	local Cells = math.clamp(math.ceil(TARGET_RADIUS / Grid), 3, 12)
	local Surface = Plane + Normal * SURFACE_OFFSET
	-- Redraw only after the focus changes cell or the surface moves noticeably.
	local Position, Look = Surface.Position, Surface.LookVector
	local Key = string.format("%d:%d:%d:%.1f:%.1f:%.1f:%.2f:%.2f:%.2f", CenterX, CenterY, Grid,
		Position.X, Position.Y, Position.Z, Look.X, Look.Y, Look.Z)
	if Key == LastKey then
		return
	end
	LastKey = Key
	;(Anchor :: Part).CFrame = Surface * CFrame.new(CenterX * Grid, CenterY * Grid, 0)

	local Low, High = -Cells * Grid, Cells * Grid
	local Used = 0
	for Offset = -Cells, Cells do
		local X, Y = (CenterX + Offset) * Grid, (CenterY + Offset) * Grid
		Used += 1
		DrawLine(Used, Surface:PointToWorldSpace(Vector3.new(X, CenterY * Grid + Low, 0)),
			Surface:PointToWorldSpace(Vector3.new(X, CenterY * Grid + High, 0)))
		Used += 1
		DrawLine(Used, Surface:PointToWorldSpace(Vector3.new(CenterX * Grid + Low, Y, 0)),
			Surface:PointToWorldSpace(Vector3.new(CenterX * Grid + High, Y, 0)))
	end
	for Index = Used + 1, #Lines do
		Lines[Index].Visible = false
	end
end

return RealmGridController
