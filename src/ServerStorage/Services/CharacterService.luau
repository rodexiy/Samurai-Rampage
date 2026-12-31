local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Knit = require(ReplicatedStorage.Packages.Knit)
local EnemyCatalog = require(ReplicatedStorage.Shared.EnemyCatalog)
local IntroCutsceneConfig = require(ReplicatedStorage.Shared.IntroCutsceneConfig)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local TreeCuttingConfig = require(ReplicatedStorage.Shared.TreeCuttingConfig)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local CharacterService = Knit.CreateService({
	Name = "CharacterService",
	Client = {
		CharacterDowned = Knit.CreateSignal(),
		Died = Knit.CreateSignal(),
		ResetRequested = Knit.CreateSignal(),
	},
})

local DataService
local WeaponService
local ItemService
local RagdollService
local DebounceService
local RewardService
local ValuesService
local ToolService
local SkillService
local EquipmentService
local QuestService
local RaceService
local DamageService
local SkillTreeService
local InteractionService
local HitboxService
local InCombatService
local PrisonService
local KillStreakService
local RugService
local IntroCutsceneService
local FirstMission
local CarryService
local HorseService
local HungerService
local LayerService
local RaceTraitService
local DialogService

local CachedParts = {}
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)
local ZERO_VECTOR = Vector3.new(0, 0, 0)
local RESPAWN_DELAY = 10
local VOID_CHECK_INTERVAL = 0.1
local VOID_HEIGHT_MARGIN = 48
local TrackedCharacters: { [Player]: Model } = {}
local PendingRespawns: { [Player]: Model } = {}
local EyeColorAttributes = { left = "LeftEyeColor", right = "RightEyeColor" }

local function ScheduleRespawn(Player: Player, Character: Model)
	if Player.Parent ~= Players or PendingRespawns[Player] == Character
		or (Player.Character and Player.Character ~= Character) then
		return
	end

	PendingRespawns[Player] = Character
	task.delay(RESPAWN_DELAY, function()
		if PendingRespawns[Player] ~= Character then
			return
		end
		PendingRespawns[Player] = nil
		if Player.Parent ~= Players or (Player.Character and Player.Character ~= Character) then
			return
		end
		if Character.Parent then
			Character:Destroy()
		end
		CharacterService:LoadCharacter(Player)
	end)
end

local function CheckVoid()
	local VoidHeight = workspace.FallenPartsDestroyHeight + VOID_HEIGHT_MARGIN
	for Player, Character in TrackedCharacters do
		if Player.Parent ~= Players or (Player.Character and Player.Character ~= Character) then
			TrackedCharacters[Player] = nil
			continue
		end

		-- Roblox can remove the root or character before the next height check.
		local Root = Character.PrimaryPart
		if Character:GetAttribute("Loaded") and (not Character.Parent or not Root or Root.Position.Y <= VoidHeight) then
			TrackedCharacters[Player] = nil
			ScheduleRespawn(Player, Character)
			CharacterService:KillCharacter(Character)
		end
	end
end

local function ConfigureSmartBoneCollision(Character: Model)
	local Root = Character.PrimaryPart
	if not Root then
		return
	end

	local Collider = Instance.new("Part")
	Collider.Name = "SmartBoneCollider"
	Collider.Size = Vector3.new(Root.Size.Y * 2, Root.Size.X, Root.Size.X)
	Collider.CFrame = Root.CFrame * CFrame.Angles(math.rad(90), 0, 0)
	Collider.Transparency = 1
	Collider.CanCollide = false
	Collider.CanQuery = false
	Collider.CanTouch = false
	Collider.Massless = true
	Collider:SetAttribute("ColliderShape", "Capsule")
	Collider:SetAttribute("ColliderKey", "Cloth")

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Root
	Weld.Part1 = Collider
	Weld.Parent = Collider

	Collider.Parent = Root
	Collider:AddTag("SmartCollider")
end

local function ClearAssemblyVelocity(Character: Model)
	for _, Descendant in Character:GetDescendants() do
		if Descendant:IsA("BasePart") then
			Descendant.AssemblyLinearVelocity = ZERO_VECTOR
			Descendant.AssemblyAngularVelocity = ZERO_VECTOR
		end
	end
end

