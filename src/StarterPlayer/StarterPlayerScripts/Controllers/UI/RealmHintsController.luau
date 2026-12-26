local GamepadService = game:GetService("GamepadService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)

-- Shows the controls of the Mental Realm editor for its current state. Each device only lists its own binds.
local RealmHintsController = Knit.CreateController({ Name = "RealmHintsController" })
local Bindings = ControlBindings.Realm
local CONTEXT = "RealmEditor"
-- The editor keeps its larger hints and wins over gameplay and menu hints.
local OPTIONS = { Priority = 20, Scale = 1.25 }

local Editor, Placement, Transform, Deletion, Reticle, Gamepad, ControlHints, Pointer

local function GetTransformHints(): { ControlBindings.Binding }
	local Hints = { Bindings.Apply, Bindings.Cancel, Bindings.TransformMode }
	local Mode = Transform:GetMode()
	if Mode == "Move" then
		table.insert(Hints, Bindings.Nudge)
		table.insert(Hints, Bindings.Raise)
	elseif Mode == "Rotate" then
		table.insert(Hints, Bindings.Turn)
	elseif Mode == "Scale" then
		table.insert(Hints, Bindings.Resize)
	end

	return Hints
end

local function GetHints(): { ControlBindings.Binding }
	if Gamepad:IsCatalogOpen() then
		return { Bindings.Select, Bindings.Back }
	elseif Pointer:IsGamepad() and (Pointer:IsNavigatingUi() or UserInputService:GetFocusedTextBox()) then
		return {}
	end

	local Mode = Reticle:GetMode()
	if Placement:IsActive() then
		return { Bindings.Place, Bindings.Rotate, Bindings.Cancel, Bindings.Grid, Bindings.Snap }
	elseif Transform:IsActive() and (Mode == "Transform" or Transform:GetAnchor()) then
		return GetTransformHints()
	elseif Mode == "Select" then
		return { Bindings.Move, Bindings.Delete, Bindings.Transform, Bindings.Duplicate, Bindings.Close }
	elseif Mode == "Delete" or Deletion:IsActive() then
		return { Bindings.ConfirmDelete, Bindings.Cancel }
	elseif Transform:IsActive() then
		return { Bindings.Select, Bindings.Cancel }
	end

	return {
		Bindings.Fly, Bindings.Look, Bindings.Elevate, Bindings.Select, Bindings.Duplicate, Bindings.Catalog,
		Bindings.Undo, Bindings.Redo, Bindings.Exit,
	}
end

local function Refresh()
	if Editor:IsOpen() then
		ControlHints:Set(CONTEXT, GetHints(), OPTIONS)
	else
		ControlHints:Clear(CONTEXT)
	end
end

function RealmHintsController.KnitInit()
	Editor = Knit.GetController("RealmEditorController")
	Placement = Knit.GetController("RealmPlacementController")
	Transform = Knit.GetController("RealmTransformController")
	Deletion = Knit.GetController("RealmDeletionController")
	Reticle = Knit.GetController("RealmReticleController")
	Gamepad = Knit.GetController("RealmGamepadController")
	ControlHints = Knit.GetController("ControlHintsController")
	Pointer = Knit.GetController("RealmPointerController")
end

function RealmHintsController.KnitStart()
	-- Deferred so every controller has settled its own state for the same event first.
	local function Schedule()
		task.defer(Refresh)
	end
	for _, Signal in {
		Editor.Changed, Placement.Started, Placement.Finished, Transform.Changed, Transform.Selected,
		Transform.Deselected, Transform.ModeChanged, Deletion.Changed, Reticle.ModeChanged, Gamepad.CatalogChanged,
		GamepadService:GetPropertyChangedSignal("GamepadCursorEnabled"), GuiService:GetPropertyChangedSignal("SelectedObject"),
		UserInputService:GetPropertyChangedSignal("PreferredInput"), UserInputService.TextBoxFocused, UserInputService.TextBoxFocusReleased,
	} do
		Signal:Connect(Schedule)
	end
	Refresh()
end

return RealmHintsController
