local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Rides = require(ServerStorage.Services.Services.NpcRideService.Rides)

-- Taking a village NPC back home, from wherever it went with a player: visiting someone, once it is done
-- there (NpcRideService), or already walking back (NpcHomeService). Any player may offer. The NPC follows
-- them, on foot or behind them on their horse (NpcFollowService), and trusts them more for it.
local NpcRideHomeService = Knit.CreateService({
	Name = "NpcRideHomeService",
	Client = {},
})

type Trip = {
	Npc: Model,
	Player: Player,
	-- Unset while it is still saying goodbye.
	Home: CFrame?,
	-- What it says on the way.
	Lines: { string },
}

export type Answer = "Yes" | "NotYet" | "NoRoom"

local ObjectiveName = "NpcRideHome"
local ObjectiveTitle = "Ride Home"
local LineRadius = 60
local HomeRadius = 50
local ChatSeconds = NumberRange.new(10, 16)
local ReadSeconds = 1.5
local Trust = 4

local Rolls = Random.new()
local Trips: { [Model]: Trip } = {}

local NpcChatterService
local NpcFollowService
local NpcHomeService
local NpcMemoryService
local NpcRideService
local NpcSocialService
local NpcSpeechService
local ObjectiveService
local QuestService

local function Pick<T>(List: { T }): T
	return List[Rolls:NextInteger(1, #List)]
end

local function IsCurrent(Trip: Trip): boolean
	return Trips[Trip.Npc] == Trip
end

local function Say(Npc: Model, Line: string)
	NpcSpeechService:Say(Npc, Line, LineRadius, true, nil, NpcChatterService:GetValues(Npc))
end

local function GetTargetTitle(Trip: Trip): string
	return `{NpcChatterService:GetName(Trip.Npc) or "The villager"}'s home`
end

local function ShowObjective(Trip: Trip, Home: CFrame)
	local Name = NpcChatterService:GetName(Trip.Npc) or "the villager"
	ObjectiveService:AddObjective(Trip.Player, ObjectiveName, {
		{ Name = `Take {Name} home`, TargetAmount = 1, CurrentAmount = 0 },
	}, ObjectiveTitle, false)
	QuestService:CreateTargetAtPosition(Trip.Player, GetTargetTitle(Trip), Home.Position)
end

-- Forgets the trip; false if it was over already.
local function Close(Trip: Trip, Completed: boolean): boolean
	if not IsCurrent(Trip) then
		return false
	end

	Trips[Trip.Npc] = nil
	if Trip.Home and Trip.Player.Parent == Players then
		QuestService:RemoveTarget(Trip.Player, GetTargetTitle(Trip))
		ObjectiveService:ClearObjective(Trip.Player, ObjectiveName, Completed)
	end
	return true
end

-- Says a last line, stays for whoever is talking to it, and walks what is left of the way.
local function GoAlone(Npc: Model, Home: CFrame, Focus: Model?, Line: string?)
	NpcChatterService:Engage(Npc, Focus)
	if Line then
		Say(Npc, Line)
		task.wait(NpcSpeechService:GetWriteWait({ Npc }) + ReadSeconds)
	end
	while NpcSocialService:IsTalkedTo(Npc) do
		NpcSocialService.TalkEnded:Wait()
	end

	NpcChatterService:Disengage(Npc)
	NpcHomeService:Return(Npc, Home)
end

local function Arrive(Trip: Trip, Home: CFrame)
	if not Close(Trip, true) then
		return
	end

	NpcFollowService:Stop(Trip.Npc)
	NpcMemoryService:AddTrust(Trip.Npc, Trip.Player, Trust)
	GoAlone(Trip.Npc, Home, Trip.Player.Character, Pick(Rides.Home))
end

-- The player lost it on the way, or it had something worse to deal with.
local function Fail(Trip: Trip, Home: CFrame, Reason: string)
	if not Close(Trip, false) then
		return
	end

	if Reason == "Taken" then
		NpcHomeService:ReturnLater(Trip.Npc, Home)
	else
		GoAlone(Trip.Npc, Home, nil, Pick(Rides.Left))
	end
end

-- A line at a time. One that comes up while they talk is left out.
local function ChatOnTheWay(Trip: Trip)
	for _, Line in Trip.Lines do
		task.wait(Rolls:NextNumber(ChatSeconds.Min, ChatSeconds.Max))
		if not IsCurrent(Trip) then
			return
		end
		if not NpcSocialService:IsTalkedTo(Trip.Npc) then
			Say(Trip.Npc, Line)
		end
	end
end

local function SetOut(Trip: Trip, Home: CFrame)
	local Npc = Trip.Npc
	NpcChatterService:Disengage(Npc)
	local Following = NpcFollowService:Follow(Npc, Trip.Player, {
		Goal = Home.Position,
		GoalRadius = HomeRadius,
		OnGoal = function()
			Arrive(Trip, Home)
		end,
		OnNear = function()
			Say(Npc, Pick(Rides.Near))
		end,
		OnLag = function()
			Say(Npc, Pick(Rides.Lagging))
		end,
		OnEnd = function(Reason: string)
			if Reason ~= "Stopped" then
				Fail(Trip, Home, Reason)
			end
		end,
	})

	if not Following then
		Trips[Npc] = nil
		NpcHomeService:Return(Npc, Home)
		return
	end
	Trip.Home = Home
	ShowObjective(Trip, Home)
	task.spawn(ChatOnTheWay, Trip)
end

-- What the NPC would say to a ride home from the player now.
function NpcRideHomeService:Ask(Npc: Model, Player: Player): Answer
	if Trips[Npc] or not NpcRideService:CanLeave(Npc) then
		return "NotYet"
	end
	return if NpcFollowService:HasFollower(Player) then "NoRoom" else "Yes"
end

-- The NPC says goodbye to whoever it is with, and goes home with the player.
function NpcRideHomeService:Start(Npc: Model, Player: Player)
	if self:Ask(Npc, Player) ~= "Yes" then
		return
	end

	local Trip: Trip = { Npc = Npc, Player = Player, Home = nil, Lines = NpcRideService:GetBackLines(Npc) }
	Trips[Npc] = Trip
	local Home = NpcRideService:Leave(Npc) or NpcHomeService:Stop(Npc)
	-- The player may be talking to it again by now, even to say they can't after all.
	while Home and IsCurrent(Trip) and NpcSocialService:IsTalkedTo(Npc) do
		NpcSocialService.TalkEnded:Wait()
	end

	if Home and IsCurrent(Trip) and Player.Parent == Players then
		SetOut(Trip, Home)
		return
	end
	Close(Trip, false)
	if Home then
		NpcChatterService:Disengage(Npc)
		NpcHomeService:Return(Npc, Home)
	end
end

-- The player will not take the NPC any further.
function NpcRideHomeService:Stop(Npc: Model, Player: Player)
	local Trip = Trips[Npc]
	if not Trip or Trip.Player ~= Player then
		return
	end

	local Home = Trip.Home
	Close(Trip, false)
	if Home then
		NpcFollowService:Stop(Npc)
		task.spawn(GoAlone, Npc, Home, Player.Character)
	end
end

-- Where a talk between the two starts on the way.
function NpcRideHomeService:GetNode(Npc: Model, Player: Player): string?
	local Trip = Trips[Npc]
	return if Trip and Trip.Player == Player then "RideBack" else nil
end

function NpcRideHomeService.KnitInit()
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcFollowService = Knit.GetService("NpcFollowService")
	NpcHomeService = Knit.GetService("NpcHomeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcRideService = Knit.GetService("NpcRideService")
	NpcSocialService = Knit.GetService("NpcSocialService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	QuestService = Knit.GetService("QuestService")
end

return NpcRideHomeService
