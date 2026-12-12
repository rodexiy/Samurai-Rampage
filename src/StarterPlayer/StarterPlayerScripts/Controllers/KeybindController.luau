local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local KeybindConfig = require(ReplicatedStorage.Shared.KeybindConfig)

-- The one place gameplay asks which input runs an action. Rebinding applies at once on this client,
-- keeps the control hints (ControlBindings.Combat) and the interaction prompts in step, and reaches
-- the server shortly after.
local KeybindController = Knit.CreateController({ Name = "KeybindController" })

export type SetResult = "Done" | "Reserved" | "Conflict"

local Changed = Instance.new("BindableEvent")
-- Fires after any bind changes, on either device.
KeybindController.Changed = Changed.Event
-- Goes up on every change, so a cache can tell it is stale without listening.
KeybindController.Revision = 0

local Player = Players.LocalPlayer
local KeybindService
local ShownPrompts: { [ProximityPrompt]: boolean } = setmetatable({}, { __mode = "k" })
local ChangeScheduled = false

-- The hint inputs as written in ControlBindings, before any rebinding.
local DefaultHints: { [string]: { [KeybindConfig.Device]: { ControlBindings.Input }? } } = {}
for Name, Binding in ControlBindings.Combat do
	DefaultHints[Name] = {
		Keyboard = if Binding.Keyboard then table.clone(Binding.Keyboard) else nil,
		Gamepad = if Binding.Gamepad then table.clone(Binding.Gamepad) else nil,
	}
end

function KeybindController:Get(Action: string, Device: KeybindConfig.Device): KeybindConfig.Input?
	local Bind = KeybindConfig.Get(Action)

	return if Bind then KeybindConfig.Read(Player, Bind, Device) else nil
end

-- Whether an input object is the one bound to an action on a device.
function KeybindController:Matches(Input: InputObject, Action: string, Device: KeybindConfig.Device): boolean
	local Bound = self:Get(Action, Device)
	if not Bound then
		return false
	end

	return if Bound.EnumType == Enum.KeyCode then Input.KeyCode == Bound else Input.UserInputType == Bound
end

-- Whether the keyboard or mouse input bound to an action is held right now.
function KeybindController:IsKeyboardDown(Action: string): boolean
	local Bound = self:Get(Action, "Keyboard")
	if not Bound then
		return false
	elseif Bound.EnumType == Enum.KeyCode then
		return UserInputService:IsKeyDown(Bound :: Enum.KeyCode)
	end

	return UserInputService:IsMouseButtonPressed(Bound :: Enum.UserInputType)
end

-- Whether the gamepad button bound to an action is held on any connected gamepad.
function KeybindController:IsGamepadDown(Action: string): boolean
	local Bound = self:Get(Action, "Gamepad")
	if not Bound then
		return false
	end

	for _, Gamepad in UserInputService:GetConnectedGamepads() do
		if UserInputService:IsGamepadButtonDown(Gamepad, Bound :: Enum.KeyCode) then
			return true
		end
	end

	return false
end

-- The keyboard inputs of a character action module, or nil when no bind runs it.
function KeybindController:GetModuleInput(Module: string): KeybindConfig.Input?
	for _, Bind in KeybindConfig.Binds do
		if Bind.Module == Module then
			return KeybindConfig.Read(Player, Bind, "Keyboard")
		end
	end

	return nil
end

-- The bind that would clash with giving Action this input, if any.
function KeybindController:FindConflict(Action: string, Device: KeybindConfig.Device, Input: KeybindConfig.Input): KeybindConfig.Bind?
	local Bind = KeybindConfig.Get(Action)
	if not Bind then
		return nil
	end

	return KeybindConfig.FindConflict(Bind, Device, Input, function(Other: KeybindConfig.Bind): KeybindConfig.Input?
		return KeybindConfig.Read(Player, Other, Device)
	end)
end

