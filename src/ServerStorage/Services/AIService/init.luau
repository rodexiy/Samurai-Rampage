local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local EnemyCatalog = require(ReplicatedStorage.Shared.EnemyCatalog)

local AIService = Knit.CreateService({
	Name = "AIService",
	Client = {},
})

local LayerService
local MobService

local function ConfigureRunning(Character: Model, Life: { CanRun: boolean?, RunSpeed: number?, Actions: { string }? }?)
	local CanRun = false
	if Life then
		if Life.CanRun ~= nil then
			CanRun = Life.CanRun
		else
			CanRun = table.find(Life.Actions or {}, "Run") ~= nil
		end
	end

	Character:SetAttribute("NpcCanRun", CanRun)
	Character:SetAttribute("RunningWalkSpeed", if Life then Life.RunSpeed or 20 else nil)
end

function AIService:ManageActivity()
	while true do
		for _, Entity in workspace.Entity:GetChildren() do
			if Entity:GetAttribute("IsAI") and not Entity:GetAttribute("WanderingNpc")
				and not Entity:GetAttribute("AssignedTargetAI") then
				local InRange = false
				if Entity:GetAttribute("WisdomWorldMob") then
					local Owner = Players:GetPlayerByUserId(Entity:GetAttribute("WisdomWorldOwnerId") or 0)
					local OwnerCharacter = Owner and Owner.Character

					InRange = OwnerCharacter ~= nil and OwnerCharacter.Parent ~= nil and not OwnerCharacter:GetAttribute("Died")
				else
					for _, Player in Players:GetPlayers() do
						local PlayerCharacter = Player.Character
						if PlayerCharacter and LayerService:CanSee(Player, Entity) then
							local Distance = (PlayerCharacter:GetPivot().Position - Entity:GetPivot().Position).Magnitude

							if Distance < 100 then
								InRange = true
								break
							end
						end
					end
				end

				Entity.Runner:SetAttribute("Enabled", InRange)
			end
		end

		task.wait(1)
	end
end

function AIService:PrepareMob(Character: Model)
	local LookAttachment = Instance.new("Attachment")
	LookAttachment.Name = "LookAttachment"
	LookAttachment.CFrame = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
	LookAttachment.Parent = Character.PrimaryPart

	local AlignOrientation = Instance.new("AlignOrientation", Character.PrimaryPart)
	AlignOrientation.Enabled = false
	AlignOrientation.Name = "LookPlayer"
	AlignOrientation.ReactionTorqueEnabled = false
	AlignOrientation.AlignType = Enum.AlignType.PrimaryAxisLookAt

	AlignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	AlignOrientation.Attachment0 = LookAttachment
	AlignOrientation.Responsiveness = 200
	AlignOrientation.MaxTorque = 20000
	AlignOrientation.MaxAngularVelocity = 30

	AlignOrientation:GetPropertyChangedSignal("Enabled"):Connect(function()
		MobService:SetNetworkOwner(Character)
	end)

	local HitboxDetected = Instance.new("BindableEvent")
	HitboxDetected.Name = "HitboxDetected"
	HitboxDetected.Parent = Character
end

function AIService:AddAI(Character: Model, AIRunner: string, AIConfig: string | { [string]: any }, Job: string?)
	if not Character then
		return
	end

	local Runner = script.Runners:FindFirstChild(AIRunner, true)

	local Config
	if typeof(AIConfig) == "string" then
		Config = script.Configs:FindFirstChild(AIConfig, true)
	elseif typeof(AIConfig) == "table" then
		Config = AIConfig
	end

	if not Runner or not Config then
		return
	end

	AIService:PrepareMob(Character)
	Knit.GetService("WaterService"):TrackNPC(Character)

	local Runner = Runner:Clone()
	Runner.Name = "Runner"
	Runner.Parent = Character

	local Health = Character:FindFirstChild("Health")
	if Health then
		Health.Enabled = true
	end
	local Config = if typeof(AIConfig) == "string" then require(Config) else Config

	local OutgoingDamageMultiplier = Config.OutgoingDamageMultiplier
	if typeof(OutgoingDamageMultiplier) == "number" and OutgoingDamageMultiplier >= 0
		and OutgoingDamageMultiplier < math.huge then
		Character:SetAttribute("OutgoingDamageMultiplier", OutgoingDamageMultiplier)
	end

	local TotalLifes = 0
	for _, Life in Config.Lifes do
		TotalLifes += 1
	end

	if Job then
		Character:SetAttribute("Job", Job)
	end

	Character:SetAttribute("MaxHealth", Config.Lifes[tostring(TotalLifes)].Health or 100)
	Character:SetAttribute("Health", Character:GetAttribute("MaxHealth"))
	Character:SetAttribute("TotalLifes", TotalLifes)
	Character:SetAttribute("Lifes", TotalLifes)
	ConfigureRunning(Character, Config.Lifes[tostring(TotalLifes)])

	Character:GetAttributeChangedSignal("Lifes"):Connect(function()
		local LifeData = Config.Lifes[tostring(Character:GetAttribute("Lifes"))]
		ConfigureRunning(Character, LifeData)
		if LifeData then
			Character:SetAttribute("MaxHealth", LifeData.Health or 100)
			Character:SetAttribute("Health", Character:GetAttribute("MaxHealth"))
		end
	end)

	task.spawn(function()
		require(Runner).Start(Config)
		Runner:SetAttribute("Enabled", true)
	end)
end

-- Spawns an enemy from EnemyCatalog with its AI already running. LayerId defaults to the public world.
function AIService:SpawnEnemy(EnemyName: string, Location: CFrame, LayerId: number?): Model?
	local Enemy = EnemyCatalog.Enemies[EnemyName]
	if not Enemy then
		return nil
	end

	local Mob = MobService:SpawnMob(Enemy.Model, Location, Enemy.Config, LayerId)
	if not Mob then
		return nil
	end

	AIService:AddAI(Mob, Enemy.Runner, Enemy.Config)

	return Mob
end

function AIService.KnitInit()
	LayerService = Knit.GetService("LayerService")
	MobService = Knit.GetService("MobService")
end

function AIService.KnitStart()
	AIService:ManageActivity()
end

return AIService
