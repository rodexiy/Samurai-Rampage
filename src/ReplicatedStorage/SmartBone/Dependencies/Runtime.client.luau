-- Worker of the SmartBone actor pool. Simulates every object the coordinator in SmartBone.Start() sends it:
-- all of them step in parallel, then the changed bones are written in a single serial phase.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Actor = script.Parent :: Actor
local SmartBoneModule = (Actor:WaitForChild("SmartBoneModule") :: ObjectValue).Value :: ModuleScript
local SmartBone = require(SmartBoneModule)
local Dependencies = SmartBoneModule:WaitForChild("Dependencies")
local Config = require(Dependencies:WaitForChild("Config"))
local DebugUi = require(Dependencies:WaitForChild("DebugUi"))
local Frustum = require(Dependencies:WaitForChild("Frustum"))
local Utilities = require(Dependencies:WaitForChild("Utilities"))
local OverlayEvent = SmartBoneModule:WaitForChild("OverlayEvent") :: BindableEvent

local READY_ATTRIBUTE = "Ready"
local FRAME_COUNTER_OVERFLOW = 2 ^ 17 -- Maximum number frame counter can go to before it resets to 0 =(131072)

local ShouldDebug = RunService:IsStudio() or Config.ALLOW_LIVE_GAME_DEBUG

local Roots: { [BasePart]: any } = {}
local RootCount = 0
local Pending = {}
local DebugRoots = {}
local Planes = table.create(9)
local StepConnection: RBXScriptConnection? = nil

-- Frame counter for getting animatedworldcframe
shared.FrameCounter = 0

-- So much work for such a basic debug tool
local ImOverlay = {
	Begin = function(...)
		OverlayEvent:Fire("Begin", ...)
	end,
	End = function(...)
		OverlayEvent:Fire("End", ...)
	end,
	Text = function(...)
		OverlayEvent:Fire("Text", ...)
	end,
}

local Iris
local DebugState

if ShouldDebug then
	Iris = require(Dependencies:WaitForChild("Iris"))
	if not Iris.HasInit() then
		Iris = Iris.Init()
	end

	DebugState = {
		DRAW_BONE = Iris.State(false),
		DRAW_PHYSICAL_BONE = Iris.State(false),
		DRAW_ROOT_PART = Iris.State(false),
		DRAW_BOUNDING_BOX = Iris.State(false),
		DRAW_AXIS_LIMITS = Iris.State(false),
		DRAW_COLLIDERS = Iris.State(false),
		DRAW_COLLIDER_INFLUENCE = Iris.State(false),
		DRAW_COLLIDER_AWAKE = Iris.State(false),
		DRAW_COLLIDER_BROADPHASE = Iris.State(false),
		DRAW_FILL_COLLIDERS = Iris.State(false),
		DRAW_CONTACTS = Iris.State(false),
		DRAW_ROTATION_LIMITS = Iris.State(false),
		DRAW_ACCELERATION_INFO = Iris.State(false),
	}

	Iris:Connect(function()
		for Object, Root in Roots do
			if Object:GetAttribute("Debug") ~= nil then
				DebugUi(Iris, Root, DebugState)
			end
		end
	end)
end

local function DrawDebug(Root)
	Root:DrawDebug(
		DebugState.DRAW_COLLIDERS:get(),
		DebugState.DRAW_CONTACTS:get(),
		DebugState.DRAW_PHYSICAL_BONE:get(),
		DebugState.DRAW_BONE:get(),
		DebugState.DRAW_AXIS_LIMITS:get(),
		DebugState.DRAW_ROOT_PART:get(),
		DebugState.DRAW_FILL_COLLIDERS:get(),
		DebugState.DRAW_COLLIDER_INFLUENCE:get(),
		DebugState.DRAW_COLLIDER_AWAKE:get(),
		DebugState.DRAW_COLLIDER_BROADPHASE:get(),
		DebugState.DRAW_BOUNDING_BOX:get(),
		DebugState.DRAW_ROTATION_LIMITS:get(),
		DebugState.DRAW_ACCELERATION_INFO:get()
	)

	Root:DrawOverlay(ImOverlay)
end

-- Serial only: puts the object's bones back at rest
local function RemoveRoot(Object: BasePart)
	local Root = Roots[Object]
	if not Root then
		return
	end

	Roots[Object] = nil
	RootCount -= 1
	Root:Destroy()

	-- An idle worker costs nothing per frame
	if RootCount == 0 and StepConnection then
		StepConnection:Disconnect()
		StepConnection = nil
	end
end

local function Step(Delta: number)
	shared.FrameCounter += 1

	if shared.FrameCounter > FRAME_COUNTER_OVERFLOW then
		shared.FrameCounter = 0
	end

	-- One frustum for every root of this worker
	Planes[1], Planes[2], Planes[3], Planes[4], Planes[5], Planes[6], Planes[7], Planes[8], Planes[9] =
		Frustum.GetCFrames(workspace.CurrentCamera, Config.FAR_PLANE)

	local NeedsCleanup = false

	for Object, Root in Roots do
		if Root:StepParallel(Delta, Planes, Pending) then
			NeedsCleanup = true
		end

		if ShouldDebug and Object:GetAttribute("Debug") ~= nil then
			table.insert(DebugRoots, Root)
		end
	end

	if #Pending == 0 and not NeedsCleanup and #DebugRoots == 0 then
		return
	end

	-- The only serial phase of the frame for this worker
	task.synchronize()

	for _, BoneTree in Pending do
		BoneTree:ApplyTransform()
	end
	table.clear(Pending)

	if NeedsCleanup then
		for Object, Root in Roots do
			if Root:Cleanup() then
				RemoveRoot(Object)
			end
		end
	end

	for _, Root in DebugRoots do
		DrawDebug(Root)
	end
	table.clear(DebugRoots)
end

Actor:BindToMessage("Add", function(Object: BasePart, ColliderDescriptions: { any })
	-- The same object can come back, after leaving the workspace and returning
	RemoveRoot(Object)

	local Root = SmartBone.new()
	Root:LoadObject(Object)

	for _, ColliderDescription in ColliderDescriptions do
		Root:LoadRawCollider(ColliderDescription[1], ColliderDescription[2])
	end

	if #Root.BoneTrees == 0 then
		Root:Destroy()
		return
	end

	Roots[Object] = Root
	RootCount += 1

	if not StepConnection then
		StepConnection = RunService.Heartbeat:ConnectParallel(Step)
	end
end)

Actor:BindToMessage("Remove", RemoveRoot)

Actor:BindToMessage("Clear", function()
	for Object in Roots do
		RemoveRoot(Object)
	end
end)

CollectionService:GetInstanceAddedSignal("SmartCollider"):Connect(function(Object: BasePart)
	if not Object:IsA("BasePart") then
		return
	end

	local ColliderKey = tostring(Object:GetAttribute("ColliderKey"))

	for RootObject, Root in Roots do
		if tostring(RootObject:GetAttribute("ColliderKey")) == ColliderKey then
			Root:LoadRawCollider(Utilities.GetCollider(Object), Object)
		end
	end
end)

-- Messages sent before the handlers above are bound would be lost; the coordinator waits for this
Actor:SetAttribute(READY_ATTRIBUTE, true)
