local GuiService = game:GetService("GuiService")

local MobileControlLayout = {}

export type Position = { X: number, Y: number }
export type Layout = { [string]: Position }

local MAX_BUTTONS = 64
local MAX_NAME_LENGTH = 64

-- Distances inward from the right edge and upward from the combat row.
local CombatPositions: { [string]: Vector2 } = {
	Roll = Vector2.new(38, -20),
	Attack = Vector2.new(96, 0),
	Kick = Vector2.new(154, 0),
	Run = Vector2.new(212, 0),

	Block = Vector2.new(38, 56),
	StrongAttack = Vector2.new(96, 56),
	DashSlash = Vector2.new(154, 56),
	Feint = Vector2.new(212, 56),

	EquipWeapon = Vector2.new(38, 112),
	RifleShoot = Vector2.new(96, 112),
	RifleAim = Vector2.new(154, 112),
	RangedFocus = Vector2.new(212, 112),
}

-- Keep the shortcuts above the dynamic thumbstick's movement area.
local ShortcutPositions: { [string]: number } = {
	ActionWheel = 38,
	LockOn = 94,
	Climb = 150,
	Ranged = 206,
	HorseGait = 262,
	DismountHorse = 318,
	HorseJump = 374,
}

function MobileControlLayout.GetSafeArea(ContainerSize: Vector2): Rect
	local Full = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local Safe = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
	return Rect.new(Safe.Min - Full.Min, ContainerSize - (Full.Max - Safe.Max))
end

function MobileControlLayout.GetDefaultPosition(ActionName: string, ContainerSize: Vector2, SafeArea: Rect): UDim2?
	local SafeSize = SafeArea.Max - SafeArea.Min
	if ContainerSize.X <= 0 or ContainerSize.Y <= 0 or SafeSize.X <= 0 or SafeSize.Y <= 0 then
		return nil
	end

	local Combat = CombatPositions[ActionName]
	local Shortcut = ShortcutPositions[ActionName]
	local Center: Vector2
	if Combat then
		-- Roblox uses a larger jump button on tablets. Keep the combat row above it on both sizes.
		local CombatRow = if math.min(SafeSize.X, SafeSize.Y) <= 500 then 162 else 258
		Center = SafeArea.Max - Vector2.new(Combat.X, CombatRow + Combat.Y)
	elseif Shortcut then
		local ShortcutRow = SafeSize.Y * 0.25
		Center = SafeArea.Min + Vector2.new(Shortcut, ShortcutRow)
	elseif ActionName == "FishingCast" then
		Center = SafeArea.Max - Vector2.new(168, 62)
	else
		return nil
	end

	return UDim2.fromScale(Center.X / ContainerSize.X, Center.Y / ContainerSize.Y)
end

function MobileControlLayout.Validate(Value: any): Layout?
	if typeof(Value) ~= "table" then
		return nil
	end

	local Layout: Layout = {}
	local Count = 0
	for Name, Position in Value do
		Count += 1
		if Count > MAX_BUTTONS or typeof(Name) ~= "string" or #Name > MAX_NAME_LENGTH
			or not Name:match("^[%w_]+$") or typeof(Position) ~= "table" then
			return nil
		end

		local X, Y = Position.X, Position.Y
		if typeof(X) ~= "number" or typeof(Y) ~= "number" or X ~= X or Y ~= Y
			or X < 0 or X > 1 or Y < 0 or Y > 1 then
			return nil
		end

		Layout[Name] = { X = X, Y = Y }
	end

	return Layout
end

function MobileControlLayout.ClampPosition(
	Position: Vector2,
	ButtonSize: Vector2,
	ContainerSize: Vector2,
	AnchorPoint: Vector2
): Vector2
	local Size = Vector2.new(math.max(ContainerSize.X, 1), math.max(ContainerSize.Y, 1))
	local Minimum = ButtonSize * AnchorPoint / Size
	local Maximum = Vector2.one - ButtonSize * (Vector2.one - AnchorPoint) / Size

	return Vector2.new(
		if Minimum.X > Maximum.X then 0.5 else math.clamp(Position.X, Minimum.X, Maximum.X),
		if Minimum.Y > Maximum.Y then 0.5 else math.clamp(Position.Y, Minimum.Y, Maximum.Y)
	)
end

return MobileControlLayout
