local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

--[[
	Presentation side of the Layer system. LayerService decides who belongs where and replicates it
	through attributes; this controller only hides what the local player's Layer cannot see and
	restores it when that changes.

	Everything reacts to signals (tags, attributes, new descendants, streaming), never to a per-frame
	scan. Hiding uses local-only properties wherever they exist, so the replicated state of an
	instance is never overwritten and other controllers that drive Transparency keep working.
]]
local LayerController = Knit.CreateController({ Name = "LayerController" })

type Rule = {
	Class: string,
	Property: string,
	Value: any,
	-- Replicated properties can be written again by the server or by another controller while hidden.
	Watch: boolean?,
}

type EntityState = {
	Entity: Instance,
	Hidden: boolean,
	Saved: { [Instance]: { [string]: any } },
	Watchers: { [Instance]: { RBXScriptConnection } },
	RootConnections: { [Instance]: { RBXScriptConnection } },
	Connections: { RBXScriptConnection },
}

type Listener = (...any) -> ()

local LocalPlayer = Players.LocalPlayer
local AudioController
local BUBBLE_ANCHOR_NAME = "LayerBubbleAnchor"
local HIDDEN_BUBBLE_OFFSET = Vector3.new(0, -10000, 0)
local HEAD_BUBBLE_CLEARANCE = 0.25
local ROOT_BUBBLE_CLEARANCE = 1

local Rules: { Rule } = {
	{ Class = "BasePart", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "BasePart", Property = "CastShadow", Value = false },
	{ Class = "Decal", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "ParticleEmitter", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "Beam", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "Trail", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "Fire", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "Smoke", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "Sparkles", Property = "LocalTransparencyModifier", Value = 1 },
	{ Class = "Light", Property = "Brightness", Value = 0, Watch = true },
	{ Class = "BillboardGui", Property = "PlayerToHideFrom", Value = LocalPlayer, Watch = true },
	{ Class = "SurfaceGui", Property = "Enabled", Value = false, Watch = true },
	{ Class = "Highlight", Property = "Enabled", Value = false, Watch = true },
	{ Class = "ProximityPrompt", Property = "MaxActivationDistance", Value = 0, Watch = true },
	{ Class = "AudioPlayer", Property = "Volume", Value = 0, Watch = true },
}

local States: { [Instance]: EntityState } = {}
local LinkedOwners: { [Instance]: Instance } = {}
local BubbleAnchors: { [Instance]: Attachment } = {}
local LocalLayer = LayerUtil.PublicLayerId

local VisibilityListeners: { Listener } = {}
local LocalLayerListeners: { Listener } = {}

local function Connect(Listeners: { Listener }, Callback: Listener): () -> ()
	table.insert(Listeners, Callback)

	return function()
		local Index = table.find(Listeners, Callback)
		if Index then
			table.remove(Listeners, Index)
		end
	end
end

local function Fire(Listeners: { Listener }, ...: any)
	for _, Callback in table.clone(Listeners) do
		task.spawn(Callback, ...)
	end
end

local function Disconnect(Connections: { RBXScriptConnection })
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	table.clear(Connections)
end

local function Override(State: EntityState?, Rule: Rule, Object: Instance)
	local Target = Object :: any
	if not State then
		Target[Rule.Property] = Rule.Value
		return
	end

	local Saved = State.Saved[Object] or {}
	State.Saved[Object] = Saved
	if Saved[Rule.Property] ~= nil then
		return
	end
	Saved[Rule.Property] = { Value = Target[Rule.Property] }
	Target[Rule.Property] = Rule.Value

	if not Rule.Watch then
		return
	end

	local Watchers = State.Watchers[Object] or {}
	State.Watchers[Object] = Watchers
	table.insert(Watchers, Object:GetPropertyChangedSignal(Rule.Property):Connect(function()
		local Current = Target[Rule.Property]
		if State.Hidden and Current ~= Rule.Value then
			Saved[Rule.Property] = { Value = Current }
			Target[Rule.Property] = Rule.Value
		end
	end))
end

local function ApplyRules(State: EntityState?, Object: Instance)
	for _, Rule in Rules do
		if Object:IsA(Rule.Class) then
			Override(State, Rule, Object)
		end
	end
end

local function Forget(State: EntityState, Object: Instance)
	State.Saved[Object] = nil

	local Watchers = State.Watchers[Object]
	if Watchers then
		Disconnect(Watchers)
		State.Watchers[Object] = nil
	end
end

local function HideTree(State: EntityState?, Root: Instance)
	ApplyRules(State, Root)
	for _, Rule in Rules do
		for _, Object in Root:QueryDescendants(Rule.Class) do
			Override(State, Rule, Object)
		end
	end
end

