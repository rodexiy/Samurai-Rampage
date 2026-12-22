local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Cast = require(ServerStorage.Services.Services.VillageEventService.Cast)

-- A villager in need of help walks up to the player and asks for it. Talking to it, the player hears
-- what it is about (one of the usual favors, see NpcSocialService) and takes it or not; ignored, the
-- villager gives up and goes on its way.
local HelpRequest = {}

local SearchRadius = 70
local HailDistance = 22
local AskReach = 6
-- How long the villager waits for the player to talk to it, and how far they may walk off meanwhile.
local WaitSeconds = 25
local LeaveRadius = 28
local BusyAttributes = { "InCombat", "Bounted", "Downed", "Died", "WeaponEquipped", "BowEquipped", "Mounted", "InCell", "InLabor" }
local TrustedStandings = { "Unknown", "Respected", "Revered" }

local NpcFavorService
local NpcJusticeService
local NpcMemoryService
local NpcSocialService
local NpcSpeechService
local NpcTemperService
local VillageStandingService
local CrimeService

-- The player has their hands free, and room for one more favor.
local function CanBeAsked(Player: Player, Village: string): boolean
	local Character = Player.Character
	if not Cast.CanAct(Character) or Player:GetAttribute("InDialog") or NpcSocialService:GetTalk(Player)
		or NpcJusticeService:GetKind(Player) or not NpcFavorService:HasRoom(Player) then
		return false
	end
	for _, Attribute in BusyAttributes do
		if (Character :: Model):GetAttribute(Attribute) then
			return false
		end
	end
	return table.find(TrustedStandings, VillageStandingService:GetStanding(Player, Village)) ~= nil
end

local function FindAsker(Village: string, Player: Player, Character: Model): Model?
	for _, Npc in Cast.FindFree(Village, "Villager", Character, SearchRadius) do
		local Attitude = NpcTemperService:GetAttitude(Npc, Player)
		if (Attitude == "Neutral" or Attitude == "Friendly") and NpcSocialService:CanAskFavor(Npc, Player)
			and CrimeService:CanSee(Npc, Character, SearchRadius) then
			return Npc
		end
	end
	return nil
end

-- Waits for the player to talk to the villager. True when they did.
local function WaitForPlayer(Npc: Model, Player: Player): boolean
	local Deadline = os.clock() + WaitSeconds
	while os.clock() < Deadline and Cast.CanAct(Npc) do
		if NpcSocialService:GetTalk(Player) == Npc then
			return true
		end

		local Character = Player.Character
		if not Character or Cast.Distance(Npc, Character) > LeaveRadius then
			return false
		end
		task.wait(0.4)
	end
	return false
end

local function Run(Npc: Model, Player: Player, Character: Model)
	if Cast.Distance(Npc, Character) <= HailDistance or Cast.WalkUp(Npc, Character, HailDistance, true) then
		NpcSpeechService:SayLine(Npc, "HelpHail")
	end
	if not Cast.WalkUp(Npc, Character, AskReach, true) or NpcSocialService:GetTalk(Player) then
		Cast.Release(Npc)
		return
	end

	-- It lingers, so the player can start the talk (see NpcChatterService:Disengage).
	Cast.Speak(Npc, "HelpAsk", nil, { Npc })
	Cast.Release(Npc, WaitSeconds)
	NpcSocialService:AskForHelp(Player, Npc, WaitSeconds)

	if not WaitForPlayer(Npc, Player) and NpcMemoryService:HasFlag(Npc, Player, "HelpRequest") then
		NpcMemoryService:ClearFlag(Npc, Player, "HelpRequest")
		NpcSpeechService:SayLine(Npc, "HelpIgnored")
		if Cast.Hold(Npc) then
			Cast.Release(Npc)
		end
	end
end

function HelpRequest.Start(Village: string, Player: Player): (() -> ())?
	local Character = Player.Character
	if not Character or not CanBeAsked(Player, Village) then
		return nil
	end

	local Npc = FindAsker(Village, Player, Character)
	if not Npc or not Cast.Hold(Npc, Character) then
		return nil
	end
	return function()
		Run(Npc, Player, Character)
	end
end

function HelpRequest.Init()
	CrimeService = Knit.GetService("CrimeService")
	NpcFavorService = Knit.GetService("NpcFavorService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcSocialService = Knit.GetService("NpcSocialService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	VillageStandingService = Knit.GetService("VillageStandingService")
end

return HelpRequest
