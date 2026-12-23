local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)

-- A ronin of the village fights its duels alone (NpcRoninService); the rest is about guards.
-- A fight between a village guard and a player over a quarrel (CrimeService:Challenge) draws the
-- other guards around. The first to come over offers to help; the guard fighting may take it, and
-- then they fight together, or tell it to stay back. Those who stay back watch from a few steps away
-- and follow the fight around. It ends when one of the two goes down:
--   the player  The guard lets them be: the lesson is learnt, nobody gets killed over a quarrel.
--   the guard   A watcher calls it over and stands by the one on the ground. Mocking it earns the
--               player a kick ("enough, it's over"); coming at it sword in hand, a kick and a drawn
--               blade between them. Finishing it off anyway is murder (CrimeService), and every
--               guard who sees it goes after the player.
local NpcDuelService = Knit.CreateService({
	Name = "NpcDuelService",
	Client = {},
})

type Watcher = {
	Npc: Model,
	Walking: boolean,
}

type Duel = {
	Fighter: Model,
	-- "Guard" or "Ronin".
	Role: string,
	Player: Player,
	Character: Model,
	Watchers: { [Model]: Watcher },
	-- Guards who joined the fight when the fighter took their help.
	Helpers: { Model },
	HelpOffered: boolean,
	-- The fighter went down to the player.
	Won: boolean,
	Protector: Model?,
	Armed: boolean,
	Scolded: boolean,
	Busy: boolean,
	Ended: boolean,
	Connections: { RBXScriptConnection },
}

local TickSeconds = 0.5
local WatchRadius = 50
local MaxWatchers = 3
-- How far past the fighters a watcher stands, so stray blows never reach it.
local WatchDistance = NumberRange.new(12, 22)
local OfferDistance = 32
local GuardOffset = 3.5
local ThreatDistance = 9
local KickReach = 3.5
local ReleaseLinger = 3
-- Trust a ronin gains in the player after a duel.
local WonRespect = 15
local LostRespect = 8
local KickRecover = KickConfig.HitDelay + KickConfig.Duration + 0.4

local Duels: { [Model]: Duel } = {}
-- Which duel each watcher is watching.
local Watching: { [Model]: Duel } = {}
local Rolls = Random.new()