function CharacterService:SetAttributes(Character: Model, Player: Player?)
	Character:SetAttribute("Health", 100)
	Character:SetAttribute("MaxHealth", 100)
	Character:SetAttribute("Regeneration", 0.01)

	Character:SetAttribute("Stamina", 100)
	Character:SetAttribute("MaxStamina", 100)

	Character:SetAttribute("Posture", 0)
	Character:SetAttribute("MaxPosture", 100)

	Character:SetAttribute("ComboCounter", 0)
	Character:SetAttribute("InCombat", false)
	Character:SetAttribute("Downed", false)
	Character:SetAttribute("Carried", false)
	Character:SetAttribute("Ragdoll", false)
	Character:SetAttribute("BeenHitted", false)
	Character:SetAttribute("HasHitted", false)
	Character:SetAttribute("SkillLockMovement", false)

	Character:SetAttribute("StopBlockingTick", 0)
	Character:SetAttribute("BeenBlocked", false)
	Character:SetAttribute("HasBlocked", false)

	Character:SetAttribute("Clashed", false)

	Character:SetAttribute("BeenDeflected", false)
	Character:SetAttribute("HasDeflected", false)

	Character:SetAttribute("Died", false)

	Character:SetAttribute("DefaultWalkSpeed", 12)
	Character:SetAttribute("DefaultJumpPower", 40)
	Character:SetAttribute("RunningWalkSpeed", 24)

	local EyesColor = Color3.fromRGB(math.random(0, 255), math.random(0, 255), math.random(0, 255))
	if Player then
		local PlayerData = DataService:GetData(Player)
		EyesColor = Color3.fromRGB(PlayerData.EyesColor[1], PlayerData.EyesColor[2], PlayerData.EyesColor[3])

		for _, Attribute in EyeColorAttributes do
			local SavedColor = PlayerData[Attribute]
			Character:SetAttribute(Attribute, if SavedColor
				then Color3.fromRGB(SavedColor[1], SavedColor[2], SavedColor[3])
				else nil)
		end
	end

	Character:SetAttribute("EyesColor", EyesColor)

	Character:SetAttribute("WeaponEquipped", false)
	CharacterShared:UpdateBoth(Character)

	if Player then
		local PlayerData = DataService:GetData(Player)
		Character:SetAttribute("Weapon", PlayerData.Equipped.Weapon)
		Character:SetAttribute("LeftWeapon", PlayerData.Equipped.LeftWeapon)
		Character:SetAttribute("Stance", PlayerData.SelectedStance or "Beginner")

		Character:SetAttribute("Artifact", PlayerData.Artifact)
		Character:SetAttribute("Race", PlayerData.Race)
		Character:SetAttribute("RaceVariant", PlayerData.RaceVariant)

		local WeaponName = PlayerData.Equipped.Weapon
		local WeaponData = ItemService:GetItemData(WeaponName)

		if WeaponData then
			Character:SetAttribute("WeaponType", WeaponData.Type)
		end

		local LeftWeaponName = PlayerData.Equipped.LeftWeapon
		local LeftWeaponData = ItemService:GetItemData(LeftWeaponName)

		if LeftWeaponData then
			Character:SetAttribute("LeftWeaponType", LeftWeaponData.Type)
		end
	else
		if Character:GetAttribute("Weapon") then
			local WeaponData = ItemService:GetItemData(Character:GetAttribute("Weapon"))

			if WeaponData then
				Character:SetAttribute("WeaponType", WeaponData.Type)
			end
		end
	end

	if not Character:GetAttribute("Stance") then
		Character:SetAttribute("Stance", "Beginner")
	end

	if not Character:GetAttribute("WeaponType") then
		Appearance.SetAnimationPreset(Character, "NoWeapon")
	end

	ValuesService:UpdateAll(Character, true)
end

function CharacterService:SetEyeColor(Player: Player, Side: string, Color: Color3): (boolean, string?)
	local Attribute = EyeColorAttributes[Side]
	if not Attribute then
		return false, "Choose left or right."
	end

	local PlayerData = DataService:GetData(Player)
	if not PlayerData then
		return false, "Player data is not loaded."
	end

	PlayerData[Attribute] = { math.round(Color.R * 255), math.round(Color.G * 255), math.round(Color.B * 255) }
	local Character = Player.Character
	if Character then
		Character:SetAttribute(Attribute, Color)
	end

	return true
end

local UpdateBothAttributes = {
	"InDialog",
	"Meditating",
	"Fishing",
	"Bandaging",
	"TalentMobileGuard",
	"Attack",
	"Attacking",
	"PostureBreak",
	"BeenDeflected",
	"HasDeflected",
	"BeenHitted",
	"HeavyDeflect",
	"HasBlocked",
	"BeenBlocked",
	"SkillLockMovement",
}

local function IsHumanNpc(Character: Model): boolean
	if not Character:GetAttribute("IsAI") or Character:GetAttribute("HitboxType") ~= "R6"
		or Character:GetAttribute("IsDummy") or Character:GetAttribute("IsGhost") then
		return false
	end

	local Enemy = EnemyCatalog.Enemies[Character:GetAttribute("MobName")]
	return not Enemy or not Enemy.Yokai
