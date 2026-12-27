local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)

local ConsoleControlsController = Knit.CreateController({ Name = "ConsoleControlsController" })
local Player = Players.LocalPlayer
local PRIORITY = Enum.ContextActionPriority.High.Value + 10
local SHOULDER_HOLD_TIME = 0.4
-- Gamepad actions whose intro validation goes by another name.
local INTRO_ACTIONS = { KickClimb = "Kick" }
local ACTIONS = {
	"Block", "Attack", "StrongAttack", "Roll", "Jump", "KickClimb", "EquipWeapon", "ShiftLock", "LockOn", "Ranged", "Run",
}

-- Buttons that control the horse while riding, instead of the combat actions they share.
local HORSE_BINDINGS = { ControlBindings.Movement.Gallop, ControlBindings.Movement.HorseJump, ControlBindings.Movement.Dismount }

local Keys: { [Enum.KeyCode]: string } = {}

type HeldAction = { Action: string, Input: InputObject }
local Held: { [Enum.KeyCode]: HeldAction } = {}
local PromptController
local BlockController
local BowController
local CameraController
local FeintController
local KickController
local MenuController
local KeybindController
local HotbarController
local ShiftLocked = false
local ShoulderSwapped = false
local ShiftRevision = 0
local RunInput: InputObject? = nil
local ShiftOwner: Enum.UserInputType?

local function GetInputController(): any
	local Character = Player.Character
	local Client = Character and Character:FindFirstChild("Client")
	if not Client or not Client:FindFirstChild("InputController") then
		return nil
	end

	local InputController = require(Players.LocalPlayer.Character.Client.InputController)
	return if InputController.Ready then InputController else nil
end

local function CallAction(Action: string, State: Enum.UserInputState, Input: InputObject?)
	local InputController = GetInputController()
	if InputController then
		InputController.Caller(Action, State, Input)
	end
end

local function HasMenu(): boolean
	local PlayerGui = Player:FindFirstChildWhichIsA("PlayerGui")
	local Menus = PlayerGui and PlayerGui:FindFirstChild("Menu")
	local Inventory = MenuController:GetMenu("Inventory")
	if Inventory and Inventory.Enabled then
		return true
	end
	if Menus then
		for _, Menu in Menus:GetChildren() do
			if Menu:IsA("ScreenGui") and Menu.Enabled then
				return true
			end
		end
	end
	return false
end

local function CanPlay(): boolean
	local Character = Player.Character
	return Character ~= nil and Character:GetAttribute("Loaded") == true
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("RealmEditing")
		and not Character:GetAttribute("RealmTeleporting") and not Character:GetAttribute("CameraCutscene")
		and not workspace:GetAttribute("InMainMenu") and not GuiService.MenuIsOpen
		and not UserInputService:GetFocusedTextBox() and not Player:GetAttribute("InDialog")
		and not Player:GetAttribute("EditingMobileControls")
		and not Player:GetAttribute("ActionWheelOpen") and not Player:GetAttribute("ConsoleHotbarOpen")
		and not HasMenu() and GetInputController() ~= nil
end

local function ReleaseAction(Action: HeldAction, State: Enum.UserInputState)
	if Action.Action == "Block" then
		BlockController:HandleInput(State, Action.Input)
	elseif Action.Action == "BowDraw" or Action.Action == "BowCancel" then
		BowController:HandleConsoleInput(Action.Action, State, Action.Input)
	elseif Action.Action == "ChargedSkill" then
		HotbarController:HandleConsoleSkillInput(State, Action.Input)
	elseif Action.Action == "EquipWeapon" then
		CallAction("EquipWeapon", State, Action.Input)
	end
end

local function ReleaseInputs(Gamepad: Enum.UserInputType?)
	for Key, Action in Held do
		if not Gamepad or Action.Input.UserInputType == Gamepad then
			Held[Key] = nil
			if Action.Action == "ShiftLock" then
				ShiftRevision += 1
			end
			ReleaseAction(Action, Enum.UserInputState.Cancel)
		end
	end
	if RunInput and (not Gamepad or RunInput.UserInputType == Gamepad) then
		local Input = RunInput
		RunInput = nil
		CallAction("Run", Enum.UserInputState.Cancel, Input)
	end
end

local function ReleaseShiftLock(Gamepad: Enum.UserInputType?)
	if not Gamepad or ShiftOwner == Gamepad then
		ShiftOwner = nil
		ShiftLocked = false
		CameraController:SetForcedShiftLock("Console", false)
	end
end

