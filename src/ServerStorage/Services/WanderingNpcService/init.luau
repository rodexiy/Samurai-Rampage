local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local OutfitConfig = require(ReplicatedStorage.Shared.OutfitConfig)
local Villages = require(ServerStorage.Services.Services.WanderingNpcService.Villages)

local WanderingNpcService = Knit.CreateService({
	Name = "WanderingNpcService",
	Client = {},
})

local AIService
local CharacterService
local GuardPostService
local MobService
local NpcPathService

local RootHeight = 3
local GroundProbeHeight = 6
local GroundProbeDepth = 30
local SpawnAttempts = 6
local PlayerClearance = 60
local RespawnSeconds = NumberRange.new(60, 120)
-- Share of villagers who are women; the watch is all men.
local FemaleChance = 0.4

local SkinColors = {
	Color3.fromRGB(255, 212, 151),
	Color3.fromRGB(255, 194, 124),
	Color3.fromRGB(255, 210, 171),
	Color3.fromRGB(154, 126, 103),
	Color3.fromRGB(217, 203, 122),
}

local RandomSpawns = Random.new()
-- What brings each NPC's place back to life once it is gone.
local Respawns: { [Model]: () -> () } = {}

local function ApplySkinColor(Mob: Model)
	local BodyColors = Mob:FindFirstChildWhichIsA("BodyColors") or Instance.new("BodyColors")
	local SkinColor = SkinColors[RandomSpawns:NextInteger(1, #SkinColors)]

	BodyColors.HeadColor3 = SkinColor
	BodyColors.LeftArmColor3 = SkinColor
	BodyColors.RightArmColor3 = SkinColor
	BodyColors.LeftLegColor3 = SkinColor
	BodyColors.RightLegColor3 = SkinColor
	BodyColors.TorsoColor3 = SkinColor
	BodyColors.Parent = Mob
end

local function ApplyHairColor(Hair: Instance)
	local Color = OutfitConfig.PickHairColor(RandomSpawns)
	for _, Part: MeshPart in Hair:QueryDescendants("MeshPart") do
		-- A baked texture would hide the tint, so a dyed head of hair drops it.
		if Color ~= OutfitConfig.HairColors[1].Color then
			Part.TextureID = ""
		end
		Part.Color = Color
	end
end

-- The clients dye the clothes from this seed, so every villager wears their own colours.
local function ApplyOutfitSeed(Mob: Model)
	Mob:SetAttribute(OutfitConfig.SeedAttribute, RandomSpawns:NextInteger(1, 2 ^ 20))
end

local function IsNearPlayer(Position: Vector3): boolean
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and (Character:GetPivot().Position - Position).Magnitude < PlayerClearance then
			return true
		end
	end

	return false
end

-- Prefers ground no player is standing next to, so villagers do not pop in beside someone.
local function FindSpawnPoint(Paths: Folder): Vector3?
	local Fallback: Vector3? = nil
	for _ = 1, SpawnAttempts do
		local Point = NpcPathService:GetRandomPoint(Paths)
		if Point and not IsNearPlayer(Point) then
			return Point
		end
		Fallback = Point or Fallback
	end

	return Fallback
end

-- Women wear hair from Assets.Hairs.Female; until that folder has any, they borrow the men's.
local function GetHairStyle(Gender: string): string
	local Styles = ReplicatedStorage.Assets.Hairs:FindFirstChild(Gender)
	return if Styles and #Styles:GetChildren() > 0 then Gender else "Male"
end

function WanderingNpcService:CreateNpc(MobName: string, Config: string?, Gender: string?): Model?
	local Mob = MobService:CreateMob(MobName, Config or MobName)
	if not Mob then
		return nil
	end

	local Sex = Gender or "Male"
	Mob:SetAttribute("Gender", Sex)
	-- A skin already has its own face and hair.
	if not Mob:GetAttribute("Skin") then
		ApplySkinColor(Mob)
		MobService:PaintFace(Mob)
		ApplyHairColor(MobService:LoadRandomHair(Mob, GetHairStyle(Sex)))
	end

	Mob:SetAttribute("HideName", true)
	CharacterService:SetNpcCollisionGroup(Mob)

	return Mob
end

-- The ground under a marker part, so an NPC spawned on it stands on the floor and not inside it.
local function FindGroundBelow(Position: Vector3): Vector3
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { workspace.Entity }

	local Hit = workspace:Raycast(Position + Vector3.yAxis * GroundProbeHeight, Vector3.yAxis * -GroundProbeDepth, Params)
	return if Hit then Hit.Position else Position
end

local function CreateVillageNpc(VillageName: string, Mobs: { string }, Config: string, Gender: string?): Model?
	local MobName = Mobs[RandomSpawns:NextInteger(1, #Mobs)]
	local Npc = WanderingNpcService:CreateNpc(MobName, Config, Gender)
	if not Npc then
		warn(string.format("[WanderingNpcService] Could not create %s for %s", MobName, VillageName))
		return nil
	end

	Npc:SetAttribute("NodeLocation", VillageName)
	Npc:SetAttribute("WanderingNpc", true)
	Npc:AddTag("Entity")

	return Npc
end

local function PlaceNpc(Npc: Model, Point: Vector3, Facing: CFrame)
	Npc:PivotTo(CFrame.new(Point + Vector3.yAxis * RootHeight) * Facing)
	Npc.Parent = workspace.Entity
end

local function RespawnOnDeath(Npc: Model, Respawn: () -> ())
	Respawns[Npc] = Respawn
	Npc.Destroying:Connect(function()
		Respawns[Npc] = nil
	end)

	local Died: RBXScriptConnection
	Died = Npc:GetAttributeChangedSignal("Died"):Connect(function()
		if not Npc:GetAttribute("Died") then
			return
		end

		Died:Disconnect()
		task.delay(RandomSpawns:NextNumber(RespawnSeconds.Min, RespawnSeconds.Max), Respawn)
	end)
end

-- The NPC leaves the village for good, and someone new takes its place in time. Call it out of sight.
function WanderingNpcService:Retire(Npc: Model)
	local Respawn = Respawns[Npc]
	Npc:Destroy()
	if Respawn then
		task.delay(RandomSpawns:NextNumber(RespawnSeconds.Min, RespawnSeconds.Max), Respawn)
	end
end

local function RandomFacing(): CFrame
	return CFrame.Angles(0, RandomSpawns:NextNumber(0, 2 * math.pi), 0)
end

function WanderingNpcService:SpawnVillager(VillageName: string, Folk: Villages.Folk, Paths: Folder): Model?
	local Point = FindSpawnPoint(Paths)
	if not Point then
		warn(string.format("[WanderingNpcService] No walkable ground found in NPCPaths/%s", VillageName))
		return nil
	end

	local Gender = if not Folk.MenOnly and RandomSpawns:NextNumber() < FemaleChance then "Female" else "Male"
	local Npc = CreateVillageNpc(VillageName, Folk.Mobs, Folk.Config, Gender)
	if not Npc then
		return nil
	end

	ApplyOutfitSeed(Npc)
	PlaceNpc(Npc, Point, RandomFacing())
	RespawnOnDeath(Npc, function()
		WanderingNpcService:SpawnVillager(VillageName, Folk, Paths)
	end)

	AIService:AddAI(Npc, Folk.Runner, Folk.Config)

	return Npc
end

-- A ronin of the village that camps at Frame instead of walking its streets (the Guard runner), and does
-- not come back once it is gone.
function WanderingNpcService:SpawnCamper(VillageName: string, Frame: CFrame): Model?
	local Village = Villages[VillageName]
	local Ronins = Village and Village.Ronins
	local Npc = if Ronins then CreateVillageNpc(VillageName, Ronins.Mobs, Ronins.Config, "Male") else nil
	if not Ronins or not Npc then
		return nil
	end

	Npc:SetAttribute("GuardRole", "Camp")
	ApplyOutfitSeed(Npc)
	Npc:PivotTo(Frame)
	Npc.Parent = workspace.Entity
	AIService:AddAI(Npc, Ronins.Runner, Ronins.Config)

	return Npc
end

-- Post guards start on the post that has been empty the longest; patrollers start anywhere on the streets.
function WanderingNpcService:SpawnGuard(VillageName: string, Guards: Villages.VillageGuards, Paths: Folder, Role: string): Model?
	local Npc = CreateVillageNpc(VillageName, Guards.Mobs, Guards.Config)
	if not Npc then
		return nil
	end

	Npc:SetAttribute("GuardRole", Role)
	Npc:SetAttribute("GuardPosts", Guards.PostsFolder)

	local Posts = Paths:FindFirstChild(Guards.PostsFolder)
	local Post = if Role == "Post" and Posts and Posts:IsA("Folder") then GuardPostService:Claim(Npc, Posts) else nil
	local Point = if Post then FindGroundBelow(Post.Position) else FindSpawnPoint(Paths)
	if not Point then
		warn(string.format("[WanderingNpcService] No walkable ground found in NPCPaths/%s", VillageName))
		GuardPostService:Release(Npc)
		Npc:Destroy()
		return nil
	end

	local Facing = if Post then CFrame.lookAlong(Vector3.zero, Post.CFrame.LookVector * Vector3.new(1, 0, 1)) else RandomFacing()
	PlaceNpc(Npc, Point, Facing)
	RespawnOnDeath(Npc, function()
		WanderingNpcService:SpawnGuard(VillageName, Guards, Paths, Role)
	end)

	AIService:AddAI(Npc, Guards.Runner, Guards.Config)

	return Npc
end

function WanderingNpcService:SpawnGuards(VillageName: string, Guards: Villages.VillageGuards, Paths: Folder)
	local Posts = Paths:FindFirstChild(Guards.PostsFolder)
	local PostCount = if Posts and Posts:IsA("Folder") then GuardPostService:CountPosts(Posts) else 0
	if PostCount == 0 then
		warn(string.format("[WanderingNpcService] No guard posts in NPCPaths/%s/%s", VillageName, Guards.PostsFolder))
	end

	for _ = 1, math.max(0, PostCount - Guards.EmptyPosts) do
		WanderingNpcService:SpawnGuard(VillageName, Guards, Paths, "Post")
	end

	for _ = 1, Guards.Patrollers do
		WanderingNpcService:SpawnGuard(VillageName, Guards, Paths, "Patrol")
	end
end

function WanderingNpcService.KnitInit()
	MobService = Knit.GetService("MobService")
	AIService = Knit.GetService("AIService")
	CharacterService = Knit.GetService("CharacterService")
	GuardPostService = Knit.GetService("GuardPostService")
	NpcPathService = Knit.GetService("NpcPathService")
end

function WanderingNpcService.KnitStart()
	local PathsFolder = NpcPathService:GetPathsFolder()
	if not PathsFolder then
		return
	end

	for VillageName, Village in Villages do
		local Paths = PathsFolder:FindFirstChild(VillageName)
		if not Paths or not Paths:IsA("Folder") then
			warn(string.format("[WanderingNpcService] Missing NPCPaths/%s", VillageName))
			continue
		end

		for _, Folk in { Village.Villagers, Village.Ronins } do
			for _ = 1, Folk.MaxNpcs do
				WanderingNpcService:SpawnVillager(VillageName, Folk, Paths)
			end
		end

		if Village.Guards then
			WanderingNpcService:SpawnGuards(VillageName, Village.Guards, Paths)
		end
	end
end

return WanderingNpcService
