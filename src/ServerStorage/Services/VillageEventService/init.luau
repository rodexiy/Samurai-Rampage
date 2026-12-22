local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Cast = require(ServerStorage.Services.Services.VillageEventService.Cast)
local HelpRequest = require(ServerStorage.Services.Services.VillageEventService.HelpRequest)
local Quarrel = require(ServerStorage.Services.Services.VillageEventService.Quarrel)
local Robbery = require(ServerStorage.Services.Services.VillageEventService.Robbery)

-- Things that happen now and then in a village while a player is around: a villager asks them for help
-- (HelpRequest), two villagers come to blows (Quarrel), a ronin robs someone (Robbery). Each player's
-- surroundings get one event at a time, with a while of ordinary life in between, and what happens is
-- news like any other (NpcNewsService).
local VillageEventService = Knit.CreateService({
	Name = "VillageEventService",
	Client = {},
})

-- Start looks for who could play it near the player and returns the event to run, or nil when it does
-- not fit right now.
type Event = {
	Name: string,
	Weight: number,
	-- How long before the same village sees another of the kind.
	Rest: number,
	Start: (Village: string, Player: Player) -> (() -> ())?,
}

local FirstDelay = NumberRange.new(45, 90)
local Gap = NumberRange.new(70, 150)
-- With nobody around to play in any event, how soon to look again.
local RetrySeconds = 20

local Events: { Event } = {
	{ Name = "HelpRequest", Weight = 40, Rest = 240, Start = HelpRequest.Start },
	{ Name = "Quarrel", Weight = 35, Rest = 180, Start = Quarrel.Start },
	{ Name = "Robbery", Weight = 25, Rest = 360, Start = Robbery.Start },
}

-- When each kind of event last began in each village.
local LastBegan: { [string]: number } = {}
local Running: { [string]: boolean } = {}
local Rolls = Random.new()

local VillageStandingService

local function PickEvent(Pool: { Event }): number
	local Total = 0
	for _, Event in Pool do
		Total += Event.Weight
	end

	local Roll = Rolls:NextNumber() * Total
	for Index, Event in Pool do
		Roll -= Event.Weight
		if Roll <= 0 then
			return Index
		end
	end
	return #Pool
end

local function GetRested(Village: string): { Event }
	local Pool: { Event } = {}
	for _, Event in Events do
		if os.clock() - (LastBegan[Village .. Event.Name] or -math.huge) >= Event.Rest then
			table.insert(Pool, Event)
		end
	end
	return Pool
end

-- Runs one of the events in Pool that fits right now. False when none does.
local function Play(Village: string, Player: Player, Pool: { Event }): boolean
	while #Pool > 0 do
		local Event = table.remove(Pool, PickEvent(Pool)) :: Event
		local Scene = Event.Start(Village, Player)
		if Scene then
			LastBegan[Village .. Event.Name] = os.clock()
			Running[Village] = true
			local Finished, Failure = pcall(Scene)
			Running[Village] = nil
			if not Finished then
				warn(string.format("[VillageEventService] %s failed: %s", Event.Name, tostring(Failure)))
			end
			return true
		end
	end
	return false
end

local function Tick(Player: Player)
	if Player.Parent ~= Players then
		return
	end

	local Character = Player.Character
	local Village = if Cast.CanAct(Character) then VillageStandingService:GetVillageAt((Character :: Model):GetPivot().Position) else nil
	local Played = Village ~= nil and not Running[Village] and Play(Village, Player, GetRested(Village))
	task.delay(if Played then Rolls:NextNumber(Gap.Min, Gap.Max) else RetrySeconds, Tick, Player)
end

local function Watch(Player: Player)
	task.delay(Rolls:NextNumber(FirstDelay.Min, FirstDelay.Max), Tick, Player)
end

function VillageEventService.KnitInit()
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function VillageEventService.KnitStart()
	Cast.Start()
	HelpRequest.Init()
	Quarrel.Init()
	Robbery.Init()

	Players.PlayerAdded:Connect(Watch)
	for _, Player in Players:GetPlayers() do
		Watch(Player)
	end
end

return VillageEventService