local function ShiftInput(State: Enum.UserInputState, Input: InputObject)
	if State == Enum.UserInputState.Begin then
		ShiftRevision += 1
		local Revision = ShiftRevision
		ShoulderSwapped = false
		task.delay(SHOULDER_HOLD_TIME, function()
			if Revision ~= ShiftRevision or not Held[Input.KeyCode] or Held[Input.KeyCode].Input ~= Input or not CanPlay() then
				return
			end

			ShoulderSwapped = true
			ShiftOwner = Input.UserInputType
			ShiftLocked = true
			CameraController:SetForcedShiftLock("Console", true)
			CameraController:SwapShoulder()
		end)
	elseif State == Enum.UserInputState.End then
		ShiftRevision += 1
		if not ShoulderSwapped and CanPlay() then
			ShiftLocked = not ShiftLocked
			ShiftOwner = if ShiftLocked then Input.UserInputType else nil
			CameraController:SetForcedShiftLock("Console", ShiftLocked)
		end
	end
end

local function BeginAction(Action: string, Input: InputObject, Character: Model): string
	if Action == "Block" then
		if Character:GetAttribute("BowEquipped") then
			BowController:HandleConsoleInput("BowCancel", Enum.UserInputState.Begin, Input)
			return "BowCancel"
		end
		BlockController:HandleInput(Enum.UserInputState.Begin, Input)
	elseif Action == "Attack" then
		if Character:GetAttribute("BowEquipped") then
			BowController:HandleConsoleInput("BowDraw", Enum.UserInputState.Begin, Input)
			return "BowDraw"
		end
		CallAction("Attack", Enum.UserInputState.Begin, Input)
	elseif Action == "StrongAttack" then
		if Character:GetAttribute("TalentFeint") and (Character:GetAttribute("Attack")
			or Character:GetAttribute("Attacking") or Character:GetAttribute("ClientAttacking")) then
			FeintController:HandleInput(Enum.UserInputState.Begin)
		else
			CallAction(Action, Enum.UserInputState.Begin, Input)
		end
	elseif Action == "KickClimb" then
		local WasClimbing = Character:GetAttribute("Climbing")
		CallAction("Climb", Enum.UserInputState.Begin, Input)
		if not WasClimbing and not Character:GetAttribute("Climbing") then
			KickController:HandleInput(Enum.UserInputState.Begin)
		end
	elseif Action == "Ranged" then
		BowController:HandleConsoleInput("BowToggle", Enum.UserInputState.Begin)
	elseif Action == "Run" then
		RunInput = if Character:GetAttribute("Running") then nil else Input
		CallAction("Run", Enum.UserInputState.Begin, Input)
	elseif Action == "ShiftLock" then
		ShiftInput(Enum.UserInputState.Begin, Input)
	elseif Action == "Jump" then
		CallAction("Vault", Enum.UserInputState.Begin, Input)
		CallAction("WallRun", Enum.UserInputState.Begin, Input)
	else
		CallAction(Action, Enum.UserInputState.Begin, Input)
	end
	return Action
end

local function IsHorseKey(Key: Enum.KeyCode): boolean
	for _, Binding in HORSE_BINDINGS do
		if table.find(Binding.Gamepad, Key) then
			return true
		end
	end

	return false
end

