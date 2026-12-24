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
-- How well an NPC remembers the player from their talks: never had one, only vaguely, or well.
export type Recall = "None" | "Vague" | "Clear"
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
	-- The player learned the NPC's name; until then they only see "???".
	NameKnown: boolean,
	-- How much they have talked, in exchanges, and when they last did.
	Exchanges: number,
	LastExchange: number,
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
	-- Things it remembers having happened between them, each until when (os.time); see SetFlag.
	Flags: { [string]: number },
	-- How often it told the player each fact or topic, so it doesn't tell the same story twice.
	Told: { [string]: number },
	-- What it said to the player last, newest at the end, so it doesn't repeat itself.
	Recent: { string },
	-- What the player answered to its questions: Origin, Purpose, Lord.
	Answers: { [string]: string },
}

local MinTrust = -100
local MaxTrust = 100
-- Forgiving wipes a wrong clean but earns nothing: it treats the player at least as a wary stranger.
local ForgivenTrust = -5
-- Talking alone takes a stranger no further than this; the rest is earned with favors.
local TalkTrustLimit = 30
-- Most a single conversation can add through small talk.
local TalkTrustPerConversation = 8
-- Talking again this soon after the last conversation earns nothing more.
local TalkTrustCooldown = 90
-- Hearsay moves the opinion of someone who never met the player by at most this much.
local HearsayLimit = 20
local HearsayShare = 0.35
-- How many of its last lines to the player it avoids saying again.
local RecentLines = 24

local Thresholds: { { Standing: Standing, Minimum: number } } = {
	{ Standing = "Confidant", Minimum = 70 },
	{ Standing = "Friend", Minimum = 40 },
	{ Standing = "Acquaintance", Minimum = 15 },
	{ Standing = "Stranger", Minimum = -14 },
	{ Standing = "Disliked", Minimum = -49 },
	{ Standing = "Hated", Minimum = MinTrust },
}

-- Any talk is fresh in mind for FreshSeconds. After that it takes ClearExchanges to be remembered well,
-- and what they talked fades by half every RecallHalfLife seconds.
local FreshSeconds = 3 * 60
local ClearExchanges = 6
local RecallHalfLife = 30 * 60
-- Nobody forgets who did one of these for them.
local MemorableFlags = { "Coin", "Sake", "Dogeza" }

local ErrandLost = Instance.new("BindableEvent")
-- Fires with a player whose errand can't be done any more: the one who gave it, or the one it was for, is gone.
NpcMemoryService.ErrandLost = ErrandLost.Event

local Memories: { [Model]: { [number]: Memory } } = {}

local NpcNewsService

local function LoseErrand(UserId: number)
	local Player = Players:GetPlayerByUserId(UserId)
	if Player then
		ErrandLost:Fire(Player)
	end
end

local function Forget(Npc: Model)
	local Forgotten = Memories[Npc]
	if not Forgotten then
		return
	end
	Memories[Npc] = nil

	for UserId, Memory in Forgotten do
		if Memory.Favor and Memory.Favor.State ~= "Failed" then
			LoseErrand(UserId)
		end
	end

	-- Errands that were meant for it can't be done any more.
	for _, Known in Memories do
		for UserId, Memory in Known do
			local Favor = Memory.Favor
			if Favor and Favor.Target == Npc and Favor.State == "Active" then
				Favor.State = "Failed"
				LoseErrand(UserId)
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
		NameKnown = false,
		Exchanges = 0,
		LastExchange = -math.huge,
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
		Flags = {},
		Told = {},
		Recent = {},
		Answers = {},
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
		-- What it has heard of the player colours how a stranger first takes them.
		Memory.Trust = NpcNewsService:GetBias(Npc, Player)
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

-- The player and the NPC exchanged words; Amount is more for what sticks, like a name.
function NpcMemoryService:AddExchange(Npc: Model, Player: Player, Amount: number?)
	local Memory = self:Get(Npc, Player)
	Memory.Exchanges += Amount or 1
	Memory.LastExchange = os.clock()
end

local function IsMemorable(Npc: Model, Player: Player, Memory: Memory): boolean
	if Memory.Hurt + Memory.Beaten + Memory.Humiliated + Memory.Favors > 0 or Memory.Favor then
		return true
	end
	for _, Flag in MemorableFlags do
		if NpcMemoryService:HasFlag(Npc, Player, Flag) then
			return true
		end
	end
	return false
