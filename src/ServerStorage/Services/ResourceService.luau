local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local ResourceService = Knit.CreateService({
	Name = "ResourceService",
	Client = {},
})

local RewardService
local PickableService
local ItemService
local InventoryService
local QuestService
local MissionBoardService
local RealmService

local ResourceTypes = {
	NormalTree = {
		Name = "Normal Tree",
		Rewards = {
			{ Name = "WoodLog", Amount = { 4, 8 }, Weight = 100 },
		},
		RespawnTime = { 60, 60 },
	},

	Rock = {
		Name = "Rock",
		Rewards = {
			{ Name = "Stone", Amount = { 4, 6 }, Weight = 100 },
		},
		RespawnTime = { 5, 10 },
		DestroyOnBreak = true,
	},

	Iron = {
		Name = "Iron",
		Rewards = {
			{ Name = "IronOre", Amount = { 2, 4 }, Weight = 100 },
		},
		RespawnTime = { 5, 10 },
	},

	Gold = {
		Name = "Gold",
		Rewards = {
			{ Name = "GoldOre", Amount = 1, Weight = 100 },
		},
		RespawnTime = { 5, 10 },
	},

	Sulfur = {
		Name = "Sulfur",
		Rewards = {
			{ Name = "Sulfur", Amount = { 1, 2 }, Weight = 100 },
		},
		RespawnTime = { 5, 10 },
	},

	Coal = {
		Name = "Coal",
		Rewards = {
			{ Name = "Coal", Amount = { 1, 4 }, Weight = 100 },
		},
		RespawnTime = { 5, 10 },
	},
}

local PickablesParams = OverlapParams.new()
PickablesParams.FilterType = Enum.RaycastFilterType.Include
PickablesParams.FilterDescendantsInstances = { workspace:FindFirstChild("Pickable") }

local FadeOutInfo = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

local function IsRockName(Name: string): boolean
	return Name == "Rock" or Name:match("^Rock_%d+$") ~= nil
end

function ResourceService:GetOreTargets(): { Instance }
	local Targets = CollectionService:GetTagged("Ore")
	local WorldOres = workspace:FindFirstChild("Ores")
	if WorldOres then
		table.insert(Targets, WorldOres)
	end
	return Targets
end

function ResourceService:GetRockLocations(): { [Model]: Vector3 }
	local Rocks: { [Model]: Vector3 } = {}

	local function AddRock(Node: Instance)
		if Node:IsA("Model") and IsRockName(Node.Name) and not Node:GetAttribute("Broken") and not Rocks[Node] then
			Rocks[Node] = Node:GetPivot().Position
		end
	end

	for _, Target in self:GetOreTargets() do
		if not Target:IsDescendantOf(workspace) then
			continue
		end

		if Target:IsA("BasePart") then
			local Model = Target:FindFirstAncestorWhichIsA("Model")
			if Model then
				AddRock(Model)
			end
		elseif Target:IsA("Model") and IsRockName(Target.Name) then
			AddRock(Target)
		else
			for _, Model in Target:QueryDescendants("Model") do
				AddRock(Model)
			end
		end
	end
	return Rocks
end

function ResourceService:BreakAnimation(Resource: Model)
	task.spawn(function()
		for _, Part in Resource:QueryDescendants("BasePart") :: { BasePart } do
			Part:RemoveTag("WindShake")
			Part.Anchored = false
			Part.CanCollide = true
			Part.CollisionGroup = "Debris"
			Part.Transparency = 0.5
		end

		Resource.Parent = workspace.VFX

		task.wait(5)

		for _, Part in Resource:QueryDescendants("BasePart") :: { BasePart } do
			TweenService:Create(Part, FadeOutInfo, { Transparency = 1 }):Play()
			Debris:AddItem(Part, 3)
		end

		task.delay(3, function()
			Resource:Destroy()
		end)
	end)
end

local function IsInWorkspace(Instance: Instance): boolean
	return Instance == workspace or Instance:IsDescendantOf(workspace)
end