local function GameplayInput(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	local Key = Input.KeyCode
	local Action = Keys[Key]
	local Previous = Held[Key]
	if State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
		if not Previous or (if State == Enum.UserInputState.Cancel then Previous.Input.UserInputType ~= Input.UserInputType else Previous.Input ~= Input) then
			return Enum.ContextActionResult.Pass
		end
		Held[Key] = nil
		local Connected = table.find(UserInputService:GetConnectedGamepads(), Input.UserInputType) ~= nil
		local FinalState = if State == Enum.UserInputState.End and Connected and CanPlay() then State else Enum.UserInputState.Cancel
		ReleaseAction(Previous, FinalState)
		if Action == "ShiftLock" then
			ShiftInput(FinalState, Input)
		end
		return if Action == "Jump" then Enum.ContextActionResult.Pass else Enum.ContextActionResult.Sink
	end
	if State ~= Enum.UserInputState.Begin or not Action then
		return if Previous and Action ~= "Jump" then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	end
	if Previous then
		return if Action == "Jump" then Enum.ContextActionResult.Pass else Enum.ContextActionResult.Sink
	end
	if not CanPlay() then
		return if Player:GetAttribute("ActionWheelOpen") or Player:GetAttribute("ConsoleHotbarOpen")
			then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	end

	local Character = Player.Character :: Model
	-- The intro only allows what its current lesson teaches, the same check the keyboard goes through.
	if not Validate:CanPerformIntroAction(Character, INTRO_ACTIONS[Action] or Action) then
		return Enum.ContextActionResult.Pass
	end
	if HorseConfig.IsMounted(Character)
		and (Action == "Jump" or Action == "Roll" or Action == "Run" or IsHorseKey(Key)) then
		return Enum.ContextActionResult.Pass
	end
	-- A nearby prompt on the same button wins, so the button opens the door instead of kicking it.
	if Action ~= "Jump" and PromptController:CapturesGamepadKey(Key) then
		return Enum.ContextActionResult.Pass
	end
	if Action == "Attack" and HotbarController:HandleConsoleSkillInput(State, Input) then
		Held[Key] = { Action = "ChargedSkill", Input = Input }
		return Enum.ContextActionResult.Sink
	end
	if Action == "Attack" and not Character:GetAttribute("BowEquipped")
		and Character:FindFirstChildWhichIsA("Tool") then
		return Enum.ContextActionResult.Pass
	end

	local Active: HeldAction = { Action = Action, Input = Input }
	Held[Key] = Active
	Active.Action = BeginAction(Action, Input, Character)
	return if Action == "Jump" then Enum.ContextActionResult.Pass else Enum.ContextActionResult.Sink
end

-- Gamepad buttons come from the player's keybinds; Jump keeps its ControlBindings button.
local function BuildKeys()
	table.clear(Keys)
	for _, Action in ACTIONS do
		local Bound = KeybindController:Get(Action, "Gamepad")
		local Inputs = if Bound then { Bound } else ControlBindings.Combat[Action].Gamepad or {}
		for _, Input in Inputs do
			if typeof(Input) == "EnumItem" and Input.EnumType == Enum.KeyCode then
				Keys[Input :: Enum.KeyCode] = Action
			end
		end
	end
end

local function BindGameplay()
	ReleaseInputs()
	BuildKeys()

	local BoundKeys: { Enum.KeyCode } = {}
	for Key in Keys do
		table.insert(BoundKeys, Key)
	end
	ContextActionService:UnbindAction("ConsoleGameplay")
	ContextActionService:BindActionAtPriority("ConsoleGameplay", GameplayInput, false, PRIORITY, table.unpack(BoundKeys))
end

function ConsoleControlsController.KnitInit()
	BlockController = Knit.GetController("BlockController")
	BowController = Knit.GetController("BowController")
	CameraController = Knit.GetController("CameraController")
	FeintController = Knit.GetController("FeintController")
	KickController = Knit.GetController("KickController")
	MenuController = Knit.GetController("MenuController")
	KeybindController = Knit.GetController("KeybindController")
	HotbarController = Knit.GetController("HotbarController")
	PromptController = Knit.GetController("PromptController")
end

function ConsoleControlsController.KnitStart()
	BindGameplay()
	KeybindController.Changed:Connect(BindGameplay)
	UserInputService.WindowFocusReleased:Connect(ReleaseInputs)
	UserInputService.TextBoxFocused:Connect(ReleaseInputs)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		ReleaseInputs(Gamepad)
		ReleaseShiftLock(Gamepad)
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
			ReleaseInputs()
			ReleaseShiftLock()
		end
	end)
	GuiService:GetPropertyChangedSignal("MenuIsOpen"):Connect(function()
		if GuiService.MenuIsOpen then
			ReleaseInputs()
		end
	end)
	for _, Attribute in { "ActionWheelOpen", "ConsoleHotbarOpen", "InDialog", "InIntroCutscene", "EditingMobileControls" } do
		Player:GetAttributeChangedSignal(Attribute):Connect(function()
			if Player:GetAttribute(Attribute) then
				ReleaseInputs()
			end
		end)
	end
	Player.CharacterRemoving:Connect(function()
		ReleaseInputs()
		ReleaseShiftLock()
	end)

	local function BindCharacter(Character: Model)
		for _, Attribute in { "Died", "Downed", "Ragdoll", "RealmEditing", "RealmTeleporting", "CameraCutscene", "Meditating" } do
			Character:GetAttributeChangedSignal(Attribute):Connect(function()
				if Player.Character == Character and Character:GetAttribute(Attribute) then
					ReleaseInputs()
				end
			end)
		end
	end
	Player.CharacterAdded:Connect(BindCharacter)
	if Player.Character then
		BindCharacter(Player.Character)
	end
end

return ConsoleControlsController
