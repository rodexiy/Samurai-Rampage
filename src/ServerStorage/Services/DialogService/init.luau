local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local DialogService = Knit.CreateService({
	Name = "DialogService",
	Client = {
		StartDialogEvent = Knit.CreateSignal(),
		CloseDialogEvent = Knit.CreateSignal(),
	},
})

local DialogData = {}

local Dialogs = {}

local AlertService
local DataService
local InventoryService
local ItemService
local InteractionService

type NPCDialogDefinition = {
	DisplayName: string,
	Trees: { [string]: any },
}

local function GetNPCKey(Name: string): string
	local Key = Name:lower():gsub("[%s%-]", "")
	return Key
end

local function BindNPCDialog(NPC: Model, Definition: NPCDialogDefinition)
	Dialogs[NPC.Name] = Definition.Trees

	for _, Prompt in NPC:QueryDescendants("ProximityPrompt") do
		if Prompt:GetAttribute("callback") == "Dialog" then
			Prompt:SetAttribute("NPC", NPC.Name)
			Prompt.ObjectText = Definition.DisplayName
			return
		end
	end

	local Prompt = InteractionService:CreateButton(NPC, Enum.KeyCode.F, "Dialog", "DialogPrompt", 7, "Talk")
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt.ObjectText = Definition.DisplayName
end

function DialogService:CanOfferStarterTool(Player: Player, ToolName: string): boolean
	local PlayerData = DataService:GetData(Player)
	return PlayerData ~= nil
		and PlayerData.NPCs["Claimed" .. ToolName] ~= true
		and InventoryService:GetPlayerItemByName(Player, ToolName) == nil
end

function DialogService:GiveStarterTool(Player: Player, ToolName: string)
	if not self:CanOfferStarterTool(Player, ToolName) then
		return
	end

	local PlayerData = DataService:GetData(Player)
	local Added = InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(ToolName, 1))
	if Added > 0 then
		PlayerData.NPCs["Claimed" .. ToolName] = true
	else
		AlertService:AlertPlayer(Player, "Not enough backpack space.", "Error")
	end
end

function DialogService:IsInDialog(Player: Player): boolean
	local Data = DialogData[Player]
	return Data ~= nil and Data.npc ~= nil and Data.npc ~= "" and Data.Character == Player.Character
end

function DialogService:GetDialogTree(player, npc: string)
	local DialogTreeIndex
	local HighestPriority = 0
	for i, v in Dialogs[npc] do
		if HighestPriority <= (v.priority or 0) then
			if v.validation then
				if not v.validation(player) then
					continue
				end
				DialogTreeIndex = i
				HighestPriority = v.priority or 0
			else
				DialogTreeIndex = i
				HighestPriority = v.priority or 0
			end
		end
	end

	return DialogTreeIndex
end

local function BuildDialogBody(Player: Player, NPC: string, DialogBody: { [string]: any }): { [string]: any }
	local Answers = {}
	for Index, Answer in DialogBody.answers do
		if Answer.validateAnswer and not Answer.validateAnswer(Player) then
			continue
		end

		table.insert(Answers, {
			index = Index,
			text = if Answer.customText then Answer.customText(Player) else Answer.text,
			actionType = Answer.actionType,
			isExit = not Answer.nextDialog and not Answer.callback,
		})
	end

	table.sort(Answers, function(Left: { index: number }, Right: { index: number }): boolean
		return Left.index < Right.index
	end)

	return {
		NPC = NPC,
		npcName = DialogBody.npcName,
		npcText = if DialogBody.customText then DialogBody.customText(Player) else DialogBody.npcText,
		answers = Answers,
	}
end

function DialogService:StartDialog(Player: Player, NPC: string): { [string]: any }?
	if self:IsInDialog(Player) then
		return nil
	end

	local DialogTrees = Dialogs[NPC]
	local TreeIndex = DialogTrees and self:GetDialogTree(Player, NPC)
	local Tree = TreeIndex and DialogTrees[TreeIndex]
	if not Tree or not Tree[1] then
		return nil
	end

	local Body = BuildDialogBody(Player, NPC, Tree[1])
	DialogData[Player] = {
		npc = NPC,
		Character = Player.Character,
		DialogTreeIndex = TreeIndex,
		DialogBody = 1,
	}
	self.Client.StartDialogEvent:Fire(Player, Body)
	return Body
end

function DialogService:LeaveDialog(Player: Player)
	DialogData[Player] = nil
end

function DialogService.Client:LeaveDialog(Player: Player)
	self.Server:LeaveDialog(Player)
end

function DialogService:Answer(Player: Player, AnswerIndex: number): { [string]: any } | string?
	if not self:IsInDialog(Player) then
		return nil
	end

	local State = DialogData[Player]
	if State.Answering then
		return nil
	end

	local Tree = Dialogs[State.npc][State.DialogTreeIndex]
	local Body = Tree[State.DialogBody]
	local Answer = Body.answers[AnswerIndex]
	if not Answer or (Answer.validateAnswer and not Answer.validateAnswer(Player)) then
		return BuildDialogBody(Player, State.npc, Body)
	end

	State.Answering = true
	if Answer.callback then
		Answer.callback(Player)
	end

	local NextIndex = Answer.nextDialog
	if typeof(NextIndex) == "function" then
		NextIndex = NextIndex(Player)
	end

	if DialogData[Player] ~= State then
		return nil
	end

	local NextBody = NextIndex and Tree[NextIndex]
	if not NextBody then
		self:LeaveDialog(Player)
		return "EndDialog"
	end

	State.DialogBody = NextIndex
	State.Answering = false
	return BuildDialogBody(Player, State.npc, NextBody)
end

function DialogService.Client:Answer(Player: Player, AnswerIndex: number): { [string]: any } | string?
	return self.Server:Answer(Player, AnswerIndex)
end

function DialogService.Client:StartDialog(Player: Player, NPC: string): { [string]: any }?
	return self.Server:StartDialog(Player, NPC)
end

function DialogService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	InteractionService = Knit.GetService("InteractionService")
end

function DialogService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		DialogData[Player] = nil
	end)

	local NPCDialogs: { [string]: NPCDialogDefinition } = {}
	for _, Module in script.Dialogs:QueryDescendants("ModuleScript") do
		local Definition = require(Module)
		Dialogs[Module.Name] = Definition.Trees or Definition
		if Definition.NPCNames then
			for _, Name in Definition.NPCNames do
				NPCDialogs[GetNPCKey(Name)] = Definition
			end
		end
	end

	local NPCs = workspace:FindFirstChild("NPCs")
	if NPCs then
		local function BindNPC(Child: Instance)
			local Definition = NPCDialogs[GetNPCKey(Child.Name)]
			if Definition and Child:IsA("Model") then
				BindNPCDialog(Child, Definition)
			end
		end

		NPCs.ChildAdded:Connect(BindNPC)
		for _, NPC in NPCs:GetChildren() do
			BindNPC(NPC)
		end
	end
end

return DialogService
