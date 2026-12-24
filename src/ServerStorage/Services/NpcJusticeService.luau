local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)
local Compass = require(ReplicatedStorage.Shared.Utils.Compass)

-- How the village watch deals with a player over things that are not crimes worth a blade: quarrels,
-- mocking someone who lies beaten on the ground, running from the watch. A guard handles each such
-- case to its end, one step after another, and every path closes:
--
--   asked   The guard waits for the player's side (dialogue nodes "Dispute", "Questioned", "Caught").
--   chase   The player ran instead: the guard runs after them, unarmed, and kicks them when it catches
--           up ("Stay right there!"); then asks again ("Caught"). Running too often, or too far, and it
--           gives up, but every guard of the village is told to look out for them.
--   escort  The player owns up: the guard walks them to the one they wronged ("come with me").
--   amends  The player apologizes to that one face to face (dialogue node "Amends"), or refuses and
--           gets kicked again.
--
-- A guard who knows the player only by description (they mocked someone who was down, or ran away)
-- stops them on sight and asks whether it was them; lying, making excuses, confessing and defying
-- each lead somewhere else. A guard who asks a wanted player (CrimeService) the same and sees through
-- them acts on the crime as usual. The player says their part through NpcSocialService.
local NpcJusticeService = Knit.CreateService({
	Name = "NpcJusticeService",
	Client = {},
})

-- Dispute: a guard saw a villager kick the player. Reported: a villager ran to a guard about them.
-- Armed: the player drew a blade in the village. Archer: someone was shot and the player carries a bow
-- or a gun (NpcShotService); the one asking may also be the ronin that was shot, who answers to nobody.
export type Kind = "Dispute" | "Reported" | "Sought" | "Fled" | "Wanted" | "Armed" | "Archer"
export type Answer = "Blame" | "Sorry" | "Defy" | "Lie" | "Excuse" | "Confess" | "Explain" | "Insult" | "Apologize" | "Mumble" | "Refuse" | "TalkBack" | "Threaten" | "Plead"
type Phase = "Gathering" | "Asking" | "Chasing" | "Escorting" | "Amends" | "Closed"

type Case = {
	Guard: Model,
	Player: Player,
	Kind: Kind,
	-- The one the player wronged, who is owed an apology.
	Victim: Model?,
	-- What a villager in a dispute says the player did (NpcTemperService reasons).
	Reason: string?,
	Phase: Phase,
	-- The dialogue node the player gets from Speaker.
	Node: string,
	-- Who waits for the player to talk now: the guard while asking, the victim while making amends.
	Speaker: Model?,
	-- The case holds the victim in place (NpcChatterService) and lets it go when it closes.
	VictimHeld: boolean,
	Chases: number,
	Defiance: number,
	-- Half-hearted apologies made since the guard last demanded a proper one.
	Mumbles: number,
	-- How long ago the guard last saw the player run, when it half recognizes them.
	Elapsed: number,
	-- The guard's last line asking for something, which the player's comebacks answer.
	Prompt: string?,
	-- Archer: what the player carries, whether it was seen in their hands, and whether they owned up.
	Weapon: string?,
	Drawn: boolean?,
	Confessed: boolean?,
	-- Every step takes a new token; a step still running with an old one stops.
	Token: number,
}

-- A guard told to look out for a player. Since is when it happened; Own marks the guard the player
-- ran from itself, who knows their face.
type Lookout = { Kind: Kind, Victim: Model?, NextStop: number, Since: number?, Own: boolean? }

local TickSeconds = 0.5
local ConfrontReach = 6
local DisputeRadius = 45
local AnswerSeconds = 15
local FleeRadius = 24
local ChaseSeconds = 45
local ChaseLoseDistance = 110
local ChaseStep = 0.3
local ChaseSight = 80
local CatchReach = 4
local KickReach = 3.5
local MaxChases = 3
local MaxDefiance = 3
local EscortStray = 30
local EscortStraySeconds = 2.5
-- Pulling away this fast (studs a second) past EscortWaitGap is running off: the chase starts at once.
local EscortRunSpeed = 9
-- A chase is lost once the player has been out of the guard's sight this long.
local ChaseLostSeconds = 6
-- How long a guard who passed the word on waits before the next one passes it on.
local RelayDelay = 1.5
-- A guard the player ran from knows them on sight for this long, and goes straight after them;
-- after that it only half remembers the face, the more vaguely the closer it gets to VagueSeconds.
-- Nobody stops looking out for the player until they make amends (see Resolve).
local RecentSeconds = 120
local VagueSeconds = 900
local RecognizeRadius = 40
-- How close a guard comes to an armed player before telling them to sheathe, and how long it gives them.
local ArmedReach = 9
local LowerSeconds = 6
local EscortWaitGap = 16
local EscortNagSeconds = 7
local EscortSeconds = 120
local AmendsReach = 9
local AmendsSeconds = 16
local LookoutRadius = 22
local StopReach = 7
local StopCooldown = 60
local ReportRadius = 160
local DefianceRadius = 40
local GrudgeLeaveRadius = 35
local GrudgeWaitSeconds = 20
-- How far beyond where they stood when asked the player must go before it counts as running off
-- (a kick sends them flying a bit).
local FleeMargin = 8
local CaseLinger = 4
-- How likely a ronin takes the player's word that it wasn't them who shot it, by nature.
local RoninBelief: { [string]: number } = { Stoic = 0.75, Proud = 0.45, Brave = 0.3 }
local KickRecover = KickConfig.HitDelay + KickConfig.Duration + 0.6
-- How bad the reason a villager gives sounds to a guard.
local Severity: { [string]: number } = { Stare = 0.5, Follow = 1, Insult = 1, Threaten = 1.5, Kick = 1.5 }
local AccuseLines: { [string]: string } = {
	Kick = "VillagerAccuseKick",
	Stare = "VillagerAccuseStare",
	Follow = "VillagerAccuseFollow",
	Insult = "VillagerAccuseInsult",
	Threaten = "VillagerAccuseThreat",
}
-- How many guards a beaten and mocked NPC goes to tell.
local ReportCounts: { [string]: number } = { Guard = 3, Villager = 1 }

local Cases: { [Player]: Case } = {}
local Lookouts: { [Model]: { [Player]: Lookout } } = setmetatable({}, { __mode = "k" }) :: any
local Grudges: { [Model]: { [Player]: boolean } } = setmetatable({}, { __mode = "k" }) :: any
local DownedBy: { [Model]: Player } = setmetatable({}, { __mode = "k" }) :: any
local SummonCallbacks: { (Player, Model) -> () } = {}
local HumiliateCallbacks: { (Model, Player) -> () } = {}
local ReleaseCallbacks: { (Player, Model) -> () } = {}
-- Guards on their way to pass word on, by a token the walk checks; spotting the player stops it.
local Relaying: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
-- Word a guard was passing on when it spotted the player; it goes back to it once done with them.
type Relay = { Player: Player, Lookout: Lookout, Line: string, Values: { [string]: string } }
local RelayArgs: { [Model]: Relay } = setmetatable({}, { __mode = "k" }) :: any
local PendingRelays: { [Model]: Relay } = setmetatable({}, { __mode = "k" }) :: any
local PassOn: (Teller: Model, Player: Player, Lookout: Lookout, Line: string, Values: { [string]: string }) -> ()
local Rolls = Random.new()

