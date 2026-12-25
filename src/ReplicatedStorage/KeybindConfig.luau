-- The gameplay actions a player can rebind, their default inputs, and which inputs a bind may use.
-- A player's changes are saved per device in PlayerData.Keybinds as input names, only for binds
-- that differ from the default, and mirrored to Player attributes named by KeybindConfig.Attribute.
-- Menus, the action wheel, the hotbar, moving and jumping keep their fixed inputs.
local KeybindConfig = {}

export type Device = "Keyboard" | "Gamepad"
export type Input = Enum.KeyCode | Enum.UserInputType
export type Bind = {
	Action: string,
	Label: string,
	Description: string?,
	Keyboard: Input?,
	Gamepad: Enum.KeyCode?,
	-- Only acts near something to use, so it may share an input with another bind.
	Shared: boolean?,
	-- Proximity prompts take key codes only, never mouse buttons.
	KeysOnly: boolean?,
	-- The character action module (StarterCharacterScripts.Actions) this bind runs on the keyboard.
	Module: string?,
	-- ControlBindings.Combat entries that draw this bind's input in the control hints.
	Hints: { string }?,
}
export type Overrides = { [string]: string }
export type Saved = { Keyboard: Overrides, Gamepad: Overrides }
export type Resolver = (Bind: Bind) -> Input?

KeybindConfig.Devices = { "Keyboard", "Gamepad" } :: { Device }

KeybindConfig.Binds = {
	{
		Action = "Attack",
		Label = "Attack",
		Keyboard = Enum.UserInputType.MouseButton1,
		Gamepad = Enum.KeyCode.ButtonR2,
		Module = "Attack",
		Hints = { "Attack" },
	},
	{
		Action = "StrongAttack",
		Label = "Strong Attack",
		Description = "Feints when pressed during an attack.",
		Keyboard = Enum.KeyCode.R,
		Gamepad = Enum.KeyCode.ButtonY,
		Module = "StrongAttack",
		Hints = { "StrongAttack" },
	},
	{
		Action = "Block",
		Label = "Block / Parry",
		Keyboard = Enum.KeyCode.F,
		Gamepad = Enum.KeyCode.ButtonL2,
		Hints = { "Block", "Parry", "Talk" },
	},
	{
		Action = "Roll",
		Label = "Dodge",
		Keyboard = Enum.KeyCode.Q,
		Gamepad = Enum.KeyCode.ButtonB,
		Module = "Roll",
		Hints = { "Roll", "Dodge" },
	},
	{
		Action = "KickClimb",
		Label = "Kick / Climb",
		Keyboard = Enum.KeyCode.G,
		Gamepad = Enum.KeyCode.ButtonX,
		Module = "Climb",
		Hints = { "KickClimb" },
	},
	{
		Action = "EquipWeapon",
		Label = "Draw / Sheathe Sword",
		Keyboard = Enum.KeyCode.E,
		Gamepad = Enum.KeyCode.DPadUp,
		Module = "EquipWeapon",
		Hints = { "EquipWeapon", "Sheathe" },
	},
	{
		Action = "LockOn",
		Label = "Lock On",
		Keyboard = Enum.KeyCode.T,
		Gamepad = Enum.KeyCode.DPadDown,
		Module = "LockOn",
		Hints = { "LockOn", "Unlock" },
	},
	{
		Action = "Ranged",
		Label = "Ranged Weapon",
		Keyboard = Enum.KeyCode.B,
		Gamepad = Enum.KeyCode.DPadLeft,
		Hints = { "Ranged" },
	},
	{
		Action = "Run",
		Label = "Run",
		Keyboard = Enum.KeyCode.LeftShift,
		Gamepad = Enum.KeyCode.ButtonL3,
		Module = "Run",
		Hints = { "Run" },
	},
	{
		Action = "ShiftLock",
		Label = "Shift Lock",
		Description = "Hold to swap the camera shoulder.",
		Gamepad = Enum.KeyCode.DPadRight,
		Hints = { "ShiftLock" },
	},
	{
		Action = "SwapShoulder",
		Label = "Swap Shoulder",
		Description = "Works while shift lock or lock on is active.",
		Keyboard = Enum.KeyCode.V,
	},
	{
		Action = "Meditate",
		Label = "Meditate",
		Keyboard = Enum.KeyCode.M,
		Module = "Meditate",
	},
	{
		Action = "Interact",
		Label = "Interact",
		Description = "Doors, items, mounts and other objects. Can share a key, since it only works near them.",
		Keyboard = Enum.KeyCode.F,
		Gamepad = Enum.KeyCode.ButtonX,
		Shared = true,
		KeysOnly = true,
	},
	{
		Action = "ReadLetter",
		Label = "Read Letter",
		Description = "Only while you carry someone's letter, so it can share a key.",
		Keyboard = Enum.KeyCode.L,
		Gamepad = Enum.KeyCode.ButtonR3,
		Shared = true,
		Hints = { "ReadLetter" },
	},
} :: { Bind }