local CrimeService
local NpcChatterService
local NpcJusticeService
local NpcMemoryService
local NpcPathService
local NpcSpeechService
local NpcTemperService
local PostureService
local ValuesService
local WeaponService
local VillageStandingService

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function IsAlive(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function Distance(First: Model, Second: Model): number
	return Flat(First:GetPivot().Position - Second:GetPivot().Position).Magnitude
end

local function IsHelper(Npc: Model): boolean
	for _, Duel in Duels do
		if table.find(Duel.Helpers, Npc) then
			return true
		end
	end
	return false
end

local function Holster(Npc: Model)
	if Npc:GetAttribute("WeaponEquipped") and IsAlive(Npc) then
		WeaponService:Equip(Npc, false, 1.5)
	end
end

-- KeepWeapon: the watcher is off to fight (an alarm took it), so it keeps its sword out.
local function Release(Duel: Duel, Npc: Model, Linger: number?, KeepWeapon: boolean?)
	if not Duel.Watchers[Npc] then
		return
	end

	Duel.Watchers[Npc] = nil
	Watching[Npc] = nil
	if Duel.Protector == Npc then
		Duel.Protector = nil
	end
	NpcPathService:Cancel(Npc)
	NpcTemperService:SetActing(Npc, false)
	NpcChatterService:Disengage(Npc, Linger)
	if not KeepWeapon then
		Holster(Npc)
	end
end

local function EndDuel(Duel: Duel)
	if Duel.Ended then
		return
	end

	Duel.Ended = true
	if Duels[Duel.Fighter] == Duel then
		Duels[Duel.Fighter] = nil
	end
	for _, Connection in Duel.Connections do
		Connection:Disconnect()
	end
	for Npc in Duel.Watchers do
		Release(Duel, Npc, ReleaseLinger)
	end
	if Duel.Role == "Ronin" and IsAlive(Duel.Fighter) then
		ValuesService:RestoreCombatResources(Duel.Fighter)
	end
end

-- Everyone fighting the player stops: the guard and whoever joined it.
local function Settle(Duel: Duel)
	CrimeService:EndDuel(Duel.Fighter, Duel.Character)
	for _, Helper in Duel.Helpers do
		CrimeService:EndDuel(Helper, Duel.Character)
	end
end

local function AddWatcher(Duel: Duel, Npc: Model)
	if not NpcChatterService:Engage(Npc, Duel.Character) then
		return
	end

	NpcTemperService:SetActing(Npc, true)
	Duel.Watchers[Npc] = { Npc = Npc, Walking = false }
	Watching[Npc] = Duel
end

local function CanWatch(Duel: Duel, Npc: Model): boolean
	return Npc ~= Duel.Fighter and not Duels[Npc] and not Watching[Npc] and not table.find(Duel.Helpers, Npc)
		and IsAlive(Npc) and not Npc:GetAttribute("Downed") and not Npc:GetAttribute("InCombat")
		and not NpcChatterService:IsEngaged(Npc) and not NpcTemperService:IsActing(Npc)
		and Distance(Npc, Duel.Fighter) <= WatchRadius
		and (CrimeService:CanSee(Npc, Duel.Fighter, WatchRadius) or CrimeService:CanSee(Npc, Duel.Character, WatchRadius))
end

local function Recruit(Duel: Duel)
	local Count = 0
	for _ in Duel.Watchers do
		Count += 1
	end

	for _, Npc in NpcChatterService:GetMembers(NpcChatterService:GetVillage(Duel.Fighter), "Guard") do
		if Count >= MaxWatchers then
			return
		end
		if CanWatch(Duel, Npc) then
			AddWatcher(Duel, Npc)
			Count += 1
		end
	end
end

-- Keeps clear of the fight, wherever it goes: a ring around the middle of the fighters.
local function KeepWatching(Duel: Duel, Watcher: Watcher)
	local Npc = Watcher.Npc
	local Center = (Duel.Fighter:GetPivot().Position + Duel.Character:GetPivot().Position) / 2
	local Spread = Flat(Duel.Fighter:GetPivot().Position - Center).Magnitude
	local Away = Flat(Npc:GetPivot().Position - Center)
	local Gap = Away.Magnitude
	if Watcher.Walking or (Gap >= Spread + WatchDistance.Min and Gap <= Spread + WatchDistance.Max) then
		return
	end

	local Side = if Gap > 0.1 then Away.Unit else Vector3.xAxis
	local Goal = Center + Side * (Spread + (WatchDistance.Min + WatchDistance.Max) / 2)
	local TooClose = Gap < Spread + WatchDistance.Min * 0.5
	Watcher.Walking = true
	task.spawn(function()
		NpcPathService:WalkToPosition(Npc, Goal, function(): boolean
			return Duel.Watchers[Npc] == Watcher and not Duel.Ended
		end, TooClose)
		Watcher.Walking = false
		if Duel.Watchers[Npc] == Watcher then
			NpcChatterService:SetFocus(Npc, Duel.Character)
		end
	end)
end

-- The first watcher close enough offers to help, and the fighter answers: the worse it is doing, the
-- likelier it takes the help.
local function OfferHelp(Duel: Duel)
	if Duel.HelpOffered or Duel.Won then
		return
	end

	local Offering: Model? = nil
	for Npc in Duel.Watchers do
		if Distance(Npc, Duel.Fighter) <= OfferDistance then
			Offering = Npc
			break
		end
	end
	if not Offering then
		return
	end

	Duel.HelpOffered = true
	local Helper = Offering
	local Speakers = { Helper, Duel.Fighter }
	NpcSpeechService:SayLine(Helper, "GuardOfferHelp", nil, Speakers)
	task.spawn(function()
		NpcSpeechService:WaitTurn(Speakers)
		if Duel.Ended or Duel.Won or not Duel.Watchers[Helper] or not IsAlive(Duel.Fighter) then
			return
		end

		local Health = (Duel.Fighter:GetAttribute("Health") or 100) / math.max(Duel.Fighter:GetAttribute("MaxHealth") or 100, 1)
		if Rolls:NextNumber() < 0.15 + (1 - Health) * 0.5 then
			NpcSpeechService:SayLine(Duel.Fighter, "GuardAcceptHelp", nil, Speakers)
			Release(Duel, Helper)
			table.insert(Duel.Helpers, Helper)
			CrimeService:Challenge(Helper, Duel.Character)
		else
			NpcSpeechService:SayLine(Duel.Fighter, "GuardRefuseHelp", nil, Speakers)
			NpcSpeechService:WaitTurn(Speakers)
			if Duel.Watchers[Helper] then
				NpcSpeechService:SayLine(Helper, "GuardWatchFight", nil, Speakers)
			end
		end
	end)
end

-- The protector walks up to the player and kicks them away from the one on the ground.
local function KickAway(Duel: Duel, Protector: Model, Line: string, Draw: boolean)
	Duel.Busy = true
	local Character = Duel.Character
	NpcChatterService:SetFocus(Protector, Character)
	local Reached = NpcJusticeService:WalkUp(Protector, Character, KickReach, function(): boolean
		return not Duel.Ended and Duel.Protector == Protector
	end, true)

	if Reached and not Duel.Ended then
		NpcSpeechService:SayLine(Protector, Line)
		NpcTemperService:WarningKick(Protector)
		task.wait(KickRecover)
	end
	if Draw and not Duel.Ended and Duel.Protector == Protector then
		WeaponService:Equip(Protector, true)
	end
	Duel.Busy = false
end

-- Stands between the player and the one on the ground.
local function Protect(Duel: Duel)
	local Protector = Duel.Protector
	if not Protector or Duel.Busy then
		return
	end

	local Downed = Duel.Fighter:GetPivot().Position
	local Toward = Flat(Duel.Character:GetPivot().Position - Downed)
	local Side = if Toward.Magnitude > 0.1 then Toward.Unit else Vector3.xAxis
	local Spot = Downed + Side * GuardOffset
	local Humanoid = Protector:FindFirstChildWhichIsA("Humanoid")
	if Humanoid and Flat(Protector:GetPivot().Position - Spot).Magnitude > 1.5 then
		Humanoid:MoveTo(Spot)
	end
	NpcChatterService:SetFocus(Protector, Duel.Character)

	-- Coming at it sword in hand: that is no longer a duel.
	local Armed = Duel.Character:GetAttribute("WeaponEquipped") or Duel.Character:GetAttribute("BowEquipped")
	if Armed and not Duel.Armed and Distance(Duel.Character, Duel.Fighter) <= ThreatDistance then
		Duel.Armed = true
		task.spawn(KickAway, Duel, Protector, "GuardProtect", true)
	end
end

-- The village hears who won the duel, and honors a player who beat its guard fairly.
local function RecordOutcome(Duel: Duel, PlayerWon: boolean)
	local Guard = NpcChatterService:GetName(Duel.Fighter) or `a {string.lower(Duel.Role)}`
	local Name = VillageStandingService:GetName(Duel.Player)
	VillageStandingService:RecordAt(if PlayerWon then "DuelWon" else "DuelLost", Duel.Fighter, Duel.Player, {
		Winner = if PlayerWon then Name else Guard,
		Loser = if PlayerWon then Guard else Name,
	})
end

-- For a ronin a fair fight settles whatever the quarrel was, and earns the player its respect.
local function Reconcile(Duel: Duel, PlayerWon: boolean)
	if Duel.Role ~= "Ronin" then
		return
	end

	NpcTemperService:Forgive(Duel.Fighter, Duel.Player)
	NpcMemoryService:AddTrust(Duel.Fighter, Duel.Player, if PlayerWon then WonRespect else LostRespect)
end

local function OnFighterDowned(Duel: Duel)
	if Duel.Won or Duel.Ended then
		return
	end

	Duel.Won = true
	Settle(Duel)
	if Duel.Role == "Ronin" then
		PostureService:TryDuelClash(Duel.Fighter, Duel.Character)
	end
	RecordOutcome(Duel, true)

	local Closest: Model? = nil
	local ClosestDistance = math.huge
	for Npc in Duel.Watchers do
		local Gap = Distance(Npc, Duel.Fighter)
		if Gap < ClosestDistance then
			Closest, ClosestDistance = Npc, Gap
		end
	end
	Duel.Protector = Closest
	if Closest then
		NpcSpeechService:SayLine(Closest, "GuardItsOver")
	end
end

-- Back on its feet, the beaten guard concedes and everyone goes back to their duty.
local function OnFighterUp(Duel: Duel)
	if not Duel.Won then
		return
	end

	-- One that was mocked on the ground has nothing gracious to say (NpcJusticeService has it report).
	if IsAlive(Duel.Fighter) and not NpcJusticeService:HasGrudge(Duel.Fighter, Duel.Player) then
		NpcSpeechService:SayLine(Duel.Fighter, Duel.Role .. "Concede")
		Reconcile(Duel, true)
	end
	EndDuel(Duel)
end

local function OnPlayerDowned(Duel: Duel)
	if Duel.Won or Duel.Ended then
		return
	end

	Settle(Duel)
	if Duel.Role == "Ronin" then
		PostureService:TryDuelClash(Duel.Fighter, Duel.Character)
	end
	RecordOutcome(Duel, false)
	if IsAlive(Duel.Fighter) then
		NpcSpeechService:SayLine(Duel.Fighter, Duel.Role .. "DuelWon")
		Reconcile(Duel, false)
	end
	task.delay(3, EndDuel, Duel)
end

local function Start(Fighter: Model, Character: Model)
	local Player = Players:GetPlayerFromCharacter(Character)
	local Role = NpcChatterService:GetRole(Fighter)
	if not Player or (Role ~= "Guard" and Role ~= "Ronin") or Duels[Fighter] or IsHelper(Fighter)
		or CrimeService:IsOutlaw(Fighter) then
		return
	end

	-- A watcher that ends up fighting is no longer watching.
	local Watched = Watching[Fighter]
	if Watched then
		Release(Watched, Fighter)
	end

	local Duel: Duel = {
		Fighter = Fighter,
		Role = Role,
		Player = Player,
		Character = Character,
		Watchers = {},
		Helpers = {},
		HelpOffered = false,
		Won = false,
		Protector = nil,
		Armed = false,
		Scolded = false,
		Busy = false,
		Ended = false,
		Connections = {},
	}
	Duels[Fighter] = Duel
	if Role == "Ronin" then
		NpcMemoryService:SetFlag(Fighter, Player, "Dueled")
	end

	table.insert(Duel.Connections, Fighter:GetAttributeChangedSignal("Downed"):Connect(function()
		if Duels[Fighter] ~= Duel then
			return
		end
		if Fighter:GetAttribute("Downed") then
			OnFighterDowned(Duel)
		else
			OnFighterUp(Duel)
		end
	end))
	table.insert(Duel.Connections, Character:GetAttributeChangedSignal("Downed"):Connect(function()
		if Duels[Fighter] == Duel and Character:GetAttribute("Downed") then
			OnPlayerDowned(Duel)
		end
	end))
end

local function Update(Duel: Duel)
	local Fighter, Character = Duel.Fighter, Duel.Character
	if not IsAlive(Fighter) or not IsAlive(Character) or Duel.Player.Parent ~= Players then
		EndDuel(Duel)
		return
	end
	-- The fight is over some other way (the guard lost sight of the player, say).
	if not Duel.Won and not Fighter:GetAttribute("Downed") and not CrimeService:IsDueling(Fighter, Character) then
		EndDuel(Duel)
		return
	end

	for Npc, Watcher in Duel.Watchers do
		if not IsAlive(Npc) or Npc:GetAttribute("Downed") or not NpcChatterService:IsEngaged(Npc) then
			Release(Duel, Npc)
		elseif Npc ~= Duel.Protector then
			KeepWatching(Duel, Watcher)
		end
	end

	if Duel.Won then
		Protect(Duel)
	elseif Duel.Role == "Guard" then
		Recruit(Duel)
		OfferHelp(Duel)
	end
end

local function Tick()
	for _, Duel in Duels do
		Update(Duel)
	end
	task.delay(TickSeconds, Tick)
end

-- Mocking the beaten guard in front of its fellows: one of them puts a stop to it.
local function OnHumiliate(Npc: Model, Player: Player)
	local Duel = Duels[Npc]
	local Protector = Duel and Duel.Protector
	if not Duel or not Protector or not Duel.Won or Duel.Player ~= Player or Duel.Scolded or Duel.Busy then
		return
	end

	Duel.Scolded = true
	task.spawn(KickAway, Duel, Protector, "GuardEnough", false)
end

-- Every guard duel going on: who fights it (the guard, the player and any guards helping) and who
-- is watching it, for NpcSpectatorService.
function NpcDuelService:GetDuels(): { { Fighters: { Model }, Watchers: { Model } } }
	local Found = {}
	for _, Duel in Duels do
		if Duel.Ended or Duel.Won then
			continue
		end

		local Fighters = { Duel.Fighter, Duel.Character }
		for _, Helper in Duel.Helpers do
			table.insert(Fighters, Helper)
		end
		local Watchers = {}
		for Npc in Duel.Watchers do
			table.insert(Watchers, Npc)
		end
		table.insert(Found, { Fighters = Fighters, Watchers = Watchers })
	end
	return Found
end

function NpcDuelService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	PostureService = Knit.GetService("PostureService")
	ValuesService = Knit.GetService("ValuesService")
	WeaponService = Knit.GetService("WeaponService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

function NpcDuelService.KnitStart()
	CrimeService:OnChallenge(Start)
	NpcJusticeService:OnHumiliate(OnHumiliate)

	-- An alarm (the player struck a watcher, or killed the one on the ground) takes the watcher back:
	-- its own duty now is to go after the player.
	NpcChatterService:OnLeave(function(Npc: Model)
		local Duel = Watching[Npc]
		if Duel then
			Release(Duel, Npc, nil, true)
		end
	end)

	task.delay(TickSeconds, Tick)
end

return NpcDuelService
