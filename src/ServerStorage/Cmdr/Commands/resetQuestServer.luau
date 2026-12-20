local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

return function(Context: { Executor: Player }, QuestName: string, TargetPlayers: { Player }?): string
	local QuestService = Knit.GetService("QuestService")
	local Targets = if TargetPlayers and #TargetPlayers > 0 then TargetPlayers else { Context.Executor }
	local Results = {}

	for _, Player in Targets do
		local Success, Result = QuestService:ResetQuest(Player, QuestName)
		if Success then
			table.insert(Results, string.format("Reset %s for %s.", Result or QuestName, Player.Name))
		else
			table.insert(Results, string.format("%s: %s", Player.Name, Result or "Unable to reset the quest."))
		end
	end

	return table.concat(Results, "\n")
end
