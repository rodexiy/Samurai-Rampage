--!nocheck

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Components = script:WaitForChild("Components")
local Dependencies = script:WaitForChild("Dependencies")

local CeiveImOverlay = require(Dependencies:WaitForChild("CeiveImOverlay"))
local Config = require(Dependencies:WaitForChild("Config"))
local Frustum = require(Dependencies:WaitForChild("Frustum"))
local Utilities = require(Dependencies:WaitForChild("Utilities"))
local ImOverlay

local BoneClass = require(Components:WaitForChild("Bone"))
local BoneTreeClass = require(Components:WaitForChild("BoneTree"))
local ColliderObjectClass = require(Components:WaitForChild("Collision"):WaitForChild("ColliderObject"))

local ActorRuntime = Dependencies:WaitForChild("Runtime")

-- Objects with this tag are simulated
local TAG = "SmartBone"

-- Marks the tail bones SmartBone creates at the end of each chain.
local TAIL_ATTRIBUTE = "SmartBoneTail"

-- Reused for every frustum test instead of a new table per tree per frame
local FrustumObject = { CFrame = CFrame.identity, Size = Vector3.zero }

-- Set by a worker once it can receive messages
local WORKER_READY_ATTRIBUTE = "Ready"

type IWorker = {
	Actor: Actor,
	-- Bones of the objects assigned to the worker
	Weight: number,
}

local Pool: { IWorker }? = nil
local PoolFolder: Folder? = nil

-- Attribute of the pool folder holding the current key of Config.QUALITY_LEVELS
local QUALITY_ATTRIBUTE = "Quality"

-- Attribute of the pool folder counting the Starts. Workers ignore objects sent by a Start that has since stopped:
-- those messages can still be queued when Stop runs, and the bones may be gone by the time they arrive.
local GENERATION_ATTRIBUTE = "Generation"

local function CopyPasteAttributes(Object1: BasePart, Object2: BasePart)
	for k, v in Object1:GetAttributes() do
		Object2:SetAttribute(k, v)
	end
end

export type IBoneTree = BoneTreeClass.IBoneTree
export type IBone = BoneClass.IBone
export type IColliderObject = ColliderObjectClass.IColliderObject
export type IColliderTable = ColliderObjectClass.IColliderTable

type ImOverlay = {
	Begin: (Text: string, BackgroundColor: Color3?, TextColor: Color3?) -> (),
	End: () -> (),
	Text: (Text: string, BackgroundColor: Color3?, TextColor: Color3?) -> (),
}

type bool = boolean

local SB_INDENT_LOG = Utilities.SB_INDENT_LOG
local SB_UNINDENT_LOG = Utilities.SB_UNINDENT_LOG
-- local SB_ASSERT_CB = Utilities.SB_ASSERT_CB
local SB_VERBOSE_LOG = Utilities.SB_VERBOSE_LOG
local SB_VERBOSE_WARN = Utilities.SB_VERBOSE_WARN
-- local SB_VERBOSE_ERROR = Utilities.SB_VERBOSE_ERROR

--- @class SmartBone
--- Root for all SmartBone objects.

--- @within SmartBone
--- @readonly
--- @prop ID string
--- Unique ID of the root object

--- @within SmartBone
--- @prop BoneTrees table
--- Table of all bone trees under this root

--- @within SmartBone
--- @prop ColliderObjects table
--- Table of all colliders assigned to this root

local Class = {}
Class.__index = Class

--- @within SmartBone
--- @return SmartBone
function Class.new()
	local self = setmetatable({
		ID = HttpService:GenerateGUID(false),
		BoneTrees = {},
		ColliderObjects = {},
	}, Class)

	return self
end

-- Private Functions

