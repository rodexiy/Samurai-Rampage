--!nocheck
--!native

local WIND_SEED = 1029410295159813
local WIND_RNG = Random.new(WIND_SEED)
local STAGGER_RNG = Random.new()

-- Longest step interval of the default tiers (15 Hz). Starting each tree somewhere in it spreads the
-- steps of slow trees over different frames instead of all on the same one.
local STAGGER_INTERVAL = 1 / 15
local Lighting = game:GetService("Lighting")
local Dependencies = script.Parent.Parent:WaitForChild("Dependencies")
local BoneClass = require(script.Parent:WaitForChild("Bone"))
local Config = require(Dependencies:WaitForChild("Config"))
local DefaultObjectSettings = require(Dependencies:WaitForChild("DefaultObjectSettings"))
local Gizmo = require(Dependencies:WaitForChild("Gizmo"))
local Utilities = require(Dependencies:WaitForChild("Utilities"))
local MaxVector = Vector3.new(math.huge, math.huge, math.huge)
local IsStudio = game:GetService("RunService"):IsStudio()

if IsStudio or Config.ALLOW_LIVE_GAME_DEBUG then
	Gizmo.Init()
end

local SB_VERBOSE_LOG = Utilities.SB_VERBOSE_LOG

-- Wind attributes on the object win over workspace.GlobalWind and the Lighting attributes
local WIND_ATTRIBUTE_TYPES = {
	WindDirection = "Vector3",
	WindSpeed = "number",
	WindStrength = "number",
}

local function GetWindOverride(RootPart: BasePart, Attribute: string): any
	local Value = RootPart:GetAttribute(Attribute)

	if typeof(Value) ~= WIND_ATTRIBUTE_TYPES[Attribute] then
		return nil
	end

	return Value
end

local function SquaredNoise(X: number, Y: number, Z: number): number
	return math.clamp(math.noise(X, Y, Z), -1, 1) ^ 2
end

export type IBoneTree = {
	WindOffset: number,
	Root: Bone,
	RootPart: BasePart,
	Bones: { [number]: BoneClass.IBone },
	Settings: { [string]: any },
	UpdateRate: number,
	InView: boolean,
	AccumulatedDelta: number,

	Destroyed: boolean,

	Force: Vector3,
	ObjectMove: Vector3,
	ObjectVelocity: Vector3,
	ObjectAcceleration: Vector3,
	ObjectPreviousPosition: Vector3,
}

type ImOverlay = {
	Begin: (Text: string, BackgroundColor: Color3?, TextColor: Color3?) -> (),
	End: () -> (),
	Text: (Text: string, BackgroundColor: Color3?, TextColor: Color3?) -> (),
}

type bool = boolean

local function SafeUnit(v3: Vector3): Vector3
	if v3.Magnitude == 0 then
		--warn("Vector was saved")
		return Vector3.zero
	end

	return v3.Unit
end

local function map(n: number, start: number, stop: number, newStart: number, newStop: number, withinBounds: bool): number
	local value = ((n - start) / (stop - start)) * (newStop - newStart) + newStart

	--// Returns basic value
	if not withinBounds then
		return value
	end

	--// Returns values constrained to exact range
	if newStart < newStop then
		return (value < newStop and value or newStop) > newStart and (value < newStop and value or newStop) or newStart
	else
		return (value < newStart and value or newStart) > newStop and (value < newStart and value or newStart) or newStop
	end
end

--- @class BoneTree
--- Internal class for all bone trees
--- :::caution Caution:
--- Changes to the syntax in this class will not count to the major version in semver.
--- :::

--- @within BoneTree
--- @readonly
--- @prop WindOffset number
--- Used in wind calculations so each bone tree has a different solution.

--- @within BoneTree
--- @readonly
--- @prop Root Bone
--- Root bone of the bone tree

--- @within BoneTree
--- @readonly
--- @prop RootPart BasePart

--- @within BoneTree
--- @readonly
--- @prop RootPartSize Vector3
--- Constant value of the root parts size at the start of the simulation

--- @within BoneTree
--- @prop Bones table

--- @within BoneTree
--- @prop Settings {}

--- @within BoneTree
--- @readonly
--- @prop UpdateRate number
--- Throttled update rate

--- @within BoneTree
--- @readonly
--- @prop InView boolean

--- @within BoneTree
--- @readonly
--- @prop BoundingBoxCFrame CFrame

--- @within BoneTree
--- @readonly
--- @prop BoundingBoxSize Size

--- @within BoneTree
--- @readonly
--- @prop AccumulatedDelta number
--- Used in the runtime

