local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.RewardBoxConfig)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local RewardBoxService = Knit.CreateService({
	Name = "RewardBoxService",
	Client = {
		PlayOpening = Knit.CreateSignal(),
	},
})

local AlertService
local CharacterService
local DataService
local DebounceService
local InteractionService
local InventoryService
local ItemService
local LayerService
local RenderService
local RewardService
local TetsuService

type Region = {
	Folder: Instance,
	Config: Config.RegionConfig,
	Templates: { Model },
	Occupied: { [Model]: boolean },
	ActiveCount: number,
}

type Loot = { Name: string, DisplayName: string, Amount: number }
type BoxState = "Closed" | "Opening" | "Open" | "Looted"
type Box = {
	Model: Model,
	Part: BasePart,
	Config: Config.RegionConfig,
	State: BoxState,
	Looting: boolean,
}

local function SetState(Box: Box, State: BoxState)
	Box.State = State
	Box.Model:SetAttribute(Config.StateAttribute, State)
end

local function GetInteractor(Player: Player, Box: Box): Model?
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	if not Character or not Root or not Humanoid or Humanoid.Health <= 0
		or Character:GetAttribute("Downed") or Character:GetAttribute("Ragdoll")
		or Character:GetAttribute("IntroOpening") or Player:GetAttribute("InDialog")
		or Water.BlocksActions(Character) or not Box.Model:IsDescendantOf(workspace)
		or (Root.Position - Box.Part.Position).Magnitude > Config.InteractionDistance + 2
		or not LayerService:CanInteract(Player, Box.Model) or not DataService:GetData(Player) then
		return nil
	end

	return Character
end

local function GetOpeningCFrame(Box: Box, Character: Model, Root: BasePart): CFrame?
	local Forward = Box.Part.CFrame.LookVector * Vector3.new(1, 0, 1)
	if Forward.Magnitude < 0.001 then
		return nil
	end

	Forward = Forward.Unit
	local Front = Box.Part.Position + Forward * Config.OpeningDistance
	local Position = Vector3.new(Front.X, Root.Position.Y, Front.Z)
	local Facing = CFrame.lookAlong(Position, -Forward)
	return CharacterService:GetGroundedCFrame(Character, Facing, { Box.Model }, {
		Origin = Front + Vector3.yAxis,
		Distance = 6,
	})
end

local function HoldOpeningPosition(Box: Box, Character: Model, Root: BasePart, Humanoid: Humanoid, Facing: CFrame): () -> ()
	local Unlock = DebounceService:AddDebounce(Character, "SkillLockMovement", Config.OpeningDuration)
	Root.Anchored = true
	Character:PivotTo(Facing)
	Root.AssemblyLinearVelocity = Vector3.zero
	Root.AssemblyAngularVelocity = Vector3.zero

	local Released = false
	local Died: RBXScriptConnection
	local BoxDestroyed: RBXScriptConnection
	local function Release()
		if Released then
			return
		end

		Released = true
		Died:Disconnect()
		BoxDestroyed:Disconnect()
		if Root:IsDescendantOf(Character) then
			Root.Anchored = false
		end
		Unlock()
	end

	Died = Humanoid.Died:Once(Release)
	BoxDestroyed = Box.Model.Destroying:Once(Release)
	return Release
end

local function RollLoot(Settings: Config.RegionConfig): Loot?
	local Name, Amount = RewardService:GetRandomRewardFromWeight(Settings.LootPool)
	if Name == "Tetsu" then
		return { Name = Name, DisplayName = Name, Amount = Amount }
	end

	local ItemData = Name and ItemService:GetItemData(Name)
	if ItemData then
		return { Name = Name, DisplayName = ItemData.DisplayName or Name, Amount = Amount }
	end

	return nil
end

local function GetLootText(Loot: Loot): string
	if Loot.Name == "Tetsu" then
		return `{Loot.Amount} Tetsu`
	end

	return `{Loot.Amount}× {Loot.DisplayName}`
end

local function Collect(Box: Box, Loot: Loot, Prompt: ProximityPrompt, Player: Player)
	if Box.State ~= "Open" or Box.Looting or not Prompt.Enabled then
		return
	end

	local Character = GetInteractor(Player, Box)
	if not Character then
		return
	end

	Box.Looting = true
	local PreviousAmount = Loot.Amount
	if Loot.Name == "Tetsu" then
		local Amount = Loot.Amount
		Loot.Amount = 0
		TetsuService:AddTetsu(Player, Amount)
	else
		local Item = ItemService:CreateItem(Loot.Name, Loot.Amount)
		local Received = InventoryService:GiveItemToPlayer(Player, Item)
		Loot.Amount -= Received
	end

	Box.Looting = false
	if Loot.Amount < PreviousAmount then
		RenderService:RenderForPlayer(Player, "FloorDrop", "PickAnim", { Character = Character })
	end

	if Loot.Amount > 0 then
		Prompt.ObjectText = GetLootText(Loot)
		AlertService:AlertPlayer(Player, "Make room in your backpack to collect the rest of the loot.", "Warn")
		return
	end

	Prompt:Destroy()
	SetState(Box, "Looted")
	task.delay(Config.LootedLifetime, function()
		Box.Model:Destroy()
	end)
