local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local QUEST = "ShrineOffering"

local ShrineOffering = {
	Name = QUEST,
	QuestGiver = "Kawashiri",
	CanOffer = function(_Player: Player, Data: any): boolean
		return Data.FirstMission.Stage == "Complete" and Data.SecondMission.Stage == "Talk"
	end,
	CanAbandon = false,
	Options = { PrivateLayer = true, DisableCombat = true, BlockPlayerDamage = true },
	OnStart = function(_Player: Player): boolean
		return true
	end,
}
local SHRINE = "Kawasaki Shrine"
local REWARD = 20
local Objectives = {
	Deliver = "Take the basket to the shrine",
	Meditate = "Meditate on the shrine rug",
	Enter = "Open the Mental Realm",
	Build = "Place a free Simple Chest",
	OpenChest = "Open the chest you placed",
	Leave = "Meditate to leave the realm",
	Return = "Return to Kawashiri",
}

local DataService, QuestService, ObjectiveService, PlaceService, TetsuService, AlertService
local Rug: BasePart?
local ObservedCharacters: { [Model]: boolean } = setmetatable({}, { __mode = "k" })

local function GetKawashiri(): Model?
	local Npcs = workspace:FindFirstChild("NPCs")
	return Npcs and Npcs:FindFirstChild("Kawashiri") :: Model?
end

function ShrineOffering:GetStage(Player: Player): string?
	local Data = DataService:GetData(Player)
	if not Data or Data.FirstMission.Stage ~= "Complete" then
		return nil
	end

	local Stage = Data.SecondMission.Stage
	return if Stage == "Talk" or Data.Quest.Name == QUEST then Stage else nil
end

local function Publish(Player: Player, Stage: string)
	local Targets = {}
	local Character = Player.Character
	local IsNpc = Stage == "Return"
	local ShowShrine = Stage == "Deliver" or Stage == "Meditate"
		or (Stage == "Enter" and Character and not Character:GetAttribute("Meditating"))
	local Target = if IsNpc then GetKawashiri() elseif ShowShrine then Rug else nil
	if Target then
		local Name = if IsNpc then "Kawashiri" else SHRINE
		table.insert(Targets, { Role = Name, Label = Name, Position = Target:GetPivot().Position, Npc = IsNpc })
	end

	Player:SetAttribute("ShrineOfferingStage", Stage)
	if Character then
		if Stage == "Deliver" then
			Character:AddTag("OfferingBasket")
		else
			Character:RemoveTag("OfferingBasket")
		end
	end

	if Stage == "Talk" then
		return
	end

	QuestService:PublishStory(Player, { Name = QUEST, Stage = Stage, Targets = Targets })
	ObjectiveService:AddObjective(Player, QUEST, {
		{ Name = Objectives[Stage], CurrentAmount = 0, TargetAmount = 1 },
	}, "Shrine Offering", false)
end

local function ChangeStage(Player: Player, Stage: string)
	DataService:GetData(Player).SecondMission.Stage = Stage
	Publish(Player, Stage)
	DataService:Checkpoint(Player)
end

local function CanTalk(Player: Player, Stage: string): boolean
	local Npc = GetKawashiri()
	local Character = Player.Character
	return ShrineOffering:GetStage(Player) == Stage and Npc ~= nil and Character ~= nil
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Downed")
		and (Npc:GetPivot().Position - Character:GetPivot().Position).Magnitude <= 12
end

function ShrineOffering:GiveBasket(Player: Player)
	if not CanTalk(Player, "Talk") then
		return
	end

	if DataService:GetData(Player).Quest.Name then
		AlertService:AlertPlayer(Player, "Finish your current quest before taking the basket.", "Warn")
		return
	end

	if QuestService:GiveQuest(Player, QUEST) then
		ChangeStage(Player, "Deliver")
	end
end

function ShrineOffering:Cleanup(Player: Player, Completed: boolean?)
	if not Player:GetAttribute("ShrineOfferingStage") then
		return
	end

	Player:SetAttribute("ShrineOfferingStage", nil)
	if Player.Character then
		Player.Character:RemoveTag("OfferingBasket")
	end
	QuestService:PublishStory(Player, nil)
	ObjectiveService:ClearObjective(Player, QUEST, Completed)
end

function ShrineOffering:Finish(Player: Player)
	if not CanTalk(Player, "Return") then
		return
	end

	DataService:GetData(Player).SecondMission.Stage = "Complete"
	TetsuService:AddTetsu(Player, REWARD)
	QuestService:CompleteQuest(Player, QUEST)
	self:Cleanup(Player, true)
	DataService:Checkpoint(Player)
end

local function CheckRug(Player: Player, Character: Model)
	local Root = Character.PrimaryPart
	if not Rug or not Root or Player.Character ~= Character or not Character:GetAttribute("Loaded")
		or Character:GetAttribute("Died") or Character:GetAttribute("Downed") or Character:GetAttribute("InRealm") then
		return
	end

	local Offset = Rug.CFrame:PointToObjectSpace(Root.Position)
	if math.abs(Offset.X) > Rug.Size.X / 2 or math.abs(Offset.Z) > Rug.Size.Z / 2
		or Offset.Y < 0 or Offset.Y > 6 then
		return
	end

	local Stage = ShrineOffering:GetStage(Player)
	if Stage == "Deliver" or Stage == "Meditate" then
		if Character:GetAttribute("Meditating") then
			ChangeStage(Player, "Enter")
		elseif Stage == "Deliver" then
			ChangeStage(Player, "Meditate")
		end
	end
