local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)
local TeleportCharacter = require(ReplicatedStorage.Shared.Utils.TeleportCharacter)
local WaveFunction = require(ReplicatedStorage.Shared.WaveFunction)
local TerrainRegionService = require(ServerStorage.Services.Services.Realm.TerrainRegionService)

local RealmService = Knit.CreateService({ Name = "RealmService", Client = {} })
local AlertService, StatService, RealmBuildingService, OceanService, DataService
local RealmsFolder: Folder
local Realms, Busy, Plots = {}, {}, {}
local PLOT_SPACE = 4096
local REALM_HEIGHT = 48 -- Altura do realm em studs (eixo Y).
local WAVE_INTENSITY = 0.25
local WAVE_FALLOFF = 256
local ARRIVAL_CLEARANCE = Vector3.new(2.4, 5, 2.4)
local NEAR_ARRIVAL_RADII = { 2, 4, 6, 12 }
local WIDE_ARRIVAL_RADII = { 6, 12, 24, 48, 96 }
local ARRIVAL_OFFSETS = {
	Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis,
	Vector3.new(1, 0, 1).Unit, Vector3.new(-1, 0, 1).Unit,
	Vector3.new(1, 0, -1).Unit, Vector3.new(-1, 0, -1).Unit,
}
-- States that keep a player from visiting a realm. Meditating is how players travel, and the travel effect is client side
local VISIT_BLOCKERS = { "InCell", "InLabor", "InTrade", "InDojo", "InIntroCutscene", "InDialog", "Carried", "ShrineOfferingStage" }
for _, State in Building.BlockedStates do
	if State ~= "Meditating" and State ~= "RealmTeleporting" then
		table.insert(VISIT_BLOCKERS, State)
	end
end
local ArrivalProbe = Instance.new("Part")
ArrivalProbe.Size = ARRIVAL_CLEARANCE

local function IsWalkable(Hit: RaycastResult?): boolean
	return Hit ~= nil and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y >= 0.65
end

local function IsArrivalClear(Realm: Model, Position: Vector3, Params: OverlapParams): boolean
	local Box = CFrame.new(Position + Vector3.yAxis * 0.4)
	if not Building.IsInside(Realm, Box, ARRIVAL_CLEARANCE) then
		return false
	end

	ArrivalProbe.CFrame = Box
	return #workspace:GetPartsInPart(ArrivalProbe, Params) == 0
		and Building.IsTerrainClear(Realm, Box, ARRIVAL_CLEARANCE)
end

local function FindSpawnDestination(Realm: Model, Spawn: PVInstance, Character: Model): CFrame?
	local Top = Building.GetTerrainTop(Realm)
	if not Top then
		return nil
	end
	local Exclude: { Instance } = { Character }
	local RealmPlayers = Realm:FindFirstChild("Players")
	if RealmPlayers then
		table.insert(Exclude, RealmPlayers)
	end
	local Ray = RaycastParams.new()
	Ray.FilterType = Enum.RaycastFilterType.Exclude
	Ray.FilterDescendantsInstances = Exclude
	Ray.RespectCanCollide = true
	local Overlap = OverlapParams.new()
	Overlap.FilterType = Enum.RaycastFilterType.Exclude
	Overlap.FilterDescendantsInstances = Exclude
	Overlap.RespectCanCollide = true
	Overlap.MaxParts = 1

	local Rug = Spawn:FindFirstChild("Rug")
	local Arrival = if Rug and Rug:IsA("BasePart") then Rug.CFrame else Building.GetSpawnArrival(Spawn:GetPivot())
	local Position = Arrival.Position
	local Forward = Arrival.LookVector * Vector3.new(1, 0, 1)
	local Facing = if Forward.Magnitude > 0.001 then CFrame.lookAt(Vector3.zero, Forward) else CFrame.identity

	local function FindGround(Offset: Vector3, StartY: number, Depth: number): CFrame?
		local Origin = Vector3.new(Position.X + Offset.X, StartY, Position.Z + Offset.Z)
		local Hit = workspace:Raycast(Origin, -Vector3.yAxis * Depth, Ray)
		if Hit and IsWalkable(Hit) then
			local Grounded = Hit.Position + Vector3.yAxis * 2.4
			if IsArrivalClear(Realm, Grounded, Overlap) then
				return CFrame.new(Grounded) * Facing
			end
		end
		return nil
	end

	local function SearchGround(StartY: number, Depth: number, Radii: { number }): CFrame?
		local Ground = FindGround(Vector3.zero, StartY, Depth)
		if Ground then
			return Ground
		end
		for _, Radius in Radii do
			for _, Direction in ARRIVAL_OFFSETS do
				Ground = FindGround(Direction * Radius, StartY, Depth)
				if Ground then
					return Ground
				end
			end
		end
		return nil
	end

	-- Search at the rug's height before raycasting above roofs or tree canopies.
	return SearchGround(Position.Y + 4, 16, NEAR_ARRIVAL_RADII) or SearchGround(Top, 1024, WIDE_ARRIVAL_RADII)
