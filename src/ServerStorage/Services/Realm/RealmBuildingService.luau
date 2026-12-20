local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Building = require(ReplicatedStorage.Shared.RealmBuilding)
local Resources = require(ReplicatedStorage.Shared.RealmResources)
local DeepCopy = require(ReplicatedStorage.Shared.Utils.DeepCopy)

local RealmBuildingService = Knit.CreateService({
	Name = "RealmBuildingService",
	Client = {
		Editing = Knit.CreateSignal(),
		Place = Knit.CreateSignal(),
		PlacementResult = Knit.CreateSignal(),
		Move = Knit.CreateSignal(),
		MovementResult = Knit.CreateSignal(),
		Transform = Knit.CreateSignal(),
		TransformResult = Knit.CreateSignal(),
		WindMoved = Knit.CreateSignal(),
		Delete = Knit.CreateSignal(),
		DeletionResult = Knit.CreateSignal(),
		HistoryAction = Knit.CreateSignal(),
		HistoryResult = Knit.CreateSignal(),
		HistoryChanged = Knit.CreateSignal(),
	},
})

local QuestService
local RealmService, DataService, HistoryService, ResourceService, StorageService
local MAX_PLACEMENT_ID_LENGTH = 256
local Sessions: { [Player]: Model } = {}
local LastRequest: { [Player]: number } = {}
local TemplateAssets: { [Model]: { [string]: PVInstance } } = setmetatable({}, { __mode = "k" })

local function FindRecord(Data: any, Id: string): (any, number?)
	local Structures = Data.Realm.TemplateStructures
	local BuiltIn = Structures and Structures[Id]
	if BuiltIn and not BuiltIn.Removed then
		return BuiltIn, nil
	end
	for Index, Record in Data.Realm.PlacedObjects do
		if Record.Id == Id then
			return Record, Index
		end
	end

	return nil, nil
end

local function RemoveRecord(Data: any, Id: string, Index: number?)
	if Index then
		table.remove(Data.Realm.PlacedObjects, Index)
	else
		Data.Realm.TemplateStructures[Id] = { Removed = true }
	end
end

local function PublishWindMove(Object: PVInstance)
	local Nodes = Object:QueryDescendants("BasePart, Bone")
	if Object:IsA("BasePart") then
		table.insert(Nodes, Object)
	end

	local Frames: { { Object: Instance, Frame: CFrame } } = {}
	for _, Node in Nodes do
		if Node:HasTag("WindShake") then
			local Frame = if Node:IsA("Bone") then Node.WorldCFrame else (Node :: BasePart).CFrame
			table.insert(Frames, { Object = Node, Frame = Frame })
		end
	end
	if #Frames > 0 then
		RealmBuildingService.Client.WindMoved:FireAll(Frames)
	end
end

local function GetRecordScale(Record: any): number
	return if Building.IsScale(Record.Scale) then Record.Scale else 1
end

local function CommitMove(Realm: Model, Object: PVInstance, Record: any, Frame: CFrame, Angle: number?, Scale: number)
	Building.SetScale(Object, Scale)
	Object:PivotTo(Frame)
	Object:SetAttribute("PlacementAngle", Angle)
	Record.Transform = { Realm:GetPivot():ToObjectSpace(Frame):GetComponents() }
	Record.Angle = Angle
	Record.Scale = if Scale ~= 1 then Scale else nil
	PublishWindMove(Object)
end

local function DecodeTransform(Realm: Model, Transform: any): CFrame?
	if typeof(Transform) ~= "table" or #Transform ~= 12 then
		return nil
	end
	for Index = 1, 12 do
		local Component = Transform[Index]
		if typeof(Component) ~= "number" or not Building.IsFinite(Component) then
			return nil
		end
	end
	return Realm:GetPivot() * CFrame.new(table.unpack(Transform, 1, 12))
end

