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
	Unlock = { Label = "Unlock", Keyboard = { Enum.KeyCode.T }, Gamepad = { Enum.KeyCode.DPadDown } },
	Ranged = { Label = "Ranged weapon", Keyboard = { Enum.KeyCode.B }, Gamepad = { Enum.KeyCode.DPadLeft } },
	Run = { Label = "Run", Keyboard = { Enum.KeyCode.LeftShift }, Gamepad = { Enum.KeyCode.ButtonL3 } },
	-- Unarmed, the block input focuses on the villager in front to talk to it.
	Talk = { Label = "Talk", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonL2 }, Hold = true },
	ReadLetter = { Label = "Read letter", Keyboard = { Enum.KeyCode.L }, Gamepad = { Enum.KeyCode.ButtonR3 } },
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
	HorseJump = { Label = "Jump", Keyboard = { Enum.KeyCode.Space }, Gamepad = { Enum.KeyCode.ButtonY } },
	Dismount = { Label = "Dismount", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonB } },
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
	Details = { Label = "Details", Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonY } },
	Drag = { Label = "Move item", Keyboard = { Enum.UserInputType.MouseButton1 }, Hold = true },
	RotateItem = {
		Label = "Rotate",
		Keyboard = { Enum.KeyCode.R },
		Gamepad = { Enum.KeyCode.ButtonL1, "/", Enum.KeyCode.ButtonR1 },
	},
	MoveFocus = { Label = "Move", Gamepad = { "DPad" } },
	PickUp = { Label = "Pick up", Gamepad = { Enum.KeyCode.ButtonA } },
	PlaceItem = { Label = "Place", Gamepad = { Enum.KeyCode.ButtonA } },
	Confirm = { Label = "Confirm", Gamepad = { Enum.KeyCode.ButtonA } },
	Unequip = { Label = "Unequip", Gamepad = { Enum.KeyCode.ButtonA } },
	RemoveItem = { Label = "Remove", Gamepad = { Enum.KeyCode.ButtonY } },
	ChangeAmount = { Label = "Amount", Gamepad = { "DPadHorizontal" } },
	Tabs = { Label = "Tabs", Gamepad = { Enum.KeyCode.ButtonL1, "/", Enum.KeyCode.ButtonR1 } },
	ActionWheel = { Label = "Action wheel", Keyboard = { Enum.KeyCode.Tab }, Gamepad = { Enum.KeyCode.ButtonL1 } },
	Hotbar = { Label = "Hotbar", Gamepad = { Enum.KeyCode.ButtonR1 } },
	Pan = { Label = "Pan", Keyboard = { Enum.UserInputType.MouseButton1 } },
	MoveCursor = { Label = "Move cursor", Gamepad = { Enum.KeyCode.Thumbstick1 } },
	Select = { Label = "Select", Gamepad = { Enum.KeyCode.ButtonA } },
	Orbit = { Label = "Orbit", Keyboard = { Enum.UserInputType.MouseButton2 }, Gamepad = { Enum.KeyCode.Thumbstick2 } },
	ZoomView = {
		Label = "Zoom",
		Keyboard = { Enum.UserInputType.MouseWheel },
		Gamepad = { Enum.KeyCode.ButtonR2, "/", Enum.KeyCode.ButtonL2 },
	},
	Back = { Label = "Back", Gamepad = { Enum.KeyCode.ButtonB } },
}

-- Talking to the main NPCs. The buttons follow the order of the villagers' options (SocialController).
local Dialog: { [string]: Binding } = {
	Answer1 = { Label = "Answer", Keyboard = { Enum.KeyCode.One }, Gamepad = { Enum.KeyCode.ButtonY } },
	Answer2 = { Label = "Answer", Keyboard = { Enum.KeyCode.Two }, Gamepad = { Enum.KeyCode.ButtonX } },
	Answer3 = { Label = "Answer", Keyboard = { Enum.KeyCode.Three }, Gamepad = { Enum.KeyCode.ButtonA } },
	More = { Label = "More options", Keyboard = { Enum.KeyCode.Four }, Gamepad = { Enum.KeyCode.ButtonR1 } },
	Leave = { Label = "Leave", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonB } },
}

local function UseTool(Label: string, Hold: boolean?): Binding
	return { Label = Label, Keyboard = { Enum.UserInputType.MouseButton1 }, Gamepad = { Enum.KeyCode.ButtonR2 }, Hold = Hold }
end

local Tools: { [string]: Binding } = {
	Use = UseTool("Use"),
	Chop = UseTool("Chop"),
	Mine = UseTool("Mine"),
	Dig = UseTool("Dig"),
	Eat = UseTool("Eat"),
	Heal = UseTool("Heal"),
	CoatBlade = UseTool("Coat blade"),
	Place = UseTool("Place"),
	Write = UseTool("Write"),
	-- Prompt shown next to wanted players.
	Cuff = { Label = "Cuff", Keyboard = { Enum.KeyCode.F }, Gamepad = { Enum.KeyCode.ButtonX } },
}

local Fishing: { [string]: Binding } = {
	Cast = UseTool("Cast", true),
	Release = UseTool("Release to cast"),
	ReelIn = UseTool("Reel in"),
	Hook = UseTool("Hook"),
	RaiseBar = UseTool("Raise bar", true),
}

-- What each tool does while held, by tool name. Usable tools that aren't listed show Tools.Use;
-- an empty list shows nothing.
local ToolHints: { [string]: { Binding } } = {
	Axe = { Tools.Chop },
	Pickaxe = { Tools.Mine },
	Shovel = { Tools.Dig },
	FishingRod = { Fishing.Cast },
	Handcuffs = { Tools.Cuff },
	TradingSign = { Tools.Write },
	["Fire Pit"] = { Tools.Place },
	Apple = { Tools.Eat },
	Blueberry = { Tools.Eat },
	Bandage = { Tools.Heal },
	Oil = { Tools.CoatBlade },
	Confetti = { Tools.CoatBlade },
	BuildingHammer = {},
	PortableRug = {},
}

-- Classes whose tools are used with the tool's Activated input.
local USABLE_CLASSES = { Usable = true, Health = true, Artifact = true }

-- Bindings to show while the tool is held.
local function GetToolHints(Tool: Tool): { Binding }
	local Hints = ToolHints[Tool.Name]
	if Hints then
		return Hints
	end

	return if USABLE_CLASSES[Tool:GetAttribute("Class")] then { Tools.Use } else {}
end

return {
	GetToolHints = GetToolHints,
	Tools = Tools,
	Fishing = Fishing,
	Combat = Combat,
	Dialog = Dialog,
	Realm = Realm,
	Ranged = Ranged,
	Movement = Movement,
	Menus = Menus,
}
