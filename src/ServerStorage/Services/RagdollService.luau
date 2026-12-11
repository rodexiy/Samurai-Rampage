local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.RagdollConfig)
local RagdollRig = require(ServerStorage.Services.Services.RagdollRig)

local RagdollService = Knit.CreateService({
	Name = "RagdollService",
	Client = {
		ApplyRagdollImpulse = Knit.CreateSignal(),
		PrepareRecovery = Knit.CreateSignal(),
		RecoveryReady = Knit.CreateSignal(),
	},
})

local PendingRecovery: { [Model]: number } = {}
local RecoveryTimers: { [Model]: thread } = {}
local RecoveryConnection: RBXScriptConnection?
local WaterService
type Handoff = { Id: number, Player: Player?, SentAt: number? }
local Handoffs: { [Model]: Handoff } = {}
local NextRagdollId = 0

local function StopMonitoringIfIdle()
	if next(PendingRecovery) == nil and next(Handoffs) == nil and RecoveryConnection then
		RecoveryConnection:Disconnect()
		RecoveryConnection = nil
	end
end

local function SetCharacterOwner(Character: Model, Owner: Player?)
	local Assemblies: { [BasePart]: boolean } = {}
	for _, Part: BasePart in Character:QueryDescendants("BasePart") do
		local Root = Part.AssemblyRootPart or Part
		if not Assemblies[Root] and Root:CanSetNetworkOwnership() then
			Assemblies[Root] = true
			if Root:GetNetworkOwner() ~= Owner or Root:GetNetworkOwnershipAuto() then
				Root:SetNetworkOwner(Owner)
			end
		end
	end
end

local function HasRecoveryOwner(Character: Model, Player: Player): boolean
	local Root = Character.PrimaryPart
	return Root ~= nil and Root:CanSetNetworkOwnership() and Root:GetNetworkOwner() == Player
end

local function ClearVelocity(Character: Model)
	for _, Part: BasePart in Character:QueryDescendants("BasePart") do
		Part.AssemblyLinearVelocity = Vector3.zero
		Part.AssemblyAngularVelocity = Vector3.zero
	end
end

local function CancelTimer(Character: Model)
	local Timer = RecoveryTimers[Character]
	if Timer then
		task.cancel(Timer)
		RecoveryTimers[Character] = nil
	end
end

local function CanRecover(Character: Model): boolean
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")

	return Character:IsDescendantOf(workspace)
		and Character:GetAttribute("Ragdoll") == true
		and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Carried")
		and not Character:GetAttribute("Died")
		and Humanoid ~= nil
		and Humanoid.Health > 0
		and Character.PrimaryPart ~= nil
end

local function FinishRecovery(Character: Model, State: Handoff)
	if Handoffs[Character] ~= State or not CanRecover(Character) then
		return
	end

	Handoffs[Character] = nil
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid") :: Humanoid
	Humanoid.AutoRotate = true
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, Character:GetAttribute("IsAI") ~= true)
	Character:SetAttribute("Ragdoll", false)
	Character:SetAttribute("RagdollRecoveryId", nil)
	if not State.Player then
		ClearVelocity(Character)
		Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	StopMonitoringIfIdle()
end

local function BeginRecovery(Character: Model)
	local Player = Players:GetPlayerFromCharacter(Character)
	local Owner = if Player and HasRecoveryOwner(Character, Player) then Player else nil

	NextRagdollId += 1
	Handoffs[Character] = { Id = NextRagdollId, Player = Player }
	Character:SetAttribute("RagdollImpulseId", nil)
	Character:SetAttribute("RagdollRecoveryId", NextRagdollId)
	RagdollRig.Restore(Character)
	SetCharacterOwner(Character, Owner)
	if not Owner then
		ClearVelocity(Character)
	end
end

local function StepRecovery(DeltaTime: number)
	-- Process handoffs first so newly rebuilt rigs always get a full physics step.
	for Character, State in Handoffs do
		if not CanRecover(Character) or (State.Player and State.Player.Character ~= Character) then
			Handoffs[Character] = nil
			Character:SetAttribute("RagdollRecoveryId", nil)
			if Character:IsDescendantOf(workspace) and Character:GetAttribute("Ragdoll") then
				RagdollService:Ragdoll(Character, 0)
			end
		elseif not State.Player then
			FinishRecovery(Character, State)
		elseif not State.SentAt then
			-- Return simulation ownership while the character is still held in Physics.
			SetCharacterOwner(Character, State.Player)
			State.SentAt = os.clock()
			RagdollService.Client.PrepareRecovery:Fire(State.Player, Character, State.Id)
		elseif os.clock() - State.SentAt >= Config.RecoverySyncTimeout then
			-- Recover even if the client never confirms or another system claimed ownership.
			if not HasRecoveryOwner(Character, State.Player) then
				SetCharacterOwner(Character, State.Player)
			end
			FinishRecovery(Character, State)
		end
	end

	for Character, StableTime in PendingRecovery do
		if not CanRecover(Character) then
			PendingRecovery[Character] = nil
			continue
		end

		local Root = Character.PrimaryPart :: BasePart
		local Velocity = Root.AssemblyLinearVelocity
		if WaterService:IsFloating(Character) then
			Velocity = Vector3.new(Velocity.X, 0, Velocity.Z)
		end
		if Velocity.Magnitude > Config.RecoveryMaxSpeed
			or Root.AssemblyAngularVelocity.Magnitude > Config.RecoveryMaxAngularSpeed then
			PendingRecovery[Character] = 0
			continue
		end

		StableTime += DeltaTime
		if StableTime >= Config.RecoveryStableTime then
			PendingRecovery[Character] = nil
			BeginRecovery(Character)
		else
			PendingRecovery[Character] = StableTime
		end
	end

	StopMonitoringIfIdle()