local function LoadSpawn(Realm: Model, OwnerId: number, Data: any)
	local Spawn = Building.GetSpawn(Realm)
	if not Spawn then
		return
	end
	if typeof(Data.Realm.Spawn) ~= "table" then
		Data.Realm.Spawn = {}
	end

	local Record = Data.Realm.Spawn
	local Frame = DecodeTransform(Realm, Record.Transform)
	if Frame then
		local Bounds = Building.GetBounds(Spawn)
		if Building.IsInside(Realm, Frame * Bounds.Offset, Bounds.Size)
			and Building.IsTerrainClear(Realm, Frame * Bounds.Offset, Bounds.Size) then
			Spawn:PivotTo(Frame)
			Spawn:SetAttribute("PlacementAngle", Record.Angle)
		end
	end
	Spawn:SetAttribute("PlacementId", nil)
	Spawn:SetAttribute("RealmId", OwnerId)
end

local function IndexTemplateStructures(Template: Instance): { [string]: PVInstance }
	local Indexed: { [string]: PVInstance } = {}
	local Structures = Building.GetStructures(Template)
	if not Structures then
		return Indexed
	end

	local Models: { PVInstance } = {}
	for _, Object in Structures:GetChildren() do
		if Object.Name ~= "Spawn" and Object.Archivable and (Object:IsA("Model") or Object:IsA("BasePart")) then
			table.insert(Models, Object)
		end
	end
	-- Use the original coordinates to pair copies with same-named template assets.
	table.sort(Models, function(A: PVInstance, B: PVInstance): boolean
		local First, Second = A:GetPivot().Position, B:GetPivot().Position
		if First.X ~= Second.X then
			return First.X < Second.X
		end
		if First.Z ~= Second.Z then
			return First.Z < Second.Z
		end
		return First.Y < Second.Y
	end)

	local Counts: { [string]: number } = {}
	for _, Object in Models do
		local CustomKey = Object:GetAttribute("TemplateStructureId")
		local Key = if typeof(CustomKey) == "string" and #CustomKey > 0 then CustomKey else Object.Name
		local Count = (Counts[Key] or 0) + 1
		Counts[Key] = Count
		Indexed["Template:" .. Key .. ":" .. Count] = Object
	end

	return Indexed
end

function RealmBuildingService:BindTemplateStructures(Realm: Model, Template: Instance)
	local Sources = IndexTemplateStructures(Template)
	TemplateAssets[Realm] = Sources
	for Id, Object in IndexTemplateStructures(Realm) do
		if Sources[Id] then
			Object:SetAttribute("PlacementId", Id)
		end
	end
end

local function PrepareTemplateStructure(Object: PVInstance)
	Building.Prepare(Object, false)
	-- Keep the surfaces that already supported placement before entering the editor.
	for _, Attribute in { "SupportsPlacement", "SupportsWallPlacement" } do
		if Object:GetAttribute(Attribute) == nil then
			Object:SetAttribute(Attribute, true)
		end
	end
end

local function LoadTemplateStructures(Realm: Model, Objects: Instance, OwnerId: number, Data: any)
	local Sources = TemplateAssets[Realm]
	local Structures = Building.GetStructures(Realm)
	if not Sources or not Structures then
		return
	end

	Data.Realm.TemplateStructures = Data.Realm.TemplateStructures or {}
	local Saved = Data.Realm.TemplateStructures
	for _, Object in Structures:GetChildren() do
		local Id = Object:GetAttribute("PlacementId")
		if typeof(Id) ~= "string" or not Sources[Id] or not (Object:IsA("Model") or Object:IsA("BasePart")) then
			continue
		end

		local Record = Saved[Id]
		if Record and Record.Removed then
			Object:Destroy()
			continue
		end
		if not Record then
			Record = { Id = Id }
			Saved[Id] = Record
		end
		local Frame = DecodeTransform(Realm, Record.Transform)
		if Frame then
			local Scale = if Building.CanScale(Object) then GetRecordScale(Record) else 1
			local Bounds = Building.ScaleBounds(Building.GetBounds(Object), Scale)
			if Building.IsInside(Realm, Frame * Bounds.Offset, Bounds.Size) then
				Building.SetScale(Object, Scale)
				Object:PivotTo(Frame)
			end
		end

		PrepareTemplateStructure(Object)
		Object:SetAttribute("RealmId", OwnerId)
		Object:SetAttribute("PlacementAngle", Record.Angle)
		Object.Parent = Objects
	end
end