--- @within BoneTree
--- @readonly
--- @prop Destroyed boolean
--- True if the root part has been destroyed

--- @within BoneTree
--- @readonly
--- @prop FirstSkipUpdate boolean
--- False if the bone tree hasn't skipped an update this frame. True if it has

--- @within BoneTree
--- @readonly
--- @prop Force Vector3

--- @within BoneTree
--- @prop ObjectMove Vector3
--- Difference between root parts last position and current position

--- @within BoneTree
--- @prop ObjectVelocity Vector3
--- Velocity at which the root part is traveling at, calculated via object move.

--- @within BoneTree
--- @prop ObjectPreviousPosition Vector3
--- Root parts previous position

local Class = {}
Class.__index = Class

--- @within BoneTree
--- @param RootBone Bone
--- @param RootPart BasePart
--- @return BoneTree
function Class.new(RootBone: Bone, RootPart: BasePart): IBoneTree
	local self = setmetatable({
		WindOffset = WIND_RNG:NextNumber(0, 1000000),
		Root = RootBone:IsA("Bone") and RootBone or nil,
		RootPart = RootPart,
		RootPartSize = RootPart.Size,
		Bones = {},
		Settings = {},
		UpdateRate = 0,
		InView = true,
		AccumulatedDelta = STAGGER_RNG:NextNumber(0, STAGGER_INTERVAL),
		BoundingBoxCFrame = RootPart.CFrame,
		BoundingBoxSize = RootPart.Size,
		BoundingBoxOffset = CFrame.identity,
		BoundingBoxExtents = Vector3.zero,

		Destroyed = false,
		FirstSkipUpdate = false,
		-- True while skipped with the bones already reset, so nothing needs to run for the tree
		Resting = false,
		ApplyStamp = 0,
		-- Bones PrepareApply has a CFrame ready for, written by ApplyTransform
		WriteList = {},
		RootBoneCFrame = CFrame.identity,

		WindEnabled = false,
		WindOverrides = {},
		WindDirection = Vector3.xAxis,
		WindSpeed = 0,
		WindStrength = 0,
		WindClock = 0,
		WindRootPosition = Vector3.zero,
		WindFreq = 0,
		WindPower = 0,
		WindNoise = Vector3.zero,
		WindHybridNoise = Vector3.zero,

		-- Per step values scaled for the step rate, set in StepPhysics
		ForceScale = 0,
		DampingFactor = 1,
		WindScale = 1,
		ElasticPull = 0,

		Force = Vector3.zero,
		ObjectMove = Vector3.zero,
		ObjectVelocity = Vector3.zero,
		ObjectAcceleration = Vector3.zero,
		ObjectPreviousPosition = RootPart.Position,
	}, Class)

	self.DestroyConnection = RootPart.AncestryChanged:Connect(function()
		if not RootPart:IsDescendantOf(game) then
			self.Destroyed = true
		end
	end)

	for Attribute in WIND_ATTRIBUTE_TYPES do
		self.WindOverrides[Attribute] = GetWindOverride(RootPart, Attribute)
	end

	self.AttributeConnection = RootPart.AttributeChanged:Connect(function(Attribute)
		if WIND_ATTRIBUTE_TYPES[Attribute] then
			self.WindOverrides[Attribute] = GetWindOverride(RootPart, Attribute)
		end

		-- No need validating. A false attribute must stay false instead of falling back to the default.
		local Value = RootPart:GetAttribute(Attribute)
		if Value == nil then
			Value = DefaultObjectSettings[Attribute]
		end

		self.Settings[Attribute] = Value
	end)

	return self :: IBoneTree
end

--- @within BoneTree
--- @param UseBones boolean -- False when the bones were not updated this frame
--- Computes the bounding box of all the bones
function Class:UpdateBoundingBox(UseBones: boolean)
	local RootPartCFrame = self.RootPart.CFrame

	-- Out of view or resting, the bones are not updated: carry the last box along with the root part.
	-- Shrinking it to the root part instead could leave long chains culled while they are on screen.
	if not UseBones then
		self.BoundingBoxCFrame = RootPartCFrame * self.BoundingBoxOffset
		self.BoundingBoxSize = self.RootPartSize:Max(self.BoundingBoxExtents)
		return
	end

	local BottomCorner = MaxVector
	local TopCorner = -MaxVector

	for _, Bone in self.Bones do
		local Position = Bone.Position

		BottomCorner = BottomCorner:Min(Position)
		TopCorner = TopCorner:Max(Position)
	end

	local CenterOfMass = (BottomCorner + TopCorner) / 2
	local Extents = TopCorner - BottomCorner

	self.BoundingBoxCFrame = CFrame.new(CenterOfMass)
	self.BoundingBoxSize = self.RootPartSize:Max(Extents)
	self.BoundingBoxOffset = CFrame.new(RootPartCFrame:PointToObjectSpace(CenterOfMass))
	self.BoundingBoxExtents = Extents
