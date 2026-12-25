local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local QUEST = "ShipwreckCleanup"
local BLUEPRINT = "FishingRod"
local NPC = "Kawashiri"
local Objectives = {
	Clean = "Clear the shipwreck debris",
	Return = "Return to Kawashiri",
}

type Progress = { Cleaned: { [string]: boolean }, Completed: boolean }
type State = { Active: boolean, Cleaned: { [string]: boolean } }

local Debris: { [string]: ProximityPrompt } = {}
local DebrisCount = 0
local DataService, QuestService, ObjectiveService, CraftingService, AlertService, PlaceService
local RenderService

local ShipwreckCleanup = { Name = QUEST, QuestGiver = NPC }

local function GetKawashiri(): Model?
	local Npcs = workspace:FindFirstChild("NPCs")
	return Npcs and Npcs:FindFirstChild(NPC) :: Model?
end

local function IsFishing(Npc: Model?): boolean
	return Npc ~= nil and Npc:GetAttribute("RoutineActivity") == "Fishing" and not Npc:GetAttribute("Died")
end

local function CanPlay(Data: any): boolean
	return Data ~= nil and Data.FirstMission.Stage == "Complete" and Data.SecondMission.Stage == "Complete"
		and DebrisCount > 0 and not PlaceService:IsTrading() and not PlaceService:IsHub() and not PlaceService:IsArena()
end

local function IsActive(Data: any): boolean
	return CanPlay(Data) and Data.Quest.Name == QUEST and not Data.ShipwreckCleanup.Completed
end

local function CountCleaned(Progress: Progress): number
	local Count = 0
	for Id in Debris do
		if Progress.Cleaned[Id] then
			Count += 1
		end
	end
	return Count
end

local function GetPlayerRoot(Player: Player): BasePart?
	local Character = Player.Character
	if Character and Character:GetAttribute("Loaded") and not Character:GetAttribute("Died")
		and not Character:GetAttribute("Downed") and not Character:GetAttribute("InRealm") then
		return Character.PrimaryPart
	end
	return nil
end

local function CanTalk(Player: Player, Npc: Model?): boolean
	local Root = GetPlayerRoot(Player)
	return Root ~= nil and Npc ~= nil and not Npc:GetAttribute("Died")
		and (Root.Position - Npc:GetPivot().Position).Magnitude <= 12
end

function ShipwreckCleanup.CanOffer(_Player: Player, Data: any): boolean
	return CanPlay(Data) and not Data.ShipwreckCleanup.Completed and Data.Quest.Name ~= QUEST
		and IsFishing(GetKawashiri())
end

function ShipwreckCleanup:CanTalkAboutFishing(Player: Player, Npc: Model?): boolean
	return Npc == GetKawashiri() and IsFishing(Npc) and CanPlay(DataService:GetData(Player))
end

function ShipwreckCleanup:CanAskForWork(Player: Player): boolean
	return self.CanOffer(Player, DataService:GetData(Player))
end

function ShipwreckCleanup:CanTurnIn(Player: Player, Npc: Model?): boolean
	local Data = DataService:GetData(Player)
	return Npc ~= nil and Npc == GetKawashiri() and IsActive(Data)
		and CountCleaned(Data.ShipwreckCleanup) == DebrisCount
end

function ShipwreckCleanup:GetState(Player: Player): State?
	local Data = DataService:GetData(Player)
	if not Data then
		return nil
	end

	return {
		Active = IsActive(Data),
		Cleaned = if Data.FirstMission.Stage == "Complete" then Data.ShipwreckCleanup.Cleaned else {},
	}
end

local function Publish(Player: Player)
	QuestService.Client.ShipwreckChanged:Fire(Player, ShipwreckCleanup:GetState(Player))
end

local function ShowObjective(Player: Player, Cleaned: number)
	local Ready = Cleaned == DebrisCount
	ObjectiveService:AddObjective(Player, QUEST, {
		{
			Name = if Ready then Objectives.Return else Objectives.Clean,
			CurrentAmount = if Ready then 0 else Cleaned,
			TargetAmount = if Ready then 1 else DebrisCount,
		},
	}, "Shipwreck Cleanup", true)

	local Npc = if Ready then GetKawashiri() else nil
	if Npc then
		QuestService:FollowTarget(Player, QUEST, Npc, {
			WorldIconOnly = true,
			CompassIconOnly = true,
		})
	end
end

function ShipwreckCleanup.OnStart(Player: Player): boolean
	local Data = DataService:GetData(Player)
	if not IsActive(Data) then
		return false
	end

	ShowObjective(Player, CountCleaned(Data.ShipwreckCleanup))
	Publish(Player)
	DataService:Checkpoint(Player)
	return true
end

