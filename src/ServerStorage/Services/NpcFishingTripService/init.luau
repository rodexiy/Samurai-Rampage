local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Lines = require(ServerStorage.Services.Services.NpcFishingTripService.Lines)

-- Going fishing with an NPC, for players it calls a friend (NpcSocialService/Scenes/Fishing). The NPC
-- follows the player to the pier (NpcFollowService), on foot or behind them on their horse. Close to it,
-- it goes on ahead to its spot, NPCPaths.NPCFishPoint, fishes and talks for a while; the player may fish
-- along. Then it thanks them, trusts them more, and walks back home.
--
-- There is room for one trip on the server at a time, from the moment the NPC says yes until it leaves
-- the pier: TryReserve is false meanwhile, and the NPC finds an excuse.
local NpcFishingTripService = Knit.CreateService({
	Name = "NpcFishingTripService",
	Client = {},
})

-- Following: on the way. Settling: the NPC walks to its spot. Fishing: at the pier.
type Phase = "Following" | "Settling" | "Fishing"

-- Done: they fished until it was time to go. Goodbye: the player called it off. Left: the player walked
-- away from it. Taken: something more important took the NPC.
type EndReason = "Done" | "Goodbye" | "Left" | "Taken"

type Trip = {
	Npc: Model,
	Player: Player,
	Phase: Phase,
	-- Where the NPC was when they set out.
	Home: CFrame,
	FarSince: number?,
	Connections: { RBXScriptConnection },
}

type Reservation = { Npc: Model, Player: Player, Until: number }

local ObjectiveName = "NpcFishingTrip"
local ObjectiveTitle = "Fishing Trip"
local TargetTitle = "Pier"
local FishingTag = "FishingNpc"
local LineRadius = 60
-- How long the player has to finish the talk the NPC said yes in.
local ReserveSeconds = 30
-- How close to the pier the NPC leaves the player's side and goes on by itself.
local SettleRadius = 75
local SettleAttempts = 3
local SettleSpeed = 14
local TripSeconds = 5 * 60
local QuietSeconds = NumberRange.new(9, 16)
local BiteSeconds = NumberRange.new(35, 60)
local BiteDelay = 1
local ReelSeconds = NumberRange.new(2.5, 4)
local LandChance = 0.6
-- Past this distance the player isn't there anymore; the NPC waits for them this long.
local CompanyDistance = 110
local CompanySeconds = 45
local PraiseDistance = 60
local PraiseDelay = 1.2
-- What an afternoon together is worth to the NPC, and how long until it goes again.
local TripTrust = 8
local FishedFlag = "FishedLately"
local FishedSeconds = 20 * 60
local LeftSeconds = 5 * 60
-- Looking for open water around the spot: the line lands about 12 studs ahead.
local WaterDirections = 24
local WaterDistances = { 8, 12, 16, 24 }
local WaterDepth = 40
local TakenAttributes = { "Died", "Downed", "Ragdoll", "InCombat" }

local Rolls = Random.new()
local Current: Trip? = nil
local Reserved: Reservation? = nil
local Spot: CFrame? = nil

local FishingService
local MovementService
local NpcChatterService
local NpcFollowService
local NpcHomeService
local NpcMemoryService
local NpcPathService
local NpcRoutineService
local NpcSocialService
local NpcSpeechService
local ObjectiveService
local QuestService
local VillageStandingService

