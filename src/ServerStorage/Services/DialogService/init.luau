local CollectionService = game:GetService("CollectionService")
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
local LayerService
local NpcRoutineService
local SkillService

local MaxDialogDistance = 12
local NpcTag = "NPCs"

-- World instances that offer each dialog, so a request is tied to one exact instance even when
-- several share a name. WorldDialogs keeps the names after their instances are gone.
local DialogModels: { [string]: { Model } } = {}
local WorldDialogs: { [string]: boolean } = {}

type ConversationHold = {
	WasAnchored: boolean,
	OriginalFacing: CFrame,
}

type Conversation = {
	Root: BasePart,
	Hold: ConversationHold?,
	Speakers: { Player },
	KeepRoutineActivity: string?,
}

local Conversations: { [Model]: Conversation } = {}
local ConversationUpdates: RBXScriptConnection? = nil

local function InConversationRange(Player: Player, NPC: Model, Character: Model?, Range: number?): boolean
	return Character ~= nil and Character == Player.Character and Character:IsDescendantOf(workspace)
		and NPC:IsDescendantOf(workspace) and not Character:GetAttribute("Died") and not NPC:GetAttribute("Died")
		and (NPC:GetPivot().Position - Character:GetPivot().Position).Magnitude <= (Range or MaxDialogDistance)
end

-- Dialog a world instance offers: the NPC attribute of its Dialog prompt, or its own name.
local function GetOfferedDialog(Model: Model): string
	for _, Prompt in Model:QueryDescendants("ProximityPrompt") do
		local Name = Prompt:GetAttribute("NPC")
		if Prompt:GetAttribute("callback") == "Dialog" and typeof(Name) == "string" then
			return Name
		end
	end

	return Model.Name
end

local function IndexDialogModel(Child: Instance)
	if not Child:IsA("Model") then
		return
	end

	local Name = GetOfferedDialog(Child)
	local Models = DialogModels[Name] or {}
	if table.find(Models, Child) then
		return
	end

	DialogModels[Name] = Models
	WorldDialogs[Name] = true
	table.insert(Models, Child)
	Child.Destroying:Connect(function()
		local Index = table.find(Models, Child)
		if Index then
			table.remove(Models, Index)
		end
	end)
end

local function OffersDialog(Model: Model, NPC: string): boolean
	local Models = DialogModels[NPC]
	return Models ~= nil and table.find(Models, Model) ~= nil
end

-- Nearest instance offering the dialog that the player's Layer is allowed to talk to.
local function FindNearestDialogModel(Player: Player, NPC: string): Model?
	local Character = Player.Character
	local Nearest: Model? = nil
	local NearestDistance = math.huge
	if not Character then
		return nil
	end

	for _, Model in DialogModels[NPC] or {} do
		if not Model:IsDescendantOf(workspace) or not LayerService:CanInteract(Player, Model) then
			continue
		end

		local Distance = (Model:GetPivot().Position - Character:GetPivot().Position).Magnitude
		if Distance < NearestDistance then
			Nearest, NearestDistance = Model, Distance
		end
	end

	return Nearest
end

-- The world instance a dialog came from has to stay reachable from the player's Layer.
local function CanKeepTalking(Player: Player, State: { [string]: any }): boolean
	local Source = State.Source
	return Source == nil or (Source:IsDescendantOf(workspace) and LayerService:CanInteract(Player, Source))
end

local function CloseIncompatibleDialogs()
	for Player, State in DialogData do
		if not CanKeepTalking(Player, State) then
			DialogService:CloseDialog(Player)
		end
	end
end

local function WatchSource(Player: Player, State: { [string]: any })
	local Source = State.Source
	if not Source then
		return
	end

	State.SourceDestroying = Source.Destroying:Connect(function()
		if DialogData[Player] == State then
			DialogService:CloseDialog(Player)
		end
	end)
end

local function FaceSpeaker(NPC: Model, Conversation: Conversation)
	local Activity = NPC:GetAttribute("RoutineActivity")
	if (Conversation.KeepRoutineActivity and Activity == Conversation.KeepRoutineActivity) or Activity == "Meditating"
		or NpcRoutineService:IsSleeping(NPC) or NpcRoutineService:IsSeated(NPC) then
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
		if NPC and not InConversationRange(Player, NPC, State.Character, State.Range) then
			DialogService:CloseModelDialog(Player, NPC)
		end
	end

	for NPC, Conversation in Conversations do
		FaceSpeaker(NPC, Conversation)
	end
end

