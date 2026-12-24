local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Who in a village knows what. Something that happens there (a VillageStandingService deed) is known
-- at first only to whoever it happened to and whoever saw or heard it; everyone else has to be told.
-- One NPC tells another when they stop to chat (NpcChatterService), when someone runs to a guard, or
-- when a cry of alarm reaches them, one piece of news at a time: a gossip rarely keeps it in, a stoic
-- mostly does. What an NPC makes of a player follows from the deeds it knows of, and what the player
-- told one of them about themselves travels the same way.
local NpcNewsService = Knit.CreateService({
	Name = "NpcNewsService",
	Client = {},
})

export type Deed = {
	Id: number,
	Kind: string,
	-- The player who did it, if a player did it.
	UserId: number?,
	-- The village NPC it happened to, if any.
	Npc: Model?,
	-- What lines about it may mention: Culprit, Victim, Winner, Loser, Name, Target, Amount, Place.
	Values: { [string]: string },
	Time: number,
	-- It earns the player no honor (see NpcRewardLimitService).
	Unrewarded: boolean?,
}

export type News = {
	Deed: Deed,
	Witnessed: boolean,
	-- Who told it, when it didn't see it itself.
	From: Model?,
	Time: number,
}

-- What a player claimed about themselves, and how much harm the NPC knew them to have done back then.
export type Claim = { Value: string, Infamy: number }

type Ledger = { Honor: number, Infamy: number }

-- News older than this is no longer passed on.
local StaleSeconds = 40 * 60
-- A cry of alarm or a report is about what just happened.
local AlarmSeconds = 3 * 60
-- How often an NPC brings up news in a chat, by nature.
local TellChances: { [string]: number } = {
	Gossip = 1,
	Proud = 0.6,
	Brave = 0.6,
	Meek = 0.55,
	Timid = 0.45,
	Coward = 0.45,
	Stoic = 0.25,
}
local TellChanceDefault = 0.5
-- The graver the news, the sooner it is told; a murder is hard to keep in.
local Weights: { [string]: number } = {
	Murder = 6,
	Assault = 3,
	Robbery = 4,
	RobberKilled = 5,
	RobberCaught = 3,
	Rescue = 4,
	Brawl = 2,
	DuelWon = 3,
	DuelLost = 3,
	Arrest = 3,
	Bounty = 2,
	Kick = 2,
	Favor = 1.5,
	Deliver = 1,
	Gift = 1,
	Apology = 0.5,
}
local MurderTellBonus = 0.35

-- Small kindnesses are only noticed up close; blows are seen from afar and heard around the corner.
local Quiet: { [string]: boolean } = { Favor = true, Deliver = true, Gift = true, Apology = true }
local QuietSight = 14
local LoudSight = 60
local LoudHearing = 18
-- The same scene (blow after blow) is looked over for new witnesses at most this often.
local ScanCooldown = 3
-- Infamy earned since a claim of peace that gives it away as a lie.
local LieInfamy = 6

local Known: { [Model]: { [number]: News } } = {}
local Ledgers: { [Model]: { [number]: Ledger } } = {}
local Claims: { [Model]: { [number]: { [string]: Claim } } } = {}
local LastScans: { [number]: number } = {}
local Rolls = Random.new()

local CrimeService
local NpcChatterService
local NpcMemoryService
local NpcTemperService
local VillageStandingService

