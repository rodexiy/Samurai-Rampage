local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Bandit = {}

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)

local Character: Model
local Humanoid: Humanoid
local RootPart: BasePart
local Align: AlignOrientation
local Config = {}
local Actions = {}

local CombatAnimations

local FinderService
local CombatStanceService
local CombatTurnService
local ThreatService
local WeaponService
local MovementService
local PostureService
local AnimationService
local RenderService
local SkillService
local EnemyReactionService
local DashSlashService
local KickService
local NpcPathService
local AssignedTarget: ObjectValue?
local StreetPaths: Folder?
local Pursuit: { Enemy: Model, Goal: Vector3 }?
local LastChasePosition: Vector3?
local NextPathCheck = 0

local Target: Model? = nil
local BindedTarget: Model? = nil
local TargetConnections = {}

local UpdateWait = 0.5
local Attacking = false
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

local function StopPursuit()
	if Pursuit then
		Pursuit = nil
		NpcPathService:Cancel(Character)
		Humanoid:Move(Vector3.zero)
		Align.Enabled = BindedTarget ~= nil and not Character:GetAttribute("Ragdoll")
	end
	LastChasePosition = nil
	NextPathCheck = 0
end

local function FollowPursuit(Enemy: Model): boolean
	local Position = RootPart.Position
	local Goal = Enemy:GetPivot().Position
	if Pursuit and (Pursuit.Enemy ~= Enemy or (Pursuit.Goal - Goal).Magnitude > 12) then
		StopPursuit()
	end
	if Pursuit then
		return true
	end

	local Now = os.clock()
	if Now < NextPathCheck then
		return false
	end

	local Stuck = LastChasePosition ~= nil and (Position - LastChasePosition).Magnitude < 2
		and (Goal - Position).Magnitude > Config.AttackDistance
	LastChasePosition = Position
	NextPathCheck = Now + 0.65
	if not Stuck and not NpcPathService:GetObstruction(Character, Goal) then
		return false
	end

	local Route = { Enemy = Enemy, Goal = Goal }
	Pursuit = Route
	Align.Enabled = false
	task.spawn(function()
		local Paths = StreetPaths
		if Paths and (NpcPathService:GetDistanceToAreas(Paths, Position) > 18
			or NpcPathService:GetDistanceToAreas(Paths, Goal) > 18) then
			Paths = nil
		end
		NpcPathService:WalkToPosition(Character, Goal, function(): boolean
			return Pursuit == Route and Target == Enemy and not Enemy:GetAttribute("Died")
				and FinderService:IsValidTarget(Character, Enemy) and script:GetAttribute("Enabled") == true
		end, true, Paths)
		if Pursuit == Route then
			Pursuit = nil
			Align.Enabled = BindedTarget == Enemy and not Character:GetAttribute("Ragdoll")
			NextPathCheck = os.clock() + 0.65
		end
	end)
	return true
end

local function TryDodge()
	if not table.find(Config.Actions or {}, "Roll") or math.random(0, 100) >= (Config.RollChance or 0) then
		return
	end

	local Side = if math.random(1, 2) == 1 then "Left" else "Right"
	EnemyReactionService:Dodge(Character, if math.random(1, 2) == 1 then Side else "Backward")
end

function Bandit:UnbindTarget(KeepMovement: boolean?)
	StopPursuit()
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
	CombatStanceService:Approach(Character, Target, Config.TargetOffset)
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
		Target = nil
		self:UnbindTarget()
		return true
	end
end

function Bandit:CheckDistanceFromSpawn()
	if not Character:GetAttribute("SpawnCFrame") then
		return
	end

	local Distance = (Character:GetPivot().Position - Character:GetAttribute("SpawnCFrame").Position).Magnitude

	if Distance > Config.MaxDistanceFromSpawn * 2 then
		StopPursuit()
		MovementService:SetNpcRunning(Character, false)
		Character:PivotTo(Character:GetAttribute("SpawnCFrame"))
		return true
	elseif Distance > Config.MaxDistanceFromSpawn then
		Target = nil
		self:UnbindTarget()
		Humanoid:MoveTo(Character:GetAttribute("SpawnCFrame").Position)
		return true
	end
end

local function TryKick(Enemy: Model): boolean
	local Chance = Config.KickChance
	if not Chance or Enemy:GetAttribute("Downed") or Enemy:GetAttribute("PostureBreak") then
		return false
	end

	local Offset = RootPart.CFrame:PointToObjectSpace(Enemy:GetPivot().Position)
	if Offset.Z >= -1 or Offset.Z < -KickConfig.HitboxSize.Z or math.abs(Offset.X) > KickConfig.HitboxSize.X / 2
		or math.abs(Offset.Y) > KickConfig.HitboxSize.Y / 2 or math.random(1, 100) > Chance then
		return false
	end

	KickService:Kick(Character)
	return Character:GetAttribute("Kicking") == true