end

local function GetRagdollBody(Character: Model): BasePart?
	local Torso = Character:FindFirstChild("Torso")
	return if Torso and Torso:IsA("BasePart") then Torso else Character.PrimaryPart
end

function RagdollService:ApplyRagdollImpulse(Character: Model, Impulse: Vector3)
	local Body = GetRagdollBody(Character)
	if not Body or not Character:IsDescendantOf(workspace) or not Character:GetAttribute("Ragdoll")
		or Character:GetAttribute("RagdollRecoveryId") or Character:GetAttribute("Carried") then
		return
	end

	local Player = Players:GetPlayerFromCharacter(Character)
	if Player and HasRecoveryOwner(Character, Player) then
		NextRagdollId += 1
		Character:SetAttribute("RagdollImpulseId", NextRagdollId)
		self.Client.ApplyRagdollImpulse:Fire(Player, Character, NextRagdollId, Impulse)
	else
		Body:ApplyImpulse(Impulse)
	end
end

function RagdollService:Ragdoll(Character: Model, Impulse: number?, Direction: Vector3?, ImpulseDuration: number?)
	if Character:GetAttribute("RoninCanSurrender") or Character:GetAttribute("RoninYielding") then
		return
	end

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Character.PrimaryPart
	if not Humanoid or not Root or not Character:IsDescendantOf(workspace) then
		return
	end

	CancelTimer(Character)
	PendingRecovery[Character] = nil
	Handoffs[Character] = nil
	StopMonitoringIfIdle()

	local Carried = Character:GetAttribute("Carried")
	local Owner = if Humanoid.Health > 0 and not Character:GetAttribute("Died")
		then Players:GetPlayerFromCharacter(Character) else nil
	if Impulse == 0 then
		Character:SetAttribute("RagdollImpulseId", nil)
	end

	local NewRig = RagdollRig.Enable(Character, Humanoid, Root)
	if NewRig then
		local Animator = Humanoid:FindFirstChildWhichIsA("Animator")
		if Animator then
			for _, Track in Animator:GetPlayingAnimationTracks() do
				Track:Stop(0)
			end
		end

		Humanoid.AutoRotate = false
	end
	if not Carried then
		-- Keep the player simulating the same character through the impact and recovery.
		SetCharacterOwner(Character, Owner)
	end
	Character:SetAttribute("Ragdoll", true)
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	Character:SetAttribute("RagdollRecoveryId", nil)

	if NewRig and not Carried then
		local PlayerOwnsRig = Owner and HasRecoveryOwner(Character, Owner)
		if not PlayerOwnsRig then
			Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			RunService.PreSimulation:Once(function()
				if Character:IsDescendantOf(workspace) and Character:GetAttribute("Ragdoll")
					and not Character:GetAttribute("RagdollRecoveryId")
					and Humanoid.Health > 0 and Root:CanSetNetworkOwnership() and not Root:GetNetworkOwner()
					and Humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
					Humanoid:ChangeState(Enum.HumanoidStateType.Physics)
				end
			end)
		end

		if Impulse ~= 0 then
			local Body = GetRagdollBody(Character) or Root
			self:ApplyRagdollImpulse(Character, (Direction or -Body.CFrame.LookVector) * (Impulse or Config.FallImpulse))
		end
	end

	if ImpulseDuration then
		RecoveryTimers[Character] = task.delay(ImpulseDuration, function()
			RecoveryTimers[Character] = nil
			self:Unragdoll(Character)
		end)
	end
end

function RagdollService:Unragdoll(Character: Model)
	CancelTimer(Character)
	if Handoffs[Character] or not CanRecover(Character) then
		return
	end

	PendingRecovery[Character] = PendingRecovery[Character] or 0
	if not RecoveryConnection then
		RecoveryConnection = RunService.PostSimulation:Connect(StepRecovery)
	end
end

function RagdollService.KnitInit()
	WaterService = Knit.GetService("WaterService")
end

function RagdollService.KnitStart()
	RagdollRig.ConfigureCollision()
	RagdollService.Client.RecoveryReady:Connect(function(Player: Player, Character: Model, Id: number)
		if typeof(Character) ~= "Instance" or not Character:IsA("Model") or Player.Character ~= Character then
			return
		end

		local State = Handoffs[Character]
		if State and State.Player == Player and State.Id == Id and State.SentAt and HasRecoveryOwner(Character, Player) then
			FinishRecovery(Character, State)
		end
	end)
end

return RagdollService
