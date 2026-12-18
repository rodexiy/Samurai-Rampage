local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

--[[
	Layers let players, horses, enemies, specific NPCs and interactive objects share the same map and
	coordinates while only seeing and interacting with what belongs to their own Layer.

	- Layer 0 is permanent and is the public world. Players and common entities start in it.
	- Temporary Layers are created with CreateLayer and removed with DestroyLayer.
	- Layered entities (players, mobs, horses, private objects) only exist for their own Layer.
	- Shared entities (dialog NPCs) exist for every Layer, unless hidden for one by an exception.
	- Instances that are not registered at all (terrain, scenery) are always shared.

	The server is the authority. State is mirrored to clients through the attributes and tag declared
	in LayerUtil, which LayerController uses only for presentation.

	Failing operations return `false, Reason` instead of throwing.
]]
local LayerService = Knit.CreateService({
	Name = "LayerService",
	Client = {},
})

export type LayerInfo = {
	Id: number,
	Name: string,
	Permanent: boolean,
	Players: { Player },
	Entities: { Instance },
	HiddenShared: { Instance },
}

type LayerState = {
	Id: number,
	Name: string,
	BodyGroup: string?,
	Permanent: boolean,
	Destroying: boolean,
	Players: { [Player]: boolean },
	Entities: { [Instance]: boolean },
	Temporary: { [Instance]: boolean },
	HiddenShared: { [Instance]: boolean },
}

type ReturnState = {
	LayerId: number?,
	Shared: boolean,
}

type Listener = (...any) -> ()
type Signal = { Listeners: { Listener } }

local PUBLIC = LayerUtil.PublicLayerId
-- Groups used by bodies that are not part of the scenery, besides the ones in LayerUtil.
-- TreeIgnoredEntity holds the detail parts (weapons, accessories, hitboxes) of every character.
local BODY_GROUPS = { "TreeIgnoredEntity", "WanderingNpc" }

local Layers: { [number]: LayerState } = {}
local NextLayerId = 1

local PlayerLayers: { [Player]: number } = {}
local Characters: { [Instance]: Player } = {}
local Tracked: { [Instance]: boolean } = {}
local EntityLayers: { [Instance]: number } = {}
local EntityBodyGroups: { [Instance]: string } = {}
local SharedEntities: { [Instance]: boolean } = {}
local HiddenLayers: { [Instance]: { [number]: boolean } } = {}
local TemporaryHomes: { [Instance]: number } = {}
local ReturnStates: { [Instance]: ReturnState } = {}
local Links: { [Instance]: Instance } = {}
local PublicGroups: { [BasePart]: string } = setmetatable({}, { __mode = "k" }) :: any

local Changing: Signal = { Listeners = {} }
local Changed: Signal = { Listeners = {} }
local SharedVisibilityChanged: Signal = { Listeners = {} }
local Destroyed: Signal = { Listeners = {} }

local function Connect(Target: Signal, Callback: Listener): () -> ()
	table.insert(Target.Listeners, Callback)

	return function()
		local Index = table.find(Target.Listeners, Callback)
		if Index then
			table.remove(Target.Listeners, Index)
		end
	end
end

-- Listeners run synchronously until they yield, so a transfer is fully applied when SetLayer returns.
local function Fire(Target: Signal, ...: any)
	for _, Callback in table.clone(Target.Listeners) do
		task.spawn(Callback, ...)
	end
end

local function CreateLayerState(Id: number, Name: string, Permanent: boolean): LayerState
	local Layer: LayerState = {
		Id = Id,
		Name = Name,
		Permanent = Permanent,
		Destroying = false,
		Players = {},
		Entities = {},
		Temporary = {},
		HiddenShared = {},
	}
	Layers[Id] = Layer
	return Layer
end