function ShipwreckCleanup:Accept(Player: Player)
	local Data = DataService:GetData(Player)
	local Npc = GetKawashiri()
	if not self.CanOffer(Player, Data) or not CanTalk(Player, Npc) then
		return
	end

	if Data.Quest.Name then
		AlertService:AlertPlayer(Player, "Finish your current quest before clearing the shipwreck.", "Warn")
		return
	end

	QuestService:GiveQuest(Player, QUEST)
end

function ShipwreckCleanup:Clean(Player: Player, Id: string)
	local Prompt = if typeof(Id) == "string" then Debris[Id] else nil
	local Anchor = Prompt and Prompt.Parent :: BasePart?
	local Root = GetPlayerRoot(Player)
	if not Prompt or not Anchor or not Root or (Root.Position - Anchor.Position).Magnitude > Prompt.MaxActivationDistance then
		return
	end

	local Data = DataService:GetData(Player)
	if not IsActive(Data) or Data.ShipwreckCleanup.Cleaned[Id] then
		return
	end

	local Progress: Progress = Data.ShipwreckCleanup
	Progress.Cleaned[Id] = true
	local Cleaned = CountCleaned(Progress)
	if Cleaned == DebrisCount then
		ShowObjective(Player, Cleaned)
	else
		ObjectiveService:UpdateProgress(Player, QUEST, 1, 1)
	end

	RenderService:RenderForPlayer(Player, "FloorDrop", "PickAnim", {})
	Publish(Player)
	DataService:Checkpoint(Player)
end

function ShipwreckCleanup:Finish(Player: Player)
	local Npc = GetKawashiri()
	if not self:CanTurnIn(Player, Npc) or not CanTalk(Player, Npc) then
		return
	end

	local Data = DataService:GetData(Player)
	Data.ShipwreckCleanup.Completed = true
	if not table.find(Data.UnlockedBlueprints, BLUEPRINT) then
		CraftingService:UnlockBlueprint(Player, BLUEPRINT)
	end
	QuestService:CompleteQuest(Player, QUEST)
	DataService:Checkpoint(Player)
end

function ShipwreckCleanup.OnRemove(Player: Player)
	local Data = DataService:GetData(Player)
	ObjectiveService:ClearObjective(Player, QUEST, Data.ShipwreckCleanup.Completed)
	Publish(Player)
end

function ShipwreckCleanup:CharacterReady(Player: Player)
	local Data = DataService:GetData(Player)
	if IsActive(Data) then
		Player:SetAttribute("HasQuest", true)
		ShowObjective(Player, CountCleaned(Data.ShipwreckCleanup))
	end
	Publish(Player)
end

function ShipwreckCleanup.Reset(Player: Player, Data: { [string]: any }): boolean
	Data.ShipwreckCleanup = { Cleaned = {}, Completed = false }
	if Data.Quest.Name == QUEST then
		QuestService:RemoveQuest(Player)
	else
		Publish(Player)
	end
	return true
end

function ShipwreckCleanup.Init()
	DataService = Knit.GetService("DataService")
	QuestService = Knit.GetService("QuestService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	CraftingService = Knit.GetService("CraftingService")
	AlertService = Knit.GetService("AlertService")
	PlaceService = Knit.GetService("PlaceService")
	RenderService = Knit.GetService("RenderService")

	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	local Template = Quests and Quests:FindFirstChild("Shipwreck")
	if not Template then
		return
	end

	for _, Instance in Template:QueryDescendants("ProximityPrompt") do
		local Id = Instance:GetAttribute("ShipwreckDebrisId")
		if typeof(Id) == "string" and not Debris[Id] and Instance.Parent and Instance.Parent:IsA("BasePart") then
			Debris[Id] = Instance :: ProximityPrompt
			DebrisCount += 1
		end
	end
end

function ShipwreckCleanup.Start()
	local Npcs = workspace:FindFirstChild("NPCs")
	if not Npcs then
		return
	end

	local function RefreshOffers()
		for _, Player in Players:GetPlayers() do
			QuestService:RefreshOffers(Player)
		end
	end

	local Watched: { [Model]: boolean } = setmetatable({}, { __mode = "k" })
	local function Watch(Npc: Instance)
		if not Npc:IsA("Model") or Npc.Name ~= NPC or Watched[Npc] then
			return
		end

		Watched[Npc] = true
		local WasFishing = false
		local function Refresh()
			local Fishing = Npc.Parent == Npcs and IsFishing(Npc)
			if WasFishing ~= Fishing then
				WasFishing = Fishing
				RefreshOffers()
			end
		end

		Npc:GetAttributeChangedSignal("RoutineActivity"):Connect(Refresh)
		Npc:GetAttributeChangedSignal("Died"):Connect(Refresh)
		Npc.AncestryChanged:Connect(Refresh)
		Refresh()
	end

	Npcs.ChildAdded:Connect(Watch)
	local Npc = GetKawashiri()
	if Npc then
		Watch(Npc)
	end
end

return ShipwreckCleanup