local function HideRoot(State: EntityState, Root: Instance)
	if State.RootConnections[Root] then
		return
	end

	State.RootConnections[Root] = {
		Root.DescendantAdded:Connect(function(Object: Instance)
			ApplyRules(State, Object)
		end),
		Root.DescendantRemoving:Connect(function(Object: Instance)
			Forget(State, Object)
		end),
	}
	HideTree(State, Root)
end

local function Restore(State: EntityState)
	for _, Connections in State.RootConnections do
		Disconnect(Connections)
	end
	table.clear(State.RootConnections)

	for _, Watchers in State.Watchers do
		Disconnect(Watchers)
	end
	table.clear(State.Watchers)

	for Object, Saved in State.Saved do
		for Property, Original in Saved do
			(Object :: any)[Property] = Original.Value
		end
	end
	table.clear(State.Saved)
end

local function GetRoots(State: EntityState): { Instance }
	local Roots: { Instance } = { State.Entity }
	for Linked, Owner in LinkedOwners do
		if Owner == State.Entity then
			table.insert(Roots, Linked)
		end
	end
	return Roots
end

local function GetBubbleOffset(Part: BasePart, Hidden: boolean): Vector3
	if Hidden then
		return HIDDEN_BUBBLE_OFFSET
	end

	local Clearance = if Part.Name == "Head" then HEAD_BUBBLE_CLEARANCE else ROOT_BUBBLE_CLEARANCE
	return Vector3.yAxis * (Part.Size.Y / 2 + Clearance)
end

local function SetHidden(State: EntityState, Hidden: boolean)
	if State.Hidden == Hidden then
		return
	end
	State.Hidden = Hidden

	local BubbleAnchor = BubbleAnchors[State.Entity]
	local BubblePart = BubbleAnchor and BubbleAnchor.Parent
	if BubbleAnchor and BubblePart and BubblePart:IsA("BasePart") then
		BubbleAnchor.Position = GetBubbleOffset(BubblePart, Hidden)
	end

	if Hidden then
		for _, Root in GetRoots(State) do
			HideRoot(State, Root)
		end
	else
		Restore(State)
	end

	AudioController:SetSourceVisible(State.Entity, not Hidden)
	Fire(VisibilityListeners, State.Entity, not Hidden)
end

local function Refresh(State: EntityState)
	local Visible = State.Entity == LocalPlayer.Character or LayerUtil.CanLayerSee(LocalLayer, State.Entity)
	SetHidden(State, not Visible)
end

local function Track(Entity: Instance)
	if States[Entity] then
		return
	end

	local State: EntityState = {
		Entity = Entity,
		Hidden = false,
		Saved = {},
		Watchers = {},
		RootConnections = {},
		Connections = {},
	}
	States[Entity] = State

	for _, Attribute in { LayerUtil.LayerAttribute, LayerUtil.SharedAttribute, LayerUtil.HiddenAttribute } do
		table.insert(State.Connections, Entity:GetAttributeChangedSignal(Attribute):Connect(function()
			Refresh(State)
		end))
	end
	Refresh(State)
end

-- Runs when the entity is destroyed, streamed out or taken out of the world.
local function Untrack(Entity: Instance)
	local State = States[Entity]
	if not State then
		return
	end

	States[Entity] = nil
	State.Hidden = false
	Restore(State)
	Disconnect(State.Connections)
end

local function AttachLinked(Linked: Instance, Owner: Instance?)
	local Entity = Owner and LayerUtil.FindEntity(Owner)
	if not Entity or not Linked:IsDescendantOf(game) then
		return
	end

	LinkedOwners[Linked] = Entity
	Track(Entity)

	local State = States[Entity]
	if State and State.Hidden then
		HideRoot(State, Linked)
	end
end

local function TrackLinked(Linked: Instance)
	local Link = Linked:FindFirstChild(LayerUtil.OwnerLinkName)
	if not Link or not Link:IsA("ObjectValue") then
		return
	end

	-- The owner can stream in after the instance that points to it.
	Link.Changed:Connect(function(Owner: Instance?)
		AttachLinked(Linked, Owner)
	end)
	AttachLinked(Linked, Link.Value)
end

local function UntrackLinked(Linked: Instance)
	local Entity = LinkedOwners[Linked]
	local State = Entity and States[Entity]
	LinkedOwners[Linked] = nil
	if not State then
		return
	end

	local Connections = State.RootConnections[Linked]
	if Connections then
		Disconnect(Connections)
		State.RootConnections[Linked] = nil
	end
	for Object in State.Saved do
		if Object == Linked or Object:IsDescendantOf(Linked) then
			Forget(State, Object)
		end
	end
end

local function RefreshAll()
	for _, State in States do
		Refresh(State)
	end
end