end

local function StartCrawling(Character: Model, Player: Player?)
	Character:SetAttribute("Crawling", true)
	Character:SetAttribute("Running", false)
	Character:SetAttribute("Blocking", false)
	Character:SetAttribute("Meditating", false)

	if Player then
		DialogService:CloseDialog(Player)
		HorseService:Dismount(Player)
	end

	CarryService:ReleaseCharacter(Character)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Humanoid.Sit = false
		if Player then
			Humanoid:UnequipTools()
		else
			Humanoid:Move(Vector3.zero)
		end
	end

	if Character:GetAttribute("WeaponEquipped") or Character:GetAttribute("Weapon") or Character:GetAttribute("LeftWeapon") then
		WeaponService:SwordTrailsEnabled(Character, false)
		WeaponService:SetEquippedState(Character, false)
	end

	CharacterShared:UpdateBoth(Character)
	if Character:GetAttribute("Ragdoll") then
		RagdollService:Unragdoll(Character)
	end
end

function CharacterService:BindEvents(Character: Model, Owner: Player?)
	if Owner then
		TrackedCharacters[Owner] = Character
		local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
		if Humanoid then
			CharacterShared:BindPlayerJumpState(Character, Humanoid)
		end
	end

	Character:GetAttributeChangedSignal("Died"):Connect(function()
		if Character:GetAttribute("Died") then
			Character:SetAttribute("Crawling", nil)
			local Player = Players:GetPlayerFromCharacter(Character)
			if not Player and Owner and PendingRespawns[Owner] == Character then
				Player = Owner
			end
			if Player then
				ScheduleRespawn(Player, Character)
				HorseService:Dismount(Player)
				CarryService:ReleaseCharacter(Character)

				local CarryPrompt = Character:FindFirstChild("CarryPrompt")
				if CarryPrompt then
					CarryPrompt:Destroy()
				end
			end

			if not Character:GetAttribute("Ragdoll") then
				RagdollService:Ragdoll(Character)
			elseif Character:GetAttribute("RagdollRecoveryId") then
				RagdollService:Ragdoll(Character, 0)
			end

			if Player then
				FirstMission:OnPlayerDefeated(Player, Character)
			end

			QuestService:CallQuestFunction(Owner, "Died")
			SkillService:ClearSkillData(Character)

			if Player then
				KillStreakService:Reset(Player)
				CharacterService.Client.Died:Fire(Player)
				InCombatService:SetInCombat(Character, false)
			end

			pcall(function()
				for _, Equipment in Character.CharacterAssets:GetDescendants() do
					Equipment:RemoveTag("SmartBone")
				end
			end)

			if Character:GetAttribute("IsAI") then
				RewardService:GiveRewards(Character, Character:GetPivot().Position)
				task.wait(3)
				Character:Destroy()
				return
			end

			if not Player then
				task.delay(RESPAWN_DELAY, function()
					Character:Destroy()
				end)
			end
		end
	end)

	Character:GetAttributeChangedSignal("WeaponType"):Connect(function()
		if not Character:GetAttribute("WeaponType") then
			Appearance.SetAnimationPreset(Character, "NoWeapon")
		else
			if not Character:GetAttribute("WeaponEquipped") then
				Appearance.SetAnimationPreset(Character, "Default")
			end
		end
	end)

	Character:GetAttributeChangedSignal("Downed"):Connect(function()
		local Player = Players:GetPlayerFromCharacter(Character)
		if Character:GetAttribute("Downed") then
			if (Player or IsHumanNpc(Character)) and not Character:GetAttribute("Died")
				and not RaceTraits.Get(Character).FightsToDeath then
				StartCrawling(Character, Player)
			else
				RagdollService:Ragdoll(Character)
			end

			if Player then
				FirstMission:OnPlayerDefeated(Player, Character)
				CharacterService.Client.CharacterDowned:Fire(Player)
			end
		else
			if Character:GetAttribute("Crawling") then
				Character:SetAttribute("Crawling", nil)
				CharacterShared:UpdateWalkspeed(Character)
				CharacterShared:UpdateJumpPower(Character)

				local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
				local WalkSpeed = Character:GetAttribute("TargetWalkSpeed")
				if Player and Humanoid and typeof(WalkSpeed) == "number" then
					Humanoid.WalkSpeed = WalkSpeed
				end
			end

			if Character:FindFirstChild("CarryPrompt") then
				Character:FindFirstChild("CarryPrompt"):Destroy()
			end
			if Character:GetAttribute("Ragdoll") then
				RagdollService:Unragdoll(Character)
			end
		end
	end)

	Character:GetAttributeChangedSignal("Attacking"):Connect(function()
		if not Character:GetAttribute("Attacking") then
			WeaponService:SwordTrailsEnabled(Character, false)
		end
	end)

	Character:GetAttributeChangedSignal("Carried"):Connect(function()
		local MinHealthToGetUp = Character:GetAttribute("MaxHealth") * 0.2
		if not Character:GetAttribute("Carried") and Character:GetAttribute("Health") >= MinHealthToGetUp then
			RagdollService:Unragdoll(Character)
			if Character:FindFirstChild("CarryPrompt") then
				Character:FindFirstChild("CarryPrompt"):Destroy()
			end
			for _, v in pairs(Character:GetChildren()) do
				if v:IsA("BasePart") then
					v.CanCollide = false
					LayerService:SetCollisionGroup(v, "Entity")
					if CachedParts[v] then
						if CachedParts[v].Massless ~= nil then
							v.Massless = not CachedParts[v].Massless
						end
					end
				end
			end
		elseif Character:GetAttribute("Health") < MinHealthToGetUp and not Character:GetAttribute("Carried") then
			if not Character:GetAttribute("Died") then
				InteractionService:CreateButton(Character, Enum.KeyCode.F, "Carry", "CarryPrompt", nil, 2, "Carry")
			end
			for _, v in pairs(Character:GetChildren()) do
				if v:IsA("BasePart") then
					v.CanCollide = false
					LayerService:SetCollisionGroup(v, "Entity")
					if CachedParts[v] then
						if CachedParts[v].Massless ~= nil then
							v.Massless = not CachedParts[v].Massless
						end
					end
				end
			end
		elseif Character:GetAttribute("Carried") then
			for _, v in pairs(Character:GetChildren()) do
				if v:IsA("BasePart") then
					v.CanCollide = false
					LayerService:SetCollisionGroup(v, "Carried")
					CachedParts[v] = {
						Massless = true,
					}
					v.Massless = true
				end
			end
		end
	end)

	local function UpdateRunningSpeed()
		if not Character:GetAttribute("IsAI") and Character:GetAttribute("Running") then
			CharacterShared:UpdateWalkspeed(Character)
		end
	end

	local function TryGetUp()
		local MinHealthToGetUp = Character:GetAttribute("MaxHealth") * 0.2
		if
			Character:GetAttribute("Downed")
			and not Character:GetAttribute("Died")
			and Character:GetAttribute("Health") >= MinHealthToGetUp
			and not Character:GetAttribute("Carried")
		then
			Character:SetAttribute("Downed", false)
		end
	end

	Character:GetAttributeChangedSignal("Health"):Connect(function()
		TryGetUp()
		UpdateRunningSpeed()
	end)

	Character:GetAttributeChangedSignal("Carried"):Connect(function()
		if not Character:GetAttribute("Carried") then
			TryGetUp()
			if Character:GetAttribute("Crawling") and Character:GetAttribute("Ragdoll") then
				RagdollService:Unragdoll(Character)
			end
		end
	end)
	Character:GetAttributeChangedSignal("MaxHealth"):Connect(UpdateRunningSpeed)

	for _, att in UpdateBothAttributes do
		Character:GetAttributeChangedSignal(att):Connect(function()
			if Character:GetAttribute("Stunless") then
				CharacterShared:ChangeJumpPower(Character, Character:GetAttribute("DefaultJumpPower"), att)
				CharacterShared:ChangeWalkSpeed(Character, Character:GetAttribute("DefaultWalkSpeed"), att)
				return
			end
			CharacterShared:UpdateBoth(Character)
		end)
	end

	Character:GetAttributeChangedSignal("M1WalkSpeedMultiplier"):Connect(function()
		CharacterShared:UpdateWalkspeed(Character)
	end)

	Character:GetAttributeChangedSignal("Running"):Connect(function()
		if Character:GetAttribute("Running") then
			UpdateRunningSpeed()
		else
			CharacterShared:UpdateBoth(Character)
		end
	end)

	Character:GetAttributeChangedSignal("Blocking"):Connect(function()
		CharacterShared:UpdateBoth(Character)
	end)

	Character:GetAttributeChangedSignal("Weapon"):Connect(function()
		CharacterShared:UpdateWalkspeed(Character)
	end)

	Character:GetAttributeChangedSignal("LeftWeapon"):Connect(function()
		CharacterShared:UpdateWalkspeed(Character)
	end)

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		-- HealthChanged also covers engine deaths with the Dead state disabled.
		local function OnHumanoidHealthChanged(Health: number)
			if Health <= 0 then
				self:KillCharacter(Character)
			end
		end

		Humanoid.HealthChanged:Connect(OnHumanoidHealthChanged)
		OnHumanoidHealthChanged(Humanoid.Health)
	end
