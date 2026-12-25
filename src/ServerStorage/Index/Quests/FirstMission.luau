local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local IntroConfig = require(ReplicatedStorage.Shared.IntroCutsceneConfig)
local BanditConfig = require(ServerStorage.Services.Services.AIService.Configs.FirstMissionBandit)

local QUEST = "FirstMission"

local FirstMission = {
	Name = QUEST,
	CanAbandon = false,
	OnStart = function(_Player: Player): boolean
		return true
	end,
}
local TITLE = "A New Beginning"
local ROLE_TAG = "FirstMissionTarget"
local BODY_GROUP = "FirstMissionEntity"
local WALL_GROUP = "FirstMissionWall"
local RUMMAGE_ANIMATION = ReplicatedStorage.Assets.Animations.Misc.NpcRoutines.MoveHands.AnimationId
local BANDIT_LIFE = BanditConfig.Lifes["1"]
local KIHEI_NAME = "Kihei"
local FIGHT_DELAY = 1
local RUN_SPEED_GAP = 6
local RUN_SPEED_MULTIPLIER = 0.75
local LOOT = { Bandage = 5, ["Medium Cooked Meat"] = 4, Tetsu = 38 }
-- Aim through the eastern fog wall along the beach.
local FLEE_DESTINATION = Vector3.new(674, 7, 25)
local ESCAPE_DISTANCE = 100
local WAYPOINT_SPACING = 100
local WALK_WAYPOINT_SPACING = 60
local FLAT = Vector3.new(1, 0, 1)
local PROMPT_OBJECTS = { Fisherman = "Kawashiri", Bandit = KIHEI_NAME, Katana = "Basic Katana", Crate = "Supplies" }

type RewardAmounts = { [string]: number }

type Supply = {
	Anchor: BasePart,
	Rewards: RewardAmounts,
}

type Progress = {
	Stage: string?,
	IntroWeapon: string?,
	Katana: string?,
	Equipped: boolean?,
	Persuaded: boolean?,
	BanditHealth: number?,
	Outcome: string?,
	SupplyLoot: { [string]: RewardAmounts }?,
	Loot: RewardAmounts?,
	Tetsu: boolean?,
}

type Scene = {
	Player: Player,
	Layer: number,
	Progress: Progress,
	Fisherman: Model?,
	Bandit: Model?,
	Pickup: Model?,
	Supplies: { Supply },
	Target: ObjectValue?,
	Prompts: { [string]: ProximityPrompt },
	PromptActions: { [ProximityPrompt]: () -> () },
	Fleeing: boolean?,
	FleePrepared: boolean?,
	FleeGoal: Vector3?,
	FleeExit: Vector3?,
	Looting: boolean?,
}

local Scenes: { [Player]: Scene } = {}
local Bandits: { [Model]: Scene } = {}
local WallFolder: Folder?
local DataService
local CharacterService
local IntroCutsceneService
local LayerService
local QuestService
local ObjectiveService
local InventoryService
local ItemService
local StanceService
local PlaceService
local AlertService
local DialogService
local TetsuService
local MobService
local AIService
local NpcPathService
local WeaponService
local AnimationService
local RenderService
local DebounceService
local ExecutionService
local InCombatService
local RagdollService
local WaterService

local function GetAssets(): Folder?
	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	return (Quests and Quests:FindFirstChild(QUEST)) :: Folder?
end

local function GetProgress(Player: Player): Progress?
	local Data = DataService:GetData(Player)
	return Data and Data.FirstMission
end

local function IsActive(Scene: Scene): boolean
	return Scenes[Scene.Player] == Scene and Scene.Player.Parent == Players and Scene.Progress.Stage ~= "Complete"
end

local function CanAct(Scene: Scene): boolean
	local Player = Scene.Player
	local Character = Player.Character
	return IsActive(Scene) and LayerService:GetLayer(Player) == Scene.Layer
		and Character ~= nil and Character:GetAttribute("Loaded") == true
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Downed")
		and not Player:GetAttribute("InIntroCutscene")
end

local function Mark(Role: string, Model: Instance)
	Model:SetAttribute("FirstMissionRole", Role)
	CollectionService:AddTag(Model, ROLE_TAG)
end

function FirstMission:Interact(Player: Player, Prompt: ProximityPrompt): boolean
	local Scene = Scenes[Player]
	local Action = Scene and Scene.PromptActions[Prompt]
	local Root = Player.Character and Player.Character.PrimaryPart
	local Parent = Prompt.Parent
	if not Scene or not Action or not CanAct(Scene) or not Root or not Prompt.Enabled
		or not Parent or not Parent:IsA("BasePart") or not Parent:IsDescendantOf(workspace)
		or not LayerService:CanInteract(Player, Parent) or (Root.Position - Parent.Position).Magnitude > 11 then
		return false
	end

	Action()
	return true
end

local function AddPrompt(
	Scene: Scene,
	Role: string,
	Parent: BasePart,
	Label: string,
	Callback: () -> (),
	TargetId: string?
)
	local Prompt = Instance.new("ProximityPrompt")
	Prompt.ActionText = Label
	Prompt.ObjectText = PROMPT_OBJECTS[Role]
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.RequiresLineOfSight = false
	Prompt.MaxActivationDistance = 10
	Prompt.Enabled = false
	Prompt.Parent = Parent
	Scene.Prompts[TargetId or Role] = Prompt
	Scene.PromptActions[Prompt] = Callback

	Prompt.Triggered:Connect(function(Player: Player)
		FirstMission:Interact(Player, Prompt)
	end)
