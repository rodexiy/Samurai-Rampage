local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)

-- The reeling minigame, modelled on Stardew Valley's bobber bar. It has no UI: the controller
-- steps it every frame and draws the result. Positions run from 0 (bottom of the track) to 1 (top).
--
-- The fish follows Stardew's movement rules, which work in fixed 60 fps frames over a 532 pixel
-- range, so the fish is simulated in those units and converted when read.
local FishingMinigame = {}

export type Result = "Caught" | "Escaped"
export type CatchOutcome = Result | "InventoryFull"

export type State = {
	Fish: FishingConfig.Fish,
	-- Bottom edge of the green bar and its speed in track lengths per frame.
	BarPosition: number,
	BarSpeed: number,
	-- The fish in Stardew pixels, 0 at the top of the track.
	FishPixel: number,
	FishSpeed: number,
	FishTarget: number,
	FishDrift: number,
	Progress: number,
	InBar: boolean,
	Frames: number,
	Elapsed: number,
	Accumulator: number,
	Result: Result?,
	Rng: Random,
}

local FRAME = 1 / 60
local FISH_RANGE = 532
local TARGET_RANGE = 548
local NO_TARGET = -1
local MAX_FRAMES_PER_STEP = 10
local START_HEIGHT_MIN = 0.3
local START_HEIGHT_MAX = 0.55

local function FrameAccel(PerSecondSquared: number): number
	return PerSecondSquared * FRAME * FRAME
end

function FishingMinigame.new(Fish: FishingConfig.Fish, Seed: number?): State
	local Rng = Random.new(Seed)
	-- The fish starts above the bar, so the player always has to reach it.
	local StartHeight = Rng:NextNumber(START_HEIGHT_MIN, START_HEIGHT_MAX)

	return {
		Fish = Fish,
		BarPosition = 0,
		BarSpeed = 0,
		FishPixel = FISH_RANGE * (1 - StartHeight),
		FishSpeed = 0,
		FishTarget = NO_TARGET,
		FishDrift = 0,
		Progress = FishingConfig.Minigame.StartProgress,
		InBar = false,
		Frames = 0,
		Elapsed = 0,
		Accumulator = 0,
		Result = nil,
		Rng = Rng,
	}
end

function FishingMinigame.GetFishPosition(State: State): number
	return 1 - State.FishPixel / FISH_RANGE
end

local function Chance(State: State, Probability: number): boolean
	return State.Rng:NextNumber() < Probability
end

local function Range(State: State, Min: number, Max: number): number
	return State.Rng:NextInteger(Min, Max)
end

-- One frame of Stardew's fish movement: pick targets at random and ease towards them.
local function StepFish(State: State)
	local Fish = State.Fish
	local Difficulty = Fish.Difficulty
	local Motion = Fish.Motion
	local Smooth = Motion == "Smooth"

	local PickChance = Difficulty * (if Smooth then 20 else 1) / 4000
	if Chance(State, PickChance) and (not Smooth or State.FishTarget == NO_TARGET) then
		local Below = TARGET_RANGE - State.FishPixel
		local Above = State.FishPixel
		local Reach = math.min(99, Difficulty + Range(State, 10, 45)) / 100
		State.FishTarget = State.FishPixel + Range(State, -math.floor(Above), math.floor(Below)) * Reach
	end

	if Motion == "Floater" then
		State.FishDrift = math.max(State.FishDrift - 0.01, -1.5)
	elseif Motion == "Sinker" then
		State.FishDrift = math.min(State.FishDrift + 0.01, 1.5)
	end

	if math.abs(State.FishPixel - State.FishTarget) > 3 and State.FishTarget ~= NO_TARGET then
		local Accel = (State.FishTarget - State.FishPixel) / (Range(State, 10, 30) + (100 - math.min(100, Difficulty)))
		State.FishSpeed += (Accel - State.FishSpeed) / 5
	elseif not Smooth and Chance(State, Difficulty / 2000) then
		local Jump = if Chance(State, 0.5) then Range(State, -100, -51) else Range(State, 50, 101)
		State.FishTarget = State.FishPixel + Jump
	else
		State.FishTarget = NO_TARGET
	end

	if Motion == "Dart" and Chance(State, Difficulty / 1000) then
		local Jump = if Chance(State, 0.5)
			then Range(State, -100 - Difficulty * 2, -51)
			else Range(State, 50, 101 + Difficulty * 2)
		State.FishTarget = State.FishPixel + Jump
	end

	State.FishTarget = math.clamp(State.FishTarget, NO_TARGET, TARGET_RANGE)
	State.FishPixel = math.clamp(State.FishPixel + State.FishSpeed + State.FishDrift, 0, FISH_RANGE)
