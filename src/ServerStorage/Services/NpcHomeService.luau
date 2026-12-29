local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Brings back a village NPC that went somewhere with a player (NpcFishingTripService, NpcRideService):
-- far from its streets it has nowhere to go. It walks for as long as someone could see it, and is simply
-- home once nobody can. What gets in its way (a fight, a scare) only makes it later, and it stops for
-- whoever talks to it.
local NpcHomeService = Knit.CreateService({
	Name = "NpcHomeService",
	Client = {},
})

type Journey = {
	Home: CFrame,
	Walking: boolean,
}

local HomeRadius = 40
local WatchedDistance = 180
local WatchSeconds = 4
local RetrySeconds = 30
-- No path is found all the way from one village to another: it walks this far at a time, straight home or
-- turned by one of these angles, in degrees, when something is in the way.
local LegDistance = 150
local LegAngles = { 0, 35, -35, 70, -70 }
local GroundProbeHeight = 200

-- Everyone who still has to get home, on the way or held up by something.
local Journeys: { [Model]: Journey } = {}

local NpcChatterService
local NpcPathService
local NpcSocialService

local function IsHome(Npc: Model, Home: CFrame): boolean
	return (Npc:GetPivot().Position - Home.Position).Magnitude <= HomeRadius
end

local function IsWatched(Npc: Model): boolean
	local Position = Npc:GetPivot().Position
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and (Character:GetPivot().Position - Position).Magnitude <= WatchedDistance then
			return true
		end
	end
	return false
end

local function IsWalking(Npc: Model, Journey: Journey): boolean
	return Journeys[Npc] == Journey and Journey.Walking
end

-- Cuts the walk short once nobody is around to see it.
local function WatchWalk(Npc: Model, Journey: Journey)
	if not IsWalking(Npc, Journey) then
		return
	end

	if not IsWatched(Npc) then
		NpcPathService:Cancel(Npc)
	end
	task.delay(WatchSeconds, WatchWalk, Npc, Journey)
end

local function FindGround(Position: Vector3): Vector3?
	local Probe = RaycastParams.new()
	Probe.FilterType = Enum.RaycastFilterType.Include
	Probe.FilterDescendantsInstances = { workspace.Terrain }

	local Hit = workspace:Raycast(Position + Vector3.yAxis * GroundProbeHeight, -Vector3.yAxis * GroundProbeHeight * 2, Probe)
	return if Hit and Hit.Material ~= Enum.Material.Water then Hit.Position else nil
end

-- Walks the next stretch of the way; false when there is none.
local function WalkLeg(Npc: Model, Journey: Journey): boolean
	local Position, Home = Npc:GetPivot().Position, Journey.Home.Position
	local Way = Vector3.new(Home.X - Position.X, 0, Home.Z - Position.Z)
	if Way.Magnitude <= LegDistance then
		return NpcPathService:WalkToPosition(Npc, Home)
	end

	for _, Angle in LegAngles do
		local Ground = FindGround(Position + CFrame.Angles(0, math.rad(Angle), 0) * (Way.Unit * LegDistance))
		if Ground and NpcPathService:WalkToPosition(Npc, Ground) then
			return true
		elseif not IsWalking(Npc, Journey) or NpcSocialService:IsTalkedTo(Npc) then
			return false
		end
	end
	return false
end

-- Without a way to walk, it stays where it is until nobody is looking.
local function Walk(Npc: Model, Journey: Journey)
	task.delay(WatchSeconds, WatchWalk, Npc, Journey)
	while IsWalking(Npc, Journey) and Npc:IsDescendantOf(workspace) and IsWatched(Npc) and not IsHome(Npc, Journey.Home) do
		if NpcSocialService:IsTalkedTo(Npc) then
			NpcSocialService.TalkEnded:Wait()
		elseif not WalkLeg(Npc, Journey) then
			task.wait(WatchSeconds)
		end
	end
end

-- Sends the NPC back to Home; right away, unless something else holds it.
function NpcHomeService:Return(Npc: Model, Home: CFrame)
	local Journey = Journeys[Npc]
	if Journey and Journey.Walking then
		return
	end
	if not Npc:IsDescendantOf(workspace) or Npc:GetAttribute("Died") or IsHome(Npc, Home) then
		Journeys[Npc] = nil
		return
	end
	if not NpcChatterService:Engage(Npc) then
		self:ReturnLater(Npc, Home)
		return
	end

	local Started: Journey = { Home = Home, Walking = true }
	Journeys[Npc] = Started
	Walk(Npc, Started)
	-- Someone else took care of getting it home (Stop).
	if Journeys[Npc] ~= Started then
		return
	end
	-- Something took it on the way (OnLeave).
	if not Started.Walking then
		self:ReturnLater(Npc, Home)
		return
	end

	Journeys[Npc] = nil
	if Npc:IsDescendantOf(workspace) and not IsHome(Npc, Home) then
		Npc:PivotTo(Home)
	end
	NpcChatterService:Disengage(Npc)
end

-- The same, once whatever took the NPC had time to pass.
function NpcHomeService:ReturnLater(Npc: Model, Home: CFrame)
	local Journey: Journey = { Home = Home, Walking = false }
	Journeys[Npc] = Journey
	task.delay(RetrySeconds, function()
		if Journeys[Npc] == Journey then
			self:Return(Npc, Home)
		end
	end)
end

-- Where the NPC has to get back to; nil when it is not away, or still busy there.
function NpcHomeService:GetHome(Npc: Model): CFrame?
	local Journey = Journeys[Npc]
	return if Journey then Journey.Home else nil
end

-- The NPC will not go home by itself after all. Returns where that was.
function NpcHomeService:Stop(Npc: Model): CFrame?
	local Journey = Journeys[Npc]
	if not Journey then
		return nil
	end

	Journeys[Npc] = nil
	if Journey.Walking then
		NpcPathService:Cancel(Npc)
		NpcChatterService:Disengage(Npc)
	end
	return Journey.Home
end

function NpcHomeService.KnitInit()
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcSocialService = Knit.GetService("NpcSocialService")
end

function NpcHomeService.KnitStart()
	NpcChatterService:OnLeave(function(Npc: Model)
		local Journey = Journeys[Npc]
		if Journey then
			Journey.Walking = false
		end
	end)

	NpcSocialService.TalkStarted:Connect(function(Npc: Model, Player: Player)
		local Journey = Journeys[Npc]
		if Journey and Journey.Walking then
			NpcPathService:Cancel(Npc)
			NpcChatterService:SetFocus(Npc, Player.Character)
		end
	end)
	NpcSocialService.TalkEnded:Connect(function(Npc: Model)
		local Journey = Journeys[Npc]
		if Journey and Journey.Walking and not NpcSocialService:IsTalkedTo(Npc) then
			NpcChatterService:SetFocus(Npc, nil)
		end
	end)
end

return NpcHomeService
