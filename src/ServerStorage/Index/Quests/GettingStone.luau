local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local QuestName = "GettingStone"
local NpcName = "Kotetsu"
local Pickaxe = "Pickaxe"
local Stone = "Stone"
local StoneTarget = 25
local RockMarkerCount = 3
local RockMarkerInterval = 0.5
local Objectives = {
	Collect = "Collect Stone",
	Return = "Return to Kotetsu",
}

type QuestState = { Name: string, Collected: number?, Mined: number?, LoanId: string? }
type MarkerState = { Rocks: { Model }? }

local Quest = { Name = QuestName, QuestGiver = NpcName }
local DataService, QuestService, InventoryService, ItemService, CraftingService, ObjectiveService, ResourceService
local MiningPlayers: { [Player]: MarkerState } = {}

local function FindKotetsu(): Model?
	local Npcs = workspace:FindFirstChild("NPCs")
	local Npc = Npcs and Npcs:FindFirstChild(NpcName)
	return if Npc and Npc:IsA("Model") then Npc else nil
end

local function GetState(Player: Player): QuestState?
	local Data = DataService:GetData(Player)
	local State = Data and Data.Quest
	return if State and State.Name == QuestName then State else nil
end

local function GetNearestRocks(Player: Player, RockLocations: { [Model]: Vector3 }): { Model }
	local Character = Player.Character
	if not Character or not Character.PrimaryPart or Character:GetAttribute("Died") then
		return {}
	end

	local Origin = Character.PrimaryPart.Position
	local RealmId = if Character:GetAttribute("InRealm") then Player.UserId else nil
	local Closest: { Model } = {}
	local Distances: { number } = {}
	for Rock, Position in RockLocations do
		if Rock:GetAttribute("RealmId") ~= RealmId then
			continue
		end

		local Offset = Position - Origin
		local Distance = Offset:Dot(Offset)
		local Index = #Distances + 1
		while Index > 1 and Distance < Distances[Index - 1] do
			Index -= 1
		end

		if Index <= RockMarkerCount then
			table.insert(Closest, Index, Rock)
			table.insert(Distances, Index, Distance)
			if #Closest > RockMarkerCount then
				table.remove(Closest)
				table.remove(Distances)
			end
		end
	end
	return Closest
end

local function RefreshRockMarkers(Player: Player, Markers: MarkerState, RockLocations: { [Model]: Vector3 })
	local Closest = GetNearestRocks(Player, RockLocations)
	local Previous = Markers.Rocks
	if Previous and #Previous == #Closest then
		local SameRocks = true
		for _, Rock in Closest do
			if not table.find(Previous, Rock) then
				SameRocks = false
				break
			end
		end
		if SameRocks then
			return
		end
	end

	Markers.Rocks = Closest
	local Targets = {}
	for Index, Rock in Closest do
		table.insert(Targets, { Role = "Rock" .. Index, Label = Stone, Position = RockLocations[Rock] })
	end
	QuestService:PublishStory(Player, { Name = QuestName, Targets = Targets })
end

local function PublishObjective(Player: Player, Collected: number)
	local Ready = Collected >= StoneTarget
	ObjectiveService:AddObjective(Player, QuestName, {
		{
			Name = if Ready then Objectives.Return else Objectives.Collect,
			CurrentAmount = if Ready then 0 else Collected,
			TargetAmount = if Ready then 1 else StoneTarget,
		},
	}, "Kotetsu's Forge", true)

	if not Ready then
		local Markers: MarkerState = {}
		MiningPlayers[Player] = Markers
		RefreshRockMarkers(Player, Markers, ResourceService:GetRockLocations())
		return
	end

	MiningPlayers[Player] = nil
	local Targets = {}
	local Npc = FindKotetsu()
	if Npc then
		table.insert(Targets, { Role = NpcName, Label = NpcName, Position = Npc:GetPivot().Position, Npc = true })
	end
	QuestService:PublishStory(Player, { Name = QuestName, Targets = Targets })
end

function Quest.CanOffer(_Player: Player, Data: { [string]: any }): boolean
	return Data.Quest.Name == nil and Data.NPCs.KotetsuMiningComplete ~= true and FindKotetsu() ~= nil
end

function Quest.GetDialogStep(Player: Player): string?
	local State = GetState(Player)
	if State then
		return if (State.Collected or 0) >= StoneTarget then "Return" else "Mine"
	end

	local Data = DataService:GetData(Player)
	return if Data and Quest.CanOffer(Player, Data) then "Offer" else nil
end

local function GiveLoanIfNeeded(Player: Player, State: QuestState): boolean
	if InventoryService:GetRawPlayerItemByName(Player, Pickaxe) then
		return true
	end

	local Loan = ItemService:CreateItem(Pickaxe, 1)
	Loan.QuestLoan = true
	local _, LoanId = InventoryService:GiveItemToPlayer(Player, Loan)
	if not LoanId then
		return false
	end

	State.LoanId = LoanId
	local Slot = InventoryService:GetAvailableHotbarIndex(Player)
	if Slot then
		InventoryService:EquipToHotbar(Player, LoanId, Slot)
	end
	return true
