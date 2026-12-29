local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local FaceBlinkController = Knit.CreateController({ Name = "FaceBlinkController" })

local FACE_TAG = "PlayerFaceHead"
local BLINK_DURATION = 0.15
local BLINK_UV_SCALE = 1.12
local LOOK_DISTANCE = 0.034
local LOOK_HOLD_DURATION = 1.5
local SHRINK = TweenInfo.new(0.075, Enum.EasingStyle.Quad)
local RECOVER = TweenInfo.new(0.1, Enum.EasingStyle.Quad)
local LOOK = TweenInfo.new(0.14, Enum.EasingStyle.Quad)

-- Each texture contains one iris in a different part of the face UVs.
local RIGHT_EYE_CENTER = Vector2.new(0.670, 0.469)
local LEFT_EYE_CENTER = Vector2.new(0.326, 0.469)

type Eye = { Layer: Decal, Center: Vector2, Tween: Tween? }
type Animation = {
	BlinkTask: thread?,
	LookTask: thread?,
	Eyes: { Eye },
	MaskConnections: { RBXScriptConnection },
}

local Animations: { [Instance]: Animation } = {}

local function WaitForLayer(FaceHead: BasePart, Name: string): Decal?
	local Layer = FaceHead:WaitForChild(Name, 5)
	return if Layer and Layer:IsA("Decal") then Layer else nil
end

local function TweenEyes(Eyes: { Eye }, Gaze: number, Scale: number, Motion: TweenInfo)
	for _, Eye in Eyes do
		if Eye.Tween then
			Eye.Tween:Cancel()
		end

		local Tween = TweenService:Create(Eye.Layer, Motion, {
			UVScale = Vector2.new(Scale, Scale),
			UVOffset = Eye.Center * (1 - Scale) - Vector2.new(Gaze * Scale, 0),
		})
		Eye.Tween = Tween
		Tween:Play()
	end
end

-- Race and disguise body colors only exist on the client, so the face mask has to follow the head color here.
local function BindMaskColor(FaceHead: BasePart, State: Animation)
	local Mask = WaitForLayer(FaceHead, "Mask")
	local Weld = FaceHead:WaitForChild("FaceHeadWeld", 5) :: WeldConstraint?
	if not Mask or not Weld or Animations[FaceHead] ~= State then
		return
	end

	local HeadConnection: RBXScriptConnection? = nil

	local function BindHead()
		if HeadConnection then
			HeadConnection:Disconnect()
			HeadConnection = nil
		end

		local Head = Weld.Part0
		if not Head then
			return
		end

		local function UpdateColor()
			Mask.Color3 = Head.Color
		end

		HeadConnection = Head:GetPropertyChangedSignal("Color"):Connect(UpdateColor)
		table.insert(State.MaskConnections, HeadConnection)
		UpdateColor()
	end

	table.insert(State.MaskConnections, Weld:GetPropertyChangedSignal("Part0"):Connect(BindHead))
	BindHead()
end

local function StartBlinking(FaceHead: Instance)
	if not FaceHead:IsA("BasePart") or Animations[FaceHead] then
		return
	end

	local State: Animation = { Eyes = {}, MaskConnections = {} }
	Animations[FaceHead] = State
	task.spawn(BindMaskColor, FaceHead, State)

	State.BlinkTask = task.defer(function()
		local Blinking = WaitForLayer(FaceHead, "Blinking")
		local Face = WaitForLayer(FaceHead, "Face")
		local BackEyes = WaitForLayer(FaceHead, "BackEyes")
		local EyeR = WaitForLayer(FaceHead, "EyeR")
		local EyeL = WaitForLayer(FaceHead, "EyeL")
		if not Blinking or not Face or not BackEyes or not EyeR or not EyeL then
			Animations[FaceHead] = nil
			return
		end

		State.Eyes = {
			{ Layer = EyeR, Center = RIGHT_EYE_CENTER },
			{ Layer = EyeL, Center = LEFT_EYE_CENTER },
		}
		for _, Eye in State.Eyes do
			Eye.Layer.UVScale = Vector2.one
			Eye.Layer.UVOffset = Vector2.zero
		end

		local Gaze = 0
		local NextLookDirection = if math.random(2) == 1 then -1 else 1
		local IsBlinking = false

		local function SetClosed(Closed: boolean)
			local OpenTransparency = if Closed then 1 else 0
			Face.Transparency = OpenTransparency
			BackEyes.Transparency = OpenTransparency
			EyeR.Transparency = OpenTransparency
			EyeL.Transparency = OpenTransparency
			Blinking.Transparency = 1 - OpenTransparency
		end

		local function ScheduleLook()
			State.LookTask = task.delay(math.random(2, 4), function()
				if IsBlinking then
					ScheduleLook()
					return
				end

				Gaze = NextLookDirection * LOOK_DISTANCE
				NextLookDirection = -NextLookDirection
				TweenEyes(State.Eyes, Gaze, 1, LOOK)
				State.LookTask = task.delay(LOOK_HOLD_DURATION, function()
					Gaze = 0
					if not IsBlinking then
						TweenEyes(State.Eyes, Gaze, 1, LOOK)
					end
					ScheduleLook()
				end)
			end)
		end

		local function ScheduleBlink()
			State.BlinkTask = task.delay(math.random(6, 12), function()
				IsBlinking = true
				TweenEyes(State.Eyes, Gaze, BLINK_UV_SCALE, SHRINK)
				State.BlinkTask = task.delay(SHRINK.Time, function()
					SetClosed(true)
					State.BlinkTask = task.delay(BLINK_DURATION, function()
						SetClosed(false)
						TweenEyes(State.Eyes, Gaze, 1, RECOVER)
						IsBlinking = false
						ScheduleBlink()
					end)
				end)
			end)
		end

		SetClosed(false)
		ScheduleBlink()
		ScheduleLook()
	end)
end

local function StopBlinking(FaceHead: Instance)
	local State = Animations[FaceHead]
	if not State then
		return
	end

	Animations[FaceHead] = nil
	if State.BlinkTask then
		task.cancel(State.BlinkTask)
	end
	if State.LookTask then
		task.cancel(State.LookTask)
	end
	for _, Eye in State.Eyes do
		if Eye.Tween then
			Eye.Tween:Cancel()
		end
	end
	for _, Connection in State.MaskConnections do
		Connection:Disconnect()
	end
end

function FaceBlinkController.KnitStart()
	CollectionService:GetInstanceAddedSignal(FACE_TAG):Connect(StartBlinking)
	CollectionService:GetInstanceRemovedSignal(FACE_TAG):Connect(StopBlinking)
	for _, FaceHead in CollectionService:GetTagged(FACE_TAG) do
		StartBlinking(FaceHead)
	end
end

return FaceBlinkController