local function GetUsableLayer(LayerId: number): (LayerState?, string?)
	if typeof(LayerId) ~= "number" then
		return nil, "Layer id must be a number."
	end

	local Layer = Layers[LayerId]
	if not Layer then
		return nil, string.format("Layer %s does not exist.", tostring(LayerId))
	end
	if Layer.Destroying then
		return nil, string.format("Layer %d is being destroyed.", LayerId)
	end

	return Layer, nil
end

local function ToList<T>(Set: { [T]: boolean }): { T }
	local List: { T } = {}
	for Item in Set do
		table.insert(List, Item)
	end
	return List
end

-- CharacterAdded can run after the first queries of a respawn, so fall back to the engine lookup.
local function GetCharacterOwner(Subject: Instance): Player?
	return Characters[Subject] or (if Subject:IsA("Model") then Players:GetPlayerFromCharacter(Subject) else nil)
end

-- Resolves parts, accessories, equipment and linked instances to the entity that owns them.
local function ResolveEntity(Subject: Instance): Instance?
	local Current: Instance? = Subject
	while Current and Current ~= workspace and Current ~= game do
		if Tracked[Current] or GetCharacterOwner(Current) then
			return Current
		end

		Current = Links[Current] or Current.Parent
	end

	return nil
end

-- Gives a part the group it is meant to have in the public world, replaced by its private
-- counterpart while Private. The public group is remembered so it can come back later.
local function SetPartCollisionGroup(Part: BasePart, Group: string, Layer: LayerState?, BodyGroup: string?)
	local PrivateGroup = LayerUtil.PrivateCollisionGroups[Group]
	if Layer and not Layer.Permanent and PrivateGroup then
		PublicGroups[Part] = Group
		Part.CollisionGroup = if PrivateGroup == "LayerEntity" then BodyGroup or Layer.BodyGroup or PrivateGroup else PrivateGroup
	else
		PublicGroups[Part] = nil
		Part.CollisionGroup = Group
	end
end

local function ApplyCollisionProfile(Entity: Instance, LayerId: number?)
	local Layer = LayerId and Layers[LayerId]
	local BodyGroup = EntityBodyGroups[Entity]
	local Parts = Entity:QueryDescendants("BasePart") :: { BasePart }
	if Entity:IsA("BasePart") then
		table.insert(Parts, Entity)
	end

	for _, Part in Parts do
		local Template = LayerUtil.PrivateGroupTemplates[Part.CollisionGroup]
		if Template then
			SetPartCollisionGroup(Part, PublicGroups[Part] or Template, Layer, BodyGroup)
		elseif Layer and not Layer.Permanent and LayerUtil.PrivateCollisionGroups[Part.CollisionGroup] then
			SetPartCollisionGroup(Part, Part.CollisionGroup, Layer, BodyGroup)
		end
	end
end

local function UpdateHiddenAttribute(Entity: Instance)
	local Hidden = HiddenLayers[Entity]
	Entity:SetAttribute(LayerUtil.HiddenAttribute, Hidden and LayerUtil.EncodeLayerSet(Hidden))
end

local function ClearSharedState(Entity: Instance)
	for LayerId in HiddenLayers[Entity] or {} do
		local Layer = Layers[LayerId]
		if Layer then
			Layer.HiddenShared[Entity] = nil
		end
	end

	HiddenLayers[Entity] = nil
	SharedEntities[Entity] = nil
	Entity:SetAttribute(LayerUtil.SharedAttribute, nil)
	Entity:SetAttribute(LayerUtil.HiddenAttribute, nil)
end

local function RemoveFromLayerIndex(Entity: Instance)
	local LayerId = EntityLayers[Entity]
	local Layer = LayerId and Layers[LayerId]
	if Layer then
		Layer.Entities[Entity] = nil
	end
	EntityLayers[Entity] = nil
end