end

function CharacterService:KillCharacter(Character: Model)
	if Character:GetAttribute("Died") or not Character:IsDescendantOf(workspace) then
		return
	end

	Character:SetAttribute("Health", 0)
	Character:SetAttribute("Died", true)
end

function CharacterService:ResetCharacter(Player: Player, Character: Model)
	if not Character or Player.Character ~= Character or not Character:GetAttribute("Loaded") then
		return
	end

	self:KillCharacter(Character)
end

function CharacterService:SetStates(Character: Model)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Humanoid then
		return
	end

	Humanoid.BreakJointsOnDeath = false
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
end

function CharacterService:EnableForceField(Character: Model, state: boolean)
	Character:SetAttribute("ForceField", state)

	if state then
		local ForceField = Character:FindFirstChild("ForceField")
		if ForceField then
			ForceField:Destroy()
		end

		self:SetCollisionGroup(Character, "ForceField")

		local Effect = ReplicatedStorage.Assets.VFX.Misc.ForceField:Clone()
		Effect.Parent = Character
		Effect.Script.Enabled = true
	else
		local ForceField = Character:FindFirstChild("ForceField")
		self:SetCollisionGroup(Character)
		if ForceField then
			ForceField:Destroy()
		end
	end
end

function CharacterService:SetCollisionGroup(Character: Model, group: string?)
	for _, Part in Character:GetChildren() do
		if Part:IsA("BasePart") then
			if Character:GetAttribute("Big") then
				LayerService:SetCollisionGroup(Part, "BigEntity")
			else
				LayerService:SetCollisionGroup(Part, group or "Entity")
			end
		end
	end
