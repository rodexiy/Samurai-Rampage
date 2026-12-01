local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local OceanSwimController = Knit.CreateController({ Name = "OceanSwimController" })
local Player = Players.LocalPlayer
local HORIZONTAL = Vector3.new(1, 0, 1)
local PHYSICS = Enum.HumanoidStateType.Physics
local SWIM_SPEED_SCALE = 0.875
local SWIM_DEPTH = 0.55
local SWIM_JUMP_SPEED_SCALE = 1.4
local OCEAN_JUMP_HEIGHT_LIMIT = 10
local JUMP_COOLDOWN = 0.65
local ENTRY_DEPTH = 1
local ENTRY_CONFIRMATION_TIME = 0.5

local IncompatibleAttributes = {
	"Ragdoll", "RagdollRecoveryId", "Died", "InHorse", "Carried", "CameraCutscene", "RealmTeleporting",
}
local Unbind: (() -> ())?

local function CanSwim(Character: Model, Humanoid: Humanoid, Root: BasePart): boolean
	if Root.Anchored or Humanoid.Health <= 0 or Humanoid.SeatPart or Humanoid.PlatformStand then
		return false
	end
	for _, Attribute in IncompatibleAttributes do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end
	return true
end

local function GetSwimJumpSpeed(Humanoid: Humanoid): number
	local Speed = if Humanoid.UseJumpPower then Humanoid.JumpPower
		else math.sqrt(2 * workspace.Gravity * Humanoid.JumpHeight)
	return Speed * SWIM_JUMP_SPEED_SCALE
end

local function LoadTrack(Animator: Animator, Name: string): AnimationTrack?
	local Preset = ReplicatedStorage.Assets.Presets.Default
	local Animation = Preset:FindFirstChild(Name)
	if not Animation or not Animation:IsA("Animation") then
		return nil
	end
	local Track = Animator:LoadAnimation(Animation)
	Track.Priority = Enum.AnimationPriority.Movement
	Track.Looped = true
	return Track
end

local function CatchSurface(Root: BasePart, Surface: number, Params: RaycastParams)
	local Motion = Root.AssemblyLinearVelocity
	if Motion.Y < 0 then
		Root.AssemblyLinearVelocity = Motion * HORIZONTAL
	end

	local Rise = Surface - SWIM_DEPTH - Root.Position.Y
	if Rise > 0.15 and not workspace:Raycast(Root.Position, Vector3.yAxis * (Rise + Root.Size.Y), Params) then
		Root.CFrame += Vector3.yAxis * Rise
	end
end

