local GamepadService = game:GetService("GamepadService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- The only one that writes UserInputService.MouseIconEnabled. The others say here if they want the cursor.
-- With a gamepad Roblox draws that cursor as a white dot in the middle of the screen, so it only shows in menus.
local CursorController = Knit.CreateController({ Name = "CursorController" })

local MenuController
local Wanted = UserInputService.MouseIconEnabled
local HiddenByFocus = false

local function IsHiddenByGamepad(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		and not GamepadService.GamepadCursorEnabled
		and not (MenuController and MenuController:IsAnyMenuOpen())
end

function CursorController:Refresh()
	local Shown = Wanted and not HiddenByFocus and not IsHiddenByGamepad()
	if UserInputService.MouseIconEnabled ~= Shown then
		UserInputService.MouseIconEnabled = Shown
	end
end

function CursorController:SetEnabled(Enabled: boolean)
	Wanted = Enabled
	self:Refresh()
end

-- For menus that highlight what the gamepad is on instead of using the cursor.
function CursorController:SetHiddenByFocus(Hidden: boolean)
	HiddenByFocus = Hidden
	self:Refresh()
end

-- What was last asked for, even while the gamepad hides it: this is the value to save and restore.
function CursorController:IsEnabled(): boolean
	return Wanted
end

function CursorController.KnitInit()
	MenuController = Knit.GetController("MenuController")
end

function CursorController.KnitStart()
	local function Refresh()
		CursorController:Refresh()
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(Refresh)
	GamepadService:GetPropertyChangedSignal("GamepadCursorEnabled"):Connect(Refresh)
	Refresh()
end

return CursorController