local function GetOwnedObject(Realm: Model, Player: Player, Id: string): PVInstance?
	if Id == Building.SpawnPlacementId then
		return nil
	end
	local Objects = Realm:FindFirstChild("PlacedObjects")
	if Objects then
		for _, Object in Objects:GetChildren() do
			if (Object:IsA("Model") or Object:IsA("BasePart")) and Object:GetAttribute("PlacementId") == Id
				and Object:GetAttribute("RealmId") == Player.UserId then
				return Object
			end
		end
	end

	return nil
end

function RealmBuildingService:PublishHistory(Player: Player)
	local Realm = RealmService:GetRealm(Player)
	if Realm then
		local UndoCount, RedoCount = HistoryService:GetCounts(Player, Realm)
		self.Client.HistoryChanged:Fire(Player, UndoCount, RedoCount)
	end
end

function RealmBuildingService:Load(Player: Player, Realm: Model)
	local Data = DataService:GetData(Player)
	if not Data then
		return
	end
	ResourceService:FlushPending(Player)
	LoadSpawn(Realm, Player.UserId, Data)

	local Objects = Realm:FindFirstChild("PlacedObjects")
	if not Objects then
		Objects = Instance.new("Folder")
		Objects.Name = "PlacedObjects"
		Objects.Parent = Realm
	end
	LoadTemplateStructures(Realm, Objects, Player.UserId, Data)

	for Index, Record in Data.Realm.PlacedObjects do
		if typeof(Index) ~= "number" or Index > Building.MaxObjects or typeof(Record) ~= "table"
			or Record.Id == Building.SpawnPlacementId then
			continue
		end
		local Frame = DecodeTransform(Realm, Record.Transform)
		local Asset = Building.Resolve(Record.Asset)
		if not Frame or not Asset then
			continue
		end

		local Scale = if Building.CanScale(Asset) then GetRecordScale(Record) else 1
		local Bounds = Building.ScaleBounds(Building.GetBounds(Asset), Scale)
		if not Building.IsInside(Realm, Frame * Bounds.Offset, Bounds.Size) then
			continue
		end
		local Object, RestoreTags = Building.Clone(Asset)
		Building.Prepare(Object, false)
		Building.SetScale(Object, Scale)
		Object:SetAttribute("PlacementId", Record.Id)
		Object:SetAttribute("RealmId", Player.UserId)
		Object:SetAttribute("PlacementAngle", Record.Angle)
		Building.SetAssetKey(Object, Record.Asset)
		Object:PivotTo(Frame)
		Object.Parent = Objects
		RestoreTags()
		StorageService:Register(Player, Object, Record.Id, Record.Asset)
	end
end

function RealmBuildingService:CanEdit(Player: Player): boolean
	local Realm = RealmService:GetRealm(Player)
	local Character = Player.Character
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	if not Realm or Realm:GetAttribute("OwnerId") ~= Player.UserId or not Realm:GetAttribute("Loaded")
		or Realm:GetAttribute("Unloading") or not Character or not Character.PrimaryPart
		or not Humanoid or Humanoid.Health <= 0 or not Character:GetAttribute("InRealm")
		or not Character:IsDescendantOf(Realm) or Player:GetAttribute("InCombat") then
		return false
	end

	for _, Attribute in Building.BlockedStates do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	return true
end

