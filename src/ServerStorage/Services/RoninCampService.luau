local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Cast = require(ServerStorage.Services.Services.VillageEventService.Cast)

-- A ronin camping by a village and living off its people, whom a player was asked to drive off
-- (NpcFavorService). It is a ronin of the village like any other (the Guard runner, NpcRoninService),
-- except that it stays at its camp and is an outlaw: fighting it is no crime. The player can reason with
-- it (NpcSocialService/Scenes/Camp): coin, honor, a word about the guards or a threat, which work or not
-- by its nature, and each it turns down wears its patience. Struck, or faced with a drawn blade for long,
-- it fights. Beaten or talked into it, it walks away from the village for good.
local RoninCampService = Knit.CreateService({
	Name = "RoninCampService",
	Client = {},
})

export type Plea = "Pay" | "Honor" | "Guards" | "Threaten"
-- What it makes of a plea: "Enough" when it has heard too many.
export type Answer = "Agrees" | "Refuses" | "Enough"
-- "Left" on the player's word, "Beaten" by the player, "Taken" down by someone else, or "Gone".
export type Outcome = "Left" | "Beaten" | "Taken" | "Gone"

type Camp = {
	Npc: Model,
	-- The one sent to deal with it.
	Player: Player,
	OnSettled: (Outcome) -> (),
	Settled: boolean,
	Leaving: boolean,
	Struck: boolean,
	Refusals: number,
	-- Those it fought and will let live once they fall.
	Opponents: { [Model]: boolean },
	-- When it last had a word for the player walking up, and told them to put their blade away.
	Noticed: number,
	Warned: number?,
}

local TickSeconds = 0.5
local NoticeRadius = 26
local NoticeCooldown = 60
local NoticeSeconds = 5
-- A blade out this close is a threat; it attacks if it is still out this long after the warning.
local BladeRadius = 20
local BladeSeconds = 3.5
local LeaveSeconds = 120
local LeaveDistance = 160
-- How likely each nature gives in to each plea, and how many it hears out before it has had enough.
local PleaChance: { [string]: { [Plea]: number } } = {
	Stoic = { Pay = 0.5, Honor = 0.8, Guards = 0.5, Threaten = 0.25 },
	Proud = { Pay = 0.15, Honor = 0.6, Guards = 0.15, Threaten = 0.1 },
	Brave = { Pay = 0.75, Honor = 0.15, Guards = 0.35, Threaten = 0.05 },
}
local Patience: { [string]: number } = { Stoic = 3, Proud = 2, Brave = 2 }

local Camps: { [Model]: Camp } = {}
local Ticking = false
local Rolls = Random.new()

local CrimeService
local DamageService
local NpcChatterService
local NpcRoninService
local NpcSpeechService
local NpcTemperService
local WanderingNpcService

local function GetNature(Npc: Model): string
	local Nature = NpcTemperService:GetNature(Npc)
	return if Nature and PleaChance[Nature] then Nature else "Stoic"
end

local function Settle(Camp: Camp, Outcome: Outcome)
	if Camp.Settled then
		return
	end

	Camp.Settled = true
	task.spawn(Camp.OnSettled, Outcome)
end

-- Holds it for the walk away, once it is on its feet and nobody is after it.
local function TryHold(Npc: Model): boolean
	if Cast.IsHeld(Npc) then
		return true
	elseif not Cast.CanAct(Npc) or CrimeService:GetFreshestAttacker(Npc) then
		return false
	end

	Cast.StopFighting(Npc)
	return Cast.Hold(Npc)
end

-- Walks off until nobody sees it, and is gone. Struck on the way it fights, then goes on.
local function Leave(Camp: Camp, Line: string?)
	if Camp.Leaving then
		return
	end
	Camp.Leaving = true

	local Npc = Camp.Npc
	local Said = Line == nil
	local Deadline = os.clock() + LeaveSeconds
	while Cast.IsAlive(Npc) and os.clock() < Deadline do
		if TryHold(Npc) then
			if not Said then
				Said = true
				NpcSpeechService:SayLine(Npc, Line :: string)
			end
			if Cast.IsUnseen(Npc) then
				break
			end
			Cast.GoFar(Npc, LeaveDistance, false)
		end
		task.wait(1)
	end

	-- A dead one is the combat systems' to clear.
	if Cast.IsAlive(Npc) then
		Npc:Destroy()
	end
end

local function OnBeaten(Camp: Camp)
	-- Whoever struck last is known a moment after it falls.
	task.wait(0.2)
	CrimeService:Calm(Camp.Npc)
	Settle(Camp, if Camp.Struck then "Beaten" else "Taken")
	Leave(Camp, "RoninCampBeaten")
end

local function FacePlayer(Npc: Model, Character: Model, Line: string)
	if NpcChatterService:Engage(Npc, Character) then
		NpcChatterService:Disengage(Npc, NoticeSeconds)
	end
	NpcSpeechService:SayLine(Npc, Line)
end

-- A blade out by its camp: it says so once, and takes it up if the player keeps it out.
local function WatchBlade(Camp: Camp, Character: Model, Distance: number)
	if Distance > BladeRadius then
		return
	end

	local Now = os.clock()
	if not Camp.Warned then
		Camp.Warned = Now
		FacePlayer(Camp.Npc, Character, "RoninCampBlade")
	elseif Now - Camp.Warned >= BladeSeconds then
		Camp.Warned = nil
		NpcRoninService:Attack(Camp.Npc, Camp.Player, "RoninDrawn")
	end