function ResourceService:Respawn(Resource: Model, Parent: Instance, RespawnTime: { number })
	if not IsInWorkspace(Parent) then
		Resource:Destroy()
		return
	end

	local Destroying: RBXScriptConnection
	local Timer = task.delay(math.random(RespawnTime[1], RespawnTime[2]), function()
		Destroying:Disconnect()
		if not IsInWorkspace(Parent) then
			Resource:Destroy()
			return
		end

		Resource:SetAttribute("Health", Resource:GetAttribute("MaxHealth"))
		Resource:SetAttribute("Broken", nil)
		Resource.Parent = Parent
	end)
	Destroying = Parent.Destroying:Once(function()
		task.cancel(Timer)
		Resource:Destroy()
	end)
end

local CustomFunctions = {
	NormalTree = function(Player: Player, Resource: Model)
		local cf, size = Resource:GetBoundingBox()
		local PickablexInArea = workspace:GetPartBoundsInBox(cf, size, PickablesParams)

		local Apples = {}
		for _, PickablePart in PickablexInArea do
			local Pickable = PickablePart:FindFirstAncestorWhichIsA("Model")
			if Pickable and Pickable.Name == "Apple" and not table.find(Apples, Pickable) then
				table.insert(Apples, Pickable)
				PickableService:Pick(Player, Pickable)
			end
		end

		table.clear(Apples)
		Apples = nil
	end,
}

function ResourceService:BreakResource(
	Player: Player?,
	Resource: Model,
	Options: { Animate: boolean?, RespawnTemplate: Model? }?
)
	local Parent = Resource.Parent
	local Template = Options and Options.RespawnTemplate
	if not Parent or not IsInWorkspace(Parent) then
		if Template then
			Template:Destroy()
		end
		return
	end

	local ResourceType = if IsRockName(Resource.Name)
		then ResourceTypes.Rock
		else ResourceTypes[Resource.Name] or ResourceTypes.NormalTree
	local IsRealmRock = ResourceType == ResourceTypes.Rock and typeof(Resource:GetAttribute("RealmRockId")) == "string"
	if IsRealmRock and (not Player or not RealmService:RecordResourceBreak(Player, Resource)) then
		Resource:SetAttribute("Health", 1)
		Resource:SetAttribute("Broken", nil)
		return
	end

	local ShouldRespawn = not IsRealmRock and Resource:GetAttribute("RealmTreeId") == nil
	local Clone = if ShouldRespawn then Template or Resource:Clone() else nil
	if not ShouldRespawn and Template then
		Template:Destroy()
	end

	local CustomFunction = CustomFunctions[Resource.Name]
		or (ResourceType == ResourceTypes.NormalTree and CustomFunctions.NormalTree)
	if Player and CustomFunction then
		CustomFunction(Player, Resource)
	end

	if ResourceType.DestroyOnBreak then
		Resource:Destroy()
	end

	if Player then
		for _ in ResourceType.Rewards do
			local ItemName, Amount = RewardService:GetRandomRewardFromWeight(ResourceType.Rewards)
			local Item = ItemService:CreateItem(ItemName, Amount)
			local AmountAdded = InventoryService:GiveItemToPlayer(Player, Item)
			if AmountAdded > 0 then
				MissionBoardService:CollectResource(Player, ItemName, AmountAdded)
				QuestService:CallQuestFunction(
					Player,
					"CollectResource",
					ItemName,
					AmountAdded,
					ResourceType.Name,
					Resource
				)
			end
		end
		QuestService:CallQuestFunction(Player, "BreakResource", ResourceType.Name)
	end

	if (not Options or Options.Animate ~= false) and Resource.Parent == Parent then
		ResourceService:BreakAnimation(Resource)
	end
	if Clone then
		ResourceService:Respawn(Clone, Parent, ResourceType.RespawnTime)
	end
end

function ResourceService.KnitInit()
	RealmService = Knit.GetService("RealmService")
	RewardService = Knit.GetService("RewardService")
	PickableService = Knit.GetService("PickableService")
	ItemService = Knit.GetService("ItemService")
	InventoryService = Knit.GetService("InventoryService")
	QuestService = Knit.GetService("QuestService")
	MissionBoardService = Knit.GetService("MissionBoardService")
end

function ResourceService.KnitStart() end

return ResourceService
