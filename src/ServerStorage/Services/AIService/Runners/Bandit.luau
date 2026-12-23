local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bandit = {}

local Knit = require(ReplicatedStorage.Packages.Knit)

local Character: Model
local Humanoid: Humanoid
local RootPart: BasePart
local Align: AlignOrientation
local Config = {}
local Actions = {}

local CombatAnimations

local FinderService
local ThreatService
local WeaponService
local MovementService
local PostureService
local AnimationService
local HitboxService
local RenderService
local SkillService
local EnemyReactionService
local DashSlashService
local NpcPathService
local AssignedTarget: ObjectValue?
local LastChasePosition: Vector3?
local NextPathCheck = 0
local ChasePoints: { Vector3 }? = nil
local PathPending = false


local TimeOffset = math.random(1, 10000)

local Target: Model? = nil
local BindedTarget: Model? = nil
local TargetConnections = {}

local UpdateWait = 0.5
local NextMeleeParry = 0

local function GetAssignedTarget(): Model?
	local Candidate = AssignedTarget and AssignedTarget.Value
	if Candidate and Candidate:IsA("Model") and Candidate.PrimaryPart and Candidate:IsDescendantOf(workspace)
		and not Candidate:GetAttribute("Died") and not Candidate:GetAttribute("Downed")
		and FinderService:IsValidTarget(Character, Candidate) then
		return Candidate
	end
	return nil
end

local function MoveToAssignedTarget(Enemy: Model)
	local Position = RootPart.Position
	local Goal = Enemy:GetPivot().Position
	if (Goal - Position).Magnitude <= Config.AttackDistance - 1 then
		ChasePoints = nil
		Humanoid:Move(Vector3.zero)
		return
	end

	local Now = os.clock()
	if Now >= NextPathCheck and not PathPending then
		local Stuck = LastChasePosition and (Position - LastChasePosition).Magnitude < 3
		LastChasePosition = Position
		NextPathCheck = Now + 1.5
		if Stuck then
			PathPending = true
			task.spawn(function()
				local Points = NpcPathService:GetDetour(Position, Goal)
				PathPending = false
				if GetAssignedTarget() == Enemy and (Enemy:GetPivot().Position - Goal).Magnitude <= 35 then
					ChasePoints = Points
				end
			end)
		end
	end

	while ChasePoints and ChasePoints[1] and (Position - ChasePoints[1]).Magnitude < 4 do
		table.remove(ChasePoints, 1)
	end
	Humanoid:MoveTo((ChasePoints and ChasePoints[1]) or Goal)
end

local function TryDodge()
	if not table.find(Config.Actions or {}, "Roll") or math.random(0, 100) >= (Config.RollChance or 0) then
		return
	end

	local Side = if math.random(1, 2) == 1 then "Left" else "Right"
	EnemyReactionService:Dodge(Character, if math.random(1, 2) == 1 then Side else "Backward")
end

function Bandit:UnbindTarget(KeepMovement: boolean?)
	if not KeepMovement then
		MovementService:SetNpcRunning(Character, false)
	end

	for _, Connection in TargetConnections do
		Connection:Disconnect()
		TargetConnections[_] = nil
	end

	UpdateWait = 0.5
	if not Target and not KeepMovement then
		if AssignedTarget then
			Humanoid:Move(Vector3.zero)
		else
			Character:MoveTo(RootPart.CFrame.Position)
		end
	end
	Align.Enabled = false
	BindedTarget = nil
end

function Bandit:BindTarget()
	if Target and Target == BindedTarget then
		return
	end
	self:UnbindTarget()

	local BoundTarget = Target
	BindedTarget = BoundTarget

	table.insert(
		TargetConnections,
		BoundTarget:GetAttributeChangedSignal("Attack"):Connect(function()
			if BoundTarget:GetAttribute("Attack") then
				task.delay(0.2, function()
					if
						Character:GetAttribute("PostureBreak")
						or Character:GetAttribute("Ragdoll")
						or Character:GetAttribute("UsingSkillCantAttack")
						or Target ~= BoundTarget
					then
						return
					end

					local Distance = (Character:GetPivot().Position - BoundTarget:GetPivot().Position).Magnitude

					if BoundTarget:GetAttribute("Attack") and Distance <= Config.ActionDistance then
						if math.random(0, 100) <= Config.ActionChance then
							TryDodge()
						end
					end
				end)
			else
				AnimationService:StopAnimationFind(Character, "Block")
			end
		end)
	)

	table.insert(
		TargetConnections,
		Target:GetAttributeChangedSignal("Died"):Connect(function()
			Target = nil
			Bandit:UnbindTarget()
		end)
	)

	Bandit:LookAtTarget()

	Align.Enabled = true
	UpdateWait = if AssignedTarget then 0.15 else 0