local function UpdateLocalLayer()
	local Old = LocalLayer
	LocalLayer = LayerUtil.GetReplicatedLayer(LocalPlayer) or LayerUtil.PublicLayerId
	if LocalLayer == Old then
		return
	end

	RefreshAll()
	Fire(LocalLayerListeners, LocalLayer, Old)
end

local function WatchPlayer(Player: Player)
	local function TrackCharacter(Character: Model)
		Track(Character)

		local function UpdateBubbleAnchor()
			local Head = Character:FindFirstChild("Head")
			local Part = if Head and Head:IsA("BasePart") then Head else Character.PrimaryPart
			local Anchor = BubbleAnchors[Character]
			if Anchor and (not Part or Anchor.Parent ~= Part) then
				Anchor:Destroy()
				BubbleAnchors[Character] = nil
				Anchor = nil
			end
			if not Part or Anchor then
				return
			end

			local Hidden = Character ~= LocalPlayer.Character and not LayerUtil.CanLayerSee(LocalLayer, Character)
			Anchor = Instance.new("Attachment")
			Anchor.Name = BUBBLE_ANCHOR_NAME
			Anchor.Position = GetBubbleOffset(Part, Hidden)
			Anchor.Parent = Part
			BubbleAnchors[Character] = Anchor
		end

		local function OnCharacterPartChanged(Child: Instance)
			if Child.Name == "Head" and Child:IsA("BasePart") then
				UpdateBubbleAnchor()
			end
		end

		Character:GetPropertyChangedSignal("PrimaryPart"):Connect(UpdateBubbleAnchor)
		Character.ChildAdded:Connect(OnCharacterPartChanged)
		Character.ChildRemoved:Connect(OnCharacterPartChanged)
		UpdateBubbleAnchor()
		Character.Destroying:Connect(function()
			BubbleAnchors[Character] = nil
			Untrack(Character)
		end)
	end

	-- A character follows its Player's Layer, which can replicate before or after the model.
	Player:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(function()
		local State = Player.Character and States[Player.Character]
		if State then
			Refresh(State)
		end
	end)

	Player.CharacterAdded:Connect(TrackCharacter)
	if Player.Character then
		TrackCharacter(Player.Character)
	end
end

-- Layer the local player is in.
function LayerController:GetLocalLayer(): number
	return LocalLayer
end

-- Whether the local player's Layer can see Target. Accepts any descendant of an entity; scenery
-- and instances that are not layered are always visible.
function LayerController:CanSee(Target: Instance): boolean
	return LayerUtil.CanLayerSee(LocalLayer, Target)
end

function LayerController:IsHidden(Target: Instance): boolean
	return not self:CanSee(Target)
end

-- Hides an instance that belongs to no entity, such as an effect still playing from a Layer the
-- player just left. It is not restored: use it only for short-lived instances.
function LayerController:HideDetached(Root: Instance)
	HideTree(nil, Root)
end

-- Callback(Entity, Visible) when an entity becomes hidden or visible for the local player.
function LayerController:OnVisibilityChanged(Callback: (Entity: Instance, Visible: boolean) -> ()): () -> ()
	return Connect(VisibilityListeners, Callback)
end

-- Callback(NewLayerId, OldLayerId) when the local player changes Layer.
function LayerController:OnLocalLayerChanged(Callback: (New: number, Old: number) -> ()): () -> ()
	return Connect(LocalLayerListeners, Callback)
end

function LayerController.KnitInit()
	AudioController = Knit.GetController("AudioController")
end

function LayerController.KnitStart()
	LocalLayer = LayerUtil.GetReplicatedLayer(LocalPlayer) or LayerUtil.PublicLayerId
	LocalPlayer:GetAttributeChangedSignal(LayerUtil.LayerAttribute):Connect(UpdateLocalLayer)

	CollectionService:GetInstanceAddedSignal(LayerUtil.EntityTag):Connect(Track)
	CollectionService:GetInstanceRemovedSignal(LayerUtil.EntityTag):Connect(Untrack)
	for _, Entity in CollectionService:GetTagged(LayerUtil.EntityTag) do
		Track(Entity)
	end

	CollectionService:GetInstanceAddedSignal(LayerUtil.LinkedTag):Connect(TrackLinked)
	CollectionService:GetInstanceRemovedSignal(LayerUtil.LinkedTag):Connect(UntrackLinked)
	for _, Linked in CollectionService:GetTagged(LayerUtil.LinkedTag) do
		TrackLinked(Linked)
	end

	Players.PlayerAdded:Connect(WatchPlayer)
	for _, Player in Players:GetPlayers() do
		WatchPlayer(Player)
	end

	-- Native chat keeps delivering messages while the overhead bubble follows this local anchor.
	local BubbleChat = TextChatService:FindFirstChildWhichIsA("BubbleChatConfiguration")
	if BubbleChat then
		BubbleChat.AdorneeName = BUBBLE_ANCHOR_NAME
	end
end

return LayerController
