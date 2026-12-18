local Players = game:GetService("Players")

-- Shared names and rules of the Layer system. The server owns the state (LayerService) and mirrors it
-- through the attributes and tag below, which is all the client needs to resolve visibility.
local LayerUtil = {}

LayerUtil.PublicLayerId = 0
LayerUtil.PublicLayerName = "Public"

-- Tag carried by every registered entity (characters, mobs, horses, private objects, shared NPCs).
LayerUtil.EntityTag = "LayerEntity"
-- number: Layer of a Player or of a registered entity.
LayerUtil.LayerAttribute = "LayerId"
-- boolean: the entity is a shared NPC, visible from every Layer unless an exception hides it.
LayerUtil.SharedAttribute = "LayerShared"
-- string ",3,7,": Layers for which a shared entity is hidden.
LayerUtil.HiddenAttribute = "LayerHiddenFor"
-- ObjectValue placed inside an instance that lives outside its owner's hierarchy.
LayerUtil.OwnerLinkName = "LayerOwner"
-- Tag carried by those linked instances, so the client finds them without scanning.
LayerUtil.LinkedTag = "LayerLinked"

-- Public collision group -> group used while the entity is inside a private Layer. Every character
-- state shares one private group: inside a private Layer none of them collides with other bodies.
LayerUtil.PrivateCollisionGroups = {
	Entity = "LayerEntity",
	BigEntity = "LayerEntity",
	ForceField = "LayerEntity",
	Carried = "LayerEntity",
	RagdollCollider = "LayerEntity",
	HorseMount = "LayerHorseMount",
}

-- Private collision group -> public group whose collisions with the scenery it copies.
LayerUtil.PrivateGroupTemplates = {
	LayerEntity = "Entity",
	FirstMissionEntity = "Entity",
	LayerHorseMount = "HorseMount",
}

local MAX_RESOLVE_DEPTH = 64

function LayerUtil.IsPrivateCollisionGroup(Group: string): boolean
	return LayerUtil.PrivateGroupTemplates[Group] ~= nil
end

function LayerUtil.EncodeLayerSet(Set: { [number]: boolean }): string?
	local Ids: { number } = {}
	for LayerId in Set do
		table.insert(Ids, LayerId)
	end
	if #Ids == 0 then
		return nil
	end

	table.sort(Ids)
	return "," .. table.concat(Ids, ",") .. ","
end

function LayerUtil.IsLayerInSet(Encoded: string?, LayerId: number): boolean
	if not Encoded then
		return false
	end

	return string.find(Encoded, "," .. LayerId .. ",", 1, true) ~= nil
end

-- Core rule shared by server and client. A nil TargetLayer means the target is not layered (scenery).
function LayerUtil.IsVisible(ObserverLayer: number, TargetLayer: number?, Shared: boolean, HiddenForObserver: boolean): boolean
	if Shared then
		return not HiddenForObserver
	end
	if TargetLayer == nil then
		return true
	end

	return TargetLayer == ObserverLayer
end

-- Walks up from any part, accessory or linked instance to the registered entity that owns it.
function LayerUtil.FindEntity(Subject: Instance): Instance?
	local Current: Instance? = Subject
	for _ = 1, MAX_RESOLVE_DEPTH do
		if not Current or Current == workspace or Current == game then
			return nil
		end
		-- A character counts even before its tag replicates, so it never flashes on streaming in.
		if Current:HasTag(LayerUtil.EntityTag) or (Current:IsA("Model") and Players:GetPlayerFromCharacter(Current)) then
			return Current
		end

		local Link = Current:FindFirstChild(LayerUtil.OwnerLinkName)
		if Link and Link:IsA("ObjectValue") and Link.Value then
			Current = Link.Value
		else
			Current = Current.Parent
		end
	end

	return nil
end

function LayerUtil.IsShared(Entity: Instance): boolean
	return Entity:GetAttribute(LayerUtil.SharedAttribute) == true
end

-- Replicated Layer of a Player or entity. A character follows its Player, so respawns never lag behind.
function LayerUtil.GetReplicatedLayer(Subject: Instance): number?
	if Subject:IsA("Player") then
		return Subject:GetAttribute(LayerUtil.LayerAttribute) or LayerUtil.PublicLayerId
	end

	local Entity = LayerUtil.FindEntity(Subject)
	if not Entity or LayerUtil.IsShared(Entity) then
		return nil
	end

	local Owner = Entity:IsA("Model") and Players:GetPlayerFromCharacter(Entity)
	if Owner then
		return Owner:GetAttribute(LayerUtil.LayerAttribute) or LayerUtil.PublicLayerId
	end

	return Entity:GetAttribute(LayerUtil.LayerAttribute)
end

-- Client-side visibility from replicated state: can someone in ObserverLayer see Target?
function LayerUtil.CanLayerSee(ObserverLayer: number, Target: Instance): boolean
	local Entity = LayerUtil.FindEntity(Target)
	if not Entity then
		return true
	end

	local Shared = LayerUtil.IsShared(Entity)
	local Hidden = Shared and LayerUtil.IsLayerInSet(Entity:GetAttribute(LayerUtil.HiddenAttribute), ObserverLayer)
	return LayerUtil.IsVisible(ObserverLayer, LayerUtil.GetReplicatedLayer(Entity), Shared, Hidden)
end

-- Client only: can the local player see Target? Scenery and unregistered instances are always visible.
function LayerUtil.CanLocalPlayerSee(Target: Instance): boolean
	local LocalPlayer = Players.LocalPlayer
	if not LocalPlayer then
		return true
	end

	return LayerUtil.CanLayerSee(LayerUtil.GetReplicatedLayer(LocalPlayer) or LayerUtil.PublicLayerId, Target)
end

return LayerUtil