end

local function CreateWalls(Template: Folder)
	if WallFolder then
		return
	end

	local Folder = Instance.new("Folder")
	Folder.Name = "FirstMissionWalls"
	for _, Source in Template:QueryDescendants("BasePart") do
		local Part = Source :: BasePart
		if not Part.CanCollide then
			continue
		end

		local Collider = Instance.new("Part")
		Collider.Name = Part.Name
		Collider.Size = Part.Size
		Collider.CFrame = Part.CFrame
		Collider.Transparency = 1
		Collider.Anchored = true
		Collider.CanTouch = false
		Collider.CastShadow = false
		Collider.CollisionGroup = WALL_GROUP
		Collider.Parent = Folder
	end

	for _, Group in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(WALL_GROUP, Group.name, Group.name == BODY_GROUP)
	end
	Folder.Parent = workspace
	WallFolder = Folder
end

local function HidePublicNpc(Scene: Scene, Npc: Instance)
	if LayerService:IsShared(Npc) then
		LayerService:HideSharedEntityForLayer(Npc, Scene.Layer)
	end
end

local function GetSupplyLoot(Scene: Scene): { [string]: RewardAmounts }
	local Progress = Scene.Progress
	if Progress.SupplyLoot then
		return Progress.SupplyLoot
	end

	-- Assign previously collected rewards to the crates before allowing further collection.
	local Legacy = table.clone(Progress.Loot or {})
	Legacy.Tetsu = if Progress.Tetsu then LOOT.Tetsu else 0
	local Claimed: { [string]: RewardAmounts } = {}
	for _, Supply in Scene.Supplies do
		local Rewards: RewardAmounts = {}
		for Name, Total in Supply.Rewards do
			local AlreadyCollected = math.clamp(Legacy[Name] or 0, 0, Total)
			Rewards[Name] = AlreadyCollected
			Legacy[Name] = (Legacy[Name] or 0) - AlreadyCollected
		end
		Claimed[Supply.Anchor.Name] = Rewards
	end
	Progress.SupplyLoot = Claimed
	Progress.Loot = nil
	Progress.Tetsu = nil
	return Claimed
end

local function HasSupplies(Supply: Supply, Claimed: RewardAmounts?): boolean
	for Name, Total in Supply.Rewards do
		if Total > (Claimed and Claimed[Name] or 0) then
			return true
		end
	end
	return false
end

