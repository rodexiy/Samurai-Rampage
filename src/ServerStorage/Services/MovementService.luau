local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

local MovementService = Knit.CreateService({
	Name = "MovementService",
	Client = { RollInput = Knit.CreateSignal() },
})

local DebounceService
local StaminaService
local RenderService
local AnimationService
local BuffService
local QuestService
local StatService
local DashSlashService
local HitService
local Progression = require(ReplicatedStorage.Shared.StatProgression)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local TalentService

local Validate = require(ReplicatedStorage.Shared.Validate)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)
local NpcRunConnections: { [Model]: { RBXScriptConnection } } = {}

local NpcRunBlockers = { "Downed", "Rolling", "BeenHitted", "Attacking", "SkillLockMovement" }
local NpcMinimumRunGap = 4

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

-- Gives an NPC its walking and running speeds; running always ends up faster than walking.
function MovementService:SetNpcSpeeds(Character: Model, WalkSpeed: number, RunSpeed: number)
	Character:SetAttribute("DefaultWalkSpeed", WalkSpeed)
	Character:SetAttribute("RunningWalkSpeed", math.max(RunSpeed, WalkSpeed + NpcMinimumRunGap))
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

function MovementService:Roll(Character: Model, Direction: string, StartCFrame: CFrame, Id: number?): boolean
	if not table.find({ "Forward", "Backward", "Left", "Right" }, Direction) or typeof(StartCFrame) ~= "CFrame" then
		return false
	end
	if not Character:GetAttribute("IsAI") and not Validate:CanRoll(Character) then
		return false
	end

	BuffService:RemoveBuffsByType(Character, "Burn")

	AnimationService:StopAttackAnimations(Character)
	local Player = Players:GetPlayerFromCharacter(Character)
	local RollCost = TalentService:GetRollCost(Character)
	local Escaped = Player and HitService:TryEscapeRoll(Character)

	if Escaped then
		DashSlashService:CancelConversion(Character)
		if not Character:GetAttribute("BeenHitted") then
			AnimationService:StopAnimationFind(Character, "Hit_")
		end
	elseif Direction == "Forward" and Id then
		DashSlashService:OpenRollWindow(Player, Character, Id, RollCost)
	end

	Character:SetAttribute("RollDirection", Direction)
	StaminaService:RemoveStamina(Character, RollCost)
	local RollingDuration = TalentConfig.GetRollProfile(
		TalentService:Has(Character, "Long Roll"), TalentService:Has(Character, "Short Roll")
	)
	if Player and RaceTraits.Get(Character).LightningDash then
		RollingDuration = 0.3
	end
	DebounceService:AddDebounce(Character, "Rolling", RollingDuration)
	if not Character:GetAttribute("Blocking") then
		DebounceService:AddDebounce(Character, "RollIFrame", 0.25)
	end
	DebounceService:AddDebounce(Character, "RollDebounce", 1.65)

	if Player then
		QuestService:CallQuestFunction(Player, "CombatAction", "Roll")
		StatService:GiveXP(Player, "Agility", Progression.Training.Roll)
	end

	RenderService:RenderNearby(
		"Combat",
		"Roll",
		{
			Character = Character,
			Direction = Direction,
			StartCFrame = StartCFrame,
			PlayAnimation = Id ~= nil and Character:GetAttribute("IsAI") == true,
		}
	)

	task.delay(RollingDuration, function()
		Character:SetAttribute("RollDirection", nil)
	end)

	return true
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

function MovementService.KnitInit()
	DebounceService = Knit.GetService("DebounceService")
	StaminaService = Knit.GetService("StaminaService")
	RenderService = Knit.GetService("RenderService")
	AnimationService = Knit.GetService("AnimationService")
	BuffService = Knit.GetService("BuffService")
	QuestService = Knit.GetService("QuestService")
	StatService = Knit.GetService("StatService")
	TalentService = Knit.GetService("TalentService")
	DashSlashService = Knit.GetService("DashSlashService")
	HitService = Knit.GetService("HitService")
end

function MovementService.KnitStart()
	-- Use the same reliable signal for both inputs so the click follows its roll on the server.
	MovementService.Client.RollInput:Connect(function(
		Player: Player, Action: string, Character: Model, Id: number, DirectionOrStartedAt: (string | number)?, StartCFrame: CFrame?
	)
		if not Player.Character or Character ~= Player.Character or typeof(Id) ~= "number"
			or Id ~= Id or math.abs(Id) == math.huge then
			return
		end

		local Accepted
		if Action == "Roll" then
			Accepted = typeof(DirectionOrStartedAt) == "string" and typeof(StartCFrame) == "CFrame"
				and MovementService:Roll(Character, DirectionOrStartedAt, StartCFrame, Id)
		elseif Action == "DashSlash" then
			local PredictedAt = if typeof(DirectionOrStartedAt) == "number" then DirectionOrStartedAt else nil
			Accepted = DashSlashService:TryStart(Player, Character, Id, PredictedAt)
		else
			return
		end

		if not Accepted then
			MovementService.Client.RollInput:Fire(Player, Action, Character, Id)
		end
	end)
end

return MovementService