-- Rebinds an action. Reserved inputs and inputs another bind uses are refused, never swapped.
function KeybindController:Set(Action: string, Device: KeybindConfig.Device, Input: KeybindConfig.Input): (SetResult, KeybindConfig.Bind?)
	local Bind = KeybindConfig.Get(Action)
	if not Bind or not KeybindConfig.IsAllowed(Bind, Device, Input) then
		return "Reserved", nil
	end

	local Conflict = self:FindConflict(Action, Device, Input)
	if Conflict then
		return "Conflict", Conflict
	end

	local Default = KeybindConfig.GetDefault(Bind, Device)
	Player:SetAttribute(KeybindConfig.Attribute(Device, Action), if Input == Default then nil else Input.Name)
	KeybindService.SetKeybind:Fire(Device, Action, Input.Name)
	return "Done", nil
end

function KeybindController:Reset(Device: KeybindConfig.Device)
	for _, Bind in KeybindConfig.Binds do
		Player:SetAttribute(KeybindConfig.Attribute(Device, Bind.Action), nil)
	end
	KeybindService.ResetKeybinds:Fire(Device)
end

-- Rewrites the control hints so they draw the rebound inputs.
local function ApplyHints()
	for _, Bind in KeybindConfig.Binds do
		for _, Device in KeybindConfig.Devices do
			local Default = KeybindConfig.GetDefault(Bind, Device)
			local Current = KeybindConfig.Read(Player, Bind, Device)
			for _, Name in Bind.Hints or {} do
				local Original = DefaultHints[Name] and DefaultHints[Name][Device]
				if not Original then
					continue
				end

				local Inputs = table.clone(Original)
				for Index, Input in Inputs do
					if Input == Default then
						Inputs[Index] = Current :: KeybindConfig.Input
					end
				end
				ControlBindings.Combat[Name][Device] = Inputs
			end
		end
	end
end

-- Moves a prompt that uses the default interact input to the player's interact input. Prompts
-- made with another input on purpose keep theirs.
local function ApplyPrompt(Prompt: ProximityPrompt)
	local Interact = KeybindConfig.Get("Interact") :: KeybindConfig.Bind
	if Prompt:GetAttribute("DefaultKeyboardKeyCode") == nil then
		Prompt:SetAttribute("DefaultKeyboardKeyCode", Prompt.KeyboardKeyCode.Name)
		Prompt:SetAttribute("DefaultGamepadKeyCode", Prompt.GamepadKeyCode.Name)
	end

	if Prompt:GetAttribute("DefaultKeyboardKeyCode") == (Interact.Keyboard :: EnumItem).Name then
		Prompt.KeyboardKeyCode = KeybindConfig.Read(Player, Interact, "Keyboard") :: Enum.KeyCode
	end
	if Prompt:GetAttribute("DefaultGamepadKeyCode") == (Interact.Gamepad :: EnumItem).Name then
		Prompt.GamepadKeyCode = KeybindConfig.Read(Player, Interact, "Gamepad") :: Enum.KeyCode
	end
end

local function ApplyChanges()
	ChangeScheduled = false
	ApplyHints()
	for Prompt in ShownPrompts do
		ApplyPrompt(Prompt)
	end
	Changed:Fire()
end

-- A reset changes many binds at once; listeners hear about them together, once.
local function OnChanged()
	KeybindController.Revision += 1
	if not ChangeScheduled then
		ChangeScheduled = true
		task.defer(ApplyChanges)
	end
end

function KeybindController.KnitInit()
	KeybindService = Knit.GetService("KeybindService")
end

function KeybindController.KnitStart()
	Player.AttributeChanged:Connect(function(Name: string)
		if string.sub(Name, 1, 8) == "Keybind_" then
			OnChanged()
		end
	end)
	ProximityPromptService.PromptShown:Connect(function(Prompt: ProximityPrompt)
		ShownPrompts[Prompt] = true
		ApplyPrompt(Prompt)
	end)
	ProximityPromptService.PromptHidden:Connect(function(Prompt: ProximityPrompt)
		ShownPrompts[Prompt] = nil
	end)
	ApplyHints()
end

return KeybindController