end

-- One frame of the player's bar: holding lifts it, letting go drops it, and it bounces at the ends.
local function StepBar(State: State, Holding: boolean)
	local Settings = FishingConfig.Minigame
	local Top = 1 - Settings.BarSize

	if Holding and (State.BarPosition <= 0 or State.BarPosition >= Top) then
		State.BarSpeed = 0
	end
	State.BarSpeed += if Holding then FrameAccel(Settings.Lift) else -FrameAccel(Settings.Gravity)
	State.BarPosition += State.BarSpeed

	if State.BarPosition > Top then
		State.BarPosition = Top
		State.BarSpeed = -State.BarSpeed * Settings.Bounce
	elseif State.BarPosition < 0 then
		State.BarPosition = 0
		State.BarSpeed = -State.BarSpeed * Settings.Bounce
	end
end

local function StepProgress(State: State)
	local Settings = FishingConfig.Minigame
	local Fish = FishingMinigame.GetFishPosition(State)
	State.InBar = Fish >= State.BarPosition and Fish <= State.BarPosition + Settings.BarSize

	local Change = if State.InBar then Settings.GainPerSecond else -Settings.LossPerSecond
	State.Progress = math.clamp(State.Progress + Change * FRAME, 0, 1)
	if State.Progress >= 1 then
		State.Result = "Caught"
	elseif State.Progress <= 0 then
		State.Result = "Escaped"
	end
end

local function StepFrame(State: State, Holding: boolean)
	State.Frames += 1
	State.Elapsed = State.Frames * FRAME
	StepFish(State)
	StepBar(State, Holding)
	StepProgress(State)
end

-- Advances the minigame by DeltaTime seconds in fixed frames. Does nothing once it has a result.
function FishingMinigame.Step(State: State, DeltaTime: number, Holding: boolean)
	if State.Result then
		return
	end

	State.Accumulator = math.min(State.Accumulator + DeltaTime, FRAME * MAX_FRAMES_PER_STEP)
	while State.Accumulator >= FRAME and not State.Result do
		State.Accumulator -= FRAME
		StepFrame(State, Holding)
	end
end

-- The server replays consecutive runs of held and released frames using its original seed.
function FishingMinigame.Replay(
	Fish: FishingConfig.Fish,
	Seed: number,
	FirstHolding: unknown,
	Runs: unknown,
	Elapsed: number
): Result?
	local Budget = math.floor(math.min(Elapsed, FishingConfig.MinigameTimeout) / FRAME) + 1
	if typeof(FirstHolding) ~= "boolean" or typeof(Runs) ~= "table" or #Runs > Budget then
		return nil
	end

	local State = FishingMinigame.new(Fish, Seed)
	local Holding = FirstHolding
	local Count = #Runs
	for Index = 1, Count do
		local Frames = Runs[Index]
		if typeof(Frames) ~= "number" or Frames % 1 ~= 0 or Frames < 1 or State.Frames + Frames > Budget then
			return nil
		end

		for Frame = 1, Frames do
			StepFrame(State, Holding)
			if State.Result then
				return if Index == Count and Frame == Frames then State.Result else nil
			end
		end
		Holding = not Holding
	end

	return nil
end

return FishingMinigame
