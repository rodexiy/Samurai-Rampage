local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Facts = require(ServerStorage.Services.Services.NpcSocialService.Facts)

-- The fixed facts of each village NPC's life (NpcSocialService/Facts): its household, what worries
-- it, its secret and what it thinks of the village's people. They are rolled once, the first time
-- they are needed, and kept for as long as the NPC lives, so it never contradicts itself. What it
-- says about its work is not fixed: it changes with the season and the day.
local NpcFactService = Knit.CreateService({
	Name = "NpcFactService",
	Client = {},
})

type Fact = Facts.Fact

type Rolled = {
	Family: Fact?,
	Worry: Fact?,
	Secret: Fact?,
	Opinions: { [string]: Fact },
}

local Rolls: { [Model]: Rolled } = {}
local Picker = Random.new()

local NpcChatterService
local NpcMemoryService
local NpcSpeechService
local NpcTemperService

local function Allows(List: { string }?, Value: string?): boolean
	return List == nil or (Value ~= nil and table.find(List, Value) ~= nil)
end

local function HasTags(Family: Fact?, Needs: { string }?): boolean
	if not Needs then
		return true
	end

	local Tags = Family and Family.Tags
	if not Tags then
		return false
	end
	for _, Tag in Needs do
		if not table.find(Tags, Tag) then
			return false
		end
	end
	return true
end

-- The facts of the pool that fit the NPC (and its household, for those that depend on it).
local function Fitting(Npc: Model, Pool: { Fact }, Family: Fact?): { Fact }
	local Role = NpcChatterService:GetRole(Npc)
	local Job = NpcChatterService:GetJob(Npc)
	local Nature = NpcTemperService:GetNature(Npc)
	local Gender = NpcChatterService:GetGender(Npc)
	local Found: { Fact } = {}
	for _, Fact in Pool do
		local FitsGender = Fact.Gender == nil or Fact.Gender == Gender
		if FitsGender and Allows(Fact.Role, Role) and Allows(Fact.Job, Job) and Allows(Fact.Nature, Nature) and HasTags(Family, Fact.Needs) then
			table.insert(Found, Fact)
		end
	end
	return Found
end

local function PickFrom(List: { Fact }): Fact?
	return if #List > 0 then List[Picker:NextInteger(1, #List)] else nil
end

local function Roll(Npc: Model): Rolled
	local Existing = Rolls[Npc]
	if Existing then
		return Existing
	end

	local Family = PickFrom(Fitting(Npc, Facts.Family, nil))
	local Created: Rolled = {
		Family = Family,
		Worry = PickFrom(Fitting(Npc, Facts.Worry, Family)),
		Secret = PickFrom(Fitting(Npc, Facts.Secret, Family)),
		Opinions = {},
	}
	for Topic, Pool in Facts.Opinions do
		Created.Opinions[Topic] = PickFrom(Fitting(Npc, Pool, Family))
	end

	Rolls[Npc] = Created
	Npc.Destroying:Connect(function()
		Rolls[Npc] = nil
	end)
	return Created
end

-- The NPC's household, worry or secret ("Family", "Worry", "Secret").
function NpcFactService:GetFact(Npc: Model, Category: string): Fact?
	return (Roll(Npc) :: any)[Category]
end

-- What the NPC thinks of one of the village's people or groups (a key of Facts.Opinions).
function NpcFactService:GetOpinion(Npc: Model, Topic: string): Fact?
	return Roll(Npc).Opinions[Topic]
end

-- Something about the NPC's work today, preferring what it hasn't told the player lately.
function NpcFactService:PickWork(Npc: Model, Player: Player): Fact?
	local Season = NpcSpeechService:GetContext().Season
	local Fresh: { Fact } = {}
	local Seasonal: { Fact } = {}
	for _, Fact in Fitting(Npc, Facts.Work, nil) do
		if Allows(Fact.Season, Season) then
			table.insert(Seasonal, Fact)
			if not NpcMemoryService:SaidRecently(Npc, Player, Fact.Lines[1]) then
				table.insert(Fresh, Fact)
			end
		end
	end

	return PickFrom(if #Fresh > 0 then Fresh else Seasonal)
end

function NpcFactService.KnitInit()
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
end

return NpcFactService
