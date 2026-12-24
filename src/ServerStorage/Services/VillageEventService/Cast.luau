local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Who plays a part in the village's events (VillageEventService): finding NPCs with nothing better to
-- do, holding them for the length of a scene and letting them go. Whatever else takes one of them away
-- meanwhile (an alarm, a fight) ends its part, and IsHeld says so.
local Cast = {}

type Values = { [string]: string }

-- Nobody sees an NPC this far away come or go.
local UnseenRadius = 110
-- Farther than this from the streets, an NPC walks to them first.
local OffRoadDistance = 3

local Held: { [Model]: boolean } = {}

local CrimeService
local InCombatService
local NpcChatterService
local NpcJusticeService
local NpcPathService
local NpcCrowdService
local NpcSpeechService
local NpcTemperService

function Cast.IsAlive(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

function Cast.CanAct(Character: Model?): boolean
	return Cast.IsAlive(Character) and not (Character :: Model):GetAttribute("Downed")
end

function Cast.Distance(First: Model, Second: Model): number
	local Offset = First:GetPivot().Position - Second:GetPivot().Position
	return Vector3.new(Offset.X, 0, Offset.Z).Magnitude
end

-- Nothing holds the NPC and nothing is on its mind.
function Cast.IsFree(Npc: Model): boolean
	return Cast.CanAct(Npc) and not Npc:GetAttribute("InCombat") and not Npc:GetAttribute("Ragdoll")
		and not NpcChatterService:IsEngaged(Npc) and not NpcTemperService:IsActing(Npc)
		and not CrimeService:IsOutlaw(Npc) and CrimeService:GetFreshestAttacker(Npc) == nil
end

-- The free NPCs of the role within Radius of Center, closest first.
function Cast.FindFree(Village: string, Role: any, Center: Model, Radius: number): { Model }
	local Found: { Model } = {}
	for _, Npc in NpcChatterService:GetMembers(Village, Role) do
		if Npc ~= Center and Cast.Distance(Npc, Center) <= Radius and Cast.IsFree(Npc) then
			table.insert(Found, Npc)
		end
	end
	table.sort(Found, function(First: Model, Second: Model): boolean
		return Cast.Distance(First, Center) < Cast.Distance(Second, Center)
	end)
	return Found
end

-- Holds the NPC for a scene, facing Focus. False when it cannot be held now.
function Cast.Hold(Npc: Model, Focus: Model?): boolean
	if not NpcChatterService:Engage(Npc, Focus) then
		return false
	end

	Held[Npc] = true
	NpcTemperService:SetActing(Npc, true)
	return true
end

function Cast.IsHeld(Npc: Model): boolean
	return Held[Npc] == true and Cast.CanAct(Npc)
end

-- Lets the NPC go back to its day, after standing there for Linger seconds.
function Cast.Release(Npc: Model, Linger: number?)
	if not Held[Npc] then
		return
	end

	Held[Npc] = nil
	NpcTemperService:SetActing(Npc, false)
	NpcCrowdService:Cancel(Npc)
	NpcPathService:Cancel(Npc)
	NpcChatterService:Disengage(Npc, Linger)
end

-- Out of a fight at once, so it can be held again.
function Cast.StopFighting(Npc: Model)
	InCombatService:SetInCombat(Npc, false)
end

function Cast.WalkUp(Npc: Model, Target: Model, Reach: number, Run: boolean?): boolean
	return NpcJusticeService:WalkUp(Npc, Target, Reach, function(): boolean
		return Cast.IsHeld(Npc)
	end, Run)
end

-- Steps back from Threat until it is Gap studs away.
function Cast.BackOff(Npc: Model, Threat: Model, Gap: number)
	local Origin = Threat:GetPivot().Position
	local Offset = Npc:GetPivot().Position - Origin
	local Away = Vector3.new(Offset.X, 0, Offset.Z)
	local Side = if Away.Magnitude > 0.1 then Away.Unit else Vector3.xAxis
	NpcPathService:WalkToPosition(Npc, Npc:GetPivot().Position + Side * math.max(0, Gap - Away.Magnitude), function(): boolean
		return Cast.IsHeld(Npc)
	end, true)
end

-- Whether no player is near enough to notice the NPC vanish.
function Cast.IsUnseen(Npc: Model): boolean
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and Cast.Distance(Character, Npc) < UnseenRadius then
			return false
		end
	end
	return true
end

-- Runs or walks along the streets, from wherever it stands, to somewhere at least Distance away. Yields
-- until it is there.
function Cast.GoFar(Npc: Model, Distance: number, Run: boolean): boolean
	local PathsFolder = NpcPathService:GetPathsFolder()
	local Paths = PathsFolder and PathsFolder:FindFirstChild(NpcChatterService:GetVillage(Npc) or "") :: Folder?
	local Position = Npc:GetPivot().Position
	local Street = if Paths then NpcPathService:GetNearestAreaPoint(Paths, Position) else nil
	if Street and (Vector3.new(Street.X, Position.Y, Street.Z) - Position).Magnitude > OffRoadDistance then
		local Reached = NpcPathService:WalkToPosition(Npc, Street, function(): boolean
			return Cast.IsHeld(Npc)
		end, Run)
		if not Reached or not Cast.IsHeld(Npc) then
			return false
		end
	end

	local Goal = if Paths then NpcPathService:GetRandomPoint(Paths, Npc:GetPivot().Position, Distance) else nil
	return Paths ~= nil and Goal ~= nil and (NpcCrowdService:WalkTo(Npc, Paths, Goal, Run))
end

-- True once the NPC is on its feet, waiting up to Seconds; a kick may have knocked it over.
function Cast.WaitUntilStanding(Npc: Model, Seconds: number): boolean
	task.wait(0.4)
	local Deadline = os.clock() + Seconds
	while Npc:GetAttribute("Ragdoll") and os.clock() < Deadline do
		task.wait(0.2)
	end
	return Cast.CanAct(Npc) and not Npc:GetAttribute("Ragdoll")
end

-- Adds Npc to Values as Key: its name and gender, for lines and news about it.
function Cast.AddPerson(Values: Values, Key: string, Npc: Model)
	Values[Key] = NpcChatterService:GetName(Npc) or "a villager"
	Values[Key .. ".Gender"] = NpcChatterService:GetGender(Npc)
end

-- Waits for the turn of Npc in Group, then says a line of the category. False when it was taken away.
function Cast.Speak(Npc: Model, Line: string, Values: Values?, Group: { Model }): boolean
	NpcSpeechService:WaitTurn(Group)
	if not Cast.IsHeld(Npc) then
		return false
	end
	NpcSpeechService:SayLine(Npc, Line, Values, Group)
	return true
end

function Cast.Start()
	CrimeService = Knit.GetService("CrimeService")
	InCombatService = Knit.GetService("InCombatService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcCrowdService = Knit.GetService("NpcCrowdService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")

	NpcChatterService:OnLeave(function(Npc: Model)
		if Held[Npc] then
			Held[Npc] = nil
			NpcTemperService:SetActing(Npc, false)
		end
	end)
end

return Cast
