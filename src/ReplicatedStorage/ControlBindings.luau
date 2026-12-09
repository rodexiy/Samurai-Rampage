-- Single source of truth for what each action is bound to, used by input handlers and control hints.
-- An input is a KeyCode, a UserInputType, or the name of a composite icon in InputIconAtlas (such as "DPad").
-- The strings "+" (press together) and "/" (either one) are drawn as text between the icons.
export type Input = Enum.KeyCode | Enum.UserInputType | string
export type Binding = {
	Label: string,
	Keyboard: { Input }?,
	Gamepad: { Input }?,
	-- Keys that are pressed together, drawn with "+" between them (keyboard only).
	Combo: boolean?,
	-- Hold the input instead of pressing it.
	Hold: boolean?,
}

local Combat: { [string]: Binding } = {
	Block = { Label = "Block", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonL2 }, Hold = true },
	Parry = { Label = "Parry", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonL2 } },
	Attack = { Label = "Attack", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonR2 } },
	StrongAttack = { Label = "Strong attack", Keyboard = { Enum.KeyCode.R }, Gamepad = { Enum.KeyCode.ButtonY } },
	Roll = { Label = "Dodge", Keyboard = { Enum.KeyCode.Q }, Gamepad = { Enum.KeyCode.ButtonB } },
	Dodge = {
		Label = "Dodge",
		Keyboard = { Enum.KeyCode.A, "/", Enum.KeyCode.D, "+", Enum.KeyCode.Q },
		Gamepad = { Enum.KeyCode.Thumbstick1, "+", Enum.KeyCode.ButtonB },
	},
	Jump = { Label = "Jump", Keyboard = { Enum.KeyCode.Space }, Gamepad = { Enum.KeyCode.ButtonA } },
	KickClimb = { Label = "Kick", Keyboard = { Enum.KeyCode.G }, Gamepad = { Enum.KeyCode.ButtonX } },
	EquipWeapon = { Label = "Draw sword", Keyboard = { Enum.KeyCode.E }, Gamepad = { Enum.KeyCode.DPadUp } },
	Sheathe = { Label = "Sheathe", Keyboard = { Enum.KeyCode.E }, Gamepad = { Enum.KeyCode.DPadUp } },
	ShiftLock = { Label = "Shift lock", Gamepad = { Enum.KeyCode.DPadRight } },
	LockOn = { Label = "Lock on", Keyboard = { Enum.KeyCode.T }, Gamepad = { Enum.KeyCode.DPadDown } },
	Ranged = { Label = "Ranged weapon", Keyboard = { Enum.KeyCode.B }, Gamepad = { Enum.KeyCode.DPadLeft } },
	Run = { Label = "Run", Keyboard = { Enum.KeyCode.LeftShift }, Gamepad = { Enum.KeyCode.ButtonL3 } },
}

local Realm: { [string]: Binding } = {
	Fly = {
		Label = "Fly",
		Keyboard = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D },
		Gamepad = { Enum.KeyCode.Thumbstick1 },
	},
	Look = { Label = "Look", Keyboard = { Enum.UserInputType.MouseButton2 }, Gamepad = { Enum.KeyCode.Thumbstick2 } },
	Elevate = {
		Label = "Up / down",
		Keyboard = { Enum.KeyCode.E, "/", Enum.KeyCode.Q },
		Gamepad = { Enum.KeyCode.ButtonR2, "/", Enum.KeyCode.ButtonL2 },
	},
	Select = { Label = "Select", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonA } },
	Place = { Label = "Place", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonA } },
	Apply = { Label = "Apply", Keyboard = { Enum.KeyCode.Return }, Gamepad = { Enum.KeyCode.ButtonA } },
	Cancel = { Label = "Cancel", Keyboard = { Enum.KeyCode.X }, Gamepad = { Enum.KeyCode.ButtonB } },
	Close = { Label = "Close", Gamepad = { Enum.KeyCode.ButtonB } },
	Rotate = { Label = "Rotate", Keyboard = { Enum.KeyCode.R }, Gamepad = { Enum.KeyCode.ButtonR1 } },
	Move = { Label = "Move", Gamepad = { Enum.KeyCode.ButtonA } },
	Delete = { Label = "Delete", Gamepad = { Enum.KeyCode.ButtonX } },
	ConfirmDelete = { Label = "Delete", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonA } },
	Transform = { Label = "Transform", Gamepad = { Enum.KeyCode.ButtonY } },
	Duplicate = { Label = "Duplicate", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonR1 } },
	TransformMode = { Label = "Switch mode", Keyboard = { Enum.KeyCode.R }, Gamepad = { Enum.KeyCode.ButtonY } },
	Nudge = { Label = "Move on grid", Gamepad = { "DPad" } },
	Raise = { Label = "Raise / lower", Gamepad = { Enum.KeyCode.ButtonR1, "/", Enum.KeyCode.ButtonL1 } },
	Turn = { Label = "Turn", Gamepad = { "DPadHorizontal" } },
	Resize = { Label = "Resize", Gamepad = { "DPadVertical" } },
	Catalog = { Label = "Build menu", Gamepad = { Enum.KeyCode.ButtonY } },
	Undo = {
		Label = "Undo",
		Keyboard = { Enum.KeyCode.LeftControl, Enum.KeyCode.Z },
		Gamepad = { Enum.KeyCode.DPadLeft },
		Combo = true,
	},
	Redo = {
		Label = "Redo",
		Keyboard = { Enum.KeyCode.LeftControl, Enum.KeyCode.LeftShift, Enum.KeyCode.Z },
		Gamepad = { Enum.KeyCode.DPadRight },
		Combo = true,
	},
	Grid = { Label = "Grid", Keyboard = { Enum.KeyCode.G } },
	Snap = { Label = "Snap", Keyboard = { Enum.KeyCode.T } },
	Back = { Label = "Back", Gamepad = { Enum.KeyCode.ButtonB } },
	Exit = { Label = "Exit editor", Gamepad = { Enum.KeyCode.ButtonSelect }, Hold = true },
}

