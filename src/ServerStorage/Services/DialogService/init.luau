local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
local NpcRoutineService
local SkillService

local MaxDialogDistance = 12

type ConversationHold = {
	WasAnchored: boolean,
	OriginalFacing: CFrame,
}

type Conversation = {
	Root: BasePart,
	Hold: ConversationHold?,
	Speakers: { Player },
}

local Conversations: { [Model]: Conversation } = {}
local ConversationUpdates: RBXScriptConnection? = nil

local function InConversationRange(Player: Player, NPC: Model, Character: Model?): boolean
	return Character ~= nil and Character == Player.Character and Character:IsDescendantOf(workspace)
		and NPC:IsDescendantOf(workspace) and not Character:GetAttribute("Died") and not NPC:GetAttribute("Died")
		and (NPC:GetPivot().Position - Character:GetPivot().Position).Magnitude <= MaxDialogDistance
end

local function FaceSpeaker(NPC: Model, Conversation: Conversation)
	if NpcRoutineService:IsSleeping(NPC) then
		return
	end

	local Speaker = Conversation.Speakers[1]
	local Character = Speaker and Speaker.Character
	local PlayerRoot = Character and Character.PrimaryPart
	if not PlayerRoot then
		return
	end

	local Root = Conversation.Root
	if not Conversation.Hold then
		NpcRoutineService:SetDialogPaused(NPC, true)
		Conversation.Hold = { WasAnchored = Root.Anchored, OriginalFacing = Root.CFrame.Rotation }
		Root.Anchored = true
	end

	local Offset = (PlayerRoot.Position - Root.Position) * Vector3.new(1, 0, 1)
	if Offset.Magnitude > 0.05 and Root.CFrame.LookVector:Dot(Offset.Unit) < 0.999 then
		local Frame = CFrame.lookAlong(Root.Position, Offset)
		NPC:PivotTo(Frame * Root.CFrame:ToObjectSpace(NPC:GetPivot()))
	end
end

local function CheckConversations()
	for Player, State in DialogData do
		local NPC = State.NPCModel
		if NPC and not InConversationRange(Player, NPC, State.Character) then
			DialogService:CloseModelDialog(Player, NPC)
		end
	end

	for NPC, Conversation in Conversations do
		FaceSpeaker(NPC, Conversation)
	end
end

local function BeginConversation(NPC: Model, Root: BasePart, Player: Player)
	local Conversation = Conversations[NPC]
	if not Conversation then
		Conversation = { Root = Root, Speakers = {} }
		Conversations[NPC] = Conversation
	end
	table.insert(Conversation.Speakers, Player)
	FaceSpeaker(NPC, Conversation)

	if not ConversationUpdates then
		local Elapsed = 0
		ConversationUpdates = RunService.Heartbeat:Connect(function(DeltaTime: number)
			Elapsed += DeltaTime
			if Elapsed >= 0.1 then
				Elapsed = 0
				CheckConversations()
			end
		end)
	end
end

local function EndConversation(NPC: Model, Player: Player)
	local Conversation = Conversations[NPC]
	local Index = Conversation and table.find(Conversation.Speakers, Player)
	if not Conversation or not Index then
		return
	end

	table.remove(Conversation.Speakers, Index)
	if #Conversation.Speakers > 0 then
		FaceSpeaker(NPC, Conversation)
		return
	end

	Conversations[NPC] = nil
	if ConversationUpdates and not next(Conversations) then
		ConversationUpdates:Disconnect()
		ConversationUpdates = nil
	end

	local Root = Conversation.Root
	local Hold = Conversation.Hold
	if Hold and Root:IsDescendantOf(NPC) and NPC:IsDescendantOf(workspace) then
		local Frame = CFrame.new(Root.Position) * Hold.OriginalFacing
		NPC:PivotTo(Frame * Root.CFrame:ToObjectSpace(NPC:GetPivot()))
		Root.Anchored = Hold.WasAnchored
		NpcRoutineService:SetDialogPaused(NPC, false)
	end
end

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