end

function Bandit:TryAttack()
	local Enemy = Target
	if not Enemy or not FinderService:IsValidTarget(Character, Enemy)
		or NpcPathService:GetObstruction(Character, Enemy:GetPivot().Position) or TryKick(Enemy) then
		return
	end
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
				if not Character.Parent or Target ~= AttackTarget
					or (AssignedTarget and GetAssignedTarget() ~= AttackTarget) then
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

-- Swings on its own time: the wait before a blow must not keep it from turning and moving.
function Bandit:Attack()
	if Attacking then
		return
	end

	Attacking = true
	task.spawn(function()
		CombatTurnService:Take(Character, Target, Config, function()
			self:TryAttack()
		end)
		Attacking = false
	end)
end

function Bandit:Run()
	if AssignedTarget then
		local Enemy = GetAssignedTarget()
		if Enemy ~= Target then
			Target = Enemy
			self:UnbindTarget()
		end
		if not Enemy or Character:GetAttribute("Ragdoll") or Character:GetAttribute("Downed") then
			StopPursuit()
			MovementService:SetNpcRunning(Character, false)
			return
		end

		self:BindTarget()
		if not Character:GetAttribute("WeaponEquipped") then
			WeaponService:Equip(Character, true)
		end
		if FollowPursuit(Enemy) then
			return
		end
		self:LookAtTarget()
		local Goal = Enemy:GetPivot().Position
		if (Goal - RootPart.Position).Magnitude <= Config.AttackDistance - 1 then
			Humanoid:Move(Vector3.zero)
		else
			Humanoid:MoveTo(Goal)
		end
		MovementService:RunTowardTarget(Character, Target, if script:GetAttribute("Enabled") then Config.RunDistance else nil)
		self:Attack()
		return
	end

	if Character:GetPivot().Y < 0 then
		StopPursuit()
		MovementService:SetNpcRunning(Character, false)
		Character:PivotTo(Character:GetAttribute("SpawnCFrame"))
		return
	end
	if Character:GetAttribute("Ragdoll") or Character:GetAttribute("Downed") then
		StopPursuit()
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

			local TargetPlayer = Players:GetPlayerFromCharacter(_Target)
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
		WeaponService:HolsterAfterFight(Character, function(): boolean
			return Target ~= nil
		end)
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

	if FollowPursuit(Target) then
		return
	end
	self:LookAtTarget()
	self:MoveToTarget()
	MovementService:RunTowardTarget(Character, Target, if script:GetAttribute("Enabled") then Config.RunDistance else nil)
	self:Attack()
end

function Bandit.Start(_Config: { Lifes: { [string]: any } })
	MovementService = Knit.GetService("MovementService")
	FinderService = Knit.GetService("FinderService")
	CombatStanceService = Knit.GetService("CombatStanceService")
	CombatTurnService = Knit.GetService("CombatTurnService")
	ThreatService = Knit.GetService("ThreatService")
	WeaponService = Knit.GetService("WeaponService")
	PostureService = Knit.GetService("PostureService")
	AnimationService = Knit.GetService("AnimationService")
	RenderService = Knit.GetService("RenderService")
	SkillService = Knit.GetService("SkillService")
	EnemyReactionService = Knit.GetService("EnemyReactionService")
	DashSlashService = Knit.GetService("DashSlashService")
	KickService = Knit.GetService("KickService")
	NpcPathService = Knit.GetService("NpcPathService")

	Character = script.Parent
	AssignedTarget = Character:FindFirstChild("RoninTarget") :: ObjectValue?
	local Paths = NpcPathService:GetPathsFolder()
	local Streets = Paths and Paths:FindFirstChild(Character:GetAttribute("NodeLocation") or "MibuVillage")
	StreetPaths = if Streets and Streets:IsA("Folder") then Streets else nil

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
		-- Back on its feet with nobody to fight, it must not keep staring at where the last one was.
		Align.Enabled = not Character:GetAttribute("Ragdoll") and BindedTarget ~= nil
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
			Target = nil
			if Character:GetAttribute("FirstMissionFleeing") then
				Bandit:UnbindTarget(true)
				return
			end
			Bandit:UnbindTarget()
			WeaponService:HolsterAfterFight(Character, function(): boolean
				return Target ~= nil
			end)
			return
		end

		while Character.Parent and script:GetAttribute("Enabled") do
			Bandit:Run()
			task.wait(UpdateWait)
		end
	end)
end

return Bandit
