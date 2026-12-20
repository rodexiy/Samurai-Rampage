local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- What each village NPC remembers about each player, for as long as the NPC lives: whether they have
-- met, how much it trusts them, what they did to it and for it, and what it has heard about them from
-- other villagers. A player who leaves and comes back is still remembered. Trust is earned slowly:
-- small talk only goes so far, favors go further, and one bad moment undoes a lot.
local NpcMemoryService = Knit.CreateService({
	Name = "NpcMemoryService",
	Client = {},
})

export type Standing = "Hated" | "Disliked" | "Stranger" | "Acquaintance" | "Friend" | "Confidant"
export type FavorState = "Active" | "Delivered" | "Failed"

-- An errand the NPC asked the player to run: carry a message to another village NPC.
export type Favor = {
	Target: Model,
	TargetName: string,
	TargetJob: string,
	Message: number,
	State: FavorState,
}

export type Memory = {
	Trust: number,
	-- They told each other their names.
	Met: boolean,
	Talks: number,
	LastTalk: number,
	-- Trust the current conversation has earned through small talk alone.
	TalkTrust: number,
	-- What other villagers said about the player: positive, negative, or 0 for nothing.
	Heard: number,
	Hurt: number,
	Kicked: number,
	Insults: number,
	Favors: number,
	Favor: Favor?,
	LastFavorAsk: number,
	-- Times the player knocked it down, and times they mocked it while it was down.
	Beaten: number,
	Humiliated: number,
}

local MinTrust = -100
local MaxTrust = 100
-- Talking alone takes a stranger no further than this; the rest is earned with favors.
local TalkTrustLimit = 30
-- Most a single conversation can add through small talk.
local TalkTrustPerConversation = 5
-- Talking again this soon after the last conversation earns nothing more.
local TalkTrustCooldown = 90
-- Hearsay moves the opinion of someone who never met the player by at most this much.
local HearsayLimit = 20
local HearsayShare = 0.35

local Thresholds: { { Standing: Standing, Minimum: number } } = {
	{ Standing = "Confidant", Minimum = 70 },
	{ Standing = "Friend", Minimum = 40 },
	{ Standing = "Acquaintance", Minimum = 15 },
	{ Standing = "Stranger", Minimum = -14 },
	{ Standing = "Disliked", Minimum = -49 },
	{ Standing = "Hated", Minimum = MinTrust },
}

local Memories: { [Model]: { [number]: Memory } } = {}

local function Forget(Npc: Model)
	if not Memories[Npc] then
		return
	end
	Memories[Npc] = nil

	-- Errands that were meant for it can't be done any more.
	for _, Known in Memories do
		for _, Memory in Known do
			local Favor = Memory.Favor
			if Favor and Favor.Target == Npc and Favor.State == "Active" then
				Favor.State = "Failed"
			end
		end
	end
end

local function Track(Npc: Model)
	Npc.Destroying:Connect(function()
		Forget(Npc)
	end)
	Npc:GetAttributeChangedSignal("Died"):Connect(function()
		if Npc:GetAttribute("Died") then
			Forget(Npc)
		end
	end)
end

local function Create(): Memory
	return {
		Trust = 0,
		Met = false,
		Talks = 0,
		LastTalk = -math.huge,
		TalkTrust = 0,
		Heard = 0,
		Hurt = 0,
		Kicked = 0,
		Insults = 0,
		Favors = 0,
		Favor = nil,
		LastFavorAsk = -math.huge,
		Beaten = 0,
		Humiliated = 0,
	}
end

-- The NPC's memory of the player, made the first time it is needed.
function NpcMemoryService:Get(Npc: Model, Player: Player): Memory
	local Known = Memories[Npc]
	if not Known then
		Known = {}
		Memories[Npc] = Known
		Track(Npc)
	end

	local Memory = Known[Player.UserId]
	if not Memory then
		Memory = Create()
		Known[Player.UserId] = Memory
	end

	return Memory
end