local CrimeService
local DamageService
local WeaponService
local MovementService
local NpcChatterService
local NpcMemoryService
local NpcNewsService
local NpcPathService
local NpcRoninService
local NpcShotService
local NpcSpeechService
local NpcTemperService

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function IsAlive(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function Distance(First: Model, Second: Model): number
	return Flat(First:GetPivot().Position - Second:GetPivot().Position).Magnitude
end

local function GetCharacter(Case: Case): Model?
	local Character = Case.Player.Character
	return if IsAlive(Character) and not (Character :: Model):GetAttribute("Downed") then Character else nil
end

local function IsCurrent(Case: Case, Token: number): boolean
	return Cases[Case.Player] == Case and Case.Token == Token and Case.Phase ~= "Closed"
end

local function NextToken(Case: Case): number
	Case.Token += 1
	return Case.Token
end

local function GetValues(Case: Case): { [string]: string }
	local Values = NpcChatterService:GetValues(Case.Guard)
	local Victim = Case.Victim
	Values.V = if Victim then NpcChatterService:GetName(Victim) or "him" else "him"
	if Victim then
		Values["V.Gender"] = NpcChatterService:GetGender(Victim)
	end
	Values.P = Case.Player.DisplayName
	if Case.Weapon then
		Values.Weapon = Case.Weapon
	end
	return Values
end

-- Everyone the case is between, who speak one at a time.
local function GetSpeakers(Case: Case): { Model }
	local Speakers = { Case.Guard }
	if Case.Victim then
		table.insert(Speakers, Case.Victim)
	end
	if Case.Player.Character then
		table.insert(Speakers, Case.Player.Character)
	end
	return Speakers
end

-- Says the line once whoever is speaking is done, without holding up the caller.
local function Say(Npc: Model, Name: string, Case: Case)
	local Values = GetValues(Case)
	local Speakers = GetSpeakers(Case)
	task.spawn(function()
		NpcSpeechService:WaitTurn(Speakers)
		NpcSpeechService:SayLine(Npc, Name, Values, Speakers)
	end)
end

-- Waits for whoever is speaking to be done, then says the line: for a question the options answer.
local function SayNow(Npc: Model, Name: string, Case: Case)
	local Speakers = GetSpeakers(Case)
	NpcSpeechService:WaitTurn(Speakers)
	NpcSpeechService:SayLine(Npc, Name, GetValues(Case), Speakers)
end

-- A line for the talk to say, and what it mentions.
local function Draw(Name: string, Case: Case): (string?, { [string]: string }?)
	return NpcSpeechService:DrawLine(Name), GetValues(Case)
end

-- The guard demands something of the player; what they can say back depends on it (GetPrompt).
local function Demand(Case: Case, Name: string)
	Case.Prompt = Name
	Say(Case.Guard, Name, Case)
end

-- The one owed an apology chimes in, when it is someone other than the guard and still there.
local function VictimSays(Case: Case, Name: string, Delay: number)
	local Victim = Case.Victim
	if not Victim or Victim == Case.Guard or not Case.VictimHeld then
		return
	end

	local Token = Case.Token
	task.delay(Delay, function()
		if IsCurrent(Case, Token) and IsAlive(Victim) then
			Say(Victim, Name, Case)
		end
	end)
end

local function Notify(Callbacks: { (Player, Model) -> () }, Player: Player, Npc: Model)
	for _, Callback in Callbacks do
		task.spawn(Callback, Player, Npc)
	end
end

-- Hands the conversation to Npc: whoever had it before lets the player go.
local function SetSpeaker(Case: Case, Npc: Model?, Quiet: boolean?)
	local Old = Case.Speaker
	Case.Speaker = Npc
	if Old and Old ~= Npc then
		Notify(ReleaseCallbacks, Case.Player, Old)
	end
	if Npc and not Quiet then
		Notify(SummonCallbacks, Case.Player, Npc)
	end
end

-- Walks Npc up to Target, following it as it moves, until within Reach. False when it gave up.
local function WalkUp(Npc: Model, Target: Model, Reach: number, Continue: () -> boolean, Run: boolean?): boolean
	for _ = 1, 6 do
		if not Continue() or not IsAlive(Target) or not IsAlive(Npc) then
			return false
		end
		if Distance(Npc, Target) <= Reach then
			return true
		end

		local Offset = Flat(Npc:GetPivot().Position - Target:GetPivot().Position)
		local Side = if Offset.Magnitude > 0.1 then Offset.Unit else Vector3.xAxis
		NpcPathService:WalkToPosition(Npc, Target:GetPivot().Position + Side * (Reach * 0.6), Continue, Run)
	end

	return IsAlive(Target) and Distance(Npc, Target) <= Reach
end

local function SetLookout(Guard: Model, Player: Player, Lookout: Lookout)
	local Watched = Lookouts[Guard]
	if not Watched then
		Watched = {}
		Lookouts[Guard] = Watched
	end
	Watched[Player] = Lookout
end

-- Guards stop looking out for the player: all of them, or only those looking out on Victim's behalf.
local function ClearLookouts(Player: Player, Victim: Model?)
	for _, Watched in Lookouts do
		local Lookout = Watched[Player]
		if Lookout and (Victim == nil or Lookout.Victim == Victim or Lookout.Kind == "Fled") then
			Watched[Player] = nil
		end
	end
end

local function DelayLookouts(Player: Player)
	for _, Watched in Lookouts do
		local Lookout = Watched[Player]
		if Lookout then
			Lookout.NextStop = os.clock() + StopCooldown
		end
	end
end

-- Lets everyone involved go. Release drops the guard at once (it has something else to do).
local function CloseCase(Case: Case, Release: boolean?)
	if Case.Phase == "Closed" then
		return
	end

	Case.Phase = "Closed"
	Case.Token += 1
	SetSpeaker(Case, nil)
	if Cases[Case.Player] == Case then
		Cases[Case.Player] = nil
	end
	DelayLookouts(Case.Player)
	if Case.Kind == "Archer" then
		NpcShotService:Settle(Case.Guard, Case.Player, Case.Drawn == true or Case.Confessed == true)
	end

	local Guard = Case.Guard
	NpcPathService:Cancel(Guard)
	MovementService:SetNpcRunning(Guard, false)
	NpcTemperService:SetActing(Guard, false)
	NpcChatterService:Disengage(Guard, if Release then nil else CaseLinger)

	-- Back to telling the others, if the player is still someone to look out for.
	local Pending = PendingRelays[Guard]
	PendingRelays[Guard] = nil
	if Pending then
		task.delay(CaseLinger, PassOn, Guard, Pending.Player, Pending.Lookout, Pending.Line, Pending.Values)
	end
	if Case.VictimHeld and Case.Victim and Case.Victim ~= Guard then
		NpcChatterService:Disengage(Case.Victim, CaseLinger)
	end
end

-- Runs Step a moment later (after the line just said), unless the case moved on in between.
local function After(Case: Case, Seconds: number, Step: (Case) -> ())
	local Token = Case.Token
	task.delay(Seconds, function()
		if IsCurrent(Case, Token) then
			Step(Case)
		end
	end)
end

-- The guard sees through the player: a wanted one is a criminal again, and one with a bow is the
-- shooter. A ronin fights them itself.
local function Accuse(Case: Case)
	local Character = Case.Player.Character
	local Guard, Victim = Case.Guard, Case.Victim
	CloseCase(Case, true)
	if NpcChatterService:GetRole(Guard) == "Ronin" then
		NpcRoninService:Attack(Guard, Case.Player)
	elseif Character then
		if Case.Kind == "Archer" and Victim then
			CrimeService:SetVictim(Character, Victim)
		end
		CrimeService:Accuse(Guard, Character)
	end
end

-- Asked about a shot, running off with the weapon still in hand says it all, and a ronin takes any
-- answer but a word as a yes.
local function IsGuilty(Case: Case): boolean
	return Case.Kind == "Wanted"
		or (Case.Kind == "Archer" and (Case.Drawn == true or NpcChatterService:GetRole(Case.Guard) == "Ronin"))
end

local function NewCase(Guard: Model, Player: Player, Kind: Kind, Victim: Model?): Case
	return {
		Guard = Guard,
		Player = Player,
		Kind = Kind,
		Victim = Victim,
		Reason = nil,
		Phase = "Gathering",
		Node = "Questioned",
		Speaker = nil,
		VictimHeld = false,
		Chases = 0,
		Defiance = 0,
		Mumbles = 0,
		Elapsed = 0,
		Prompt = nil,
		Token = 0,
	}
end

local Ask: (Case: Case, Node: string) -> ()
local Chase: (Case: Case, Line: string?) -> ()
local Escort: (Case: Case) -> ()
local Amends: (Case: Case) -> ()

-- Nobody left to apologize to: the player answers to the watch instead, and the guards looking out
-- on the victim's behalf now just want that.
local function VictimGone(Case: Case)
	local Gone = Case.Victim
	Case.Victim = nil
	for _, Watched in Lookouts do
		local Lookout = Watched[Case.Player]
		if Lookout and Lookout.Victim == Gone then
			Lookout.Victim = nil
		end
	end

	Say(Case.Guard, "GuardVictimGone", Case)
	After(Case, 2.5, function(Current: Case)
		Ask(Current, "Caught")
	end)
end

-- On to the one the player wronged: right there, a walk away, or nobody left to apologize to.
local function ProceedToVictim(Case: Case)
	local Victim = Case.Victim
	local Character = GetCharacter(Case)
	if not Victim or not IsAlive(Victim) then
		VictimGone(Case)
	elseif Victim == Case.Guard or (Character and Distance(Character, Victim) <= AmendsReach + 5) then
		Amends(Case)
	else
		Escort(Case)
	end
end

-- A kick is beyond denying (the guard saw it, or the one kicked says so): no questions, the guard
-- tells the player to apologize, there and then if the victim is at hand, or to follow it there.
local function DemandApology(Case: Case)
	local Victim = Case.Victim
	local Character = GetCharacter(Case)
	local Near = Victim ~= nil and Character ~= nil and Distance(Character, Victim) <= AmendsReach + 5
	SayNow(Case.Guard, if Near then "GuardKickApologizeNow" else "GuardKickFollowMe", Case)
	After(Case, 1.8, ProceedToVictim)
end

-- Too much: the guard is done talking. The guards in earshot hear about
-- the player; the others have to be told.
local function GiveUpOnPlayer(Case: Case)
	local Guard, Player = Case.Guard, Case.Player
	Say(Guard, "GuardFinalWarning", Case)
	for _, Other in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Guard), "Guard") do
		if Distance(Guard, Other) <= DefianceRadius then
			NpcMemoryService:AddTrust(Other, Player, -15)
		end
	end

	-- Still owed amends: the guard keeps an eye out and passes the word on, like for one who ran.
	local Values = GetValues(Case)
	local Memory = NpcMemoryService:Peek(Guard, Player)
	Values.Who = if Memory and Memory.Met then Player.DisplayName else "a stranger"
	CloseCase(Case)
	local Now = os.clock()
	local Lookout: Lookout = { Kind = "Sought", Victim = Case.Victim, NextStop = Now + StopCooldown, Since = Now }
	SetLookout(Guard, Player, Lookout)
	task.delay(4, PassOn, Guard, Player, Lookout, "GuardRelaysDefiance", Values)
end

