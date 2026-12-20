local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Fights that are nobody's crime: two players going at each other, or a player's duel with a guard
-- (NpcDuelService). Village NPCs nearby stop to watch, keeping a ring of space around the fighters
-- so no stray blow reaches them, and turn to follow the fight. Guards let players settle their own
-- fights: they watch like everyone else.
local NpcSpectatorService = Knit.CreateService({
	Name = "NpcSpectatorService",
	Client = {},
})

type Fight = {
	Fighters: { Model },
	-- A guard's duel: NpcDuelService gathers the guards watching it, so spectators are villagers only.
	Duel: boolean,
	Center: Vector3,
	Spread: number,
}

type Spectator = {
	Npc: Model,
	Key: Model,
	Walking: boolean,
}

local TickSeconds = 0.5
-- How far from the fight NPCs notice it, and how far they drift before losing interest.
local NoticeRadius = 45
local LoseRadius = 70
-- How far past the fighters spectators stand, and how close counts as in harm's way (run, then).
local KeepAway = NumberRange.new(14, 24)
local DangerDistance = 8
local MaxSpectators = 8
local CheerChance = 0.35
local ReleaseLinger = 2

local Spectators: { [Model]: Spectator } = {}
local Rolls = Random.new()

local CrimeService
local InCombatService
local NpcChatterService
local NpcDuelService
local NpcPathService
local NpcSpeechService
local NpcTemperService

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function IsAlive(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function MakeFight(Fighters: { Model }, Duel: boolean): Fight
	local Sum = Vector3.zero
	for _, Fighter in Fighters do
		Sum += Fighter:GetPivot().Position
	end
	local Center = Sum / #Fighters

	local Spread = 0
	for _, Fighter in Fighters do
		Spread = math.max(Spread, Flat(Fighter:GetPivot().Position - Center).Magnitude)
	end
	return { Fighters = Fighters, Duel = Duel, Center = Center, Spread = Spread }
end

-- Pairs of players fighting each other, each pair once.
local function FindPlayerFights(Found: { Fight }, Taken: { [Model]: boolean })
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if not IsAlive(Character) or Taken[Character :: Model] or not (Character :: Model):GetAttribute("InCombat") then
			continue
		end

		local Fighters: { Model } = { Character :: Model }
		for Opponent in InCombatService:GetInCombatWith(Character :: Model) or {} do
			if IsAlive(Opponent) and not Taken[Opponent] and Players:GetPlayerFromCharacter(Opponent) then
				table.insert(Fighters, Opponent)
			end
		end
		if #Fighters > 1 then
			for _, Fighter in Fighters do
				Taken[Fighter] = true
			end
			table.insert(Found, MakeFight(Fighters, false))
		end
	end
end

-- Every fight on, and the NPCs already taken by NpcDuelService (fighting or watching as guards).
local function FindFights(): ({ Fight }, { [Model]: boolean })
	local Found: { Fight } = {}
	local Taken: { [Model]: boolean } = {}
	for _, Duel in NpcDuelService:GetDuels() do
		for _, Npc in Duel.Watchers do
			Taken[Npc] = true
		end
		for _, Fighter in Duel.Fighters do
			Taken[Fighter] = true
		end
		table.insert(Found, MakeFight(Duel.Fighters, true))
	end
	FindPlayerFights(Found, Taken)
	return Found, Taken
end

local function NearestFighter(Fight: Fight, Npc: Model): Model
	local Best, BestDistance = Fight.Fighters[1], math.huge
	for _, Fighter in Fight.Fighters do
		local Gap = (Fighter:GetPivot().Position - Npc:GetPivot().Position).Magnitude
		if Gap < BestDistance then
			Best, BestDistance = Fighter, Gap
		end
	end
	return Best
end

-- The fight the NPC is watching: the one with the fighter it was facing, else any still in range.
local function FindFight(Fights: { Fight }, Spectator: Spectator): Fight?
	local Position = Spectator.Npc:GetPivot().Position
	local Closest: Fight? = nil
	for _, Fight in Fights do
		if table.find(Fight.Fighters, Spectator.Key) then
			return Fight
		end
		if (Position - Fight.Center).Magnitude <= Fight.Spread + LoseRadius then
			Closest = Fight
		end
	end
	return Closest
end

local function Release(Npc: Model)
	local Spectator = Spectators[Npc]
	if not Spectator then
		return
	end

	Spectators[Npc] = nil
	NpcPathService:Cancel(Npc)
	NpcTemperService:SetActing(Npc, false)
	NpcChatterService:Disengage(Npc, ReleaseLinger)
end

local function CanSpectate(Npc: Model, Fight: Fight, Taken: { [Model]: boolean }): boolean
	if Spectators[Npc] or Taken[Npc] or (Fight.Duel and NpcChatterService:GetRole(Npc) == "Guard") or not IsAlive(Npc) or Npc:GetAttribute("Downed") or Npc:GetAttribute("InCombat")
		or NpcChatterService:IsEngaged(Npc) or NpcTemperService:IsActing(Npc)
		or (Npc:GetPivot().Position - Fight.Center).Magnitude > Fight.Spread + NoticeRadius then
		return false
	end

	-- One fleeing a real crime by any of the fighters keeps fleeing instead.
	for _, Fighter in Fight.Fighters do
		if CrimeService:Knows(Npc, Fighter) then
			return false
		end
	end
	return CrimeService:CanSee(Npc, Fight.Fighters[1], NoticeRadius + Fight.Spread)
		or CrimeService:CanSee(Npc, Fight.Fighters[2], NoticeRadius + Fight.Spread)
end

local function Join(Npc: Model, Fight: Fight)
	local Key = NearestFighter(Fight, Npc)
	if not NpcChatterService:Engage(Npc, Key) then
		return
	end

	NpcTemperService:SetActing(Npc, true)
	Spectators[Npc] = { Npc = Npc, Key = Key, Walking = false }
	if Rolls:NextNumber() < CheerChance then
		local Role = NpcChatterService:GetRole(Npc) or "Villager"
		NpcSpeechService:SayLine(Npc, Role .. "WatchesFight")
	end
end

-- Steps back out of reach when the fight comes too close, and keeps facing it.
local function KeepClear(Spectator: Spectator, Fight: Fight)
	local Npc = Spectator.Npc
	NpcChatterService:SetFocus(Npc, NearestFighter(Fight, Npc))
	local Away = Flat(Npc:GetPivot().Position - Fight.Center)
	local Gap = Away.Magnitude
	if Spectator.Walking or Gap >= Fight.Spread + KeepAway.Min then
		return
	end

	local Side = if Gap > 0.1 then Away.Unit else Vector3.xAxis
	local Goal = Fight.Center + Side * (Fight.Spread + (KeepAway.Min + KeepAway.Max) / 2)
	local Run = Gap < Fight.Spread + DangerDistance
	Spectator.Walking = true
	task.spawn(function()
		NpcPathService:WalkToPosition(Npc, Goal, function(): boolean
			return Spectators[Npc] == Spectator
		end, Run)
		Spectator.Walking = false
	end)
end

local function Tick()
	local Fights, Taken = FindFights()

	for Npc, Spectator in Spectators do
		local Fight = FindFight(Fights, Spectator)
		if not Fight or Taken[Npc] or not IsAlive(Npc) or Npc:GetAttribute("Downed") or not NpcChatterService:IsEngaged(Npc)
			or (Npc:GetPivot().Position - Fight.Center).Magnitude > Fight.Spread + LoseRadius then
			Release(Npc)
		else
			Spectator.Key = NearestFighter(Fight, Npc)
			KeepClear(Spectator, Fight)
		end
	end

	local Count = 0
	for _ in Spectators do
		Count += 1
	end
	for _, Fight in Fights do
		for _, Npc in NpcChatterService:GetMembers() do
			if Count >= MaxSpectators then
				break
			end
			if CanSpectate(Npc, Fight, Taken) then
				Join(Npc, Fight)
				Count += 1
			end
		end
	end

	task.delay(TickSeconds, Tick)
end

function NpcSpectatorService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	InCombatService = Knit.GetService("InCombatService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcDuelService = Knit.GetService("NpcDuelService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
end

function NpcSpectatorService.KnitStart()
	task.delay(TickSeconds, Tick)
end

return NpcSpectatorService