local Ranged: { [string]: Binding } = {
	Draw = { Label = "Draw", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonR2 }, Hold = true },
	Cancel = { Label = "Cancel", Keyboard = { Enum.UserInputType.MouseButton2 }, Gamepad = { Enum.KeyCode.ButtonL2 } },
	Aim = { Label = "Aim", Keyboard = { Enum.UserInputType.MouseButton2 }, Gamepad = { Enum.KeyCode.ButtonL2 }, Hold = true },
	Shoot = { Label = "Shoot", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonR2 } },
	Focus = { Label = "Focus", Keyboard = { Enum.KeyCode.LeftShift }, Hold = true },
	Holster = { Label = "Holster", Keyboard = { Enum.KeyCode.B }, Gamepad = { Enum.KeyCode.DPadLeft } },
}

local Movement: { [string]: Binding } = {
	Climb = {
		Label = "Climb",
		Keyboard = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D },
		Gamepad = { Enum.KeyCode.Thumbstick1 },
	},
	LetGo = { Label = "Let go", Keyboard = { Enum.KeyCode.G }, Gamepad = { Enum.KeyCode.ButtonX } },
	StopMeditating = { Label = "Stop meditating", Keyboard = { Enum.KeyCode.M } },
	Gallop = { Label = "Gallop", Keyboard = { Enum.KeyCode.LeftShift }, Gamepad = { Enum.KeyCode.ButtonA }, Hold = true },
	Dismount = { Label = "Dismount", Keyboard = { Enum.KeyCode.Space }, Gamepad = { Enum.KeyCode.ButtonB } },
	Unlock = { Label = "Unlock", Keyboard = { Enum.KeyCode.T }, Gamepad = { Enum.KeyCode.DPadDown } },
	Shapeshift = { Label = "Transform", Keyboard = { Enum.KeyCode.LeftShift } },
}

local Menus: { [string]: Binding } = {
	WheelChoose = { Label = "Choose", Keyboard = { Enum.UserInputType.MouseMovement }, Gamepad = { Enum.KeyCode.Thumbstick2 } },
	WheelConfirm = { Label = "Use", Keyboard = { Enum.UserInputType.MouseButton1 } },
	WheelRelease = { Label = "Release to use", Gamepad = { Enum.KeyCode.ButtonL1 } },
	HotbarChoose = { Label = "Choose", Gamepad = { Enum.KeyCode.Thumbstick2 } },
	HotbarRelease = { Label = "Release to equip", Gamepad = { Enum.KeyCode.ButtonR1 } },
	Cancel = { Label = "Cancel", Keyboard = { Enum.KeyCode.Tab }, Gamepad = { Enum.KeyCode.ButtonB } },
	Close = { Label = "Close", Keyboard = { Enum.KeyCode.Tab }, Gamepad = { Enum.KeyCode.ButtonB } },
	Details = { Label = "Details", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonA } },
	Drag = { Label = "Move item", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonR2 }, Hold = true },
	RotateItem = { Label = "Rotate", Keyboard = { Enum.KeyCode.R }, Gamepad = { Enum.KeyCode.ButtonX } },
	Tabs = { Label = "Tabs", Gamepad = { Enum.KeyCode.ButtonL1, "/", Enum.KeyCode.ButtonR1 } },
	ActionWheel = { Label = "Action wheel", Keyboard = { Enum.KeyCode.Tab }, Gamepad = { Enum.KeyCode.ButtonL1 } },
	Hotbar = { Label = "Hotbar", Gamepad = { Enum.KeyCode.ButtonR1 } },
	Pan = { Label = "Pan", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.Thumbstick1 } },
	Orbit = { Label = "Orbit", Keyboard = { Enum.UserInputType.MouseButton2 }, Gamepad = { Enum.KeyCode.Thumbstick2 } },
	ZoomView = {
		Label = "Zoom",
		Keyboard = { Enum.UserInputType.MouseWheel },
		Gamepad = { Enum.KeyCode.ButtonR2, "/", Enum.KeyCode.ButtonL2 },
	},
	Back = { Label = "Back", Gamepad = { Enum.KeyCode.ButtonB } },
}

return {
	Combat = Combat,
	Realm = Realm,
	Ranged = Ranged,
	Movement = Movement,
	Menus = Menus,
}