end

local function WatchPlayer(Camp: Camp)
	local Npc = Camp.Npc
	local Character = Camp.Player.Character
	if Camp.Leaving or not Character or not Cast.CanAct(Character) or not Cast.CanAct(Npc)
		or Npc:GetAttribute("InCombat") or CrimeService:Knows(Npc, Character) then
		return
	end

	local Distance = Cast.Distance(Npc, Character)
	if Distance > NoticeRadius or not CrimeService:CanSee(Npc, Character, NoticeRadius) then
		return
	elseif Character:GetAttribute("WeaponEquipped") then
		WatchBlade(Camp, Character, Distance)
		return
	end

	Camp.Warned = nil
	if not NpcChatterService:IsEngaged(Npc) and os.clock() - Camp.Noticed >= NoticeCooldown then
		Camp.Noticed = os.clock()
		FacePlayer(Npc, Character, "RoninCampNotice" .. GetNature(Npc))
	end
end

local function Tick()
	if next(Camps) == nil then
		Ticking = false
		return
	end

	for _, Camp in Camps do
		WatchPlayer(Camp)
	end
	task.delay(TickSeconds, Tick)
end

local function Track(Camp: Camp)
	local Npc = Camp.Npc
	Camps[Npc] = Camp

	Npc:GetAttributeChangedSignal("Downed"):Connect(function()
		if Npc:GetAttribute("Downed") then
			OnBeaten(Camp)
		end
	end)
	Npc:GetAttributeChangedSignal("Died"):Connect(function()
		if Npc:GetAttribute("Died") then
			OnBeaten(Camp)
		end
	end)
	Npc.Destroying:Connect(function()
		Camps[Npc] = nil
		Settle(Camp, "Gone")
	end)

	if not Ticking then
		Ticking = true
		task.delay(TickSeconds, Tick)
	end
end

-- Puts a ronin camping at Frame, by the village, for Player to deal with. OnSettled hears once how it
-- ended. Nil when the village has no ronin.
function RoninCampService:Spawn(Village: string, Frame: CFrame, Player: Player, OnSettled: (Outcome) -> ()): Model?
	local Npc = WanderingNpcService:SpawnCamper(Village, Frame)
	if not Npc then
		return nil
	end

	Track({
		Npc = Npc,
		Player = Player,
		OnSettled = OnSettled,
		Settled = false,
		Leaving = false,
		Struck = false,
		Refusals = 0,
		Opponents = {},
		Noticed = -math.huge,
		Warned = nil,
	})
	return Npc
end

function RoninCampService:Count(): number
	local Count = 0
	for _ in Camps do
		Count += 1
	end
	return Count
end

-- Whether the player has yet to settle matters with this ronin.
function RoninCampService:IsWaitingFor(Npc: Model, Player: Player): boolean
	local Camp = Camps[Npc]
	return Camp ~= nil and Camp.Player == Player and not Camp.Settled and not Camp.Leaving
end

-- How it takes the player's plea. A threat that doesn't work is always one word too many.
function RoninCampService:Plead(Npc: Model, Plea: Plea): Answer
	local Camp = Camps[Npc]
	if not Camp then
		return "Refuses"
	end

	local Nature = GetNature(Npc)
	if Rolls:NextNumber() < (PleaChance[Nature][Plea] or 0) then
		return "Agrees"
	end

	Camp.Refusals += 1
	return if Plea == "Threaten" or Camp.Refusals >= Patience[Nature] then "Enough" else "Refuses"
end

-- It gave the player its word: it goes, and that settles it.
function RoninCampService:GiveWay(Npc: Model)
	local Camp = Camps[Npc]
	if Camp then
		Settle(Camp, "Left")
		Leave(Camp)
	end
end

-- Nobody has business with it any more: it moves on.
function RoninCampService:SendOff(Npc: Model)
	local Camp = Camps[Npc]
	if Camp then
		Camp.Settled = true
		task.spawn(Leave, Camp)
	end
end

-- It lets a player it beat live.
local function OnChallenge(Npc: Model, Opponent: Model)
	local Camp = Camps[Npc]
	if not Camp or Camp.Opponents[Opponent] or not Players:GetPlayerFromCharacter(Opponent) then
		return
	end

	Camp.Opponents[Opponent] = true
	Opponent:GetAttributeChangedSignal("Downed"):Connect(function()
		if Opponent:GetAttribute("Downed") and Cast.CanAct(Npc) and CrimeService:Knows(Npc, Opponent) then
			CrimeService:Forget(Npc, Opponent)
			NpcSpeechService:SayLine(Npc, "RoninDuelWon")
		end
	end)
end

function RoninCampService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	DamageService = Knit.GetService("DamageService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcRoninService = Knit.GetService("NpcRoninService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	WanderingNpcService = Knit.GetService("WanderingNpcService")
end

function RoninCampService.KnitStart()
	CrimeService:OnChallenge(OnChallenge)
	DamageService:ObserveDamage(function(Victim: Model, Attacker: Model?)
		local Camp = Camps[Victim]
		if Camp and Attacker and Attacker == Camp.Player.Character then
			Camp.Struck = true
		end
	end)
end

return RoninCampService