end

function Bandit:Block(Attacker: Model)
	if Character:GetAttribute("UsingSkillCantAttack") then
		return
	end

	if Target then
		if Character:GetAttribute("Rolling") then
			return
		end

		if EnemyReactionService:Defend(Character) then
			return
		end

		local ParryChance = Config.MeleeParryChance
		if ParryChance then
			local Frame = Character:GetPivot()
			local Offset = Attacker:GetPivot().Position - Frame.Position
			if os.clock() < NextMeleeParry or Character:GetAttribute("FirstMissionFleeing")
				or Character:GetAttribute("ForceField") or Character:GetAttribute("BeenHitted")
				or Character:GetAttribute("Blocking") or Frame.LookVector:Dot(Offset) <= 0
				or math.random(1, 100) > ParryChance then
				return
			end
		else
			if not AnimationService:GetAnimationFind(Character, "Block") then
				if math.random(0, 100) < Config.ActionChance and math.random(0, 100) < Config.DeflectChance then
					AnimationService:PlayAnimation(Character, CombatAnimations.Block)
				end
			end

			if not AnimationService:GetAnimationFind(Character, "Block") then
				return
			end
		end

		local Blocking = PostureService:Block(Character, true)
		if ParryChance then
			if not Blocking then
				return
			end
			NextMeleeParry = os.clock() + (Config.MeleeParryCooldown or 0)
		end

		task.delay(0.2, function()
			PostureService:Block(Character, false)
		end)
	end
end

function Bandit:MoveToTarget()
	local Noise = math.noise(os.clock() + TimeOffset)

	local CharactersIn = HitboxService:GetCharactersInCircleArea(Character:GetPivot().Position, 10, Character)

	local AllyOffset = Vector3.zero

	local Closest = nil
	local ClosestDistance = math.huge
	for _, CharacterIn in CharactersIn do
		if CharacterIn == Target or CharacterIn == Character then
			continue
		end

		if CharacterIn:GetAttribute("IsAI") and not CharacterIn:GetAttribute("Downed") then
			local Distance = (CharacterIn:GetPivot().Position - Target:GetPivot().Position).Magnitude
			if Distance < ClosestDistance then
				Closest = CharacterIn
				ClosestDistance = Distance
			end
		end
	end

	if Closest then
		AllyOffset = -(CFrame.new(Character:GetPivot().Position, Closest:GetPivot().Position).LookVector * 10)
	end

	local PositionToMove = (CFrame.new(Target:GetPivot().Position, RootPart.CFrame.Position) * CFrame.new(
		Noise * 30,
		0,
		-(Config.TargetOffset * (math.abs(Noise) * 7.5))
	)).Position + AllyOffset

	Humanoid:MoveTo(PositionToMove)
end

function Bandit:LookAtTarget()
	if Character:GetAttribute("Ragdoll") then
		return
	end

	if Character:GetAttribute("Downed") then
		return
	end

	Character:SetAttribute("MousePosition", Target:GetPivot().Position)
	local Pivot = Target:GetPivot()
	local PositionToLook = Vector3.new(Pivot.Position.X, RootPart.CFrame.Position.Y, Pivot.Position.Z)
	if AssignedTarget then
		local Direction = PositionToLook - RootPart.Position
		if Direction.Magnitude > 0.1 then
			Align.CFrame = CFrame.lookAlong(Vector3.zero, Direction) * Align.Attachment0.CFrame.Rotation
		end
	else
		Align.LookAtPosition = PositionToLook
	end
end

function Bandit:CheckDistance()
	local Distance = (Target:GetPivot().Position - RootPart:GetPivot().Position).Magnitude

	if Distance > Config.MaintainDistance then
		self:UnbindTarget()
		Target = nil
		return true
	end