end

function Quest.OnStart(Player: Player): (boolean, string?)
	local State = GetState(Player)
	if not State then
		return false
	end
	if not GiveLoanIfNeeded(Player, State) then
		return false, "NoRoomForPickaxe"
	end

	State.Collected = 0
	PublishObjective(Player, 0)
	return true
end

function Quest.Accept(Player: Player): (boolean, string?)
	if Quest.GetDialogStep(Player) ~= "Offer" then
		return false
	end
	return QuestService:GiveQuest(Player, QuestName)
end

function Quest.BorrowPickaxe(Player: Player): boolean
	local State = GetState(Player)
	return State ~= nil and (State.Collected or 0) < StoneTarget and GiveLoanIfNeeded(Player, State)
end

function Quest.CollectResource(Player: Player, ItemName: string, Amount: number)
	if ItemName ~= Stone or Amount <= 0 then
		return
	end

	local State = GetState(Player)
	if not State or State.Collected == nil or State.Collected >= StoneTarget then
		return
	end

	local Collected = math.min(State.Collected + Amount, StoneTarget)
	State.Collected = Collected
	if Collected == StoneTarget then
		PublishObjective(Player, Collected)
	else
		ObjectiveService:UpdateProgress(Player, QuestName, 1, Amount)
	end
end

function Quest.Finish(Player: Player): (boolean, string?)
	local Data = DataService:GetData(Player)
	local State = GetState(Player)
	if not Data or not State or Data.NPCs.KotetsuMiningComplete or (State.Collected or 0) < StoneTarget then
		return false
	end

	local Loan = State.LoanId and InventoryService:GetRawPlayerStack(Player, State.LoanId)
	if Loan and Loan.Name == Pickaxe and Loan.QuestLoan then
		Loan.QuestLoan = nil
		InventoryService:UpdateUI(Player, true)
	else
		local Added = InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(Pickaxe, 1))
		if Added == 0 then
			return false, "NoRoomForPickaxe"
		end
	end

	Data.NPCs.KotetsuMiningComplete = true
	if not table.find(Data.UnlockedBlueprints, Pickaxe) then
		CraftingService:UnlockBlueprint(Player, Pickaxe)
	end
	QuestService:CompleteQuest(Player, QuestName)
	DataService:Checkpoint(Player)
	return true
end

function Quest.OnRemove(Player: Player, State: QuestState)
	MiningPlayers[Player] = nil
	local LoanId = State.LoanId
	local Loan = LoanId and InventoryService:GetRawPlayerStack(Player, LoanId)
	if Loan and Loan.Name == Pickaxe and Loan.QuestLoan then
		InventoryService:RemoveItemFromPlayer(Player, Pickaxe, 1, false, LoanId)
	end

	if State.Collected ~= nil or State.Mined ~= nil then
		local Data = DataService:GetData(Player)
		ObjectiveService:ClearObjective(Player, QuestName, Data ~= nil and Data.NPCs.KotetsuMiningComplete == true)
		QuestService:PublishStory(Player, nil)
	end
end

function Quest:CharacterReady(Player: Player)
	local State = GetState(Player)
	if not State then
		return
	end

	if State.Collected == nil then
		-- Older saves tracked broken rocks, so recover progress from Stone still in the backpack.
		local Item = if (State.Mined or 0) > 0 then InventoryService:GetPlayerItemByName(Player, Stone) else nil
		State.Collected = math.min(if Item then Item.Stack else 0, StoneTarget)
		State.Mined = nil
	end
	Player:SetAttribute("HasQuest", true)
	PublishObjective(Player, State.Collected)
end

function Quest:Cleanup(Player: Player)
	if GetState(Player) then
		QuestService:RemoveQuest(Player)
	end
end

function Quest.Reset(Player: Player, Data: { [string]: any }): boolean
	Quest:Cleanup(Player)
	Data.NPCs.KotetsuMiningComplete = nil
	return true
end

function Quest.Init()
	DataService = Knit.GetService("DataService")
	QuestService = Knit.GetService("QuestService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	CraftingService = Knit.GetService("CraftingService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	ResourceService = Knit.GetService("ResourceService")
end

function Quest.Start()
	Players.PlayerRemoving:Connect(function(Player: Player)
		MiningPlayers[Player] = nil
	end)

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		if next(MiningPlayers) == nil then
			return
		end

		Elapsed += DeltaTime
		if Elapsed < RockMarkerInterval then
			return
		end
		Elapsed %= RockMarkerInterval

		local RockLocations = ResourceService:GetRockLocations()
		for Player, Markers in MiningPlayers do
			RefreshRockMarkers(Player, Markers, RockLocations)
		end
	end)
end

return Quest
