local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local QuestController = Knit.CreateController({ Name = "QuestController" })

type Target = {
	Role: string, Label: string, Position: Vector3, Highlight: boolean?, Npc: boolean?,
}
type State = { Name: string, Targets: { Target }, [string]: any }
type Mission = {
	Init: ((() -> ()) -> ())?,
	Update: ((State) -> ())?,
	Stop: (() -> ())?,
	FindSource: ((string) -> Instance?)?,
}
type Display = { Name: string, Source: Instance?, Highlight: Highlight? }

local Player = Players.LocalPlayer
local Displays: { [string]: Display } = {}
local State: State?
local QuestTargets
local Missions: { [string]: Mission } = {}

local function RemoveDisplay(Role: string)
	local Display = Displays[Role]
	if Display then
		QuestTargets:RemoveTarget(Display.Name)
		if Display.Highlight then
			Display.Highlight:Destroy()
		end
		Displays[Role] = nil
	end
end

local function FindSource(Target: Target): Instance?
	if Target.Npc then
		local Npcs = workspace:FindFirstChild("NPCs")
		return Npcs and Npcs:FindFirstChild(Target.Role)
	end

	local Mission = State and Missions[State.Name]
	return if Mission and Mission.FindSource then Mission.FindSource(Target.Role) else nil
end

local function RefreshTargets()
	if not State then
		return
	end

	for _, Target in State.Targets do
		local Role = Target.Role
		local Source = FindSource(Target)
		local Display = Displays[Role]
		if Display and Display.Source == Source then
			continue
		end
		RemoveDisplay(Role)

		local Name = State.Name .. "_" .. Role
		local Options = {
			Group = State.Name,
			WorldIconOnly = true,
			CompassLabel = Target.Label,
			CompassOnly = State.Name == "QuestOffers",
			CompassMode = if State.Name == "QuestOffers" then "QuestOffer" else nil,
			WorldStudsOffset = Vector3.yAxis * 3,
		}
		if Source then
			local Adornee = if Source:IsA("Model") then Source.PrimaryPart else Source
			if Adornee then
				QuestTargets:CreateTarget(Name, Adornee, Options)
			else
				QuestTargets:CreateTargetAtPosition(Name, Target.Position, Options)
			end
		else
			QuestTargets:CreateTargetAtPosition(Name, Target.Position, Options)
		end

		local Highlight: Highlight? = nil
		if Target.Highlight and Source then
			Highlight = Instance.new("Highlight")
			Highlight.Adornee = Source
			Highlight.FillTransparency = 0.7
			Highlight.OutlineColor = Color3.fromRGB(255, 220, 140)
			Highlight.Parent = Source
		end
		Displays[Role] = { Name = Name, Source = Source, Highlight = Highlight }
	end
end

local function RefreshNpc(Npc: Instance)
	if State then
		for _, Target in State.Targets do
			if Target.Npc and Target.Role == Npc.Name then
				task.defer(RefreshTargets)
				return
			end
		end
	end
end

local function Apply(StateUpdate: State?)
	for Role in Displays do
		RemoveDisplay(Role)
	end
	if State and (not StateUpdate or StateUpdate.Name ~= State.Name) then
		local Previous = Missions[State.Name]
		if Previous and Previous.Stop then
			Previous.Stop()
		end
	end

	State = StateUpdate
	RefreshTargets()

	if StateUpdate then
		local Mission = Missions[StateUpdate.Name]
		if Mission and Mission.Update then
			Mission.Update(StateUpdate)
		end
	end
end

function QuestController.KnitStart()
	local Service = Knit.GetService("QuestService")
	QuestTargets = Knit.GetController("QuestTargetController")
	local Folder = Players.LocalPlayer.PlayerScripts.Client.Controllers.Quests
	for _, Module in Folder:GetChildren() do
		if Module:IsA("ModuleScript") then
			local Mission: Mission = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.Quests[Module.Name])
			Missions[Module.Name] = Mission
			if Mission.Init then
				Mission.Init(RefreshTargets)
			end
		end
	end

	local Received = false
	Service.StoryChanged:Connect(function(Update: State?)
		Received = true
		Apply(Update)
	end)
	CollectionService:GetInstanceAddedSignal("Npc"):Connect(RefreshNpc)
	CollectionService:GetInstanceRemovedSignal("Npc"):Connect(RefreshNpc)
	Player:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(RefreshTargets)

	local Initial = Service:GetStory()
	if not Received then
		Apply(Initial)
	end
end

return QuestController