end

function Bandit:CheckDistanceFromSpawn()
	if not Character:GetAttribute("SpawnCFrame") then
		return
	end

	local Distance = (Character:GetPivot().Position - Character:GetAttribute("SpawnCFrame").Position).Magnitude

	if Distance > Config.MaxDistanceFromSpawn * 2 then
		MovementService:SetNpcRunning(Character, false)
		Character:PivotTo(Character:GetAttribute("SpawnCFrame"))
		return true
	elseif Distance > Config.MaxDistanceFromSpawn then
		self:UnbindTarget()
		Target = nil
		Humanoid:MoveTo(Character:GetAttribute("SpawnCFrame").Position)
		return true
	end
end

function Bandit:TryAttack()
	if DashSlashService:TryNpcAttack(Character, Target, Config.AttackDistance) then
		return
	end

	local Distance = (Target:GetPivot().Position - RootPart:GetPivot().Position).Magnitude

	if Distance <= Config.AttackDistance then
		if not Target:GetAttribute("Downed") then
			if math.random(1, 5) > 1 then
				if Target:GetAttribute("PostureBreak") then
					WeaponService:WeaponInput(Character, "Attack", { RootCFrame = Character:GetPivot() })
					return
				end
				local AttackTarget = Target
				task.wait(math.random(10, 40) / 100)
				if AssignedTarget and (not Character.Parent or GetAssignedTarget() ~= AttackTarget) then
					return
				end
				WeaponService:WeaponInput(Character, "Attack", { RootCFrame = Character:GetPivot() })
			else
				if Config.Skills and math.random(0, 100) <= Config.SkillChance then
					local SkillToUse = Config.Skills[math.random(1, #Config.Skills)]

					if not SkillService:UseSkill(Character, SkillToUse) then
						return
					end
				end

				WeaponService:WeaponInput(Character, "StrongAttack", { RootCFrame = Character:GetPivot() })
			end
		else
			WeaponService:WeaponInput(Character, "StrongAttack", { RootCFrame = Character:GetPivot() })
		end
	end
end

function Bandit:Run()
	if AssignedTarget then
		local Enemy = GetAssignedTarget()
		if Enemy ~= Target then
			Target = Enemy
			ChasePoints = nil
			LastChasePosition = nil
			self:UnbindTarget()
		end
		if not Enemy or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Downed") then
			MovementService:SetNpcRunning(Character, false)
			return
		end

		self:BindTarget()
		if not Character:GetAttribute("WeaponEquipped") then
			WeaponService:Equip(Character, true)
		end
		self:LookAtTarget()
		MoveToAssignedTarget(Enemy)
		MovementService:RunTowardTarget(Character, Target, if script:GetAttribute("Enabled") then Config.RunDistance else nil)
		self:TryAttack()
		return
	end

	if Character:GetPivot().Y < 0 then
		MovementService:SetNpcRunning(Character, false)
		Character:PivotTo(Character:GetAttribute("SpawnCFrame"))
		return
	end
	if Character:GetAttribute("Ragdoll") then
		return
	end

	if Character:GetAttribute("Downed") then
		return
	end

	if Target and not FinderService:IsValidTarget(Character, Target) then
		Target = nil
		self:UnbindTarget()
	end

	local _Target = FinderService:GetClosestTarget(
		Character,
		Config.DetectionDistanceFromSpawn,
		false,
		Character:GetAttribute("SpawnCFrame")
	)

	if _Target then
		if not Target then
			Target = _Target

			local TargetPlayer = game.Players:GetPlayerFromCharacter(_Target)
			if TargetPlayer then
				RenderService:RenderForPlayer(TargetPlayer, "Enemy", "Detect", { Character = Character })
			end
		end
	elseif Target then
		local ClosestTargetFromAI =
			FinderService:GetClosestTarget(Character, Config.DetectionDistanceFromSpawn, false, Character:GetPivot())

		if ClosestTargetFromAI then
			_Target = ClosestTargetFromAI
		end
	end

	if not _Target and not Target or Character:GetAttribute("Ragdoll") then
		MovementService:SetNpcRunning(Character, false)
		if Character:GetAttribute("WeaponEquipped") then
			Character:SetAttribute("WeaponEquipped", false)
			task.delay(math.random(100, 500) / 100, function()
				if Target then
					return
				end

				Character:SetAttribute("InCombat", false)
				WeaponService:Equip(Character, false, 1.5)
			end)
		end
		return
	end

	Target = ThreatService:Pick(Character, Target, function(): { Model }
		return FinderService:GetPlayerTargets(Character, Config.MaintainDistance)
	end)
	self:BindTarget()

	if not Character:GetAttribute("WeaponEquipped") then
		WeaponService:Equip(Character, true)
	end

	if self:CheckDistance() then
		return
	end

	if self:CheckDistanceFromSpawn() then
		return
	end

	self:LookAtTarget()
	self:MoveToTarget()
	MovementService:RunTowardTarget(Character, Target, if script:GetAttribute("Enabled") then Config.RunDistance else nil)
	self:TryAttack()
end

function Bandit.Start(_Config: { Lifes: { [string]: any } })
	MovementService = Knit.GetService("MovementService")
	FinderService = Knit.GetService("FinderService")
	ThreatService = Knit.GetService("ThreatService")
	WeaponService = Knit.GetService("WeaponService")
	PostureService = Knit.GetService("PostureService")
	AnimationService = Knit.GetService("AnimationService")
	HitboxService = Knit.GetService("HitboxService")
	RenderService = Knit.GetService("RenderService")
	SkillService = Knit.GetService("SkillService")
	EnemyReactionService = Knit.GetService("EnemyReactionService")
	DashSlashService = Knit.GetService("DashSlashService")
	NpcPathService = Knit.GetService("NpcPathService")

	Character = script.Parent
	AssignedTarget = Character:FindFirstChild("RoninTarget") :: ObjectValue?

	local function Configure()
		local ActionsFolder = game.ServerStorage.Services.MobActions

		local ActionsList = Config.Actions or {}
		for actionName, instance in Actions do
			if not table.find(ActionsList, actionName) then
				Actions[actionName] = nil
				instance:Destroy()
			end
		end

		for _, action in ActionsList do
			if action ~= "Roll" and action ~= "Run" and ActionsFolder:FindFirstChild(action) then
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

	Configure()
	if Config.Defense then
		EnemyReactionService:DrawDefense(Character, Config.Defense)
	end

	Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	RootPart = Character.PrimaryPart

	Align = RootPart:FindFirstChildWhichIsA("AlignOrientation", true)
	if AssignedTarget then
		Align.AlignType = Enum.AlignType.AllAxes
	end

	CombatAnimations = WeaponService:GetCombatAnimationFolder(Character)

	Character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		Align.Enabled = not Character:GetAttribute("Ragdoll") and (not AssignedTarget or BindedTarget ~= nil)
	end)
	Character.Destroying:Connect(function()
		for _, Connection in TargetConnections do
			Connection:Disconnect()
		end
	end)

	local HitboxDetected = Character:FindFirstChild("HitboxDetected") :: BindableEvent?

	if HitboxDetected then
		HitboxDetected.Event:Connect(function(Attacker: Model, Data: { Action: string?, TimeUntilHit: number?, DodgeOnly: boolean? })
			if AssignedTarget then
				if GetAssignedTarget() ~= Attacker then
					return
				end
			elseif not FinderService:IsValidTarget(Character, Attacker) then
				return
			elseif not Target then
				Target = Attacker
			end

			if Data.Action == "Kick" then
				EnemyReactionService:ReactToKick(Character, Attacker, Config, Data.TimeUntilHit or 0)
				return
			end

			if Data.DodgeOnly then
				TryDodge()
			else
				Bandit:Block(Attacker)
			end
		end)
	end

	Character:SetAttribute("SpawnCFrame", Character:GetPivot())

	script:GetAttributeChangedSignal("Enabled"):Connect(function()
		if not script:GetAttribute("Enabled") then
			if Character:GetAttribute("FirstMissionFleeing") then
				Target = nil
				Bandit:UnbindTarget(true)
				return
			end
			MovementService:SetNpcRunning(Character, false)
			Bandit:Run()
			return
		end

		while Character.Parent and script:GetAttribute("Enabled") do
			Bandit:Run()
			task.wait(UpdateWait)
		end
	end)
end

return Bandit
