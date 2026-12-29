local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Rides = require(ServerStorage.Services.Services.NpcRideService.Rides)

-- Taking a village NPC to someone of the story (a favor of NpcFavorService). Once the talk it asked in is
-- over, the NPC follows the player (NpcFollowService), on foot or behind them on their horse, and talks
-- about why it is going. Close to whoever it came to see, it waits for the horse to slow down, gets off,
-- thanks the player, walks up to them and talks with them, who soon go back to work while they chat. Once
-- it is done it stays for a while, in case someone takes it back (NpcRideHomeService), and then goes home on
-- its own (NpcHomeService).
local NpcRideService = Knit.CreateService({
	Name = "NpcRideService",
	Client = {},
})

-- Waiting: still in the talk it asked in. Riding: on the way, on foot or not. Arrived: with its host.
type Phase = "Waiting" | "Riding" | "Arrived"

-- Done: it stayed for a while and leaves. Stopped: the player called it off. Left: the player lost it or
-- died. Taken: something more important took the NPC.
type EndReason = "Done" | "Stopped" | "Left" | "Taken"

export type Options = {
	-- What it says on the way and once there, and what else those lines may mention.
	Ride: Rides.Ride,
	Values: { [string]: string },
	-- The NPC got off, there.
	OnArrived: () -> (),
	-- They will not get there: Left or Taken.
	OnFailed: () -> (),
}

-- What the NPC can tell of the visit, there and on the way back.
type Visit = {
	Ride: Rides.Ride,
	Host: Rides.Host?,
	Home: CFrame,
	-- It got to say what it came for.
	Met: boolean,
}

type Trip = {
	Npc: Model,
	Player: Player,
	-- Who it goes to see.
	Host: Model,
	Options: Options,
	Phase: Phase,
	-- Where the NPC was when it asked.
	Home: CFrame,
	-- Its host stopped working to talk to it.
	HoldsHost: boolean,
	Visit: Visit,
	-- It walked up to its host.
	Settled: boolean,
	-- It has nothing left to do there.
	Ready: boolean,
	-- Someone is taking it home.
	Leaving: boolean,
	Connections: { RBXScriptConnection },
}

local LineRadius = 60
-- How close to its host the NPC gets off and goes on by itself.
local ArriveRadius = 50
local ChatSeconds = NumberRange.new(8, 13)
local ReadSeconds = 1.5
-- It walks up to its host until it is MeetDistance away, aiming a little closer.
local MeetDistance = 9
local MeetGap = 5
local WalkAttempts = 3
-- They stop talking when one of them gets this far from the other.
local TalkDistance = 35
-- Quiet moments of the visit: watching the host work, before they talk again and before it leaves.
local QuietSeconds = NumberRange.new(6, 11)
local ChatsPerVisit = 2
-- How long it waits for a ride back before it walks.
local StaySeconds = NumberRange.new(150, 210)
local VisitHolder = "Visit"
local TakenAttributes = { "Died", "Downed", "Ragdoll", "InCombat" }

local Rolls = Random.new()
local Trips: { [Model]: Trip } = {}
-- Set down by a player still talking to them, waiting for the goodbyes to end before they go home.
local Leaving: { [Model]: CFrame } = {}
-- Who each host is talking with.
local Visits: { [Model]: Trip } = {}
-- The last visit of each NPC, for as long as it is on its way home.
local Visited: { [Model]: Visit } = setmetatable({}, { __mode = "k" }) :: any

local NpcChatterService
local NpcFollowService
local NpcHomeService
local NpcPathService
local NpcRoutineService
local NpcSocialService
local NpcSpeechService