-- The guard walks up and kicks the player for their mouth, then asks again.
local function Punish(Case: Case)
	if Case.Defiance >= MaxDefiance then
		GiveUpOnPlayer(Case)
		return
	end

	local Character = GetCharacter(Case)
	if not Character then
		CloseCase(Case)
		return
	end

	Case.Phase = "Gathering"
	SetSpeaker(Case, nil)
	local Token = NextToken(Case)
	local Guard = Case.Guard
	task.spawn(function()
		NpcChatterService:SetFocus(Guard, Character)
		if not WalkUp(Guard, Character, KickReach, function(): boolean
			return IsCurrent(Case, Token)
		end) then
			if IsCurrent(Case, Token) then
				Chase(Case)
			end
			return
		end

		NpcTemperService:WarningKick(Guard)
		VictimSays(Case, "VictimSeesKick", 0.8)
		task.wait(KickRecover)
		if IsCurrent(Case, Token) then
			SayNow(Guard, "GuardCaughtAsk", Case)
		end
		if IsCurrent(Case, Token) then
			Ask(Case, "Caught")
		end
	end)
end

local function Silent(Case: Case)
	if Case.Node == "Dispute" then
		Say(Case.Guard, "GuardDisputeSilent", Case)
		After(Case, 2, ProceedToVictim)
	elseif Case.Kind == "Archer" and Case.Node == "Archer" then
		if IsGuilty(Case) then
			Say(Case.Guard, if NpcChatterService:GetRole(Case.Guard) == "Ronin" then "RoninArcherDoubts" else "GuardArcherAccuses", Case)
			After(Case, 1.5, Accuse)
		else
			Say(Case.Guard, "GuardSilence", Case)
			NpcMemoryService:AddTrust(Case.Guard, Case.Player, -5)
			CloseCase(Case)
		end
	elseif Case.Kind == "Wanted" then
		Say(Case.Guard, "GuardQuestionedSilent", Case)
		After(Case, 1.5, Accuse)
	elseif Case.Victim then
		Say(Case.Guard, if Case.Node == "Caught" then "GuardCaughtSilent" else "GuardQuestionedSilent", Case)
		After(Case, 2, ProceedToVictim)
	else
		Say(Case.Guard, "GuardSilence", Case)
		NpcMemoryService:AddTrust(Case.Guard, Case.Player, -5)
		CloseCase(Case)
	end
end

-- Waits for the player to answer Speaker: running off starts a chase, silence answers for them.
local function WatchAnswer(Case: Case, Token: number, Speaker: Model, OnSilence: (Case) -> ())
	local Deadline = os.clock() + (if Case.Phase == "Amends" then AmendsSeconds else AnswerSeconds)
	local Start = GetCharacter(Case)
	local Limit = if Start then math.max(FleeRadius, Distance(Speaker, Start) + FleeMargin) else FleeRadius
	while IsCurrent(Case, Token) do
		local Character = GetCharacter(Case)
		if not Character or not IsAlive(Speaker) then
			CloseCase(Case)
			return
		end
		-- Aiming at whoever asks is an answer.
		if Case.Kind == "Archer" and Case.Node == "Archer" and Character:GetAttribute("BowDrawing") then
			Accuse(Case)
			return
		end
		if Distance(Speaker, Character) > Limit then
			if IsGuilty(Case) then
				Accuse(Case)
			else
				-- All it has on them is that they ran.
				if Case.Node == "Archer" then
					Case.Victim = nil
				end
				Chase(Case)
			end
			return
		end
		if os.clock() >= Deadline then
			OnSilence(Case)
			return
		end
		task.wait(TickSeconds)
	end
end

function Ask(Case: Case, Node: string)
	local Character = GetCharacter(Case)
	if not Character then
		CloseCase(Case)
		return
	end

	Case.Phase = "Asking"
	Case.Node = Node
	local Token = NextToken(Case)
	NpcChatterService:SetFocus(Case.Guard, Character)
	SetSpeaker(Case, Case.Guard)
	task.spawn(WatchAnswer, Case, Token, Case.Guard, Silent)
end

local function AmendsSilent(Case: Case)
	Say(Case.Guard, "GuardAmendsSilent", Case)
	NpcMemoryService:AddTrust(Case.Guard, Case.Player, -5)
	if Case.Victim then
		NpcMemoryService:AddTrust(Case.Victim, Case.Player, -5)
	end
	CloseCase(Case)
end

-- The apology didn't do: the guard demanded a proper one, and the victim still waits for it.
local function AmendsAgain(Case: Case)
	local Victim = Case.Victim
	local Character = GetCharacter(Case)
	if not Victim or not IsAlive(Victim) then
		VictimGone(Case)
		return
	end
	if not Character then
		CloseCase(Case)
		return
	end

	Case.Phase = "Amends"
	Case.Node = "AmendsRedo"
	local Token = NextToken(Case)
	NpcChatterService:SetFocus(Case.Guard, Character)
	SetSpeaker(Case, Victim)
	task.spawn(WatchAnswer, Case, Token, Victim, AmendsSilent)
end

function Amends(Case: Case)
	local Victim = Case.Victim
	local Character = GetCharacter(Case)
	if not Victim or not IsAlive(Victim) then
		VictimGone(Case)
		return
	end
	if not Character then
		CloseCase(Case)
		return
	end

	Case.Phase = "Amends"
	Case.Node = "Amends"
	local Token = NextToken(Case)
	NpcChatterService:SetFocus(Case.Guard, Character)
	if Case.VictimHeld then
		NpcChatterService:SetFocus(Victim, Character)
	end
	if Victim ~= Case.Guard then
		Say(Case.Guard, "GuardAmendsPrompt", Case)
	end
	SetSpeaker(Case, Victim)
	task.spawn(WatchAnswer, Case, Token, Victim, AmendsSilent)
end

-- The player was caught: a kick, "stay right there!", and the guard asks for an explanation.
local function Catch(Case: Case, Token: number)
	local Guard = Case.Guard
	MovementService:SetNpcRunning(Guard, false)
	Say(Guard, "GuardCatch", Case)
	task.wait(0.3)
	local Character = GetCharacter(Case)
	if not IsCurrent(Case, Token) or not Character then
		return
	end

	if Distance(Guard, Character) > CatchReach + 1.5 then
		-- Slipped away at the last moment; the chase goes on.
		Case.Chases -= 1
		Chase(Case)
		return
	end

	NpcTemperService:WarningKick(Guard)
	task.wait(KickRecover)
	if IsCurrent(Case, Token) then
		SayNow(Guard, "GuardCaughtAsk", Case)
	end
	if IsCurrent(Case, Token) then
		Ask(Case, "Caught")
	end
end

-- The player ran too far or too often. The guard stops, keeps an eye out itself, and goes to tell
-- the nearest guard, who tells the next, and so on through the village.
local function GiveUpChase(Case: Case)
	local Guard, Player = Case.Guard, Case.Player
	Say(Guard, "GuardGivesUp", Case)
	NpcMemoryService:AddTrust(Guard, Player, -10)

	local Character = GetCharacter(Case)
	local Memory = NpcMemoryService:Peek(Guard, Player)
	local Values = GetValues(Case)
	Values.Who = if Memory and Memory.Met then Player.DisplayName else "a stranger"
	Values.Direction = if Character then Compass.GetDirection(Guard:GetPivot().Position, Character:GetPivot().Position) else "somewhere"

	-- Closing the case first: it would hold off every lookout on the player for a while.
	CloseCase(Case, true)
	local Now = os.clock()
	local Lookout: Lookout = { Kind = "Fled", Victim = Case.Victim, NextStop = Now + 2, Since = Now, Own = true }
	SetLookout(Guard, Player, Lookout)
	task.delay(2.5, PassOn, Guard, Player, Lookout, "GuardRelaysFled", Values)
end

-- Straight at the player when in sight, around whatever is in the way otherwise.
local function GetChaseGoal(Guard: Model, Character: Model): Vector3
	local Goal = Character:GetPivot().Position
	if CrimeService:CanSee(Guard, Character, ChaseSight) then
		return Goal
	end

	local Points = NpcPathService:GetDetour(Guard:GetPivot().Position, Goal)
	return if Points and Points[1] then Points[1] else Goal
end

-- Line replaces the usual shout as the chase starts.
function Chase(Case: Case, Line: string?)
	Case.Chases += 1
	SetSpeaker(Case, nil)
	if Case.Chases > MaxChases then
		GiveUpChase(Case)
		return
	end

	Line = Line or if Case.Phase == "Escorting" then "GuardEscortFled" else "GuardChaseStart"
	Case.Phase = "Chasing"
	local Token = NextToken(Case)
	local Guard = Case.Guard
	Say(Guard, Line :: string, Case)
	task.spawn(function()
		local Humanoid = Guard:FindFirstChildWhichIsA("Humanoid")
		local Started = os.clock()
		local LastSeen = Started
		NpcPathService:Cancel(Guard)
		local Character = GetCharacter(Case)
		if Character then
			NpcChatterService:SetFocus(Guard, Character)
		end
		MovementService:SetNpcRunning(Guard, true)

		while IsCurrent(Case, Token) do
			Character = GetCharacter(Case)
			if not Character or not Humanoid or not IsAlive(Guard) then
				CloseCase(Case)
				break
			end

			local Gap = Distance(Guard, Character)
			if Gap <= CatchReach then
				Catch(Case, Token)
				break
			end
			local Seen = CrimeService:CanSee(Guard, Character, ChaseSight)
			if Seen then
				LastSeen = os.clock()
			end
			if os.clock() - LastSeen > ChaseLostSeconds or (Gap > ChaseLoseDistance and not Seen)
				or os.clock() - Started > ChaseSeconds then
				GiveUpChase(Case)
				break
			end

			Humanoid:MoveTo(GetChaseGoal(Guard, Character))
			task.wait(ChaseStep)
		end

		MovementService:SetNpcRunning(Guard, false)
	end)