end

--- @within BoneTree
--- @param RootPosition Vector3 -- Position of the root part (Micro Optimization)
--- @param Quality table -- One of Config.QUALITY_LEVELS
--- Called in BoneTree:UpdateObject()
function Class:UpdateThrottling(RootPosition: Vector3, Quality)
	local Settings = self.Settings

	local Camera = workspace.CurrentCamera
	local Distance = (RootPosition - Camera.CFrame.Position).Magnitude
	local ActivationDistance = Settings.ActivationDistance * Quality.DistanceScale

	if Distance > ActivationDistance then
		self.UpdateRate = 0
		return
	end

	-- Fixed tiers instead of a rate that changes every frame with the distance
	local DistanceFraction = map(Distance, Settings.ThrottleDistance, ActivationDistance, 0, 1, true)
	local RateScale = 0

	for _, Tier in Config.UPDATE_RATE_TIERS do
		if DistanceFraction <= Tier.MaxDistance then
			RateScale = Tier.RateScale
			break
		end
	end

	self.UpdateRate = Settings.UpdateRate * RateScale * Quality.RateScale
end

--- @within BoneTree
--- @param Delta number -- Δt
--- @param Quality table -- One of Config.QUALITY_LEVELS
--- Tracks how the root part moves and computes the throttled update rate. Cheap, runs every frame.
function Class:UpdateObject(Delta: number, Quality)
	debug.profilebegin("BoneTree::UpdateObject")
	local RootPartPosition = self.RootPart.Position

	local PreviousVelocity = self.ObjectVelocity

	self.ObjectMove = (RootPartPosition - self.ObjectPreviousPosition)
	self.ObjectVelocity = self.ObjectVelocity:Lerp((self.ObjectMove / Delta) / 4, math.min(Delta * 10, 1))
	self.ObjectAcceleration = (PreviousVelocity - self.ObjectVelocity) * Delta
	self.ObjectPreviousPosition = RootPartPosition
	self.RootPartSize = self.RootPart.Size

	self:UpdateThrottling(RootPartPosition, Quality)
	debug.profileend()
end

--- @within BoneTree
--- @return boolean
--- True when the tree is out of view or too far to simulate this frame
function Class:ShouldSkip(): boolean
	return not self.InView or math.floor(self.UpdateRate) == 0
end

--- @within BoneTree
--- Reads the wind once per frame so every bone and substep shares it.
function Class:UpdateWind()
	local Settings = self.Settings
	local WindType = Settings.WindType

	self.WindEnabled = WindType == "Sine" or WindType == "Noise" or WindType == "Hybrid"
	if not self.WindEnabled then
		return
	end

	local Overrides = self.WindOverrides
	local WindDirection, WindSpeed

	if Settings.MatchWorkspaceWind == true then
		local GW = workspace.GlobalWind
		WindDirection = GW
		WindSpeed = GW.Magnitude
	else
		WindDirection = Lighting:GetAttribute("WindDirection") or DefaultObjectSettings.WindDirection
		WindSpeed = Lighting:GetAttribute("WindSpeed") or DefaultObjectSettings.WindSpeed
	end

	self.WindDirection = SafeUnit(Overrides.WindDirection or WindDirection)
	self.WindSpeed = Overrides.WindSpeed or WindSpeed
	self.WindStrength = Overrides.WindStrength or Lighting:GetAttribute("WindStrength") or DefaultObjectSettings.WindStrength

	local Freq = self.WindStrength ^ 0.8
	local Power = self.WindSpeed * 2
	local Seed = self.WindOffset

	-- The noise samples do not depend on time or on the bone, so one sample serves the whole tree
	local Noise = Vector3.new(SquaredNoise(Freq, 0, Seed), SquaredNoise(0, Freq, Seed), SquaredNoise(Seed, 0, Freq))

	self.WindClock = os.clock()
	self.WindRootPosition = self.Root.WorldPosition
	self.WindFreq = Freq
	self.WindPower = Power
	self.WindNoise = self.WindDirection * Noise * Power
	self.WindHybridNoise = self.WindDirection * Noise * (Power + 0.5)
end

--- @within BoneTree
--- Computes the bounding box and wind, then calls Bone:PreUpdate()
function Class:PreUpdate()
	debug.profilebegin("BoneTree::PreUpdate")
	self:UpdateBoundingBox(true)
	self:UpdateWind()

	self.RootBoneCFrame = self.Bones[1].Bone.CFrame

	for _, Bone in self.Bones do
		Bone:PreUpdate(self)
	end
	debug.profileend()