-- Drops every record of an entity. Runs when it is destroyed or returned to plain scenery.
local function ForgetEntity(Entity: Instance)
	local Home = TemporaryHomes[Entity]
	local HomeLayer = Home and Layers[Home]
	if HomeLayer then
		HomeLayer.Temporary[Entity] = nil
	end

	RemoveFromLayerIndex(Entity)
	ClearSharedState(Entity)
	EntityBodyGroups[Entity] = nil
	TemporaryHomes[Entity] = nil
	ReturnStates[Entity] = nil
	Tracked[Entity] = nil
	Links[Entity] = nil

	for Linked, Owner in Links do
		if Owner == Entity then
			Links[Linked] = nil
		end
	end
end

local function TrackEntity(Entity: Instance)
	if Tracked[Entity] then
		return
	end

	Tracked[Entity] = true
	Entity:AddTag(LayerUtil.EntityTag)
	Entity.Destroying:Connect(function()
		ForgetEntity(Entity)
	end)
end

local function UntrackEntity(Entity: Instance)
	ForgetEntity(Entity)
	Entity:RemoveTag(LayerUtil.EntityTag)
	Entity:SetAttribute(LayerUtil.LayerAttribute, nil)
	ApplyCollisionProfile(Entity, nil)
end

local function SetEntityLayer(Entity: Instance, Layer: LayerState): (boolean, string?)
	local Old = EntityLayers[Entity]
	if Old == Layer.Id then
		return true, nil
	end

	local WasShared = SharedEntities[Entity] == true
	TrackEntity(Entity)

	if Layer.Permanent then
		ReturnStates[Entity] = nil
	elseif not ReturnStates[Entity] and not TemporaryHomes[Entity] then
		ReturnStates[Entity] = { LayerId = Old, Shared = WasShared }
	end

	Fire(Changing, Entity, Old, Layer.Id)

	ClearSharedState(Entity)
	RemoveFromLayerIndex(Entity)
	Layer.Entities[Entity] = true
	EntityLayers[Entity] = Layer.Id
	Entity:SetAttribute(LayerUtil.LayerAttribute, Layer.Id)
	ApplyCollisionProfile(Entity, Layer.Id)

	Fire(Changed, Entity, Old, Layer.Id)
	return true, nil
end

local function MakeShared(Entity: Instance)
	TrackEntity(Entity)

	local Old = EntityLayers[Entity]
	RemoveFromLayerIndex(Entity)
	SharedEntities[Entity] = true
	Entity:SetAttribute(LayerUtil.LayerAttribute, nil)
	Entity:SetAttribute(LayerUtil.SharedAttribute, true)
	ApplyCollisionProfile(Entity, nil)

	if Old ~= nil then
		Fire(Changed, Entity, Old, nil)
	end
end

-- Sends an entity that was moved into a Layer being destroyed back to where it came from.
local function RestoreEntity(Entity: Instance)
	local State = ReturnStates[Entity]
	ReturnStates[Entity] = nil

	if State and State.Shared then
		MakeShared(Entity)
		return
	end
	if State and State.LayerId == nil then
		local Old = EntityLayers[Entity]
		UntrackEntity(Entity)
		Fire(Changed, Entity, Old, nil)
		return
	end

	local Target = State and State.LayerId and Layers[State.LayerId]
	if not Target or Target.Destroying then
		Target = Layers[PUBLIC]
	end

	SetEntityLayer(Entity, Target)
	ReturnStates[Entity] = nil
end

local function TrackCharacter(Player: Player, Character: Model)
	local LayerId = PlayerLayers[Player] or PUBLIC
	Characters[Character] = Player
	Character:AddTag(LayerUtil.EntityTag)
	Character:SetAttribute(LayerUtil.LayerAttribute, LayerId)
	ApplyCollisionProfile(Character, LayerId)

	Character.Destroying:Connect(function()
		Characters[Character] = nil
	end)
end

