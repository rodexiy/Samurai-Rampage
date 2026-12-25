local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)

local Player = Players.LocalPlayer
local Character = Player.Character
local Mouse = Player:GetMouse()

local WeaponService
local TryDashSlash: (() -> boolean)?
local DeviceController = Knit.GetController("DeviceController")

local function IsClickingShapeshift(): boolean
	local PlayerGui = Player:FindFirstChildWhichIsA("PlayerGui")
	local Gui = PlayerGui and PlayerGui:FindFirstChild("Shapeshift")
	if not PlayerGui or not Gui or not Gui:IsA("ScreenGui") or not Gui.Enabled then
		return false
	end

	for _, Object in PlayerGui:GetGuiObjectsAtPosition(Mouse.X, Mouse.Y) do
		if Object:IsDescendantOf(Gui) then
			return true
		end
	end
	return false
end

local Attack = {
	callback = function(inputState: Enum.UserInputState, Input: (InputObject | Enum.UserInputType)?)
		if inputState ~= Enum.UserInputState.Begin
			or Validate:IsInDialog(Character)
			or (Input == Enum.UserInputType.MouseButton1 and IsClickingShapeshift()) then
			return
		end

		if not Character:GetAttribute("WeaponEquipped")
			or Character:GetAttribute("Meditating") or Character:GetAttribute("BowEquipped") then
			if Character:FindFirstChild("ShapeshiftAppearance") then
				Knit.GetService("ShapeshiftService").BreakDisguise:Fire()
			end
			return
		end

		if Input and TryDashSlash and TryDashSlash() then
			return
		end

		Character:SetAttribute("ClientAttacking", true)
		task.delay(0.2, function()
			Character:SetAttribute("ClientAttacking", false)
		end)

		WeaponService:WeaponInput("Attack", { RootCFrame = Character:GetPivot() })
	end,

	keys = {},
}

DeviceController:RegisterAction("Attack", "Attack", UDim2.fromScale(0.775, 0.55))

if UserInputService.TouchEnabled then
	local function UpdateTouchAttack()
		if Character:GetAttribute("WeaponEquipped") then
			DeviceController:BindAction("Attack", Attack.callback, "Attack", UDim2.fromScale(0.775, 0.55))
		else
			DeviceController:UnbindAction("Attack")
		end
	end

	Character:GetAttributeChangedSignal("WeaponEquipped"):Connect(UpdateTouchAttack)
	UpdateTouchAttack()
else
	table.insert(Attack.keys, Enum.UserInputType.MouseButton1)
end

function Attack.Start(Actions: { Roll: { TryDashSlash: () -> boolean } })
	WeaponService = Knit.GetService("WeaponService")
	TryDashSlash = Actions.Roll.TryDashSlash
end

return Attack