local function BeginConversation(NPC: Model, Root: BasePart, Player: Player, KeepRoutineActivity: string?)
	local Conversation = Conversations[NPC]
	if not Conversation then
		Conversation = { Root = Root, Speakers = {}, KeepRoutineActivity = KeepRoutineActivity }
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
	BuildTree: ((Player, Model?) -> { [number]: any })?,
	SetHumanoidDisplayName: boolean?,
}

local function GetNPCKey(Name: string): string
	local Key = Name:lower():gsub("[%s%-]", "")
	return Key
end

local function BindNPCDialog(NPC: Model, Definition: NPCDialogDefinition)
	Dialogs[NPC.Name] = Definition

	if Definition.SetHumanoidDisplayName then
		local Humanoid = NPC:FindFirstChildWhichIsA("Humanoid")
		if Humanoid then
			Humanoid.DisplayName = Definition.DisplayName
		end
	end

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

function DialogService:GetDialogTree(Player: Player, NPC: string, Model: Model?): (string | number)?
	local DialogTreeIndex
	local HighestPriority = 0
	local Definition = Dialogs[NPC]
	for i, v in Definition.Trees or Definition do
		if HighestPriority <= (v.priority or 0) then
			if v.validation then
				if not v.validation(Player, Model) then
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

local function BuildDialogBody(
	Player: Player,
	NPC: string,
	DialogBody: { [string]: any },
	Target: Model?,
	Range: number?
): { [string]: any }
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
		range = Range,
		autoAnswer = DialogBody.autoAnswer,
		hideExit = DialogBody.hideExit,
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
	local NPCModel = ModelFromPrompt or FindNearestDialogModel(Player, NPC)
	-- A dialog that belongs to a world NPC never opens without an instance the player can talk to.
	if not NPCModel and WorldDialogs[NPC] then
		return nil
	end

	local Character = Player.Character
	local Root: BasePart? = nil
	if NPCModel and NPCModel:IsA("Model") then
		if not LayerService:CanInteract(Player, NPCModel) then
			return nil
		end

		local Humanoid = NPCModel:FindFirstChildWhichIsA("Humanoid")
		Root = Humanoid and (Humanoid.RootPart or NPCModel.PrimaryPart)
		if Root and (not Character or not NPCModel:IsDescendantOf(workspace)
			or (NPCModel:GetPivot().Position - Character:GetPivot().Position).Magnitude > MaxDialogDistance) then
			return nil
		end
	end

	local Definition = Dialogs[NPC]
	local Tree
	if Definition and Definition.BuildTree then
		Tree = Definition.BuildTree(Player, NPCModel)
	elseif Definition then
		local TreeIndex = self:GetDialogTree(Player, NPC, NPCModel)
		Tree = TreeIndex and (Definition.Trees or Definition)[TreeIndex]
	end
	if not Tree or not Tree[1] then
		return nil
	end

	local Body = BuildDialogBody(Player, NPC, Tree[1])
	Body.model = NPCModel
	local State = {
		npc = NPC,
		Character = Character,
		NPCModel = if Root then NPCModel else nil,
		Source = NPCModel,
		Tree = Tree,
		DialogBody = 1,
	}
	DialogData[Player] = State
	WatchSource(Player, State)
	LockDialogAttacks(Character)
	if Root and NPCModel and NPCModel:IsA("Model") then
		BeginConversation(NPCModel, Root, Player, Definition.KeepRoutineActivity)
	end
	self.Client.StartDialogEvent:Fire(Player, Body)
	return Body
end

function DialogService:StartModelDialog(Player: Player, NPC: Model, Tree: { [number]: any }, Range: number?): boolean
	local Character = Player.Character
	local Root = NPC.PrimaryPart
	if not Root or not Tree[1] or self:IsInDialog(Player) or not InConversationRange(Player, NPC, Character, Range)
		or not LayerService:CanInteract(Player, NPC) then
		return false
	end

	self:LeaveDialog(Player)
	local State = {
		npc = NPC.Name, Character = Character, NPCModel = NPC, Source = NPC, Target = NPC, Tree = Tree, DialogBody = 1,
		Range = Range,
	}
	DialogData[Player] = State
	WatchSource(Player, State)
	LockDialogAttacks(Character)
	BeginConversation(NPC, Root, Player)
	self.Client.StartDialogEvent:Fire(Player, BuildDialogBody(Player, NPC.Name, Tree[1], NPC, Range))
	return true
end