-- Gameplay states that must end before a player can switch Layers.
local function GetTransferBlock(Player: Player): string?
	local Character = Player.Character
	if Player:GetAttribute("InCombat") then
		return string.format("%s is in combat.", Player.Name)
	end
	if not Character then
		return nil
	end

	local Carrying = Character:FindFirstChild("Carried")
	if Character:GetAttribute("Carried") then
		return string.format("%s is being carried.", Player.Name)
	end
	if Carrying and Carrying:IsA("ObjectValue") and Carrying.Value then
		return string.format("%s is carrying someone.", Player.Name)
	end
	if Character:GetAttribute("Downed") and not Character:GetAttribute("Died") then
		return string.format("%s is downed.", Player.Name)
	end

	return nil
end

local function SetPlayerLayer(Player: Player, Layer: LayerState, Force: boolean?): (boolean, string?)
	if Player.Parent ~= Players then
		return false, "Player is no longer in the server."
	end

	local Old = PlayerLayers[Player] or PUBLIC
	if Old == Layer.Id then
		return true, nil
	end

	local Block = if Force then nil else GetTransferBlock(Player)
	if Block then
		return false, Block
	end

	Fire(Changing, Player, Old, Layer.Id)

	local OldLayer = Layers[Old]
	if OldLayer then
		OldLayer.Players[Player] = nil
	end
	Layer.Players[Player] = true
	PlayerLayers[Player] = Layer.Id
	Player:SetAttribute(LayerUtil.LayerAttribute, Layer.Id)

	local Character = Player.Character
	if Character then
		Character:SetAttribute(LayerUtil.LayerAttribute, Layer.Id)
		ApplyCollisionProfile(Character, Layer.Id)
	end

	Fire(Changed, Player, Old, Layer.Id)
	return true, nil
end

local function AddPlayer(Player: Player)
	if PlayerLayers[Player] then
		return
	end

	PlayerLayers[Player] = PUBLIC
	Layers[PUBLIC].Players[Player] = true
	Player:SetAttribute(LayerUtil.LayerAttribute, PUBLIC)

	Player.CharacterAdded:Connect(function(Character: Model)
		TrackCharacter(Player, Character)
	end)
	if Player.Character then
		TrackCharacter(Player, Player.Character)
	end
end

local function RemovePlayer(Player: Player)
	local Layer = Layers[PlayerLayers[Player] or PUBLIC]
	if Layer then
		Layer.Players[Player] = nil
	end
	PlayerLayers[Player] = nil
end

-- Private groups never collide with any character, mount or other private entity. Against everything
-- else (scenery, debris, limits) they behave exactly like the public group they replace.
local function IsBodyGroup(Group: string): boolean
	return LayerUtil.PrivateCollisionGroups[Group] ~= nil
		or LayerUtil.PrivateGroupTemplates[Group] ~= nil
		or table.find(BODY_GROUPS, Group) ~= nil
end

local function ConfigureCollisionGroups()
	for PrivateGroup, Template in LayerUtil.PrivateGroupTemplates do
		if not PhysicsService:IsCollisionGroupRegistered(Template) then
			continue
		end

		for _, Group in PhysicsService:GetRegisteredCollisionGroups() do
			local Collides = not IsBodyGroup(Group.name)
				and PhysicsService:CollisionGroupsAreCollidable(Template, Group.name)
			PhysicsService:CollisionGroupSetCollidable(PrivateGroup, Group.name, Collides)
		end
	end
end

local function LinkFaceHead(FaceHead: Instance)
	local Weld = FaceHead:FindFirstChild("FaceHeadWeld")
	local Head = Weld and Weld:IsA("WeldConstraint") and Weld.Part0
	local Character = Head and Head.Parent
	if Character then
		LayerService:AssociateInstance(FaceHead, Character)
	end
end

