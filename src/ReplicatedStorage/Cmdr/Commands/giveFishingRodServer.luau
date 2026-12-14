local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)

return function(Context: { Executor: Player }): string
	local Player = Context.Executor
	local ToolService = Knit.GetService("ToolService")
	local InventoryService = Knit.GetService("InventoryService")

	if ToolService:GetToolFromPlayer(Player, FishingConfig.ToolName) then
		return "You already have a fishing rod."
	end

	local Index = InventoryService:GetAvailableHotbarIndex(Player)
	if Index == nil then
		return "Your hotbar is full."
	end

	ToolService:GiveToolToPlayer(Player, FishingConfig.ToolName, Index, true)

	return if ToolService:GetToolFromPlayer(Player, FishingConfig.ToolName)
		then `Fishing rod added to slot {Index}.`
		else "Could not give the fishing rod."
end