local function IsAlive(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and not Npc:GetAttribute("Died")
end

local function GetLedger(Npc: Model, UserId: number): Ledger
	local Kept = Ledgers[Npc]
	if not Kept then
		Kept = {}
		Ledgers[Npc] = Kept
	end

	local Ledger = Kept[UserId]
	if not Ledger then
		Ledger = { Honor = 0, Infamy = 0 }
		Kept[UserId] = Ledger
	end
	return Ledger
end

local function PeekLedger(Npc: Model, UserId: number): Ledger?
	local Kept = Ledgers[Npc]
	return if Kept then Kept[UserId] else nil
end

-- The deed counts for or against the player in the eyes of the NPC that just learned of it.
local function Weigh(Npc: Model, Deed: Deed, Witnessed: boolean)
	local UserId = Deed.UserId
	local Player = if UserId then Players:GetPlayerByUserId(UserId) else nil
	if not UserId or not Player then
		return
	end

	local Before = NpcNewsService:GetBias(Npc, Player)
	local Effect = VillageStandingService:GetEffect(Deed.Kind)
	local Ledger = GetLedger(Npc, UserId)
	Ledger.Honor = math.max(0, Ledger.Honor + (if Deed.Unrewarded then 0 else Effect.Honor or 0))
	Ledger.Infamy = math.max(0, Ledger.Infamy + (Effect.Infamy or 0))

	-- Someone it saw but never met is judged by what is said of them.
	local Memory = NpcMemoryService:Peek(Npc, Player)
	local Change = NpcNewsService:GetBias(Npc, Player) - Before
	if Memory and not Memory.Met and not Witnessed and Change ~= 0 then
		NpcMemoryService:AddTrust(Npc, Player, Change)
	end
end

local function Prune(Heard: { [number]: News })
	local Oldest = os.time() - StaleSeconds
	for Id, News in Heard do
		if News.Deed.Time < Oldest then
			Heard[Id] = nil
		end
	end
end

-- The NPC learns of the deed, by seeing it or from From. False when it already knew.
local function Learn(Npc: Model, Deed: Deed, Witnessed: boolean, From: Model?): boolean
	local Heard = Known[Npc]
	if not Heard then
		return false
	end

	local Existing = Heard[Deed.Id]
	if Existing then
		Existing.Witnessed = Existing.Witnessed or Witnessed
		return false
	end

	Prune(Heard)
	Heard[Deed.Id] = { Deed = Deed, Witnessed = Witnessed, From = From, Time = os.clock() }
	Weigh(Npc, Deed, Witnessed)

	local Village = NpcChatterService:GetVillage(Npc)
	if Village and Deed.UserId then
		VillageStandingService:Refresh(Deed.UserId, Village)
	end
	return true
end

local function Notices(Npc: Model, Deed: Deed, Scene: Model): boolean
	if Quiet[Deed.Kind] then
		return CrimeService:CanSee(Npc, Scene, QuietSight)
	end

	local Distance = (Npc:GetPivot().Position - Scene:GetPivot().Position).Magnitude
	return Distance <= LoudHearing or CrimeService:CanSee(Npc, Scene, LoudSight)
end

-- The deed happens in the village, at Scene: whoever it happened to and whoever notices know of it.
-- Called again as the same scene goes on, for those who only now look. With Witnesses, only they do:
-- whoever else saw it can't tell who did it.
function NpcNewsService:Break(Deed: Deed, Village: string, Scene: Model, Witnesses: { Model }?)
	if Witnesses then
		for _, Npc in Witnesses do
			if IsAlive(Npc) then
				Learn(Npc, Deed, true)
			end
		end
		return
	end

	local Now = os.clock()
	if Now - (LastScans[Deed.Id] or -math.huge) < ScanCooldown then
		return
	end
	LastScans[Deed.Id] = Now
	task.delay(StaleSeconds, function()
		LastScans[Deed.Id] = nil
	end)

	for _, Npc in NpcChatterService:GetMembers(Village) do
		if IsAlive(Npc) and (Npc == Deed.Npc or Notices(Npc, Deed, Scene)) then
			Learn(Npc, Deed, true)
		end
	end
end

local function CopyClaims(Speaker: Model, Listener: Model)
	for UserId, Told in Claims[Speaker] or {} do
		local Kept = Claims[Listener] or {}
		Claims[Listener] = Kept
		local Mine = Kept[UserId] or {}
		Kept[UserId] = Mine
		for Key, Claim in Told do
			if not Mine[Key] then
				local Ledger = PeekLedger(Listener, UserId)
				Mine[Key] = { Value = Claim.Value, Infamy = if Ledger then Ledger.Infamy else 0 }
			end
		end
	end
end

-- Speaker tells Listener about the deed, and whatever players told it about themselves.
function NpcNewsService:Tell(Speaker: Model, Listener: Model, Deed: Deed)
	Learn(Listener, Deed, false, Speaker)
	CopyClaims(Speaker, Listener)
end

local PeopleKeys = { "Culprit", "Victim", "Winner", "Loser", "Guard", "Target" }

-- Whether the deed is about the NPC without having been recorded as its own (Deed.Npc): lines about it
-- would have the NPC speak, or be told, of itself as someone else.
function NpcNewsService:IsMentioned(Npc: Model, Deed: Deed): boolean
	if Deed.Npc == Npc then
		return false
	end

	local Name = NpcChatterService:GetName(Npc)
	for _, Key in PeopleKeys do
		if Name and Deed.Values[Key] == Name then
			return true
		end
	end
	return false
end

-- Something Speaker knows and Listener doesn't that it feels like telling now, graver news first more
-- often than not. Nil when it has nothing new or keeps it to itself.
function NpcNewsService:PickNews(Speaker: Model, Listener: Model): Deed?
	local Heard = Known[Speaker]
	local Told = Known[Listener]
	if not Heard or not Told then
		return nil
	end

	local Fresh: { Deed } = {}
	local Total = 0
	local HasMurder = false
	local Oldest = os.time() - StaleSeconds
	for Id, News in Heard do
		if not Told[Id] and News.Deed.Time >= Oldest and not self:IsMentioned(Speaker, News.Deed)
			and not self:IsMentioned(Listener, News.Deed) then
			table.insert(Fresh, News.Deed)
			Total += Weights[News.Deed.Kind] or 1
			HasMurder = HasMurder or News.Deed.Kind == "Murder"
		end
	end

	local Nature = NpcTemperService:GetNature(Speaker)
	local Chance = (if Nature then TellChances[Nature] else nil) or TellChanceDefault
	if #Fresh == 0 or Rolls:NextNumber() > Chance + (if HasMurder then MurderTellBonus else 0) then
		return nil
	end

	local Roll = Rolls:NextNumber() * Total
	for _, Deed in Fresh do
		Roll -= Weights[Deed.Kind] or 1
		if Roll <= 0 then
			return Deed
		end
	end
	return Fresh[#Fresh]
end

-- A chat no player is around to hear: one of the two may still tell the other something.
function NpcNewsService:ChatUnheard(First: Model, Second: Model)
	local Deed = self:PickNews(First, Second)
	if Deed then
		self:Tell(First, Second, Deed)
		return
	end

	Deed = self:PickNews(Second, First)
	if Deed then
		self:Tell(Second, First, Deed)
	end
end

-- Speaker shouts or reports what the player just did, as far as it knows; Listener now knows too.
function NpcNewsService:Alert(Speaker: Model, Listener: Model, Player: Player)
	local Oldest = os.time() - AlarmSeconds
	for _, News in Known[Speaker] or {} do
		if News.Deed.UserId == Player.UserId and News.Deed.Time >= Oldest then
			Learn(Listener, News.Deed, false, Speaker)
		end
	end
end

-- What the NPC knows that happened no more than MaxAge seconds ago, newest first.
function NpcNewsService:GetNews(Npc: Model, MaxAge: number): { News }
	local Found: { News } = {}
	local Oldest = os.time() - MaxAge
	for _, News in Known[Npc] or {} do
		if News.Deed.Time >= Oldest then
			table.insert(Found, News)
		end
	end
	table.sort(Found, function(First: News, Second: News): boolean
		return First.Deed.Id > Second.Deed.Id
	end)
	return Found
end

-- How the NPC came to know of the deed a line's Values belong to.
function NpcNewsService:FindByValues(Npc: Model, Values: { [string]: string }): News?
	for _, News in Known[Npc] or {} do
		if News.Deed.Values == Values then
			return News
		end
	end
	return nil
end

-- What the NPC makes of the player from the deeds it knows of.
function NpcNewsService:GetStanding(Npc: Model, Player: Player): string
	local Ledger = PeekLedger(Npc, Player.UserId)
	return if Ledger then VillageStandingService:ToStanding(Ledger.Honor, Ledger.Infamy) else "Unknown"
end

-- Trust the NPC starts with toward the player.
function NpcNewsService:GetBias(Npc: Model, Player: Player): number
	return VillageStandingService:ToBias(self:GetStanding(Npc, Player) :: any)
end

-- The average of what the village's people make of the player: Honor, Infamy.
function NpcNewsService:GetAverage(UserId: number, Village: string): (number, number)
	local Honor, Infamy, Count = 0, 0, 0
	for _, Npc in NpcChatterService:GetMembers(Village) do
		local Ledger = PeekLedger(Npc, UserId)
		Count += 1
		if Ledger then
			Honor += Ledger.Honor
			Infamy += Ledger.Infamy
		end
	end
	if Count == 0 then
		return 0, 0
	end
	return Honor / Count, Infamy / Count
end

-- Something the player told the NPC about themselves.
function NpcNewsService:SetClaim(Npc: Model, Player: Player, Key: string, Value: string)
	local Kept = Claims[Npc] or {}
	Claims[Npc] = Kept
	local Told = Kept[Player.UserId] or {}
	Kept[Player.UserId] = Told

	local Ledger = PeekLedger(Npc, Player.UserId)
	Told[Key] = { Value = Value, Infamy = if Ledger then Ledger.Infamy else 0 }
end

function NpcNewsService:GetClaim(Npc: Model, Player: Player, Key: string): Claim?
	local Kept = Claims[Npc]
	local Told = Kept and Kept[Player.UserId]
	return if Told then Told[Key] else nil
end

-- Whether the NPC knows the player to have claimed peace (or a lord) and to have done harm since.
function NpcNewsService:IsLying(Npc: Model, Player: Player): boolean
	local Kept = Claims[Npc]
	local Told = Kept and Kept[Player.UserId]
	local Ledger = PeekLedger(Npc, Player.UserId)
	if not Told or not Ledger then
		return false
	end

	for _, Claim in Told do
		local Peaceful = Claim.Value == "Passing" or Claim.Value == "Pilgrim" or Claim.Value == "Retainer"
		if Peaceful and Ledger.Infamy >= Claim.Infamy + LieInfamy then
			return true
		end
	end
	return false
end

-- A newcomer to the village has heard what is common knowledge there: what at least half of its
-- people know, and what they make of each player.
local function Settle(Npc: Model, Village: string)
	local Counts: { [Deed]: number } = {}
	local Total = 0
	for _, Other in NpcChatterService:GetMembers(Village) do
		if Other ~= Npc then
			Total += 1
			for _, News in Known[Other] or {} do
				Counts[News.Deed] = (Counts[News.Deed] or 0) + 1
			end
		end
	end

	local Heard = Known[Npc]
	for Deed, Count in Counts do
		if Count >= Total / 2 then
			Heard[Deed.Id] = { Deed = Deed, Witnessed = false, From = nil, Time = os.clock() }
		end
	end
	for _, Player in Players:GetPlayers() do
		local Honor, Infamy = NpcNewsService:GetAverage(Player.UserId, Village)
		if Honor > 0 or Infamy > 0 then
			local Ledger = GetLedger(Npc, Player.UserId)
			Ledger.Honor, Ledger.Infamy = Honor, Infamy
		end
	end
end

local function Forget(Npc: Model)
	Known[Npc] = nil
	Ledgers[Npc] = nil
	Claims[Npc] = nil
end

-- Called by NpcChatterService for each of a village's people.
function NpcNewsService:Register(Npc: Model, Village: string)
	Known[Npc] = {}
	Settle(Npc, Village)
	Npc.Destroying:Connect(function()
		Forget(Npc)
	end)
end

function NpcNewsService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function NpcNewsService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		for _, Kept in Ledgers do
			Kept[Player.UserId] = nil
		end
		for _, Kept in Claims do
			Kept[Player.UserId] = nil
		end
	end)
end

return NpcNewsService