-- Creates a temporary Layer and returns its server-generated id.
function LayerService:CreateLayer(Name: string?, BodyGroup: string?): number
	local Id = NextLayerId
	NextLayerId += 1

	local Trimmed = if typeof(Name) == "string" then string.match(Name, "^%s*(.-)%s*$") else nil
	local Layer = CreateLayerState(Id, if Trimmed and Trimmed ~= "" then Trimmed else "Layer " .. Id, false)
	if BodyGroup and LayerUtil.PrivateGroupTemplates[BodyGroup] == "Entity" then
		Layer.BodyGroup = BodyGroup
	end
	return Id
end

function LayerService:LayerExists(LayerId: number): boolean
	return Layers[LayerId] ~= nil and not Layers[LayerId].Destroying
end

-- Snapshot of a Layer for commands and debugging. Returns nil for unknown ids.
function LayerService:GetLayerInfo(LayerId: number): LayerInfo?
	local Layer = Layers[LayerId]
	if not Layer then
		return nil
	end

	return {
		Id = Layer.Id,
		Name = Layer.Name,
		Permanent = Layer.Permanent,
		Players = ToList(Layer.Players),
		Entities = ToList(Layer.Entities),
		HiddenShared = ToList(Layer.HiddenShared),
	}
end

function LayerService:GetLayers(): { LayerInfo }
	local List: { LayerInfo } = {}
	for LayerId in Layers do
		table.insert(List, self:GetLayerInfo(LayerId) :: LayerInfo)
	end

	table.sort(List, function(Left: LayerInfo, Right: LayerInfo): boolean
		return Left.Id < Right.Id
	end)
	return List
end

-- Layer of a player, character, entity or any descendant of a registered entity.
-- Returns nil for shared NPCs and for instances that are not layered (scenery).
function LayerService:GetLayer(Subject: Player | Instance): number?
	if typeof(Subject) ~= "Instance" then
		return nil
	end
	if Subject:IsA("Player") then
		return PlayerLayers[Subject]
	end

	local Entity = ResolveEntity(Subject)
	local Owner = Entity and GetCharacterOwner(Entity)
	if Owner then
		return PlayerLayers[Owner] or PUBLIC
	end

	return Entity and EntityLayers[Entity]
end

-- Registered entity that owns an instance, or nil when it is plain scenery.
function LayerService:GetEntity(Subject: Instance): Instance?
	return ResolveEntity(Subject)
end

function LayerService:IsShared(Subject: Instance): boolean
	local Entity = ResolveEntity(Subject)
	return Entity ~= nil and SharedEntities[Entity] == true
end

function LayerService:GetPlayersInLayer(LayerId: number): { Player }
	local Layer = Layers[LayerId]
	return if Layer then ToList(Layer.Players) else {}
end

-- Assigns or transfers a player or an existing entity. Players keep the Layer across respawns.
-- Fails for unknown or closing Layers, and for players in combat, carrying, carried or downed
-- unless Force is set. Repeating a call for the current Layer succeeds without side effects.
function LayerService:SetLayer(Subject: Player | Instance, LayerId: number, Force: boolean?): (boolean, string?)
	local Layer, Reason = GetUsableLayer(LayerId)
	if not Layer then
		return false, Reason
	end
	if typeof(Subject) ~= "Instance" then
		return false, "Subject must be a player or an instance."
	end

	local Player = if Subject:IsA("Player") then Subject else GetCharacterOwner(Subject)
	if Player then
		return SetPlayerLayer(Player, Layer, Force)
	end

	return SetEntityLayer(Subject, Layer)
end