end

local function GetTerrainPreset(Template: Instance): TerrainRegion
	local Library = ServerStorage:FindFirstChild("TerrainLibrary")
	local Name = Template:GetAttribute("TerrainPreset")
	if Name == nil then
		local Embedded = Template:FindFirstChild("MentalRealm") or Template:FindFirstChildWhichIsA("TerrainRegion")
		if Embedded and Embedded:IsA("TerrainRegion") then
			return Embedded
		end
		Name = "Ilha Mental"
	end
	assert(typeof(Name) == "string", "RealmTemplate.TerrainPreset must be a preset name")

	local Preset = Template:FindFirstChild(Name) or (Library and Library:FindFirstChild(Name))
	assert(Preset and Preset:IsA("TerrainRegion"), "Missing Mental Realm TerrainRegion: " .. Name)

	return Preset :: TerrainRegion
end

function RealmService:GetRealm(Player: Player): Model?
	return Realms[Player.UserId]
end

function RealmService:GetAvailablePositionForRealm(_Player: Player): Vector3?
	for Index = 1, 20 do
		if not Plots[Index] then
			Plots[Index] = true
			return Vector3.new(Index * PLOT_SPACE, REALM_HEIGHT, Index * PLOT_SPACE)
		end
	end

	return nil
end

local function GetResourceKey(Resource: Model): string
	local Id = Resource:GetAttribute("ResourceId")
	if (typeof(Id) == "string" and Id ~= "") or typeof(Id) == "number" then
		return "Id:" .. tostring(Id)
	end

	local Position = Resource:GetPivot().Position
	return string.format("Position:%.3f:%.3f:%.3f", Position.X, Position.Y, Position.Z)
end

local function PrepareResources(
	Realm: Model,
	OwnerId: number,
	RemovedRocks: { [string]: boolean }?,
	RemovedTrees: { [string]: boolean }?
)
	local Resources = Realm:FindFirstChild("Removable")
	if not Resources then
		return
	end

	local RockCounts: { [string]: number } = {}
	local TreeCounts: { [string]: number } = {}
	for _, Folder in Resources:GetChildren() do
		for _, Resource in Folder:GetChildren() do
			if not Resource:IsA("Model") then
				continue
			end

			local IsRock = Resource.Name == "Rock"
			if IsRock or Folder.Name == "Tree" or Folder.Name == "Trees" or Resource:HasTag("Tree") then
				-- Use template positions before the realm is moved to its assigned plot.
				local Key = GetResourceKey(Resource)
				local Counts = if IsRock then RockCounts else TreeCounts
				local Count = (Counts[Key] or 0) + 1
				Counts[Key] = Count
				local Id = Key .. ":" .. Count
				local Removed = if IsRock then RemovedRocks else RemovedTrees
				if Removed and Removed[Id] then
					Resource:Destroy()
					continue
				end
				Resource:SetAttribute(if IsRock then "RealmRockId" else "RealmTreeId", Id)
			end

			Resource:SetAttribute("RealmId", OwnerId)
		end
	end
end