-- The NPC's memory of the player, or nil if it never paid them any mind.
function NpcMemoryService:Peek(Npc: Model, Player: Player): Memory?
	local Known = Memories[Npc]
	return if Known then Known[Player.UserId] else nil
end

function NpcMemoryService:GetTrust(Npc: Model, Player: Player): number
	local Memory = self:Peek(Npc, Player)
	return if Memory then Memory.Trust else 0
end

function NpcMemoryService:GetStanding(Npc: Model, Player: Player): Standing
	local Trust = self:GetTrust(Npc, Player)
	for _, Threshold in Thresholds do
		if Trust >= Threshold.Minimum then
			return Threshold.Standing
		end
	end

	return "Hated"
end

-- Changes trust. Gains from small talk (FromTalk) stop at what talk alone can earn.
function NpcMemoryService:AddTrust(Npc: Model, Player: Player, Amount: number, FromTalk: boolean?)
	local Memory = self:Get(Npc, Player)
	if FromTalk and Amount > 0 then
		Amount = math.min(Amount, TalkTrustPerConversation - Memory.TalkTrust, TalkTrustLimit - Memory.Trust)
		if Amount <= 0 then
			return
		end
		Memory.TalkTrust += Amount
	end

	Memory.Trust = math.clamp(Memory.Trust + Amount, MinTrust, MaxTrust)
end

-- A new conversation with the player begins. Coming right back for more earns no more trust.
function NpcMemoryService:BeginTalk(Npc: Model, Player: Player)
	local Memory = self:Get(Npc, Player)
	local Now = os.clock()
	Memory.Talks += 1
	Memory.TalkTrust = if Now - Memory.LastTalk < TalkTrustCooldown then TalkTrustPerConversation else 0
	Memory.LastTalk = Now
end

-- The player struck the NPC.
function NpcMemoryService:Hurt(Npc: Model, Player: Player)
	local Memory = self:Get(Npc, Player)
	Memory.Hurt += 1
	self:AddTrust(Npc, Player, -60)
end

-- The NPC saw or heard of the player attacking someone else.
function NpcMemoryService:Witness(Npc: Model, Player: Player, Saw: boolean)
	self:AddTrust(Npc, Player, if Saw then -25 else -10)
end

-- The NPC passes on what it thinks of the player to Listener, who believes some of it.
function NpcMemoryService:Tell(Speaker: Model, Listener: Model, Player: Player)
	local Opinion = self:GetTrust(Speaker, Player)
	local Memory = self:Get(Listener, Player)
	local Before = Memory.Heard
	Memory.Heard = math.clamp(Memory.Heard + Opinion * HearsayShare, -HearsayLimit, HearsayLimit)
	if not Memory.Met then
		Memory.Trust = math.clamp(Memory.Trust + (Memory.Heard - Before), MinTrust, MaxTrust)
	end
end

-- A player close to Npc that it has a strong opinion of, to gossip about. Nil when there is none.
function NpcMemoryService:FindGossip(Npc: Model, Radius: number): (Player?, number)
	local Known = Memories[Npc]
	if not Known then
		return nil, 0
	end

	local Position = Npc:GetPivot().Position
	for UserId, Memory in Known do
		local Player = Players:GetPlayerByUserId(UserId)
		local Character = Player and Player.Character
		if Character and math.abs(Memory.Trust) >= 25
			and (Character:GetPivot().Position - Position).Magnitude <= Radius then
			return Player, Memory.Trust
		end
	end

	return nil, 0
end

-- Every NPC with an errand for Player that ends at Target, with that errand.
function NpcMemoryService:GetErrandsTo(Target: Model, Player: Player): { [Model]: Favor }
	local Found: { [Model]: Favor } = {}
	for Npc, Known in Memories do
		local Memory = Known[Player.UserId]
		local Favor = Memory and Memory.Favor
		if Favor and Favor.Target == Target and Favor.State == "Active" then
			Found[Npc] = Favor
		end
	end

	return Found
end

return NpcMemoryService
