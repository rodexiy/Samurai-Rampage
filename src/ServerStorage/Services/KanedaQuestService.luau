local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local GuardConfig = require(ServerStorage.Services.Services.AIService.Configs.Guard)

local KanedaQuestService = Knit.CreateService({
	Name = "KanedaQuestService",
	Client = {
		AttackScene = Knit.CreateSignal(),
		OpenGate = Knit.CreateSignal(),
	},
})

local QUEST = "AttackOnMibu"
local QUEST_ASSETS = "KanedaQuest"
local TITLE = "The Attack on Mibu"
local BANDITS = 3
local MAX_DISTANCE = 400
local SMOKE_DURATION = 30 * 60
local GUARD_SIGHT_DISTANCE = GuardConfig.Duty.SightDistance
local ATTACK_SCENE_SECONDS = 3
local TURN_SECONDS = 0.75
local GATE_OPENING_WINDOW = 35

type Attempt = {
	Player: Player,
	Character: Model,
	PreviousLayer: number,
	Layer: number?,
	RunningVillager: Model?,
	Remaining: { [Model]: boolean },
	Kills: number,
	Accepted: boolean,
	PreviewCurrent: (() -> boolean)?,
	Ready: boolean,
	Death: RBXScriptConnection?,
}

local Attempts: { [Player]: Attempt } = {}
local GatePasses: { [Player]: Folder } = {}
local GateConnections: { [Player]: RBXScriptConnection } = {}
local GateBlockers: { BasePart } = {}
local Kaneda: Model?
local QuestAssets: Folder?
local Center: BasePart?
local Region: BasePart?

local AIService
local CrimeService
local DataService
local DialogService
local LayerService
local MobService
local NpcChatterService
local NpcPathService
local ObjectiveService
local QuestService

local function InVillage(Position: Vector3): boolean
	local Bounds = Region
	if not Bounds then
		return false
	end

	local Point = Bounds.CFrame:PointToObjectSpace(Position)
	local Half = Bounds.Size * 0.5
	return math.abs(Point.X) <= Half.X and math.abs(Point.Y) <= Half.Y and math.abs(Point.Z) <= Half.Z
end

local function CanContinue(Attempt: Attempt): boolean
	local Character = Attempt.Character
	local Root = Character.PrimaryPart
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	return Attempt.Player.Parent == Players and Attempt.Player.Character == Character
		and not Character:GetAttribute("Died") and Humanoid ~= nil and Humanoid.Health > 0
		and Root ~= nil and Center ~= nil and (Root.Position - Center.Position).Magnitude <= MAX_DISTANCE
		and not InVillage(Root.Position)
end

local function EndPrivateLayer(Attempt: Attempt)
	local Layer = Attempt.Layer
	if not Layer then
		return
	end

	Attempt.Layer = nil
	if Attempt.RunningVillager and Attempt.RunningVillager.Parent then
		NpcPathService:Cancel(Attempt.RunningVillager)
	end
	if Attempt.Player.Parent == Players and LayerService:LayerExists(Attempt.PreviousLayer) then
		LayerService:SetLayer(Attempt.Player, Attempt.PreviousLayer, true)
	end
	LayerService:DestroyLayer(Layer)
	table.clear(Attempt.Remaining)
end

local function FinishAttack(Attempt: Attempt)
	Attempt.Ready = true
	EndPrivateLayer(Attempt)
	ObjectiveService:AddObjective(Attempt.Player, QUEST, {{ Name = "Talk to Kaneda", TargetAmount = 1, CurrentAmount = 0 }}, TITLE, false)
end

local function RecordKill(Attempt: Attempt, Bandit: Model)
	local Player = Attempt.Player
	if Attempts[Player] ~= Attempt or not Attempt.Remaining[Bandit] then
		return
	end
	if not CanContinue(Attempt) then
		KanedaQuestService:Cancel(Player)
		return
	end

	Attempt.Remaining[Bandit] = nil
	Attempt.Kills += 1
	if Attempt.Accepted then
		ObjectiveService:UpdateProgress(Player, QUEST, 1, 1)
		if Attempt.Kills == BANDITS then
			FinishAttack(Attempt)
		end
	end