-- Registers an object created for a temporary Layer. It is destroyed together with that Layer.
-- Call it before parenting the object to the Workspace so it never shows up for other Layers.
function LayerService:RegisterTemporaryEntity(Entity: Instance, LayerId: number): (boolean, string?)
	local Layer, Reason = GetUsableLayer(LayerId)
	if not Layer then
		return false, Reason
	end
	if Layer.Permanent then
		return false, "Layer 0 is permanent. Use SetLayer for public entities."
	end
	if typeof(Entity) ~= "Instance" or Entity:IsA("Player") or Characters[Entity] then
		return false, "Players cannot be temporary entities."
	end

	local OldHome = TemporaryHomes[Entity]
	local OldHomeLayer = OldHome and Layers[OldHome]
	if OldHomeLayer then
		OldHomeLayer.Temporary[Entity] = nil
	end

	TrackEntity(Entity)
	TemporaryHomes[Entity] = Layer.Id
	Layer.Temporary[Entity] = true
	ReturnStates[Entity] = nil
	return SetEntityLayer(Entity, Layer)
end

-- Explicitly classifies an NPC as shared: every Layer sees and uses it until an exception hides it.
function LayerService:RegisterSharedEntity(Entity: Instance): (boolean, string?)
	if typeof(Entity) ~= "Instance" or Entity:IsA("Player") or Characters[Entity] then
		return false, "Players cannot be shared entities."
	end
	if SharedEntities[Entity] then
		return true, nil
	end

	MakeShared(Entity)
	return true, nil
end

-- Links an instance that lives outside its owner's hierarchy (faces, detached props) to that owner.
function LayerService:AssociateInstance(Linked: Instance, Owner: Instance)
	Links[Linked] = Owner

	local Link = Linked:FindFirstChild(LayerUtil.OwnerLinkName) :: ObjectValue?
	if not Link then
		Link = Instance.new("ObjectValue")
		Link.Name = LayerUtil.OwnerLinkName
		Link.Parent = Linked
		Linked:AddTag(LayerUtil.LinkedTag)

		Linked.Destroying:Connect(function()
			Links[Linked] = nil
		end)
	end
	(Link :: ObjectValue).Value = Owner
end

-- Visibility rule between two subjects. Symmetric: layered subjects need the same Layer, a shared
-- NPC needs no exception for the other side's Layer, and scenery is visible to everyone.
function LayerService:CanSee(Observer: Player | Instance, Target: Player | Instance): boolean
	if typeof(Observer) ~= "Instance" or typeof(Target) ~= "Instance" then
		return false
	end

	local ObserverEntity = if Observer:IsA("Player") then nil else ResolveEntity(Observer)
	if ObserverEntity and SharedEntities[ObserverEntity] then
		Observer, Target = Target, Observer
	end

	local TargetEntity = if Target:IsA("Player") then nil else ResolveEntity(Target)
	local ObserverLayer = self:GetLayer(Observer)
	if ObserverLayer == nil then
		return true
	end

	local Shared = TargetEntity ~= nil and SharedEntities[TargetEntity] == true
	local Hidden = Shared and HiddenLayers[TargetEntity :: Instance] ~= nil
		and HiddenLayers[TargetEntity :: Instance][ObserverLayer] == true
	return LayerUtil.IsVisible(ObserverLayer, self:GetLayer(Target), Shared, Hidden)
end

-- Would an observer standing in LayerId perceive Target? Use it with a Layer captured earlier, such
-- as the one a projectile or delayed attack was launched from, so the result ignores later transfers
-- of the attacker.
function LayerService:IsVisibleToLayer(LayerId: number, Target: Player | Instance): boolean
	if typeof(Target) ~= "Instance" then
		return false
	end

	local Entity = if Target:IsA("Player") then nil else ResolveEntity(Target)
	local Shared = Entity ~= nil and SharedEntities[Entity] == true
	local Hidden = Shared and HiddenLayers[Entity :: Instance] ~= nil and HiddenLayers[Entity :: Instance][LayerId] == true
	return LayerUtil.IsVisible(LayerId, self:GetLayer(Target), Shared, Hidden)
end

-- Layer permission for an interaction. Each service still validates range, ownership and state.
function LayerService:CanInteract(Actor: Player | Instance, Target: Player | Instance): boolean
	return self:CanSee(Actor, Target)
end