function RealmService:RecordResourceBreak(Player: Player, Resource: Model): boolean
	local Realm = self:GetRealm(Player)
	local TreeId = Resource:GetAttribute("RealmTreeId")
	local Id = TreeId or Resource:GetAttribute("RealmRockId")
	if typeof(Id) ~= "string" or not Realm or not Realm:GetAttribute("Loaded")
		or not Resource:IsDescendantOf(Realm) or Resource:GetAttribute("RealmId") ~= Player.UserId then
		return false
	end

	local Data = DataService:GetData(Player)
	if not Data then
		return false
	end

	local RemovedKey = if TreeId then "RemovedTrees" else "RemovedRocks"
	Data.Realm[RemovedKey] = Data.Realm[RemovedKey] or {}
	Data.Realm[RemovedKey][Id] = true

	return true
end

local function ReturnToWorld(Player: Player, Character: Model, ReturnPose: CFrame)
	StatService:SetMeditating(Player, false)
	Character:SetAttribute("InRealm", false)
	Character.Parent = workspace:FindFirstChild("Entity") or workspace
	Character:SetAttribute("RealmMeditateCFrame", nil)
	TeleportCharacter(Character, ReturnPose)
end

-- Guests would be destroyed with the realm
local function ReturnGuests(Realm: Model, Owner: Player)
	local Guests = Realm:FindFirstChild("Players")
	if not Guests then
		return
	end

	for _, Character in Guests:GetChildren() do
		local Guest = Players:GetPlayerFromCharacter(Character)
		local ReturnPose = Character:GetAttribute("RealmMeditateCFrame")
		if Guest and Guest ~= Owner and ReturnPose then
			-- Each one waits for the world to stream in
			task.spawn(ReturnToWorld, Guest, Character, ReturnPose)
		end
	end
end

function RealmService:DestroyRealmByPlayer(Player: Player)
	local Realm = self:GetRealm(Player)
	if not Realm or Realm:GetAttribute("Unloading") then
		return
	end
	Realm:SetAttribute("Unloading", true)
	Realm:SetAttribute("Loaded", false)
	ReturnGuests(Realm, Player)

	local Success, Error = TerrainRegionService.Unload(Realm)
	if not Success then
		Realm:SetAttribute("Unloading", false)
		warn("[Realm] Terrain restoration failed; retaining plot", Player.UserId, Error)
		return
	end

	Plots[Realm:GetAttribute("PlotOffset")] = nil
	Realms[Player.UserId] = nil
	Realm:Destroy()
end

