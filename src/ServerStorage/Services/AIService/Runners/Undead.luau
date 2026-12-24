local Undead = {}

local Knit = require(game.ReplicatedStorage.Packages.Knit)

local Character: Model
local RootPart: BasePart
local Align: AlignOrientation
local Config = {}
local Actions = {}

local FinderService
local CombatStanceService
local CombatTurnService
local WeaponService
local MovementService

local RenderService
local SkillService


local Target: Model = nil
local BindedTarget: Model = nil
local TargetConnections = {}

local UpdateWait = 0.5

function Undead:UnbindTarget()
	MovementService:SetNpcRunning(Character, false)

	for _, Connection in TargetConnections do
		Connection:Disconnect()
		TargetConnections[_] = nil
	end

	UpdateWait = 0.5
	Character:MoveTo(RootPart.CFrame.Position)
	Align.Enabled = false
	BindedTarget = nil
end

function Undead:BindTarget()
	if Target and Target == BindedTarget then
		return
	end
	self:UnbindTarget()

	BindedTarget = Target

	table.insert(
		TargetConnections,
		Target:GetAttributeChangedSignal("Died"):Connect(function()
			Target = nil
			Undead:UnbindTarget()
		end)
	)

	Undead:LookAtTarget()

	Align.Enabled = true
	UpdateWait = 0
end

function Undead:MoveToTarget()
	CombatStanceService:Approach(Character, Target, Config.TargetOffset)
end

function Undead:LookAtTarget()
	Character:SetAttribute("MousePosition", Target:GetPivot().Position)
	local Pivot = Target:GetPivot()
	local PositionToLook = Vector3.new(Pivot.Position.X, RootPart.CFrame.Position.Y, Pivot.Position.Z)
	Align.LookAtPosition = PositionToLook
end

function Undead:CheckDistance()
	local Distance = (Target:GetPivot().Position - RootPart:GetPivot().Position).Magnitude

	if Distance > Config.MaintainDistance then
		self:UnbindTarget()
		Target = nil
		return true
	end
end

local Attacking = false
function Undead:TryAttack()
	local Distance = (Target:GetPivot().Position - RootPart:GetPivot().Position).Magnitude

	if Distance <= Config.AttackDistance then
		if not Target:GetAttribute("Downed") then
			if math.random(1, 5) > 1 then
				if Target:GetAttribute("PostureBreak") then
					WeaponService:WeaponInput(
						Character,
						"Attack",
						{ RootCFrame = Character:GetPivot(), Server = { AttackAdjustSpeed = 0.65 } }
					)
					return
				end

				task.wait(math.random(85, 165) / 100)
				if not Character.Parent then
					return
				end
				WeaponService:WeaponInput(
					Character,
					"Attack",
					{ RootCFrame = Character:GetPivot(), Server = { AttackAdjustSpeed = 0.65 } }
				)
			else
				if Config.Skills and math.random(0, 100) <= Config.SkillChance then
					local SkillToUse = Config.Skills[math.random(1, #Config.Skills)]

					if not SkillService:UseSkill(Character, SkillToUse) then
						return
					end
				end
			end
		else
			WeaponService:WeaponInput(Character, "StrongAttack", { RootCFrame = Character:GetPivot() })
		end
	end
end

-- Swings on its own time: the wait before a blow must not keep it from turning and moving.
function Undead:Attack()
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

function Undead:Run()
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

	local _Target = FinderService:GetClosestTarget(Character, Config.DetectionDistance)

	if _Target then
		if not Target and _Target then
			local TargetPlayer = game.Players:GetPlayerFromCharacter(_Target)
			if TargetPlayer then
				RenderService:RenderForPlayer(TargetPlayer, "Enemy", "Detect", { Character = Character })
			end
		end

		Target = _Target
	end

	if not Target then
		self:UnbindTarget()

		Character:SetAttribute("InCombat", false)
		return
	end

	self:BindTarget()

	if self:CheckDistance() then
		return
	end

	self:LookAtTarget()
	self:MoveToTarget()
	MovementService:RunTowardTarget(Character, Target, if script:GetAttribute("Enabled") then Config.RunDistance else nil)
	self:Attack()
end

function Undead.Start(_Config: { Lifes: { [string]: any } })
	MovementService = Knit.GetService("MovementService")
	FinderService = Knit.GetService("FinderService")
	CombatStanceService = Knit.GetService("CombatStanceService")
	CombatTurnService = Knit.GetService("CombatTurnService")
	WeaponService = Knit.GetService("WeaponService")
	RenderService = Knit.GetService("RenderService")
	SkillService = Knit.GetService("SkillService")

	Character = script.Parent

	Character:SetAttribute("Stunless", true)
	Character:SetAttribute("DefaultWalkSpeed", 10)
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

	Character:SetAttribute("MaxPosture", 30)
	Character:GetAttributeChangedSignal("MaxPosture"):Connect(function()
		Character:SetAttribute("MaxPosture", 30)
	end)

	Configure()

	Character:SetAttribute("WeaponEquipped", true)
	Character:SetAttribute("AnimationPreset", "Undead")

	RootPart = Character.PrimaryPart

	Align = RootPart:FindFirstChildWhichIsA("AlignOrientation", true)

	Character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		-- Back on its feet with nobody to fight, it must not keep staring at where the last one was.
		Align.Enabled = not Character:GetAttribute("Ragdoll") and BindedTarget ~= nil
	end)

	Character:SetAttribute("SpawnCFrame", Character:GetPivot())

	Character:GetAttributeChangedSignal("ComboDebounce"):Connect(function()
		Character:SetAttribute("ComboCounter", 0)
		Character:SetAttribute("ComboDebounce", false)
	end)

	script:GetAttributeChangedSignal("Enabled"):Connect(function()
		if not script:GetAttribute("Enabled") then
			MovementService:SetNpcRunning(Character, false)
			Undead:Run()
			return
		end

		while script:GetAttribute("Enabled") do
			Undead:Run()
			task.wait(UpdateWait)
		end
	end)
end

return Undead