end

--- @within BoneTree
--- @param Delta number -- Δt
--- Calculates forces. Also calls Bone:StepPhysics()
function Class:StepPhysics(Delta: number)
	local Settings = self.Settings

	-- The settings were tuned per step at REFERENCE_RATE. RateScale is 1 there and grows for slower steps,
	-- so a tree stepping at 30 or 15 Hz falls, settles and sways like one stepping at 60 Hz.
	local RateScale = Delta * Config.REFERENCE_RATE

	self.ForceScale = Delta * RateScale
	self.DampingFactor = math.max(1 - Settings.Damping, 0) ^ RateScale
	self.WindScale = RateScale * RateScale
	self.ElasticPull = 1 - (1 - math.clamp(Settings.Elasticity / Config.REFERENCE_RATE, 0, 1)) ^ RateScale

	local Force = (Settings.Gravity + Settings.Force) * self.ForceScale

	for _, Bone in self.Bones do
		Bone:StepPhysics(self, Force)
	end
end

--- @within BoneTree
--- @param ColliderObjects table
function Class:Constrain(ColliderObjects)
	local RootCFrame = self.RootPart.CFrame

	for _, Bone in self.Bones do
		Bone:Constrain(self, ColliderObjects, RootCFrame)
	end
end

--- @within BoneTree
--- Resets all bones to their rest positions.
function Class:SkipUpdate()
	debug.profilebegin("BoneTree::SkipUpdate")
	for _, Bone in self.Bones do
		Bone:SkipUpdate()
	end

	self.FirstSkipUpdate = true
	debug.profileend()
end

--- @within BoneTree
--- Starts the simulation from where the bones are now, after the tree was skipped.
function Class:Resync()
	for _, Bone in self.Bones do
		Bone:Resync()
	end
end

--- @within BoneTree
--- @param Delta number -- Δt
function Class:SolveTransform(Delta: number)
	debug.profilebegin("BoneTree::SolveTransform")
	for _, Bone in self.Bones do
		Bone:SolveTransform(self, Delta)
	end

	self.FirstSkipUpdate = false
	debug.profileend()
end

--- @within BoneTree
--- Works out the local CFrames ApplyTransform writes. Parallel safe.
function Class:PrepareApply()
	-- Each bone prepares its parent; the stamp makes a parent with several children get prepared once.
	self.ApplyStamp += 1
	table.clear(self.WriteList)

	for _, Bone in self.Bones do
		Bone:PrepareApply(self)
	end
end

--- @within BoneTree
--- Writes the CFrames from PrepareApply. Serial only.
function Class:ApplyTransform()
	for _, Bone in self.WriteList do
		Bone.Bone.CFrame = Bone.TargetCFrame
	end

	table.clear(self.WriteList)
end

