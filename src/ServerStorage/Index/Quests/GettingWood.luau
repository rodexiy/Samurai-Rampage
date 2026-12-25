local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local QuestName = "GettingWood"
local NpcName = "Minokichi"
local Wood = "WoodLog"
local Amount = 20
local Axe = "Axe"
local Objectives = {
	Collect = "Collect Wood Logs",
	Deliver = "Deliver the logs to Minokichi",
}

type QuestState = { Name: string, LoanId: string?, Collected: number?, Completed: boolean? }

local Quest = { Name = QuestName, QuestGiver = NpcName }
local DataService, QuestService, InventoryService, ItemService, CraftingService, ObjectiveService, AlertService
local Published: { [Player]: number } = {}

local function FindNpc(): Model?
	local Npcs = workspace:FindFirstChild("NPCs")
	local Npc = Npcs and Npcs:FindFirstChild(NpcName)
	return if Npc and Npc:IsA("Model") then Npc else nil
end

local function IsAwake(Npc: Model?): boolean
	return Npc ~= nil and Npc:GetAttribute("RoutineActivity") ~= "Sleeping"
end

local function GetState(Player: Player): QuestState?
	local Data = DataService:GetData(Player)
	local State = Data and Data.Quest
	return if State and State.Name == QuestName then State else nil
end

local function GetAmount(Player: Player, State: QuestState): number
	local Logs = InventoryService:GetPlayerItemByName(Player, Wood)
	return math.min(State.Collected or 0, if Logs then Logs.Stack else 0, Amount)
end

local function PublishTarget(Player: Player, Ready: boolean)
	local Targets = {}
	local Npc = FindNpc()
	if Ready and Npc and IsAwake(Npc) then
		table.insert(Targets, { Role = NpcName, Label = NpcName, Position = Npc:GetPivot().Position, Npc = true })
	end
	QuestService:PublishStory(Player, { Name = QuestName, Targets = Targets })
end

local function RefreshProgress(Player: Player)
	local State = GetState(Player)
	if not State or State.Collected == nil then
		return
	end

	local Count = GetAmount(Player, State)
	local Previous = Published[Player]
	if Count == Previous then
		return
	end

	Published[Player] = Count
	local Ready = Count == Amount
	if Previous == nil or Ready ~= (Previous == Amount) then
		ObjectiveService:AddObjective(Player, QuestName, {
			{
				Name = if Ready then Objectives.Deliver else Objectives.Collect,
				CurrentAmount = if Ready then 0 else Count,
				TargetAmount = if Ready then 1 else Amount,
			},
		}, QuestName, true)
		PublishTarget(Player, Ready)
	else
		ObjectiveService:UpdateProgress(Player, QuestName, 1, Count - Previous)
	end
end

function Quest.CanOffer(_Player: Player, Data: { [string]: any }): boolean
	return Data.Quest.Name == nil and not Data.NPCs.MinokichiWoodComplete and IsAwake(FindNpc())
end

function Quest.GetDialogStep(Player: Player): string?
	if not IsAwake(FindNpc()) then
		return nil
	end

	local State = GetState(Player)
	if State then
		return if GetAmount(Player, State) == Amount then "Deliver" else "Collect"
	end

	local Data = DataService:GetData(Player)
	return if Data and Quest.CanOffer(Player, Data) then "Offer" else nil
end

function Quest.HasAxe(Player: Player): boolean
	return InventoryService:GetRawPlayerItemByName(Player, Axe) ~= nil
end

function Quest.OnStart(Player: Player): (boolean, string?)
	local State = GetState(Player)
	if not State then
		return false
	end

	if not Quest.HasAxe(Player) then
		local Loan = ItemService:CreateItem(Axe, 1)
		Loan.QuestLoan = true
		local _, LoanId = InventoryService:GiveItemToPlayer(Player, Loan)
		if not LoanId then
			return false, "NoRoomForAxe"
		end

		State.LoanId = LoanId
		local Slot = InventoryService:GetAvailableHotbarIndex(Player)
		if Slot then
			InventoryService:EquipToHotbar(Player, LoanId, Slot)
		end
	end

	State.Collected = 0
	RefreshProgress(Player)
	return true
end

function Quest.Accept(Player: Player): (boolean, string?)
	if Quest.GetDialogStep(Player) ~= "Offer" then
		return false
	end
	return QuestService:GiveQuest(Player, QuestName)
end

function Quest.CollectResource(Player: Player, ItemName: string, Count: number)
	local State = GetState(Player)
	if ItemName ~= Wood or not State then
		return
	end

	State.Collected = math.min((State.Collected or 0) + Count, Amount)
	RefreshProgress(Player)
end

function Quest.Deliver(Player: Player): boolean
	local State = GetState(Player)
	local LoanId = State and State.LoanId
	if not State or Quest.GetDialogStep(Player) ~= "Deliver" then
		return false
	end

	local Loan = LoanId and InventoryService:GetRawPlayerStack(Player, LoanId)
	if not Loan and not Quest.HasAxe(Player) then
		local Added = InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(Axe, 1))
		if Added == 0 then
			AlertService:AlertPlayer(Player, "Not enough backpack space.", "Error")
			return false
		end
	end

	local Removed = InventoryService:RemoveItemFromPlayer(Player, Wood, Amount)
	if Removed ~= Amount then
		return false
	end

	local Data = DataService:GetData(Player)
	if Loan then
		Loan.QuestLoan = nil
	end
	State.Completed = true
	Data.NPCs.MinokichiWoodComplete = true
	if not table.find(Data.UnlockedBlueprints, Axe) then
		CraftingService:UnlockBlueprint(Player, Axe)
	end
	QuestService:CompleteQuest(Player, QuestName)
	InventoryService:UpdateUI(Player, true)
	DataService:Checkpoint(Player)
	return true
end

function Quest.OnRemove(Player: Player, State: QuestState)
	local LoanId = State.LoanId
	if LoanId and not State.Completed then
		local Loan = InventoryService:GetRawPlayerStack(Player, LoanId)
		if Loan and Loan.QuestLoan then
			InventoryService:RemoveItemFromPlayer(Player, Axe, 1, false, LoanId)
		end
	end

	if Published[Player] ~= nil then
		Published[Player] = nil
		ObjectiveService:ClearObjective(Player, QuestName, State.Completed)
		QuestService:PublishStory(Player, nil)
	end
end

function Quest.PlayerLeaving(Player: Player)
	QuestService:RemoveQuest(Player)
end

function Quest.Reset(Player: Player, Data: { [string]: any }): boolean
	if Data.Quest.Name == QuestName or Data.Quest.Name == "MinokichiWood" then
		QuestService:RemoveQuest(Player)
	end
	Data.NPCs.MinokichiWoodComplete = nil
	return true
end

local function WatchNpc(Npc: Model)
	local Awake = IsAwake(Npc)
	Npc:GetAttributeChangedSignal("RoutineActivity"):Connect(function()
		local Updated = IsAwake(Npc)
		if Awake == Updated then
			return
		end

		Awake = Updated
		for _, Player in Players:GetPlayers() do
			if Published[Player] == Amount then
				PublishTarget(Player, true)
			else
				QuestService:RefreshOffers(Player)
			end
		end
	end)
end

function Quest.Init()
	DataService = Knit.GetService("DataService")
	QuestService = Knit.GetService("QuestService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	CraftingService = Knit.GetService("CraftingService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	AlertService = Knit.GetService("AlertService")
end

function Quest.Start()
	InventoryService.Changed:Connect(RefreshProgress)
	local Npc = FindNpc()
	if Npc then
		WatchNpc(Npc)
	end
end

return Quest
