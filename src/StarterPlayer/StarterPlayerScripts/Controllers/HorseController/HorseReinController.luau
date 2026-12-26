local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

local Settings = HorseConfig.Rein
local HorseReinController = {}

local Stick = Vector2.zero
local StickSource: Enum.UserInputType?

local function OnInputChanged(Input: InputObject)
	if Input.KeyCode == Enum.KeyCode.Thumbstick1 then
		StickSource = Input.UserInputType
		Stick = Vector2.new(Input.Position.X, Input.Position.Y)
	end
end

local function IsAnyKeyDown(Keys: { Enum.KeyCode }): boolean
	for _, Key in Keys do
		if UserInputService:IsKeyDown(Key) then
			return true
		end
	end
	return false
end

-- The left stick on a gamepad; on a keyboard, back/left/right keys read as a fully deflected stick.
local function GetInput(): Vector2
	local Preferred = UserInputService.PreferredInput
	if Preferred == Enum.PreferredInput.Gamepad then
		return Stick
	elseif Preferred ~= Enum.PreferredInput.KeyboardAndMouse or UserInputService:GetFocusedTextBox() then
		return Vector2.zero
	end

	local Right = (if IsAnyKeyDown(Settings.RightKeys) then 1 else 0) - (if IsAnyKeyDown(Settings.LeftKeys) then 1 else 0)
	return Vector2.new(Right, if IsAnyKeyDown(Settings.BackKeys) then -1 else 0)
end

-- How hard the reins are pulled back (0 to 1): the horse slows down, then backs up once it stops.
function HorseReinController.GetPull(): number
	local Input = GetInput()
	local Back = -Input.Y
	if Back <= Settings.Deadzone or Back < math.abs(Input.X) * Settings.BackRatio then
		return 0
	end

	return math.clamp((Back - Settings.Deadzone) / (1 - Settings.Deadzone), 0, 1)
end

-- Input close to straight back counts as straight back, so a stick that is slightly off never curves the horse.
local function GetSide(Input: Vector2): number
	if math.abs(Input.X) <= math.max(-Input.Y, 0) * math.tan(Settings.StraightAngle) then
		return 0
	end
	return Input.X
end

local function Flatten(Vector: Vector3): Vector3?
	local Flat = Vector * Vector3.new(1, 0, 1)
	return if Flat.Magnitude > 0.01 then Flat.Unit else nil
end

-- While reining in, sideways input turns the nose. While backing up, the hindquarters go where the input
-- points relative to the camera, so holding it still backs the horse in a straight line.
function HorseReinController.GetDirection(Heading: Vector3, Speed: number): Vector3
	local Input = GetInput()
	local Side = GetSide(Input)
	if Speed > Settings.ReverseStartSpeed then
		return CFrame.fromAxisAngle(Vector3.yAxis, -Side * Settings.SteerAngle):VectorToWorldSpace(Heading)
	end

	local Camera = workspace.CurrentCamera
	local Look = Camera and Flatten(Camera.CFrame.LookVector)
	local Right = Camera and Flatten(Camera.CFrame.RightVector)
	if not Look or not Right then
		return Heading
	end

	local Travel = Right * Side + Look * Input.Y
	return if Travel.Magnitude > 0.01 then -Travel.Unit else Heading
end

function HorseReinController.Start()
	UserInputService.InputChanged:Connect(OnInputChanged)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		if StickSource == Gamepad then
			StickSource = nil
			Stick = Vector2.zero
		end
	end)
end

return HorseReinController
