local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)

local InputController = {}
InputController.Ready = false
local Actions = {}
local MappedActions = {}
local MappedRevision = -1
local KeybindController

local Player = Players.LocalPlayer
local Mouse = Player:GetMouse()
local Character = Player.Character
local Connections: { RBXScriptConnection } = {}
local Held: { [string]: InputObject | Enum.UserInputType } = {}

function InputController.Caller(actionName: string, inputState: Enum.UserInputState, inputObject: (InputObject | Enum.UserInputType)?)
	if inputState == Enum.UserInputState.Begin and (Player.Character ~= Character or GuiService.MenuIsOpen
		or Player:GetAttribute("EditingMobileControls") or Player:GetAttribute("InDialog")) then
		return
	end

	if (Player:GetAttribute("ActionWheelOpen") or Player:GetAttribute("ConsoleHotbarOpen"))
		and inputState == Enum.UserInputState.Begin and actionName ~= "Run" then
		return
	end

	if Character and inputState == Enum.UserInputState.Begin and not Validate:CanPerformIntroAction(Character, actionName) then
		return
	end
	if Character and Character:GetAttribute("RealmEditing") and inputState ~= Enum.UserInputState.End
		and inputState ~= Enum.UserInputState.Cancel then
		return
	end

	if Actions[actionName] then
		Actions[actionName].callback(inputState, inputObject)
	end
end

-- Maps each input to the actions it runs. Actions with a keybind use the player's input instead of
-- their own keys, unless they have no keys on this device (such as Attack on touch screens).
local function MapKeys()
	table.clear(MappedActions)
	MappedRevision = KeybindController.Revision

	for name, action in Actions do
		local keys = action.keys
		local bound = KeybindController:GetModuleInput(name)
		if bound and #keys > 0 then
			keys = { bound }
		end

		for _, key in keys do
			if not MappedActions[key.Name] then
				MappedActions[key.Name] = {}
			end

			MappedActions[key.Name][name] = action
		end
	end
end

function InputController:FireAction(input: InputObject | Enum.UserInputType, state: Enum.UserInputState, gameProcessedEvent: boolean?)
	if not self.Ready or Player.Character ~= Character then
		return
	end
	if state == Enum.UserInputState.Begin and Character and Character:GetAttribute("Downed") then
		return
	end

	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		and (input == Enum.UserInputType.MouseButton1 or input == Enum.UserInputType.MouseButton2) then
		return
	end

	local value = if typeof(input) == "Instance" then input.KeyCode.Name else input.Name
	if not value then
		return
	end

	if KeybindController.Revision ~= MappedRevision then
		MapKeys()
	end

	local KickInput = KeybindController:Get("KickClimb", "Keyboard")
	if KickInput and value == KickInput.Name then
		if gameProcessedEvent or state ~= Enum.UserInputState.Begin or GuiService.MenuIsOpen
			or Player:GetAttribute("InDialog") or Player:GetAttribute("ActionWheelOpen")
			or Player:GetAttribute("ConsoleHotbarOpen") then
			return
		end

		if not Character then
			return
		end

		local WasClimbing = Character:GetAttribute("Climbing")
		InputController.Caller("Climb", state, input)

		if not WasClimbing and not Character:GetAttribute("Climbing") then
			Knit.GetController("KickController"):HandleInput(state)
		end
		return
	end

	local actions = MappedActions[value]
	if not actions then
		return
	end

	for index, action in pairs(actions) do
		if action.CASBinded then
			continue
		end

		if index == "EquipWeapon" or index == "Run" then
			if state == Enum.UserInputState.Begin then
				if gameProcessedEvent or Held[index] then
					continue
				end
				Held[index] = input
			elseif Held[index] ~= input then
				continue
			else
				Held[index] = nil
			end
		elseif gameProcessedEvent and not action.ExecuteOnProcess then
			continue
		end

		InputController.Caller(index, state, input)
	end
end

local function CancelHeld()
	local Active = table.clone(Held)
	table.clear(Held)
	for Name, Input in Active do
		InputController.Caller(Name, Enum.UserInputState.Cancel, Input)
	end
end

local function BindKeys()
	MapKeys()
	table.insert(Connections, UserInputService.InputBegan:Connect(function(Input: InputObject, Processed: boolean)
		InputController:FireAction(Input, Enum.UserInputState.Begin, Processed)
	end))
	table.insert(Connections, UserInputService.InputEnded:Connect(function(Input: InputObject, Processed: boolean)
		local State = if Input.UserInputState == Enum.UserInputState.End then Enum.UserInputState.End else Enum.UserInputState.Cancel
		InputController:FireAction(Input, State, Processed)
	end))
	table.insert(Connections, Mouse.Button2Down:Connect(function()
		InputController:FireAction(Enum.UserInputType.MouseButton2, Enum.UserInputState.Begin)
	end))
	table.insert(Connections, Mouse.Button2Up:Connect(function()
		InputController:FireAction(Enum.UserInputType.MouseButton2, Enum.UserInputState.End)
	end))
	table.insert(Connections, Mouse.Button1Down:Connect(function()
		InputController:FireAction(Enum.UserInputType.MouseButton1, Enum.UserInputState.Begin)
	end))
	table.insert(Connections, Mouse.Button1Up:Connect(function()
		InputController:FireAction(Enum.UserInputType.MouseButton1, Enum.UserInputState.End)
	end))

	table.insert(Connections, UserInputService.WindowFocusReleased:Connect(CancelHeld))
	table.insert(Connections, UserInputService.TextBoxFocused:Connect(CancelHeld))
	table.insert(Connections, GuiService.MenuOpened:Connect(CancelHeld))
	table.insert(Connections, KeybindController.Changed:Connect(CancelHeld))
	if Character then
		table.insert(Connections, Character:GetAttributeChangedSignal("Downed"):Connect(function()
			if Character:GetAttribute("Downed") then
				CancelHeld()
			end
		end))
	end

	for _, Attribute in { "InDialog", "ActionWheelOpen", "ConsoleHotbarOpen", "EditingMobileControls" } do
		table.insert(Connections, Player:GetAttributeChangedSignal(Attribute):Connect(function()
			if Player:GetAttribute(Attribute) then
				CancelHeld()
			end
		end))
	end
	table.insert(Connections, Player.CharacterRemoving:Connect(function(Removing: Model)
		if Removing == Character then
			InputController.Ready = false
			CancelHeld()
			for _, Connection in Connections do
				Connection:Disconnect()
			end
			table.clear(Connections)
		end
	end))
end

function InputController.Start()
	KeybindController = Knit.GetController("KeybindController")
	for _, module in ipairs(script.Parent.Actions:GetChildren()) do
		if module:IsA("ModuleScript") then
			Actions[module.Name] = require(module)
		end
	end

	BindKeys()
	InputController.Ready = true
end

return InputController
