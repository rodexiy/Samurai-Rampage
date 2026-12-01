local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.RagdollConfig)
local Stances = require(ReplicatedStorage.Shared.Index.Stances)
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local Player = Players.LocalPlayer
local RagdollController = Knit.CreateController({ Name = "RagdollController" })
local RagdollService

local Connections: { RBXScriptConnection } = {}
local RecoveryConnection: RBXScriptConnection?
local ImpulseConnection: RBXScriptConnection?

local function StopTrack(Track: AnimationTrack)
	Track:Stop(0)
end

local function IsRigRestored(Character: Model): boolean
	local Root = Character.PrimaryPart
	local AssemblyRoot = Root and Root.AssemblyRootPart
	if not AssemblyRoot or AssemblyRoot.Anchored then
		return false
	end

	local Stance = Stances[Character:GetAttribute("Stance")]
	local HasLeftArmRagdoll = Stance and Stance.LeftArmRagdoll
	local LeftArmAssembly: BasePart?
	if HasLeftArmRagdoll then
		local LeftArm = Character:FindFirstChild("Left Arm")
		if LeftArm and LeftArm:IsA("BasePart") then
			LeftArmAssembly = LeftArm.AssemblyRootPart
		end
	end

	local HasBodyMotor = false
	for _, Motor: Motor6D in Character:QueryDescendants("Motor6D") do
		local Part0, Part1 = Motor.Part0, Motor.Part1
		if not Part0 or not Part1 or Part0.Parent ~= Character or Part1.Parent ~= Character then
			continue
		end
		if Motor.Name == "Left Shoulder" and HasLeftArmRagdoll then
			continue
		end

		local MotorAssembly = Part0.AssemblyRootPart
		if not Motor.Enabled or not MotorAssembly or MotorAssembly.Anchored or Part1.AssemblyRootPart ~= MotorAssembly then
			return false
		end
		if MotorAssembly == AssemblyRoot then
			HasBodyMotor = true
		elseif MotorAssembly ~= LeftArmAssembly then
			return false
		end
	end

	for _, Object in Character:QueryDescendants("BallSocketConstraint, NoCollisionConstraint, BasePart") do
		if Object:GetAttribute("__Ragdoll") then
			return false
		end
	end
	return HasBodyMotor
end

local function StopRecoveryConfirmation()
	if RecoveryConnection then
		RecoveryConnection:Disconnect()
		RecoveryConnection = nil
	end
end

local function StopImpulse()
	if ImpulseConnection then
		ImpulseConnection:Disconnect()
		ImpulseConnection = nil
	end
end

local function ApplyRagdollImpulse(Character: Model, Id: number, Impulse: Vector3)
	if Character ~= Player.Character then
		return
	end

	StopImpulse()
	local Deadline = os.clock() + Config.RecoverySyncTimeout
	ImpulseConnection = RunService.PostSimulation:Connect(function()
		local ImpulseId = Character:GetAttribute("RagdollImpulseId")
		local RecoveryId = Character:GetAttribute("RagdollRecoveryId")
		if os.clock() >= Deadline or Character:GetAttribute("Carried") or Character:GetAttribute("Died")
			or (ImpulseId and ImpulseId > Id) or (RecoveryId and RecoveryId > Id) then
			StopImpulse()
			return
		end
		if ImpulseId ~= Id or not Character:GetAttribute("Ragdoll") then
			return
		end

		local Torso = Character:FindFirstChild("Torso")
		local Body = if Torso and Torso:IsA("BasePart") then Torso else Character.PrimaryPart
		for _, Socket: BallSocketConstraint in Character:QueryDescendants("BallSocketConstraint") do
			if Body and Socket:GetAttribute("__Ragdoll") and Socket.Attachment0 and Socket.Attachment1 then
				StopImpulse()
				Body:ApplyImpulse(Impulse)
				break
			end
		end
	end)
end

local function UnbindCharacter()
	StopRecoveryConfirmation()
	StopImpulse()
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	table.clear(Connections)
end