local function BuildDialogBody(Player: Player, NPC: string, DialogBody: { [string]: any }, Target: Model?): { [string]: any }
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
		target = Target,
		npcName = DialogBody.npcName,
		npcText = if DialogBody.customText then DialogBody.customText(Player) else DialogBody.npcText,
		answers = Answers,
	}
end

local function LockDialogAttacks(Character: Model?)
	if Character then
		Character:SetAttribute("InDialog", true)
		SkillService:TryCancelSkillData(Character, true)
	end
end

function DialogService:StartDialog(Player: Player, NPC: string, ModelFromPrompt: Model?): { [string]: any }?
	if self:IsInDialog(Player) then
		return nil
	end

	self:LeaveDialog(Player)
	local Folder = workspace:FindFirstChild("NPCs")
	local NPCModel = ModelFromPrompt or (Folder and Folder:FindFirstChild(NPC))
	local Character = Player.Character
	local Root: BasePart? = nil
	if NPCModel and NPCModel:IsA("Model") then
		local Humanoid = NPCModel:FindFirstChildWhichIsA("Humanoid")
		Root = Humanoid and (Humanoid.RootPart or NPCModel.PrimaryPart)
		if Root and (not Character or not NPCModel:IsDescendantOf(workspace)
			or (NPCModel:GetPivot().Position - Character:GetPivot().Position).Magnitude > MaxDialogDistance) then
			return nil
		end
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
		Character = Character,
		NPCModel = if Root then NPCModel else nil,
		Tree = Tree,
		DialogBody = 1,
	}
	LockDialogAttacks(Character)
	if Root and NPCModel and NPCModel:IsA("Model") then
		BeginConversation(NPCModel, Root, Player)
	end
	self.Client.StartDialogEvent:Fire(Player, Body)
	return Body
end

function DialogService:StartModelDialog(Player: Player, NPC: Model, Tree: { [number]: any }): boolean
	local Character = Player.Character
	local Root = NPC.PrimaryPart
	if not Root or not Tree[1] or self:IsInDialog(Player) or not InConversationRange(Player, NPC, Character) then
		return false
	end

	self:LeaveDialog(Player)
	DialogData[Player] = { npc = NPC.Name, Character = Character, NPCModel = NPC, Target = NPC, Tree = Tree, DialogBody = 1 }
	LockDialogAttacks(Character)
	BeginConversation(NPC, Root, Player)
	self.Client.StartDialogEvent:Fire(Player, BuildDialogBody(Player, NPC.Name, Tree[1], NPC))
	return true
end

function DialogService:IsTalkingTo(Player: Player, NPC: Model): boolean
	local State = DialogData[Player]
	return State ~= nil and State.NPCModel == NPC and self:IsInDialog(Player)
end

function DialogService:CloseModelDialog(Player: Player, NPC: Model)
	local State = DialogData[Player]
	if State and State.NPCModel == NPC then
		self:LeaveDialog(Player)
		if Player.Parent == Players then
			self.Client.CloseDialogEvent:Fire(Player)
		end
	end
end

function DialogService:LeaveDialog(Player: Player)
	local State = DialogData[Player]
	DialogData[Player] = nil
	if not State then
		return
	end

	if State.Character then
		State.Character:SetAttribute("InDialog", nil)
	end
	if State.NPCModel then
		EndConversation(State.NPCModel, Player)
	end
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

	if State.Target and not InConversationRange(Player, State.Target, State.Character) then
		self:CloseModelDialog(Player, State.Target)
		return nil
	end

	local Tree = State.Tree
	local Body = Tree[State.DialogBody]
	local Answer = Body.answers[AnswerIndex]
	if not Answer or (Answer.validateAnswer and not Answer.validateAnswer(Player)) then
		return BuildDialogBody(Player, State.npc, Body, State.Target)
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
	return BuildDialogBody(Player, State.npc, NextBody, State.Target)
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
	NpcRoutineService = Knit.GetService("NpcRoutineService")
	SkillService = Knit.GetService("SkillService")
end

function DialogService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		DialogService:LeaveDialog(Player)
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
