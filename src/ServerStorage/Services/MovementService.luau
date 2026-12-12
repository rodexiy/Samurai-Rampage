local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

local MovementService = Knit.CreateService({
	Name = "MovementService",
	Client = {},
})

local DebounceService
local StaminaService
local RenderService
local AnimationService
local BuffService
local SkillTreeService
local QuestService
local StatService
local Progression = require(ReplicatedStorage.Shared.StatProgression)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local TalentService

local Validate = require(ReplicatedStorage.Shared.Validate)
local NpcRunConnections: { [Model]: { RBXScriptConnection } } = {}

local NpcRunBlockers = { "Downed", "Rolling", "BeenHitted", "Attacking", "SkillLockMovement" }

local function CanNpcRun(Character: Model, Humanoid: Humanoid, Root: BasePart): boolean
	if Character:GetAttribute("NpcCanRun") ~= true or Humanoid.Health <= 0 or Root.Anchored
		or not Character:IsDescendantOf(workspace) then
		return false
	end

	for _, Attribute in NpcRunBlockers do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	return Validate:CanRun(Character, true)
end

local function StopNpcRunning(Character: Model)
	local Connections = NpcRunConnections[Character]
	if Connections then
		NpcRunConnections[Character] = nil
		for _, Connection in Connections do
			Connection:Disconnect()
		end
	elseif not Character:GetAttribute("Running") then
		return
	end

	Character:SetAttribute("Running", false)
	CharacterShared:UpdateWalkspeed(Character)
end

function MovementService:SetNpcRunning(Character: Model, Requested: boolean)
	if not Requested or Character:GetAttribute("NpcCanRun") ~= true then
		StopNpcRunning(Character)
		return
	end

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Character.PrimaryPart
	if not Humanoid or not Root or not CanNpcRun(Character, Humanoid, Root) then
		StopNpcRunning(Character)
		return
	end

	if NpcRunConnections[Character] then
		return
	end

	local function Stop()
		StopNpcRunning(Character)
	end

	NpcRunConnections[Character] = {
		Character.AttributeChanged:Connect(function(Attribute: string)
			if not Character:GetAttribute("Running") or not CanNpcRun(Character, Humanoid, Root) then
				Stop()
			elseif Attribute == "RunningWalkSpeed" then
				CharacterShared:UpdateWalkspeed(Character)
			end
		end),
		Character.AncestryChanged:Connect(function()
			if not Character:IsDescendantOf(workspace) then
				Stop()
			end
		end),
		Humanoid.Died:Connect(Stop),
		Root:GetPropertyChangedSignal("Anchored"):Connect(function()
			if Root.Anchored then
				Stop()
			end
		end),
	}
	Character:SetAttribute("Running", true)
	CharacterShared:UpdateWalkspeed(Character)
end

function MovementService:RunTowardTarget(Character: Model, Target: Model?, RunDistance: number?)
	local Root = Character.PrimaryPart
	local TargetRoot = Target and Target.PrimaryPart
	self:SetNpcRunning(Character, RunDistance ~= nil and Root ~= nil and TargetRoot ~= nil and Target ~= nil
		and Target:IsDescendantOf(workspace) and not Target:GetAttribute("Died")
		and (TargetRoot.Position - Root.Position).Magnitude >= RunDistance)
end

function MovementService:Run(Character: Model, State: boolean)
	if State then
		Character:SetAttribute("Running", Validate:CanRun(Character))
	else
		Character:SetAttribute("Running", false)
	end
end
function MovementService.Client:Run(Player: Player, State: boolean)
	local Character = Player.Character
	if Character then
		self.Server:Run(Character, State)
	end
end

function MovementService:Roll(Character: Model, Direction: string, StartCFrame: CFrame)
	if not table.find({ "Forward", "Backward", "Left", "Right" }, Direction) or typeof(StartCFrame) ~= "CFrame" then
		return
	end
	if not Character:GetAttribute("IsAI") then
		if not Validate:CanRoll(Character) then
			Character:SetAttribute("Rolling", false)
			return
		end
	end

	BuffService:RemoveBuffsByType(Character, "Burn")

	--SoundEffectService:PlaySoundEffect("Roll", true, Character)
	AnimationService:StopAttackAnimations(Character)
	Character:SetAttribute("RollDirection", Direction)
	StaminaService:RemoveStamina(Character, TalentService:GetRollCost(Character))
	local RollingDuration = TalentConfig.GetRollProfile(
		TalentService:Has(Character, "Long Roll"), TalentService:Has(Character, "Short Roll")
	)
	if Character:GetAttribute("Race") == "Raijin" and SkillTreeService:IsSkillUnlocked(Character, "Lightning Dash") then
		RollingDuration = 0.3
	end
	DebounceService:AddDebounce(Character, "Rolling", RollingDuration)
	if not Character:GetAttribute("Blocking") then
		DebounceService:AddDebounce(Character, "RollIFrame", 0.25)
	end
	DebounceService:AddDebounce(Character, "RollDebounce", 1.65)

	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		QuestService:CallQuestFunction(Player, "CombatAction", "Roll")
		StatService:GiveXP(Player, "Agility", Progression.Training.Roll)
	end

	RenderService:RenderForAllPlayers(
		"Combat",
		"Roll",
		{ Character = Character, Direction = Direction, StartCFrame = StartCFrame }
	)

	task.delay(RollingDuration, function()
		Character:SetAttribute("RollDirection", nil)
	end)
end

function MovementService:Climb(Character: Model, State: boolean)
	if State and not Validate:CanClimb(Character) then
		return
	end

	Character:SetAttribute("Climbing", State)
end
function MovementService.Client:Climb(Player: Player, State: boolean)
	local Character = Player.Character
	if Character then
		self.Server:Climb(Character, State)
	end
end

function MovementService.Client:Roll(Player: Player, Direction: string, StartCFrame: CFrame)
	local Character = Player.Character
	if Character then
		self.Server:Roll(Character, Direction, StartCFrame)
	end
end

function MovementService.KnitInit()
	DebounceService = Knit.GetService("DebounceService")
	StaminaService = Knit.GetService("StaminaService")
	RenderService = Knit.GetService("RenderService")
	AnimationService = Knit.GetService("AnimationService")
	BuffService = Knit.GetService("BuffService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	QuestService = Knit.GetService("QuestService")
	StatService = Knit.GetService("StatService")
	TalentService = Knit.GetService("TalentService")
end

function MovementService.KnitStart() end

return MovementService
