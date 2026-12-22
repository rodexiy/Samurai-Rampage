local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)
local Cast = require(ServerStorage.Services.Services.VillageEventService.Cast)
local Quarrels = require(ServerStorage.Services.Services.VillageEventService.Quarrels)

-- Two villagers have it out in the street until one kicks the other, who may kick back. A guard who
-- sees it comes over and splits them up; with none around they part on bad terms.
local Quarrel = {}

type Values = { [string]: string }

local SearchRadius = 70
local PairRadius = 45
local TalkReach = 4.5
local KickReach = 3.5
local GuardRadius = 75
local GuardHearing = 25
local GuardReach = 6
local HearRadius = 70
local KickBackChance = 0.7
local WitnessRadius = 28
local PartLinger = 2
local KickSeconds = KickConfig.HitDelay + KickConfig.Duration

local Rolls = Random.new()

local CrimeService
local NpcSpeechService
local NpcTemperService
local VillageStandingService

local function IsFighter(Npc: Model): boolean
	local Nature = NpcTemperService:GetNature(Npc)
	return Nature == "Brave" or Nature == "Proud"
end

-- The pair closest to the player, the one to kick being hot-headed if either is.
local function FindPair(Village: string, Character: Model): (Model?, Model?)
	local Free = Cast.FindFree(Village, "Villager", Character, SearchRadius)
	for Index, First in Free do
		for Other = Index + 1, #Free do
			local Second = Free[Other]
			if (IsFighter(First) or IsFighter(Second)) and Cast.Distance(First, Second) <= PairRadius then
				if IsFighter(First) then
					return First, Second
				end
				return Second, First
			end
		end
	end
	return nil, nil
end

-- The nearest guard who noticed the scuffle.
local function FindGuard(Village: string, Npc: Model): Model?
	for _, Guard in Cast.FindFree(Village, "Guard", Npc, GuardRadius) do
		if Cast.Distance(Guard, Npc) <= GuardHearing or CrimeService:CanSee(Guard, Npc, GuardRadius) then
			return Guard
		end
	end
	return nil
end

-- Walks up and kicks. False when the kick never came.
local function Kick(Kicker: Model, Target: Model, Line: string, Values: Values, Group: { Model }): boolean
	if not Cast.WalkUp(Kicker, Target, KickReach) or not Cast.Speak(Kicker, Line, Values, Group) then
		return false
	end

	task.wait(0.6)
	if not Cast.IsHeld(Kicker) then
		return false
	end
	NpcTemperService:WarningKick(Kicker)
	task.wait(KickSeconds + 0.2)
	return true
end

-- Someone standing by has something to say about it.
local function Remark(Village: string, Victim: Model)
	local Witness = Cast.FindFree(Village, "Villager", Victim, WitnessRadius)[1]
	if Witness then
		local Values: Values = {}
		Cast.AddPerson(Values, "V", Victim)
		NpcSpeechService:SayLine(Witness, "VillagerWitnessKick", Values)
	end
end

local function Argue(Kicker: Model, Other: Model, Values: Values, Group: { Model }): boolean
	local Scene = Quarrels[Rolls:NextInteger(1, #Quarrels)]
	for _, Line in Scene do
		NpcSpeechService:WaitTurn(Group)
		if not Cast.IsHeld(Kicker) or not Cast.IsHeld(Other) then
			return false
		end
		NpcSpeechService:Say(if Line[1] == "A" then Kicker else Other, Line[2], HearRadius, false, "Angry", Values, Group)
	end
	return true
end

-- The guard comes between them, hears one excuse and sends both on their way.
local function BreakUp(Guard: Model, Kicker: Model, Other: Model, Values: Values)
	local Group = { Guard, Kicker, Other }
	NpcSpeechService:SayLine(Guard, "GuardStopsQuarrel", Values, Group)
	if not Cast.WalkUp(Guard, Kicker, GuardReach, true) then
		return
	end

	Cast.Speak(Guard, "GuardAsksQuarrel", Values, Group)
	Cast.Speak(Kicker, "QuarrelExcuse", Values, Group)
	Cast.Speak(Other, "QuarrelComplaint", Values, Group)
	Cast.Speak(Guard, "GuardEndsQuarrel", Values, Group)
	NpcSpeechService:WaitTurn(Group)
end

local function Run(Village: string, Kicker: Model, Other: Model)
	local Values: Values = {}
	Cast.AddPerson(Values, "A", Kicker)
	Cast.AddPerson(Values, "B", Other)
	Cast.AddPerson(Values, "Culprit", Kicker)
	Cast.AddPerson(Values, "Victim", Other)
	local Group = { Kicker, Other }

	if not Cast.WalkUp(Kicker, Other, TalkReach) or not Argue(Kicker, Other, Values, Group)
		or not Kick(Kicker, Other, "QuarrelKick", Values, Group) then
		return
	end
	VillageStandingService:RecordAt("Brawl", Other, nil, Values)
	Remark(Village, Other)

	local Guard = FindGuard(Village, Other)
	if Guard and not Cast.Hold(Guard, Kicker) then
		Guard = nil
	end

	-- A guard shouting from down the street does not stop the kick that is already coming.
	local Standing = Cast.WaitUntilStanding(Other, 5)
	if Standing and IsFighter(Other) and Rolls:NextNumber() < KickBackChance then
		Kick(Other, Kicker, "QuarrelKickBack", Values, Group)
		Cast.WaitUntilStanding(Kicker, 5)
	end

	if Guard then
		BreakUp(Guard, Kicker, Other, Values)
		Cast.Release(Guard, PartLinger)
	else
		Cast.Speak(Other, "QuarrelBeaten", Values, Group)
		Cast.Speak(Kicker, "QuarrelGloat", Values, Group)
		NpcSpeechService:WaitTurn(Group)
	end
end

function Quarrel.Start(Village: string, Player: Player): (() -> ())?
	local Character = Player.Character
	if not Character then
		return nil
	end

	local Kicker, Other = FindPair(Village, Character)
	if not Kicker or not Other or not Cast.Hold(Kicker, Other) then
		return nil
	elseif not Cast.Hold(Other, Kicker) then
		Cast.Release(Kicker)
		return nil
	end
	return function()
		Run(Village, Kicker, Other)
		Cast.Release(Other)
		Cast.Release(Kicker, PartLinger)
	end
end

function Quarrel.Init()
	CrimeService = Knit.GetService("CrimeService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

return Quarrel
