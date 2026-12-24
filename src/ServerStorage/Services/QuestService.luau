local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

local Knit = require(ReplicatedStorage.Packages.Knit)

local QuestService = Knit.CreateService({
	Name = "QuestService",
	Client = {
		CreateTargetBillboard = Knit.CreateSignal(),
		CreateTargetBillboardAtPosition = Knit.CreateSignal(),
		MoveTargetBillboard = Knit.CreateSignal(),
		RemoveTargetBillboard = Knit.CreateSignal(),
		StoryChanged = Knit.CreateSignal(),
		ShipwreckChanged = Knit.CreateSignal(),
		CleanShipwreckDebris = Knit.CreateSignal(),
	},
})

local AlertService
local ObjectiveService

local DataService
local LayerService
local InCombatService
local ReputationService

type QuestOptions = { PrivateLayer: boolean?, DisableCombat: boolean?, BlockPlayerDamage: boolean? }
type ActiveQuest = { Name: string, Options: QuestOptions, Layer: number?, PreviousLayer: number? }
local ActiveQuests: { [Player]: ActiveQuest } = {}

-- Targets on someone who walks around, by their title (see FollowTarget).
type Followed = { Model: Model, Position: Vector3 }
local FollowSeconds = 1
local FollowStep = 3
local FollowedTargets: { [Player]: { [string]: Followed } } = {}
local Following = false

local QuestsData: { [string]: any }?
local StoryStates: { [Player]: { [string]: any } } = {}
local LegacyQuestNames: { [string]: string } = { MinokichiWood = "GettingWood" }

function QuestService:PublishStory(Player: Player, State: { [string]: any }?)
	StoryStates[Player] = State
	self.Client.StoryChanged:Fire(Player, State)
end

function QuestService.Client:GetStory(Player: Player): { [string]: any }?
	return StoryStates[Player]
end

local function GetQuests(): { [string]: any }
	if not QuestsData then
		QuestsData = require(ServerStorage.Services.Index.Quests)
	end
	return QuestsData
end