--- @client
--- @within BoneTree
--- @param DRAW_CONTACTS boolean
--- @param DRAW_PHYSICAL_BONE boolean
--- @param DRAW_BONE boolean
--- @param DRAW_AXIS_LIMITS boolean
--- @param DRAW_ROOT_PART boolean
--- @param DRAW_BOUNDING_BOX boolean
--- @param DRAW_ROTATION_LIMITS boolean
--- @param DRAW_ACCELERATION_INFO boolean
function Class:DrawDebug(
	DRAW_CONTACTS: bool,
	DRAW_PHYSICAL_BONE: bool,
	DRAW_BONE: bool,
	DRAW_AXIS_LIMITS: bool,
	DRAW_ROOT_PART: bool,
	DRAW_BOUNDING_BOX: bool,
	DRAW_ROTATION_LIMITS: bool,
	DRAW_ACCELERATION_INFO: bool
)
	debug.profilebegin("BoneTree::DrawDebug")
	local LINE_CONNECTING_COLOR = Color3.fromRGB(248, 168, 20)
	local ROOT_PART_BOUNDING_BOX_COLOR = Color3.fromRGB(76, 208, 223)
	local ROOT_PART_FILL_COLOR = Color3.fromRGB(255, 89, 89)
	local OBJECT_MOVE_COLOR = Color3.new(1, 0, 0)
	local OBJECT_VELOCITY_COLOR = Color3.new(0, 1, 0)
	local OBJECT_ACCELERATION_COLOR = Color3.new(0, 0, 1)

	if DRAW_ACCELERATION_INFO then
		local Raised = self.RootPart.Position + Vector3.new(0, self.RootPart.Size.Y / 2 + 1, 0)

		Gizmo.SetStyle(OBJECT_MOVE_COLOR, 0, true)
		Gizmo.Arrow:Draw(Raised, Raised + self.ObjectMove, 0.025, 0.1, 6)

		Gizmo.SetStyle(OBJECT_VELOCITY_COLOR, 0, true)
		Gizmo.Arrow:Draw(Raised, Raised + self.ObjectVelocity, 0.025, 0.1, 6)

		Gizmo.SetStyle(OBJECT_ACCELERATION_COLOR, 0, true)
		Gizmo.Arrow:Draw(Raised, Raised + self.ObjectAcceleration, 0.025, 0.1, 6)
	end

	Gizmo.PushProperty("AlwaysOnTop", false)

	if DRAW_BOUNDING_BOX then
		Gizmo.PushProperty("Color3", ROOT_PART_BOUNDING_BOX_COLOR)
		Gizmo.Box:Draw(self.BoundingBoxCFrame, self.BoundingBoxSize, true)
	end

	if DRAW_ROOT_PART then
		Gizmo.PushProperty("Color3", ROOT_PART_BOUNDING_BOX_COLOR)
		Gizmo.Box:Draw(self.RootPart.CFrame, self.RootPart.Size, true)

		Gizmo.SetStyle(ROOT_PART_FILL_COLOR, 0.75, false)
		Gizmo.VolumeBox:Draw(self.RootPart.CFrame, self.RootPart.Size)

		Gizmo.PushProperty("Transparency", 0)
	end

	for i, Bone in self.Bones do
		local BonePosition = Bone.Bone.TransformedWorldCFrame.Position
		local ParentBone = self.Bones[Bone.ParentIndex]

		Bone:DrawDebug(self, DRAW_CONTACTS, DRAW_PHYSICAL_BONE, DRAW_BONE, DRAW_AXIS_LIMITS, DRAW_ROTATION_LIMITS)

		if DRAW_PHYSICAL_BONE and i ~= 1 then
			Gizmo.PushProperty("Color3", LINE_CONNECTING_COLOR)
			Gizmo.Ray:Draw(ParentBone.Bone.TransformedWorldCFrame.Position, BonePosition)
		end
	end
	debug.profileend()
end

--- @client
--- @within SmartBone
--- @param Overlay ImOverlay
function Class:DrawOverlay(Overlay: ImOverlay)
	if Config.DEBUG_OVERLAY_TREE_INFO or Config.DEBUG_OVERLAY_TREE_OBJECTS then
		Overlay.Text(`Root Part: {self.RootPart.Name}`)
		Overlay.Text(`Root Bone: {self.Root.Name}`)
		Overlay.Text(`Root Part Size: {string.format("%.3f, %.3f, %.3f", self.RootPart.Size.X, self.RootPart.Size.Y, self.RootPart.Size.Z)}`)
	end

	if Config.DEBUG_OVERLAY_TREE_INFO or Config.DEBUG_OVERLAY_TREE_NUMERICS then
		Overlay.Text(`Update Rate: {string.format("%.3f", self.UpdateRate)}`)
		Overlay.Text(`In View: {self.InView}`)
		Overlay.Text(`Accumulated Delta: {string.format("%.3f", self.AccumulatedDelta)}`)
		Overlay.Text(`Force: {string.format("%.3f, %.3f, %.3f", self.Force.X, self.Force.Y, self.Force.Z)}`)
	end

	local ROOT_BACKGROUND_COLOR = Color3.new(0.486275, 0.431373, 1.000000)
	local ROOT_TEXT_COLOR = Color3.new(1, 1, 1)

	if Config.DEBUG_OVERLAY_BONE then
		for i, Bone in self.Bones do
			if Config.DEBUG_OVERLAY_MAX_BONES > 0 then
				if Config.DEBUG_OVERLAY_BONE_OFFSET + Config.DEBUG_OVERLAY_MAX_BONES <= i then
					break
				end
			end

			if Config.DEBUG_OVERLAY_BONE_OFFSET > i then
				continue
			end

			Overlay.Begin(`Bone {i}`, ROOT_BACKGROUND_COLOR, ROOT_TEXT_COLOR)
			Bone:DrawOverlay(Overlay)
			Overlay.End()
		end
	end
end

function Class:Destroy()
	-- Serial only: resets the bones to rest
	SB_VERBOSE_LOG("Destroy BoneTree")

	self.DestroyConnection:Disconnect()
	self.AttributeConnection:Disconnect()

	for _, Bone in self.Bones do
		Bone:Destroy()
	end

	setmetatable(self, nil)
end

return Class