end

local function SetNpcPartCollision(Part: Instance)
	if not Part:IsA("BasePart") then
		return
	end

	local Group = Part.CollisionGroup
	if Group == "Default" or Group == "Entity" or Group == "BigEntity" or Group == "LayerEntity"
		or Group == TreeCuttingConfig.EntityFallbackCollisionGroup then
		Part.CollisionGroup = "WanderingNpc"
	end
end

function CharacterService:SetNpcCollisionGroup(Character: Model)
	for _, Part in Character:QueryDescendants("BasePart") do
		SetNpcPartCollision(Part)
	end
end

function CharacterService:PrepareNpc(Character: Model)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Humanoid or Character:HasTag("Npc") then
		return
	end

	self:SetNpcCollisionGroup(Character)
	Character.DescendantAdded:Connect(SetNpcPartCollision)
	if not Humanoid:FindFirstChildWhichIsA("Animator") then
		local Animator = Instance.new("Animator")
		Animator.Parent = Humanoid
	end
	Character:AddTag("Npc")
end

function CharacterService:RemoveCollision(Character: Model, debug: boolean?)
	CharacterService:SetCollisionGroup(Character, "Carried")
	Character.Humanoid.PlatformStand = true
	for _, Part: Instance in pairs(Character:GetChildren()) do
		if Part:IsA("BasePart") or Part:IsA("Part") then
			Part.CanCollide = false
		end
	end
end

function CharacterService:RestoreCollision(Character: Model, debug: boolean?)
	CharacterService:SetCollisionGroup(Character, "Entity")
	for _, Part: Instance in pairs(Character:GetChildren()) do
		if Part:IsA("BasePart") or Part:IsA("Part") then
			Part.CanCollide = true
		end
	end
end

function CharacterService:GetGroundedCFrame(
	Character: Model,
	Frame: CFrame,
	ExcludedInstances: { Instance }?,
	GroundSearch: { Origin: Vector3, Distance: number }?
): CFrame
	local Root = assert(Character.PrimaryPart, "Ground placement requires a PrimaryPart")
	local Humanoid = assert(Character:FindFirstChildWhichIsA("Humanoid"), "Ground placement requires a Humanoid")
	local Excluded = table.clone(ExcludedInstances or {})
	table.insert(Excluded, Character)
	local Entities = workspace:FindFirstChild("Entity")
	if Entities then
		table.insert(Excluded, Entities)
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Excluded
	Params.RespectCanCollide = true
	Params.IgnoreWater = true
	local Origin = if GroundSearch then GroundSearch.Origin else Frame.Position + Vector3.yAxis * 12
	local Distance = if GroundSearch then GroundSearch.Distance else 128
	local Ground = workspace:Raycast(Origin, -Vector3.yAxis * Distance, Params)
	if not Ground then
		return Frame
	end

	local Height = Humanoid.HipHeight + Root.Size.Y * 0.5
	if Humanoid.RigType == Enum.HumanoidRigType.R6 then
		local Leg = Character:FindFirstChild("Left Leg") :: BasePart?
		Height += if Leg then Leg.Size.Y else Root.Size.Y
	end

	local Position = Ground.Position + Vector3.yAxis * Height
	local Forward = Frame.LookVector * Vector3.new(1, 0, 1)
	Forward = if Forward.Magnitude > 0.001 then Forward.Unit else -Vector3.zAxis
	return CFrame.lookAt(Position, Position + Forward) * Root.CFrame:ToObjectSpace(Character:GetPivot())