end

local function StreamForPlayer(Model: Model, Player: Player)
	Model.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	Model:AddPersistentPlayer(Player)
end

local function SpawnVillager(Attempt: Attempt, Spawn: BasePart): Model
	local Villager = assert(MobService:CreateMob("KaisoraVillager", "KaisoraVillager", Attempt.Layer), "Missing villager rig")
	assert(Attempts[Attempt.Player] == Attempt, "Kaneda attempt ended while spawning villagers")
	Villager.Name = "Villager"
	Villager:SetAttribute("ForceField", true)
	Villager:SetAttribute("NoRewards", true)
	Villager:SetAttribute("HideTopDisplay", true)
	Villager:SetAttribute("NpcCanRun", true)
	Villager:SetAttribute("RunningWalkSpeed", 19)
	Villager:PivotTo(Spawn.CFrame + Vector3.yAxis * 2.5)
	for _, Billboard in Villager:QueryDescendants("BillboardGui") do
		Billboard:Destroy()
	end
	StreamForPlayer(Villager, Attempt.Player)
	Villager:AddTag("Entity")
	Villager.Parent = workspace
	return Villager
end

local function SpawnAttack(Attempt: Attempt, Assets: Folder, Guard: Model, Layer: number)
	local Spawns = Assets.Spawns
	local BanditSpawns = Spawns.Bandit:QueryDescendants("BasePart")
	assert(#BanditSpawns == BANDITS, "AttackOnMibu requires three bandit spawns")

	local House = Instance.new("Model")
	House.Name = "KanedaAttackEffects"
	Assets.House:Clone().Parent = House
	StreamForPlayer(House, Attempt.Player)
	assert(LayerService:RegisterTemporaryEntity(House, Layer), "Could not register Kaneda's attack effects")
	House.Parent = workspace

	local Running = SpawnVillager(Attempt, Spawns.Villager.RunningToMibu :: BasePart)
	local Afraid = SpawnVillager(Attempt, Spawns.Villager.Fear :: BasePart)
	Attempt.RunningVillager = Running
	local Fear = ReplicatedStorage.Assets.Animations.KanedaQuest.Fear :: Animation
	Afraid:SetAttribute("RoutineAnimation", Fear.AnimationId)
	Afraid:SetAttribute("RoutineAnimationStartedAt", workspace:GetServerTimeNow())
	Afraid:SetAttribute("RoutineAnimationLooped", true)

	for _, Spawn in BanditSpawns do
		local Bandit = assert(AIService:SpawnEnemy("Bandit", (Spawn :: BasePart).CFrame + Vector3.yAxis * 2.5, Layer), "Missing bandit rig")
		assert(Attempts[Attempt.Player] == Attempt, "Kaneda attempt ended while spawning bandits")
		Bandit:SetAttribute("NoRewards", true)
		StreamForPlayer(Bandit, Attempt.Player)
		Attempt.Remaining[Bandit] = true
		Bandit:GetAttributeChangedSignal("Died"):Connect(function()
			if Bandit:GetAttribute("Died") then
				RecordKill(Attempt, Bandit)
			end
		end)
		local Humanoid = Bandit:FindFirstChildWhichIsA("Humanoid")
		if Humanoid then
			Humanoid.Died:Once(function()
				RecordKill(Attempt, Bandit)
			end)
		end
	end

	task.spawn(function()
		NpcPathService:WalkToPosition(Running, Guard:GetPivot().Position - Guard:GetPivot().RightVector * 3, function(): boolean
			return Attempts[Attempt.Player] == Attempt and Attempt.Layer == Layer
		end, true)
	end)
end

local function UpdateGatePass(Player: Player)
	local Connection = GateConnections[Player]
	if Connection then
		Connection:Disconnect()
		GateConnections[Player] = nil
	end
	if GatePasses[Player] then
		GatePasses[Player]:Destroy()
		GatePasses[Player] = nil
	end

	local Character = Player.Character
	if not Character or not KanedaQuestService:HasAccess(Player) or #GateBlockers == 0 then
		return
	end

	local Pass = Instance.new("Folder")
	Pass.Name = "MibuGatePass"
	local function Exempt(Part: Instance)
		if Part:IsA("BasePart") then
			for _, Blocker in GateBlockers do
				local Constraint = Instance.new("NoCollisionConstraint")
				Constraint.Part0 = Blocker
				Constraint.Part1 = Part
				Constraint.Parent = Pass
			end
		end
	end
	for _, Part in Character:QueryDescendants("BasePart") do
		Exempt(Part)
	end
	Pass.Parent = Character
	GatePasses[Player] = Pass
	GateConnections[Player] = Character.DescendantAdded:Connect(Exempt)
end

function KanedaQuestService:IsGuard(Target: Model): boolean
	return Target == Kaneda
end

function KanedaQuestService:HasAccess(Player: Player): boolean
	local Data = DataService:GetData(Player)
	return Data ~= nil and Data.MibuVillageUnlocked == true
end

function KanedaQuestService:GetStage(Player: Player): string
	if self:HasAccess(Player) then
		return "Complete"
	end
	local Attempt = Attempts[Player]
	return if Attempt and Attempt.Accepted then (if Attempt.Ready then "Return" else "Attack") else "Offer"
end

function KanedaQuestService:CanOffer(Player: Player): boolean
	local Data = DataService:GetData(Player)
	return Kaneda ~= nil and Data ~= nil and not Data.MibuVillageUnlocked and not Data.Quest.Name
end

local function PrepareAttempt(Player: Player, PreviewCurrent: (() -> boolean)?): Attempt?
	local Character, Guard, Assets = Player.Character, Kaneda, QuestAssets
	local Previous = LayerService:GetLayer(Player)
	if not Character or not Guard or not Assets or not Previous or Attempts[Player] or KanedaQuestService:HasAccess(Player) then
		return nil
	end

	local Attempt: Attempt = {
		Player = Player, Character = Character, PreviousLayer = Previous, Remaining = {}, Kills = 0,
		Accepted = false, PreviewCurrent = PreviewCurrent, Ready = false,
	}
	if not CanContinue(Attempt) then
		return nil
	end

	local Layer = LayerService:CreateLayer(QUEST)
	Attempt.Layer = Layer
	Attempts[Player] = Attempt
	local Success = LayerService:SetLayer(Player, Layer)
	if not Success then
		KanedaQuestService:RemoveAttempt(Player)
		return nil
	end
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Attempt.Death = Humanoid.Died:Once(function()
			KanedaQuestService:Cancel(Player)
		end)
	end

	local Spawned, Reason = pcall(SpawnAttack, Attempt, Assets, Guard, Layer)
	if not Spawned and Attempts[Player] == Attempt then
		warn(`Could not spawn Kaneda's quest: {Reason}`)
		KanedaQuestService:RemoveAttempt(Player)
	end
	return if Spawned and Attempts[Player] == Attempt then Attempt else nil
end

function KanedaQuestService:PlayAttack(Player: Player, IsCurrent: () -> boolean): boolean
	local Guard = Kaneda
	if not Guard or not IsCurrent() or not self:CanOffer(Player) then
		return false
	end

	local Attempt = PrepareAttempt(Player, IsCurrent)
	if not Attempt then
		return false
	end
	self.Client.AttackScene:Fire(Player, "Turn", Guard, TURN_SECONDS)
	task.wait(ATTACK_SCENE_SECONDS - TURN_SECONDS)
	if Attempts[Player] ~= Attempt or not IsCurrent() then
		return false
	end
	self.Client.AttackScene:Fire(Player, "Return", Guard, TURN_SECONDS)
	return true
end

function KanedaQuestService:StartAttempt(Player: Player): boolean
	local Attempt = Attempts[Player] or PrepareAttempt(Player)
	if not Attempt or Attempt.Accepted or not CanContinue(Attempt) or (Attempt.PreviewCurrent and not Attempt.PreviewCurrent()) then
		return false
	end

	Attempt.Accepted = true
	Attempt.PreviewCurrent = nil
	if Attempt.Kills == BANDITS then
		FinishAttack(Attempt)
	else
		ObjectiveService:AddObjective(Player, QUEST, {{ Name = "Defeat 3 bandits", TargetAmount = BANDITS, CurrentAmount = Attempt.Kills }}, TITLE, false)
	end
	return true
end

function KanedaQuestService:RemoveAttempt(Player: Player)
	local Attempt = Attempts[Player]
	if Attempt then
		Attempts[Player] = nil
		if Attempt.Death then
			Attempt.Death:Disconnect()
		end
		EndPrivateLayer(Attempt)
	end
	if Attempt and Attempt.Accepted and Player.Parent == Players then
		ObjectiveService:ClearObjective(Player, QUEST, self:HasAccess(Player))
	end
end

function KanedaQuestService:Cancel(Player: Player)
	local Data = DataService:GetData(Player)
	local QuestName = Data and Data.Quest.Name
	if QuestName == QUEST or QuestName == "KanedaQuest" then
		QuestService:RemoveQuest(Player)
	else
		self:RemoveAttempt(Player)
	end
	if Kaneda then
		DialogService:CloseModelDialog(Player, Kaneda)
	end
end

function KanedaQuestService:Reset(Player: Player): boolean
	local Data = DataService:GetData(Player)
	if not Data then
		return false
	end

	Data.MibuVillageUnlocked = false
	self:Cancel(Player)
	Player:SetAttribute("MibuGateOpeningUntil", nil)
	Player:SetAttribute("MibuVillageUnlocked", false)
	Player:SetAttribute("KanedaSmokeUntil", nil)
	UpdateGatePass(Player)
	return true
end

function KanedaQuestService:Complete(Player: Player): boolean
	local Data = DataService:GetData(Player)
	local Attempt = Attempts[Player]
	if not Data or Data.Quest.Name ~= QUEST or not Attempt or not Attempt.Ready then
		return false
	end
	if not CanContinue(Attempt) then
		self:Cancel(Player)
		return false
	end

	local Now = workspace:GetServerTimeNow()
	local OpeningUntil = Now + GATE_OPENING_WINDOW
	local SmokeUntil = Now + SMOKE_DURATION
	Data.MibuVillageUnlocked = true
	Player:SetAttribute("MibuGateOpeningUntil", OpeningUntil)
	Player:SetAttribute("MibuVillageUnlocked", true)
	Player:SetAttribute("KanedaSmokeUntil", SmokeUntil)
	UpdateGatePass(Player)
	QuestService:CompleteQuest(Player, QUEST)
	self.Client.OpenGate:Fire(Player, Kaneda, OpeningUntil)
	DataService:Checkpoint(Player)

	task.delay(SMOKE_DURATION, function()
		if Player.Parent == Players and Player:GetAttribute("KanedaSmokeUntil") == SmokeUntil then
			Player:SetAttribute("KanedaSmokeUntil", nil)
		end
	end)
	return true
end

function KanedaQuestService:CharacterReady(Player: Player)
	local Data = DataService:GetData(Player)
	local QuestName = Data and Data.Quest.Name
	if (QuestName == QUEST or QuestName == "KanedaQuest") and not Attempts[Player] then
		QuestService:RemoveQuest(Player)
	end
	Player:SetAttribute("MibuVillageUnlocked", self:HasAccess(Player))
	UpdateGatePass(Player)
end

local function CheckVillage()
	local Intruders: { Model } = {}
	for _, Player in Players:GetPlayers() do
		local Attempt = Attempts[Player]
		if Attempt and Attempt.PreviewCurrent and not Attempt.PreviewCurrent() then
			KanedaQuestService:RemoveAttempt(Player)
		elseif Attempt and not CanContinue(Attempt) then
			KanedaQuestService:Cancel(Player)
		end

		local Character = Player.Character
		local Root = Character and Character.PrimaryPart
		if Character and Root and Character:GetAttribute("Loaded") and not Character:GetAttribute("Died")
			and InVillage(Root.Position) and DataService:IsDataLoaded(Player) and not KanedaQuestService:HasAccess(Player) then
			table.insert(Intruders, Character)
		end
	end
	if #Intruders == 0 then
		return
	end

	for _, Guard in NpcChatterService:GetMembers("MibuVillage", "Guard") do
		local Root = Guard.PrimaryPart
		if Guard ~= Kaneda and Root and not Guard:GetAttribute("Died") and not Guard:GetAttribute("Downed") then
			for _, Intruder in Intruders do
				local Offset = Intruder:GetPivot().Position - Root.Position
				if Offset:Dot(Root.CFrame.LookVector) > 0 and CrimeService:CanSee(Guard, Intruder, GUARD_SIGHT_DISTANCE) then
					CrimeService:ReportTrespass(Guard, Intruder)
				end
			end
		end
	end
end

function KanedaQuestService.KnitInit()
	AIService = Knit.GetService("AIService")
	CrimeService = Knit.GetService("CrimeService")
	DataService = Knit.GetService("DataService")
	DialogService = Knit.GetService("DialogService")
	LayerService = Knit.GetService("LayerService")
	MobService = Knit.GetService("MobService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcPathService = Knit.GetService("NpcPathService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	QuestService = Knit.GetService("QuestService")
end

function KanedaQuestService.KnitStart()
	local Assets = ReplicatedStorage:FindFirstChild("Assets")
	local Quests = Assets and Assets:FindFirstChild("Quests")
	local Templates = Quests and Quests:FindFirstChild(QUEST_ASSETS) :: Folder?
	if not Templates then
		return
	end

	local Npcs = workspace:FindFirstChild("NPCs")
	local Guard = Npcs and Npcs:FindFirstChild("Kaneda") :: Model?
	local Important = workspace:FindFirstChild("Important")
	local Doors = Important and Important:FindFirstChild("MibuVillageDoors")
	local Collision = Doors and Doors:FindFirstChild("ClosedCollision")
	local NamedRegions = ReplicatedStorage:FindFirstChild("NamedRegions")
	Region = NamedRegions and NamedRegions:FindFirstChild("Mibu Village") :: BasePart?
	Center = Templates:FindFirstChild("Center") :: BasePart?
	if not Guard or not Guard.PrimaryPart or not Doors or not Collision or not Region or not Center then
		warn("Kaneda quest is missing its Studio guard, gate collision, center or village region")
		return
	end

	for _, Name in { "LeftDoor", "RightDoor" } do
		local Door = Doors:FindFirstChild(Name)
		local Blocker = Collision:FindFirstChild(Name)
		if not Door or not Blocker or not Blocker:IsA("BasePart") then
			warn(`Missing Kaneda gate leaf or collision for {Name}`)
			return
		end
		table.insert(GateBlockers, Blocker)
	end
	for _, Blocker in GateBlockers do
		Blocker.CanCollide = true
		for _, Part in Doors[Blocker.Name]:QueryDescendants("BasePart") do
			local Visual = Part :: BasePart
			Visual.CanCollide, Visual.CanQuery, Visual.CanTouch = false, false, false
		end
	end

	Kaneda, QuestAssets = Guard, Templates
	Guard.PrimaryPart.Anchored = true
	Guard:SetAttribute("ForceField", true)
	local Runner = Guard:FindFirstChild("Runner")
	if Runner then
		Runner:SetAttribute("Enabled", false)
	end
	local Idle = ReplicatedStorage.Assets.Animations.KanedaQuest.Idle :: Animation
	Guard:SetAttribute("RoutineAnimation", Idle.AnimationId)
	Guard:SetAttribute("RoutineAnimationStartedAt", workspace:GetServerTimeNow())
	Guard:SetAttribute("RoutineAnimationLooped", true)

	Players.PlayerRemoving:Connect(function(Player: Player)
		if Attempts[Player] then
			KanedaQuestService:Cancel(Player)
		end
		if GateConnections[Player] then
			GateConnections[Player]:Disconnect()
			GateConnections[Player] = nil
		end
		GatePasses[Player] = nil
	end)

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed >= 0.2 then
			Elapsed = 0
			CheckVillage()
		end
	end)
end

return KanedaQuestService