local function Pick<T>(List: { T }): T
	return List[Rolls:NextInteger(1, #List)]
end

local function Roll(Range: NumberRange): number
	return Rolls:NextNumber(Range.Min, Range.Max)
end

local function IsCurrent(Trip: Trip): boolean
	return Current == Trip
end

local function IsAlive(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and Npc.PrimaryPart ~= nil and not Npc:GetAttribute("Died")
end

local function GetDistance(Npc: Model, Player: Player): number
	local Character = Player.Character
	return if Character then (Character:GetPivot().Position - Npc:GetPivot().Position).Magnitude else math.huge
end

local function Say(Trip: Trip, Line: string, Extra: { [string]: string }?)
	local Values = NpcChatterService:GetValues(Trip.Npc)
	Values.P = VillageStandingService:GetName(Trip.Player)
	for Key, Value in Extra or {} do
		Values[Key] = Value
	end

	NpcSpeechService:Say(Trip.Npc, Line, LineRadius, true, nil, Values)
end

local function IsWater(Position: Vector3): boolean
	local Hit = workspace:Raycast(Position, -Vector3.yAxis * WaterDepth)
	return Hit ~= nil and Hit.Material == Enum.Material.Water
end

local function IsOpenWater(Position: Vector3, Direction: Vector3): boolean
	for _, Distance in WaterDistances do
		if not IsWater(Position + Direction * Distance + Vector3.yAxis * 4) then
			return false
		end
	end
	return true
end

-- The middle of the widest stretch of open water around the spot; the marker's own direction if there
-- is none.
local function FindWaterDirection(Marker: BasePart): Vector3
	local Directions: { Vector3 } = {}
	local Open: { boolean } = {}
	for Index = 1, WaterDirections do
		Directions[Index] = CFrame.Angles(0, Index / WaterDirections * math.pi * 2, 0).LookVector
		Open[Index] = IsOpenWater(Marker.Position, Directions[Index])
	end

	local BestStart, BestLength = 0, 0
	for Start = 1, WaterDirections do
		local Length = 0
		while Length < WaterDirections and Open[(Start + Length - 1) % WaterDirections + 1] do
			Length += 1
		end
		if Length > BestLength then
			BestStart, BestLength = Start, Length
		end
	end

	if BestLength == 0 then
		return (Marker.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	end
	return Directions[(BestStart + BestLength // 2 - 1) % WaterDirections + 1]
end

-- Where the NPC stands on the ground, facing the water.
local function GetSpot(): CFrame?
	if Spot then
		return Spot
	end

	local Paths = NpcPathService:GetPathsFolder()
	local Marker = Paths and Paths:FindFirstChild("NPCFishPoint") :: BasePart?
	if not Marker then
		warn("[NpcFishingTripService] Missing NPCPaths.NPCFishPoint")
		return nil
	end

	local Ground = workspace:Raycast(Marker.Position + Vector3.yAxis, -Vector3.yAxis * WaterDepth)
	local Position = if Ground then Ground.Position else Marker.Position
	Spot = CFrame.lookAlong(Position, FindWaterDirection(Marker))
	return Spot
end

-- How high above the ground the root of a standing NPC is.
local function GetStandHeight(Npc: Model): number
	local Humanoid = Npc:FindFirstChildWhichIsA("Humanoid")
	local Root = Npc.PrimaryPart
	local Leg = Npc:FindFirstChild("Left Leg") :: BasePart?
	return (if Humanoid then Humanoid.HipHeight else 0) + (if Root then Root.Size.Y * 0.5 else 1) + (if Leg then Leg.Size.Y else 0)
end

local function ShowObjective(Trip: Trip, Text: string)
	local Name = NpcChatterService:GetName(Trip.Npc) or Trip.Npc.Name
	ObjectiveService:AddObjective(Trip.Player, ObjectiveName, {
		{ Name = string.format(Text, Name), TargetAmount = 1, CurrentAmount = 0 },
	}, ObjectiveTitle, false)
end

local function ClearObjective(Trip: Trip, Completed: boolean)
	if Trip.Player.Parent == Players then
		QuestService:RemoveTarget(Trip.Player, TargetTitle)
		ObjectiveService:ClearObjective(Trip.Player, ObjectiveName, Completed)
	end
end

-- Takes the rod out of its hands and lets it move again.
local function PutRodAway(Npc: Model)
	Npc:RemoveTag(FishingTag)
	Npc:SetAttribute("FishingPhase", nil)
	NpcRoutineService:SetAnimation(Npc, nil)

	local Root = Npc.PrimaryPart
	if Root then
		Root.Anchored = false
		if Root:CanSetNetworkOwnership() then
			Root:SetNetworkOwner(nil)
		end
	end
end

local function Remember(Trip: Trip, Completed: boolean)
	if Trip.Player.Parent ~= Players or not IsAlive(Trip.Npc) then
		return
	end

	NpcMemoryService:SetFlag(Trip.Npc, Trip.Player, FishedFlag, if Completed then FishedSeconds else LeftSeconds)
	if Completed then
		NpcMemoryService:AddTrust(Trip.Npc, Trip.Player, TripTrust)
	end
end

local function EndTrip(Trip: Trip, Reason: EndReason)
	if not IsCurrent(Trip) then
		return
	end
	Current = nil
	for _, Connection in Trip.Connections do
		Connection:Disconnect()
	end

	local Npc = Trip.Npc
	local Completed = Trip.Phase == "Fishing" and (Reason == "Done" or Reason == "Goodbye")
	ClearObjective(Trip, Completed)
	Remember(Trip, Completed)
	if Trip.Phase == "Following" then
		NpcFollowService:Stop(Npc)
	else
		NpcPathService:Cancel(Npc)
	end
	if Trip.Phase == "Fishing" then
		PutRodAway(Npc)
	end
	Npc:SetAttribute(NpcFollowService.CompanionAttribute, nil)

	if Reason == "Taken" then
		NpcHomeService:ReturnLater(Npc, Trip.Home)
		return
	end

	-- It stays for its goodbyes before it goes.
	if not NpcChatterService:IsEngaged(Npc) then
		NpcChatterService:Engage(Npc, Trip.Player.Character)
	end
	Say(Trip, Pick((Lines :: any)[Reason] :: { string }))
	task.delay(NpcSpeechService:GetWriteWait({ Npc }) + 1.5, function()
		NpcChatterService:Disengage(Npc)
		NpcHomeService:Return(Npc, Trip.Home)
	end)
end

-- Says each line once the one before was read, for as long as the trip goes on.
local function Chat(Trip: Trip, Topic: { string })
	for _, Line in Topic do
		NpcSpeechService:WaitTurn({ Trip.Npc })
		if not IsCurrent(Trip) then
			return
		end
		Say(Trip, Line)
	end
end

local function Animate(Npc: Model, Name: string)
	local Animations = ReplicatedStorage.Assets.Tools.FishingRod.Animations
	NpcRoutineService:SetAnimation(Npc, "Fishing", (Animations:FindFirstChild(Name) :: Animation).AnimationId)
end

-- A fish takes the NPC's bait. It lands it, or not.
local function HookFish(Trip: Trip)
	local Npc = Trip.Npc
	Npc:SetAttribute("FishingPhase", "Bite")
	Say(Trip, Pick(Lines.Bite))
	task.wait(BiteDelay)
	if not IsCurrent(Trip) then
		return
	end

	Npc:SetAttribute("FishingPhase", "Reeling")
	Animate(Npc, "Struggle")
	task.wait(Roll(ReelSeconds))
	if not IsCurrent(Trip) then
		return
	end

	Npc:SetAttribute("FishingPhase", nil)
	Animate(Npc, "Reel")
	Say(Trip, Pick(if Rolls:NextNumber() < LandChance then Lines.Landed else Lines.Escaped))
end

-- Whether the player is still around; the NPC gives them a while to come back.
local function HasCompany(Trip: Trip): boolean
	if GetDistance(Trip.Npc, Trip.Player) <= CompanyDistance then
		Trip.FarSince = nil
		return true
	end

	Trip.FarSince = Trip.FarSince or os.clock()
	if os.clock() - (Trip.FarSince :: number) > CompanySeconds then
		EndTrip(Trip, "Left")
	end
	return false
end

local function PassTheTime(Trip: Trip)
	local Topics = table.clone(Lines.Topics)
	Rolls:Shuffle(Topics)
	local EndsAt = os.clock() + TripSeconds
	local NextBite = os.clock() + Roll(BiteSeconds)

	Say(Trip, Pick(Lines.Arrived))
	while IsCurrent(Trip) do
		task.wait(Roll(QuietSeconds))
		if not IsCurrent(Trip) then
			return
		end

		-- The player may have come back to life in another body.
		NpcChatterService:SetFocus(Trip.Npc, Trip.Player.Character)
		if not HasCompany(Trip) or NpcSocialService:GetTalk(Trip.Player) == Trip.Npc then
			continue
		end

		if os.clock() >= EndsAt then
			EndTrip(Trip, "Done")
		elseif os.clock() >= NextBite then
			NextBite = os.clock() + Roll(BiteSeconds)
			HookFish(Trip)
		else
			local Topic = table.remove(Topics)
			if Topic then
				Chat(Trip, Topic)
			end
		end
	end
end

local function StartFishing(Trip: Trip, Place: CFrame)
	local Npc = Trip.Npc
	local Root = Npc.PrimaryPart
	if not Root then
		return
	end

	Trip.Phase = "Fishing"
	Npc:PivotTo(Place + Vector3.yAxis * GetStandHeight(Npc))
	Root.Anchored = true
	Npc:AddTag(FishingTag)
	Animate(Npc, "Reel")
	NpcChatterService:SetFocus(Npc, Trip.Player.Character)

	QuestService:RemoveTarget(Trip.Player, TargetTitle)
	ShowObjective(Trip, "Fish with %s")
	task.spawn(PassTheTime, Trip)
end

-- Close enough: the NPC leaves the player's side and walks to its spot by itself.
local function Settle(Trip: Trip)
	local Place = GetSpot()
	local Npc = Trip.Npc
	if not IsCurrent(Trip) or not Place then
		return
	end

	Trip.Phase = "Settling"
	NpcFollowService:Stop(Npc)
	if not NpcChatterService:Engage(Npc) then
		EndTrip(Trip, "Taken")
		return
	end
	Npc:SetAttribute(NpcFollowService.CompanionAttribute, Trip.Player.UserId)
	Say(Trip, Pick(Lines.Near))

	local WalkSpeed = Npc:GetAttribute("DefaultWalkSpeed") :: number?
	local RunSpeed = Npc:GetAttribute("RunningWalkSpeed") :: number?
	MovementService:SetNpcSpeeds(Npc, SettleSpeed, RunSpeed or SettleSpeed)
	for _ = 1, SettleAttempts do
		local Reached = NpcPathService:WalkToPosition(Npc, Place.Position, function(): boolean
			return IsCurrent(Trip)
		end)
		if Reached or not IsCurrent(Trip) then
			break
		end
	end
	MovementService:SetNpcSpeeds(Npc, WalkSpeed or SettleSpeed, RunSpeed or SettleSpeed)

	if IsCurrent(Trip) then
		StartFishing(Trip, Place)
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
end

-- Holds the one place there is for this NPC and player. False while someone else has it, or while
-- another NPC is already with the player.
function NpcFishingTripService:TryReserve(Npc: Model, Player: Player): boolean
	local Held = Reserved
	local Taken = Held ~= nil and os.clock() < Held.Until and (Held.Npc ~= Npc or Held.Player ~= Player)
	if Current or Taken or NpcFollowService:HasFollower(Player) or not GetSpot() then
		return false
	end

	Reserved = { Npc = Npc, Player = Player, Until = os.clock() + ReserveSeconds }
	return true
end

-- The NPC sets out with the player, once it said yes.
function NpcFishingTripService:Start(Npc: Model, Player: Player): boolean
	local Place = GetSpot()
	if not Place or not self:TryReserve(Npc, Player) then
		return false
	end
	Reserved = nil

	local Trip: Trip = {
		Npc = Npc,
		Player = Player,
		Phase = "Following",
		Home = Npc:GetPivot(),
		FarSince = nil,
		Connections = {},
	}
	Current = Trip
	local Following = NpcFollowService:Follow(Npc, Player, {
		Goal = Place.Position,
		GoalRadius = SettleRadius,
		OnGoal = function()
			Settle(Trip)
		end,
		OnNear = function()
			Say(Trip, Pick(Lines.Passing))
		end,
		OnLag = function()
			Say(Trip, Pick(Lines.Lagging))
		end,
		OnEnd = function(Reason: string)
			if Reason ~= "Stopped" then
				EndTrip(Trip, if Reason == "Taken" then "Taken" else "Left")
			end
		end,
	})
	if not Following then
		Current = nil
		return false
	end

	WatchNpc(Trip)
	ShowObjective(Trip, "Go to the pier with %s")
	QuestService:CreateTargetAtPosition(Player, TargetTitle, Place.Position + Vector3.yAxis * 3)
	Say(Trip, Pick(Lines.Leaving))
	return true
end

-- The player calls it a day, on the way or at the pier.
function NpcFishingTripService:Leave(Npc: Model, Player: Player)
	local Trip = Current
	if Trip and Trip.Npc == Npc and Trip.Player == Player then
		EndTrip(Trip, "Goodbye")
	end
end

-- Where a talk between the two starts during their trip.
function NpcFishingTripService:GetNode(Npc: Model, Player: Player): string?
	local Trip = Current
	if not Trip or Trip.Npc ~= Npc or Trip.Player ~= Player then
		return nil
	end
	return if Trip.Phase == "Fishing" then "FishingPier" else "FishingWalk"
end

function NpcFishingTripService.KnitInit()
	FishingService = Knit.GetService("FishingService")
	MovementService = Knit.GetService("MovementService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcFollowService = Knit.GetService("NpcFollowService")
	NpcHomeService = Knit.GetService("NpcHomeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcRoutineService = Knit.GetService("NpcRoutineService")
	NpcSocialService = Knit.GetService("NpcSocialService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	QuestService = Knit.GetService("QuestService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function NpcFishingTripService.KnitStart()
	NpcChatterService:OnLeave(function(Npc: Model)
		if Current and Current.Npc == Npc then
			EndTrip(Current, "Taken")
		end
	end)

	FishingService.Caught:Connect(function(Player: Player, Fish: string)
		local Trip = Current
		if not Trip or Trip.Player ~= Player or Trip.Phase ~= "Fishing" or GetDistance(Trip.Npc, Player) > PraiseDistance then
			return
		end
		task.wait(PraiseDelay)
		NpcSpeechService:WaitTurn({ Trip.Npc })
		if IsCurrent(Trip) then
			Say(Trip, Pick(Lines.Praise), { Fish = Fish })
		end
	end)

	Players.PlayerRemoving:Connect(function(Player: Player)
		if Current and Current.Player == Player then
			EndTrip(Current, "Left")
		end
	end)
end

return NpcFishingTripService