function QuestService:RefreshOffers(Player: Player)
	local State = StoryStates[Player]
	local Data = DataService:GetData(Player)
	local Npcs = workspace:FindFirstChild("NPCs")
	if not Data or not Npcs or not Player.Character or not Player.Character:GetAttribute("Loaded")
		or (State and State.Name ~= "QuestOffers") then
		return
	end

	if Data.Quest.Name then
		if State then
			self:PublishStory(Player, nil)
		end
		return
	end

	local Targets = {}
	for _, Quest in GetQuests() do
		local Name = Quest.QuestGiver
		local Npc = Name and Npcs:FindFirstChild(Name) :: Model?
		if Npc and Quest.CanOffer(Player, Data) then
			table.insert(Targets, { Role = Name, Label = Name, Npc = true, Position = Npc:GetPivot().Position })
		end
	end

	self:PublishStory(Player, if #Targets > 0 then { Name = "QuestOffers", Targets = Targets } else nil)
end

function QuestService:GetQuestData(QuestName: string): any
	return GetQuests()[LegacyQuestNames[QuestName] or QuestName]
end

function QuestService.Client:GetShipwreckState(Player: Player): { Active: boolean, Cleaned: { [string]: boolean } }?
	return GetQuests().ShipwreckCleanup:GetState(Player)
end

local function NormalizeQuestName(Name: string): string
	return (Name:lower():gsub("%W", ""))
end

function QuestService:GetResettableQuestNames(): { string }
	local Names = {}
	for Name, Quest in GetQuests() do
		if Quest.Reset then
			table.insert(Names, Name)
		end
	end

	table.sort(Names)
	return Names
end

function QuestService:ResetQuest(Player: Player, QuestName: string): (boolean, string?)
	local Requested = NormalizeQuestName(QuestName)
	local Names = self:GetResettableQuestNames()
	for _, Name in Names do
		if NormalizeQuestName(Name) == Requested then
			local Quest = self:GetQuestData(Name)
			local Data = DataService:GetData(Player)
			if not Data then
				return false, "Player data is not loaded."
			end

			local Success, Reason = Quest.Reset(Player, Data)
			if Success then
				self:RefreshOffers(Player)
				DataService:Checkpoint(Player)
				return true, Name
			end
			return false, Reason
		end
	end

	return false, "Resettable quests: " .. table.concat(Names, ", ") .. "."
end

local function ClearOptions(Player: Player)
	local Active = ActiveQuests[Player]
	if not Active then
		return
	end

	ActiveQuests[Player] = nil
	local Layer = Active.Layer
	if Layer then
		local Previous = Active.PreviousLayer
		if Previous and LayerService:GetLayer(Player) == Layer and LayerService:LayerExists(Previous) then
			LayerService:SetLayer(Player, Previous, true)
		end
		LayerService:DestroyLayer(Layer)
	end
end

local function GetCombatBlock(Player: Player, Options: QuestOptions?): string?
	if Options and (Options.DisableCombat or Options.PrivateLayer) and Player:GetAttribute("InCombat") then
		return "Leave combat before starting this quest."
	end
	return nil
end

local function ApplyOptions(Player: Player, QuestName: string, Options: QuestOptions?): (boolean, string?)
	if not Options then
		return true
	end

	local Active = ActiveQuests[Player]
	if Active and Active.Name == QuestName and (not Active.Layer or Active.Layer == LayerService:GetLayer(Player)) then
		return true
	end

	local CombatBlock = GetCombatBlock(Player, Options)
	if CombatBlock then
		return false, CombatBlock
	end

	ClearOptions(Player)
	local PreviousLayer = LayerService:GetLayer(Player)
	local Layer: number?
	if Options.PrivateLayer then
		Layer = LayerService:CreateLayer(QuestName)
		local Success, Reason = LayerService:SetLayer(Player, Layer)
		if not Success then
			LayerService:DestroyLayer(Layer)
			return false, Reason
		end
	end

	ActiveQuests[Player] = { Name = QuestName, Options = Options, Layer = Layer, PreviousLayer = PreviousLayer }
	if Options.DisableCombat and Player.Character then
		InCombatService:SetInCombat(Player.Character, false)
	end
	return true
end

function QuestService:IsCombatDisabled(Player: Player): boolean
	local Active = ActiveQuests[Player]
	return Active ~= nil and Active.Options.DisableCombat == true
end

function QuestService:BlocksPlayerDamage(Character: Model, Attacker: Model): boolean
	if Character == Attacker then
		return false
	end

	local Player = Players:GetPlayerFromCharacter(Character)
	local Active = Player and ActiveQuests[Player]
	return Active ~= nil and Active.Options.BlockPlayerDamage == true
		and Players:GetPlayerFromCharacter(Attacker) ~= nil
end

function QuestService:CharacterReady(Player: Player)
	for _, Quest in GetQuests() do
		if Quest.CharacterReady then
			Quest:CharacterReady(Player)
		end
	end

	local Data = DataService:GetData(Player)
	local QuestName = Data and Data.Quest.Name
	local Quest = QuestName and self:GetQuestData(QuestName)
	if Quest then
		ApplyOptions(Player, QuestName, Quest.Options)
	elseif QuestName then
		self:RemoveQuest(Player)
	end

	self:RefreshOffers(Player)
end

function QuestService:Cleanup(Player: Player)
	ClearOptions(Player)
	for _, Quest in GetQuests() do
		if Quest.Cleanup then
			Quest:Cleanup(Player)
		end
	end
end

function QuestService:CreateTarget(Player: Player, Title: string, Parent: Instance, Options)
	QuestService.Client.CreateTargetBillboard:Fire(Player, Title, Parent, Options)
end

function QuestService:CreateTargetAtPosition(Player: Player, Title: string, Position: Vector3, Options)
	QuestService.Client.CreateTargetBillboardAtPosition:Fire(Player, Title, Position, Options)
end

local function UpdateFollowed()
	for Player, Targets in FollowedTargets do
		for Title, Target in Targets do
			local Position = Target.Model:GetPivot().Position
			if Target.Model:IsDescendantOf(workspace) and (Position - Target.Position).Magnitude >= FollowStep then
				Target.Position = Position
				QuestService.Client.MoveTargetBillboard:Fire(Player, Title, Position)
			end
		end
	end

	if next(FollowedTargets) then
		task.delay(FollowSeconds, UpdateFollowed)
	else
		Following = false
	end
end

-- The tag that lets a client find Model once it exists there; a far away one cannot be sent by reference.
local function GetFollowTag(Model: Model): string
	local Tag = Model:GetAttribute("FollowTag") :: string?
	if not Tag then
		Tag = "Follow_" .. HttpService:GenerateGUID(false)
		Model:SetAttribute("FollowTag", Tag)
		Model:AddTag(Tag)
	end
	return Tag :: string
end

-- A target on someone who may be too far away to exist on the player's client: until they do, it is placed
-- where they are and moves with them. Once they do, the client keeps it on them.
function QuestService:FollowTarget(Player: Player, Title: string, Model: Model, Options: { [string]: any }?)
	local Position = Model:GetPivot().Position
	local Targets = FollowedTargets[Player] or {}
	Targets[Title] = { Model = Model, Position = Position }
	FollowedTargets[Player] = Targets
	local TargetOptions = if Options then table.clone(Options) else {}
	TargetOptions.FollowTag = GetFollowTag(Model)
	self:CreateTargetAtPosition(Player, Title, Position, TargetOptions)

	if not Following then
		Following = true
		task.delay(FollowSeconds, UpdateFollowed)
	end
end

function QuestService:RemoveTarget(Player: Player, Title: string)
	local Targets = FollowedTargets[Player]
	if Targets then
		Targets[Title] = nil
		if not next(Targets) then
			FollowedTargets[Player] = nil
		end
	end
	QuestService.Client.RemoveTargetBillboard:Fire(Player, Title)
end

function QuestService:MeetRequirements(_Player: Player, QuestName: string): boolean
	return self:GetQuestData(QuestName) ~= nil
end

function QuestService:CanAbandonQuest(Player: Player)
	local PlayerData = DataService:GetData(Player)
	local Quest = PlayerData and PlayerData.Quest
	local QuestName = Quest and Quest.Name
	local QuestData = QuestName and QuestService:GetQuestData(QuestName)

	return not QuestData or QuestData.CanAbandon ~= false
end

function QuestService:GiveQuest(Player: Player, QuestName: string, ...: any): (boolean, string?)
	local Quest = self:GetQuestData(QuestName)
	if not Quest or not self:CanAbandonQuest(Player) then
		return false
	end

	local PlayerData = DataService:GetData(Player)
	if not PlayerData then
		return false
	end

	local CombatBlock = GetCombatBlock(Player, Quest.Options)
	if CombatBlock then
		AlertService:AlertPlayer(Player, CombatBlock, "Warn")
		return false
	end

	self:RemoveQuest(Player)
	local Applied, Reason = ApplyOptions(Player, QuestName, Quest.Options)
	if not Applied then
		AlertService:AlertPlayer(Player, Reason or "Could not prepare the quest.", "Warn")
		return false
	end

	PlayerData.Quest = {
		Name = QuestName,
	}

	local Started, Failure = QuestService:CallQuestFunction(Player, "OnStart", ...)
	if not Started then
		QuestService:RemoveQuest(Player)
		return false, Failure
	else
		Player:SetAttribute("HasQuest", true)
		self:RefreshOffers(Player)
	end

	return true
end

function QuestService:RemoveQuest(Player: Player)
	ClearOptions(Player)

	local PlayerData = DataService:GetData(Player)
	if not PlayerData then
		return
	end

	local Previous = PlayerData.Quest
	local Quest = Previous and Previous.Name and self:GetQuestData(Previous.Name)
	if Previous then
		if Previous.TargetName then
			QuestService:RemoveTarget(Player, Previous.TargetName)
		end
		if Previous.Name then
			QuestService:RemoveTarget(Player, Previous.Name)
		end
	end

	PlayerData.Quest = {}
	Player:SetAttribute("HasQuest", false)
	if Quest and Quest.OnRemove then
		Quest.OnRemove(Player, Previous)
	end

	-- Completion callbacks finish updating the NPC's state after removing the quest.
	task.defer(QuestService.RefreshOffers, QuestService, Player)
end

function QuestService:CompleteQuest(Player: Player, QuestName: string)
	local Data = DataService:GetData(Player)
	if not Data or Data.Quest.Name ~= QuestName then
		return
	end

	self:RemoveQuest(Player)
	ReputationService:RecordAction(Player, "QuestCompleted")
end

function QuestService:AbandonQuest(Player: Player)
	if not QuestService:CanAbandonQuest(Player) then
		AlertService:AlertPlayer(Player, "You cannot abandon this story mission.", "Error")
		return false
	end

	QuestService:CallQuestFunction(Player, "Cancel")
	QuestService:RemoveQuest(Player)
	ObjectiveService:ClearObjectives(Player)
	return true
end
function QuestService.Client:AbandonQuest(Player: Player)
	return self.Server:AbandonQuest(Player)
end

function QuestService:CallQuestFunction(Player: Player, FunctionName: string, ...: any)
	if not Player or not Player:IsA("Player") then
		return false
	end

	local PlayerData = DataService:GetData(Player)
	local Quest = PlayerData and PlayerData.Quest
	if not Quest or not Quest.Name then
		return
	end
	local QuestName = Quest.Name
	local QuestData = QuestService:GetQuestData(QuestName)

	if not QuestData or not QuestData[FunctionName] then
		return false
	end

	return QuestData[FunctionName](Player, ...)
end

function QuestService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	DataService = Knit.GetService("DataService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	LayerService = Knit.GetService("LayerService")
	InCombatService = Knit.GetService("InCombatService")
	ReputationService = Knit.GetService("ReputationService")

	for _, Quest in GetQuests() do
		if Quest.Init then
			Quest.Init()
		end
	end
end

function QuestService.KnitStart()
	for _, Quest in GetQuests() do
		if Quest.Start then
			Quest.Start()
		end
	end

	QuestService.Client.CleanShipwreckDebris:Connect(function(Player: Player, Id: string)
		GetQuests().ShipwreckCleanup:Clean(Player, Id)
	end)

	Players.PlayerRemoving:Connect(function(Player: Player)
		ClearOptions(Player)
		StoryStates[Player] = nil
		FollowedTargets[Player] = nil
	end)
end

return QuestService