local function Publish(Scene: Scene)
	local Player, Progress = Scene.Player, Scene.Progress
	local Targets, Objectives = {}, {}
	local function AddTarget(Role: string, Label: string, Target: PVInstance?, Highlight: boolean?)
		if Target then
			table.insert(Targets, { Role = Role, Label = Label, Position = Target:GetPivot().Position, Highlight = Highlight })
		end
	end

	local function Add(Role: string, Label: string, Target: PVInstance?, Highlight: boolean?)
		AddTarget(Role, Label, Target, Highlight)
		table.insert(Objectives, { Name = Label, CurrentAmount = 0, TargetAmount = 1 })
	end

	local Stage = Progress.Stage
	local PendingSupplies: { [string]: boolean } = {}
	if Stage == "Loot" then
		local Claimed = GetSupplyLoot(Scene)
		for _, Supply in Scene.Supplies do
			local Id = Supply.Anchor.Name
			PendingSupplies[Id] = HasSupplies(Supply, Claimed[Id])
		end
	end

	for Role, Prompt in Scene.Prompts do
		if Prompt.Parent then
			Prompt.Enabled = if Role == "Fisherman"
				then Stage == "Meet" or Stage == "Return"
				elseif Role == "Katana" then Stage == "Pickup"
				elseif Role == "Bandit" then Stage == "Explore" or Stage == "Threat"
				else PendingSupplies[Role] == true
		end
	end
	if Stage == "Meet" then
		Add("Fisherman", "Talk to Kawashiri", Scene.Fisherman)
	elseif Stage == "Pickup" then
		Add("Katana", "Recover your katana", Scene.Pickup, true)
	elseif Stage == "Explore" then
		if not Progress.Equipped then
			Add("", "Equip the Basic Katana", nil)
		else
			Add("Bandit", "Investigate the shipwreck", Scene.Bandit)
		end
	elseif Stage == "Threat" then
		Add("Bandit", "Talk to Kihei", Scene.Bandit)
	elseif Stage == "Fight" then
		Add("Bandit", "Fight Kihei", Scene.Bandit)
	elseif Stage == "Flee" then
		Add("Bandit", "Let Kihei escape", Scene.Bandit)
	elseif Stage == "Loot" then
		local Collected = 0
		for _, Supply in Scene.Supplies do
			local Anchor = Supply.Anchor
			if PendingSupplies[Anchor.Name] then
				AddTarget(Anchor.Name, "Supplies", Anchor)
			else
				Collected += 1
			end
		end
		table.insert(Objectives, { Name = "Search the crates", CurrentAmount = Collected, TargetAmount = #Scene.Supplies })
	elseif Stage == "Return" then
		Add("Fisherman", "Return to Kawashiri", Scene.Fisherman)
	end

	QuestService:PublishStory(Player, {
		Name = QUEST,
		Targets = Targets,
		EquipItem = if Stage == "Explore" and not Progress.Equipped then Progress.Katana else nil,
	})
	ObjectiveService:AddObjective(Player, QUEST, Objectives, TITLE, false)
end

local function ChangeStage(Scene: Scene, Stage: string)
	Scene.Progress.Stage = Stage
	DataService:Checkpoint(Scene.Player)
	Publish(Scene)
end

local function RemoveBandit(Scene: Scene)
	local Bandit = Scene.Bandit
	if Bandit then
		Bandits[Bandit] = nil
		NpcPathService:Cancel(Bandit)
		Bandit:Destroy()
		Scene.Bandit = nil
	end
end

local function ResolveBandit(Scene: Scene, Outcome: string)
	if not IsActive(Scene) or Scene.Progress.Stage ~= "Flee" then
		return
	end

	Scene.Progress.Outcome = Outcome
	ChangeStage(Scene, "Loot")
end

local function SetBanditRunSpeed(Scene: Scene, Bandit: Model)
	local Character = Scene.Player.Character
	local PlayerSpeed = Character and Character:GetAttribute("RunningWalkSpeed")
	local Speed = if typeof(PlayerSpeed) == "number"
		then math.max(1, (PlayerSpeed - RUN_SPEED_GAP) * RUN_SPEED_MULTIPLIER)
		else BANDIT_LIFE.RunSpeed
	Bandit:SetAttribute("RunningWalkSpeed", Speed)
end

local function GetFleeRoute(Position: Vector3): (Vector3, Vector3?)
	local Walls = WallFolder
	local TowardBeach = (Position - FLEE_DESTINATION) * FLAT
	if Walls and TowardBeach.Magnitude > 1 then
		local Params = RaycastParams.new()
		Params.FilterType = Enum.RaycastFilterType.Include
		Params.FilterDescendantsInstances = { Walls }
		Params.CollisionGroup = BODY_GROUP

		-- Trace back from outside to find the far edge of the wall on this line.
		local Hit = workspace:Raycast(FLEE_DESTINATION, TowardBeach, Params)
		if Hit then
			return Hit.Position - TowardBeach.Unit * (ESCAPE_DISTANCE + 2), Hit.Position
		end
	end

	return FLEE_DESTINATION, nil
end

local function CanContinueEscape(Scene: Scene): boolean
	local Progress = Scene.Progress
	return IsActive(Scene) and (Progress.Stage == "Flee" or Progress.Outcome == "Escaped" or Progress.Outcome == "PlayerDefeated")
end

local function OnBanditInWater(Scene: Scene, Bandit: Model): boolean
	local Stage = Scene.Progress.Stage
	if Scene.Bandit ~= Bandit or not IsActive(Scene) or (Stage ~= "Fight" and not CanContinueEscape(Scene)) then
		return false
	end

	RemoveBandit(Scene)
	if Stage == "Fight" then
		Scene.Progress.Outcome = "Escaped"
		ChangeStage(Scene, "Loot")
	else
		ResolveBandit(Scene, "Escaped")
	end
	return true
end

local function StartFlee(Scene: Scene)
	local Bandit = Scene.Bandit
	if Scene.Fleeing or not Bandit or not CanContinueEscape(Scene) then
		return
	end

	local Run = Scene.Progress.Outcome ~= "PlayerDefeated"
	if not Scene.FleePrepared then
		Scene.FleePrepared = true
		Bandit:SetAttribute("FirstMissionFleeing", true)
		if Scene.Target then
			Scene.Target.Value = nil
		end
		local Runner = Bandit:FindFirstChild("Runner")
		if Runner then
			Runner:SetAttribute("Enabled", false)
		end

		LayerService:SetEntityBodyCollisionGroup(Bandit, "LayerEntity")
		Bandit:SetAttribute("InCombat", false)
		Bandit:SetAttribute("RoutineAnimation", nil)
		DebounceService:RemoveCharacterDebounces(Bandit)
		AnimationService:StopAttackAnimations(Bandit)
		AnimationService:StopAnimationFind(Bandit, "Hit_")
		AnimationService:StopAnimationFind(Bandit, "PostureBreak")
		Bandit:SetAttribute("Attack", false)
		Bandit:SetAttribute("Attacking", false)
		WeaponService:SetEquippedState(Bandit, false)
		WeaponService:UnloadRightWeapon(Bandit)
		Bandit:SetAttribute("Weapon", nil)
		Bandit:SetAttribute("NpcCanRun", Run)
		if Run then
			SetBanditRunSpeed(Scene, Bandit)
			RenderService:RenderForPlayer(Scene.Player, "Misc", "SpeechBubble", {
				Character = Bandit,
				Text = "Please, forgive me!",
			})
		end

		local Root = Bandit.PrimaryPart
		local Knockback = Root and Root:FindFirstChild("Knockback")
		if Knockback and Knockback:IsA("Attachment") then
			Knockback:Destroy()
		end
		if Bandit:GetAttribute("Ragdoll") then
			RagdollService:Unragdoll(Bandit)
		end
	end

	if Bandit:GetAttribute("Ragdoll") or Bandit:GetAttribute("Downed") then
		return
	end
	Scene.Fleeing = true

	local function CanFlee(): boolean
		return CanContinueEscape(Scene) and Bandit:IsDescendantOf(workspace)
			and not Bandit:GetAttribute("Died") and not Bandit:GetAttribute("Downed") and not Bandit:GetAttribute("Ragdoll")
	end

	task.spawn(function()
		if not CanFlee() then
			Scene.Fleeing = false
			return
		end

		local Position = Bandit:GetPivot().Position
		local Goal = Scene.FleeGoal
		if not Goal then
			Goal, Scene.FleeExit = GetFleeRoute(Position)
			Scene.FleeGoal = Goal
		end
		local Spacing = if Run then WAYPOINT_SPACING else WALK_WAYPOINT_SPACING
		local Steps = math.max(1, math.ceil(((Goal - Position) * FLAT).Magnitude / Spacing))
		local Waypoints = {}
		-- Collinear points keep MoveTo within its timeout without steering the bandit around the fog.
		for Step = 1, Steps do
			table.insert(Waypoints, Position:Lerp(Goal, Step / Steps))
		end

		local Exit = Scene.FleeExit
		local WatchExit: RBXScriptConnection?
		if Exit and Scene.Progress.Stage == "Flee" then
			local Direction = ((Goal - Exit) * FLAT).Unit
			WatchExit = RunService.PostSimulation:Connect(function()
				if Scene.Progress.Stage == "Flee" and CanFlee()
					and (Bandit:GetPivot().Position - Exit):Dot(Direction) >= 0 then
					if WatchExit then
						WatchExit:Disconnect()
						WatchExit = nil
					end
					Bandit:SetAttribute("ForceField", true)
					ResolveBandit(Scene, "Escaped")
				end
			end)
		end

		local Reached = NpcPathService:WalkWaypoints(Bandit, Waypoints, Run)
		if WatchExit then
			WatchExit:Disconnect()
		end
		Scene.Fleeing = false
		if CanFlee() then
			if Reached then
				ResolveBandit(Scene, "Escaped")
				RemoveBandit(Scene)
			else
				task.delay(1, StartFlee, Scene)
			end
		end
	end)
end

function FirstMission:OnPlayerDefeated(Player: Player, Character: Model)
	local Scene = Scenes[Player]
	local Bandit = Scene and Scene.Bandit
	if not Scene or not Bandit or not IsActive(Scene) or Scene.Progress.Stage ~= "Fight"
		or (Player.Character and Player.Character ~= Character) then
		return
	end

	Scene.Progress.Outcome = "PlayerDefeated"
	Bandit:SetAttribute("ForceField", true)
	ChangeStage(Scene, "Loot")
	InCombatService:SetInCombat(Character, false, Bandit)
	StartFlee(Scene)
end

local function StartFight(Scene: Scene)
	local Bandit, Target = Scene.Bandit, Scene.Target
	if not CanAct(Scene) or Scene.Progress.Stage ~= "Fight" or not Bandit or not Target then
		return
	end

	Bandit:SetAttribute("RoutineAnimation", nil)
	Bandit:SetAttribute("ForceField", false)
	Bandit:SetAttribute("SpawnCFrame", Bandit:GetPivot())
	Target.Value = Scene.Player.Character
	if not Bandit:FindFirstChild("Runner") then
		AIService:AddAI(Bandit, "Bandit", "FirstMissionBandit")
	end
	SetBanditRunSpeed(Scene, Bandit)
	Bandit:SetAttribute("Health", math.min(Scene.Progress.BanditHealth or BANDIT_LIFE.Health, BANDIT_LIFE.Health))
end

function FirstMission:LimitBanditDamage(Bandit: Model, Attacker: Model?, Health: number): number
	local Scene = Bandits[Bandit]
	if not Scene then
		return Health
	end
	if not CanAct(Scene) or not Attacker or Attacker ~= Scene.Player.Character then
		return Bandit:GetAttribute("Health")
	end

	local Progress = Scene.Progress
	if Progress.Stage == "Fight" and Health < BANDIT_LIFE.Health * 0.5 then
		Health = math.max(1, Health)
		Progress.BanditHealth = Health
		Bandit:SetAttribute("FirstMissionFleeing", true)
		ChangeStage(Scene, "Flee")
		task.defer(StartFlee, Scene)
	elseif Progress.Stage == "Fight" or Progress.Stage == "Flee" then
		Progress.BanditHealth = Health
	end
	return Health
end

local function Loot(Scene: Scene, Supply: Supply)
	if Scene.Looting or Scene.Progress.Stage ~= "Loot" then
		return
	end
	Scene.Looting = true

	local Player = Scene.Player
	local Claimed = GetSupplyLoot(Scene)
	local Id = Supply.Anchor.Name
	local Rewards = Claimed[Id] or {}
	Claimed[Id] = Rewards
	for Name, Total in Supply.Rewards do
		local Count = Rewards[Name] or 0
		local Remaining = Total - Count
		if Remaining > 0 then
			if Name == "Tetsu" then
				Rewards[Name] = Total
				TetsuService:AddTetsu(Player, Remaining)
			else
				local Added = InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(Name, Remaining))
				Rewards[Name] = Count + Added
			end
		end
	end

	Scene.Looting = false
	if HasSupplies(Supply, Rewards) then
		AlertService:AlertPlayer(Player, "Make room in your backpack to collect the rest of the supplies.", "Warn")
	end
	for _, Crate in Scene.Supplies do
		if HasSupplies(Crate, Claimed[Crate.Anchor.Name]) then
			DataService:Checkpoint(Player)
			Publish(Scene)
			return
		end
	end
	ChangeStage(Scene, "Return")
end

local function CreateSupply(Scene: Scene, Anchors: Folder, Crate: Model, Index: number, CrateCount: number)
	local Anchor = Instance.new("Part")
	Anchor.Name = "Supply" .. Index
	Anchor.Size = Vector3.one
	Anchor.CFrame = Crate:GetPivot() + Vector3.yAxis * 1.5
	Anchor.Transparency = 1
	Anchor.Anchored = true
	Anchor.CanCollide = false
	Anchor.CanQuery = false
	Anchor.CanTouch = false
	Anchor.Parent = Anchors
	Mark(Anchor.Name, Anchor)

	local Rewards: RewardAmounts = {}
	for Name, Total in LOOT do
		Rewards[Name] = math.floor(Total / CrateCount) + (if Index <= Total % CrateCount then 1 else 0)
	end
	local Supply: Supply = { Anchor = Anchor, Rewards = Rewards }
	table.insert(Scene.Supplies, Supply)

	AddPrompt(Scene, "Crate", Anchor, "Search crate", function()
		Loot(Scene, Supply)
	end, Anchor.Name)
end

local function CreateSupplyAnchors(Scene: Scene)
	local Crates: { Model } = {}
	for _, Item in ReplicatedStorage.Assets.Quests.Shipwreck:GetChildren() do
		if Item:IsA("Model") then
			table.insert(Crates, Item)
		end
	end
	assert(#Crates > 0, "Shipwreck needs a crate model")
	-- Keep each crate's saved loot tied to the same location across sessions.
	table.sort(Crates, function(Left: Model, Right: Model): boolean
		local A, B = Left:GetPivot().Position, Right:GetPivot().Position
		if A.X ~= B.X then
			return A.X < B.X
		end
		if A.Z ~= B.Z then
			return A.Z < B.Z
		end
		return A.Y < B.Y
	end)

	local Anchors = Instance.new("Folder")
	Anchors.Name = "FirstMissionSupplyAnchors"
	LayerService:RegisterTemporaryEntity(Anchors, Scene.Layer)
	for Index, Crate in Crates do
		CreateSupply(Scene, Anchors, Crate, Index, #Crates)
	end
	Anchors.Parent = workspace
end

local function TalkToBandit(Scene: Scene)
	local Bandit = Scene.Bandit
	local Progress = Scene.Progress
	if (Progress.Stage ~= "Explore" and Progress.Stage ~= "Threat") or not Bandit then
		return
	end
	if not Progress.Equipped then
		AlertService:AlertPlayer(Scene.Player, "Equip the katana from your inventory first.", "Warn")
		return
	end

	Bandit:SetAttribute("RoutineAnimation", nil)
	local Threat = {
		npcName = KIHEI_NAME,
		npcText = "Go on, draw it. If you want those crates back, you'll have to take them from me.",
		answers = { {
			actionType = "exit",
			callback = function()
				ChangeStage(Scene, "Fight")
				task.delay(FIGHT_DELAY, StartFight, Scene)
			end,
		} },
	}
	if Progress.Stage == "Threat" then
		DialogService:StartModelDialog(Scene.Player, Bandit, { Threat })
		return
	end

	local Intimidate = {
		actionType = "intimidate",
		nextDialog = 3,
		callback = function()
			ChangeStage(Scene, "Threat")
		end,
	}
	local Refusal = {
		npcName = KIHEI_NAME,
		npcText = "Yours? I pulled them out of the surf myself. I'm keeping what I found.",
		answers = { Intimidate },
	}
	local Opening = {
		npcName = KIHEI_NAME,
		npcText = "I thought the tide had taken you. Walk away while you still can. These crates are mine.",
		answers = {
			{ text = "Those things are mine.", nextDialog = 2, callback = function()
				Progress.Persuaded = true
				DataService:Checkpoint(Scene.Player)
			end },
			Intimidate,
		},
	}
	DialogService:StartModelDialog(Scene.Player, Bandit, { if Progress.Persuaded then Refusal else Opening, Refusal, Threat })
end

local function Finish(Scene: Scene)
	if not CanAct(Scene) or Scene.Progress.Stage ~= "Return" then
		return
	end

	local Player = Scene.Player
	local Assets = GetAssets()
	local NextQuest = Assets and Assets:GetAttribute("NextQuest")
	Scene.Progress.Stage = "Complete"
	QuestService:CompleteQuest(Player, QUEST)
	ObjectiveService:ClearObjective(Player, QUEST, true)
	FirstMission:Cleanup(Player)

	if typeof(NextQuest) == "string" and NextQuest ~= QUEST
		and NextQuest ~= "SecondMission" and NextQuest ~= "ShrineOffering" then
		QuestService:GiveQuest(Player, NextQuest)
	else
		QuestService:CharacterReady(Player)
	end
	DataService:Checkpoint(Player)
end

local function TalkToFisherman(Scene: Scene)
	local Stage = Scene.Progress.Stage
	if not Scene.Fisherman or not CanAct(Scene) then
		return
	end
	if Stage == "Meet" then
		DialogService:StartModelDialog(Scene.Player, Scene.Fisherman, { {
			npcName = "Kawashiri",
			npcText = "I found you unconscious on the beach. Your belongings are still in the wreck. I saw someone rummaging through the crates, so be careful.",
			answers = { { text = "I'll go get my things.", callback = function()
				ChangeStage(Scene, "Pickup")
			end } },
		} })
	elseif Stage == "Return" then
		if not Scene.Progress.Equipped then
			AlertService:AlertPlayer(Scene.Player, "Equip the katana from your inventory first.", "Warn")
			return
		end

		local KilledKihei = Scene.Progress.Outcome == "Killed"
		local ClosingText = if KilledKihei
			then "Think about it. When you're ready, come back. I have a favor to ask."
			else "Glad you made it back safely. Now that you're back on your feet, talk with me later I have a favor to ask."
		local Dialog = { {
			npcName = "Kawashiri",
			npcText = ClosingText,
			answers = { { text = if KilledKihei then "Continue" else "...", callback = function()
				task.defer(Finish, Scene)
			end } },
		} }

		if KilledKihei then
			table.insert(Dialog, 1, {
				npcName = "Kawashiri",
				npcText = "He was running away. I saw it from here. Tell me something… what more did you want from him?",
				answers = { { text = "…", nextDialog = 2 } },
			})
		end

		DialogService:StartModelDialog(Scene.Player, Scene.Fisherman, Dialog)
	end
end

local function PickKatana(Scene: Scene)
	if Scene.Progress.Stage ~= "Pickup" or not Scene.Pickup then
		return
	end

	local Added, Id = InventoryService:GiveItemToPlayer(Scene.Player, ItemService:CreateItem(IntroConfig.StarterWeapon, 1))
	if Added == 0 or not Id then
		AlertService:AlertPlayer(Scene.Player, "Make room in your backpack to pick up the katana.", "Warn")
		return
	end
	Scene.Progress.Katana = Id
	Scene.Pickup:Destroy()
	local Prompt = Scene.Prompts.Katana
	Scene.PromptActions[Prompt] = nil
	Scene.Prompts.Katana = nil
	Scene.Pickup = nil
	ChangeStage(Scene, "Explore")
end

local function CreateScene(Scene: Scene, Assets: Folder)
	local FishermanPosition = Assets.KawashiriFirstPosition :: BasePart
	local BanditSpawn = Assets.BanditSpawn :: BasePart
	local PublicNpcs = workspace:FindFirstChild("NPCs")
	local Original = PublicNpcs and PublicNpcs:FindFirstChild("Kawashiri") :: Model?
	assert(Original, "Kawashiri is missing")

	local Fisherman = Original:Clone()
	Fisherman:SetAttribute("DisableNpcRoutine", true)
	Fisherman:SetAttribute("RoutineActivity", nil)
	Fisherman:SetAttribute("RoutineAnimation", nil)
	Fisherman:SetAttribute("RoutineAnimationStartedAt", nil)
	Fisherman:PivotTo(FishermanPosition.CFrame)
	for _, Prompt in Fisherman:QueryDescendants("ProximityPrompt") do
		Prompt:Destroy()
	end
	assert(Fisherman.PrimaryPart, "Kawashiri needs a PrimaryPart")
	Fisherman.PrimaryPart.Anchored = true
	LayerService:RegisterTemporaryEntity(Fisherman, Scene.Layer)
	Mark("Fisherman", Fisherman)
	Scene.Fisherman = Fisherman
	Fisherman.Parent = workspace
	AddPrompt(Scene, "Fisherman", Fisherman.PrimaryPart, "Talk", function()
		TalkToFisherman(Scene)
	end)

	if not Scene.Progress.Stage or Scene.Progress.Stage == "Meet" or Scene.Progress.Stage == "Pickup" then
		local Pickup = Assets.PickWeapon:Clone() :: Model
		for _, Part in Pickup:QueryDescendants("BasePart") do
			(Part :: BasePart).Anchored = true
		end
		assert(Pickup.PrimaryPart, "PickWeapon needs a PrimaryPart")
		LayerService:RegisterTemporaryEntity(Pickup, Scene.Layer)
		Mark("Katana", Pickup)
		Scene.Pickup = Pickup
		Pickup.Parent = workspace
		AddPrompt(Scene, "Katana", Pickup.PrimaryPart, "Pick up katana", function()
			PickKatana(Scene)
		end)
	end

	CreateSupplyAnchors(Scene)

	local Progress = Scene.Progress
	if Progress.Stage == "Loot" or Progress.Stage == "Return" then
		return
	end

	local Bandit = assert(MobService:CreateMob("Default", "FirstMissionBandit", Scene.Layer), "First mission Kihei is missing")
	if not IsActive(Scene) then
		Bandit:Destroy()
		return
	end

	Bandit.Name = KIHEI_NAME
	Bandit:SetAttribute("AssignedTargetAI", true)
	Bandit:SetAttribute("NoRewards", true)
	Bandit:SetAttribute("OutgoingDamageMultiplier", BanditConfig.DamageMultiplier)
	Bandit:SetAttribute("Stance", "Beginner")
	WeaponService:LoadWeapon(Bandit, IntroConfig.StarterWeapon, nil, "Beginner")
	WeaponService:SetEquippedState(Bandit, false)
	Bandit:SetAttribute("MaxHealth", BANDIT_LIFE.Health)
	Bandit:SetAttribute("Health", math.clamp(Progress.BanditHealth or BANDIT_LIFE.Health, 1, BANDIT_LIFE.Health))
	Bandit:SetAttribute("ForceField", Progress.Stage ~= "Flee")
	if Progress.Stage ~= "Threat" and Progress.Stage ~= "Fight" and Progress.Stage ~= "Flee" then
		Bandit:SetAttribute("RoutineAnimation", RUMMAGE_ANIMATION)
		Bandit:SetAttribute("RoutineAnimationStartedAt", workspace:GetServerTimeNow())
	end
	Bandit:PivotTo(BanditSpawn.CFrame)
	Mark("Bandit", Bandit)
	Scene.Bandit = Bandit
	Bandits[Bandit] = Scene

	local Target = Instance.new("ObjectValue")
	Target.Name = "RoninTarget"
	Target.Parent = Bandit
	Scene.Target = Target
	Bandit.Parent = workspace.Entity
	WaterService:TrackNPC(Bandit, function(): boolean
		return OnBanditInWater(Scene, Bandit)
	end)
	if Progress.Stage == "Flee" and Progress.BanditHealth == 0 then
		Bandit:SetAttribute("Health", 0)
		Bandit:SetAttribute("Downed", true)
	end

	AddPrompt(Scene, "Bandit", assert(Bandit.PrimaryPart, "Bandit needs a PrimaryPart"), "Talk", function()
		TalkToBandit(Scene)
	end)
	Bandit:GetAttributeChangedSignal("Died"):Connect(function()
		if Bandit:GetAttribute("Died") then
			-- Let the execution event attribute the kill before resolving other causes of death.
			task.defer(ResolveBandit, Scene, "Escaped")
		end
	end)
	Bandit:GetAttributeChangedSignal("Downed"):Connect(function()
		if CanContinueEscape(Scene) then
			if Bandit:GetAttribute("Downed") then
				NpcPathService:Cancel(Bandit)
			else
				StartFlee(Scene)
			end
		end
	end)
	Bandit:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		if not CanContinueEscape(Scene) then
			return
		end
		if Bandit:GetAttribute("Ragdoll") then
			NpcPathService:Cancel(Bandit)
		else
			StartFlee(Scene)
		end
	end)
end

local function EnsureScene(Player: Player): Scene?
	local Current = Scenes[Player]
	if Current then
		return Current
	end
	local Progress, Assets = GetProgress(Player), GetAssets()
	if not Progress or not Assets or Progress.Stage == "Complete" then
		return nil
	end

	local Layer = LayerService:CreateLayer(QUEST, BODY_GROUP)
	local Scene: Scene = { Player = Player, Layer = Layer, Progress = Progress, Supplies = {}, Prompts = {}, PromptActions = {} }
	Scenes[Player] = Scene
	local Success, Error = pcall(function()
		CreateWalls(Assets.VisibleFog :: Folder)
		for _, Npc in workspace.NPCs:GetChildren() do
			HidePublicNpc(Scene, Npc)
		end
		assert(LayerService:SetLayer(Player, Layer, true))
		CreateScene(Scene, Assets)
	end)
	if not Success then
		warn("[FirstMission]", Error)
		FirstMission:Cleanup(Player)
		return nil
	end
	if not IsActive(Scene) then
		return nil
	end

	Player:SetAttribute("FirstMissionActive", true)
	return Scene
end

function FirstMission:IsInProgress(Player: Player): boolean
	local Progress = GetProgress(Player)
	return Progress ~= nil and Progress.Stage ~= nil and Progress.Stage ~= "Complete"
end

function FirstMission:UsesIntroWeapon(Player: Player): boolean
	local Data = DataService:GetData(Player)
	return GetAssets() ~= nil and IntroConfig.Enabled and Data ~= nil and not Data.IntroCutsceneCompleted
		and not PlaceService:IsTrading() and not PlaceService:IsHub() and not PlaceService:IsArena()
end

function FirstMission:PrepareIntroWeapon(Player: Player)
	if not self:UsesIntroWeapon(Player) then
		return
	end

	local Data, Progress = DataService:GetData(Player), GetProgress(Player)
	if not table.find(Data.Stances, "Beginner") then
		StanceService:GiveStance(Player, "Beginner")
	end
	if not Data.SelectedStance then
		StanceService:EquipStance(Player, "Beginner")
	end
	if not InventoryService:GetRawPlayerItemByName(Player, IntroConfig.StarterWeapon) then
		local _, Id = InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(IntroConfig.StarterWeapon, 1))
		Progress.IntroWeapon = Id
	end
end

function FirstMission:PrepareWakeUp(Player: Player)
	if self:UsesIntroWeapon(Player) then
		EnsureScene(Player)
	end
end

function FirstMission:Begin(Player: Player)
	local Scene = Scenes[Player]
	if not Scene or Scene.Progress.Stage then
		return
	end

	local Progress = Scene.Progress
	if Progress.IntroWeapon then
		InventoryService:RemoveItemFromPlayer(Player, IntroConfig.StarterWeapon, 1, false, Progress.IntroWeapon)
		Progress.IntroWeapon = nil
		local Character = Player.Character
		local Data = DataService:GetData(Player)
		if Character and not Data.Equipped.Weapon then
			WeaponService:UnloadRightWeapon(Character)
			Character:SetAttribute("Weapon", nil)
		end
	end
	if QuestService:GiveQuest(Player, QUEST) then
		ChangeStage(Scene, "Meet")
	end
end

function FirstMission:GetSpawnCFrame(Player: Player): (CFrame?, boolean)
	if not self:IsInProgress(Player) or PlaceService:IsTrading() or PlaceService:IsHub() or PlaceService:IsArena() then
		return nil, false
	end

	local Scene = EnsureScene(Player)
	if not Scene then
		return nil, false
	end
	local Stage = Scene.Progress.Stage
	if Stage == "Meet" or Stage == "Pickup" then
		local Marker = workspace.Important.BeachSpawn :: BasePart
		return Marker.CFrame, false
	end
	local Assets = assert(GetAssets())
	if Stage == "Threat" or Stage == "Fight" or Stage == "Flee" or Stage == "Loot" then
		local Marker = Assets.BanditSpawn :: BasePart
		return Marker.CFrame * CFrame.new(0, 0, 12), true
	end
	return (Assets.PickWeapon :: Model):GetPivot() + Vector3.new(-5, 2, 0), true
end

function FirstMission:CharacterReady(Player: Player)
	local Scene = Scenes[Player]
	if not Scene or not Scene.Progress.Stage then
		return
	end
	local Data = DataService:GetData(Player)
	if Data.Quest.Name ~= QUEST then
		QuestService:GiveQuest(Player, QUEST)
	end
	Player:SetAttribute("HasQuest", true)
	Publish(Scene)
	if Scene.Progress.Stage == "Fight" then
		task.delay(FIGHT_DELAY, StartFight, Scene)
	elseif Scene.Progress.Stage == "Flee" then
		StartFlee(Scene)
	end
end

function FirstMission:CheckEquipment(Player: Player)
	local Scene = Scenes[Player]
	if not Scene or Scene.Progress.Stage ~= "Explore" or Scene.Progress.Equipped then
		return
	end

	local Data = DataService:GetData(Player)
	if Scene.Progress.Katana and Data.EquippedStackIds and Data.EquippedStackIds.Weapon == Scene.Progress.Katana then
		Scene.Progress.Equipped = true
		DataService:Checkpoint(Player)
		Publish(Scene)
	end
end

function FirstMission:IsRequiredItem(Player: Player, ItemId: string): boolean
	local Progress = GetProgress(Player)
	return Progress ~= nil and (Progress.IntroWeapon == ItemId
		or (Progress.Stage ~= nil and Progress.Stage ~= "Complete" and Progress.Katana == ItemId))
end

function FirstMission:Cleanup(Player: Player)
	local Scene = Scenes[Player]
	if not Scene then
		return
	end

	Scenes[Player] = nil
	if Scene.Bandit then
		Bandits[Scene.Bandit] = nil
		NpcPathService:Cancel(Scene.Bandit)
	end
	LayerService:DestroyLayer(Scene.Layer)
	Player:SetAttribute("FirstMissionActive", nil)
	if Player.Parent == Players then
		QuestService:PublishStory(Player, nil)
		if Scene.Progress.Stage ~= "Complete" then
			ObjectiveService:ClearObjective(Player, QUEST, false)
		end
	end
	if not next(Scenes) and WallFolder then
		WallFolder:Destroy()
		WallFolder = nil
	end
end

function FirstMission.Reset(Player: Player, Data: { [string]: any }): (boolean, string?)
	if not GetAssets() or PlaceService:IsTrading() or PlaceService:IsHub() or PlaceService:IsArena() then
		return false, "The first mission can only be restarted in the main world."
	end
	if IntroCutsceneService:ShouldPlay(Player) then
		return false, "Finish the introduction before restarting the first mission."
	end
	if Data.Quest.Name and Data.Quest.Name ~= QUEST then
		return false, "Finish or reset your active quest before restarting the first mission."
	end
	if Data.Quest.Name ~= QUEST and not QuestService:GiveQuest(Player, QUEST) then
		return false, "Could not restart the first mission."
	end

	FirstMission:Cleanup(Player)
	local Progress: Progress = { Stage = "Meet" }
	Data.FirstMission = Progress
	task.defer(function()
		if Player.Parent == Players and Data.FirstMission == Progress and Data.Quest.Name == QUEST then
			CharacterService:LoadCharacter(Player)
		end
	end)
	return true
end

function FirstMission.Init()
	if not PhysicsService:IsCollisionGroupRegistered(WALL_GROUP) then
		PhysicsService:RegisterCollisionGroup(WALL_GROUP)
	end

	DataService = Knit.GetService("DataService")
	CharacterService = Knit.GetService("CharacterService")
	IntroCutsceneService = Knit.GetService("IntroCutsceneService")
	LayerService = Knit.GetService("LayerService")
	QuestService = Knit.GetService("QuestService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	StanceService = Knit.GetService("StanceService")
	PlaceService = Knit.GetService("PlaceService")
	AlertService = Knit.GetService("AlertService")
	DialogService = Knit.GetService("DialogService")
	TetsuService = Knit.GetService("TetsuService")
	MobService = Knit.GetService("MobService")
	AIService = Knit.GetService("AIService")
	NpcPathService = Knit.GetService("NpcPathService")
	WeaponService = Knit.GetService("WeaponService")
	AnimationService = Knit.GetService("AnimationService")
	RenderService = Knit.GetService("RenderService")
	DebounceService = Knit.GetService("DebounceService")
	ExecutionService = Knit.GetService("ExecutionService")
	InCombatService = Knit.GetService("InCombatService")
	RagdollService = Knit.GetService("RagdollService")
	WaterService = Knit.GetService("WaterService")
end

function FirstMission.Start()
	ExecutionService.Executed.Event:Connect(function(Attacker: Model, Victim: Model)
		local Scene = Bandits[Victim]
		if Scene and Scene.Player.Character == Attacker then
			ResolveBandit(Scene, "Killed")
		end
	end)
	Players.PlayerRemoving:Connect(function(Player: Player)
		FirstMission:Cleanup(Player)
	end)
	local Npcs = workspace:FindFirstChild("NPCs")
	if Npcs then
		Npcs.ChildAdded:Connect(function(Npc: Instance)
			task.defer(function()
				for _, Scene in Scenes do
					HidePublicNpc(Scene, Npc)
				end
			end)
		end)
	end
end

return FirstMission
