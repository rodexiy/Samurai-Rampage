local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseGrounding = require(ReplicatedStorage.Shared.HorseGrounding)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local HorseSteeringController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseSteeringController)
local HorseGaitController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseGaitController)
local HorseAvoidanceController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseAvoidanceController)
local HorseApproachController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseApproachController)
local HorseMountedAnimationController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseMountedAnimationController)
local HorseReinController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseReinController)

local HorseController = Knit.CreateController({ Name = "HorseController" })
local LocalPlayer = Players.LocalPlayer
local HorseService
local DeviceController
local ControlHintsController
local Steering: HorseSteeringController.State? = nil
local Gait: HorseGaitController.State? = nil
local Avoidance: HorseAvoidanceController.State? = nil
local ShiftKeys: { [InputObject]: boolean } = {}
local MountedHorse: Model? = nil
local ControlledHorse: Model? = nil
local Grounding: HorseGrounding.State? = nil
local HorseConnections: { [Model]: { RBXScriptConnection } } = {}
local MountedAnimation = HorseMountedAnimationController.Create()

local function UpdatePrompt(Model: Model)
	local Root = Model.PrimaryPart
	local Prompt = Root and Root:FindFirstChild("MountPrompt") :: ProximityPrompt?
	if Prompt then
		local Owner = Model:GetAttribute("OwnerUserId")
		local OwnHorse = Owner == LocalPlayer.UserId
		local Slot = if OwnHorse then "RiderUserId" else "PassengerUserId"
		Prompt.ActionText = if OwnHorse then "Mount" else ""
		Prompt.Enabled = MountedHorse == nil and not HorseApproachController.IsActive() and Owner ~= nil and Model:GetAttribute(Slot) == nil
			and LayerUtil.CanLocalPlayerSee(Model)
	end
end

local function UpdatePrompts()
	for Horse in HorseConnections do
		UpdatePrompt(Horse)
	end
end

