local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

-- Client only. Keeps the entities the local player cannot see out of raycasts, overlaps and target lists.
-- The hidden list is cached and rebuilt only after a Layer, tag or shared-NPC exception changes.
local LayerQuery = {}

local WATCHED_ATTRIBUTES = { LayerUtil.LayerAttribute, LayerUtil.SharedAttribute, LayerUtil.HiddenAttribute }

local Hidden: { Instance }? = nil
local HiddenSet: { [Instance]: boolean } = {}
local EntityConnections: { [Instance]: { RBXScriptConnection } } = {}
local Callbacks: { () -> () } = {}
local Notifying = false
local Watching = false

local function Notify()
	Notifying = false

	for _, Callback in table.clone(Callbacks) do
		task.spawn(Callback)
	end
end

local function Invalidate()
	Hidden = nil

	-- Several attributes change together on a Layer switch; listeners hear about it once.
	if not Notifying then
		Notifying = true
		task.defer(Notify)
	end
end

local function InvalidateIfHidden(Subject: Instance)
	if not LayerUtil.CanLocalPlayerSee(Subject) then
		Invalidate()
	end
end

local function InvalidateIfListed(Subject: Instance)
	if HiddenSet[Subject] then
		Invalidate()
	end
end

local function WatchEntity(Entity: Instance)
	if EntityConnections[Entity] then
		return
	end

	local Connections: { RBXScriptConnection } = {}
	for _, Attribute in WATCHED_ATTRIBUTES do
		table.insert(Connections, Entity:GetAttributeChangedSignal(Attribute):Connect(Invalidate))
	end
	EntityConnections[Entity] = Connections

	InvalidateIfHidden(Entity)
end

local function UnwatchEntity(Entity: Instance)
	local Connections = EntityConnections[Entity]
	if not Connections then
		return
	end

	EntityConnections[Entity] = nil
	for _, Connection in Connections do
		Connection:Disconnect()
	end

	InvalidateIfListed(Entity)
end

local function WatchPlayer(Player: Player)
	Player:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(Invalidate)
	-- A character is layered before its tag replicates.
	Player.CharacterAdded:Connect(InvalidateIfHidden)
end

local function StartWatching()
	if Watching then
		return
	end
	Watching = true

	CollectionService:GetInstanceAddedSignal(LayerUtil.EntityTag):Connect(WatchEntity)
	CollectionService:GetInstanceRemovedSignal(LayerUtil.EntityTag):Connect(UnwatchEntity)
	for _, Entity in CollectionService:GetTagged(LayerUtil.EntityTag) do
		WatchEntity(Entity)
	end

	-- A linked instance follows its owner, which is watched above.
	CollectionService:GetInstanceAddedSignal(LayerUtil.LinkedTag):Connect(InvalidateIfHidden)
	CollectionService:GetInstanceRemovedSignal(LayerUtil.LinkedTag):Connect(InvalidateIfListed)

	Players.PlayerAdded:Connect(WatchPlayer)
	for _, Player in Players:GetPlayers() do
		WatchPlayer(Player)
	end
end

local function AddIfHidden(List: { Instance }, Subject: Instance?)
	if Subject and not HiddenSet[Subject] and not LayerUtil.CanLocalPlayerSee(Subject) then
		HiddenSet[Subject] = true
		table.insert(List, Subject)
	end
end

local function Build(): { Instance }
	local List: { Instance } = {}
	table.clear(HiddenSet)

	for _, Entity in CollectionService:GetTagged(LayerUtil.EntityTag) do
		AddIfHidden(List, Entity)
	end
	for _, Linked in CollectionService:GetTagged(LayerUtil.LinkedTag) do
		AddIfHidden(List, Linked)
	end
	for _, Player in Players:GetPlayers() do
		AddIfHidden(List, Player.Character)
	end

	return List
end

-- Roots of every registered entity hidden from the local player, plus the instances linked to them
-- that live outside their hierarchy. The list is shared: do not modify it.
function LayerQuery.GetHiddenEntities(): { Instance }
	StartWatching()

	local List = Hidden or Build()
	Hidden = List

	return List
end

-- Appends the hidden entities to an exclusion list (RaycastParams/OverlapParams) and returns that list.
function LayerQuery.AppendHidden(List: { Instance }): { Instance }
	local HiddenEntities = LayerQuery.GetHiddenEntities()

	return table.move(HiddenEntities, 1, #HiddenEntities, #List + 1, List)
end

-- Runs Callback after the hidden list changed, for exclusion lists that are stored instead of rebuilt
-- on use. Returns a function that stops listening.
function LayerQuery.OnHiddenChanged(Callback: () -> ()): () -> ()
	StartWatching()
	table.insert(Callbacks, Callback)

	return function()
		local Index = table.find(Callbacks, Callback)
		if Index then
			table.remove(Callbacks, Index)
		end
	end
end

return LayerQuery
