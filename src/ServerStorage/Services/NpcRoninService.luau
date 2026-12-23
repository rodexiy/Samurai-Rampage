local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- The ronin living in a village settle their quarrels themselves, sword in hand. Pushed too far
-- (NpcTemperService), a ronin walks up to the player and tells them to draw; kicked, threatened or
-- pushed again, it attacks right away. Drawing starts the fight (NpcTemperService, CrimeService:Challenge)
-- and an apology in the meantime ends the matter. A player who does neither is called a coward, or
-- attacked anyway if the ronin is the kind. The player may also ask for a duel in conversation. The fight
-- is between the two of them, no crime, and ends when one goes down (NpcDuelService).
local NpcRoninService = Knit.CreateService({
	Name = "NpcRoninService",
	Client = {},
})

type Challenge = { Player: Player, Angry: boolean }

local ChallengeReach = 7
local AnswerSeconds = 18
local LeaveRadius = 30
-- Someone already holding a blade gets this long to hear the challenge.
local ReadySeconds = 1.2
-- How likely each nature attacks at once instead of asking for a duel, and attacks someone who won't draw.
local RushChance: { [string]: number } = { Brave = 0.4, Proud = 0.2, Stoic = 0 }
local ForceChance: { [string]: number } = { Brave = 0.8, Proud = 0.5, Stoic = 0.15 }

local Challenges: { [Model]: Challenge } = {}
local Rolls = Random.new()

local CrimeService
local NpcChatterService
local NpcJusticeService
local NpcMemoryService
local NpcSpeechService
local NpcTemperService

local function CanFight(Character: Model?): boolean
	return Character ~= nil and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
		and not Character:GetAttribute("Downed")
end

local function Rolled(Chances: { [string]: number }, Npc: Model): boolean
	return Rolls:NextNumber() < (Chances[NpcTemperService:GetNature(Npc) or ""] or 0)
end

-- The time to draw is up: forgiven or out of reach the player is let be, otherwise it is up to the ronin.
local function OnTimeUp(Npc: Model, Challenge: Challenge)
	if Challenges[Npc] ~= Challenge then
		return
	end
	Challenges[Npc] = nil

	local Player = Challenge.Player
	local Character = Player.Character
	local Pending = NpcTemperService:IsDared(Npc, Player)
	NpcTemperService:ClearDare(Npc, Player)
	if Pending and Character and CanFight(Character) then
		local Near = (Character:GetPivot().Position - Npc:GetPivot().Position).Magnitude <= LeaveRadius
		if Near and Challenge.Angry and Rolled(ForceChance, Npc) then
			NpcRoninService:Attack(Npc, Player)
			return
		end
		NpcSpeechService:SayLine(Npc, "RoninCoward")
	end

	NpcChatterService:Disengage(Npc)
end

-- Goes for the player at once. Line is the NpcSpeechService category it shouts.
function NpcRoninService:Attack(Npc: Model, Player: Player, Line: string?)
	local Character = Player.Character
	NpcChatterService:Leave(Npc)
	if not Character or not CanFight(Character) or not CanFight(Npc) then
		return
	end

	NpcTemperService:ClearDare(Npc, Player)
	NpcSpeechService:SayLine(Npc, Line or "RoninAttacks")
	CrimeService:Challenge(Npc, Character)
end

-- Walks up to the player, says Line and waits for them to draw. Angry: it may attack if they don't.
function NpcRoninService:Challenge(Npc: Model, Player: Player, Line: string?, Angry: boolean)
	local Character = Player.Character
	if not Character or not CanFight(Character) or NpcMemoryService:HasFlag(Npc, Player, "Dueled")
		or not NpcChatterService:Engage(Npc, Character) then
		return
	end

	local Challenge: Challenge = { Player = Player, Angry = Angry }
	Challenges[Npc] = Challenge
	local function IsWaiting(): boolean
		return Challenges[Npc] == Challenge
	end

	local Reached = NpcJusticeService:WalkUp(Npc, Character, ChallengeReach, IsWaiting)
	if not IsWaiting() then
		return
	elseif not Reached or NpcMemoryService:HasFlag(Npc, Player, "Dueled") then
		Challenges[Npc] = nil
		NpcChatterService:Disengage(Npc)
		return
	end

	NpcChatterService:SetFocus(Npc, Character)
	if Line then
		NpcSpeechService:SayLine(Npc, Line)
	end
	NpcTemperService:Dare(Npc, Player)
	if Character:GetAttribute("WeaponEquipped") then
		task.wait(ReadySeconds)
		if IsWaiting() then
			NpcRoninService:Attack(Npc, Player, "RoninDrawn")
		end
		return
	end
	task.delay(AnswerSeconds, OnTimeUp, Npc, Challenge)
end

-- The ronin has had enough of the player, over Reason (NpcTemperService.Reason).
function NpcRoninService:Settle(Npc: Model, Player: Player, Reason: string?)
	local Provoked = Reason == "Kick" or Reason == "Threaten" or NpcTemperService:IsDared(Npc, Player)
	if Provoked or Rolled(RushChance, Npc) then
		NpcRoninService:Attack(Npc, Player)
	else
		NpcRoninService:Challenge(Npc, Player, "RoninChallenge", true)
	end
end

function NpcRoninService.KnitInit()
	CrimeService = Knit.GetService("CrimeService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
end

function NpcRoninService.KnitStart()
	-- The fight started, or something else took the ronin away.
	NpcChatterService:OnLeave(function(Npc: Model)
		Challenges[Npc] = nil
	end)
end

return NpcRoninService