--- @private
--- @within SmartBone
--- @param BoneTree table
--- @param BoneObject Bone
--- @param ParentIndex number
--- @param HeirarchyLength number
--- :::caution Caution:
--- Private Functions can change syntax at any time without warning. Only use these if you're prepared to fix any issues that arise.
--- :::
--- Used to add a bone to the provided bone tree
function Class:m_AppendBone(BoneTree: IBoneTree, BoneObject: Bone, ParentIndex: number, HeirarchyLength: number)
	local Settings = Utilities.GatherBoneSettings(BoneObject)
	local Bone: IBone = BoneClass.new(BoneObject, BoneTree.Root, BoneTree.RootPart)

	for k, v in Settings do
		-- "¬" represents a nil value
		Bone[k] = (v ~= "¬") and v or nil
	end

	local ParentBone = BoneTree.Bones[ParentIndex]

	if ParentIndex > 0 then
		local BoneLength = (ParentBone.Position - Bone.Position).Magnitude
		Bone.FreeLength = BoneLength
		Bone.Weight = BoneLength * 0.7 -- Why 0.7?
		Bone.HeirarchyLength = HeirarchyLength

		ParentBone.HasChild = true
	end

	if HeirarchyLength <= BoneTree.Settings.AnchorDepth then
		SB_VERBOSE_LOG("Anchoring bone")
		Bone.Anchored = true
	end

	Bone.ParentIndex = ParentIndex

	table.insert(BoneTree.Bones, Bone)
end