-- The player walks up to the horse first; the server seats them once they are there.
local function OnPromptTriggered(Prompt: ProximityPrompt)
	local Model = Prompt:FindFirstAncestorWhichIsA("Model")
	local Root = Model and Model.PrimaryPart
	if Prompt.Name ~= "MountPrompt" or not Model or not Root or not HorseConnections[Model] or MountedHorse then
		return
	end

	local function Mount()
		local Character = LocalPlayer.Character
		HorseService.Request:Fire("Mount", Model, Character and Character:GetPivot())
	end
	local Speed = (Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	if Model:GetAttribute("RiderUserId") and Speed > HorseConfig.Approach.MovingSpeed then
		Mount()
		return
	end

	local IsOwner = Model:GetAttribute("OwnerUserId") == LocalPlayer.UserId
	local Seat = if IsOwner then HorseConfig.RiderOffset else HorseConfig.PassengerOffset
	if HorseApproachController.Start(Model, Seat, Mount, UpdatePrompts) then
		HorseService.Request:Fire("Approach", Model)
		UpdatePrompts()
	end
end

local function DismountAction(_Name: string, State: Enum.UserInputState, _Input: InputObject?): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		HorseService.Request:Fire("Dismount")
	end

	return Enum.ContextActionResult.Sink
end

local function CancelGaitInput(Gamepad: Enum.UserInputType?)
	local Changed = false
	for Input in ShiftKeys do
		if not Gamepad or Input.UserInputType == Gamepad then
			ShiftKeys[Input] = nil
			Changed = true
		end
	end
	if Gait and (Changed or not Gamepad) and not next(ShiftKeys) then
		HorseGaitController.Cancel(Gait)
	end
end

local function GaitAction(_Name: string, State: Enum.UserInputState, Input: InputObject?): Enum.ContextActionResult
	if not Gait or not Input then
		return Enum.ContextActionResult.Pass
	end

	if State == Enum.UserInputState.Begin then
		if UserInputService:GetFocusedTextBox() or LocalPlayer:GetAttribute("InDialog") then
			return Enum.ContextActionResult.Pass
		end
		ShiftKeys[Input] = true
	elseif State == Enum.UserInputState.End or State == Enum.UserInputState.Cancel then
		if not ShiftKeys[Input] then
			return Enum.ContextActionResult.Pass
		end
		ShiftKeys[Input] = nil
		if State == Enum.UserInputState.Cancel and not next(ShiftKeys) then
			HorseGaitController.Cancel(Gait)
		end
	end
	HorseGaitController.SetHeld(Gait, next(ShiftKeys) ~= nil, os.clock())

	return Enum.ContextActionResult.Sink
end

local function ShowHints(Model: Model?, DriverHorse: Model?)
	if not Model then
		ControlHintsController:Clear("Horse")
		return
	end

	local Movement = ControlBindings.Movement
	local Entries = if DriverHorse then { Movement.Gallop, Movement.Dismount } else { Movement.Dismount }
	ControlHintsController:Set("Horse", Entries, { Priority = 2 })
end

local function SetMountedHorse(Model: Model?, IsDriver: boolean?)
	local DriverHorse = if IsDriver then Model else nil
	if MountedHorse == Model and ControlledHorse == DriverHorse then
		return
	end

	if (MountedHorse == nil) ~= (Model == nil) then
		Knit.GetController("HapticsController"):Play("Mount", { Scale = if Model then 1 else 0.6 })
	end

	HorseMountedAnimationController.Reset(MountedAnimation)
	MountedHorse = Model
	ControlledHorse = DriverHorse
	Grounding = if DriverHorse then HorseGrounding.Create(DriverHorse) else nil
	local Stats = if DriverHorse then HorseConfig.GetTier(DriverHorse:GetAttribute("HorseTier")) else nil
	Gait = if Stats then HorseGaitController.Create(Stats.Speed) else nil
	Avoidance = if DriverHorse then HorseAvoidanceController.Create() else nil
	table.clear(ShiftKeys)
	local Root = DriverHorse and DriverHorse.PrimaryPart
	Steering = if Root then HorseSteeringController.Create(Root.CFrame, Root.AssemblyLinearVelocity) else nil
	ContextActionService:UnbindAction("DismountHorse")
	ContextActionService:UnbindAction("HorseGait")
	DeviceController:UnbindAction("DismountHorse")
	DeviceController:UnbindAction("HorseGait")
	ShowHints(Model, DriverHorse)

	if Model then
		ContextActionService:BindActionAtPriority(
			"DismountHorse", DismountAction, false, Enum.ContextActionPriority.High.Value + 1,
			HorseConfig.DismountKey, Enum.KeyCode.ButtonB
		)
		DeviceController:BindAction("DismountHorse", function(State: Enum.UserInputState)
			DismountAction("DismountHorse", State)
		end, "Dismount", UDim2.fromScale(0.925, 0.9), true)
	end
	if DriverHorse then
		ContextActionService:BindActionAtPriority("HorseGait", GaitAction, false,
			Enum.ContextActionPriority.High.Value + 2, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonA)
		DeviceController:BindAction("HorseGait", function(State: Enum.UserInputState, Input: InputObject?)
			GaitAction("HorseGait", State, Input)
		end, "Gallop", UDim2.fromScale(0.625, 0.9), true)
	end

	UpdatePrompts()
end

local function TrackHorse(Instance: Instance)
	if not Instance:IsA("Model") or HorseConnections[Instance] then
		return
	end

	local Model = Instance
	local function Update()
		local IsDriver = Model:GetAttribute("RiderUserId") == LocalPlayer.UserId
		if IsDriver or Model:GetAttribute("PassengerUserId") == LocalPlayer.UserId then
			SetMountedHorse(Model, IsDriver)
		elseif MountedHorse == Model then
			SetMountedHorse(nil)
		end
		UpdatePrompt(Model)
	end

	local Connections = {
		Model:GetAttributeChangedSignal("OwnerUserId"):Connect(Update),
		Model:GetAttributeChangedSignal("RiderUserId"):Connect(Update),
		Model:GetAttributeChangedSignal("PassengerUserId"):Connect(Update),
		Model:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(Update),
		Model:GetPropertyChangedSignal("PrimaryPart"):Connect(Update),
	}
	HorseConnections[Model] = Connections
	local Prompt = Model.PrimaryPart and Model.PrimaryPart:FindFirstChild("MountPrompt") :: ProximityPrompt?
	if Prompt then
		table.insert(Connections, Prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
			UpdatePrompt(Model)
		end))
	end
	Update()
end

-- Pulling back reins the horse in and then backs it up, instead of turning it around.
-- Returns the steering direction and how hard the reins are pulled.
local function ApplyReins(Root: BasePart, Direction: Vector3): (Vector3, number)
	local Pull = HorseReinController.GetPull()
	if Pull <= 0 then
		return Direction, 0
	end

	if Gait then
		HorseGaitController.Cancel(Gait)
		table.clear(ShiftKeys)
	end
	local Heading = if Steering then Steering.Heading else HorseGrounding.HorizontalDirection(Root.CFrame.LookVector)

	return HorseReinController.GetDirection(Heading, if Steering then Steering.Speed else 0), Pull
end