function RealmService:LoadRealm(Player: Player): Model?
	if Player.Parent ~= Players then
		return nil
	end

	local Existing = self:GetRealm(Player)
	if Existing then
		return if Existing:GetAttribute("Loaded") and not Existing:GetAttribute("Unloading") then Existing else nil
	end
	local Position = self:GetAvailablePositionForRealm(Player)
	assert(Position, "All twenty realm plots are occupied")
	local Realm = Instance.new("Model")
	Realm.Name = tostring(Player.UserId)
	Realm:SetAttribute("OwnerId", Player.UserId)
	Realm:SetAttribute("PlotOffset", Position.X / PLOT_SPACE)
	Realm:SetAttribute("Loaded", false)
	Realms[Player.UserId] = Realm

	local Success, Error = pcall(function()
		local Template = ServerStorage.ServerAssets:FindFirstChild("RealmTemplate")
		assert(Template and (Template:IsA("Folder") or Template:IsA("Model")), "Missing RealmTemplate folder or model")
		local Preset = GetTerrainPreset(Template)
		local Offset = Template:GetAttribute("TerrainOffset") or Vector3.zero
		assert(typeof(Offset) == "Vector3", "RealmTemplate.TerrainOffset must be a Vector3")

		for _, Child in Template:GetChildren() do
			if not Child:IsA("TerrainRegion") then
				Child:Clone().Parent = Realm
			end
		end
		RealmBuildingService:BindTemplateStructures(Realm, Template)
		local Data = DataService:GetData(Player)
		PrepareResources(Realm, Player.UserId, Data and Data.Realm.RemovedRocks, Data and Data.Realm.RemovedTrees)

		local Foundation = Realm:FindFirstChild("Foundation")
		local Baseplate = Foundation and Foundation:FindFirstChild("Baseplate") :: BasePart?
		assert(not Baseplate or Baseplate:IsA("BasePart"), "Foundation.Baseplate must be a BasePart")
		if Baseplate then
			Realm.PrimaryPart = Baseplate
		else
			local SourceCenter = Preset:GetAttribute("SourceCenter") or Vector3.zero
			assert(typeof(SourceCenter) == "Vector3", "Terrain preset SourceCenter must be a Vector3")
			Realm.WorldPivot = CFrame.new(SourceCenter)
		end
		Realm:PivotTo(CFrame.new(Position))
		Realm.Parent = RealmsFolder

		local Origin = Foundation and Foundation:FindFirstChild("TerrainOrigin") :: BasePart?
		assert(not Origin or Origin:IsA("BasePart"), "TerrainOrigin must be a BasePart")
		local Center = if Origin then Origin.Position else Realm:GetPivot():PointToWorldSpace(Offset)
		local TerrainLoaded, TerrainError = TerrainRegionService.Load(Realm, Preset, Center)
		assert(TerrainLoaded, TerrainError)

		-- Odd voxel dimensions can shift the grid center by two studs; keep structures aligned.
		local TerrainCenter = Realm:GetAttribute("TerrainCenter") :: Vector3
		Realm:PivotTo(Realm:GetPivot() + (TerrainCenter - Center))

		local TerrainSize = Realm:GetAttribute("TerrainSize") :: Vector3
		local InnerRadius = Vector2.new(TerrainSize.X, TerrainSize.Z).Magnitude / 2
		local WaveCenter = Vector3.new(TerrainCenter.X, WaveFunction.OceanPivotY, TerrainCenter.Z)
		local Zone = OceanService:GenerateArea("Realm_" .. Realm.Name, InnerRadius + WAVE_FALLOFF, WAVE_INTENSITY, WaveCenter, InnerRadius)
		Realm.Destroying:Once(function()
			Zone:Destroy()
		end)

		RealmBuildingService:Load(Player, Realm)
	end)
	if not Success or Player.Parent ~= Players or Realms[Player.UserId] ~= Realm or Realm:GetAttribute("Unloading") then
		self:DestroyRealmByPlayer(Player)
		if not Success then
			warn("[Realm] Load failed", Player.UserId, Error)
		end
		return nil
	end

	Realm:SetAttribute("Loaded", true)
	Realm.Players.ChildRemoved:Connect(function()
		task.defer(function()
			if Realm.Parent and #Realm.Players:GetChildren() == 0 then
				self:DestroyRealmByPlayer(Player)
			end
		end)
	end)

	return Realm
end

local function IsLoaded(Realm: Model?): boolean
	return Realm ~= nil and Realm:GetAttribute("Loaded") == true and not Realm:GetAttribute("Unloading")
end

-- Moves a character into the realm of Owner, their own or one they visit
local function EnterRealm(Player: Player, Character: Model, Realm: Model, Owner: Player): boolean
	local function UnloadIfEmpty()
		if Realm.Parent and #Realm.Players:GetChildren() == 0 then
			RealmService:DestroyRealmByPlayer(Owner)
		end
	end

	local Spawn = assert(Building.GetSpawn(Realm), "Missing realm spawn")
	local Destination = FindSpawnDestination(Realm, Spawn, Character)
	if not Destination then
		AlertService:AlertPlayer(Player, if Player == Owner then "No safe arrival point was found in your realm."
			else "No safe arrival point was found in this realm.", "Warn")
		UnloadIfEmpty()
		return false
	end

	if workspace.StreamingEnabled then
		Player:RequestStreamAroundAsync(Destination.Position, 10)
	end
	if Player.Character ~= Character or not Character.Parent or not Realm.Parent or not IsLoaded(Realm)
		or Player:GetAttribute("InCombat") then
		UnloadIfEmpty()
		return false
	end

	StatService:SetMeditating(Player, false)
	-- Going from one realm to another keeps the place in the world to return to
	local ReturnPose = Character:GetAttribute("RealmMeditateCFrame") or Character:GetPivot()
	Character:SetAttribute("RealmMeditateCFrame", ReturnPose)
	Character.Parent = Realm.Players
	Character:SetAttribute("InRealm", true)
	TeleportCharacter(Character, Destination)

	-- The realm can unload while the character waits for it to stream in
	if Character.Parent and not Character:IsDescendantOf(Realm) then
		TeleportCharacter(Character, ReturnPose)
		return false
	end

	return true