local function BindCharacter(Character: Model)
	UnbindCharacter()
	local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
	if Player.Character ~= Character then
		return
	end

	local AnimationConnection: RBXScriptConnection?
	local AnimateScript: LocalScript?
	local AnimateWasEnabled = false
	local GettingUpWasEnabled = true
	local SwimmingWasEnabled = true
	local IsRagdolled = false

	local function UpdateRagdoll()
		if Character:GetAttribute("Ragdoll") or Character:GetAttribute("RagdollRecoveryId") then
			if IsRagdolled then
				return
			end
			IsRagdolled = true
			GettingUpWasEnabled = Humanoid:GetStateEnabled(Enum.HumanoidStateType.GettingUp)
			SwimmingWasEnabled = Humanoid:GetStateEnabled(Enum.HumanoidStateType.Swimming)
			local Animate = Character:FindFirstChild("Animate")
			if Animate and Animate:IsA("LocalScript") then
				AnimateScript = Animate
				AnimateWasEnabled = Animate.Enabled
				Animate.Enabled = false
			end

			local Animator = Humanoid:FindFirstChildWhichIsA("Animator")
			if Animator then
				AnimationConnection = Animator.AnimationPlayed:Connect(StopTrack)
				table.insert(Connections, AnimationConnection)
				for _, Track in Animator:GetPlayingAnimationTracks() do
					StopTrack(Track)
				end
			end

			Humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
			Humanoid.AutoRotate = false
			Humanoid.Jump = false
			Humanoid:Move(Vector3.zero)
			Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		elseif IsRagdolled then
			IsRagdolled = false
			if AnimationConnection then
				AnimationConnection:Disconnect()
				local Index = table.find(Connections, AnimationConnection)
				if Index then
					table.remove(Connections, Index)
				end
				AnimationConnection = nil
			end

			Humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, GettingUpWasEnabled)
			Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, SwimmingWasEnabled)
			if AnimateScript and AnimateScript.Parent then
				AnimateScript.Enabled = AnimateWasEnabled
			end
			AnimateScript = nil
			SetAutoRotate(Character, true)
			Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end

	table.insert(Connections, Character:GetAttributeChangedSignal("Ragdoll"):Connect(UpdateRagdoll))
	table.insert(Connections, Character:GetAttributeChangedSignal("RagdollRecoveryId"):Connect(UpdateRagdoll))
	table.insert(Connections, Humanoid:GetPropertyChangedSignal("AutoRotate"):Connect(function()
		if IsRagdolled and Humanoid.AutoRotate then
			Humanoid.AutoRotate = false
		end
	end))
	UpdateRagdoll()
end

function RagdollController.KnitStart()
	RagdollService = Knit.GetService("RagdollService")
	RagdollService.ApplyRagdollImpulse:Connect(ApplyRagdollImpulse)
	RagdollService.PrepareRecovery:Connect(function(Character: Model, Id: number)
		if Character ~= Player.Character then
			return
		end

		StopRecoveryConfirmation()
		local Deadline = os.clock() + Config.RecoverySyncTimeout
		local SawRecoveryId = false
		RecoveryConnection = RunService.PostSimulation:Connect(function()
			local RecoveryId = Character:GetAttribute("RagdollRecoveryId")
			if os.clock() >= Deadline or (RecoveryId and RecoveryId > Id) or (SawRecoveryId and RecoveryId ~= Id) then
				StopRecoveryConfirmation()
				return
			end
			if RecoveryId ~= Id then
				return
			end

			SawRecoveryId = true
			if Character:GetAttribute("Ragdoll") and IsRigRestored(Character) then
				local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
				if not Humanoid then
					return
				end
				if Humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
					Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
					return
				end

				StopRecoveryConfirmation()
				RagdollService.RecoveryReady:Fire(Character, Id)
			end
		end)
	end)
	Player.CharacterRemoving:Connect(UnbindCharacter)
	Player.CharacterAdded:Connect(BindCharacter)
	if Player.Character then
		BindCharacter(Player.Character)
	end
end

return RagdollController
