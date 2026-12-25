local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local Player = Players.LocalPlayer
local Character = Player.Character

local StaminaService
local MovementService
local DeviceController
local SkillTreeController

local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

local InputMode = require(ReplicatedStorage.Shared.InputMode)
local Validate = require(ReplicatedStorage.Shared.Validate)
local ShapeshiftAppearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)

local Source: (InputObject | Enum.UserInputType)?
local Mode: InputMode.Mode?
local StepConnection: RBXScriptConnection?

local function StopRun()
	if not StepConnection then
		return
	end
	StepConnection:Disconnect()
	StepConnection, Source, Mode = nil, nil, nil
	Character:SetAttribute("Running", false)
	CharacterShared:UpdateBoth(Character)
	task.spawn(function()
		MovementService:Run(false)
	end)
end

local Run = {
	callback = function(State: Enum.UserInputState, Input: (InputObject | Enum.UserInputType)?)
		if State == Enum.UserInputState.Cancel or State == Enum.UserInputState.End then
			if Source == Input and (State == Enum.UserInputState.Cancel or Mode == "Keyboard") then
				StopRun()
			end
			return
		end
		if State ~= Enum.UserInputState.Begin or Player.Character ~= Character then
			return
		end
		local InputType = if typeof(Input) == "Instance" then Input.UserInputType else Input
		local NextMode = if InputType and InputMode.IsGamepad(InputType) then "Gamepad"
			elseif InputType == Enum.UserInputType.Touch or Input == nil then "Touch" else "Keyboard"
		if NextMode == "Keyboard" and ShapeshiftAppearance.IsEquipped(Character) then
			return
		end

		if StepConnection then
			if NextMode ~= "Keyboard" then
				StopRun()
			end
			return
		end
		if not Validate:CanRun(Character) or Character:GetAttribute("Blocking") then
			return
		end

		Source, Mode = Input, NextMode
		Character:SetAttribute("Running", true)
		CharacterShared:UpdateBoth(Character)
		local HasSkill = SkillTreeController:IsSkillUnlocked("No Run Stamina Drain")
		local Acc = 0
		StepConnection = RunService.Heartbeat:Connect(function(DeltaTime: number)
			if Player.Character ~= Character or not Character:GetAttribute("Running") or not Validate:CanRun(Character) then
				StopRun()
				return
			end

			CharacterShared:UpdateBoth(Character)
			Acc += DeltaTime
			if Acc >= 0.5 then
				local Elapsed = Acc
				Acc = 0
				if not HasSkill or Character:GetAttribute("InCombat") then
					StaminaService:RemoveStamina(1.25 * Elapsed * 2.25)
				end
			end
		end)
		task.spawn(function()
			MovementService:Run(true)
		end)
	end,

	keys = { Enum.KeyCode.LeftShift },
}

function Run.Start(_Services: any)
	StaminaService = Knit.GetService("StaminaService")
	MovementService = Knit.GetService("MovementService")
	DeviceController = Knit.GetController("DeviceController")
	SkillTreeController = Knit.GetController("SkillTreeController")

	local StopAttributes = {
		"Attack",
		"UsingSkillCantAttack",
		"BeenHitted",
		"Meditating",
		"RealmEditing",
		"InWater",
	}

	for _, att in StopAttributes do
		Character:GetAttributeChangedSignal(att):Connect(function()
			if Character:GetAttribute(att) then
				StopRun()
			end
		end)
	end

	local Changed = DeviceController.DeviceChanged:Connect(function()
		if Mode == "Touch" and not DeviceController:IsMobile() then
			StopRun()
		end
	end)
	local Unfocused = UserInputService.WindowFocusReleased:Connect(StopRun)
	local Removing: RBXScriptConnection
	Removing = Player.CharacterRemoving:Connect(function(Removed: Model)
		if Removed == Character then
			StopRun()
			Changed:Disconnect()
			Unfocused:Disconnect()
			Removing:Disconnect()
		end
	end)
	DeviceController:BindAction("Run", Run.callback, "Run", UDim2.fromScale(0.775, 0.9))
end

return Run