end

function CharacterService:LoadCharacter(Player: Player)
	if Player.Parent ~= Players then
		return
	end
	PendingRespawns[Player] = nil
	TrackedCharacters[Player] = nil

	FirstMission:Cleanup(Player)
	local IntroSpawn = IntroCutsceneService:GetSpawnCFrame(Player)
	local MissionSpawn: CFrame? = nil
	local GroundMissionSpawn = false
	if not IntroSpawn then
		MissionSpawn, GroundMissionSpawn = FirstMission:GetSpawnCFrame(Player)
	end
	local SpawnCFrame = IntroSpawn or MissionSpawn or RugService:GetSpawnCFrame(Player)

	Player:LoadCharacter()

	local Character = Player.Character or Player.CharacterAdded:Wait()
	InCombatService:SetInCombat(Character, false)
	local RootPart = Character.PrimaryPart
	assert(RootPart, "Player character requires a PrimaryPart")
	RootPart.Anchored = true
	self:SetStates(Character)
	self:SetCollisionGroup(Character)

	Character.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	Character:AddPersistentPlayer(Player)
	Character.Parent = workspace.Entity

	if SpawnCFrame then
		if IntroSpawn or MissionSpawn then
			Player:RequestStreamAroundAsync(SpawnCFrame.Position, IntroCutsceneConfig.StreamTimeout)

			if Player.Parent ~= Players or Player.Character ~= Character or not Character.Parent then
				return
			end
		end

		Character:PivotTo(if MissionSpawn and GroundMissionSpawn
			then self:GetGroundedCFrame(Character, MissionSpawn, {}) else SpawnCFrame)
		ClearAssemblyVelocity(Character)
	end

	if not Player:GetAttribute("NoForceField") then
		CharacterService:EnableForceField(Character, true)
	end

	DebounceService:RemoveCharacterDebounces(Character)

	CharacterService:LoadHairByUserId(Character, Player.UserId)

	CharacterService:SetAttributes(Character, Player)
	CharacterService:BindEvents(Character, Player)
	CharacterService:BindRegeneration(Character)

	RaceService:LoadRaceAssets(Character)
	EquipmentService:LoadEquipments(Player)
	ValuesService:UpdateAll(Character, true)

	local PlayerData = DataService:GetData(Player)
	WeaponService:LoadWeapon(
		Character,
		PlayerData and PlayerData.Equipped.Weapon,
		PlayerData and PlayerData.Equipped.LeftWeapon,
		PlayerData and PlayerData.SelectedStance
	)
	ToolService:LoadPlayerTools(Player)

	PrisonService:CheckJoin(Player)

	if not Character or not Character.Parent or not Character.PrimaryPart then
		return
	end

	Character:AddTag("Character")
	Character:AddTag("Entity")

	HitboxService:LoadR6Hitbox(Character)

	if IntroSpawn then
		Character:PivotTo(IntroSpawn)
		ClearAssemblyVelocity(Character)
	end

	if IntroSpawn then
		IntroCutsceneService:PrepareCharacter(Player, Character)
	else
		RootPart.Anchored = false
	end

	ConfigureSmartBoneCollision(Character)

	Character:SetAttribute("Loaded", true)

	if IntroSpawn then
		IntroCutsceneService:StartOpening(Player, Character)
	else
		QuestService:CharacterReady(Player)
	end
end