end

-- How well the NPC remembers the player: by how much they talked and how long ago, and for good once
-- they know each other well or something memorable happened between them.
function NpcMemoryService:GetRecall(Npc: Model, Player: Player): Recall
	local Memory = self:Peek(Npc, Player)
	if not Memory then
		return "None"
	elseif IsMemorable(Npc, Player, Memory) then
		return "Clear"
	elseif Memory.Exchanges == 0 then
		return "None"
	end

	local Elapsed = os.clock() - Memory.LastExchange
	local Known = Memory.Trust >= Thresholds[3].Minimum
	local Left = Memory.Exchanges * 0.5 ^ (Elapsed / RecallHalfLife)
	return if Known or Elapsed < FreshSeconds or Left >= ClearExchanges then "Clear" else "Vague"
end

-- The player heard the NPC's name.
function NpcMemoryService:LearnName(Npc: Model, Player: Player)
	self:Get(Npc, Player).NameKnown = true
end

function NpcMemoryService:KnowsName(Npc: Model, Player: Player): boolean
	local Memory = self:Peek(Npc, Player)
	return Memory ~= nil and Memory.NameKnown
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

-- The NPC accepted the player's apology: nothing they did to it counts against them anymore.
function NpcMemoryService:Forgive(Npc: Model, Player: Player)
	local Memory = self:Get(Npc, Player)
	Memory.Hurt = 0
	Memory.Kicked = 0
	Memory.Insults = 0
	Memory.Trust = math.max(Memory.Trust, ForgivenTrust)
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

-- Remembers something about the player for Seconds, or for as long as the NPC lives without them.
function NpcMemoryService:SetFlag(Npc: Model, Player: Player, Name: string, Seconds: number?)
	self:Get(Npc, Player).Flags[Name] = if Seconds then os.time() + Seconds else math.huge
end

function NpcMemoryService:HasFlag(Npc: Model, Player: Player, Name: string): boolean
	local Memory = self:Peek(Npc, Player)
	local Until = Memory and Memory.Flags[Name]
	return Until ~= nil and Until > os.time()
end

function NpcMemoryService:ClearFlag(Npc: Model, Player: Player, Name: string)
	local Memory = self:Peek(Npc, Player)
	if Memory then
		Memory.Flags[Name] = nil
	end
end

-- Counts one more telling of Key to the player; returns how often it was told before.
function NpcMemoryService:MarkTold(Npc: Model, Player: Player, Key: string): number
	local Told = self:Get(Npc, Player).Told
	local Before = Told[Key] or 0
	Told[Key] = Before + 1
	return Before
end

function NpcMemoryService:WasTold(Npc: Model, Player: Player, Key: string): number
	local Memory = self:Peek(Npc, Player)
	return if Memory then Memory.Told[Key] or 0 else 0
end

-- The NPC just said Text to the player.
function NpcMemoryService:Said(Npc: Model, Player: Player, Text: string)
	local Recent = self:Get(Npc, Player).Recent
	local Index = table.find(Recent, Text)
	if Index then
		table.remove(Recent, Index)
	end
	table.insert(Recent, Text)
	if #Recent > RecentLines then
		table.remove(Recent, 1)
	end
end

function NpcMemoryService:SaidRecently(Npc: Model, Player: Player, Text: string): boolean
	local Memory = self:Peek(Npc, Player)
	return Memory ~= nil and table.find(Memory.Recent, Text) ~= nil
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

-- Whether some NPC waits on an errand of the player, delivered or not.
function NpcMemoryService:HasErrand(Player: Player): boolean
	for _, Known in Memories do
		local Memory = Known[Player.UserId]
		if Memory and Memory.Favor and Memory.Favor.State ~= "Failed" then
			return true
		end
	end

	return false
end

-- Nobody waits on the player's errands any longer.
function NpcMemoryService:DropErrands(Player: Player)
	for _, Known in Memories do
		local Memory = Known[Player.UserId]
		if Memory then
			Memory.Favor = nil
		end
	end
end

function NpcMemoryService.KnitInit()
	NpcNewsService = Knit.GetService("NpcNewsService")
end

return NpcMemoryService
