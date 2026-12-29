local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local EgoConfig = require(ReplicatedStorage.Shared.EgoConfig)

-- How village NPCs take a player's ego flaring up (EgoService) during a talk, a case or nearby. The
-- gap between the player's power level and the NPC's ("Level", NpcChatterService) decides it:
-- villagers are always cowed, each after its nature; a guard may be terrified, shaken, impressed or
-- not moved at all.
local NpcIntimidationService = Knit.CreateService({
	Name = "NpcIntimidationService",
	Client = {},
})

export type Tier = "Terrified" | "Shaken" | "Impressed" | "Unmoved"

-- How far the ego reaches a talking or case NPC, and how far bystanders notice it.
local TalkRadius = 50
local BystanderRadius = 25
local MaxBystanders = 3
-- Power ratio (as EgoConfig.GetPressure: (level + 6) / (level + 6)) a guard needs to be shaken or
-- impressed, and the ratio and level gap that terrify it.
local TerrifiedRatio = 2
local TerrifiedGap = 15
local ShakenRatio = 1.45
local ImpressedRatio = 0.95
local Tiers: { Tier } = { "Unmoved", "Impressed", "Shaken", "Terrified" }
-- Seconds between two reactions of the same NPC to the same player's ego.
local ReactCooldown = 20
local ReplyDelay = 0.6

local VillagerLines: { [string]: string } = {
	Coward = "VillagerEgoCower",
	Timid = "VillagerEgoFreeze",
	Meek = "VillagerEgoBow",
	Gossip = "VillagerEgoGossip",
	Stoic = "VillagerEgoStoic",
	Proud = "VillagerEgoProud",
	Brave = "VillagerEgoBrave",
}
-- Natures that run from the ego rather than walking off.
local Runners: { [string]: boolean } = { Coward = true, Gossip = true, Timid = true }
-- Seconds a frozen (timid) villager stands there before it can move.
local FreezeSeconds = 2.5

local Reacted: { [Model]: { [Player]: number } } = {}

local EgoService
local LayerService
local NpcChatterService
local NpcJusticeService
local NpcMemoryService
local NpcRoninService
local NpcSocialService
local NpcSpeechService
local NpcTemperService
local YagyuTrainingService

