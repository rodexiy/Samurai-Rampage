local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Where an AI stands in a fight, shared by the Runners. It keeps its eyes on the target, so every step
-- that isn't toward it is one taken sideways or backward: far away it heads straight in, and up close it
-- shifts between a few studs from the target, circling only now and then and never backing far off.
local CombatStanceService = Knit.CreateService({
	Name = "CombatStanceService",
	Client = {},
})

-- What an AI does at its own pace: Seed sets its rhythm and Side the way it goes around others.
type Stance = { Seed: number, Side: number, Moving: boolean }

-- How far beyond its offset it may stand, how wide it sways to get there, and how often.
local MaxSway = 4.5
local SwayWidth = 12
local SwayRate = 0.5

-- Closer than this it circles, while its circling noise is above CircleThreshold.
local CircleDistance = 12
local CircleThreshold = 0.25
local CircleAngle = math.rad(35)

-- While others press in on a player it waits its turn between these distances from them.
local WaitNear = 8
local WaitFar = 9.5

-- Against anyone else, it waits a bit farther out with an ally this much closer to the target nearby.
local AllyRadius = 10
local AllyLead = 2
local WaitingSway = 6
local AllySpace = 6

-- Once on its spot it stands still until the spot is this far away.
local ArriveDistance = 0.75
local LeaveDistance = 2

local Stances: { [Model]: Stance } = setmetatable({}, { __mode = "k" }) :: any
local Rolls = Random.new()

local CombatTurnService
local CrimeService
local HitboxService

local function Flat(Offset: Vector3): Vector3
	return Vector3.new(Offset.X, 0, Offset.Z)
end

local function GetStance(Character: Model): Stance
	local Stance = Stances[Character]
	if not Stance then
		Stance = {
			Seed = Rolls:NextNumber(0, 250),
			Side = if Rolls:NextInteger(1, 2) == 1 then 1 else -1,
			Moving = false,
		}
		Stances[Character] = Stance
	end
	return Stance
end

local function GetAllies(Character: Model, Target: Model): { Model }
	local Allies: { Model } = {}
	for _, Nearby in HitboxService:GetCharactersInCircleArea(Character:GetPivot().Position, AllyRadius, Character) do
		if Nearby ~= Target and Nearby ~= Character and Nearby:GetAttribute("IsAI") and not Nearby:GetAttribute("Downed")
			and not CrimeService:AreFoes(Character, Nearby) then
			table.insert(Allies, Nearby)
		end
	end
	return Allies
end

-- An ally is already on the target, and well ahead of this one.
local function IsBehindAlly(Allies: { Model }, TargetPosition: Vector3, Distance: number): boolean
	for _, Ally in Allies do
		if Flat(Ally:GetPivot().Position - TargetPosition).Magnitude <= Distance - AllyLead then
			return true
		end
	end
	return false
end

-- A step around the allies that are too close. Never back from the target: it goes around them.
local function GetSideStep(Position: Vector3, Outward: Vector3, Allies: { Model }, Side: number): Vector3
	local Push = Vector3.zero
	local Crowding = 0
	for _, Ally in Allies do
		local Offset = Flat(Position - Ally:GetPivot().Position)
		local Overlap = AllySpace - Offset.Magnitude
		if Overlap > 0 then
			Crowding = math.max(Crowding, Overlap)
			Push += if Offset.Magnitude > 0.1 then Offset.Unit * Overlap else Vector3.zero
		end
	end

	Push -= Outward * Push:Dot(Outward)
	if Crowding > 0 and Push.Magnitude < 0.5 then
		return Outward:Cross(Vector3.yAxis) * Side * Crowding
	end
	return if Push.Magnitude > AllySpace then Push.Unit * AllySpace else Push
end

local function GetRadius(Stance: Stance, Distance: number, Offset: number, Steady: boolean?, Behind: boolean): number
	local Sway = if Steady then 0 else math.abs(math.noise(os.clock() * SwayRate + Stance.Seed)) * SwayWidth
	local Radius = Offset + math.min(Sway, MaxSway)
	return if Behind then math.max(Radius, math.min(Distance, Offset + WaitingSway)) else Radius
end

local function GetTurn(Stance: Stance, Distance: number, Steady: boolean?): number
	if Steady or Distance > CircleDistance then
		return 0
	end

	local Noise = math.noise(os.clock() * SwayRate + Stance.Seed, 40.5)
	return if math.abs(Noise) > CircleThreshold then math.sign(Noise) * CircleAngle else 0
end

-- Moves Character to its place around Target, about Offset studs from it. Steady ones neither sway nor
-- circle. Runners call it on every tick.
function CombatStanceService:Approach(Character: Model, Target: Model, Offset: number, Steady: boolean?)
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Root = Character.PrimaryPart
	if not Humanoid or not Root then
		return
	end

	local Stance = GetStance(Character)
	local TargetPosition = Target:GetPivot().Position
	local Gap = Flat(Root.Position - TargetPosition)
	local Distance = Gap.Magnitude
	local Outward = if Distance > 0.1 then Gap.Unit else Vector3.zAxis

	local Allies = GetAllies(Character, Target)
	local Radius = if not Steady and CombatTurnService:IsWaiting(Character, Target)
		then math.clamp(Distance, WaitNear, WaitFar)
		else GetRadius(Stance, Distance, Offset, Steady, not Players:GetPlayerFromCharacter(Target)
			and IsBehindAlly(Allies, TargetPosition, Distance))
	local Turn = CFrame.Angles(0, GetTurn(Stance, Distance, Steady), 0)
	local Goal = TargetPosition + Turn * Outward * Radius + GetSideStep(Root.Position, Outward, Allies, Stance.Side)

	local Left = Flat(Goal - Root.Position).Magnitude
	Stance.Moving = Left > (if Stance.Moving then ArriveDistance else LeaveDistance)
	if Stance.Moving then
		Humanoid:MoveTo(Goal)
	else
		Humanoid:Move(Vector3.zero)
	end
end

function CombatStanceService.KnitInit()
	CombatTurnService = Knit.GetService("CombatTurnService")
	CrimeService = Knit.GetService("CrimeService")
	HitboxService = Knit.GetService("HitboxService")
end

return CombatStanceService