function RealmBuildingService:GetPlacementFrame(Player: Player, Realm: Model, Request: any, Asset: PVInstance,
	Ignore: PVInstance?): (CFrame?, string?)
	if typeof(Request) ~= "table" or not Building.IsVector(Request.Position) or not Building.IsVector(Request.Normal)
		or typeof(Request.Angle) ~= "number" or not Building.IsFinite(Request.Angle)
		or Request.Angle % Building.RotationStep ~= 0 or math.abs(Request.Normal.Magnitude - 1) > 0.01
		or (Request.Grid ~= nil and not Building.IsGridSize(Request.Grid)) then
		return nil, "Invalid placement."
	end
	local Bounds = Building.GetBounds(Asset)
	if not Building.IsInside(Realm, CFrame.new(Request.Position), Vector3.zero) then
		return nil, "Place the object inside your realm."
	end

	local Exclude: { Instance } = {}
	if Player.Character then
		table.insert(Exclude, Player.Character)
	end
	if Ignore then
		table.insert(Exclude, Ignore)
	end
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Exclude
	Params.RespectCanCollide = true
	local Hit = workspace:Raycast(Request.Position + Request.Normal * 0.5, -Request.Normal * 1, Params)
	if not Hit or (Hit.Position - Request.Position).Magnitude > 0.15 or Hit.Normal:Dot(Request.Normal) < 0.98
		or not Building.CanUseSurface(Realm, Hit, Asset) then
		return nil, "This object needs a suitable surface."
	end

	local Orientation = if Ignore and typeof(Ignore:GetAttribute("PlacementAngle")) ~= "number" then Ignore:GetPivot().Rotation else nil
	local Frame = Building.GetPlacement(Asset, Bounds, Hit, Request.Angle % 360, Realm:GetPivot().Position, Orientation,
		Request.Grid)
	if not Building.IsClear(Realm, Bounds, Frame, Exclude) then
		return nil, "This space is blocked or outside your realm."
	end

	return Frame
end