local function Simulate(DeltaTime: number)
	local Model = ControlledHorse
	local Character = LocalPlayer.Character
	local Mounting = HorseMountedAnimationController.Update(MountedAnimation, Character, MountedHorse)

	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Model and Model.PrimaryPart
	if not Model or not Root or not Humanoid then
		return
	end

	local Velocity = Root:FindFirstChild("MountVelocity") :: LinearVelocity?
	local Stats = HorseConfig.GetTier(Model:GetAttribute("HorseTier"))
	if not Velocity or not Stats then
		return
	end

	local Direction = Humanoid.MoveDirection * Vector3.new(1, 0, 1)
	if Mounting or UserInputService:GetFocusedTextBox() or LocalPlayer:GetAttribute("InDialog") then
		Direction = Vector3.zero
		if Gait then
			HorseGaitController.Cancel(Gait)
			table.clear(ShiftKeys)
		end
	end
	if Direction.Magnitude > 1 then
		Direction = Direction.Unit
	end
	if Direction.Magnitude < 0.01 and Gait and HorseGaitController.IsUrging(Gait, os.clock()) then
		Direction = if Steering then Steering.Heading else HorseGrounding.HorizontalDirection(Root.CFrame.LookVector)
	end
	local Reverse = 0
	if not Mounting then
		Direction, Reverse = ApplyReins(Root, Direction)
	end

	-- Ground support is raycast-driven; gravity remains free while airborne.
	Velocity.Enabled = true
	if not Grounding then
		Grounding = HorseGrounding.Create(Model)
	end
	if Grounding then
		if not Steering then
			Steering = HorseSteeringController.Create(Root.CFrame, Root.AssemblyLinearVelocity)
		end
		local SpeedMultiplier = if Gait then HorseGaitController.Update(Gait, DeltaTime, os.clock(), Direction.Magnitude > 0.01)
			else HorseConfig.Gaits.TrotSpeed / Stats.Speed
		local AvoidanceMultiplier = 1
		-- Avoidance looks ahead of the horse, which is the wrong way while backing up.
		if Avoidance and Reverse <= 0 then
			Direction, AvoidanceMultiplier = HorseAvoidanceController.Update(Avoidance, Grounding, Direction,
				math.max(Steering.Speed, Stats.Speed * SpeedMultiplier), DeltaTime)
		end
		local Movement = HorseSteeringController.Update(Steering, Root.CFrame, Root.AssemblyLinearVelocity,
			Direction, Stats, DeltaTime, Grounding.Grounded, Root.AssemblyAngularVelocity, SpeedMultiplier * AvoidanceMultiplier,
			Reverse)
		local Travel = HorseGrounding.ConstrainMovement(Grounding, Movement, DeltaTime)
		Velocity.PlaneVelocity = Vector2.new(Travel.X, Travel.Z)
		Grounding.Heading = Steering.Heading
		HorseGrounding.Update(Grounding, DeltaTime, nil, nil, Steering.Bank)
	else
		Velocity.PlaneVelocity = Vector2.zero
	end
end

function HorseController.KnitInit()
	DeviceController = Knit.GetController("DeviceController")
	ControlHintsController = Knit.GetController("ControlHintsController")
end

function HorseController.KnitStart()
	HorseService = Knit.GetService("HorseService")
	DeviceController:RegisterAction("DismountHorse", "Dismount", UDim2.fromScale(0.925, 0.9))
	DeviceController:RegisterAction("HorseGait", "Gallop", UDim2.fromScale(0.625, 0.9))
	HorseReinController.Start()

	CollectionService:GetInstanceAddedSignal(HorseConfig.Tag):Connect(TrackHorse)
	CollectionService:GetInstanceRemovedSignal(HorseConfig.Tag):Connect(function(Instance: Instance)
		if not Instance:IsA("Model") then
			return
		end

		-- Streaming can remove a tag without destroying the instance.
		local Connections = HorseConnections[Instance]
		if Connections then
			for _, Connection in Connections do
				Connection:Disconnect()
			end
			HorseConnections[Instance] = nil
		end

		if MountedHorse == Instance then
			SetMountedHorse(nil)
		end
	end)
	for _, Model in CollectionService:GetTagged(HorseConfig.Tag) do
		TrackHorse(Model)
	end

	ProximityPromptService.PromptTriggered:Connect(OnPromptTriggered)
	LocalPlayer.CharacterRemoving:Connect(function()
		HorseApproachController.Cancel()
		SetMountedHorse(nil)
	end)
	LocalPlayer:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(UpdatePrompts)
	UserInputService.WindowFocusReleased:Connect(CancelGaitInput)
	UserInputService.GamepadDisconnected:Connect(CancelGaitInput)
	UserInputService.TextBoxFocused:Connect(function()
		CancelGaitInput()
	end)
	RunService.PreSimulation:Connect(Simulate)
	RunService.PostSimulation:Connect(function()
		if Grounding and Grounding.Root:IsDescendantOf(workspace) then
			-- Resolve contacts after integration, before the mounted pose is rendered.
			HorseGrounding.Update(Grounding, 0)
		end
	end)
end

return HorseController
