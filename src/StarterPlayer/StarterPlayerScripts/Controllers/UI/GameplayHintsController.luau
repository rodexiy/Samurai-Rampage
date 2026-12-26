local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local RangedWeaponConfig = require(ReplicatedStorage.Shared.RangedWeaponConfig)

type Binding = ControlBindings.Binding
-- A hint context shown while an attribute on the player or the character is set.
-- Without an attribute it is always shown, unless its entries are empty.
type State = {
	Id: string,
	Attribute: string?,
	Priority: number,
	Entries: { Binding } | (Holder: Instance) -> { Binding },
	Watch: { string }?,
	-- Also refresh when the holder equips or unequips a tool.
	WatchTools: boolean?,
}

local GameplayHintsController = Knit.CreateController({ Name = "GameplayHintsController" })
local Player = Players.LocalPlayer
local Combat = ControlBindings.Combat
local Ranged = ControlBindings.Ranged
local Movement = ControlBindings.Movement
local Menus = ControlBindings.Menus

local MENU_PRIORITY = 10

local function WithInputs(Binding: Binding, InputsFrom: Binding): Binding
	local Hint = table.clone(Binding)
	Hint.Keyboard = InputsFrom.Keyboard
	Hint.Gamepad = InputsFrom.Gamepad
	return Hint
end

local function GetRangedHints(Holder: Instance): { Binding }
	local IsFirearm = RangedWeaponConfig.GetForCharacter(Holder :: Model).IsFirearm
	local Aim = table.clone(if IsFirearm then Ranged.Aim else Ranged.Cancel)
	local Shot = table.clone(if IsFirearm then Ranged.Shoot else Ranged.Draw)
	Aim.Gamepad = Combat.Block.Gamepad
	Shot.Gamepad = Combat.Attack.Gamepad
	local Holster = WithInputs(Ranged.Holster, Combat.Ranged)
	if IsFirearm then
		return { Aim, Shot, Holster }
	end

	return { Shot, Aim, Ranged.Focus, Holster }
end

local function GetToolHints(Holder: Instance): { Binding }
	local Tool = Holder:FindFirstChildWhichIsA("Tool")

	return if Tool then ControlBindings.GetToolHints(Tool) else {}
end

-- What the player can do while walking around; drawing the sword expands it into the combat controls.
-- The held tool's controls come first.
local function GetBaseHints(Holder: Instance): { Binding }
	local Hints = table.clone(GetToolHints(Holder))
	local LockHint = if Holder:GetAttribute("LockedOnEnemy") then Combat.Unlock else Combat.LockOn
	if Holder:GetAttribute("WeaponEquipped") then
		for _, Binding in { Combat.Attack, Combat.StrongAttack, Combat.Block, Combat.Roll, Combat.KickClimb, LockHint, Combat.Sheathe } do
			table.insert(Hints, Binding)
		end
		return Hints
	end

	table.insert(Hints, LockHint)
	-- ControlHintsController hides these when there's no weapon or it can't be drawn right now.
	table.insert(Hints, Combat.EquipWeapon)
	table.insert(Hints, Combat.Ranged)
	-- SocialController shows it only while unarmed and close to a villager.
	table.insert(Hints, Combat.Talk)
	table.insert(Hints, Combat.Roll)
	table.insert(Hints, Menus.ActionWheel)
	table.insert(Hints, Menus.Hotbar)

	return Hints
end

local CHARACTER_STATES: { State } = {
	{
		Id = "Base",
		Priority = 0,
		Entries = GetBaseHints,
		Watch = { "WeaponEquipped", "Weapon", "Bow", "LockedOnEnemy" },
		WatchTools = true,
	},
	{ Id = "Climbing", Attribute = "Climbing", Priority = 3, Entries = { Movement.Climb, Movement.LetGo } },
	{ Id = "Meditating", Attribute = "Meditating", Priority = 3, Entries = { Movement.StopMeditating } },
	{ Id = "Ranged", Attribute = "BowEquipped", Priority = 2, Entries = GetRangedHints, Watch = { "Bow" } },
}

local PLAYER_STATES: { State } = {
	{
		Id = "ActionWheel",
		Attribute = "ActionWheelOpen",
		Priority = MENU_PRIORITY,
		Entries = { Menus.WheelChoose, Menus.WheelConfirm, Menus.WheelRelease, Menus.Cancel },
	},
	{
		Id = "ConsoleHotbar",
		Attribute = "ConsoleHotbarOpen",
		Priority = MENU_PRIORITY,
		Entries = { Menus.HotbarChoose, Menus.HotbarRelease, Menus.Cancel },
	},
}

local ControlHintsController
local KeybindController

local function Refresh(State: State, Holder: Instance)
	local Entries = if type(State.Entries) == "function" then State.Entries(Holder) else State.Entries
	if (State.Attribute and not Holder:GetAttribute(State.Attribute)) or #Entries == 0 then
		ControlHintsController:Clear(State.Id)
		return
	end

	ControlHintsController:Set(State.Id, Entries, { Priority = State.Priority })
end

local function Watch(States: { State }, Holder: Instance)
	for _, State in States do
		local function Update()
			Refresh(State, Holder)
		end

		if State.Attribute then
			Holder:GetAttributeChangedSignal(State.Attribute):Connect(Update)
		end
		for _, Attribute in State.Watch or {} do
			Holder:GetAttributeChangedSignal(Attribute):Connect(Update)
		end
		if State.WatchTools then
			local function OnChild(Child: Instance)
				if Child:IsA("Tool") then
					Update()
				end
			end
			Holder.ChildAdded:Connect(OnChild)
			Holder.ChildRemoved:Connect(OnChild)
		end
		Update()
	end
end

local function ClearCharacterStates()
	for _, State in CHARACTER_STATES do
		ControlHintsController:Clear(State.Id)
	end
end

function GameplayHintsController.KnitInit()
	ControlHintsController = Knit.GetController("ControlHintsController")
	KeybindController = Knit.GetController("KeybindController")
end

function GameplayHintsController.KnitStart()
	Watch(PLAYER_STATES, Player)
	KeybindController.Changed:Connect(function()
		local Character = Player.Character
		if Character then
			for _, State in CHARACTER_STATES do
				Refresh(State, Character)
			end
		end
	end)

	Player.CharacterAdded:Connect(function(Character: Model)
		Watch(CHARACTER_STATES, Character)
	end)
	Player.CharacterRemoving:Connect(ClearCharacterStates)
	if Player.Character then
		Watch(CHARACTER_STATES, Player.Character)
	end
end

return GameplayHintsController
