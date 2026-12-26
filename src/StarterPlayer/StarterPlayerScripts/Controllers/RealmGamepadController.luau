local ContextActionService = game:GetService("ContextActionService")
local GamepadService = game:GetService("GamepadService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local InputMode = require(ReplicatedStorage.Shared.InputMode)

-- Gamepad controls for the Mental Realm editor. Aiming uses the reticle flow shared with touch.
local RealmGamepadController = Knit.CreateController({ Name = "RealmGamepadController" })
local CatalogChanged = Instance.new("BindableEvent")
RealmGamepadController.CatalogChanged = CatalogChanged.Event

local Player = Players.LocalPlayer
local ACTION = "RealmGamepad"
local PRIORITY = Enum.ContextActionPriority.High.Value + 250
local EXIT_HOLD_TIME = 0.4
local KEYS = {
	Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1,
	Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight,
}

local Editor, Pointer, Reticle, Placement, Transform, Deletion, History, Selection
local CatalogOpen = false
local CatalogGamepad: Enum.UserInputType?
local CrosshairGui: ScreenGui? = nil
local ExitPress: InputObject?
local OwnsCursor = false
local PreviousSelection: GuiObject?

local function IsActive(): boolean
	return Editor:IsOpen() and Pointer:IsGamepad() and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox()
end

function RealmGamepadController:IsCatalogOpen(): boolean
	return CatalogOpen
end

function RealmGamepadController:SetCatalogOpen(Open: boolean, Gamepad: Enum.UserInputType?)
	local Wanted = Open and IsActive()
	if Wanted == CatalogOpen then
		return
	end

	CatalogOpen = Wanted
	CatalogGamepad = if Wanted then Gamepad else nil
	if Wanted then
		PreviousSelection = GuiService.SelectedObject
		GuiService.SelectedObject = nil
		OwnsCursor = not GamepadService.GamepadCursorEnabled
		if OwnsCursor then
			local PlayerGui = Player:FindFirstChildWhichIsA("PlayerGui")
			local Screen = PlayerGui and PlayerGui:FindFirstChild("RealmEdit")
			local List = Screen and Screen:FindFirstChild("List") :: GuiObject?
			GamepadService:EnableGamepadCursor(if List and List.Visible then List else nil)
		end
	else
		if OwnsCursor and GamepadService.GamepadCursorEnabled then
			GamepadService:DisableGamepadCursor()
		end
		OwnsCursor = false
		local FocusedObject = GuiService.SelectedObject
		local Screen = Player.PlayerGui:FindFirstChild("RealmEdit")
		if FocusedObject and Screen and FocusedObject:IsDescendantOf(Screen) then
			GuiService.SelectedObject = nil
		end
		if not Editor:IsOpen() and not GuiService.SelectedObject and PreviousSelection and PreviousSelection.Parent then
			GuiService.SelectedObject = PreviousSelection
		end
		PreviousSelection = nil
	end
	CatalogChanged:Fire(CatalogOpen)
end

local function RenderCrosshair()
	local Wanted = Editor:IsOpen() and Pointer:IsGamepad() and not Pointer:IsNavigatingUi()
	if Wanted == (CrosshairGui ~= nil) then
		return
	end
	if CrosshairGui then
		CrosshairGui:Destroy()
		CrosshairGui = nil
		return
	end

	local Gui = Instance.new("ScreenGui")
	Gui.Name = "RealmGamepadCrosshair"
	Gui.IgnoreGuiInset = true
	Gui.ResetOnSpawn = false
	Gui.ScreenInsets = Enum.ScreenInsets.None
	Gui.DisplayOrder = 20
	local Ring = Instance.new("Frame")
	Ring.AnchorPoint = Vector2.one / 2
	Ring.Position = UDim2.fromScale(0.5, 0.5)
	Ring.Size = UDim2.fromOffset(18, 18)
	Ring.BackgroundTransparency = 1
	Ring.Active = false
	Ring.Parent = Gui
	Instance.new("UICorner", Ring).CornerRadius = UDim.new(1, 0)
	local Stroke = Instance.new("UIStroke")
	Stroke.Color = Color3.new(1, 1, 1)
	Stroke.Thickness = 2
	Stroke.Parent = Ring
	local Dot = Instance.new("Frame")
	Dot.AnchorPoint = Vector2.one / 2
	Dot.Position = UDim2.fromScale(0.5, 0.5)
	Dot.Size = UDim2.fromOffset(4, 4)
	Dot.BackgroundColor3 = Color3.new(1, 1, 1)
	Dot.Parent = Ring
	Instance.new("UICorner", Dot).CornerRadius = UDim.new(1, 0)
	Gui.Parent = Player:WaitForChild("PlayerGui")
	CrosshairGui = Gui
end

-- D-pad moves along the world axis closest to where the camera looks, so "up" always moves away.
local function GetNudgeDirection(Key: Enum.KeyCode): Vector3?
	local Camera = workspace.CurrentCamera
	if not Camera then
		return nil
	end
	local function Snap(Vector: Vector3): Vector3
		return if math.abs(Vector.X) >= math.abs(Vector.Z)
			then Vector3.xAxis * math.sign(Vector.X) else Vector3.zAxis * math.sign(Vector.Z)
	end
	local Forward = Snap(Camera.CFrame.LookVector)
	local Right = Snap(Camera.CFrame.RightVector)

	return if Key == Enum.KeyCode.DPadUp then Forward
		elseif Key == Enum.KeyCode.DPadDown then -Forward
		elseif Key == Enum.KeyCode.DPadRight then Right
		elseif Key == Enum.KeyCode.DPadLeft then -Right
		else nil
end

local function TransformInput(Key: Enum.KeyCode)
	local TransformMode = Transform:GetMode()
	if Key == Enum.KeyCode.ButtonA then
		Reticle:Activate("Apply")
	elseif Key == Enum.KeyCode.ButtonB then
		Reticle:Activate("Close")
	elseif Key == Enum.KeyCode.ButtonY then
		Transform:CycleMode()
	elseif TransformMode == "Move" then
		if Key == Enum.KeyCode.ButtonR1 or Key == Enum.KeyCode.ButtonL1 then
			Transform:Nudge(Vector3.yAxis * (if Key == Enum.KeyCode.ButtonR1 then 1 else -1))
		else
			local Direction = GetNudgeDirection(Key)
			if Direction then
				Transform:Nudge(Direction)
			end
		end
	elseif TransformMode == "Rotate" then
		if Key == Enum.KeyCode.DPadLeft or Key == Enum.KeyCode.ButtonL1 then
			Transform:Turn(1)
		elseif Key == Enum.KeyCode.DPadRight or Key == Enum.KeyCode.ButtonR1 then
			Transform:Turn(-1)
		end
	elseif TransformMode == "Scale" then
		if Key == Enum.KeyCode.DPadUp or Key == Enum.KeyCode.ButtonR1 then
			Transform:Resize(1)
		elseif Key == Enum.KeyCode.DPadDown or Key == Enum.KeyCode.ButtonL1 then
			Transform:Resize(-1)
		end
	end
end

local function SelectInput(Key: Enum.KeyCode)
	if Key == Enum.KeyCode.ButtonA then
		Reticle:Activate("Move")
	elseif Key == Enum.KeyCode.ButtonX then
		Reticle:Activate("Delete")
	elseif Key == Enum.KeyCode.ButtonY then
		Reticle:Activate("Transform")
	elseif Key == Enum.KeyCode.ButtonR1 then
		local Target = Reticle:GetTarget()
		if Target then
			Placement:StartCopy(Target)
		end
	elseif Key == Enum.KeyCode.ButtonB then
		Reticle:Activate("Close")
	end
end

local function IdleInput(Input: InputObject)
	local Key = Input.KeyCode
	local Tool = Transform:IsActive() or Deletion:IsActive()
	if Key == Enum.KeyCode.ButtonA then
		Reticle:PickAt(nil)
	elseif Key == Enum.KeyCode.ButtonB and Tool then
		Reticle:Close()
	elseif Tool then
		return
	elseif Key == Enum.KeyCode.ButtonY then
		RealmGamepadController:SetCatalogOpen(true, Input.UserInputType)
	elseif Key == Enum.KeyCode.ButtonR1 then
		local Target = Selection:GetTarget()
		if Target then
			Placement:StartCopy(Target)
		end
	elseif Key == Enum.KeyCode.DPadLeft and History:CanUndo() then
		History:Request("Undo")
	elseif Key == Enum.KeyCode.DPadRight and History:CanRedo() then
		History:Request("Redo")
	end
end

local function HandleInput(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if not IsActive() then
		return Enum.ContextActionResult.Pass
	end
	local Key = Input.KeyCode
	if GamepadService.GamepadCursorEnabled or CatalogOpen then
		-- The virtual cursor clicks with A; B and Y put it away and return to the reticle.
		if State == Enum.UserInputState.Begin and (Key == Enum.KeyCode.ButtonB or Key == Enum.KeyCode.ButtonY) then
			if CatalogOpen then
				RealmGamepadController:SetCatalogOpen(false)
			elseif Key == Enum.KeyCode.ButtonY then
				RealmGamepadController:SetCatalogOpen(true, Input.UserInputType)
			else
				GamepadService:DisableGamepadCursor()
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end
	if GuiService.SelectedObject then
		-- The UI selection mode navigates and clicks the menus with these buttons.
		return Enum.ContextActionResult.Pass
	end
	if State ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end

	local Mode = Reticle:GetMode()
	if Mode == "Place" then
		if Key == Enum.KeyCode.ButtonA then
			Reticle:Activate("Apply")
		elseif Key == Enum.KeyCode.ButtonB then
			Reticle:Activate("Close")
		elseif Key == Enum.KeyCode.ButtonR1 then
			Reticle:Activate("Rotate")
		end
	elseif Mode == "Transform" then
		TransformInput(Key)
	elseif Mode == "Delete" then
		if Key == Enum.KeyCode.ButtonA then
			Reticle:Activate("Apply")
		elseif Key == Enum.KeyCode.ButtonB then
			Reticle:Activate("Close")
		end
	elseif Mode == "Select" then
		SelectInput(Key)
	else
		IdleInput(Input)
	end

	return Enum.ContextActionResult.Sink
end

-- Holding View/Create toggles the editor. A short press is left to Roblox (it toggles the virtual cursor),
-- so a completed hold puts the cursor and the UI selection back the way they were before the press.
local function OnSelectPressed(Input: InputObject)
	if Input.KeyCode ~= Enum.KeyCode.ButtonSelect or not InputMode.IsGamepad(Input.UserInputType) or ExitPress
		or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
		return
	end
	local WasOpen = Editor:IsOpen()
	if not WasOpen and not Editor:CanOpen() then
		return
	end

	ExitPress = Input
	local CursorWasEnabled = GamepadService.GamepadCursorEnabled
	local SelectionBeforePress = GuiService.SelectedObject
	task.delay(EXIT_HOLD_TIME, function()
		if ExitPress ~= Input then
			return
		end
		ExitPress = nil
		if not Pointer:IsGamepad() or Editor:IsOpen() ~= WasOpen or GuiService.MenuIsOpen
			or UserInputService:GetFocusedTextBox()
			or not UserInputService:IsGamepadButtonDown(Input.UserInputType, Enum.KeyCode.ButtonSelect)
			or (not WasOpen and not Editor:CanOpen()) then
			return
		end

		if GamepadService.GamepadCursorEnabled and not CursorWasEnabled then
			GamepadService:DisableGamepadCursor()
		end
		if GuiService.SelectedObject and not SelectionBeforePress then
			GuiService.SelectedObject = nil
		end
		if WasOpen then
			Editor:Close()
		else
			Editor:Open()
		end
	end)
end

local function CancelExitPress()
	ExitPress = nil
end

local function Bind(Open: boolean)
	CancelExitPress()
	if Open then
		ContextActionService:BindActionAtPriority(ACTION, HandleInput, false, PRIORITY, table.unpack(KEYS))
	else
		ContextActionService:UnbindAction(ACTION)
		RealmGamepadController:SetCatalogOpen(false)
	end
	RenderCrosshair()
end

function RealmGamepadController.KnitInit()
	Editor = Knit.GetController("RealmEditorController")
	Pointer = Knit.GetController("RealmPointerController")
	Reticle = Knit.GetController("RealmReticleController")
	Placement = Knit.GetController("RealmPlacementController")
	Transform = Knit.GetController("RealmTransformController")
	Deletion = Knit.GetController("RealmDeletionController")
	History = Knit.GetController("RealmHistoryController")
	Selection = Knit.GetController("RealmSelectionController")
end

function RealmGamepadController.KnitStart()
	Editor.Changed:Connect(Bind)
	Placement.Started:Connect(function()
		RealmGamepadController:SetCatalogOpen(false)
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		CancelExitPress()
		if not Pointer:IsGamepad() then
			RealmGamepadController:SetCatalogOpen(false)
		end
		RenderCrosshair()
	end)
	GamepadService:GetPropertyChangedSignal("GamepadCursorEnabled"):Connect(function()
		if not GamepadService.GamepadCursorEnabled and CatalogOpen then
			RealmGamepadController:SetCatalogOpen(false)
		end
		RenderCrosshair()
	end)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(RenderCrosshair)
	UserInputService.InputBegan:Connect(OnSelectPressed)
	UserInputService.InputEnded:Connect(function(Input: InputObject)
		if ExitPress == Input then
			CancelExitPress()
		end
	end)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		if CatalogGamepad == Gamepad then
			RealmGamepadController:SetCatalogOpen(false)
		end
		if ExitPress and ExitPress.UserInputType == Gamepad then
			CancelExitPress()
		end
	end)
	UserInputService.TextBoxFocused:Connect(CancelExitPress)
	UserInputService.WindowFocusReleased:Connect(CancelExitPress)
	GuiService.MenuOpened:Connect(CancelExitPress)
	Player.CharacterRemoving:Connect(CancelExitPress)
	Bind(Editor:IsOpen())
end

return RealmGamepadController