local function IsAlive(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and not Npc:GetAttribute("Died") and not Npc:GetAttribute("Downed")
end

local function Distance(Npc: Model, Character: Model): number
	return (Npc:GetPivot().Position - Character:GetPivot().Position).Magnitude
end

local function GetRatio(PlayerLevel: number, NpcLevel: number): number
	return (PlayerLevel + 6) / (NpcLevel + 6)
end

-- Brave guards are harder to scare: one tier less.
function NpcIntimidationService:GetTier(Guard: Model, PlayerLevel: number): Tier
	local GuardLevel = EgoService:GetLevel(Guard)
	local Ratio = GetRatio(PlayerLevel, GuardLevel)
	local Index = if Ratio >= TerrifiedRatio and PlayerLevel - GuardLevel >= TerrifiedGap then 4
		elseif Ratio >= ShakenRatio then 3
		elseif Ratio >= ImpressedRatio then 2
		else 1
	if NpcTemperService:GetNature(Guard) == "Brave" then
		Index = math.max(1, Index - 1)
	end
	return Tiers[Index]
end

local function CanReact(Npc: Model, Player: Player): boolean
	local Times = Reacted[Npc]
	if not Times then
		Times = {}
		Reacted[Npc] = Times
		Npc.Destroying:Connect(function()
			Reacted[Npc] = nil
		end)
	end

	local Now = os.clock()
	if Now - (Times[Player] or -math.huge) < ReactCooldown then
		return false
	end
	Times[Player] = Now
	return true
end

local function CanYagyuReact(Yagyu: Model, Player: Player, Character: Model): boolean
	return Player.Character == Character and IsAlive(Character) and IsAlive(Yagyu)
		and Yagyu:GetAttribute("RoutineActivity") ~= "Sleeping"
		and Distance(Yagyu, Character) <= EgoConfig.Radius and LayerService:CanInteract(Player, Yagyu)
end

local function ReactYagyu(Player: Player, Character: Model): Model?
	local NPCs = workspace:FindFirstChild("NPCs")
	local Yagyu = YagyuTrainingService:GetOpponent(Player) or (NPCs and NPCs:FindFirstChild("Yagyu"))
	if not Yagyu or not Yagyu:IsA("Model") or not CanYagyuReact(Yagyu, Player, Character) then
		return nil
	end
	if CanReact(Yagyu, Player) then
		task.delay(ReplyDelay, function()
			if CanYagyuReact(Yagyu, Player, Character) then
				NpcSpeechService:Say(Yagyu, "You have a strong presence, but you still have a long way to go.", EgoConfig.Radius, true, "Calm")
			end
		end)
	end
	return Yagyu
end

-- A villager is always cowed: it drops its grudge, and runs or walks off after its nature.
local function CowVillager(Npc: Model, Player: Player, Talking: boolean)
	local Nature = NpcTemperService:GetNature(Npc) or "Meek"
	NpcTemperService:Soothe(Npc, Player, 500)
	NpcTemperService:AddMood(Npc, Player, -15)
	NpcMemoryService:AddTrust(Npc, Player, -3)
	if Talking then
		NpcSocialService:EndTalk(Player)
	end

	NpcSpeechService:SayLine(Npc, VillagerLines[Nature] or "VillagerEgoCower")
	if Nature == "Timid" then
		task.wait(FreezeSeconds)
	else
		task.wait(1)
	end
	NpcTemperService:Retreat(Npc, Player, nil, Runners[Nature] == true)
end

-- A guard reacts by tier: terrified or shaken, it backs down from the player and drops the case;
-- impressed, it says so and carries on; unmoved, it mocks or dares the player, after its nature.
local function ReactGuard(Guard: Model, Player: Player, PlayerLevel: number, Talking: boolean)
	local Tier = NpcIntimidationService:GetTier(Guard, PlayerLevel)
	local Nature = NpcTemperService:GetNature(Guard)
	if Tier == "Terrified" or Tier == "Shaken" then
		NpcTemperService:Soothe(Guard, Player, 500)
		NpcMemoryService:AddTrust(Guard, Player, if Tier == "Terrified" then -8 else -3)
		if Talking then
			NpcSocialService:EndTalk(Player)
		end
		NpcJusticeService:Yield(Guard, Player)
		NpcSpeechService:SayLine(Guard, "GuardEgo" .. Tier)
		if Tier == "Terrified" then
			task.wait(1.2)
			NpcTemperService:Retreat(Guard, Player, nil, true)
		end
	elseif Tier == "Impressed" then
		NpcMemoryService:AddTrust(Guard, Player, 2)
		NpcSpeechService:SayLine(Guard, "GuardEgoImpressed")
	elseif Nature == "Brave" then
		NpcSpeechService:SayLine(Guard, "GuardEgoChallenge")
		NpcTemperService:Dare(Guard, Player)
		NpcTemperService:Provoke(Guard, Player, 20, "Threaten")
	elseif Nature == "Proud" then
		NpcSpeechService:SayLine(Guard, "GuardEgoMock")
		NpcTemperService:Provoke(Guard, Player, 30, "Threaten")
	else
		NpcSpeechService:SayLine(Guard, "GuardEgoUnmoved")
		NpcTemperService:Provoke(Guard, Player, 10, "Threaten")
	end
end

-- A ronin backs down from nobody: it respects a stronger spirit, and may answer a weaker one with a duel.
local function ReactRonin(Ronin: Model, Player: Player, PlayerLevel: number, Talking: boolean)
	if NpcIntimidationService:GetTier(Ronin, PlayerLevel) ~= "Unmoved" then
		NpcMemoryService:AddTrust(Ronin, Player, 2)
		NpcSpeechService:SayLine(Ronin, "RoninEgoImpressed")
	elseif NpcTemperService:GetNature(Ronin) == "Stoic" then
		NpcSpeechService:SayLine(Ronin, "RoninEgoUnmoved")
	else
		if Talking then
			NpcSocialService:EndTalk(Player)
		end
		NpcRoninService:Challenge(Ronin, Player, "RoninChallenge", false)
	end
end

local function React(Npc: Model, Player: Player, PlayerLevel: number, Talking: boolean)
	if not CanReact(Npc, Player) then
		return
	end

	task.wait(ReplyDelay)
	if not IsAlive(Npc) then
		return
	end
	local Role = NpcChatterService:GetRole(Npc)
	if Role == "Guard" then
		ReactGuard(Npc, Player, PlayerLevel, Talking)
	elseif Role == "Ronin" then
		ReactRonin(Npc, Player, PlayerLevel, Talking)
	else
		CowVillager(Npc, Player, Talking)
	end
end

-- Villagers standing near (not the ones the player deals with) shrink back; the faint-hearted run.
local function ReactBystanders(Player: Player, Character: Model, Skip: { [Model]: boolean })
	local Count = 0
	for _, Npc in NpcChatterService:GetMembers(nil, "Villager") do
		if Count >= MaxBystanders then
			break
		end
		if Skip[Npc] or not IsAlive(Npc) or Npc:GetAttribute("InCombat") or NpcTemperService:IsActing(Npc)
			or NpcChatterService:IsEngaged(Npc) or Distance(Npc, Character) > BystanderRadius
			or not CanReact(Npc, Player) then
			continue
		end

		Count += 1
		local Nature = NpcTemperService:GetNature(Npc)
		if Runners[Nature or ""] then
			task.spawn(function()
				NpcTemperService:Retreat(Npc, Player, "VillagerEgoAwe", true)
			end)
		else
			NpcSpeechService:SayLine(Npc, "VillagerEgoAwe")
		end
	end
end

local function OnEgo(Player: Player, Character: Model)
	local PlayerLevel = EgoService:GetPresence(Character)
	local Skip: { [Model]: boolean } = {}
	local Yagyu = ReactYagyu(Player, Character)
	if Yagyu then
		Skip[Yagyu] = true
	end

	local Npc, Companion = NpcSocialService:GetTalk(Player)
	for _, Talker in { Npc, Companion } do
		if Talker and not Skip[Talker] and NpcChatterService:GetRole(Talker) and Distance(Talker, Character) <= TalkRadius then
			Skip[Talker] = true
			task.spawn(React, Talker, Player, PlayerLevel, Talker == Npc)
		end
	end

	local Guard = NpcJusticeService:GetCaseGuard(Player)
	if Guard and not Skip[Guard] and Distance(Guard, Character) <= TalkRadius then
		Skip[Guard] = true
		task.spawn(React, Guard, Player, PlayerLevel, false)
	end

	-- Whoever still has its eyes on the player (a talk that just ended, a lingering look) reacts too.
	for _, Other in NpcChatterService:GetMembers() do
		if not Skip[Other] and NpcChatterService:GetFocus(Other) == Character
			and Distance(Other, Character) <= TalkRadius then
			Skip[Other] = true
			task.spawn(React, Other, Player, PlayerLevel, false)
		end
	end

	ReactBystanders(Player, Character, Skip)
end

function NpcIntimidationService.KnitInit()
	EgoService = Knit.GetService("EgoService")
	LayerService = Knit.GetService("LayerService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcJusticeService = Knit.GetService("NpcJusticeService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcRoninService = Knit.GetService("NpcRoninService")
	NpcSocialService = Knit.GetService("NpcSocialService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	YagyuTrainingService = Knit.GetService("YagyuTrainingService")
end

function NpcIntimidationService.KnitStart()
	EgoService:OnActivated(OnEgo)

	Players.PlayerRemoving:Connect(function(Player: Player)
		for _, Times in Reacted do
			Times[Player] = nil
		end
	end)
end

return NpcIntimidationService