-- Can this player perceive something that originated from Source? Source is an entity, a Layer id
-- for position-only effects, or nil for global systems.
function LayerService:CanPlayerSee(Player: Player, Source: (Instance | number)?): boolean
	if Source == nil then
		return true
	end
	if typeof(Source) == "number" then
		return (PlayerLayers[Player] or PUBLIC) == Source
	end

	return self:CanSee(Player, Source)
end

-- Players allowed to perceive Source, optionally restricted to a candidate list.
function LayerService:GetObservers(Source: (Instance | number)?, Candidates: { Player }?): { Player }
	local Observers: { Player } = {}
	for _, Player in Candidates or Players:GetPlayers() do
		if self:CanPlayerSee(Player, Source) then
			table.insert(Observers, Player)
		end
	end
	return Observers
end

-- Collision group a part of Subject should use in place of Group, given the Layer it is in.
function LayerService:ResolveCollisionGroup(Subject: Instance, Group: string): string
	local PrivateGroup = LayerUtil.PrivateCollisionGroups[Group]
	local LayerId = PrivateGroup and self:GetLayer(Subject)
	local Layer = LayerId and Layers[LayerId]
	if Layer and not Layer.Permanent then
		local Entity = ResolveEntity(Subject)
		local BodyGroup = Entity and EntityBodyGroups[Entity]
		return if PrivateGroup == "LayerEntity" then BodyGroup or Layer.BodyGroup or PrivateGroup else PrivateGroup
	end
	return Group
end

-- Puts Part in the public collision group Group, or in its private counterpart while the entity
-- that owns the part is inside a private Layer. Services that move entity parts between collision
-- groups go through here, so the group they asked for is restored when the entity leaves the Layer.
function LayerService:SetCollisionGroup(Part: BasePart, Group: string)
	local LayerId = self:GetLayer(Part)
	local Entity = ResolveEntity(Part)
	SetPartCollisionGroup(Part, Group, LayerId and Layers[LayerId], Entity and EntityBodyGroups[Entity])
end

function LayerService:SetEntityBodyCollisionGroup(Entity: Instance, Group: string): boolean
	local LayerId = EntityLayers[Entity]
	if not LayerId or LayerId == PUBLIC or LayerUtil.PrivateGroupTemplates[Group] ~= "Entity" then
		return false
	end

	EntityBodyGroups[Entity] = Group
	ApplyCollisionProfile(Entity, LayerId)
	return true
end

-- Hides one shared NPC instance for a Layer and blocks its interactions there.
-- The entity must have been classified with RegisterSharedEntity (workspace.NPCs is automatically).
function LayerService:HideSharedEntityForLayer(Entity: Instance, LayerId: number): (boolean, string?)
	local Layer, Reason = GetUsableLayer(LayerId)
	if not Layer then
		return false, Reason
	end
	if typeof(Entity) ~= "Instance" or not SharedEntities[Entity] then
		return false, "Entity is not registered as a shared entity."
	end
	if Layer.HiddenShared[Entity] then
		return true, nil
	end

	HiddenLayers[Entity] = HiddenLayers[Entity] or {}
	HiddenLayers[Entity][Layer.Id] = true
	Layer.HiddenShared[Entity] = true
	UpdateHiddenAttribute(Entity)

	Fire(SharedVisibilityChanged, Entity, Layer.Id, true)
	return true, nil
end

-- Removes the exception created by HideSharedEntityForLayer. Succeeds when none exists.
function LayerService:ShowSharedEntityForLayer(Entity: Instance, LayerId: number): (boolean, string?)
	local Layer = Layers[LayerId]
	if not Layer then
		return false, string.format("Layer %s does not exist.", tostring(LayerId))
	end
	if typeof(Entity) ~= "Instance" or not Layer.HiddenShared[Entity] then
		return true, nil
	end

	Layer.HiddenShared[Entity] = nil
	local Hidden = HiddenLayers[Entity]
	if Hidden then
		Hidden[Layer.Id] = nil
		if not next(Hidden) then
			HiddenLayers[Entity] = nil
		end
	end
	UpdateHiddenAttribute(Entity)

	Fire(SharedVisibilityChanged, Entity, Layer.Id, false)
	return true, nil