function RealmBuildingService:Place(Player: Player, Request: any): (boolean, string?)
	if not self:CanEdit(Player) or Sessions[Player] ~= RealmService:GetRealm(Player) then
		return false, "Realm editor is no longer available."
	end
	local Realm = Sessions[Player]
	local Data = DataService:GetData(Player)
	local Asset = typeof(Request) == "table" and Building.Resolve(Request.Asset)
	if not Data or not Asset or #Building.GetParts(Asset) == 0 then
		return false, "Object is unavailable."
	end
	local Frame, Reason = self:GetPlacementFrame(Player, Realm, Request, Asset, nil)
	if not Frame then
		return false, Reason
	end

	local Objects = Realm:FindFirstChild("PlacedObjects")
	if not Objects then
		Objects = Instance.new("Folder")
		Objects.Name = "PlacedObjects"
		Objects.Parent = Realm
	end
	if #Data.Realm.PlacedObjects >= Building.MaxObjects then
		return false, "Your realm has reached its object limit."
	end

	local Object, RestoreTags = Building.Clone(Asset)
	Building.Prepare(Object, false)
	local Id = HttpService:GenerateGUID(false)
	Object:SetAttribute("PlacementId", Id)
	Object:SetAttribute("RealmId", Player.UserId)
	Object:SetAttribute("PlacementAngle", Request.Angle % 360)
	Building.SetAssetKey(Object, Request.Asset)
	Object:PivotTo(Frame)
	local Cost = ResourceService:GetPlacementCost(Player, Asset)
	if not Cost then
		Object:Destroy()
		return false, "This object has an invalid resource cost."
	end
	local Paid, PaymentReason = ResourceService:Spend(Player, Cost, false)
	if not Paid then
		Object:Destroy()
		return false, PaymentReason
	end
	Object.Parent = Objects
	RestoreTags()
	local Record = {
		Id = Id,
		Asset = { Tab = Request.Asset.Tab, Category = Request.Asset.Category, Name = Request.Asset.Name },
		Transform = { Realm:GetPivot():ToObjectSpace(Frame):GetComponents() },
		ResourcesSpent = Cost,
		Angle = Request.Angle % 360,
	}
	table.insert(Data.Realm.PlacedObjects, Record)
	StorageService:Register(Player, Object, Id, Record.Asset)
	if Resources.IsTutorialChest(Asset, Player) then
		QuestService:CallQuestFunction(Player, "ChestPlaced", Id)
	end

	HistoryService:Record(Player, Realm, { Kind = "Place", Record = Record, Index = #Data.Realm.PlacedObjects, Refund = {} })
	self:PublishHistory(Player)

	return true
end

function RealmBuildingService:GetTransformFrame(Player: Player, Realm: Model, Request: any,
	Object: PVInstance): (CFrame?, (string | number)?)
	if not Building.IsVector(Request.Position) or not Building.IsRotation(Request.Rotation)
		or typeof(Request.Origin) ~= "CFrame" or (Request.Scale ~= nil and not Building.IsScale(Request.Scale)) then
		return nil, "Invalid transform."
	end
	local Current = Building.GetScale(Object)
	local Scale = if Request.Scale ~= nil then Request.Scale else Current
	if Scale ~= Current and not Building.CanScale(Object) then
		return nil, "This object cannot be scaled."
	end
	for _, Component in { Request.Origin:GetComponents() } do
		if not Building.IsFinite(Component) then
			return nil, "Invalid transform."
		end
	end
	local Origin = Object:GetPivot()
	if (Request.Origin.Position - Origin.Position).Magnitude > 0.01
		or Request.Origin.LookVector:Dot(Origin.LookVector) < 0.999999
		or Request.Origin.UpVector:Dot(Origin.UpVector) < 0.999999 then
		return nil, "This object changed. Please select it again."
	end

	-- Apply the validated relative rotation to the authoritative pivot.
	local Frame = Building.GetTransform(Origin, Request.Position, Request.Rotation)
	local Exclude: { Instance } = { Object }
	if Player.Character then
		table.insert(Exclude, Player.Character)
	end
	local Bounds = Building.ScaleBounds(Building.GetBounds(Object), Scale / Current)
	if not Building.IsClear(Realm, Bounds, Frame, Exclude, true) then
		return nil, "This space is blocked or outside your realm."
	end

	return Frame, Scale
end

function RealmBuildingService:UpdateObject(Player: Player, Request: any, Transform: boolean): (boolean, string?)
	if not self:CanEdit(Player) or Sessions[Player] ~= RealmService:GetRealm(Player) then
		return false, "Realm editor is no longer available."
	end
	if typeof(Request) ~= "table" or typeof(Request.PlacementId) ~= "string" or #Request.PlacementId > MAX_PLACEMENT_ID_LENGTH then
		return false, "Invalid object."
	end
	if Request.PlacementId == Building.SpawnPlacementId then
		return false, "The spawn cannot be edited."
	end
	local Realm = Sessions[Player]
	local Data = DataService:GetData(Player)
	local Object = GetOwnedObject(Realm, Player, Request.PlacementId)
	local Record = Data and FindRecord(Data, Request.PlacementId)
	if not Object or not Record then
		return false, "Object is unavailable."
	end
	local BeforeScale = Building.GetScale(Object)
	local Frame: CFrame?, Result: (string | number)?
	if Transform then
		Frame, Result = self:GetTransformFrame(Player, Realm, Request, Object)
	else
		Frame, Result = self:GetPlacementFrame(Player, Realm, Request, Object, Object)
	end
	if not Frame then
		return false, Result :: string?
	end
	local Scale = if typeof(Result) == "number" then Result else BeforeScale
	local Previous = Object:GetPivot()
	if (Frame.Position - Previous.Position).Magnitude < 0.001 and Frame.LookVector:Dot(Previous.LookVector) > 0.999999
		and Frame.UpVector:Dot(Previous.UpVector) > 0.999999 and Scale == BeforeScale then
		return true
	end
	local Before = { Realm:GetPivot():ToObjectSpace(Previous):GetComponents() }
	local BeforeAngle = Object:GetAttribute("PlacementAngle")
	local Angle = if not Transform and typeof(Object:GetAttribute("PlacementAngle")) == "number" then Request.Angle % 360 else nil
	CommitMove(Realm, Object, Record, Frame, Angle, Scale)
	HistoryService:Record(Player, Realm, {
		Kind = "Move", Record = { Id = Request.PlacementId }, Refund = {},
		Before = Before, After = Record.Transform, BeforeAngle = BeforeAngle, AfterAngle = Record.Angle,
		BeforeScale = BeforeScale, AfterScale = Scale,
	})
	self:PublishHistory(Player)

	return true
end

function RealmBuildingService:Move(Player: Player, Request: any): (boolean, string?)
	return self:UpdateObject(Player, Request, false)
end

function RealmBuildingService:Transform(Player: Player, Request: any): (boolean, string?)
	return self:UpdateObject(Player, Request, true)
end

function RealmBuildingService:GetDeletionRefund(ResourcesSpent: any): { [string]: number }
	local Refund = {}
	if typeof(ResourcesSpent) ~= "table" then
		return Refund
	end

	for Resource, Amount in ResourcesSpent do
		if typeof(Resource) == "string" and typeof(Amount) == "number" and Building.IsFinite(Amount)
			and Amount > 0 and Amount % 1 == 0 and Resources.IsValid({ [Resource] = Amount }) then
			local Returned = math.floor(Amount * 7 / 10)
			if Returned > 0 then
				Refund[Resource] = Returned
			end
		end
	end

	return Refund
end

function RealmBuildingService:Delete(Player: Player, PlacementId: any): (boolean, string?, { [string]: number }?)
	if not self:CanEdit(Player) or Sessions[Player] ~= RealmService:GetRealm(Player) then
		return false, "Realm editor is no longer available."
	end
	if typeof(PlacementId) ~= "string" or #PlacementId > MAX_PLACEMENT_ID_LENGTH then
		return false, "Invalid object."
	end
	if PlacementId == Building.SpawnPlacementId then
		return false, "The spawn cannot be removed."
	end

	local Realm = Sessions[Player]
	local Data = DataService:GetData(Player)
	local Objects = Realm:FindFirstChild("PlacedObjects")
	if not Data or not Objects then
		return false, "Object is unavailable."
	end
	local Object = GetOwnedObject(Realm, Player, PlacementId)
	if not Object then
		return false, "Object is unavailable."
	end
	if not StorageService:CanRemove(Data, PlacementId) then
		return false, "Empty the chest before removing it."
	end

	local Record, Index = FindRecord(Data, PlacementId)
	if not Record then
		return false, "Object has no saved placement."
	end

	if not Index then
		Record.Transform = { Realm:GetPivot():ToObjectSpace(Object:GetPivot()):GetComponents() }
	end
	local Refund = self:GetDeletionRefund(Record.ResourcesSpent)
	HistoryService:Record(Player, Realm, { Kind = "Delete", Record = Record, Index = Index, Refund = Refund })
	RemoveRecord(Data, PlacementId, Index)
	Object:Destroy()
	ResourceService:Credit(Player, Refund)
	QuestService:CallQuestFunction(Player, "RealmObjectRemoved", PlacementId)
	self:PublishHistory(Player)

	return true, nil, Refund
end

function RealmBuildingService:RestoreRecord(Player: Player, Realm: Model, Record: any, Index: number?): (boolean, string?)
	if Record.Id == Building.SpawnPlacementId then
		return false, "The spawn already belongs to the realm."
	end
	local Data = DataService:GetData(Player)
	local Objects = Realm:FindFirstChild("PlacedObjects")
	local Sources = TemplateAssets[Realm]
	local TemplateAsset = Sources and Sources[Record.Id]
	local Asset = TemplateAsset or Building.Resolve(Record.Asset)
	if not Data or not Objects or not Asset then
		return false, "The original object is unavailable."
	end
	if not TemplateAsset and #Data.Realm.PlacedObjects >= Building.MaxObjects then
		return false, "Your realm has reached its object limit."
	end
	if GetOwnedObject(Realm, Player, Record.Id) or FindRecord(Data, Record.Id) then
		return false, "The object already exists."
	end

	local Frame = DecodeTransform(Realm, Record.Transform)
	if not Frame then
		return false, "The original position is unavailable."
	end
	local Exclude: { Instance } = if Player.Character then { Player.Character } else {}
	local Scale = if Building.CanScale(Asset) then GetRecordScale(Record) else 1
	if not Building.IsClear(Realm, Building.ScaleBounds(Building.GetBounds(Asset), Scale), Frame, Exclude, true) then
		return false, "The original position is blocked or outside your realm."
	end
	local Object, RestoreTags = Building.Clone(Asset)
	Building.SetScale(Object, Scale)
	if TemplateAsset then
		PrepareTemplateStructure(Object)
	else
		Building.Prepare(Object, false)
		Building.SetAssetKey(Object, Record.Asset)
	end
	Object:SetAttribute("PlacementId", Record.Id)
	Object:SetAttribute("RealmId", Player.UserId)
	Object:SetAttribute("PlacementAngle", Record.Angle)
	Object:PivotTo(Frame)
	Object.Parent = Objects
	RestoreTags()
	if TemplateAsset then
		Data.Realm.TemplateStructures[Record.Id] = DeepCopy(Record)
	else
		local NextIndex = #Data.Realm.PlacedObjects + 1
		table.insert(Data.Realm.PlacedObjects, math.clamp(Index or NextIndex, 1, NextIndex), DeepCopy(Record))
		StorageService:Register(Player, Object, Record.Id, Record.Asset)
	end

	return true
end

function RealmBuildingService:Replay(Player: Player, Realm: Model, Action: any, Undo: boolean): (boolean, string?)
	local Data = DataService:GetData(Player)
	if not Data then
		return false, "Your realm data is unavailable."
	end
	if Action.Record.Id == Building.SpawnPlacementId then
		return false, "The spawn cannot be edited."
	end
	if Action.Kind == "Move" then
		local Object = GetOwnedObject(Realm, Player, Action.Record.Id)
		local Record = FindRecord(Data, Action.Record.Id)
		if not Object or not Record then
			return false, "Object is unavailable."
		end
		local Transform = if Undo then Action.Before else Action.After
		local Frame = Realm:GetPivot() * CFrame.new(table.unpack(Transform))
		local Exclude: { Instance } = { Object }
		if Player.Character then
			table.insert(Exclude, Player.Character)
		end
		local Scale = if Undo then Action.BeforeScale else Action.AfterScale
		Scale = if Building.IsScale(Scale) and Building.CanScale(Object) then Scale else 1
		local Bounds = Building.ScaleBounds(Building.GetBounds(Object), Scale / Building.GetScale(Object))
		if not Building.IsClear(Realm, Bounds, Frame, Exclude, true) then
			return false, "The original position is blocked or outside your realm."
		end
		local Angle = if Undo then Action.BeforeAngle else Action.AfterAngle
		CommitMove(Realm, Object, Record, Frame, Angle, Scale)

		return true
	end
	local Restore = (Action.Kind == "Delete" and Undo) or (Action.Kind == "Place" and not Undo)
	local Cost = if Action.Kind == "Place" then (Action.Record.ResourcesSpent or {}) else Action.Refund
	if Restore then
		local Available, Reason = ResourceService:CanSpend(Player, Cost, true)
		if not Available then
			return false, Reason
		end
	end
	if Restore then
		local Success, Reason = self:RestoreRecord(Player, Realm, Action.Record, Action.Index)
		if not Success then
			return false, Reason
		end
		ResourceService:Spend(Player, Cost, true)
		QuestService:CallQuestFunction(Player, "RealmObjectRestored", Action.Record.Id)
	else
		local Object = GetOwnedObject(Realm, Player, Action.Record.Id)
		if not Object then
			return false, "The object is no longer available."
		end
		if not StorageService:CanRemove(Data, Action.Record.Id) then
			return false, "Empty the chest before removing it."
		end
		local Record, Index = FindRecord(Data, Action.Record.Id)
		if not Record then
			return false, "Object has no saved placement."
		end
		RemoveRecord(Data, Action.Record.Id, Index)
		Object:Destroy()
		ResourceService:Credit(Player, Cost)
		QuestService:CallQuestFunction(Player, "RealmObjectRemoved", Action.Record.Id)
	end

	return true
end

function RealmBuildingService:ChangeHistory(Player: Player, Direction: string): (boolean, string?)
	if not self:CanEdit(Player) or Sessions[Player] ~= RealmService:GetRealm(Player) then
		return false, "Realm editor is no longer available."
	end

	local Realm = Sessions[Player]
	local Success, Reason = HistoryService:Apply(Player, Realm, Direction, function(Action: any, Undo: boolean): (boolean, string?)
		return self:Replay(Player, Realm, Action, Undo)
	end)
	self:PublishHistory(Player)

	return Success, Reason
end

function RealmBuildingService.KnitInit()
	QuestService = Knit.GetService("QuestService")
	RealmService = Knit.GetService("RealmService")
	DataService = Knit.GetService("DataService")
	HistoryService = Knit.GetService("RealmHistoryService")
	ResourceService = Knit.GetService("RealmResourceService")
	StorageService = Knit.GetService("RealmStorageService")
end

function RealmBuildingService.KnitStart()
	RealmBuildingService.Client.Editing:Connect(function(Player: Player, Active: any)
		Sessions[Player] = if Active == true and RealmBuildingService:CanEdit(Player) then RealmService:GetRealm(Player) else nil
		if Player.Character then
			Player.Character:SetAttribute("RealmEditing", Sessions[Player] ~= nil)
		end
		if Sessions[Player] then
			RealmBuildingService:PublishHistory(Player)
		end
	end)
	RealmBuildingService.Client.Place:Connect(function(Player: Player, Request: any)
		if typeof(Request) ~= "table" or typeof(Request.Id) ~= "number" or not Building.IsFinite(Request.Id) then
			return
		end
		local Now = os.clock()
		if LastRequest[Player] and Now - LastRequest[Player] < 0.15 then
			RealmBuildingService.Client.PlacementResult:Fire(Player, Request.Id, false, "Please wait before placing another object.")
			return
		end
		LastRequest[Player] = Now

		local Success, Reason = RealmBuildingService:Place(Player, Request)
		RealmBuildingService.Client.PlacementResult:Fire(Player, Request.Id, Success, Reason)
	end)
	RealmBuildingService.Client.Delete:Connect(function(Player: Player, Request: any)
		if typeof(Request) ~= "table" or typeof(Request.Id) ~= "number" or not Building.IsFinite(Request.Id) then
			return
		end
		local Now = os.clock()
		if LastRequest[Player] and Now - LastRequest[Player] < 0.15 then
			RealmBuildingService.Client.DeletionResult:Fire(Player, Request.Id, false, "Please wait before deleting another object.")
			return
		end
		LastRequest[Player] = Now

		local Success, Reason, Refund = RealmBuildingService:Delete(Player, Request.PlacementId)
		RealmBuildingService.Client.DeletionResult:Fire(Player, Request.Id, Success, Reason, Refund)
	end)
	RealmBuildingService.Client.Move:Connect(function(Player: Player, Request: any)
		if typeof(Request) ~= "table" or typeof(Request.Id) ~= "number" or not Building.IsFinite(Request.Id) then
			return
		end
		local Now = os.clock()
		if LastRequest[Player] and Now - LastRequest[Player] < 0.15 then
			RealmBuildingService.Client.MovementResult:Fire(Player, Request.Id, false, "Please wait before moving another object.")
			return
		end
		LastRequest[Player] = Now

		local Success, Reason = RealmBuildingService:Move(Player, Request)
		RealmBuildingService.Client.MovementResult:Fire(Player, Request.Id, Success, Reason)
	end)
	RealmBuildingService.Client.Transform:Connect(function(Player: Player, Request: any)
		if typeof(Request) ~= "table" or typeof(Request.Id) ~= "number" or not Building.IsFinite(Request.Id) then
			return
		end
		local Now = os.clock()
		if LastRequest[Player] and Now - LastRequest[Player] < 0.15 then
			RealmBuildingService.Client.TransformResult:Fire(Player, Request.Id, false, "Please wait before transforming another object.")
			return
		end
		LastRequest[Player] = Now

		local Success, Reason = RealmBuildingService:Transform(Player, Request)
		RealmBuildingService.Client.TransformResult:Fire(Player, Request.Id, Success, Reason)
	end)
	RealmBuildingService.Client.HistoryAction:Connect(function(Player: Player, Request: any)
		if typeof(Request) ~= "table" or typeof(Request.Id) ~= "number" or not Building.IsFinite(Request.Id)
			or (Request.Direction ~= "Undo" and Request.Direction ~= "Redo") then
			return
		end
		local Now = os.clock()
		if LastRequest[Player] and Now - LastRequest[Player] < 0.15 then
			RealmBuildingService.Client.HistoryResult:Fire(Player, Request.Id, false, "Please wait before changing history again.")
			return
		end
		LastRequest[Player] = Now

		local Success, Reason = RealmBuildingService:ChangeHistory(Player, Request.Direction)
		RealmBuildingService.Client.HistoryResult:Fire(Player, Request.Id, Success, Reason)
	end)
	Players.PlayerRemoving:Connect(function(Player: Player)
		Sessions[Player] = nil
		LastRequest[Player] = nil
	end)
end

return RealmBuildingService
