-- Worker of the ocean wave actor pool. Moves the ocean bones OceanWaveController gives it: the wave offsets are
-- worked out in parallel, then written in a single serial phase. Surface is any one tile: they all move and turn
-- together.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WaveFunction = require(ReplicatedStorage.Shared.WaveFunction)

type Sampler = (number, { number }?, Vector3?) -> { Vector3 }

local READY_ATTRIBUTE = "Ready"

local Actor = script.Parent :: Actor

-- Messages from an earlier ocean (an older character) carry an older session and are ignored
local Session = 0
local Surface: BasePart? = nil
local Origin = Vector3.zero
local Bones: { Bone } = {}
-- How much of the wave each bone takes: 0 at the ocean's edge, where it meets the flat water
local Fades: { number } = {}
local Sample: Sampler? = nil

-- Indices into Bones: near ones update every NearInterval seconds, far ones every FarInterval
local Near: { number } = {}
local Far: { number } = {}
local NearInterval = 0
local FarInterval = 0
local NearElapsed = 0
local FarElapsed = 0

-- GetServerTimeNow() minus os.clock(), taken in serial
local ClockOffset = 0

local Applied: { [number]: true } = {}
local WriteIndices: { number } = {}
local WriteTransforms: { CFrame } = {}
local StepConnection: RBXScriptConnection? = nil

local function Collect(Indices: { number }, Time: number, Offset: Vector3, Frame: CFrame)
	if #Indices == 0 or not Sample then
		return
	end

	local Displacements = Sample(Time, Indices, Offset)

	for _, Index in Indices do
		table.insert(WriteIndices, Index)
		table.insert(WriteTransforms, CFrame.new(Frame:VectorToObjectSpace(Displacements[Index] * Fades[Index])))
	end
end

local function Step(Delta: number)
	local Part = Surface
	if not Part then
		return
	end

	NearElapsed += Delta
	FarElapsed += Delta

	local UpdateNear = NearElapsed >= NearInterval
	local UpdateFar = FarElapsed >= FarInterval
	if not UpdateNear and not UpdateFar then
		return
	end

	local Frame = Part.CFrame
	local Moved = Part.Position - Origin
	local Offset = Vector3.new(Moved.X, 0, Moved.Z)
	local Time = os.clock() + ClockOffset

	if UpdateNear then
		NearElapsed = if NearInterval > 0 then NearElapsed % NearInterval else 0
		Collect(Near, Time, Offset, Frame)
	end

	if UpdateFar then
		FarElapsed = if FarInterval > 0 then FarElapsed % FarInterval else 0
		Collect(Far, Time, Offset, Frame)
	end

	task.synchronize()

	for Position, Index in WriteIndices do
		Bones[Index].Transform = WriteTransforms[Position]
		Applied[Index] = true
	end

	table.clear(WriteIndices)
	table.clear(WriteTransforms)
end

local function StopStepping()
	if StepConnection then
		StepConnection:Disconnect()
		StepConnection = nil
	end
end

-- Puts every moved bone back at rest and forgets the selection
local function Clear()
	StopStepping()
	table.clear(Near)
	table.clear(Far)

	for Index in Applied do
		Bones[Index].Transform = CFrame.identity
	end

	table.clear(Applied)
end

Actor:BindToMessage(
	"Setup",
	function(
		NewSession: number,
		NewSurface: BasePart,
		NewOrigin: Vector3,
		NewBones: { Bone },
		Positions: { Vector3 },
		NewFades: { number }
	)
		Clear()

		Session = NewSession
		Surface = NewSurface
		Origin = NewOrigin
		Bones = NewBones
		Fades = NewFades
		Sample = if #Positions > 0 then WaveFunction:CreateDisplacementSampler(Positions) else nil
	end
)

Actor:BindToMessage("Select", function(ForSession: number, NewNear: { number }, NewFar: { number }, Intervals: { number })
	if ForSession ~= Session then
		return
	end

	Near = NewNear
	Far = NewFar
	NearInterval = Intervals[1]
	FarInterval = Intervals[2]

	-- A new selection is drawn at once
	NearElapsed = NearInterval
	FarElapsed = FarInterval
	ClockOffset = workspace:GetServerTimeNow() - os.clock()

	if #Near + #Far == 0 then
		StopStepping()
	elseif not StepConnection then
		StepConnection = RunService.PreRender:ConnectParallel(Step)
	end
end)

Actor:BindToMessage("Clear", function(ForSession: number)
	if ForSession == Session then
		Clear()
	end
end)

Actor:SetAttribute(READY_ATTRIBUTE, true)