end

function Escort(Case: Case)
	local Victim = Case.Victim
	if not Victim or not IsAlive(Victim) then
		VictimGone(Case)
		return
	end

	Case.Phase = "Escorting"
	SetSpeaker(Case, nil)
	local Token = NextToken(Case)
	-- The one owed an apology waits where it is, if nothing else holds it.
	if not Case.VictimHeld and NpcChatterService:Engage(Victim) then
		Case.VictimHeld = true
	end

	local Guard = Case.Guard
	local Walk = { Walking = false, Waiting = false }
	local function KeepWalking(): boolean
		return IsCurrent(Case, Token) and not Walk.Waiting
	end

	task.spawn(function()
		local Strayed = 0
		local LastNag = 0
		local Started = os.clock()
		local LastGap: number? = nil
		while IsCurrent(Case, Token) do
			local Character = GetCharacter(Case)
			if not Character or not IsAlive(Guard) then
				CloseCase(Case)
				return
			end
			-- Never found it (it keeps running off, say): the guard lets it go.
			if not IsAlive(Victim) or os.clock() - Started > EscortSeconds then
				VictimGone(Case)
				return
			end
			if Distance(Guard, Victim) <= AmendsReach and Distance(Character, Victim) <= AmendsReach + 5 then
				NpcPathService:Cancel(Guard)
				Amends(Case)
				return
			end

			local Gap = Distance(Guard, Character)
			local Running = LastGap ~= nil and Gap > EscortWaitGap and (Gap - LastGap) / TickSeconds >= EscortRunSpeed
			LastGap = Gap
			Strayed = if Gap > EscortStray then Strayed + TickSeconds else 0
			if Running or Strayed >= EscortStraySeconds then
				NpcPathService:Cancel(Guard)
				Chase(Case)
				return
			end

			-- Waits for the player to catch up, then leads on.
			Walk.Waiting = Gap > EscortWaitGap
			if Walk.Waiting then
				NpcPathService:Cancel(Guard)
				NpcChatterService:SetFocus(Guard, Character)
				if os.clock() - LastNag > EscortNagSeconds then
					LastNag = os.clock()
					Say(Guard, "GuardEscortWait", Case)
				end
			elseif not Walk.Walking and Distance(Guard, Victim) > AmendsReach then
				Walk.Walking = true
				NpcChatterService:SetFocus(Guard, nil)
				task.spawn(function()
					WalkUp(Guard, Victim, AmendsReach - 2, KeepWalking)
					Walk.Walking = false
				end)
			end

			task.wait(TickSeconds)
		end
	end)
end

local function DropGrudge(Npc: Model, Player: Player)
	local Held = Grudges[Npc]
	if Held then
		Held[Player] = nil
	end
end

-- The case is over and the player made their peace: whoever was looking out for them on the
-- victim's behalf stops, and a wanted player is forgiven.
local function Resolve(Case: Case)
	local Character = Case.Player.Character
	if Case.Kind == "Wanted" and Character then
		CrimeService:Pardon(Character)
	end
	if Case.Victim then
		DropGrudge(Case.Victim, Case.Player)
	end
	ClearLookouts(Case.Player, Case.Victim)
	CloseCase(Case)
end

local function Closing(Line: string?): (Case) -> ()
	return function(Case: Case)
		if Line then
			Say(Case.Guard, Line, Case)
		end
		Resolve(Case)
	end
end

-- Closing, for an apology the victim accepted.
local function ClosingForgiven(Line: string?): (Case) -> ()
	local Close = Closing(Line)
	return function(Case: Case)
		if Case.Victim then
			NpcTemperService:Forgive(Case.Victim, Case.Player)
		end
		Close(Case)
	end
end

-- How likely the guard is to believe the player, from Base: it trusts people it likes, and it never
-- believes a lie about what it saw itself.
local function Believes(Case: Case, Base: number): boolean
	if Case.Victim == Case.Guard then
		return false
	end

	local Trust = NpcMemoryService:GetTrust(Case.Guard, Case.Player)
	return Rolls:NextNumber() < Base + Trust / 150
end

-- A believed player goes free; this guard stops looking out for them.
local function LetGo(Case: Case)
	local Watched = Lookouts[Case.Guard]
	if Watched then
		Watched[Case.Player] = nil
	end
	CloseCase(Case)
end

type Handler = (Case: Case, Answer: Answer) -> (string?, { [string]: string }?)