end

local function Open(Box: Box, Prompt: ProximityPrompt, Player: Player)
	if Box.State ~= "Closed" or not Prompt.Enabled then
		return
	end

	local Character = GetInteractor(Player, Box)
	local Root = Character and Character.PrimaryPart
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	if not Character or not Root or not Humanoid or Root.Anchored or Character:GetAttribute("SkillLockMovement") then
		return
	end

	local Facing = GetOpeningCFrame(Box, Character, Root)
	local Loot = RollLoot(Box.Config)
	if not Facing or not Loot then
		return
	end

	Prompt:Destroy()
	local ReleasePosition = HoldOpeningPosition(Box, Character, Root, Humanoid, Facing)
	Box.Model:SetAttribute(Config.OpeningTimeAttribute, workspace:GetServerTimeNow())
	SetState(Box, "Opening")
	RewardBoxService.Client.PlayOpening:Fire(Player, Character)

	task.delay(Config.OpeningDuration, function()
		ReleasePosition()
		if not Box.Model:IsDescendantOf(workspace) then
			return
		end

		Box.Model:SetAttribute(Config.OpenedTimeAttribute, workspace:GetServerTimeNow())
		SetState(Box, "Open")

		local LootPrompt: ProximityPrompt = InteractionService:CreateButton(
			Box.Part, Enum.KeyCode.F, "", "LootRewardBox", Config.InteractionDistance, "Loot"
		)
		LootPrompt.ObjectText = GetLootText(Loot)
		LootPrompt.Triggered:Connect(function(Looter: Player)
			Collect(Box, Loot, LootPrompt, Looter)
		end)

		task.delay(Config.UnclaimedLifetime, function()
			if Box.State == "Open" and Box.Model.Parent then
				Box.Model:Destroy()
			end
		end)
	end)
end

local function Spawn(Region: Region)
	if not Region.Folder:IsDescendantOf(workspace) or Region.ActiveCount >= Region.Config.MaxActive then
		return
	end

	local Available = {}
	for _, Template in Region.Templates do
		if not Region.Occupied[Template] then
			table.insert(Available, Template)
		end
	end

	if #Available == 0 then
		return
	end

	local Template = Available[math.random(#Available)]
	local Model = Template:Clone()
	local Part = assert(Model.PrimaryPart, "Reward Box clone is missing its PrimaryPart")
	local AnimationController = Model:FindFirstChildWhichIsA("AnimationController")
	if AnimationController and not AnimationController:FindFirstChildWhichIsA("Animator") then
		local Animator = Instance.new("Animator")
		Animator.Parent = AnimationController
	end

	Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	Region.Occupied[Template] = true
	Region.ActiveCount += 1
	Model.Destroying:Once(function()
		Region.Occupied[Template] = nil
		Region.ActiveCount -= 1
		task.delay(Region.Config.RespawnTime, Spawn, Region)
	end)

	local Box: Box = {
		Model = Model,
		Part = Part,
		Config = Region.Config,
		State = "Closed",
		Looting = false,
	}
	SetState(Box, "Closed")
	Model:AddTag(Config.Tag)

	local Prompt: ProximityPrompt = InteractionService:CreateButton(
		Part, Enum.KeyCode.F, "", "OpenRewardBox", Config.InteractionDistance, "Open"
	)
	Prompt.ObjectText = "Reward Box"
	Prompt.Triggered:Connect(function(Player: Player)
		Open(Box, Prompt, Player)
	end)
	Model.Parent = Region.Folder
end

function RewardBoxService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	CharacterService = Knit.GetService("CharacterService")
	DataService = Knit.GetService("DataService")
	DebounceService = Knit.GetService("DebounceService")
	InteractionService = Knit.GetService("InteractionService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	LayerService = Knit.GetService("LayerService")
	RenderService = Knit.GetService("RenderService")
	RewardService = Knit.GetService("RewardService")
	TetsuService = Knit.GetService("TetsuService")
end

function RewardBoxService.KnitStart()
	local Root = workspace:FindFirstChild("RewardBoxes")
	if not Root then
		return
	end

	for Name, Settings in Config.Regions do
		local Folder = Root:FindFirstChild(Name)
		if not Folder then
			continue
		end

		local Region: Region = {
			Folder = Folder,
			Config = Settings,
			Templates = {},
			Occupied = {},
			ActiveCount = 0,
		}
		for _, Template in Folder:GetChildren() do
			if Template:IsA("Model") and Template.PrimaryPart and Template.Archivable then
				table.insert(Region.Templates, Template)
				Template.Parent = nil
			end
		end

		for _ = 1, math.min(Settings.MaxActive, #Region.Templates) do
			Spawn(Region)
		end
	end
end

return RewardBoxService