-- Inputs a bind may use. Everything else is reserved for menus, movement, the hotbar or Roblox.
local ALLOWED_INPUTS: { [Device]: { Input } } = {
	Keyboard = {
		Enum.UserInputType.MouseButton1,
		Enum.KeyCode.B, Enum.KeyCode.E, Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.H, Enum.KeyCode.I,
		Enum.KeyCode.J, Enum.KeyCode.K, Enum.KeyCode.L, Enum.KeyCode.M, Enum.KeyCode.N, Enum.KeyCode.O,
		Enum.KeyCode.P, Enum.KeyCode.Q, Enum.KeyCode.R, Enum.KeyCode.T, Enum.KeyCode.U, Enum.KeyCode.V,
		Enum.KeyCode.X, Enum.KeyCode.Y, Enum.KeyCode.Z,
		Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl,
		Enum.KeyCode.LeftAlt, Enum.KeyCode.RightAlt, Enum.KeyCode.CapsLock,
		Enum.KeyCode.Minus, Enum.KeyCode.Equals, Enum.KeyCode.Comma, Enum.KeyCode.Period, Enum.KeyCode.Semicolon,
		Enum.KeyCode.Quote, Enum.KeyCode.LeftBracket, Enum.KeyCode.RightBracket, Enum.KeyCode.BackSlash,
	},
	Gamepad = {
		Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY,
		Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL3, Enum.KeyCode.ButtonR3,
		Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight,
	},
}

local Allowed: { [Device]: { [string]: Input } } = { Keyboard = {}, Gamepad = {} }
for Device, Inputs in ALLOWED_INPUTS do
	for _, Input in Inputs do
		Allowed[Device][Input.Name] = Input
	end
end

local ByAction: { [string]: Bind } = {}
for _, Bind in KeybindConfig.Binds do
	ByAction[Bind.Action] = Bind
end

function KeybindConfig.Get(Action: string): Bind?
	return ByAction[Action]
end

function KeybindConfig.IsDevice(Device: any): boolean
	return Device == "Keyboard" or Device == "Gamepad"
end

function KeybindConfig.GetDefault(Bind: Bind, Device: Device): Input?
	return if Device == "Keyboard" then Bind.Keyboard else Bind.Gamepad
end

-- Whether the bind exists on a device at all.
function KeybindConfig.HasDevice(Bind: Bind, Device: Device): boolean
	return KeybindConfig.GetDefault(Bind, Device) ~= nil
end

-- Turns a saved input name back into an input, or nil when the device does not allow it.
function KeybindConfig.Parse(Device: Device, Name: any): Input?
	return if typeof(Name) == "string" then Allowed[Device][Name] else nil
end

function KeybindConfig.IsAllowed(Bind: Bind, Device: Device, Input: Input): boolean
	if not KeybindConfig.HasDevice(Bind, Device) or Allowed[Device][Input.Name] ~= Input then
		return false
	end

	return not Bind.KeysOnly or Input.EnumType == Enum.KeyCode
end

function KeybindConfig.Attribute(Device: Device, Action: string): string
	return `Keybind_{Device}_{Action}`
end

-- The input a player has for a bind: their saved change, or the default.
function KeybindConfig.Read(Player: Player, Bind: Bind, Device: Device): Input?
	local Saved = KeybindConfig.Parse(Device, Player:GetAttribute(KeybindConfig.Attribute(Device, Bind.Action)))

	return if Saved and KeybindConfig.IsAllowed(Bind, Device, Saved) then Saved else KeybindConfig.GetDefault(Bind, Device)
end

-- Finds the bind that already uses an input on a device, if it would clash with Bind.
function KeybindConfig.FindConflict(Bind: Bind, Device: Device, Input: Input, Resolve: Resolver): Bind?
	if Bind.Shared then
		return nil
	end

	for _, Other in KeybindConfig.Binds do
		if Other ~= Bind and not Other.Shared and KeybindConfig.HasDevice(Other, Device) and Resolve(Other) == Input then
			return Other
		end
	end

	return nil
end

-- Keeps only saved changes that are allowed and do not clash with another bind.
function KeybindConfig.Sanitize(Saved: any): Saved
	local Clean: Saved = { Keyboard = {}, Gamepad = {} }
	if typeof(Saved) ~= "table" then
		return Clean
	end

	for _, Device in KeybindConfig.Devices do
		local Overrides = Saved[Device]
		if typeof(Overrides) ~= "table" then
			continue
		end

		local Kept = Clean[Device]
		for _, Bind in KeybindConfig.Binds do
			local Input = KeybindConfig.Parse(Device, Overrides[Bind.Action])
			if Input and Input ~= KeybindConfig.GetDefault(Bind, Device) and KeybindConfig.IsAllowed(Bind, Device, Input) then
				Kept[Bind.Action] = Input.Name
			end
		end

		local function Resolve(Bind: Bind): Input?
			return KeybindConfig.Parse(Device, Kept[Bind.Action]) or KeybindConfig.GetDefault(Bind, Device)
		end

		-- Dropping a change puts its default back, which can clash in turn, so check until nothing clashes.
		local Dropped = true
		while Dropped do
			Dropped = false
			for _, Bind in KeybindConfig.Binds do
				local Input = KeybindConfig.Parse(Device, Kept[Bind.Action])
				if Input and KeybindConfig.FindConflict(Bind, Device, Input, Resolve) then
					Kept[Bind.Action] = nil
					Dropped = true
				end
			end
		end
	end

	return Clean
end

return KeybindConfig
