local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KeybindConfig = require(ReplicatedStorage.Shared.KeybindConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local KeybindButton = require(ReplicatedStorage.Shared.UIComponents.KeybindButton)
local Page = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.UI.SettingsController.Page)

-- The Keybinds tab: one row per gameplay action for the device in use. Activating a row waits for the
-- next input and binds it. Reserved inputs are refused on the spot; an input another action uses is
-- refused with a message, so binds are never swapped behind the player's back.
local KeybindPage = {}

type Capture = {
	Control: KeybindButton.KeybindButton,
	Bind: KeybindConfig.Bind,
	Device: KeybindConfig.Device,
	StartedAt: number,
}

local CAPTURE_TIMEOUT = 6
-- Ignores the press that opened the capture.
local IGNORE_TIME = 0.1
-- The press that ends a capture reaches the menu's own inputs right after; they ignore it this long.
local SWALLOW_TIME = 0.2
local CANCEL_INPUTS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Escape] = true,
	[Enum.KeyCode.Backspace] = true,
	[Enum.KeyCode.ButtonSelect] = true,
}
local MOUSE_INPUTS: { [Enum.UserInputType]: boolean } = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
}
local STICKS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Thumbstick1] = true,
	[Enum.KeyCode.Thumbstick2] = true,
}
local MOUSE_NAMES: { [Enum.UserInputType]: string } = {
	[Enum.UserInputType.MouseButton1] = "Left Click",
	[Enum.UserInputType.MouseButton2] = "Right Click",
	[Enum.UserInputType.MouseButton3] = "Middle Click",
}

local Capture: Capture? = nil
local CaptureToken = 0
local CaptureConnection: RBXScriptConnection? = nil
local SwallowUntil = 0
local CaptureChanged = Instance.new("BindableEvent")
-- Fires when the tab starts or stops waiting for an input.
KeybindPage.CaptureChanged = CaptureChanged.Event

local function GetKeybindController(): any
	return Knit.GetController("KeybindController")
end

-- A readable name for an input, following the player's keyboard layout.
function KeybindPage.GetInputName(Input: KeybindConfig.Input): string
	if Input.EnumType == Enum.UserInputType then
		return MOUSE_NAMES[Input :: Enum.UserInputType] or Input.Name
	end

	local Text = UserInputService:GetStringForKeyCode(Input :: Enum.KeyCode)
	if Text:match("^%w$") then
		return Text:upper()
	end

	local Name = Input.Name:gsub("^Button", ""):gsub("^DPad", "D-Pad "):gsub("(%l)(%u)", "%1 %2")
	return Name
end

-- The input a press would bind on a device, or nil when it belongs to the other device.
local function ReadInput(Input: InputObject, Device: KeybindConfig.Device): KeybindConfig.Input?
	if Device == "Keyboard" then
		if Input.UserInputType == Enum.UserInputType.Keyboard then
			return Input.KeyCode
		end

		return if MOUSE_INPUTS[Input.UserInputType] then Input.UserInputType else nil
	end

	if string.find(Input.UserInputType.Name, "^Gamepad") and not STICKS[Input.KeyCode] then
		return Input.KeyCode
	end

	return nil
end

-- Whether presses belong to the keybind tab: while it waits for an input, and for a moment after,
-- so the press that was bound does not also close the menu or the message it opens.
function KeybindPage.IsCapturing(): boolean
	return Capture ~= nil or os.clock() < SwallowUntil
end

function KeybindPage.StopCapture()
	local Current = Capture
	if not Current then
		return
	end

	Capture = nil
	CaptureToken += 1
	SwallowUntil = os.clock() + SWALLOW_TIME
	if CaptureConnection then
		CaptureConnection:Disconnect()
		CaptureConnection = nil
	end
	Current.Control:SetListening(false)
	CaptureChanged:Fire(false)
end

local function ShowConflict(Device: KeybindConfig.Device, Input: KeybindConfig.Input, Conflict: KeybindConfig.Bind)
	local Name = KeybindPage.GetInputName(Input)
	local Noun = if Device == "Gamepad" then "Button" else "Key"

	-- Opens after the press is done, so the same press does not close it.
	task.delay(SWALLOW_TIME, function()
		Knit.GetController("MessageController"):Show({
			Title = `{Noun} already in use`,
			Body = `{Name} is already bound to {Conflict.Label}. Change {Conflict.Label} to another {string.lower(Noun)} first, then try again.`,
			Kind = "Warning",
		})
	end)