function CharacterService:LoadHairByUserId(Character: Model, UserId: number)
	local success, err = pcall(function()
		local HumanoidDescription: HumanoidDescription = Players:GetHumanoidDescriptionFromUserId(UserId) or {}

		local hairAccessories = {}
		for _, info in HumanoidDescription:GetAccessories(false) do
			if info.AccessoryType == Enum.AccessoryType.Hair then
				table.insert(hairAccessories, info)
			end
		end
		
		if #hairAccessories == 0 then
			return
		end
		

		local OtherHumanoidDescription = Instance.new("HumanoidDescription")
		OtherHumanoidDescription.HeadColor = HumanoidDescription.HeadColor
		OtherHumanoidDescription.TorsoColor = HumanoidDescription.TorsoColor
		OtherHumanoidDescription.LeftArmColor = HumanoidDescription.LeftArmColor
		OtherHumanoidDescription.RightArmColor = HumanoidDescription.RightArmColor
		OtherHumanoidDescription.LeftLegColor = HumanoidDescription.LeftLegColor
		OtherHumanoidDescription.RightLegColor = HumanoidDescription.RightLegColor
		
		OtherHumanoidDescription:SetAccessories(hairAccessories, false)


		local HeadItem = Character:GetAttribute("Head")
		if HeadItem then
			local HeadItemData = ItemService:GetItemData(HeadItem)

			if HeadItemData.HideHair then
				return
			end
		end


		local Humanoid: Humanoid = Character:FindFirstChild("Humanoid")

		if not Humanoid then
			return
		end

		Humanoid:ApplyDescriptionResetAsync(OtherHumanoidDescription)

		for _, accessory in Character:GetChildren() do
			if not accessory:IsA("Accessory") then
				continue
			end

			accessory.Name = "Hair"

			for _, handle in ipairs(accessory:GetChildren()) do
				if handle:IsA("BasePart") then
					handle.CanCollide = false
					handle.Anchored = false
					handle.Massless = true
				end
			end
		end

		HumanoidDescription:Destroy()
		OtherHumanoidDescription:Destroy()
	end)

	if not success then
		warn(err)
	end
end

function CharacterService:BindRegeneration(Character: Model)
	local Player = Players:GetPlayerFromCharacter(Character)
	task.spawn(function()
		local Elapsed = 0
		while Character.Parent and not Character:GetAttribute("Died") do
			local Hunger: number?
			local WellFed = false
			if Player and Player.Character == Character then
				Hunger, WellFed = HungerService:Update(Player, Character, Elapsed)
			end
			local MaxHealth = Character:GetAttribute("MaxHealth") or 100
			local Health = Character:GetAttribute("Health") or MaxHealth
			local MaxStamina = Character:GetAttribute("MaxStamina") or 100
			local Stamina = Character:GetAttribute("Stamina") or MaxStamina
			local MaxPosture = Character:GetAttribute("MaxPosture") or 100
			local Posture = Character:GetAttribute("Posture") or MaxPosture
			local Regen = Character:GetAttribute("Regeneration") or 0
			local Downed = Character:GetAttribute("Downed")
			local InCombat = Character:GetAttribute("InCombat")
			local IsAI = Character:GetAttribute("IsAI")
			local Attacking = Character:GetAttribute("Attacking") or Character:GetAttribute("Attack")
			local Running = Character:GetAttribute("Running")
			local Climbing = Character:GetAttribute("Climbing")
			local BurnDamage = Character:GetAttribute("BurnDamage") or 0

			-- Health regen
			if Downed or not InCombat then
				local regenAmount = MaxHealth * Regen
				if not Downed and not InCombat and SkillTreeService:IsSkillUnlocked(Character, "Rest Recovery") then
					regenAmount += MaxHealth * TalentConfig.Effects.RestRegeneration
				end
				if IsAI then
					regenAmount = MaxHealth * (Downed and 0.01 or 0.05)
				end
				local newHealth = math.clamp(Health + regenAmount, 0, MaxHealth)
				if newHealth ~= Health then
					Character:SetAttribute("Health", newHealth)
				end
			end

			-- Regen of races that heal in water, even in a fight
			local WaterRegen = if Downed then 0 else RaceTraitService:GetWaterRegeneration(Character, MaxHealth)
			local HealthNow = Character:GetAttribute("Health") or MaxHealth
			if WaterRegen > 0 and HealthNow > 0 and HealthNow < MaxHealth then
				Character:SetAttribute("Health", math.min(HealthNow + WaterRegen, MaxHealth))
			end

			-- Burn damage
			if BurnDamage > 0 then
				DamageService:DealDamage(Character, BurnDamage * RaceTraitService:GetFireDamageMultiplier(Character))
			end

			-- Stamina regen
			local DontDrain = SkillTreeService:IsSkillUnlocked(Character, "No Run Stamina Drain")
			if
				Stamina < MaxStamina
				and not Attacking
				and not (Climbing and InCombat)
				and not (Running and (not DontDrain or InCombat))
			then
				local Multiplier = if Hunger then HungerService:GetStaminaRegenMultiplier(Hunger, WellFed) else 1
				local newStamina = math.clamp(Stamina + MaxStamina * 0.05 * Multiplier, 0, MaxStamina)
				if newStamina ~= Stamina then
					Character:SetAttribute("Stamina", newStamina)
				end
			end

			-- Posture recovery
			if Posture > 0 then
				local Bonus = if not Attacking and not Character:GetAttribute("Blocking")
					and not Character:GetAttribute("BeenHitted") and SkillTreeService:IsSkillUnlocked(Character, "Recompose Guard")
					then TalentConfig.Effects.GuardRecoveryBonus else 0
				local newPosture = math.clamp(Posture - MaxPosture * (Regen + 0.01 + Bonus), 0, MaxPosture)
				if newPosture ~= Posture then
					Character:SetAttribute("Posture", newPosture)
				end
			end

			Elapsed = task.wait(1)
		end
	end)
