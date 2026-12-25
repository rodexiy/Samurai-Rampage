local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local Undead = {}

local Character: Model
local RootPart: BasePart
local Humanoid: Humanoid
local Align: AlignOrientation
local SpawnCFrame: CFrame
local Config = {}
local Actions = {}

local FinderService
local CombatTurnService
local WeaponService
local MovementService
local RenderService

local Target: Model?
local TargetDeathConnection: RBXScriptConnection?

local UpdateWait = 0.5

function Undead:UnbindTarget()
	MovementService:SetNpcRunning(Character, false)

	if TargetDeathConnection then
		TargetDeathConnection:Disconnect()
		TargetDeathConnection = nil
	end

	Target = nil
	UpdateWait = 0.5
	Humanoid:Move(Vector3.zero)
	Align.Enabled = false
end

function Undead:BindTarget(Enemy: Model)
	Target = Enemy
	TargetDeathConnection = Enemy:GetAttributeChangedSignal("Died"):Connect(function()
		if Target == Enemy and Enemy:GetAttribute("Died") then
			self:UnbindTarget()
		end
	end)
	self:LookAtTarget(Enemy:GetPivot().Position)
	Align.Enabled = true
	UpdateWait = 0

	local TargetPlayer = Players:GetPlayerFromCharacter(Enemy)
	if TargetPlayer then
		RenderService:RenderForPlayer(TargetPlayer, "Enemy", "Detect", { Character = Character })
	end
end

function Undead:LookAtTarget(Position: Vector3)
	Character:SetAttribute("MousePosition", Position)
	Align.LookAtPosition = Vector3.new(Position.X, RootPart.Position.Y, Position.Z)
end

function Undead:Attack(Enemy: Model, Distance: number)
	CombatTurnService:Take(Character, Enemy, Config, function()
		if Distance <= Config.AttackDistance then
			local Action = if Enemy:GetAttribute("Downed") then "StrongAttack" else "Attack"
			WeaponService:WeaponInput(Character, Action, { RootCFrame = Character:GetPivot() })
		end
	end)
end

function Undead:ReturnToSpawnIfNeeded(): boolean
	local Position = Character:GetPivot().Position
	if Position.Y >= 0 and (Position - SpawnCFrame.Position).Magnitude <= Config.MaxDistanceFromSpawn then
		return false
	end

	Character:PivotTo(SpawnCFrame)
	RootPart.AssemblyLinearVelocity = Vector3.zero
	RootPart.AssemblyAngularVelocity = Vector3.zero
	self:UnbindTarget()
	Character:SetAttribute("InCombat", false)
	return true
end

function Undead:Run()
	if Character:GetAttribute("Ragdoll") or Character:GetAttribute("Downed") then
		return
	end

	local Enemy = Target
	if Enemy and (Enemy:GetAttribute("Died") or not Enemy:IsDescendantOf(workspace)
		or not FinderService:IsValidTarget(Character, Enemy)
		or (Enemy:GetPivot().Position - RootPart.Position).Magnitude > Config.MaintainDistance) then
		self:UnbindTarget()
		Enemy = nil
	end

	if not Enemy then
		Enemy = FinderService:GetClosestTarget(Character, Config.DetectionDistance)
		if not Enemy then
			Character:SetAttribute("InCombat", false)
			return
		end
		self:BindTarget(Enemy)
	end

	local Position = Enemy:GetPivot().Position
	local Distance = (Position - RootPart.Position).Magnitude
	self:LookAtTarget(Position)
	if Distance > Config.TargetOffset then
		Humanoid:MoveTo(Position)
	else
		Humanoid:Move(Vector3.zero)
	end

	MovementService:RunTowardTarget(Character, Enemy, Config.RunDistance)
	self:Attack(Enemy, Distance)
end

function Undead.Start(_Config: { Lifes: { [string]: any } })
	MovementService = Knit.GetService("MovementService")
	FinderService = Knit.GetService("FinderService")
	CombatTurnService = Knit.GetService("CombatTurnService")
	WeaponService = Knit.GetService("WeaponService")
	RenderService = Knit.GetService("RenderService")

	Character = script.Parent

	Character:SetAttribute("Stunless", true)
	Character:SetAttribute("DefaultWalkSpeed", 10)
	local function Configure()
		local ActionsFolder = ServerStorage.Services.MobActions

		local ActionsList = Config.Actions or {}
		for actionName, instance in Actions do
			if not table.find(ActionsList, actionName) then
				Actions[actionName] = nil
				instance:Destroy()
			end
		end

		for _, action in ActionsList do
			if action ~= "Run" and ActionsFolder:FindFirstChild(action) then
				if script:FindFirstChild(action) then
					continue
				end

				local Clone = ActionsFolder[action]:Clone()
				Clone.Parent = script
				Actions[action] = require(Clone)
			end
		end
	end

	Config = _Config.Lifes[tostring(Character:GetAttribute("Lifes"))]
	Character:GetAttributeChangedSignal("Lifes"):Connect(function()
		Config = _Config.Lifes[tostring(Character:GetAttribute("Lifes"))]
		Configure()
	end)

	Character:SetAttribute("MaxPosture", 30)
	Character:GetAttributeChangedSignal("MaxPosture"):Connect(function()
		Character:SetAttribute("MaxPosture", 30)
	end)

	Configure()

	Character:SetAttribute("WeaponEquipped", true)
	Character:SetAttribute("AnimationPreset", "Undead")

	RootPart = Character.PrimaryPart
	Humanoid = Character:FindFirstChildWhichIsA("Humanoid")

	Align = RootPart:FindFirstChildWhichIsA("AlignOrientation", true)

	Character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		-- Back on its feet with nobody to fight, it must not keep staring at where the last one was.
		Align.Enabled = not Character:GetAttribute("Ragdoll") and Target ~= nil
	end)

	SpawnCFrame = Character:GetPivot()
	Character:SetAttribute("SpawnCFrame", SpawnCFrame)

	Character:GetAttributeChangedSignal("ComboDebounce"):Connect(function()
		Character:SetAttribute("ComboCounter", 0)
		Character:SetAttribute("ComboDebounce", false)
	end)

	local Elapsed = UpdateWait
	local Simulation = RunService.PostSimulation:Connect(function(DeltaTime: number)
		if not Character.Parent or Character:GetAttribute("Died") then
			return
		end

		Elapsed += DeltaTime
		if Elapsed < UpdateWait then
			return
		end
		Elapsed = 0
		if not Undead:ReturnToSpawnIfNeeded() and script:GetAttribute("Enabled") then
			Undead:Run()
		end
	end)
	Character.Destroying:Once(function()
		Simulation:Disconnect()
		if TargetDeathConnection then
			TargetDeathConnection:Disconnect()
		end
	end)
	script:GetAttributeChangedSignal("Enabled"):Connect(function()
		if script:GetAttribute("Enabled") then
			Elapsed = UpdateWait
		else
			Undead:UnbindTarget()
		end
	end)
end

return Undead