end

local function HandleInput(Input: InputObject)
	local Current = Capture
	if not Current or os.clock() - Current.StartedAt < IGNORE_TIME then
		return
	end

	if CANCEL_INPUTS[Input.KeyCode] then
		KeybindPage.StopCapture()
		return
	end

	local Pressed = ReadInput(Input, Current.Device)
	if not Pressed then
		return
	end

	-- A click on the waiting button binds the click; a click anywhere else gives up.
	local Position = Vector2.new(Input.Position.X, Input.Position.Y)
	if Pressed == Enum.UserInputType.MouseButton1 and not Current.Control:Contains(Position) then
		KeybindPage.StopCapture()
		return
	end

	local Result, Conflict = GetKeybindController():Set(Current.Bind.Action, Current.Device, Pressed)
	if Result == "Reserved" then
		Current.Control:Reject("RESERVED")
		return
	end

	KeybindPage.StopCapture()
	if Result == "Conflict" and Conflict then
		Current.Control:Reject("IN USE")
		ShowConflict(Current.Device, Pressed, Conflict)
	end
end

local function StartCapture(Control: KeybindButton.KeybindButton, Bind: KeybindConfig.Bind, Device: KeybindConfig.Device)
	KeybindPage.StopCapture()
	CaptureToken += 1
	local Token = CaptureToken

	Capture = { Control = Control, Bind = Bind, Device = Device, StartedAt = os.clock() }
	Control:SetListening(true)
	CaptureConnection = UserInputService.InputBegan:Connect(HandleInput)
	CaptureChanged:Fire(true)

	task.delay(CAPTURE_TIMEOUT, function()
		if Token == CaptureToken then
			KeybindPage.StopCapture()
		end
	end)
end

local function BuildRows(Device: SettingsConfig.Device): { Page.RowSpec }
	local Specs: { Page.RowSpec } = {}
	if Device ~= "Keyboard" and Device ~= "Gamepad" then
		return Specs
	end

	local KeyDevice = Device :: KeybindConfig.Device
	local KeybindController = GetKeybindController()
	local InputGlyphController = Knit.GetController("InputGlyphController")
	local function Render(Image: ImageLabel, Input: KeybindButton.Input)
		InputGlyphController:Apply(Image, Input)
	end

	for _, Bind in KeybindConfig.Binds do
		if not KeybindConfig.HasDevice(Bind, KeyDevice) then
			continue
		end

		local Control: KeybindButton.KeybindButton
		Control = KeybindButton.new({ Value = KeybindController:Get(Bind.Action, KeyDevice), Render = Render }, function()
			StartCapture(Control, Bind, KeyDevice)
		end)
		Control.OnCancel = KeybindPage.StopCapture

		table.insert(Specs, {
			Label = Bind.Label,
			Description = Bind.Description,
			Control = Control :: any,
			Watch = KeybindConfig.Attribute(KeyDevice, Bind.Action),
			Read = function(): KeybindConfig.Input?
				return KeybindController:Get(Bind.Action, KeyDevice)
			end,
		})
	end

	return Specs
end

local function GetHints(Device: SettingsConfig.Device): { Page.Hint }
	local Gamepad = Device == "Gamepad"
	if Capture then
		return { { Text = "Cancel", Inputs = { if Gamepad then Enum.KeyCode.ButtonSelect else Enum.KeyCode.Backspace } } }
	end

	if Gamepad then
		return {
			{ Text = "Move", Inputs = { "DPadVertical" } },
			{ Text = "Rebind", Inputs = { Enum.KeyCode.ButtonA } },
		}
	end

	return {}
end

function KeybindPage.Create(): Page.Page
	return {
		Label = "Keybinds",
		Shows = function(Device: SettingsConfig.Device): boolean
			return Device == "Keyboard" or Device == "Gamepad"
		end,
		Build = BuildRows,
		Reset = function(Device: SettingsConfig.Device)
			KeybindPage.StopCapture()
			if Device == "Keyboard" or Device == "Gamepad" then
				GetKeybindController():Reset(Device)
			end
		end,
		Hints = GetHints,
	}
end

return KeybindPage
