local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Atlas = require(ReplicatedStorage.Shared.InputIconAtlas)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

export type Device = "Keyboard" | "Gamepad" | "Touch"
export type Family = Atlas.Family
export type Style = Atlas.Style

local InputGlyphController = Knit.CreateController({ Name = "InputGlyphController" })
local Changed = Instance.new("BindableEvent")
InputGlyphController.Changed = Changed.Event

local DIGITS = { ["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four",
	["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine" }

-- In the Filled art the pressed direction is a dark mark that vanishes on the dark UI,
-- so these always use the Outline art, where the pressed direction is the solid part.
local DIRECTIONAL_ICONS = {
	DPadUp = true,
	DPadDown = true,
	DPadLeft = true,
	DPadRight = true,
	DPadHorizontal = true,
	DPadVertical = true,
}

local Device: Device = "Keyboard"
local Family: Family? = "Keyboard"

local function ResolveFamily(): (Device, Family?)
	local Preferred = UserInputService.PreferredInput
	if Preferred == Enum.PreferredInput.Gamepad then
		-- The Button Prompts setting can force a family; "Auto" follows the connected gamepad.
		local Forced = SettingsConfig.Read(Players.LocalPlayer, "ButtonPrompts")
		if Forced == "Xbox" or Forced == "PlayStation" then
			return "Gamepad", Forced
		end

		local Name = UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA)
		return "Gamepad", if Name == "ButtonCross" then "PlayStation" else "Xbox"
	elseif Preferred == Enum.PreferredInput.Touch then
		return "Touch", nil
	end

	return "Keyboard", "Keyboard"
end

local function Refresh()
	local NextDevice, NextFamily = ResolveFamily()
	if NextDevice == Device and NextFamily == Family then
		return
	end

	Device, Family = NextDevice, NextFamily
	Changed:Fire(Device, Family)
end

-- Keyboard icons follow the player's layout, so KeyCode.Q shows "A" on AZERTY keyboards.
local function GetIconName(Input: ControlBindings.Input): string
	if typeof(Input) == "string" then
		return Input
	end
	if Family == "Keyboard" and typeof(Input) == "EnumItem" and Input.EnumType == Enum.KeyCode then
		local Text = UserInputService:GetStringForKeyCode(Input :: Enum.KeyCode)
		if Text:match("^%w$") then
			return DIGITS[Text] or Text:upper()
		end
	end

	return (Input :: EnumItem).Name
end

function InputGlyphController:GetDevice(): Device
	return Device
end

function InputGlyphController:GetFamily(): Family?
	return Family
end

-- Returns the inputs of a binding for the device the player is using, or nil when it has none.
function InputGlyphController:GetInputs(Binding: ControlBindings.Binding): { ControlBindings.Input }?
	if Device == "Gamepad" then
		return Binding.Gamepad
	elseif Device == "Keyboard" then
		return Binding.Keyboard
	end

	return nil
end

function InputGlyphController:GetIcon(Input: ControlBindings.Input, Style: Style?): Atlas.Icon?
	if not Family then
		return nil
	end
	local Icons = Atlas.Icons[Family]
	local Name = GetIconName(Input)

	local IconStyle: Style = if DIRECTIONAL_ICONS[Name] then "Outline" else Style or "Filled"

	return Icons[IconStyle][Name] or Icons.Filled[Name]
end

function InputGlyphController:Apply(Image: ImageLabel, Input: ControlBindings.Input, Style: Style?): boolean
	local Icon = self:GetIcon(Input, Style)
	local Sheet = Icon and Atlas.Sheets[Icon.Sheet]
	if not Icon or not Sheet or Sheet == "" then
		Image.Image = ""
		return false
	end

	Image.Image = Sheet
	Image.ImageRectOffset = Vector2.new(Icon.X, Icon.Y)
	Image.ImageRectSize = Vector2.one * Atlas.CellSize

	return true
end

function InputGlyphController:CreateIcon(Input: ControlBindings.Input, Size: number, Style: Style?): ImageLabel
	local Image = Instance.new("ImageLabel")
	Image.Name = "InputIcon"
	Image.BackgroundTransparency = 1
	Image.Size = UDim2.fromOffset(Size, Size)
	Image.ScaleType = Enum.ScaleType.Fit
	self:Apply(Image, Input, Style)

	return Image
end

function InputGlyphController.KnitStart()
	Device, Family = ResolveFamily()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(Refresh)
	UserInputService.GamepadConnected:Connect(Refresh)
	UserInputService.GamepadDisconnected:Connect(Refresh)
	Players.LocalPlayer:GetAttributeChangedSignal("ButtonPrompts"):Connect(Refresh)

	local Sheets = {}
	for _, Sheet in Atlas.Sheets do
		if Sheet ~= "" then
			table.insert(Sheets, Sheet)
		end
	end
	task.spawn(ContentProvider.PreloadAsync, ContentProvider, Sheets)
end

return InputGlyphController
