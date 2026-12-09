local GamepadService = game:GetService("GamepadService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Turns on the gamepad's virtual cursor while one of these menus is open and the player is using a gamepad.
local MenuGamepadCursorController = Knit.CreateController({ Name = "MenuGamepadCursorController" })
local MENUS = { "Meditate" }

local Menus: { ScreenGui } = {}
local CursorActive = false
local OwnsCursor = false
local PreviousSelection: GuiObject? = nil

local function IsMenuOpen(): boolean
	for _, Menu in Menus do
		if Menu.Enabled then
			return true
		end
	end

	return false
end

local function UpdateCursor()
	local Wanted = IsMenuOpen() and not GuiService.MenuIsOpen
		and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	if Wanted == CursorActive then
		return
	end

	CursorActive = Wanted
	if Wanted then
		PreviousSelection = GuiService.SelectedObject
		GuiService.SelectedObject = nil
		OwnsCursor = not GamepadService.GamepadCursorEnabled
		GamepadService:EnableGamepadCursor()
		return
	end

	if OwnsCursor then
		GamepadService:DisableGamepadCursor()
	end
	OwnsCursor = false
	if PreviousSelection and PreviousSelection.Parent then
		GuiService.SelectedObject = PreviousSelection
	end
	PreviousSelection = nil
end

local function TrackMenu(Menu: ScreenGui)
	table.insert(Menus, Menu)
	Menu:GetPropertyChangedSignal("Enabled"):Connect(UpdateCursor)
	UpdateCursor()
end

function MenuGamepadCursorController.KnitStart()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(UpdateCursor)
	GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(UpdateCursor)

	local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local MenuFolder = PlayerGui:WaitForChild("Menu")
	for _, Name in MENUS do
		task.spawn(function()
			TrackMenu(MenuFolder:WaitForChild(Name) :: ScreenGui)
		end)
	end
end

return MenuGamepadCursorController
