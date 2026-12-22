local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gashadokuro = {}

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



local Target: Model = nil
local BindedTarget: Model = nil
local TargetConnections = {}

local UpdateWait = 0.5

function Gashadokuro:UnbindTarget()
	MovementService:SetNpcRunning(Character, false)

	for _, Connection in TargetConnections do
		Connection:Disconnect()
		TargetConnections[_] = nil
	end

	UpdateWait = 0.5
	if not Target then
		Character:MoveTo(RootPart.CFrame.Position)
	end
	Align.Enabled = false
	BindedTarget = nil
end

function Gashadokuro:BindTarget()
	if Target and Target == BindedTarget then
		return
	end

	self:UnbindTarget()

	BindedTarget = Target

	table.insert(
		TargetConnections,
		Target:GetAttributeChangedSignal("Died"):Connect(function()
			Target = nil
			Gashadokuro:UnbindTarget()
		end)
	)

	Gashadokuro:LookAtTarget()

	Align.Enabled = true
	UpdateWait = 0
end

function Gashadokuro:Block()
	if Character:GetAttribute("UsingSkillCantAttack") then
		return
	end

	if Target then
		if Character:GetAttribute("Rolling") then
			return
		end

		if not AnimationService:GetAnimationFind(Character, "Block") then
			if math.random(0, 100) < Config.ActionChance and math.random(0, 100) < Config.DeflectChance then
				AnimationService:PlayAnimation(Character, CombatAnimations.Block)
			end
		end

		if not AnimationService:GetAnimationFind(Character, "Block") then
			return
		end

		PostureService:Block(Character, true)

		task.delay(0.2, function()
			PostureService:Block(Character, false)
		end)
	end
end

function Gashadokuro:MoveToTarget()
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
		0,
		0,
		-Config.TargetOffset
	)).Position + AllyOffset

	Humanoid:MoveTo(PositionToMove)
end

function Gashadokuro:LookAtTarget()
	if Character:GetAttribute("Ragdoll") then
		return
	end

	if Character:GetAttribute("Downed") then
		return
	end

	Character:SetAttribute("MousePosition", Target:GetPivot().Position)
	local Pivot = Target:GetPivot()
	local PositionToLook = Vector3.new(Pivot.Position.X, RootPart.CFrame.Position.Y, Pivot.Position.Z)
	Align.LookAtPosition = PositionToLook
end

function Gashadokuro:CheckDistance()
	local Distance = (Target:GetPivot().Position - RootPart:GetPivot().Position).Magnitude

	if Distance > Config.MaintainDistance then
		self:UnbindTarget()
		Target = nil
		return true
	end
end

function Gashadokuro:CheckDistanceFromSpawn()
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

function Gashadokuro:TryAttack()
	local Distance = (Target:GetPivot().Position - RootPart:GetPivot().Position).Magnitude

	if Distance <= Config.AttackDistance then
		if not Target:GetAttribute("Downed") then
			if math.random(1, 5) > 1 then
				if Target:GetAttribute("PostureBreak") then
					WeaponService:WeaponInput(Character, "Attack", { RootCFrame = Character:GetPivot() })
					return
				end
				task.wait(math.random(10, 40) / 100)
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

function Gashadokuro:Run()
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

	if self:CheckDistance() then
		return
	end

	if self:CheckDistanceFromSpawn() then
		return
	end

	self:LookAtTarget()
	self:MoveToTarget()
	MovementService:RunTowardTarget(Character, Target, if script:GetAttribute("Enabled") then Config.RunDistance else nil)
	--self:TryAttack()
end

function Gashadokuro.Start(_Config: { Lifes: { [string]: any } })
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

	Character = script.Parent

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

	Configure()

	Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	RootPart = Character.PrimaryPart

	Align = RootPart:FindFirstChildWhichIsA("AlignOrientation", true)

	CombatAnimations = WeaponService:GetCombatAnimationFolder(Character)

	Character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		Align.Enabled = not Character:GetAttribute("Ragdoll")
	end)

	local HitboxDetected: BindableEvent = Character:FindFirstChild("HitboxDetected")

	if HitboxDetected then
		HitboxDetected.Event:Connect(function(Attacker: Model, Data: { Action: string?, TimeUntilHit: number?, DodgeOnly: boolean? })
			if not FinderService:IsValidTarget(Character, Attacker) then
				return
			end

			if not Target then
				Target = Attacker
			end

			if Data.Action == "Kick" then
				EnemyReactionService:ReactToKick(Character, Attacker, Config, Data.TimeUntilHit or 0)
				return
			end

			if Data.DodgeOnly then
				local RollRNG = math.random(0, 100)
				if Actions.Roll and RollRNG < Config.RollChance then
					local Direction = math.random(1, 2) == 1 and "Left" or "Right"
					Direction = math.random(1, 2) == 1 and Direction or "Backward"

					Actions.Roll:Roll(Direction)
				end
			else
				Gashadokuro:Block()
			end
		end)
	end

	Character:SetAttribute("SpawnCFrame", Character:GetPivot())

	script:GetAttributeChangedSignal("Enabled"):Connect(function()
		if not script:GetAttribute("Enabled") then
			MovementService:SetNpcRunning(Character, false)
			Gashadokuro:Run()
			return
		end

		while script:GetAttribute("Enabled") do
			Gashadokuro:Run()
			task.wait(UpdateWait)
		end
	end)
end

return Gashadokuro
