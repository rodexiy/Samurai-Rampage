local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

local Knit = require(ReplicatedStorage.Packages.Knit)

local QuestService = Knit.CreateService({
	Name = "QuestService",
	Client = {
		CreateTargetBillboard = Knit.CreateSignal(),
		CreateTargetBillboardAtPosition = Knit.CreateSignal(),
		RemoveTargetBillboard = Knit.CreateSignal(),
		StoryChanged = Knit.CreateSignal(),
	},
})

local AlertService
local ObjectiveService

local DataService

local QuestsData: { [string]: any }?
local StoryStates: { [Player]: { [string]: any } } = {}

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
	return GetQuests()[QuestName]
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

function QuestService:CharacterReady(Player: Player)
	for _, Quest in GetQuests() do
		if Quest.CharacterReady then
			Quest:CharacterReady(Player)
		end
	end
	self:RefreshOffers(Player)
end

function QuestService:Cleanup(Player: Player)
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

function QuestService:RemoveTarget(Player: Player, Title: string)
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

function QuestService:GiveQuest(Player: Player, QuestName: string, ...)
	if not QuestService:MeetRequirements(Player, QuestName) then
		return false
	end
	if not self:CanAbandonQuest(Player) then
		return false
	end

	QuestService:RemoveQuest(Player)

	local PlayerData = DataService:GetData(Player)

	if PlayerData.Quest.Name ~= nil then
		AlertService:AlertPlayer(Player, "You already have an objective.", "Error")
		return false
	end
	PlayerData.Quest = {
		Name = QuestName,
	}

	local callback = QuestService:CallQuestFunction(Player, "OnStart", ...)
	if not callback then
		QuestService:RemoveQuest(Player)
		return false
	else
		Player:SetAttribute("HasQuest", true)
		self:RefreshOffers(Player)
	end

	return true
end

function QuestService:RemoveQuest(Player: Player)
	local PlayerData = DataService:GetData(Player)
	if not PlayerData then
		return
	end

	if PlayerData.Quest then
		if PlayerData.Quest.TargetName then
			QuestService:RemoveTarget(Player, PlayerData.Quest.TargetName)
		end
		if PlayerData.Quest.Name then
			QuestService:RemoveTarget(Player, PlayerData.Quest.Name)
		end
	end

	PlayerData.Quest = {}
	Player:SetAttribute("HasQuest", false)
	-- Completion callbacks finish updating the NPC's state after removing the quest.
	task.defer(QuestService.RefreshOffers, QuestService, Player)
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

	Players.PlayerRemoving:Connect(function(Player: Player)
		StoryStates[Player] = nil
	end)
end

return QuestService
