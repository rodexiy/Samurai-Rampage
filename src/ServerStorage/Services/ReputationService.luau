local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local ReputationService = Knit.CreateService({
	Name = "ReputationService",
	Client = {
		Changed = Knit.CreateSignal(),
	},
})

local NEUTRAL_REPUTATION = 50

local Changes = {
	QuestCompleted = 5,
	FavorCompleted = 3,
	FairDuel = 5,
	UnchallengedRoninAttack = -5,
	KilledFleeingNpc = -10,
	KilledRoninAfterDuel = -15,
}

type Action = keyof<typeof(Changes)>

local DataService
local ExecutionService

function ReputationService:LoadPlayer(Player: Player)
	local Data = DataService:GetData(Player)
	if not Data then
		return
	end

	Data.Reputation = math.clamp(Data.Reputation, 0, 100)
	Player:SetAttribute("Reputation", Data.Reputation)
end

function ReputationService:GetReputation(Player: Player): number
	local Data = DataService:GetData(Player)
	return if Data then Data.Reputation else NEUTRAL_REPUTATION
end

function ReputationService:RecordAction(Player: Player, Action: Action)
	local Data = DataService:GetData(Player)
	if not Data then
		return
	end

	local Previous = Data.Reputation
	local Current = math.clamp(Previous + Changes[Action], 0, 100)
	if Current == Previous then
		return
	end

	Data.Reputation = Current
	Player:SetAttribute("Reputation", Current)
	self.Client.Changed:Fire(Player, Current - Previous)
end

function ReputationService.KnitInit()
	DataService = Knit.GetService("DataService")
	ExecutionService = Knit.GetService("ExecutionService")
end

function ReputationService.KnitStart()
	ExecutionService.Executed.Event:Connect(function(Attacker: Model, Victim: Model)
		local Player = Players:GetPlayerFromCharacter(Attacker)
		if not Player then
			return
		end

		if Victim:GetAttribute("RoninAfterDuel") then
			ReputationService:RecordAction(Player, "KilledRoninAfterDuel")
		elseif Victim:GetAttribute("NpcFleeing") or Victim:GetAttribute("NpcRetreating")
			or Victim:GetAttribute("FirstMissionFleeing") then
			ReputationService:RecordAction(Player, "KilledFleeingNpc")
		end
	end)
end

return ReputationService