local function Pick<T>(List: { T }): T
	return List[Rolls:NextInteger(1, #List)]
end

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function IsAlive(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and Npc.PrimaryPart ~= nil and not Npc:GetAttribute("Died")
end

local function IsCurrent(Trip: Trip): boolean
	return Trips[Trip.Npc] == Trip
end

local function IsTalking(Trip: Trip): boolean
	return NpcSocialService:GetTalk(Trip.Player) == Trip.Npc
end

local function Roll(Range: NumberRange): number
	return Rolls:NextNumber(Range.Min, Range.Max)
end

local function Say(Trip: Trip, Speaker: Model, Line: string, To: { Model }?)
	local Values = NpcChatterService:GetValues(Trip.Npc)
	for Key, Value in Trip.Options.Values do
		Values[Key] = Value
	end

	NpcSpeechService:Say(Speaker, Line, LineRadius, true, nil, Values, To)
end

-- Yields until the line someone is saying was written and read.
local function WaitRead(Speaker: Model)
	task.wait(NpcSpeechService:GetWriteWait({ Speaker }) + ReadSeconds)
end

local function SendHome(Npc: Model, Home: CFrame)
	NpcChatterService:Disengage(Npc)
	NpcHomeService:Return(Npc, Home)
end

-- The host goes back to what it was doing.
local function ReleaseHost(Trip: Trip)
	if Trip.HoldsHost then
		Trip.HoldsHost = false
		NpcRoutineService:SetDialogPaused(Trip.Host, false, VisitHolder)
	end
end

-- What becomes of the NPC once the trip is over.
local function LeavePlayer(Trip: Trip, Reason: EndReason)
	local Npc = Trip.Npc
	if Reason == "Taken" then
		NpcHomeService:ReturnLater(Npc, Trip.Home)
		return
	elseif Reason == "Stopped" and IsTalking(Trip) then
		NpcChatterService:Engage(Npc, Trip.Player.Character)
		Leaving[Npc] = Trip.Home
		return
	end

	if Reason == "Left" and IsAlive(Npc) then
		if not NpcChatterService:IsEngaged(Npc) then
			NpcChatterService:Engage(Npc)
		end
		Say(Trip, Npc, Pick(Rides.Left))
		WaitRead(Npc)
	end
	SendHome(Npc, Trip.Home)
end

local function CloseTrip(Trip: Trip)
	Trips[Trip.Npc] = nil
	for _, Connection in Trip.Connections do
		Connection:Disconnect()
	end

	ReleaseHost(Trip)
	if Visits[Trip.Host] == Trip then
		Visits[Trip.Host] = nil
	end
	if Trip.Phase == "Riding" then
		NpcFollowService:Stop(Trip.Npc)
	elseif Trip.Phase == "Arrived" then
		Visited[Trip.Npc] = Trip.Visit
		NpcPathService:Cancel(Trip.Npc)
	end
end

local function EndTrip(Trip: Trip, Reason: EndReason)
	if not IsCurrent(Trip) then
		return
	end

	CloseTrip(Trip)
	if Trip.Phase ~= "Arrived" and (Reason == "Left" or Reason == "Taken") then
		task.spawn(Trip.Options.OnFailed)
	end
	-- Still in the talk it asked in, it has not gone anywhere.
	if Trip.Phase ~= "Waiting" then
		task.spawn(LeavePlayer, Trip, Reason)
	end
end

-- Whoever stops to talk to it comes first.
local function AwaitTalks(Trip: Trip)
	while IsCurrent(Trip) and NpcSocialService:IsTalkedTo(Trip.Npc) do
		NpcSocialService.TalkEnded:Wait()
	end
end

-- Whoever it came to see may be walking about.
local function WalkToHost(Trip: Trip)
	local Npc, Host = Trip.Npc, Trip.Host
	for _ = 1, WalkAttempts do
		AwaitTalks(Trip)
		if not IsCurrent(Trip) or not IsAlive(Host) then
			return
		end

		local HostPosition = Host:GetPivot().Position
		local Offset = Flat(Npc:GetPivot().Position - HostPosition)
		if Offset.Magnitude <= MeetDistance then
			return
		end
		NpcPathService:WalkToPosition(Npc, HostPosition + Offset.Unit * MeetGap, function(): boolean
			return IsCurrent(Trip)
		end)
	end
end

-- The host stops working and turns to its visitor, unless it sits or meditates: then it talks from there.
local function HoldHost(Trip: Trip)
	local Host = Trip.Host
	if NpcRoutineService:IsSettled(Host) then
		return
	end

	local InDialog = NpcRoutineService:IsPaused(Host)
	Trip.HoldsHost = true
	NpcRoutineService:SetDialogPaused(Host, true, VisitHolder)

	local Position = Host:GetPivot().Position
	local Facing = Flat(Trip.Npc:GetPivot().Position - Position)
	if not InDialog and Facing.Magnitude > 0.1 then
		Host:PivotTo(CFrame.lookAlong(Position, Facing))
	end
end

local function CanConverse(Trip: Trip): boolean
	return IsCurrent(Trip) and IsAlive(Trip.Host) and not NpcRoutineService:IsSleeping(Trip.Host)
		and Flat(Trip.Host:GetPivot().Position - Trip.Npc:GetPivot().Position).Magnitude <= TalkDistance
end

-- The two take turns saying Lines; false when they could not finish. A player talking to the visitor
-- has them wait.
local function Converse(Trip: Trip, Lines: { Rides.Line }): boolean
	local Npc, Host = Trip.Npc, Trip.Host
	for _, Line in Lines do
		NpcSpeechService:WaitTurn({ Npc, Host })
		AwaitTalks(Trip)
		if not CanConverse(Trip) then
			return false
		end

		if Line.Host then
			Say(Trip, Host, Line.Host, { Npc })
		elseif Line.Guest then
			Say(Trip, Npc, Line.Guest, { Host })
		end
		if Line.Works then
			WaitRead(Host)
			ReleaseHost(Trip)
		end
	end
	return true
end

local function FindHost(Host: Model): Rides.Host?
	for _, Data in Rides.Hosts do
		if table.find(Data.Models, Host.Name) then
			return Data
		end
	end
	return nil
end

-- What it came for, then a few other things while the host works.
local function Meet(Trip: Trip)
	local Visit = Trip.Visit
	Visit.Met = Converse(Trip, Trip.Options.Ride.Talk)
	ReleaseHost(Trip)
	if not Visit.Met or not Visit.Host then
		return
	end

	local Chats = table.clone(Visit.Host.Chats)
	Rolls:Shuffle(Chats)
	for Index = 1, math.min(ChatsPerVisit, #Chats) do
		task.wait(Roll(QuietSeconds))
		if not Converse(Trip, Chats[Index]) then
			return
		end
	end
	task.wait(Roll(QuietSeconds))
end

local function SayGoodbye(Trip: Trip)
	if Converse(Trip, { { Guest = Pick(Rides.Goodbye) }, { Host = Pick(Rides.Farewell) } }) then
		WaitRead(Trip.Host)
	end
end

-- Nobody took it back: it walks.
local function LeaveAlone(Trip: Trip)
	AwaitTalks(Trip)
	-- That talk may have ended with a ride home.
	task.wait(1)
	if not IsCurrent(Trip) or Trip.Leaving then
		return
	end

	SayGoodbye(Trip)
	if not Trip.Leaving then
		EndTrip(Trip, "Done")
	end
end

local function BecomeReady(Trip: Trip)
	AwaitTalks(Trip)
	if not IsCurrent(Trip) then
		return
	end

	Trip.Ready = true
	if Visits[Trip.Host] == Trip then
		Visits[Trip.Host] = nil
	end
	Say(Trip, Trip.Npc, Pick(Rides.Ready))
	task.delay(Roll(StaySeconds), LeaveAlone, Trip)
end

local function MeetHost(Trip: Trip)
	local Host = Trip.Host
	WalkToHost(Trip)
	if not IsCurrent(Trip) then
		return
	end

	if NpcRoutineService:IsSleeping(Host) then
		Say(Trip, Trip.Npc, Pick(Rides.Asleep))
		task.wait(Roll(QuietSeconds))
	elseif IsAlive(Host) and not Visits[Host] then
		Visits[Host] = Trip
		HoldHost(Trip)
		-- It may have been walking away.
		WalkToHost(Trip)
		if not IsCurrent(Trip) then
			return
		end
		Trip.Settled = true
		NpcChatterService:SetFocus(Trip.Npc, Host)
		Meet(Trip)
	elseif IsAlive(Host) then
		-- Busy with someone else: only a word.
		Trip.Settled = true
		NpcChatterService:SetFocus(Trip.Npc, Host)
		Converse(Trip, { Trip.Options.Ride.Talk[1] })
		task.wait(Roll(QuietSeconds))
	end
	BecomeReady(Trip)
end

-- Close enough, and off the horse.
local function Arrive(Trip: Trip)
	if not IsCurrent(Trip) or Trip.Phase ~= "Riding" then
		return
	end

	Trip.Phase = "Arrived"
	NpcFollowService:Stop(Trip.Npc)
	task.spawn(Trip.Options.OnArrived)
	if not NpcChatterService:Engage(Trip.Npc, Trip.Player.Character) then
		EndTrip(Trip, "Taken")
		return
	end

	Say(Trip, Trip.Npc, Trip.Options.Ride.Thanks)
	WaitRead(Trip.Npc)
	if IsCurrent(Trip) then
		MeetHost(Trip)
	end
end

-- Tells the player about its errand, a line at a time. One that comes up while they talk is left out.
local function ChatOnTheWay(Trip: Trip)
	for _, Line in Trip.Options.Ride.Way do
		task.wait(Roll(ChatSeconds))
		if not IsCurrent(Trip) or Trip.Phase ~= "Riding" then
			return
		end
		if not IsTalking(Trip) then
			Say(Trip, Trip.Npc, Line)
		end
	end
end

-- A hit, a fight or a fall takes the NPC away even when nobody tells NpcChatterService.
local function WatchNpc(Trip: Trip)
	for _, Attribute in TakenAttributes do
		table.insert(Trip.Connections, Trip.Npc:GetAttributeChangedSignal(Attribute):Connect(function()
			if Trip.Npc:GetAttribute(Attribute) then
				EndTrip(Trip, "Taken")
			end
		end))
	end
	table.insert(Trip.Connections, Trip.Npc.Destroying:Connect(function()
		EndTrip(Trip, "Taken")
	end))
	table.insert(Trip.Connections, Trip.Host.Destroying:Connect(function()
		if Trip.Phase ~= "Arrived" then
			EndTrip(Trip, "Left")
		end
	end))
end

local function SetOut(Trip: Trip)
	Trip.Phase = "Riding"
	local Following = NpcFollowService:Follow(Trip.Npc, Trip.Player, {
		Goal = Trip.Host,
		GoalRadius = ArriveRadius,
		OnGoal = function()
			Arrive(Trip)
		end,
		OnNear = function()
			Say(Trip, Trip.Npc, Pick(Rides.Near))
		end,
		OnLag = function()
			Say(Trip, Trip.Npc, Pick(Rides.Lagging))
		end,
		OnEnd = function(Reason: string)
			if Reason ~= "Stopped" then
				EndTrip(Trip, if Reason == "Taken" then "Taken" else "Left")
			end
		end,
	})

	if Following then
		task.spawn(ChatOnTheWay, Trip)
	else
		EndTrip(Trip, "Taken")
	end
end

-- Visiting someone, it stops and turns to whoever talks to it.
local function OnTalkStarted(Npc: Model, Player: Player)
	local Trip = Trips[Npc]
	if Trip and Trip.Phase == "Arrived" then
		NpcPathService:Cancel(Npc)
		NpcChatterService:SetFocus(Npc, Player.Character)
	end
end

local function OnTalkEnded(Npc: Model, Player: Player)
	local Trip = Trips[Npc]
	if Trip and Trip.Player == Player and Trip.Phase == "Waiting" then
		SetOut(Trip)
	elseif Trip and Trip.Phase == "Arrived" and not NpcSocialService:IsTalkedTo(Npc) then
		NpcChatterService:SetFocus(Npc, if Trip.Settled then Trip.Host else nil)
	end

	local Home = Leaving[Npc]
	if Home then
		Leaving[Npc] = nil
		SendHome(Npc, Home)
	end
end

-- Whether the NPC could go somewhere with the player now.
function NpcRideService:CanStart(Npc: Model, Player: Player): boolean
	return not Trips[Npc] and not Leaving[Npc] and not NpcFollowService:GetLeader(Npc) and not NpcFollowService:HasFollower(Player)
end

-- The player agreed to take the NPC to Host. They set out as soon as they are done talking.
function NpcRideService:Start(Npc: Model, Player: Player, Host: Model, Options: Options): boolean
	if not self:CanStart(Npc, Player) or not IsAlive(Host) then
		return false
	end

	local Trip: Trip = {
		Npc = Npc,
		Player = Player,
		Host = Host,
		Options = Options,
		Phase = "Waiting",
		Home = Npc:GetPivot(),
		HoldsHost = false,
		Visit = { Ride = Options.Ride, Host = FindHost(Host), Home = Npc:GetPivot(), Met = false },
		Settled = false,
		Ready = false,
		Leaving = false,
		Connections = {},
	}
	Trips[Npc] = Trip
	WatchNpc(Trip)
	if not IsTalking(Trip) then
		SetOut(Trip)
	end
	return true
end

-- The player will not take the NPC any further. Once they arrived there is nothing left to stop.
function NpcRideService:Stop(Npc: Model, Player: Player)
	local Trip = Trips[Npc]
	if Trip and Trip.Player == Player and Trip.Phase ~= "Arrived" then
		EndTrip(Trip, "Stopped")
	end
end

-- The visit the NPC is on, or on its way home from.
local function GetVisit(Npc: Model): Visit?
	local Trip = Trips[Npc]
	if Trip then
		return if Trip.Phase == "Arrived" then Trip.Visit else nil
	end
	local Visit = Visited[Npc]
	return if Visit and Visit.Home == NpcHomeService:GetHome(Npc) then Visit else nil
end

-- Whether the NPC has nothing left to do where it is.
function NpcRideService:CanLeave(Npc: Model): boolean
	local Trip = Trips[Npc]
	return Trip == nil or (Trip.Ready and not Trip.Leaving)
end

function NpcRideService:IsVisiting(Npc: Model): boolean
	local Trip = Trips[Npc]
	return Trip ~= nil and Trip.Phase == "Arrived"
end

-- Whether it is visiting someone the player took it to.
function NpcRideService:IsGuestOf(Npc: Model, Player: Player): boolean
	return self:IsVisiting(Npc) and Trips[Npc].Player == Player
end

-- The NPC says goodbye to its host and is free to go with someone. Yields; returns where its home is, or
-- nil if it was not visiting anyone.
function NpcRideService:Leave(Npc: Model): CFrame?
	local Trip = Trips[Npc]
	if not Trip or not self:CanLeave(Npc) then
		return nil
	end

	Trip.Leaving = true
	SayGoodbye(Trip)
	if not IsCurrent(Trip) then
		return nil
	end
	CloseTrip(Trip)
	return Trip.Home
end

-- Something the NPC says about its visit: "News" (how it goes, or how it went), "Place" or "About" (its
-- host). Nil when it has nothing to tell.
function NpcRideService:GetVisitLine(Npc: Model, Topic: string): string?
	local Visit = GetVisit(Npc)
	if not Visit then
		return nil
	elseif Topic == "News" then
		if not self:CanLeave(Npc) then
			return Visit.Ride.Busy
		end
		return if Visit.Met then Visit.Ride.Done else nil
	end

	local Lines = Visit.Host and (Visit.Host :: any)[Topic] :: { string }?
	return if Lines then Pick(Lines) else nil
end

-- What it says about the visit on the way back.
function NpcRideService:GetBackLines(Npc: Model): { string }
	local Visit = GetVisit(Npc)
	return if Visit and Visit.Met then Visit.Ride.Back else {}
end

-- Where a talk with the NPC starts: with the player taking it somewhere, or with anyone once it is there.
function NpcRideService:GetNode(Npc: Model, Player: Player): string?
	local Trip = Trips[Npc]
	if not Trip or Trip.Phase == "Waiting" then
		return nil
	elseif Trip.Phase == "Riding" then
		return if Trip.Player == Player then "RideWalk" else nil
	end
	return if Trip.Ready then "VisitDone" else "VisitBusy"
end

-- And while it is on its way home by itself.
function NpcRideService:GetHomeNode(Npc: Model): string?
	if not NpcHomeService:GetHome(Npc) then
		return nil
	end
	return if GetVisit(Npc) then "HomewardVisit" else "Homeward"
end

function NpcRideService.KnitInit()
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcFollowService = Knit.GetService("NpcFollowService")
	NpcHomeService = Knit.GetService("NpcHomeService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcRoutineService = Knit.GetService("NpcRoutineService")
	NpcSocialService = Knit.GetService("NpcSocialService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
end

function NpcRideService.KnitStart()
	NpcSocialService.TalkStarted:Connect(OnTalkStarted)
	NpcSocialService.TalkEnded:Connect(OnTalkEnded)

	NpcChatterService:OnLeave(function(Npc: Model)
		local Trip = Trips[Npc]
		if Trip and Trip.Phase ~= "Waiting" then
			EndTrip(Trip, "Taken")
		end
	end)

	Players.PlayerRemoving:Connect(function(Player: Player)
		for _, Trip in table.clone(Trips) do
			if Trip.Player == Player and Trip.Phase ~= "Arrived" then
				EndTrip(Trip, "Left")
			end
		end
	end)
end

return NpcRideService