end

function CharacterService.KnitInit()
	RaceTraitService = Knit.GetService("RaceTraitService")
	DialogService = Knit.GetService("DialogService")
	PhysicsService:RegisterCollisionGroup("ForceField")
	PhysicsService:RegisterCollisionGroup("Entity")
	PhysicsService:RegisterCollisionGroup("BigEntity")
	PhysicsService:RegisterCollisionGroup("Carried")
	if not PhysicsService:IsCollisionGroupRegistered("WanderingNpc") then
		PhysicsService:RegisterCollisionGroup("WanderingNpc")
	end

	PhysicsService:CollisionGroupSetCollidable("Carried", "ForceField", false)
	PhysicsService:CollisionGroupSetCollidable("Carried", "Debris", false)
	PhysicsService:CollisionGroupSetCollidable("Carried", "Entity", false)

	PhysicsService:CollisionGroupSetCollidable("ForceField", "ForceField", false)
	PhysicsService:CollisionGroupSetCollidable("Entity", "ForceField", false)
	PhysicsService:CollisionGroupSetCollidable("Entity", "Debris", false)

	PhysicsService:CollisionGroupSetCollidable("BigEntity", "Entity", false)
	PhysicsService:CollisionGroupSetCollidable("BigEntity", "BigEntity", false)
	PhysicsService:CollisionGroupSetCollidable("BigEntity", "ForceField", false)
	PhysicsService:CollisionGroupSetCollidable("BigEntity", "Debris", false)

	for _, Group in { "WanderingNpc", "Entity", "BigEntity", "ForceField", "Carried" } do
		PhysicsService:CollisionGroupSetCollidable("WanderingNpc", Group, false)
	end

	DataService = Knit.GetService("DataService")
	WeaponService = Knit.GetService("WeaponService")
	ItemService = Knit.GetService("ItemService")
	RagdollService = Knit.GetService("RagdollService")
	DebounceService = Knit.GetService("DebounceService")
	RewardService = Knit.GetService("RewardService")
	ValuesService = Knit.GetService("ValuesService")
	ToolService = Knit.GetService("ToolService")
	SkillService = Knit.GetService("SkillService")
	EquipmentService = Knit.GetService("EquipmentService")
	QuestService = Knit.GetService("QuestService")
	RaceService = Knit.GetService("RaceService")
	DamageService = Knit.GetService("DamageService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	InteractionService = Knit.GetService("InteractionService")
	HitboxService = Knit.GetService("HitboxService")
	InCombatService = Knit.GetService("InCombatService")
	PrisonService = Knit.GetService("PrisonService")
	KillStreakService = Knit.GetService("KillStreakService")
	RugService = Knit.GetService("RugService")
	IntroCutsceneService = Knit.GetService("IntroCutsceneService")
	FirstMission = QuestService:GetQuestData("FirstMission")
	CarryService = Knit.GetService("CarryService")
	HorseService = Knit.GetService("HorseService")
	HungerService = Knit.GetService("HungerService")
	LayerService = Knit.GetService("LayerService")
	local Entity = Instance.new("Folder")
	Entity.Name = "Entity"
	Entity.Parent = game.Workspace
end

function CharacterService.KnitStart()
	local Npcs = workspace:FindFirstChild("NPCs")
	if Npcs then
		local function PrepareNpc(Child: Instance)
			if Child:IsA("Model") then
				CharacterService:PrepareNpc(Child)
			end
		end

		Npcs.ChildAdded:Connect(PrepareNpc)
		for _, Child in Npcs:GetChildren() do
			PrepareNpc(Child)
		end
	end

	CharacterService.Client.ResetRequested:Connect(function(Player: Player, Character: Model)
		CharacterService:ResetCharacter(Player, Character)
	end)

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed >= VOID_CHECK_INTERVAL then
			Elapsed = 0
			CheckVoid()
		end
	end)
	Players.PlayerRemoving:Connect(function(Player: Player)
		PendingRespawns[Player] = nil
		TrackedCharacters[Player] = nil
	end)
end

return CharacterService
