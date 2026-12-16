local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

local Villager = {}

type Wander = {
	MinTripDistance: number,
	RestSeconds: NumberRange,
	WalkSpeed: NumberRange,
	ActiveDistance: number,
	RetrySeconds: number,
	LaneSpread: NumberRange,
}

local DefaultWander: Wander = {
	MinTripDistance = 180,
	RestSeconds = NumberRange.new(6, 18),
	WalkSpeed = NumberRange.new(7, 10),
	ActiveDistance = 450,
	RetrySeconds = 3,
	LaneSpread = NumberRange.new(-0.2, 0.85),
}

local InactiveCheckSeconds = 5

local Character: Model
local Root: BasePart
local Paths: Folder
local Wander: Wander = DefaultWander

local CrimeService
local FinderService
local NpcCrowdService
local NpcPathService

local Trips = Random.new()
local Revision = 0
local FleeFrom: Vector3? = nil

local function IsCurrent(Expected: number): boolean
	return Revision == Expected and script:GetAttribute("Enabled") == true
		and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function CanMove(): boolean
	return not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Downed")
end

-- The whole village walks while any player is close to its streets. Measuring from each villager
-- instead would strand them on the far side, since trips end anywhere in the village.
local function IsVillageActive(): boolean
	return NpcPathService:IsPlayerNearAreas(Paths, Wander.ActiveDistance)
end

-- Walks to a far point of the village so the trip reads as going somewhere, then rests there.
-- Each trip takes its own lane of the road, so the villagers fill the street instead of queueing.
local function Travel(Expected: number)
	if not IsCurrent(Expected) then
		return
	end

	local Threat = FleeFrom
	if not Threat and not IsVillageActive() then
		task.delay(InactiveCheckSeconds, Travel, Expected)
		return
	end

	local Reached = false
	if CanMove() then
		local Goal = NpcPathService:GetRandomPoint(Paths, Threat or Root.Position, Wander.MinTripDistance)
		if Goal then
			local Lane = Trips:NextNumber(Wander.LaneSpread.Min, Wander.LaneSpread.Max)
			Reached = NpcCrowdService:WalkTo(Character, Paths, Goal, Threat ~= nil, Lane)
		end
	end

	if not IsCurrent(Expected) then
		return
	end

	local Pause = Wander.RetrySeconds
	if Reached then
		FleeFrom = nil
		Pause = Trips:NextNumber(Wander.RestSeconds.Min, Wander.RestSeconds.Max)
	end
	task.delay(Pause, Travel, Expected)
end

local function Restart()
	Revision += 1
	NpcCrowdService:Cancel(Character)

	if script:GetAttribute("Enabled") then
		task.defer(Travel, Revision)
	end
end

local function Flee(From: Vector3)
	local WasFleeing = FleeFrom ~= nil
	FleeFrom = From
	if not WasFleeing then
		Restart()
	end
end

-- Seeing or hearing of a crime makes the villager run away from where it happened; CrimeService
-- has it shout the news to whoever it passes.
local function OnAlarm(Alarm: { Position: Vector3 })
	Flee(Alarm.Position)
end

-- An attack is a crime CrimeService spreads; one that is not (a guard's stray hit) still scares.
local function OnAttacked(Attacker: Model)
	if not FinderService:IsValidTarget(Character, Attacker) then
		return
	end

	if not CrimeService:Report(Character, Attacker) then
		Flee(Attacker:GetPivot().Position)
	end
end

function Villager.Start(Config: { Wander: Wander? })
	CrimeService = Knit.GetService("CrimeService")
	FinderService = Knit.GetService("FinderService")
	NpcCrowdService = Knit.GetService("NpcCrowdService")
	NpcPathService = Knit.GetService("NpcPathService")

	Character = script.Parent :: Model
	Root = Character.PrimaryPart :: BasePart
	Wander = Config.Wander or DefaultWander

	local VillageName = Character:GetAttribute("NodeLocation")
	local PathsFolder = NpcPathService:GetPathsFolder()
	local Village = PathsFolder and PathsFolder:FindFirstChild(VillageName)
	if not Village or not Village:IsA("Folder") then
		warn(string.format("[Villager] Missing NPCPaths/%s for %s", tostring(VillageName), Character.Name))
		return
	end
	Paths = Village

	Character:SetAttribute("DefaultWalkSpeed", Trips:NextNumber(Wander.WalkSpeed.Min, Wander.WalkSpeed.Max))
	Character:SetAttribute("SpawnCFrame", Character:GetPivot())
	CharacterShared:UpdateWalkspeed(Character)

	CrimeService:Register(Character, "Villager", OnAlarm)

	local HitboxDetected = Character:FindFirstChild("HitboxDetected")
	if HitboxDetected and HitboxDetected:IsA("BindableEvent") then
		HitboxDetected.Event:Connect(OnAttacked)
	end

	script:GetAttributeChangedSignal("Enabled"):Connect(Restart)
end

return Villager