end

-- Runs one trip at a time per player. Travel returns whether the player got there
local function RunTrip(Player: Player, Travel: (Character: Model) -> boolean): boolean
	if Busy[Player] or Player:GetAttribute("InCombat") or (Player.Character and Player.Character:GetAttribute("InWater")) then
		return false
	end

	Busy[Player] = true
	local Success, Result = pcall(function(): boolean
		local Character = Player.Character
		return Character ~= nil and Character.PrimaryPart ~= nil and Travel(Character)
	end)
	Busy[Player] = nil
	if not Success then
		warn("[Realm] Teleport failed", Result)
		AlertService:AlertPlayer(Player, "Failed to access the Mental Realm.", "Warn")
		return false
	end

	return Result
end

-- Takes the player to their own realm, or back to the world from any realm
function RealmService:TeleportPlayer(Player: Player)
	RunTrip(Player, function(Character: Model): boolean
		local ReturnPose = Character:GetAttribute("RealmMeditateCFrame")
		if ReturnPose then
			ReturnToWorld(Player, Character, ReturnPose)
			return true
		end

		local Realm = self:LoadRealm(Player)
		if not Realm or not Realm:GetAttribute("Loaded") then
			AlertService:AlertPlayer(Player, "Unable to load the Mental Realm. Please try again.", "Warn")
			return false
		end

		return EnterRealm(Player, Character, Realm, Player)
	end)
end

function RealmService:IsInRealm(Player: Player, Owner: Player): boolean
	local Realm = self:GetRealm(Owner)
	local Character = Player.Character
	return Realm ~= nil and Character ~= nil and Character:GetAttribute("InRealm") == true and Character:IsDescendantOf(Realm)
end

-- True while the owner is inside their loaded realm
function RealmService:IsHosting(Owner: Player): boolean
	return IsLoaded(self:GetRealm(Owner)) and self:IsInRealm(Owner, Owner)
end

function RealmService:CanVisit(Player: Player): boolean
	local Character = Player.Character
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	if Busy[Player] or not Character or not Character:GetAttribute("Loaded") or not Humanoid or Humanoid.Health <= 0 then
		return false
	end

	for _, State in VISIT_BLOCKERS do
		if Character:GetAttribute(State) or Player:GetAttribute(State) then
			return false
		end
	end

	return true
end

-- Takes the player to the realm of another player who is there
function RealmService:VisitRealm(Player: Player, Owner: Player): boolean
	if Player == Owner or not self:CanVisit(Player) or not self:IsHosting(Owner) or self:IsInRealm(Player, Owner) then
		return false
	end

	return RunTrip(Player, function(Character: Model): boolean
		return EnterRealm(Player, Character, self:GetRealm(Owner) :: Model, Owner)
	end)
end

function RealmService.Client:Teleport(Player: Player)
	local Character = Player.Character
	if Player:GetAttribute("ShrineOfferingStage") and (not Character or not Character:GetAttribute("Meditating")) then
		return
	end

	self.Server:TeleportPlayer(Player)
end

function RealmService:HasOwnership(Player: Player, Object: Model): boolean
	local Id = Object:GetAttribute("RealmId")

	return Id == nil or Id == Player.UserId
end

function RealmService.KnitInit()
	RealmsFolder = workspace:FindFirstChild("Realms") :: Folder?
	if not RealmsFolder then
		RealmsFolder = Instance.new("Folder")
		RealmsFolder.Name = "Realms"
		RealmsFolder.Parent = workspace
	end
	AlertService = Knit.GetService("AlertService")
	DataService = Knit.GetService("DataService")
	StatService = Knit.GetService("StatService")
	RealmBuildingService = Knit.GetService("RealmBuildingService")
	OceanService = Knit.GetService("OceanService")
end

function RealmService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		RealmService:DestroyRealmByPlayer(Player)
		Busy[Player] = nil
	end)
end

return RealmService