local function AnswerDispute(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Guard, Victim, Player = Case.Guard, Case.Victim :: Model, Case.Player
	if Answer == "Blame" then
		local Trust = NpcMemoryService:GetTrust(Guard, Player)
		local Odds = 0.2 + math.max(Trust, 0) / 120 - (Severity[Case.Reason or ""] or 1) * 0.1
		local Wanted = Player.Character ~= nil and Player.Character:GetAttribute("Bounted") == true
		if not Wanted and (Trust >= 40 or Rolls:NextNumber() < Odds) then
			NpcTemperService:Soothe(Victim, Player, 200)
			NpcMemoryService:AddTrust(Victim, Player, -5)
			if Case.Kind == "Dispute" then
				task.delay(2.2, function()
					NpcSpeechService:SayLine(Victim, "VillagerGrumble")
				end)
			end
			After(Case, 2.5, CloseCase)
			return Draw(if Case.Kind == "Reported" then "GuardDismissesReport" else "GuardSidesPlayer", Case)
		end

		After(Case, 2.5, ProceedToVictim)
		return Draw("GuardDemandsAmends", Case)
	elseif Answer == "Sorry" then
		NpcMemoryService:AddTrust(Guard, Player, 2)
		After(Case, 2.5, ProceedToVictim)
		return Draw("GuardRedirectApology", Case)
	end

	Case.Defiance += 1
	NpcMemoryService:AddTrust(Guard, Player, -10)
	After(Case, 1.5, Punish)
	return Draw("GuardDefied", Case)
end

local function AnswerCaught(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Guard, Player = Case.Guard, Case.Player
	if Answer == "Apologize" then
		NpcMemoryService:AddTrust(Guard, Player, 2)
		if not Case.Victim then
			After(Case, 2.5, Closing(nil))
			return Draw("GuardCaughtSorryNoVictim", Case)
		elseif Case.Victim == Guard then
			After(Case, 2.5, Amends)
			return Draw("GuardConfessToVictim", Case)
		end
		After(Case, 2.5, ProceedToVictim)
		return Draw("GuardCaughtSorryEscort", Case)
	elseif Answer == "Explain" then
		if Believes(Case, 0.3 - Case.Chases * 0.08) then
			After(Case, 2.5, LetGo)
			return Draw("GuardExplainBelieved", Case)
		end
		After(Case, 2.5, if Case.Victim then ProceedToVictim else CloseCase)
		return Draw("GuardExplainRejected", Case)
	end

	Case.Defiance += 1
	NpcMemoryService:AddTrust(Guard, Player, -10)
	After(Case, 1.5, Punish)
	return Draw("GuardInsulted", Case)
end

local function AnswerQuestioned(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Guard, Player = Case.Guard, Case.Player
	local Wanted = Case.Kind == "Wanted"
	if Answer == "Lie" or Answer == "Excuse" then
		local Base = if Answer == "Lie" then (if Wanted then 0.35 else 0.45) else (if Case.Kind == "Fled" then 0.45 else 0.3)
		local Memory = NpcMemoryService:Peek(Guard, Player)
		if Memory and Memory.Met then
			Base -= 0.25
		end
		if Believes(Case, Base) then
			After(Case, 2.5, LetGo)
			return Draw(if Answer == "Lie" then "GuardLieBelieved" else "GuardExcuseBelieved", Case)
		elseif Wanted then
			After(Case, 1.5, Accuse)
			return Draw("GuardLieCaughtWanted", Case)
		elseif Case.Victim == Guard then
			Case.Defiance += 1
			After(Case, 1.5, Punish)
			return Draw("GuardLieToVictim", Case)
		end
		NpcMemoryService:AddTrust(Guard, Player, -5)
		After(Case, 2.5, if Case.Victim then ProceedToVictim else CloseCase)
		return Draw(if Answer == "Lie" then "GuardLieCaught" else "GuardExcuseRejected", Case)
	elseif Answer == "Confess" then
		NpcMemoryService:AddTrust(Guard, Player, 3)
		if Wanted then
			local Character = Player.Character
			Case.Victim = if Character then CrimeService:GetVictim(Character) else nil
		end
		if Case.Victim == Guard then
			After(Case, 2.5, Amends)
			return Draw("GuardConfessToVictim", Case)
		elseif Case.Victim and IsAlive(Case.Victim) then
			After(Case, 2.5, ProceedToVictim)
			return Draw("GuardConfessEscort", Case)
		end
		After(Case, 2.5, Closing(nil))
		return Draw(if Case.Kind == "Fled" then "GuardConfessFled" else "GuardConfessNoVictim", Case)
	end

	if Wanted then
		After(Case, 1.5, Accuse)
		return Draw("GuardDefyWanted", Case)
	end
	Case.Defiance += 1
	NpcMemoryService:AddTrust(Guard, Player, -10)
	After(Case, 1.5, Punish)
	return Draw("GuardInsulted", Case)
end

-- The ronin that was shot asks the player with a bow about it: whether it believes them is up to its
-- nature. Owning up or talking back gets steel for an answer.
local function AnswerRonin(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Ronin, Player = Case.Guard, Case.Player
	if Answer == "Lie" or Answer == "Excuse" then
		local Belief = RoninBelief[NpcTemperService:GetNature(Ronin) or ""] or 0.4
		if Rolls:NextNumber() < Belief + NpcMemoryService:GetTrust(Ronin, Player) / 150 then
			After(Case, 2.5, LetGo)
			return Draw("RoninArcherBelieves", Case)
		end
	end

	Case.Confessed = Answer == "Confess"
	After(Case, 2, Accuse)
	return Draw(if Answer == "Confess" then "RoninArcherConfessed" else "RoninArcherDoubts", Case)
end

-- Someone was shot, and the player has a bow or a gun. On their back it is only a question, and any
-- answer to it will do; still in their hands, nobody believes a word.
local function AnswerArcher(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Guard, Player, Victim = Case.Guard, Case.Player, Case.Victim
	if NpcChatterService:GetRole(Guard) == "Ronin" then
		return AnswerRonin(Case, Answer)
	end

	if Answer == "Confess" then
		Case.Confessed = true
		NpcMemoryService:AddTrust(Guard, Player, 3)
		if not Victim then
			After(Case, 2.5, Closing(nil))
			return Draw("GuardArcherWarned", Case)
		elseif IsAlive(Victim) then
			After(Case, 2.5, ProceedToVictim)
			return Draw(if Victim == Guard then "GuardConfessToVictim" else "GuardConfessEscort", Case)
		end
		After(Case, 1.5, Accuse)
		return Draw("GuardArcherAccuses", Case)
	elseif Answer == "Lie" or Answer == "Excuse" then
		if not Case.Drawn then
			After(Case, 2.5, LetGo)
			return Draw("GuardArcherLetGo", Case)
		elseif not Victim then
			After(Case, 2.5, LetGo)
			return Draw("GuardArcherWarned", Case)
		end
		After(Case, 1.5, Accuse)
		return Draw("GuardArcherRejects", Case)
	elseif Case.Drawn then
		After(Case, 1.5, Accuse)
		return Draw("GuardDefyWanted", Case)
	end

	-- Mouthing off is no proof of anything else.
	Case.Victim = nil
	Case.Defiance += 1
	NpcMemoryService:AddTrust(Guard, Player, -10)
	After(Case, 1.5, Punish)
	return Draw("GuardInsulted", Case)
end

-- The victim's own reply comes from the dialogue; the guard has the last word.
local function AnswerAmends(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Victim, Player = Case.Victim :: Model, Case.Player
	local Spoken = Case.Victim ~= Case.Guard
	if Answer == "Apologize" then
		NpcMemoryService:AddTrust(Victim, Player, 5)
		NpcMemoryService:AddTrust(Case.Guard, Player, 3)
		NpcTemperService:Soothe(Victim, Player, 200)
		After(Case, 2.4, ClosingForgiven(if Spoken then "GuardAmendsDone" else nil))
	elseif Answer == "Mumble" then
		if not Spoken then
			After(Case, 2.4, Closing(nil))
			return nil
		end
		-- Not good enough: the guard makes the player say it properly, the victim right there.
		Case.Mumbles += 1
		After(Case, 2.4, function(Current: Case)
			Demand(Current, if Rolls:NextNumber() < 0.5 then "GuardRedoStern" else "GuardRedoMock")
			After(Current, 0.5, AmendsAgain)
		end)
	elseif Answer == "Insult" then
		Case.Defiance += 1
		NpcMemoryService:AddTrust(Victim, Player, -10)
		NpcMemoryService:AddTrust(Case.Guard, Player, -10)
		After(Case, 2.4, function(Current: Case)
			Say(Current.Guard, "GuardInsultedVictim", Current)
			After(Current, 1.2, Punish)
		end)
	else
		Case.Defiance += 1
		NpcMemoryService:AddTrust(Victim, Player, -5)
		NpcMemoryService:AddTrust(Case.Guard, Player, -5)
		After(Case, 2.4, function(Current: Case)
			Say(Current.Guard, "GuardRefusedAmends", Current)
			Punish(Current)
		end)
	end

	return nil
end

-- Asked to apologize properly, with the victim listening. Its reaction comes from the dialogue; the
-- guard answers after it. Mumbling again or talking back wears the guard's patience down to a kick.
local function AnswerRedo(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Victim, Player, Guard = Case.Victim :: Model, Case.Player, Case.Guard
	if Answer == "Apologize" then
		NpcMemoryService:AddTrust(Victim, Player, 4)
		NpcMemoryService:AddTrust(Guard, Player, 2)
		NpcTemperService:Soothe(Victim, Player, 200)
		After(Case, 2.4, ClosingForgiven("GuardRedoDone"))
	elseif Answer == "Mumble" then
		Case.Mumbles += 1
		if Case.Mumbles >= 3 then
			Case.Defiance += 1
			NpcMemoryService:AddTrust(Guard, Player, -8)
			After(Case, 2.4, function(Current: Case)
				Say(Current.Guard, "GuardLosesPatience", Current)
				After(Current, 1.2, Punish)
			end)
		else
			After(Case, 2.4, function(Current: Case)
				Demand(Current, "GuardRedoLastChance")
				After(Current, 0.5, AmendsAgain)
			end)
		end
	elseif Answer == "TalkBack" then
		Case.Defiance += 1
		NpcMemoryService:AddTrust(Guard, Player, -10)
		-- A first word back gets a warning; another one, a kick.
		if Case.Defiance < 2 and Case.Prompt ~= "GuardWarnsMouth" then
			After(Case, 2.4, function(Current: Case)
				Demand(Current, "GuardWarnsMouth")
				After(Current, 0.5, AmendsAgain)
			end)
		else
			After(Case, 2.4, function(Current: Case)
				Say(Current.Guard, "GuardInsulted", Current)
				After(Current, 1.2, Punish)
			end)
		end
	else
		Case.Defiance += 1
		NpcMemoryService:AddTrust(Victim, Player, -5)
		NpcMemoryService:AddTrust(Guard, Player, -5)
		After(Case, 2.4, function(Current: Case)
			Say(Current.Guard, "GuardRefusedAmends", Current)
			Punish(Current)
		end)
	end

	return nil
end

-- The guard half recognizes the player it chased a good while ago. Denying it works better the longer
-- ago that was; owning up takes them on to the one they owe an apology.
local function AnswerRecognized(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Guard, Player = Case.Guard, Case.Player
	if Answer == "Lie" then
		if Believes(Case, 0.1 + math.min(Case.Elapsed / VagueSeconds, 0.6)) then
			After(Case, 2.5, LetGo)
			return Draw("GuardRecogBelieved", Case)
		end
		NpcMemoryService:AddTrust(Guard, Player, -5)
		After(Case, 2.5, function(Current: Case)
			Ask(Current, "Caught")
		end)
		return Draw("GuardRecogRemembers", Case)
	elseif Answer == "Confess" then
		NpcMemoryService:AddTrust(Guard, Player, 3)
		if Case.Victim and IsAlive(Case.Victim) then
			After(Case, 2.5, ProceedToVictim)
			return Draw("GuardRecogAdmit", Case)
		end
		After(Case, 2.5, Closing(nil))
		return Draw("GuardRecogAdmitNoVictim", Case)
	end

	Case.Defiance += 1
	NpcMemoryService:AddTrust(Guard, Player, -10)
	After(Case, 1.5, Punish)
	return Draw("GuardInsulted", Case)
end

-- The player turned to the one they wronged while the guard waits on them. An apology straight to it
-- settles the matter; a threat in front of the guard earns a kick. Its reply comes from the dialogue.
local function AnswerAsideVictim(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Victim, Player, Guard = Case.Victim :: Model, Case.Player, Case.Guard
	if Answer == "Apologize" then
		NpcMemoryService:AddTrust(Victim, Player, 5)
		NpcMemoryService:AddTrust(Guard, Player, 3)
		NpcTemperService:Soothe(Victim, Player, 200)
		After(Case, 2.4, ClosingForgiven("GuardAsideApology"))
	else
		Case.Defiance += 1
		NpcMemoryService:AddTrust(Victim, Player, -10)
		NpcMemoryService:AddTrust(Guard, Player, -10)
		After(Case, 2.4, function(Current: Case)
			Say(Current.Guard, "GuardInsultedVictim", Current)
			After(Current, 1.2, Punish)
		end)
	end
	return nil
end

-- The player turned to the guard while they should be apologizing: pleading gets them sent back to
-- it, an insult gets them kicked.
local function AnswerAsideGuard(Case: Case, Answer: Answer): (string?, { [string]: string }?)
	local Player, Guard = Case.Player, Case.Guard
	if Answer == "Plead" then
		Case.Prompt = "GuardInsistsAmends"
		After(Case, 2.4, AmendsAgain)
		return Draw("GuardInsistsAmends", Case)
	end

	Case.Defiance += 1
	NpcMemoryService:AddTrust(Guard, Player, -10)
	After(Case, 1.5, Punish)
	return Draw("GuardInsulted", Case)
end

local Handlers: { [string]: Handler } = {
	Dispute = AnswerDispute,
	Caught = AnswerCaught,
	Questioned = AnswerQuestioned,
	Amends = AnswerAmends,
	AmendsRedo = AnswerRedo,
	Recognized = AnswerRecognized,
	Archer = AnswerArcher,
}

-- A guard who saw the villager kick the player walks over and breaks it up; the villager tells its
-- side and the guard asks for the player's.
local function FindWitnessGuard(Npc: Model, Character: Model): Model?
	local Closest: Model? = nil
	local ClosestDistance = DisputeRadius
	for _, Guard in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Npc), "Guard") do
		if not IsAlive(Guard) or Guard:GetAttribute("InCombat") or NpcTemperService:IsActing(Guard) then
			continue
		end

		local Gap = Distance(Npc, Guard)
		if Gap < ClosestDistance and (CrimeService:CanSee(Guard, Npc, DisputeRadius)
			or CrimeService:CanSee(Guard, Character, DisputeRadius)) then
			Closest, ClosestDistance = Guard, Gap
		end
	end

	return Closest
end

-- Called by NpcTemperService right after a villager kicked the player; the villager is engaged and
-- is held by the case from here on. False when no guard saw it.
function NpcJusticeService:StartDispute(Npc: Model, Player: Player, Reason: string): boolean
	local Character = Player.Character
	local Guard = Character and FindWitnessGuard(Npc, Character)
	if not Character or not Guard or Cases[Player] or not NpcChatterService:Engage(Guard, Npc) then
		return false
	end

	NpcTemperService:SetActing(Guard, true)
	local Case = NewCase(Guard, Player, "Dispute", Npc)
	Case.Reason = Reason
	Case.Node = "Dispute"
	Case.VictimHeld = true
	Cases[Player] = Case
	NpcChatterService:SetFocus(Npc, Guard)

	local Token = Case.Token
	task.spawn(function()
		-- A kick it saw: the guard goes straight to the player.
		if Reason == "Kick" then
			local Reached = WalkUp(Guard, Character, ConfrontReach, function(): boolean
				return IsCurrent(Case, Token)
			end, true)
			MovementService:SetNpcRunning(Guard, false)
			if not IsCurrent(Case, Token) then
				return
			end
			if not Reached then
				if GetCharacter(Case) then
					Chase(Case)
				else
					CloseCase(Case)
				end
				return
			end
			NpcChatterService:SetFocus(Guard, Character)
			NpcSpeechService:WaitTurn(GetSpeakers(Case))
			if not IsCurrent(Case, Token) then
				return
			end
			NpcSpeechService:SayLine(Npc, "VillagerAccuseKick", NpcChatterService:GetValues(Npc), GetSpeakers(Case))
			NpcSpeechService:WaitTurn(GetSpeakers(Case))
			if IsCurrent(Case, Token) then
				DemandApology(Case)
			end
			return
		end

		if not WalkUp(Guard, Npc, ConfrontReach, function(): boolean
			return IsCurrent(Case, Token)
		end) then
			CloseCase(Case)
			return
		end

		SayNow(Guard, "GuardBreakUp", Case)
		NpcSpeechService:WaitTurn(GetSpeakers(Case))
		if not IsCurrent(Case, Token) then
			return
		end

		NpcSpeechService:SayLine(Npc, AccuseLines[Reason] or "VillagerAccuseFollow", NpcChatterService:GetValues(Npc), GetSpeakers(Case))
		NpcSpeechService:WaitTurn(GetSpeakers(Case))
		if IsCurrent(Case, Token) then
			SayNow(Guard, "GuardAsksPlayer", Case)
		end
		if IsCurrent(Case, Token) then
			Ask(Case, "Dispute")
		end
	end)

	return true
end

-- A guard that stops the player it was told to look out for, walks up and asks if it was them.
local function Stop(Guard: Model, Player: Player, Lookout: Lookout)
	local Character = Player.Character
	if Relaying[Guard] then
		-- It was on its way to tell the others; the player in front of it comes first, and the others
		-- hear about them once that is over.
		Relaying[Guard] = nil
		PendingRelays[Guard] = RelayArgs[Guard]
		NpcPathService:Cancel(Guard)
		NpcTemperService:SetActing(Guard, false)
		NpcChatterService:Disengage(Guard)
	end
	if not Character or Cases[Player] or not NpcChatterService:Engage(Guard, Character) then
		local Pending = PendingRelays[Guard]
		PendingRelays[Guard] = nil
		if Pending then
			task.defer(PassOn, Guard, Pending.Player, Pending.Lookout, Pending.Line, Pending.Values)
		end
		return
	end

	NpcTemperService:SetActing(Guard, true)
	local Case = NewCase(Guard, Player, Lookout.Kind, Lookout.Victim)
	Cases[Player] = Case
	local Token = Case.Token
	local Own = Lookout.Victim == Guard
	local Elapsed = os.clock() - (Lookout.Since or os.clock())

	-- The one who got away, only just now: no questions, after them again.
	if Lookout.Own and Elapsed < RecentSeconds then
		Chase(Case, "GuardRecognizesFled")
		return
	end

	-- Long enough ago that the face only rings a bell.
	local Vague = Lookout.Own == true
	Case.Elapsed = Elapsed
	Say(Guard, if Own then "GuardVictimSpots" else "GuardStop", Case)

	if not WalkUp(Guard, Character, StopReach, function(): boolean
		return IsCurrent(Case, Token)
	end) then
		if IsCurrent(Case, Token) then
			if GetCharacter(Case) then
				Chase(Case)
			else
				CloseCase(Case)
			end
		end
		return
	end

	if IsCurrent(Case, Token) then
		SayNow(Guard, if Vague then "GuardVaguelyRecognizes" elseif Own then "GuardVictimAsk"
			elseif Lookout.Kind == "Fled" then "GuardFledAsk" else "GuardSoughtAsk", Case)
	end
	if IsCurrent(Case, Token) then
		Ask(Case, if Vague then "Recognized" else "Questioned")
	end
end

local ReportLines: { [string]: string } = {
	Kick = "GuardReportKick",
	Stare = "GuardReportStare",
	Follow = "GuardReportFollow",
	Insult = "GuardReportInsult",
	Threaten = "GuardReportThreat",
}

local HeardLines: { [string]: string } = {
	Kick = "GuardHeardKick",
	Stare = "GuardHeardStare",
	Follow = "GuardHeardFollow",
	Insult = "GuardHeardInsult",
	Threaten = "GuardHeardThreat",
}

-- A villager ran to Guard about the player (or, with Heard, called on the guard who stood by and saw
-- it): the guard walks over and asks for the player's side, while the villager waits where it is to
-- be apologized to. False when the guard can't take it on.
function NpcJusticeService:StartReport(Villager: Model, Guard: Model, Player: Player, Reason: string, Heard: boolean?): boolean
	local Character = Player.Character
	if not Character or Cases[Player] or not IsAlive(Guard) or not NpcChatterService:Engage(Guard, Character) then
		return false
	end

	NpcTemperService:SetActing(Guard, true)
	local Case = NewCase(Guard, Player, "Reported", Villager)
	Case.Reason = Reason
	Case.Node = "Dispute"
	Case.VictimHeld = NpcChatterService:IsEngaged(Villager)
	Cases[Player] = Case
	local Token = Case.Token

	task.spawn(function()
		if Heard then
			SayNow(Guard, HeardLines[Reason] or "GuardHeardInsult", Case)
		else
			task.wait(1.2)
			Say(Guard, "GuardStop", Case)
		end
		if not WalkUp(Guard, Character, ConfrontReach, function(): boolean
			return IsCurrent(Case, Token)
		end) then
			if IsCurrent(Case, Token) then
				if GetCharacter(Case) then
					Chase(Case)
				else
					CloseCase(Case)
				end
			end
			return
		end

		-- A kick is not up for discussion: straight to the apology.
		if Reason == "Kick" then
			if IsCurrent(Case, Token) then
				DemandApology(Case)
			end
			return
		end
		if IsCurrent(Case, Token) then
			SayNow(Guard, if Heard then "GuardHeardAsk" else ReportLines[Reason] or "GuardReportInsult", Case)
		end
		if IsCurrent(Case, Token) then
			Ask(Case, "Dispute")
		end
	end)

	return true
end

local function WatchLookouts()
	local Now = os.clock()
	for Guard, Watched in Lookouts do
		local Busy = NpcChatterService:IsEngaged(Guard) or NpcTemperService:IsActing(Guard)
		if not IsAlive(Guard) or Guard:GetAttribute("Downed") or Guard:GetAttribute("InCombat")
			or (Busy and not Relaying[Guard]) then
			continue
		end

		for Player, Lookout in Watched do
			local Character = Player.Character
			local Radius = if Lookout.Own then RecognizeRadius else LookoutRadius
			if Player.Parent ~= Players then
				Watched[Player] = nil
			elseif Now >= Lookout.NextStop and not Cases[Player] and IsAlive(Character)
				and not (Character :: Model):GetAttribute("Bounted")
				and CrimeService:CanSee(Guard, Character :: Model, Radius) then
				Lookout.NextStop = Now + StopCooldown
				task.spawn(Stop, Guard, Player, Lookout)
				break
			end
		end
	end

	task.delay(TickSeconds, WatchLookouts)
end

-- Walks Teller (engaged) up to Guard and has it tell Guard about the player, after which Guard looks
-- out for them too. False when it never got there.
local function TellGuard(Teller: Model, Guard: Model, Player: Player, Line: string, Values: { [string]: string }, Lookout: Lookout, Continue: (() -> boolean)?): boolean
	local function Going(): boolean
		return NpcChatterService:IsEngaged(Teller) and (Continue == nil or Continue())
	end
	if not WalkUp(Teller, Guard, 5, Going) or not Going() then
		return false
	end

	local Listening = NpcChatterService:Engage(Guard, Teller)
	NpcChatterService:SetFocus(Teller, Guard)
	local Speakers = { Teller, Guard }
	NpcSpeechService:WaitTurn(Speakers)
	NpcSpeechService:SayLine(Teller, Line, Values, Speakers)
	NpcSpeechService:WaitTurn(Speakers)
	NpcNewsService:Alert(Teller, Guard, Player)
	NpcSpeechService:SayLine(Guard, "GuardAcknowledges", nil, Speakers)
	SetLookout(Guard, Player, { Kind = Lookout.Kind, Victim = Lookout.Victim, NextStop = 0, Since = Lookout.Since })
	if Listening then
		NpcChatterService:Disengage(Guard, 1.5)
	end
	return true
end

-- The nearest guard free to listen that hasn't heard about the player yet.
local function FindUninformed(Teller: Model, Player: Player): Model?
	local Closest: Model? = nil
	local ClosestDistance = ReportRadius
	for _, Guard in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Teller), "Guard") do
		local Watched = Lookouts[Guard]
		if Guard == Teller or (Watched and Watched[Player]) or not IsAlive(Guard) or Guard:GetAttribute("Downed")
			or Guard:GetAttribute("InCombat") or NpcChatterService:IsEngaged(Guard) or NpcTemperService:IsActing(Guard) then
			continue
		end

		local Gap = Distance(Teller, Guard)
		if Gap < ClosestDistance then
			Closest, ClosestDistance = Guard, Gap
		end
	end
	return Closest
end

-- Word travels guard to guard: Teller tells the nearest one who hasn't heard, who then does the same.
-- It stops once the player made their peace (the lookouts are gone) or everyone knows.
function PassOn(Teller: Model, Player: Player, Lookout: Lookout, Line: string, Values: { [string]: string })
	local Watched = Lookouts[Teller]
	if Player.Parent ~= Players or not (Watched and Watched[Player]) or not IsAlive(Teller) or Cases[Player] then
		return
	end

	local Guard = FindUninformed(Teller, Player)
	if not Guard or not NpcChatterService:Engage(Teller) then
		return
	end

	NpcTemperService:SetActing(Teller, true)
	local Token = os.clock()
	Relaying[Teller] = Token
	RelayArgs[Teller] = { Player = Player, Lookout = Lookout, Line = Line, Values = Values }
	local Told = TellGuard(Teller, Guard, Player, Line, Values, Lookout, function(): boolean
		return Relaying[Teller] == Token
	end)
	-- Spotting the player on the way took the guard off it (see Stop).
	if Relaying[Teller] ~= Token then
		return
	end
	Relaying[Teller] = nil
	NpcTemperService:SetActing(Teller, false)
	NpcChatterService:Disengage(Teller)
	if Told then
		task.delay(RelayDelay, PassOn, Guard, Player, Lookout, "GuardRelaysWord", Values)
	end
end

-- Waits for the player to be gone, then walks (never runs) to the guards around to tell them what
-- the player did and which way they went. A guard who was mocked also keeps an eye out itself.
local function ReportGrudge(Npc: Model, Player: Player)
	local Started = os.clock()
	while os.clock() - Started < GrudgeWaitSeconds and IsAlive(Npc) do
		local Character = Player.Character
		if not Character or Distance(Npc, Character) > GrudgeLeaveRadius then
			break
		end
		task.wait(1)
	end

	-- Still shaken (in combat, say): it waits until it can get going.
	local Role = NpcChatterService:GetRole(Npc)
	local Engaged = false
	Started = os.clock()
	while Role and not Engaged and os.clock() - Started < GrudgeWaitSeconds and IsAlive(Npc) and not Npc:GetAttribute("Downed") do
		Engaged = NpcChatterService:Engage(Npc)
		if not Engaged then
			task.wait(1)
		end
	end
	if not Role or not Engaged then
		return
	end
	-- A ronin runs to nobody: it wants its answer sword in hand.
	if Role == "Ronin" then
		NpcRoninService:Attack(Npc, Player, "RoninGrudgeRise")
		return
	end
	NpcTemperService:SetActing(Npc, true)
	NpcSpeechService:SayLine(Npc, Role .. "GrudgeRise")

	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Character = Player.Character
	local Values = NpcChatterService:GetValues(Npc)
	Values.Who = if Memory and Memory.Met then Player.DisplayName else "a stranger"
	Values.Direction = if Character then Compass.GetDirection(Npc:GetPivot().Position, Character:GetPivot().Position) else "somewhere"

	local Guards = NpcChatterService:GetMembers(NpcChatterService:GetVillage(Npc), "Guard")
	table.sort(Guards, function(First: Model, Second: Model): boolean
		return Distance(Npc, First) < Distance(Npc, Second)
	end)

	local Told = 0
	for _, Guard in Guards do
		if Told >= (ReportCounts[Role] or 1) or not NpcChatterService:IsEngaged(Npc) then
			break
		end
		if Guard == Npc or not IsAlive(Guard) or Guard:GetAttribute("InCombat") or Distance(Npc, Guard) > ReportRadius then
			continue
		end

		if TellGuard(Npc, Guard, Player, Role .. "ReportsHumiliation", Values, { Kind = "Sought", Victim = Npc, NextStop = 0 }) then
			Told += 1
			task.wait(1.5)
		end
	end

	if Role == "Guard" then
		SetLookout(Npc, Player, { Kind = "Sought", Victim = Npc, NextStop = os.clock() + 10 })
	end
	NpcTemperService:SetActing(Npc, false)
	NpcChatterService:Disengage(Npc)
end

local function OnGetUp(Npc: Model)
	local Held = Grudges[Npc]
	Grudges[Npc] = nil
	if not Held or not IsAlive(Npc) then
		return
	end

	for Player in Held do
		if Player.Parent == Players then
			task.spawn(ReportGrudge, Npc, Player)
			return
		end
	end
end

-- Remembers who knocked a character down, until it gets up.
local function OnDamaged(Character: Model, Attacker: Model?)
	local Player = if Attacker then Players:GetPlayerFromCharacter(Attacker) else nil
	-- Shot from hiding, it never knew who it was.
	if not Player or NpcShotService:IsUnseen(Character, Attacker :: Model) then
		return
	end

	task.defer(function()
		if not Character:GetAttribute("Downed") or DownedBy[Character] then
			return
		end

		DownedBy[Character] = Player
		if NpcChatterService:IsMember(Character) then
			NpcMemoryService:Get(Character, Player).Beaten += 1
		end

		local Connection: RBXScriptConnection
		Connection = Character:GetAttributeChangedSignal("Downed"):Connect(function()
			if Character:GetAttribute("Downed") then
				return
			end
			Connection:Disconnect()
			DownedBy[Character] = nil
			OnGetUp(Character)
		end)
	end)
end

-- The dialogue node Npc has for the player, when a case wants them to talk.
-- The other one of the case, who the player may turn to while the speaker waits for them.
local function GetAside(Case: Case, Npc: Model): string?
	if Case.Victim == Case.Guard then
		return nil
	end
	if Npc == Case.Victim and Case.Speaker == Case.Guard and Case.VictimHeld then
		return "AsideVictim"
	elseif Npc == Case.Guard and Case.Speaker == Case.Victim then
		return "AsideGuard"
	end
	return nil
end

function NpcJusticeService:GetNode(Npc: Model, Player: Player): string?
	local Case = Cases[Player]
	if not Case or (Case.Phase ~= "Asking" and Case.Phase ~= "Amends") then
		return nil
	end
	if Case.Speaker == Npc then
		return Case.Node
	end
	return GetAside(Case, Npc)
end

-- The kind of case the player is in, if any.
local function IsArmed(Character: Model): boolean
	return Character:GetAttribute("WeaponEquipped") == true or Character:GetAttribute("BowEquipped") == true
end

local function Sheathe(Guard: Model)
	if Guard:GetAttribute("WeaponEquipped") and IsAlive(Guard) and not Guard:GetAttribute("InCombat") then
		WeaponService:Equip(Guard, false, 1.5)
	end
end

-- A guard heard of (or saw) the player with a blade out: it runs over, draws its own and tells them
-- to sheathe it. Sheathed in time, that's the end of it; still out, the guard fights them, a duel
-- (CrimeService:Challenge, NpcDuelService). False when the guard can't take it on.
function NpcJusticeService:StartArmed(Guard: Model, Player: Player): boolean
	local Character = Player.Character
	if not Character or Cases[Player] or not IsAlive(Guard) or Guard:GetAttribute("InCombat")
		or not NpcChatterService:Engage(Guard, Character) then
		return false
	end

	NpcTemperService:SetActing(Guard, true)
	local Case = NewCase(Guard, Player, "Armed", nil)
	Cases[Player] = Case
	local Token = Case.Token
	local function Going(): boolean
		return IsCurrent(Case, Token)
	end

	task.spawn(function()
		Say(Guard, "GuardSwordAlert", Case)
		local Reached = WalkUp(Guard, Character, ArmedReach, Going, true)
		MovementService:SetNpcRunning(Guard, false)
		if not IsCurrent(Case, Token) then
			return
		end
		local Current = GetCharacter(Case)
		if not Reached or not Current then
			CloseCase(Case)
			return
		end
		NpcChatterService:SetFocus(Guard, Current)
		if not IsArmed(Current) then
			SayNow(Guard, "GuardSwordSheathed", Case)
			CloseCase(Case)
			return
		end

		WeaponService:Equip(Guard, true)
		SayNow(Guard, "GuardLowerWeapon", Case)
		local Deadline = os.clock() + LowerSeconds
		while IsCurrent(Case, Token) and os.clock() < Deadline do
			Current = GetCharacter(Case)
			if not Current then
				Sheathe(Guard)
				CloseCase(Case)
				return
			end
			if not IsArmed(Current) then
				Say(Guard, "GuardWeaponLowered", Case)
				NpcMemoryService:AddTrust(Guard, Player, -2)
				task.delay(1.5, Sheathe, Guard)
				CloseCase(Case)
				return
			end
			task.wait(TickSeconds)
		end
		if not IsCurrent(Case, Token) then
			return
		end

		Say(Guard, "GuardDrawsOnYou", Case)
		NpcMemoryService:AddTrust(Guard, Player, -10)
		CloseCase(Case, true)
		CrimeService:Challenge(Guard, Character)
	end)

	return true
end

-- Npc (a guard, or the ronin that was shot) goes up to the player about the shot that hit Victim, or
-- that only came close when there is none. Drawn: they were seen with Weapon in their hands.
function NpcJusticeService:StartArcher(Npc: Model, Player: Player, Victim: Model?, Drawn: boolean, Weapon: string)
	local Character = Player.Character
	local IsRonin = NpcChatterService:GetRole(Npc) == "Ronin"
	if not Character or Cases[Player] or not IsAlive(Npc) then
		return
	elseif IsRonin and Drawn then
		NpcRoninService:Attack(Npc, Player, "RoninArcherSees")
		return
	elseif not NpcChatterService:Engage(Npc, Character) then
		return
	end

	NpcTemperService:SetActing(Npc, true)
	local Case = NewCase(Npc, Player, "Archer", Victim)
	Case.Weapon = Weapon
	Case.Drawn = Drawn
	Cases[Player] = Case
	local Token = Case.Token
	task.spawn(function()
		if not IsRonin then
			Say(Npc, "GuardArcherStop", Case)
		end
		local Reached = WalkUp(Npc, Character, StopReach, function(): boolean
			return IsCurrent(Case, Token)
		end, Drawn)
		MovementService:SetNpcRunning(Npc, false)
		if not IsCurrent(Case, Token) then
			return
		end
		if not Reached then
			-- They made off: suspicious enough with the weapon in hand, and not worth a chase otherwise.
			if Drawn and GetCharacter(Case) then
				Accuse(Case)
			else
				CloseCase(Case)
			end
			return
		end

		SayNow(Npc, if IsRonin then "RoninArcherAsk" elseif Drawn then "GuardArcherAskDrawn" else "GuardArcherAsk", Case)
		if IsCurrent(Case, Token) then
			Ask(Case, "Archer")
		end
	end)
end

-- The guard's last demand in the player's case, for comebacks that answer it.
-- The guard backs down before the player (cowed by their ego, NpcIntimidationService): its case
-- with them ends and it stops looking out for them. Other guards' lookouts stay.
function NpcJusticeService:Yield(Guard: Model, Player: Player)
	local Watched = Lookouts[Guard]
	if Watched then
		Watched[Player] = nil
	end

	local Case = Cases[Player]
	if Case and Case.Guard == Guard then
		LetGo(Case)
	end
end

-- The guard the player's case is with, if any.
function NpcJusticeService:GetCaseGuard(Player: Player): Model?
	local Case = Cases[Player]
	return if Case then Case.Guard else nil
end

function NpcJusticeService:GetPrompt(Player: Player): string?
	local Case = Cases[Player]
	return if Case then Case.Prompt else nil
end

function NpcJusticeService:GetKind(Player: Player): Kind?
	local Case = Cases[Player]
	return if Case then Case.Kind else nil
end

-- A guard in conversation with the player suspects them of a crime (Kind "Wanted") and asks; the case
-- takes the guard over from the conversation. False when the player is already in a case.
function NpcJusticeService:Open(Guard: Model, Player: Player, Kind: Kind): boolean
	if Cases[Player] or not NpcChatterService:IsEngaged(Guard) then
		return false
	end

	NpcTemperService:SetActing(Guard, true)
	local Case = NewCase(Guard, Player, Kind, nil)
	Cases[Player] = Case
	Case.Phase = "Asking"
	SetSpeaker(Case, Guard, true)
	task.spawn(WatchAnswer, Case, Case.Token, Guard, Silent)
	return true
end

-- The player's answer to the one waiting on them. Returns what the guard says back, or nil when the
-- one answered speaks for itself (its reply in the dialogue). The case goes on by itself afterwards.
function NpcJusticeService:Answer(Npc: Model, Player: Player, Answer: Answer): (string?, { [string]: string }?)
	local Case = Cases[Player]
	if not Case or (Case.Phase ~= "Asking" and Case.Phase ~= "Amends") then
		return nil
	end

	local Aside = if Case.Speaker ~= Npc then GetAside(Case, Npc) else nil
	local Handler = if Aside == "AsideVictim" then AnswerAsideVictim
		elseif Aside == "AsideGuard" then AnswerAsideGuard
		elseif Case.Speaker == Npc then Handlers[Case.Node]
		else nil
	if not Handler then
		return nil
	end

	NextToken(Case)
	return Handler(Case, Answer)
end

-- Who knocked the character down, while it is still down.
function NpcJusticeService:GetDownedBy(Character: Model): Player?
	return DownedBy[Character]
end

-- The player mocks a village NPC lying on the ground. Once it gets up, it remembers.
function NpcJusticeService:Humiliate(Npc: Model, Player: Player, Harsh: boolean)
	if not NpcChatterService:IsMember(Npc) then
		return
	end

	NpcMemoryService:Get(Npc, Player).Humiliated += 1
	NpcMemoryService:AddTrust(Npc, Player, if Harsh then -20 else -10)
	NpcTemperService:AddMood(Npc, Player, -40)
	local Held = Grudges[Npc]
	if not Held then
		Held = {}
		Grudges[Npc] = Held
	end
	Held[Player] = true
	for _, Callback in HumiliateCallbacks do
		task.spawn(Callback, Npc, Player)
	end
end

-- The NPC was mocked on the ground by the player and has not let it go.
function NpcJusticeService:HasGrudge(Npc: Model, Player: Player): boolean
	local Held = Grudges[Npc]
	return Held ~= nil and Held[Player] == true
end

-- Called with the NPC and the player whenever the player mocks a village NPC lying on the ground.
function NpcJusticeService:OnHumiliate(Callback: (Model, Player) -> ())
	table.insert(HumiliateCallbacks, Callback)
end

-- Walks Npc up to Target, following it as it moves, until within Reach. False when it gave up.
function NpcJusticeService:WalkUp(Npc: Model, Target: Model, Reach: number, Continue: () -> boolean, Run: boolean?): boolean
	return WalkUp(Npc, Target, Reach, Continue, Run)
end

-- The NPC accepted the player's apology: it holds nothing against them, and no guard looks for them
-- on its behalf.
function NpcJusticeService:Forgive(Npc: Model, Player: Player)
	DropGrudge(Npc, Player)
	ClearLookouts(Player, Npc)
	NpcTemperService:Forgive(Npc, Player)
end

-- The player apologizes to a village NPC lying on the ground: it lets go of the grudge.
function NpcJusticeService:ApologizeDowned(Npc: Model, Player: Player)
	if not NpcChatterService:IsMember(Npc) then
		return
	end

	if DownedBy[Npc] == Player then
		NpcMemoryService:AddTrust(Npc, Player, 6)
		NpcJusticeService:Forgive(Npc, Player)
	else
		DropGrudge(Npc, Player)
	end
end

-- Called with the player and the NPC when that NPC starts waiting for the player to talk to it.
function NpcJusticeService:OnSummon(Callback: (Player, Model) -> ())
	table.insert(SummonCallbacks, Callback)
end

-- Called with the player and the NPC when that NPC stops waiting for them.
function NpcJusticeService:OnRelease(Callback: (Player, Model) -> ())
	table.insert(ReleaseCallbacks, Callback)
end

function NpcJusticeService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	DamageService = Knit.GetService("DamageService")
	WeaponService = Knit.GetService("WeaponService")
	MovementService = Knit.GetService("MovementService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcNewsService = Knit.GetService("NpcNewsService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcRoninService = Knit.GetService("NpcRoninService")
	NpcShotService = Knit.GetService("NpcShotService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
end

function NpcJusticeService.KnitStart()
	DamageService:ObserveDamage(OnDamaged)

	-- An alarm or a fight pulling the guard or the victim away ends the case where it stands.
	NpcChatterService:OnLeave(function(Npc: Model)
		for _, Case in Cases do
			if Case.Guard == Npc or (Case.VictimHeld and Case.Victim == Npc) then
				CloseCase(Case, true)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(Player: Player)
		local Case = Cases[Player]
		if Case then
			CloseCase(Case)
		end
		for _, Watched in Lookouts do
			Watched[Player] = nil
		end
	end)

	task.delay(TickSeconds, WatchLookouts)
end

return NpcJusticeService