--- @private
--- @within SmartBone
--- @param RootPart BasePart
--- @param RootBone Bone
--- :::caution Caution:
--- Private Functions can change syntax at any time without warning. Only use these if you're prepared to fix any issues that arise.
--- :::
--- Creates a bone tree from the RootPart and RootBone and then adds all child bones via m_AppendBone
function Class:m_CreateBoneTree(RootPart: BasePart, RootBone: Bone)
	local Settings = Utilities.GatherObjectSettings(RootPart)
	local BoneTree = BoneTreeClass.new(RootBone, RootPart)

	BoneTree.Settings = Settings

	SB_VERBOSE_LOG(`Creating bone tree {RootPart.Name}; {RootBone.Name}`)
	SB_INDENT_LOG()

	local function AddChildren(Bone, ParentIndex, HeirarchyLength)
		SB_VERBOSE_LOG(`Adding bone: {Bone.Name}; {ParentIndex}; {HeirarchyLength}`)
		SB_INDENT_LOG()
		local IsLeaf = true
		local TailBone

		for _, Child in Bone:GetChildren() do
			-- Tails from an earlier Start (or copied from a cloned template) are reused, not simulated as real bones.
			if Child:IsA("Bone") and Child:GetAttribute(TAIL_ATTRIBUTE) then
				TailBone = Child
				continue
			end

			IsLeaf = false

			if Child:IsA("Bone") then
				self:m_AppendBone(BoneTree, Child, ParentIndex, HeirarchyLength)

				AddChildren(Child, #BoneTree.Bones, HeirarchyLength + 1)
			end
		end

		if IsLeaf then -- Add tail bone for transform calculations
			SB_VERBOSE_LOG(`Adding tail bone`)
			local Parent = Bone.Parent
			local ParentWorldPosition = Parent:IsA("Bone") and Parent.WorldPosition or Parent.Position

			local Start = Bone.WorldCFrame + (Bone.WorldCFrame.UpVector.Unit * (Bone.WorldPosition - ParentWorldPosition).Magnitude)

			if not TailBone then
				TailBone = Instance.new("Bone")
				TailBone.Name = Bone.Name .. "_Tail"
				CopyPasteAttributes(Bone, TailBone)
				TailBone:SetAttribute(TAIL_ATTRIBUTE, true)
				TailBone.Parent = Bone
			end

			TailBone.WorldCFrame = Start

			self:m_AppendBone(BoneTree, TailBone, #BoneTree.Bones, HeirarchyLength)
		end

		SB_UNINDENT_LOG()
	end

	self:m_AppendBone(BoneTree, RootBone, 0, 0)

	AddChildren(RootBone, 1, 1)

	table.insert(self.BoneTrees, BoneTree)

	SB_UNINDENT_LOG()
end

--- @private
--- @within SmartBone
--- :::caution Caution:
--- Private Functions can change syntax at any time without warning. Only use these if you're prepared to fix any issues that arise.
--- :::
--- Updates the view frustum used for optimization
function Class:m_UpdateViewFrustum(Planes: { CFrame })
	for _, BoneTree in self.BoneTrees do
		FrustumObject.CFrame = BoneTree.BoundingBoxCFrame
		FrustumObject.Size = BoneTree.BoundingBoxSize
		BoneTree.InView = Frustum.ObjectInFrustum(FrustumObject, table.unpack(Planes, 1, 9))
	end
end

function Class:m_CleanColliders()
	-- Backwards, so removing one does not skip the next
	for i = #self.ColliderObjects, 1, -1 do
		local ColliderObject = self.ColliderObjects[i]

		if #ColliderObject.Colliders == 0 or ColliderObject.Destroyed == true then
			SB_VERBOSE_WARN(`Deleting Collider Object`)
			SB_INDENT_LOG()
			ColliderObject:Destroy()
			SB_UNINDENT_LOG()
			table.remove(self.ColliderObjects, i)
		end
	end
end

--- @private
--- @within SmartBone
--- @param BoneTree table
--- @param Delta number
--- @param Quality table -- One of Config.QUALITY_LEVELS
--- @return boolean -- True when the bones changed and must be written in serial
--- :::caution Caution:
--- Private Functions can change syntax at any time without warning. Only use these if you're prepared to fix any issues that arise.
--- :::
--- Updates the provided bone tree with all optimizations. Parallel safe.
function Class:m_UpdateBoneTree(BoneTree: IBoneTree, Delta: number, Quality): boolean
	-- Bones taken out of the object, like RemoveBones does, cannot be simulated
	if not BoneTree.Root:IsDescendantOf(BoneTree.RootPart) then
		BoneTree.Destroyed = true
		return false
	end

	BoneTree:UpdateObject(Delta, Quality)

	if BoneTree:ShouldSkip() then
		-- Already reset to rest: nothing to do until it is back in view and range
		if BoneTree.Resting then
			BoneTree:UpdateBoundingBox(false)
			return false
		end

		local AlreadySkipped = BoneTree.FirstSkipUpdate

		BoneTree:PreUpdate()
		BoneTree:SkipUpdate()
		BoneTree.Resting = true

		-- The first skip writes the bones back to rest once
		if AlreadySkipped then
			return false
		end

		BoneTree:PrepareApply()

		return true
	end

	BoneTree:PreUpdate()

	if BoneTree.Resting then
		-- The bones may have moved with the root part while the tree was skipped
		BoneTree:Resync()
		BoneTree.Resting = false
	end

	local UpdateHz = 1 / BoneTree.UpdateRate
	local Steps = 0

	BoneTree.AccumulatedDelta += Delta
	while BoneTree.AccumulatedDelta > UpdateHz do
		-- After a hitch, drop the backlog instead of simulating it all in one frame
		if Steps >= Config.MAX_SUBSTEPS then
			BoneTree.AccumulatedDelta %= UpdateHz
			break
		end

		BoneTree.AccumulatedDelta -= UpdateHz
		Steps += 1

		BoneTree:StepPhysics(UpdateHz)
		BoneTree:Constrain(self.ColliderObjects)
	end

	if Steps == 0 then
		return false
	end

	-- Every substep starts from the same written bone CFrames, so solving once after the last one is enough
	BoneTree:SolveTransform(UpdateHz)
	BoneTree:PrepareApply()

	return true
end

-- Public Functions

--- @within SmartBone
--- @param Object BasePart
--- Loads the provided object
function Class:LoadObject(Object: BasePart)
	local RootAttribute = Object:GetAttribute("Roots")

	if not RootAttribute then
		warn(`[SmartBone2::LoadObject] Cannot load an object with no roots defined {Object.Name}`)
		return
	end

	local RootNames = RootAttribute:split(",")
	local Bones = {}

	-- Gather bones into table indexed with name
	for _, Descendant in Object:GetDescendants() do
		if not Descendant:IsA("Bone") then
			continue
		end

		if Bones[Descendant.Name] then
			warn(`[SmartBone2::LoadObject] Duplicate bones of name: {Descendant.Name} in RootPart: {Object.Name}`)
			continue
		end

		Bones[Descendant.Name] = Descendant
	end

	-- Create bone trees
	for _, Name in RootNames do
		local RootBone = Bones[Name]
		if not RootBone then
			warn(`[SmartBone2::LoadObject] Couldn't find Root Bone of name: {Name} in RootPart: {Object.Name}`)
			continue
		end

		self:m_CreateBoneTree(Object, RootBone)
	end
end

--- @within SmartBone
--- @param ColliderModule ModuleScript
--- @param Object BasePart
--- Loads the provided collider module onto the provided object
function Class:LoadColliderModule(ColliderModule: ModuleScript, Object: BasePart)
	assert(ColliderModule, "[SmartBone2::LoadColliderModule] No collider module passed in")

	local RawColliderData = require(ColliderModule)
	local ColliderData = HttpService:JSONDecode(RawColliderData)

	local ColliderObject = ColliderObjectClass.new(ColliderData, Object)

	table.insert(self.ColliderObjects, ColliderObject)
end

--- @within SmartBone
--- @param ColliderData table
--- @param Object BasePart
--- Loads the raw collider data onto the provided object
function Class:LoadRawCollider(ColliderData: IColliderTable, Object: BasePart)
	local ColliderObject = ColliderObjectClass.new(ColliderData, Object)

	table.insert(self.ColliderObjects, ColliderObject)
end

--- @within SmartBone
--- Resets all bone trees to their rest position
function Class:SkipUpdate()
	debug.profilebegin("SmartBone2::SkipUpdate")
	for _, BoneTree in self.BoneTrees do
		BoneTree:SkipUpdate()
	end
	debug.profileend()
end

--- @within SmartBone
--- @param Delta number
--- @param Planes {CFrame} -- The 9 values from Frustum.GetCFrames, shared by every root of a worker
--- @param Pending {BoneTree} -- Trees whose bones changed are added here, to be written with ApplyTransform in serial
--- @param Quality table -- One of Config.QUALITY_LEVELS
--- @return boolean -- True when Cleanup must run in serial
--- Simulates every bone tree of the root. Parallel safe, never switches to serial.
function Class:StepParallel(Delta: number, Planes: { CFrame }, Pending: { IBoneTree }, Quality): boolean
	if Delta <= 0 then
		SB_VERBOSE_WARN("DeltaTime is zero or sub zero, not updating.")
		return false
	end

	local NeedsCleanup = false

	self:m_UpdateViewFrustum(Planes)

	for _, ColliderObject in self.ColliderObjects do
		if ColliderObject.Destroyed or #ColliderObject.Colliders == 0 then
			NeedsCleanup = true
			continue
		end

		ColliderObject:Step()
	end

	for _, BoneTree in self.BoneTrees do
		if BoneTree.Destroyed then
			NeedsCleanup = true
			continue
		end

		if self:m_UpdateBoneTree(BoneTree, Delta, Quality) then
			table.insert(Pending, BoneTree)
		end
	end

	return NeedsCleanup
end

--- @within SmartBone
--- @return boolean -- True when the root has no bone trees left
--- Removes destroyed bone trees and colliders. Serial only.
function Class:Cleanup(): boolean
	for i = #self.BoneTrees, 1, -1 do
		local BoneTree = self.BoneTrees[i]

		if BoneTree.Destroyed then
			BoneTree:Destroy()
			table.remove(self.BoneTrees, i)
		end
	end

	self:m_CleanColliders()

	return #self.BoneTrees == 0
end

--- @client
--- @within SmartBone
--- @param DRAW_COLLIDERS boolean
--- @param DRAW_CONTACTS boolean
--- @param DRAW_PHYSICAL_BONE boolean
--- @param DRAW_BONE boolean
--- @param DRAW_AXIS_LIMITS boolean
--- @param DRAW_ROOT_PART boolean
--- @param DRAW_FILL_COLLIDERS boolean
--- @param DRAW_COLLIDER_INFLUENCE boolean
--- @param DRAW_COLLIDER_AWAKE boolean
--- @param DRAW_COLLIDER_BROADPHASE boolean
--- @param DRAW_BOUNDING_BOX boolean
--- @param DRAW_ROTATION_LIMITS boolean
--- @param DRAW_ACCELERATION_INFO boolean
--- Draws the debug gizmos
function Class:DrawDebug(
	DRAW_COLLIDERS: bool,
	DRAW_CONTACTS: bool,
	DRAW_PHYSICAL_BONE: bool,
	DRAW_BONE: bool,
	DRAW_AXIS_LIMITS: bool,
	DRAW_ROOT_PART: bool,
	DRAW_FILL_COLLIDERS: bool,
	DRAW_COLLIDER_INFLUENCE: bool,
	DRAW_COLLIDER_AWAKE: bool,
	DRAW_COLLIDER_BROADPHASE: bool,
	DRAW_BOUNDING_BOX: bool,
	DRAW_ROTATION_LIMITS: bool,
	DRAW_ACCELERATION_INFO: bool
)
	for _, BoneTree in self.BoneTrees do
		BoneTree:DrawDebug(
			DRAW_CONTACTS,
			DRAW_PHYSICAL_BONE,
			DRAW_BONE,
			DRAW_AXIS_LIMITS,
			DRAW_ROOT_PART,
			DRAW_BOUNDING_BOX,
			DRAW_ROTATION_LIMITS,
			DRAW_ACCELERATION_INFO
		)
	end

	if DRAW_COLLIDERS then
		for _, ColliderObject in self.ColliderObjects do
			ColliderObject:DrawDebug(DRAW_FILL_COLLIDERS, DRAW_COLLIDER_INFLUENCE, DRAW_COLLIDER_AWAKE, DRAW_COLLIDER_BROADPHASE)
		end
	end
end

--- @client
--- @within SmartBone
--- @param Overlay ImOverlay
--- Draws the debug overlay
function Class:DrawOverlay(Overlay: ImOverlay)
	if not Config.DEBUG_OVERLAY_ENABLED then
		return
	end

	local INSTANCE_BACKGROUND_COLOR = Color3.new(1.000000, 0.431373, 0.713725)
	local INSTANCE_TEXT_COLOR = Color3.new(1, 1, 1)
	local ROOT_BACKGROUND_COLOR = Color3.new(0.486275, 0.431373, 1.000000)
	local ROOT_TEXT_COLOR = Color3.new(1, 1, 1)

	Overlay.Begin(`SmartBone Instance ID: {self.ID}`, INSTANCE_BACKGROUND_COLOR, INSTANCE_TEXT_COLOR)
	Overlay.Text(`Frame Counter: {shared.FrameCounter}`)

	if Config.DEBUG_OVERLAY_TREE then
		for i, BoneTree in self.BoneTrees do
			if Config.DEBUG_OVERLAY_MAX_TREES > 0 then
				if Config.DEBUG_OVERLAY_TREE_OFFSET + Config.DEBUG_OVERLAY_MAX_TREES <= i then
					break
				end
			end

			if Config.DEBUG_OVERLAY_TREE_OFFSET > i then
				continue
			end

			Overlay.Begin(`Bone Tree {i}`, ROOT_BACKGROUND_COLOR, ROOT_TEXT_COLOR)
			BoneTree:DrawOverlay(Overlay)
			Overlay.End()
		end
	end

	Overlay.End()
end

--- @within SmartBone
--- Destroys the root and all its children, putting the bones back at rest. Serial only.
function Class:Destroy()
	SB_VERBOSE_LOG("Deleting SmartBone Object")

	for _, BoneTree in self.BoneTrees do
		BoneTree:Destroy()
	end

	for _, ColliderObject in self.ColliderObjects do
		ColliderObject:Destroy()
	end

	setmetatable(self, nil)
end

--- @private
--- Creates the actor pool once. It survives Stop, idle, so Start can reuse it.
local function GetPool(PlayerScripts: Instance): ({ IWorker }, Folder)
	if Pool then
		return Pool, PoolFolder
	end

	local ActorFolder = Instance.new("Folder")
	ActorFolder.Name = "SmartBone-Actors"
	ActorFolder.Parent = PlayerScripts
	PoolFolder = ActorFolder

	Pool = {}

	for Index = 1, Config.ACTOR_POOL_SIZE do
		local Actor = Instance.new("Actor")
		Actor.Name = `SmartBone Worker {Index}`

		-- The worker requires the module through this value, so no setup message can be missed
		local ModuleValue = Instance.new("ObjectValue")
		ModuleValue.Name = "SmartBoneModule"
		ModuleValue.Value = script
		ModuleValue.Parent = Actor

		local Runtime = ActorRuntime:Clone()
		Runtime.Parent = Actor
		Runtime.Enabled = true

		Actor.Parent = ActorFolder

		table.insert(Pool, { Actor = Actor, Weight = 0 })
	end

	return Pool, ActorFolder
end

--- @private
--- Yields until the worker has bound its message handlers
local function WaitUntilReady(Worker: IWorker)
	if not Worker.Actor:GetAttribute(WORKER_READY_ATTRIBUTE) then
		Worker.Actor:GetAttributeChangedSignal(WORKER_READY_ATTRIBUTE):Wait()
	end
end

--- @private
--- The worker simulating the fewest bones
local function GetLightestWorker(Workers: { IWorker }): IWorker
	local Lightest = Workers[1]

	for _, Worker in Workers do
		if Worker.Weight < Lightest.Weight then
			Lightest = Worker
		end
	end

	return Lightest
end

--- @private
--- Calls OnEnter for every BasePart with the SmartBone tag once it is in the workspace, now or later, and OnLeave
--- when an entered one is untagged or leaves the DataModel. Templates kept in storage are never on screen, so they
--- only enter when they reach the workspace. Returns a function that stops watching.
local function WatchTaggedObjects(OnEnter: (BasePart) -> (), OnLeave: (BasePart) -> ()): () -> ()
	local Stopped = false
	local Entered: { [BasePart]: true } = {}
	local Waiting: { [BasePart]: RBXScriptConnection } = {}
	local Connections: { RBXScriptConnection } = {}

	local function TryEnter(Object: Instance)
		if Stopped or not Object:IsA("BasePart") or Entered[Object] or Waiting[Object] then
			return
		end

		if Object:IsDescendantOf(workspace) then
			Entered[Object] = true
			OnEnter(Object)
			return
		end

		Waiting[Object] = Object.AncestryChanged:Connect(function()
			if not Object:IsDescendantOf(workspace) then
				return
			end

			Waiting[Object]:Disconnect()
			Waiting[Object] = nil
			TryEnter(Object)
		end)
	end

	table.insert(Connections, CollectionService:GetInstanceAddedSignal(TAG):Connect(TryEnter))

	-- Removed from the DataModel (destroyed, streamed out) or untagged
	table.insert(
		Connections,
		CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(Object: Instance)
			local Connection = Waiting[Object]
			if Connection then
				Connection:Disconnect()
				Waiting[Object] = nil
			end

			if Entered[Object] then
				Entered[Object] = nil
				OnLeave(Object)
			end
		end)
	)

	-- The objects already tagged are spread over a few frames
	task.spawn(function()
		for Index, Object in CollectionService:GetTagged(TAG) do
			if Stopped then
				return
			end

			TryEnter(Object)

			if Index % Config.SETUP_BATCH_SIZE == 0 then
				task.wait()
			end
		end
	end)

	return function()
		Stopped = true

		for _, Connection in Connections do
			Connection:Disconnect()
		end

		for _, Connection in Waiting do
			Connection:Disconnect()
		end

		table.clear(Connections)
		table.clear(Waiting)
		table.clear(Entered)
	end
end

--- @client
--- @within SmartBone
--- @param Quality string? -- A key of Config.QUALITY_LEVELS, Config.DEFAULT_QUALITY when nil
--- @return {Stop: () -> (), SetQuality: (Quality: string) -> ()}
--- Collects all SmartBone objects and SmartBone colliders and starts running physics + collision on them
function Class.Start(Quality: string?): { Stop: () -> (), SetQuality: (Quality: string) -> () }
	if not RunService:IsClient() then
		warn("Smartbone.Start() can only be called in client context.")
		return
	end

	if Class.Running then
		warn("Cannot call Smartbone.Start() multiple times")
		return
	end

	if Config.STARTUP_PRINT_ENABLED or Config.LOG_VERBOSE then
		print(`SmartBone2 v{Config.VERSION} Starting`)
	end

	Class.Running = true

	local Player = Players.LocalPlayer
	local PlayerScripts = Player:WaitForChild("PlayerScripts")

	local Stopped = false
	local Assigned: { [BasePart]: { Worker: IWorker, Weight: number } } = {}

	-- Start can run again after Stop, so the overlay event and its listener are made only once.
	-- Made before the pool: the workers wait for it.
	local OverlayEvent = script:FindFirstChild("OverlayEvent")
	if not OverlayEvent then
		OverlayEvent = Instance.new("BindableEvent")
		OverlayEvent.Name = "OverlayEvent"
		OverlayEvent.Parent = script

		OverlayEvent.Event:Connect(function(Type, ...)
			if not Config.DEBUG_OVERLAY_ENABLED then
				return
			end

			if Type == "Text" then
				ImOverlay:Text(...)
			elseif Type == "Begin" then
				ImOverlay:Begin(...)
			elseif Type == "End" then
				ImOverlay:End()
			end
		end)
	end

	local Workers, ActorFolder = GetPool(PlayerScripts)

	-- Workers read the quality from the pool folder every frame
	local function SetQuality(NewQuality: string?)
		if not Config.QUALITY_LEVELS[NewQuality] then
			NewQuality = Config.DEFAULT_QUALITY
		end

		ActorFolder:SetAttribute(QUALITY_ATTRIBUTE, NewQuality)
	end

	SetQuality(Quality)

	local Generation = (ActorFolder:GetAttribute(GENERATION_ATTRIBUTE) or 0) + 1
	ActorFolder:SetAttribute(GENERATION_ATTRIBUTE, Generation)

	local function GatherColliders()
		local ColliderObjects = {
			Key = {},
			Raw = {},
		}

		for _, Object in CollectionService:GetTagged("SmartCollider") do
			if not Object:IsA("BasePart") then
				continue
			end

			local ColliderKey = Object:GetAttribute("ColliderKey")

			if ColliderKey then
				ColliderKey = tostring(ColliderKey)

				if not ColliderObjects.Key[ColliderKey] then
					ColliderObjects.Key[ColliderKey] = {}
				end

				table.insert(ColliderObjects.Key[ColliderKey], Object)
			end

			SB_VERBOSE_LOG(`Adding collider: {Object.Name}, Collider Key: {ColliderKey}`)
			table.insert(ColliderObjects.Raw, Object)

			if Config.YIELD_ON_COLLIDER_GATHER then
				task.wait()
			end
		end

		return ColliderObjects
	end

	local function SetupObject(Object: BasePart)
		SB_VERBOSE_LOG(`Setup Object: {Object.Name}`)

		local GlobalColliders = GatherColliders()
		local ColliderKey = Object:GetAttribute("ColliderKey")
		local ColliderObjects

		if ColliderKey then
			ColliderObjects = GlobalColliders.Key[tostring(ColliderKey)] or {}
		else
			ColliderObjects = GlobalColliders.Raw or {}
		end

		local ColliderDescriptions = {} -- {Description, Object}

		for _, ColliderObject in ColliderObjects do
			table.insert(ColliderDescriptions, { Utilities.GetCollider(ColliderObject), ColliderObject })
		end

		-- Balanced by bone count, which is what the simulation cost grows with
		local Weight = #Object:QueryDescendants("Bone")
		local Worker = GetLightestWorker(Workers)

		Worker.Weight += Weight
		Assigned[Object] = { Worker = Worker, Weight = Weight }

		WaitUntilReady(Worker)

		-- Stopped, or the object left, while the worker was getting ready
		if Stopped or Assigned[Object] == nil then
			return
		end

		Worker.Actor:SendMessage("Add", Object, ColliderDescriptions, Generation)
	end

	local function ReleaseObject(Object: BasePart)
		local Assignment = Assigned[Object]
		if not Assignment then
			return
		end

		Assigned[Object] = nil
		Assignment.Worker.Weight -= Assignment.Weight
		Assignment.Worker.Actor:SendMessage("Remove", Object)
	end

	local StopWatching = WatchTaggedObjects(SetupObject, ReleaseObject)

	if Config.DEBUG_OVERLAY_ENABLED and not ImOverlay then
		ImOverlay = CeiveImOverlay.new()

		local PlayerGui = Players.LocalPlayer.PlayerGui

		local DebugGui = Instance.new("ScreenGui")
		DebugGui.Name = "SmartBoneDebugOverlay"
		DebugGui.IgnoreGuiInset = true
		DebugGui.ResetOnSpawn = false
		DebugGui.Parent = PlayerGui

		ImOverlay.BackFrame.Parent = DebugGui

		RunService.RenderStepped:Connect(function()
			ImOverlay:Render()
		end)
	end

	return {
		-- Changes the quality while running
		SetQuality = SetQuality,

		-- Stops every simulation and puts the bones back at rest. The pool stays, idle, and Start can be called again.
		Stop = function()
			if Stopped then
				return
			end

			Stopped = true
			Class.Running = false

			-- Objects still queued for the workers are now stale
			ActorFolder:SetAttribute(GENERATION_ATTRIBUTE, Generation + 1)

			StopWatching()
			table.clear(Assigned)

			for _, Worker in Workers do
				Worker.Weight = 0

				-- A worker that is not ready yet has nothing to clear
				if Worker.Actor:GetAttribute(WORKER_READY_ATTRIBUTE) then
					Worker.Actor:SendMessage("Clear")
				end
			end
		end,
	}
end

--- @client
--- @within SmartBone
--- @return {Restore: () -> ()}
--- Takes the bones out of every SmartBone object in the workspace, and of the ones that arrive later, until Restore.
--- A mesh without bones draws in its rest pose and skips skinning, which costs frames even when the bones stand still.
--- Stop the simulation first: a simulated tree whose bones leave is dropped.
function Class.RemoveBones(): { Restore: () -> () }
	-- The top bone of each chain and the instance it was under; the rest of the chain goes with it
	local Removed: { [BasePart]: { { Bone: Bone, Parent: Instance } } } = {}

	local function RemoveFrom(Object: BasePart)
		local Chains = {}

		for _, Bone in Object:QueryDescendants("Bone") do
			if not Bone.Parent:IsA("Bone") then
				table.insert(Chains, { Bone = Bone, Parent = Bone.Parent })
			end
		end

		for _, Chain in Chains do
			Chain.Bone.Parent = nil
		end

		Removed[Object] = Chains
	end

	local function RestoreTo(Object: BasePart)
		local Chains = Removed[Object]
		if not Chains then
			return
		end

		Removed[Object] = nil

		for _, Chain in Chains do
			-- Nothing to put back into an object that was destroyed or streamed out
			if Chain.Parent:IsDescendantOf(game) then
				Chain.Bone.Parent = Chain.Parent
			end
		end
	end

	local StopWatching = WatchTaggedObjects(RemoveFrom, RestoreTo)

	return {
		-- Puts every removed bone back
		Restore = function()
			StopWatching()

			for Object in Removed do
				RestoreTo(Object)
			end
		end,
	}
end

return Class
