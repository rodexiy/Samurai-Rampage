local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local InputMode = require(ReplicatedStorage.Shared.InputMode)

-- The cursor of the skill tree. With a gamepad it stays in the center and the tree moves under it;
-- on touch it marks the tapped node.
-- Positions are in the space of InputObject.Position and AbsolutePosition.
local SkillTreeCursorController = Knit.CreateController({ Name = "SkillTreeCursorController" })

-- Screen heights per second with the stick fully tilted
local CURSOR_SPEED = 0.9
-- Slows the cursor on a node, so it is easy to stop there
local NODE_SPEED = 0.55
local PICK_RADIUS = 36
local FOLLOW_SPEED = 16
local IDLE_COLOR = Color3.new(1, 1, 1)
local IDLE_SCALE = 0.6

local SceneController, HapticsController
local Area: GuiObject
local Cursor: GuiObject? = nil
local Ring: GuiObject? = nil
local RingStroke: UIStroke? = nil
local NameLabel: TextLabel? = nil
local Position = Vector2.zero
local Target: string? = nil
local RingScale = IDLE_SCALE

local function GetMode(): InputMode.Mode
	return InputMode.FromPreference(UserInputService.PreferredInput)
end

local function IsShown(): boolean
	local Mode = GetMode()
	return Mode == "Gamepad" or (Mode == "Touch" and Target ~= nil)
end

local function GetCenter(): Vector2
	return Area.AbsolutePosition + Area.AbsoluteSize / 2
end

local function Contains(Object: GuiObject, Point: Vector2): boolean
	local Offset = Point - Object.AbsolutePosition
	local Size = Object.AbsoluteSize
	return Offset.X >= 0 and Offset.Y >= 0 and Offset.X <= Size.X and Offset.Y <= Size.Y
end

local function SetTarget(Name: string?)
	if Target == Name then
		return
	end

	Target = Name
	if NameLabel then
		NameLabel.Text = Name or ""
	end
	if Name then
		HapticsController:Play("UIHover")
	end
end

-- Rests on the target while the camera moves; lets go when it leaves the screen
local function FollowTarget(DeltaTime: number)
	local Point = Target and SceneController:GetNodeOnScreen(Target)
	if not Point or not Contains(Area, Point) then
		SetTarget(nil)
		return
	end

	Position = Position:Lerp(Point, 1 - math.exp(-FOLLOW_SPEED * DeltaTime))
end

local function Draw(DeltaTime: number)
	if not Cursor then
		return
	end

	local Offset = Position - Area.AbsolutePosition
	Cursor.Position = UDim2.fromOffset(Offset.X, Offset.Y)
	if Ring then
		RingScale += ((if Target then 1 else IDLE_SCALE) - RingScale) * (1 - math.exp(-FOLLOW_SPEED * DeltaTime))
		Ring.Size = UDim2.fromScale(RingScale, RingScale)
	end
	if RingStroke then
		local _, Color = SceneController:GetNodeOnScreen(Target)
		RingStroke.Color = Color or IDLE_COLOR
	end
end

function SkillTreeCursorController:Create(Screen: ScreenGui, InputArea: GuiObject)
	Area = InputArea
	Cursor = Screen:FindFirstChild("Cursor") :: GuiObject?
	if not Cursor then
		warn("Skill tree cursor missing: Assets.UIS.Menu.SkillTree.Cursor")
		return
	end

	Cursor.Visible = false
	Ring = Cursor:FindFirstChild("Ring") :: GuiObject?
	RingStroke = Ring and Ring:FindFirstChildWhichIsA("UIStroke")
	NameLabel = Cursor:FindFirstChild("NodeName") :: TextLabel?
end

function SkillTreeCursorController:Reset()
	Position = GetCenter()
	SetTarget(nil)
	if Cursor then
		Cursor.Visible = false
	end
end

function SkillTreeCursorController:Mark(Name: string)
	if GetMode() ~= "Touch" then
		return
	end

	Position = SceneController:GetNodeOnScreen(Name) or Position
	SetTarget(Name)
end

-- How many pixels the cursor crosses in this frame. Tilting the stick less gives finer control.
function SkillTreeCursorController:GetMovement(Stick: Vector2, DeltaTime: number): Vector2
	local Speed = Area.AbsoluteSize.Y * CURSOR_SPEED * (if Target then NODE_SPEED else 1)
	return Vector2.new(Stick.X, -Stick.Y) * math.min(Stick.Magnitude, 1) * Speed * DeltaTime
end

-- Runs after the camera moved in this frame.
function SkillTreeCursorController:Update(DeltaTime: number)
	if IsShown() then
		if GetMode() == "Gamepad" then
			Position = GetCenter()
			SetTarget(SceneController:GetNodeAtPosition(Position, PICK_RADIUS))
		else
			FollowTarget(DeltaTime)
		end
		Draw(DeltaTime)
	end

	if Cursor then
		Cursor.Visible = IsShown()
	end
end

function SkillTreeCursorController:Press()
	if Target then
		HapticsController:Play("UIClick")
		SceneController:SelectNode(Target)
	end
end

function SkillTreeCursorController.KnitInit()
	SceneController = Knit.GetController("SkillTreeSceneController")
	HapticsController = Knit.GetController("HapticsController")
end

return SkillTreeCursorController
