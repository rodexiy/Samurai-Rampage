-- Run on the Studio server with LayerService and a loaded test player standing in Layer 0.
return function(Service: any, Player: Player): string
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

	local Character = assert(Player.Character, "A test character is required")
	local Root = assert(Character.PrimaryPart, "The character needs a root")
	assert(Service:GetLayer(Player) == 0, "Start this suite in Layer 0")

	local Created: { Instance } = {}
	local Checks = 0
	local function Check(Condition: any, Message: string)
		assert(Condition, Message)
		Checks += 1
	end

	local function CreateEntity(Name: string, Group: string?): (Model, BasePart)
		local Model = Instance.new("Model")
		Model.Name = Name
		local Part = Instance.new("Part")
		Part.Name = "HumanoidRootPart"
		Part.Anchored = true
		Part.CollisionGroup = Group or "Entity"
		Part.Parent = Model
		Model.PrimaryPart = Part
		table.insert(Created, Model)
		return Model, Part
	end

	local LayerA = Service:CreateLayer("  Spec A  ")
	local LayerB = Service:CreateLayer("")
	local InfoA = Service:GetLayerInfo(LayerA)
	Check(LayerA ~= LayerB and LayerA > 0 and LayerB > 0, "Layers get distinct server-generated ids")
	Check(InfoA.Name == "Spec A" and not InfoA.Permanent, "The Layer name is trimmed")
	Check(Service:GetLayerInfo(LayerB).Name == "Layer " .. LayerB, "An empty name falls back to the id")
	Check(Service:GetLayerInfo(0).Permanent, "Layer 0 is permanent")
	Check(Service:GetLayerInfo(987654) == nil, "Unknown Layers have no info")

	-- Invalid ids and permanent Layer.
	local Ok, Reason = Service:SetLayer(Player, 987654)
	Check(not Ok and typeof(Reason) == "string", "Unknown Layer ids are rejected with a reason")
	Ok, Reason = Service:SetLayer(Player, "1" :: any)
	Check(not Ok and typeof(Reason) == "string", "Non-number Layer ids are rejected")
	Ok, Reason = Service:DestroyLayer(0)
	Check(not Ok and typeof(Reason) == "string" and Service:LayerExists(0), "Layer 0 cannot be destroyed")
	Ok = Service:DestroyLayer(987654)
	Check(not Ok, "Destroying an unknown Layer fails")

	-- Public, private and temporary entities.
	local PublicMob, PublicPart = CreateEntity("SpecPublicMob")
	local PrivateMob, PrivatePart = CreateEntity("SpecPrivateMob")
	local OtherMob = CreateEntity("SpecOtherMob")
	local Scenery, SceneryPart = CreateEntity("SpecScenery", "Default")
	Check(Service:SetLayer(PublicMob, 0), "An entity can join the public world")
	Check(Service:RegisterTemporaryEntity(PrivateMob, LayerA), "A temporary entity registers before being parented")
	Check(Service:RegisterTemporaryEntity(PrivateMob, LayerA), "Registering twice is harmless")
	Check(Service:RegisterTemporaryEntity(OtherMob, LayerB), "A second Layer gets its own entity")
	Ok, Reason = Service:RegisterTemporaryEntity(CreateEntity("SpecRejected"), 0)
	Check(not Ok and typeof(Reason) == "string", "Layer 0 takes no temporary entities")

	Check(PrivateMob:HasTag(LayerUtil.EntityTag), "Entities carry the replicated tag")
	Check(PrivateMob:GetAttribute(LayerUtil.LayerAttribute) == LayerA, "Entities carry the replicated Layer")
	Check(PrivatePart.CollisionGroup == "LayerEntity", "Private entities use the private collision group")
	Check(PublicPart.CollisionGroup == "Entity", "Public entities keep the public collision group")
	Check(Service:GetLayer(PrivatePart) == LayerA, "Descendants resolve to their entity")
	Check(Service:GetLayer(SceneryPart) == nil, "Scenery has no Layer")

	Check(Service:CanSee(Player, PublicMob) and Service:CanInteract(Player, PublicPart), "Layer 0 sees the public world")
	Check(not Service:CanSee(Player, PrivateMob), "Layer 0 does not see private entities")
	Check(not Service:CanInteract(PrivateMob, OtherMob), "Different private Layers ignore each other")
	Check(not Service:CanInteract(PrivateMob, PublicMob), "Private entities ignore the public world")
	Check(Service:CanSee(Player, Scenery) and Service:CanSee(PrivateMob, Scenery), "Scenery is shared")
	Check(Service:IsVisibleToLayer(LayerA, PrivateMob) and not Service:IsVisibleToLayer(LayerB, PrivateMob),
		"A captured Layer resolves visibility")
	Check(Service:CanPlayerSee(Player, 0) and not Service:CanPlayerSee(Player, LayerA) and Service:CanPlayerSee(Player, nil),
		"Position-only sources resolve by Layer id")

	-- Linked instances outside the hierarchy.
	local Detached = Instance.new("Part")
	table.insert(Created, Detached)
	Service:AssociateInstance(Detached, PrivateMob)
	Check(Service:GetLayer(Detached) == LayerA and Detached:HasTag(LayerUtil.LinkedTag), "Linked instances follow their owner")

	-- Player transfer and gameplay blocks.
	local Changes: { string } = {}
	local StopChanging = Service:OnLayerChanging(function(Subject: Instance, Old: number?, New: number?)
		if Subject == Player then
			table.insert(Changes, string.format("changing:%s>%s:%s", tostring(Old), tostring(New), tostring(Service:GetLayer(Player))))
		end
	end)
	local StopChanged = Service:OnLayerChanged(function(Subject: Instance, Old: number?, New: number?)
		if Subject == Player then
			table.insert(Changes, string.format("changed:%s>%s:%s", tostring(Old), tostring(New), tostring(Service:GetLayer(Player))))
		end
	end)

	Player:SetAttribute("InCombat", true)
	Ok, Reason = Service:SetLayer(Player, LayerA)
	Check(not Ok and typeof(Reason) == "string" and Service:GetLayer(Player) == 0, "Combat blocks the transfer")
	Player:SetAttribute("InCombat", false)

	Check(Service:SetLayer(Player, LayerA), "The player moves to a private Layer")
	Check(Service:SetLayer(Character, LayerA), "Repeating the transfer through the character is harmless")
	Check(#Changes == 2 and Changes[1] == string.format("changing:0>%d:0", LayerA)
		and Changes[2] == string.format("changed:0>%d:%d", LayerA, LayerA), "Hooks run once, before and after the change")
	Check(Player:GetAttribute(LayerUtil.LayerAttribute) == LayerA, "The player's Layer replicates")
	Check(Character:GetAttribute(LayerUtil.LayerAttribute) == LayerA, "The character's Layer replicates")
	Check(Service:GetLayer(Root) == LayerA, "Character parts resolve to the player's Layer")
	Check(Service:ResolveCollisionGroup(Character, "Entity") == "LayerEntity", "Collision groups resolve to the private profile")
	Check(Service:ResolveCollisionGroup(Character, "ForceField") == "LayerEntity", "Every character state shares the private group")
	Check(Service:ResolveCollisionGroup(Character, "Debris") == "Debris", "Other groups are untouched")

	local State = Instance.new("Part")
	State.Parent = Character
	Service:SetCollisionGroup(State, "ForceField")
	Check(State.CollisionGroup == "LayerEntity", "State groups are private inside the Layer")
	Check(Service:SetLayer(Player, 0) and State.CollisionGroup == "ForceField", "The requested group returns with the public world")
	Check(Service:SetLayer(Player, LayerA) and State.CollisionGroup == "LayerEntity", "And is private again on the way back")
	State:Destroy()
	Check(Service:CanSee(Player, PrivateMob) and not Service:CanSee(Player, PublicMob), "The private Layer sees only itself")
	Check(not Service:CanInteract(Player, OtherMob), "Another private Layer stays hidden")
	Check(#Service:GetPlayersInLayer(LayerA) == 1 and #Service:GetObservers(PrivateMob, { Player }) == 1
		and #Service:GetObservers(PublicMob, { Player }) == 0, "Recipients are filtered by Layer")

	-- Shared NPCs and per-instance exceptions.
	local SharedNpc = CreateEntity("SpecNpc", "WanderingNpc")
	local SecondNpc = CreateEntity("SpecNpc", "WanderingNpc")
	Ok = Service:HideSharedEntityForLayer(SharedNpc, LayerA)
	Check(not Ok, "Only classified shared entities take exceptions")
	Check(Service:RegisterSharedEntity(SharedNpc) and Service:RegisterSharedEntity(SecondNpc), "NPCs classify as shared")
	Check(Service:GetLayer(SharedNpc) == nil and Service:IsShared(SharedNpc), "Shared NPCs have no Layer")
	Check(Service:CanInteract(Player, SharedNpc) and Service:CanInteract(SharedNpc, Player), "Shared NPCs serve private Layers")

	local Visibility: { string } = {}
	local StopVisibility = Service:OnSharedVisibilityChanged(function(Entity: Instance, LayerId: number, Hidden: boolean)
		table.insert(Visibility, string.format("%s:%d:%s", Entity.Name, LayerId, tostring(Hidden)))
	end)
	Check(Service:HideSharedEntityForLayer(SharedNpc, LayerA), "A shared NPC can be hidden for one Layer")
	Check(Service:HideSharedEntityForLayer(SharedNpc, LayerA) and #Visibility == 1, "Hiding twice changes nothing")
	Check(not Service:CanSee(Player, SharedNpc) and not Service:CanInteract(SharedNpc, Player), "The exception blocks both directions")
	Check(Service:CanSee(Player, SecondNpc), "The exception targets the instance, not the name")
	Check(Service:IsVisibleToLayer(0, SharedNpc) and Service:IsVisibleToLayer(LayerB, SharedNpc), "Other Layers keep the NPC")
	Check(LayerUtil.IsLayerInSet(SharedNpc:GetAttribute(LayerUtil.HiddenAttribute), LayerA), "The exception replicates")
	Check(#Service:GetLayerInfo(LayerA).HiddenShared == 1, "The Layer lists its exceptions")
	Check(Service:ShowSharedEntityForLayer(SharedNpc, LayerA) and Service:CanSee(Player, SharedNpc), "Removing it restores the NPC")
	Check(SharedNpc:GetAttribute(LayerUtil.HiddenAttribute) == nil and #Visibility == 2, "The exception is cleared")
	Check(Service:HideSharedEntityForLayer(SharedNpc, LayerA) and Service:HideSharedEntityForLayer(SecondNpc, LayerA),
		"Exceptions can be registered again")
	SecondNpc:Destroy()
	task.wait()
	Check(#Service:GetLayerInfo(LayerA).HiddenShared == 1, "A destroyed NPC drops its exception")

	-- Existing entities transferred into the Layer are restored when it closes.
	local Borrowed, BorrowedPart = CreateEntity("SpecBorrowed")
	local BorrowedShared = CreateEntity("SpecBorrowedNpc", "WanderingNpc")
	Service:RegisterSharedEntity(BorrowedShared)
	Check(Service:SetLayer(PublicMob, LayerA) and Service:SetLayer(Borrowed, LayerA) and Service:SetLayer(BorrowedShared, LayerA),
		"Existing entities can be transferred")
	Check(BorrowedPart.CollisionGroup == "LayerEntity" and not Service:IsShared(BorrowedShared), "Transfers apply the private state")

	-- Closing the Layer with everything inside.
	local Rejected = false
	local StopTransfer = Service:OnLayerChanged(function(Subject: Instance, _Old: number?, New: number?)
		if Subject == Player and New == 0 then
			local Allowed = Service:SetLayer(Player, LayerA)
			Rejected = not Allowed
		end
	end)
	local Destroyed: { number } = {}
	local StopDestroyed = Service:OnLayerDestroyed(function(LayerId: number)
		table.insert(Destroyed, LayerId)
	end)

	Check(Service:DestroyLayer(LayerA), "A Layer closes with a player inside")
	StopTransfer()
	Check(Rejected, "Transfers into a closing Layer are rejected")
	Check(Service:GetLayer(Player) == 0 and Player:GetAttribute(LayerUtil.LayerAttribute) == 0, "Players return to Layer 0")
	Check(Service:ResolveCollisionGroup(Character, "Entity") == "Entity", "The public collision profile returns")
	local Locked = not pcall(function()
		PrivateMob.Parent = workspace
	end)
	Check(Locked and Service:GetLayer(PrivateMob) == nil, "Temporary entities are destroyed and forgotten")
	Check(Service:GetLayer(PublicMob) == 0 and PublicPart.CollisionGroup == "Entity", "Public entities return to Layer 0")
	Check(Service:GetLayer(Borrowed) == nil and not Borrowed:HasTag(LayerUtil.EntityTag) and BorrowedPart.CollisionGroup == "Entity",
		"Unregistered entities return to scenery")
	Check(Service:IsShared(BorrowedShared), "Shared NPCs return to shared")
	Check(Service:CanSee(Player, SharedNpc) and SharedNpc:GetAttribute(LayerUtil.HiddenAttribute) == nil,
		"Exceptions end with the Layer")
	Check(Service:GetLayerInfo(LayerA) == nil and #Destroyed == 1 and Destroyed[1] == LayerA, "The Layer is gone")
	Ok = Service:SetLayer(Player, LayerA)
	Check(not Ok, "A destroyed Layer takes no transfers")

	-- Forced transfers ignore gameplay blocks; destroyed instances are forgotten.
	Player:SetAttribute("InCombat", true)
	Check(Service:SetLayer(Player, LayerB, true) and Service:GetLayer(Player) == LayerB, "Forced transfers skip gameplay blocks")
	Player:SetAttribute("InCombat", false)
	Check(Service:SetLayer(Player, 0), "Layer 0 is always reachable")

	local Before = #Service:GetLayerInfo(LayerB).Entities
	OtherMob:Destroy()
	task.wait()
	Check(#Service:GetLayerInfo(LayerB).Entities == Before - 1, "Destroyed entities leave the index")
	Check(Service:DestroyLayer(LayerB) and #CollectionService:GetTagged(LayerUtil.EntityTag) >= 1, "Sessions can be repeated")

	StopChanging()
	StopChanged()
	StopVisibility()
	StopDestroyed()
	for _, Item in Created do
		Item:Destroy()
	end

	return string.format("LayerService: %d checks passed", Checks)
end