function DialogService:IsTalkingTo(Player: Player, NPC: Model): boolean
	local State = DialogData[Player]
	return State ~= nil and State.NPCModel == NPC and self:IsInDialog(Player)
end

-- Ends the player's dialog from the server and has their client close its UI.
function DialogService:CloseDialog(Player: Player)
	if not DialogData[Player] then
		return
	end

	self:LeaveDialog(Player)
	if Player.Parent == Players then
		self.Client.CloseDialogEvent:Fire(Player)
	end
end

function DialogService:CloseModelDialog(Player: Player, NPC: Model)
	local State = DialogData[Player]
	if State and State.NPCModel == NPC then
		self:CloseDialog(Player)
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
	if State.SourceDestroying then
		State.SourceDestroying:Disconnect()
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

	if not CanKeepTalking(Player, State) then
		self:CloseDialog(Player)
		return nil
	end

	local NPC = State.Target or State.NPCModel
	if NPC and not InConversationRange(Player, NPC, State.Character, State.Range) then
		self:CloseModelDialog(Player, NPC)
		return nil
	end

	local Tree = State.Tree
	local Body = Tree[State.DialogBody]
	local Answer = Body.answers[AnswerIndex]
	if not Answer or (Answer.validateAnswer and not Answer.validateAnswer(Player)) then
		return BuildDialogBody(Player, State.npc, Body, State.Target, State.Range)
	end

	State.Answering = true
	local function IsCurrent(): boolean
		return DialogData[Player] == State and self:IsInDialog(Player) and CanKeepTalking(Player, State)
			and (not NPC or InConversationRange(Player, NPC, State.Character, State.Range))
	end

	if Answer.callback then
		Answer.callback(Player, IsCurrent)
	end

	local NextIndex = Answer.nextDialog
	if typeof(NextIndex) == "function" then
		NextIndex = NextIndex(Player, IsCurrent)
	end

	if DialogData[Player] ~= State then
		return nil
	end
	if not IsCurrent() then
		self:CloseDialog(Player)
		return nil
	end

	local NextBody = NextIndex and Tree[NextIndex]
	if not NextBody then
		self:LeaveDialog(Player)
		return "EndDialog"
	end

	State.DialogBody = NextIndex
	State.Answering = false
	return BuildDialogBody(Player, State.npc, NextBody, State.Target, State.Range)
end

function DialogService.Client:Answer(Player: Player, AnswerIndex: number): { [string]: any } | string?
	return self.Server:Answer(Player, AnswerIndex)
end

-- Requests from a client always name a world instance: the one it sent when that instance really
-- offers the dialog, otherwise the nearest one the player may talk to. Dialogs with no instance
-- (items) are only started by the server.
function DialogService.Client:StartDialog(Player: Player, NPC: string, Model: Model?): { [string]: any }?
	if typeof(NPC) ~= "string" then
		return nil
	end

	local Sent = if typeof(Model) == "Instance" and Model:IsA("Model") and OffersDialog(Model, NPC) then Model else nil
	local Target = Sent or FindNearestDialogModel(Player, NPC)
	if not Target or not InConversationRange(Player, Target, Player.Character) then
		return nil
	end

	return self.Server:StartDialog(Player, NPC, Target)
end

function DialogService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	InteractionService = Knit.GetService("InteractionService")
	LayerService = Knit.GetService("LayerService")
	NpcRoutineService = Knit.GetService("NpcRoutineService")
	SkillService = Knit.GetService("SkillService")
end

function DialogService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		DialogService:LeaveDialog(Player)
	end)

	-- A player or NPC that changes Layer, or an NPC hidden for a Layer, ends the dialogs it breaks.
	LayerService:OnLayerChanged(CloseIncompatibleDialogs)
	LayerService:OnSharedVisibilityChanged(function(_Entity: Instance, _LayerId: number, Hidden: boolean)
		if Hidden then
			CloseIncompatibleDialogs()
		end
	end)

	local NPCDialogs: { [string]: NPCDialogDefinition } = {}
	for _, Module in script.Dialogs:QueryDescendants("ModuleScript") do
		local Definition = require(Module)
		Dialogs[Module.Name] = Definition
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
			IndexDialogModel(Child)
		end

		NPCs.ChildAdded:Connect(BindNPC)
		for _, NPC in NPCs:GetChildren() do
			BindNPC(NPC)
		end
	end

	CollectionService:GetInstanceAddedSignal(NpcTag):Connect(IndexDialogModel)
	for _, Tagged in CollectionService:GetTagged(NpcTag) do
		IndexDialogModel(Tagged)
	end
end

return DialogService
