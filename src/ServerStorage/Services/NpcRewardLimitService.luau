local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- How much a player can earn by helping village NPCs in a while. Past that many favors in the window,
-- nobody asks them for anything (NpcSocialService), and stepping into what goes on in the village
-- (VillageEventService) pays nothing, until the oldest of those favors is long enough ago.
local NpcRewardLimitService = Knit.CreateService({
	Name = "NpcRewardLimitService",
	Client = {},
})

local MaxFavors = 4
local WindowSeconds = 10 * 60

-- When each player did their latest favors, by UserId, so that rejoining doesn't start over.
local Done: { [number]: { number } } = {}

local function GetRecent(Player: Player): { number }
	local Recent: { number } = {}
	for _, Time in Done[Player.UserId] or {} do
		if os.clock() - Time < WindowSeconds then
			table.insert(Recent, Time)
		end
	end

	Done[Player.UserId] = if #Recent > 0 then Recent else nil
	return Recent
end

-- The player did a favor for a village NPC.
function NpcRewardLimitService:AddFavor(Player: Player)
	local Recent = GetRecent(Player)
	table.insert(Recent, os.clock())
	Done[Player.UserId] = Recent
end

function NpcRewardLimitService:IsReached(Player: Player): boolean
	return #GetRecent(Player) >= MaxFavors
end

return NpcRewardLimitService
