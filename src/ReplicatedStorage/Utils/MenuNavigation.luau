local ContextActionService = game:GetService("ContextActionService")

-- Moves through a menu with the d-pad, the left stick or the arrow keys, repeating while a direction is held.
local MenuNavigation = {}
MenuNavigation.__index = MenuNavigation

export type Direction = "Up" | "Down" | "Left" | "Right"
type Fields = {
	Name: string,
	Priority: number,
	OnMove: (Direction: Direction) -> (),
	IsBlocked: (() -> boolean)?,
	Held: Direction?,
	RepeatToken: number,
}
export type MenuNavigation = typeof(setmetatable({} :: Fields, MenuNavigation))

local REPEAT_DELAY = 0.4
local REPEAT_INTERVAL = 0.08
local STICK_THRESHOLD = 0.55

local INPUTS: { [Enum.KeyCode]: Direction } = {
	[Enum.KeyCode.DPadUp] = "Up",
	[Enum.KeyCode.DPadDown] = "Down",
	[Enum.KeyCode.DPadLeft] = "Left",
	[Enum.KeyCode.DPadRight] = "Right",
	[Enum.KeyCode.Up] = "Up",
	[Enum.KeyCode.Down] = "Down",
	[Enum.KeyCode.Left] = "Left",
	[Enum.KeyCode.Right] = "Right",
}

local function GetStickDirection(Position: Vector3): Direction?
	if math.abs(Position.Y) >= math.abs(Position.X) and math.abs(Position.Y) > STICK_THRESHOLD then
		return if Position.Y > 0 then "Up" else "Down"
	elseif math.abs(Position.X) > STICK_THRESHOLD then
		return if Position.X > 0 then "Right" else "Left"
	end

	return nil
end

-- While IsBlocked returns true, presses are swallowed without moving.
function MenuNavigation.new(
	Name: string,
	Priority: number,
	OnMove: (Direction: Direction) -> (),
	IsBlocked: (() -> boolean)?
): MenuNavigation
	return setmetatable({
		Name = Name,
		Priority = Priority,
		OnMove = OnMove,
		IsBlocked = IsBlocked,
		Held = nil,
		RepeatToken = 0,
	} :: Fields, MenuNavigation)
end

-- Repeats a held direction until it is released or another one is pressed.
function MenuNavigation.ScheduleRepeat(self: MenuNavigation, Token: number, Delay: number)
	task.delay(Delay, function()
		if Token == self.RepeatToken and self.Held then
			self.OnMove(self.Held)
			self:ScheduleRepeat(Token, REPEAT_INTERVAL)
		end
	end)
end

function MenuNavigation.Hold(self: MenuNavigation, Direction: Direction?)
	if Direction == self.Held then
		return
	end

	self.Held = Direction
	self.RepeatToken += 1
	if Direction then
		self.OnMove(Direction)
		self:ScheduleRepeat(self.RepeatToken, REPEAT_DELAY)
	end
end

function MenuNavigation.HandleInput(self: MenuNavigation, State: Enum.UserInputState, Input: InputObject)
	if self.IsBlocked and self.IsBlocked() then
		return
	end

	if Input.KeyCode == Enum.KeyCode.Thumbstick1 then
		self:Hold(if State == Enum.UserInputState.Change then GetStickDirection(Input.Position) else nil)
	elseif State == Enum.UserInputState.Begin then
		self:Hold(INPUTS[Input.KeyCode])
	elseif INPUTS[Input.KeyCode] == self.Held then
		self:Hold(nil)
	end
end

function MenuNavigation.Bind(self: MenuNavigation)
	local Inputs = { Enum.KeyCode.Thumbstick1 }
	for KeyCode in INPUTS do
		table.insert(Inputs, KeyCode)
	end

	ContextActionService:BindActionAtPriority(
		self.Name,
		function(_Name: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
			self:HandleInput(State, Input)
			return Enum.ContextActionResult.Sink
		end,
		false,
		self.Priority,
		table.unpack(Inputs)
	)
end

function MenuNavigation.Unbind(self: MenuNavigation)
	ContextActionService:UnbindAction(self.Name)
	self:Hold(nil)
end

return MenuNavigation