local function BindCharacter(Character: Model)
	local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
	local Root = Character.PrimaryPart
	if Player.Character ~= Character then
		return
	end
	if not Root then
		local RootChanged: RBXScriptConnection
		RootChanged = Character:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
			if Character.PrimaryPart then
				RootChanged:Disconnect()
				BindCharacter(Character)
			end
		end)
		return
	end

	if Unbind then
		Unbind()
	end
	local Connections: { RBXScriptConnection } = {}
	local Step: RBXScriptConnection?
	local JumpInput: RBXScriptConnection?
	local TracksLoaded = false
	local IdleTrack: AnimationTrack?
	local MoveTrack: AnimationTrack?
	local CurrentTrack: AnimationTrack?
	local Attachment: Attachment?
	local PredictUntil = 0
	local Params = RaycastParams.new()
	Params.RespectCanCollide = true
	local Entities = workspace:FindFirstChild("Entity")
	Params.FilterDescendantsInstances = if Entities then { Character, Entities } else { Character }
	local ExitParams = RaycastParams.new()
	ExitParams.RespectCanCollide = true
	ExitParams.IgnoreWater = true
	ExitParams.FilterDescendantsInstances = Params.FilterDescendantsInstances

	local function Stop()
		if not Step or not JumpInput or not Attachment then
			return
		end
		Step:Disconnect()
		JumpInput:Disconnect()
		Attachment:Destroy()
		Step, JumpInput, Attachment = nil, nil, nil
		PredictUntil = 0
		if CurrentTrack then
			CurrentTrack:Stop(0.15)
			CurrentTrack = nil
		end
		if Humanoid:GetState() == PHYSICS and CanSwim(Character, Humanoid, Root) then
			Humanoid.Jump = false
			Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end

	local function Start(EntrySurface: number?)
		local Surface = EntrySurface or Water.GetWaveSurfaceY(Root.Position, math.huge, nil)
		if Surface then
			CatchSurface(Root, Surface, ExitParams)
		end
		local Mount = Instance.new("Attachment")
		Mount.Name = "OceanSwimAttachment"
		Mount.Parent = Root
		Attachment = Mount

		local Velocity = Instance.new("LinearVelocity")
		Velocity.Name = "OceanSwimVelocity"
		Velocity.Attachment0 = Mount
		Velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		Velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		Velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		Velocity.ForceLimitsEnabled = true
		Velocity.Parent = Mount

		local Facing = Instance.new("AlignOrientation")
		Facing.Mode = Enum.OrientationAlignmentMode.OneAttachment
		Facing.Attachment0 = Mount
		Facing.CFrame = Root.CFrame.Rotation
		Facing.MaxTorque = math.huge
		Facing.Responsiveness = 12
		Facing.Parent = Mount

		local JumpRequested = false
		local NextJump = 0
		local Jumping = false
		JumpInput = UserInputService.JumpRequest:Connect(function()
			JumpRequested = true
		end)
		Humanoid:ChangeState(PHYSICS)
		Step = RunService.PreSimulation:Connect(function(DeltaTime: number)
			local Now = os.clock()
			if PredictUntil > 0 and Now >= PredictUntil and not Character:GetAttribute("OceanSwimming") then
				Stop()
				return
			end
			if Humanoid:GetState() ~= PHYSICS then
				Humanoid:ChangeState(PHYSICS)
			end
			local SurfaceY = Water.GetWaveSurfaceY(Root.Position, math.huge, nil)
			if not SurfaceY then
				return
			end
			local Position = Root.Position
			local Motion = Root.AssemblyLinearVelocity
			if Jumping and Motion.Y <= 0 and Position.Y + Motion.Y * DeltaTime <= SurfaceY + 0.25 then
				Jumping = false
				CatchSurface(Root, SurfaceY, ExitParams)
				Position = Root.Position
				Motion = Root.AssemblyLinearVelocity
			end
			if not Jumping and (JumpRequested or Humanoid.Jump) and Now >= NextJump and Position.Y >= SurfaceY - 1.5
				and Humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping) then
				local Lift = math.min(GetSwimJumpSpeed(Humanoid), math.sqrt(2 * workspace.Gravity * OCEAN_JUMP_HEIGHT_LIMIT))
				if Lift > 0 then
					Root.AssemblyLinearVelocity = Motion * HORIZONTAL + Vector3.yAxis * Lift
					NextJump = Now + JUMP_COOLDOWN
					Jumping = true
				end
			end
			JumpRequested = false

			local Move = Humanoid:GetMoveVelocity() * HORIZONTAL * SWIM_SPEED_SCALE
			local Force = Root.AssemblyMass * workspace.Gravity
			Velocity.MaxAxesForce = Vector3.new(Force * 0.9, if Jumping then 0 else Force * 4, Force * 0.9)
			Velocity.VectorVelocity = Move + Vector3.yAxis * math.clamp((SurfaceY - SWIM_DEPTH - Position.Y) * 7, -14, 32)
			if Move.Magnitude > 0.1 then
				Facing.CFrame = CFrame.lookAlong(Vector3.zero, Move.Unit)
			end

			if not TracksLoaded then
				local Animator = Humanoid:FindFirstChildWhichIsA("Animator")
				if Animator then
					IdleTrack = LoadTrack(Animator, "swimidle")
					MoveTrack = LoadTrack(Animator, "swim")
					TracksLoaded = true
				end
			end
			local Speed = (Motion * HORIZONTAL).Magnitude
			local TargetTrack = if Speed > 1 and MoveTrack then MoveTrack else IdleTrack
			if TargetTrack ~= CurrentTrack then
				if CurrentTrack then
					CurrentTrack:Stop(0.2)
				end
				CurrentTrack = TargetTrack
				if CurrentTrack then
					CurrentTrack:Play(0.2)
				end
			end
			if MoveTrack and CurrentTrack == MoveTrack then
				MoveTrack:AdjustSpeed(math.clamp(Speed / 10, 0.65, 1.6))
			end
		end)
	end

	local function Refresh()
		if Character:GetAttribute("OceanSwimming") and CanSwim(Character, Humanoid, Root) then
			PredictUntil = 0
			if not Step then
				Start()
			end
		elseif os.clock() >= PredictUntil or not CanSwim(Character, Humanoid, Root) then
			Stop()
		end
	end

	local function CheckEntry(DeltaTime: number)
		if Step or DeltaTime <= 0 then
			return
		end
		local Motion = Root.AssemblyLinearVelocity
		local State = Humanoid:GetState()
		if Motion.Y >= -2 or (State ~= Enum.HumanoidStateType.Freefall and State ~= Enum.HumanoidStateType.Jumping)
			or not CanSwim(Character, Humanoid, Root) then
			return
		end

		local Position = Root.Position
		local Travel = Motion * DeltaTime - Vector3.yAxis * (workspace.Gravity * DeltaTime * DeltaTime * 0.5)
		local Hit = workspace:Raycast(Position + Vector3.yAxis * 0.5, Travel - Vector3.yAxis, Params)
		if Hit and Hit.Material == Enum.Material.Water then
			-- Enter Terrain water just far enough for the Humanoid to take over.
			local EntryY = Hit.Position.Y - SWIM_DEPTH
			local FallSpeed = math.min(-2, (EntryY - Position.Y) / DeltaTime)
			Root.AssemblyLinearVelocity = Motion * HORIZONTAL + Vector3.yAxis * math.max(Motion.Y, FallSpeed)
			return
		end

		local NextPosition = Position + Travel
		if Hit and Hit.Position.Y >= NextPosition.Y then
			NextPosition = Hit.Position
		end
		local LegHeight = if Humanoid.RigType == Enum.HumanoidRigType.R6 then Root.Size.Y else 0
		local GroundDepth = Root.Size.Y * 0.5 + Humanoid.HipHeight + LegHeight + 0.35
		local Surface = Water.GetWaveContactY(NextPosition, Params, ENTRY_DEPTH, GroundDepth)
		if Surface then
			PredictUntil = os.clock() + ENTRY_CONFIRMATION_TIME
			Start(Surface)
		end
	end

	local function BoostTerrainJump(Previous: Enum.HumanoidStateType, Current: Enum.HumanoidStateType)
		if Previous ~= Enum.HumanoidStateType.Swimming or Current ~= Enum.HumanoidStateType.Jumping then
			return
		end

		-- Let the Humanoid apply its native jump before increasing the upward speed.
		RunService.PostSimulation:Once(function()
			if Player.Character ~= Character or Humanoid:GetState() ~= Enum.HumanoidStateType.Jumping
				or not CanSwim(Character, Humanoid, Root) then
				return
			end

			local Motion = Root.AssemblyLinearVelocity
			local Lift = GetSwimJumpSpeed(Humanoid)
			if Motion.Y > 0 and Motion.Y < Lift then
				Root.AssemblyLinearVelocity = Motion * HORIZONTAL + Vector3.yAxis * Lift
			end
		end)
	end

	table.insert(Connections, RunService.PreSimulation:Connect(CheckEntry))
	table.insert(Connections, Humanoid.StateChanged:Connect(BoostTerrainJump))
	for _, Attribute in IncompatibleAttributes do
		table.insert(Connections, Character:GetAttributeChangedSignal(Attribute):Connect(Refresh))
	end
	table.insert(Connections, Character:GetAttributeChangedSignal("OceanSwimming"):Connect(Refresh))
	table.insert(Connections, Humanoid:GetPropertyChangedSignal("SeatPart"):Connect(Refresh))
	table.insert(Connections, Humanoid:GetPropertyChangedSignal("PlatformStand"):Connect(Refresh))
	table.insert(Connections, Humanoid.Died:Connect(Stop))
	table.insert(Connections, Root:GetPropertyChangedSignal("Anchored"):Connect(Refresh))
	table.insert(Connections, Root.Destroying:Connect(Stop))
	Unbind = function()
		Stop()
		for _, Connection in Connections do
			Connection:Disconnect()
		end
		if IdleTrack then
			IdleTrack:Destroy()
		end
		if MoveTrack then
			MoveTrack:Destroy()
		end
	end
	Refresh()
end

function OceanSwimController.KnitStart()
	Player.CharacterAdded:Connect(BindCharacter)
	Player.CharacterRemoving:Connect(function()
		if Unbind then
			Unbind()
			Unbind = nil
		end
	end)
	if Player.Character then
		task.spawn(BindCharacter, Player.Character)
	end
end

return OceanSwimController