end

local function HasSavedChest(Player: Player): boolean
	local Data = DataService:GetData(Player)
	local ChestId = Data.SecondMission.ChestId
	if ChestId then
		for _, Record in Data.Realm.PlacedObjects do
			if Record.Id == ChestId then
				return true
			end
		end
	end
	return false
end

local function OnRealmChanged(Player: Player, Character: Model)
	if Player.Character ~= Character then
		return
	end

	local Stage = ShrineOffering:GetStage(Player)
	if Character:GetAttribute("InRealm") then
		if Stage == "Enter" then
			ChangeStage(Player, if HasSavedChest(Player) then "OpenChest" else "Build")
		end
	elseif Stage == "Build" or Stage == "OpenChest" then
		ChangeStage(Player, "Enter")
	elseif Stage == "Leave" then
		ChangeStage(Player, "Return")
	end
end

function ShrineOffering.ChestPlaced(Player: Player, Id: string)
	if ShrineOffering:GetStage(Player) == "Build" then
		DataService:GetData(Player).SecondMission.ChestId = Id
		ChangeStage(Player, "OpenChest")
	end
end

function ShrineOffering.ChestOpened(Player: Player, Id: string)
	if ShrineOffering:GetStage(Player) == "OpenChest" and DataService:GetData(Player).SecondMission.ChestId == Id then
		ChangeStage(Player, "Leave")
	end
end

function ShrineOffering.RealmObjectRemoved(Player: Player, Id: string)
	if ShrineOffering:GetStage(Player) == "OpenChest" and DataService:GetData(Player).SecondMission.ChestId == Id then
		ChangeStage(Player, "Build")
	end
end

function ShrineOffering.RealmObjectRestored(Player: Player, Id: string)
	if ShrineOffering:GetStage(Player) == "Build" and DataService:GetData(Player).SecondMission.ChestId == Id then
		ChangeStage(Player, "OpenChest")
	end
end

function ShrineOffering:CharacterReady(Player: Player)
	local Data = DataService:GetData(Player)
	local Character = Player.Character
	if not Data or not Character or Data.FirstMission.Stage ~= "Complete" or Data.SecondMission.Stage == "Complete"
		or PlaceService:IsTrading() or PlaceService:IsHub() or PlaceService:IsArena() then
		return
	end

	-- Profiles can still reference the quest by its previous name.
	if Data.Quest.Name == "SecondMission" then
		Data.Quest.Name = QUEST
	end

	local Stage = Data.SecondMission.Stage or "Talk"
	if Stage == "Talk" then
		if Data.Quest.Name == QUEST then
			QuestService:RemoveQuest(Player)
		end
	else
		if Data.Quest.Name ~= QUEST and (Data.Quest.Name or not QuestService:GiveQuest(Player, QUEST)) then
			return
		end
		Player:SetAttribute("HasQuest", true)
	end

	-- A fresh character spawns outside the realm. Keep any chest already built.
	if Stage == "Build" or Stage == "OpenChest" then
		Stage = "Enter"
	elseif Stage == "Leave" then
		Stage = "Return"
	end
	Data.SecondMission.Stage = Stage
	Publish(Player, Stage)

	if not ObservedCharacters[Character] then
		ObservedCharacters[Character] = true
		Character:GetAttributeChangedSignal("Meditating"):Connect(function()
			if Character:GetAttribute("Meditating") then
				CheckRug(Player, Character)
			end
		end)
		Character:GetAttributeChangedSignal("InRealm"):Connect(function()
			OnRealmChanged(Player, Character)
		end)
	end
	CheckRug(Player, Character)
end

function ShrineOffering.Reset(Player: Player, Data: any): (boolean, string?)
	if Data.FirstMission.Stage ~= "Complete" then
		return false, "Complete the first story mission to unlock Shrine Offering."
	end

	if Data.Quest.Name == QUEST or Data.Quest.Name == "SecondMission" then
		QuestService:RemoveQuest(Player)
		ShrineOffering:Cleanup(Player, false)
	end

	Data.SecondMission.Stage = "Talk"
	Data.SecondMission.ChestId = nil
	ShrineOffering:CharacterReady(Player)
	return true
end

function ShrineOffering.Init()
	DataService = Knit.GetService("DataService")
	QuestService = Knit.GetService("QuestService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	PlaceService = Knit.GetService("PlaceService")
	TetsuService = Knit.GetService("TetsuService")
	AlertService = Knit.GetService("AlertService")
end

function ShrineOffering.Start()
	local Rugs = workspace:FindFirstChild("Rugs")
	local Shrine = Rugs and Rugs:FindFirstChild(SHRINE)
	Rug = Shrine and Shrine:FindFirstChild("Rug") :: BasePart?
	if Rug then
		Rug.Touched:Connect(function(Part: BasePart)
			local Character = Part:FindFirstAncestorWhichIsA("Model")
			local Player = Character and Players:GetPlayerFromCharacter(Character)
			if Player and Character then
				CheckRug(Player, Character)
			end
		end)
	end
end

return ShrineOffering