end

-- Closes a temporary Layer: players go back to Layer 0, transferred entities return to where they
-- came from, temporary objects are destroyed and shared NPC exceptions are cleared.
function LayerService:DestroyLayer(LayerId: number): (boolean, string?)
	local Layer, Reason = GetUsableLayer(LayerId)
	if not Layer then
		return false, Reason
	end
	if Layer.Permanent then
		return false, "Layer 0 is permanent and cannot be destroyed."
	end

	Layer.Destroying = true

	for Player in table.clone(Layer.Players) do
		SetPlayerLayer(Player, Layers[PUBLIC], true)
	end

	for Entity in table.clone(Layer.Temporary) do
		ForgetEntity(Entity)
		Entity:Destroy()
	end

	for Entity in table.clone(Layer.Entities) do
		RestoreEntity(Entity)
	end

	for Entity in table.clone(Layer.HiddenShared) do
		self:ShowSharedEntityForLayer(Entity, Layer.Id)
	end

	Layers[Layer.Id] = nil
	Fire(Destroyed, Layer.Id)
	return true, nil
end

-- Callback(Subject, OldLayerId, NewLayerId) right before a player or entity changes Layer.
function LayerService:OnLayerChanging(Callback: (Subject: Instance, Old: number?, New: number?) -> ()): () -> ()
	return Connect(Changing, Callback)
end

-- Callback(Subject, OldLayerId, NewLayerId) right after a player or entity changed Layer.
function LayerService:OnLayerChanged(Callback: (Subject: Instance, Old: number?, New: number?) -> ()): () -> ()
	return Connect(Changed, Callback)
end

-- Callback(Entity, LayerId, Hidden) when a shared NPC exception is added or removed.
function LayerService:OnSharedVisibilityChanged(Callback: (Entity: Instance, LayerId: number, Hidden: boolean) -> ()): () -> ()
	return Connect(SharedVisibilityChanged, Callback)
end

-- Callback(LayerId) after a Layer finished closing.
function LayerService:OnLayerDestroyed(Callback: (LayerId: number) -> ()): () -> ()
	return Connect(Destroyed, Callback)
end

function LayerService.KnitInit()
	CreateLayerState(PUBLIC, LayerUtil.PublicLayerName, true)

	for PrivateGroup in LayerUtil.PrivateGroupTemplates do
		if not PhysicsService:IsCollisionGroupRegistered(PrivateGroup) then
			PhysicsService:RegisterCollisionGroup(PrivateGroup)
		end
	end

	Players.PlayerAdded:Connect(AddPlayer)
	Players.PlayerRemoving:Connect(RemovePlayer)
	for _, Player in Players:GetPlayers() do
		AddPlayer(Player)
	end
end

function LayerService.KnitStart()
	-- Other services finish building their own collision matrix during KnitStart.
	task.defer(ConfigureCollisionGroups)

	local function RegisterNpc(Child: Instance)
		if Child:IsA("Model") and not Tracked[Child] then
			LayerService:RegisterSharedEntity(Child)
		end
	end

	local Npcs = workspace:FindFirstChild("NPCs")
	if Npcs then
		Npcs.ChildAdded:Connect(RegisterNpc)
		for _, Child in Npcs:GetChildren() do
			RegisterNpc(Child)
		end
	end

	local FaceHeads = workspace:FindFirstChild("FaceHeadFolder")
	if FaceHeads then
		FaceHeads.ChildAdded:Connect(LinkFaceHead)
		for _, Child in FaceHeads:GetChildren() do
			LinkFaceHead(Child)
		end
	end
end

return LayerService
