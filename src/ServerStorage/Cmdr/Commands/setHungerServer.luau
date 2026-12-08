local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(Context: { Executor: Player }, Amount: number, TargetPlayers: { Player }?): string
	local HungerService = Knit.GetService("HungerService")
	local Targets = if TargetPlayers and #TargetPlayers > 0 then TargetPlayers else { Context.Executor }
	local Responses: { string } = {}

	for _, Player in Targets do
		local Success, Reason = HungerService:SetHunger(Player, Amount)
		table.insert(
			Responses,
			if Success then string.format("%s's hunger set to %d.", Player.Name, Amount)
				else string.format("%s: %s", Player.Name, Reason or "Could not set hunger.")
		)
	end

	return table.concat(Responses, " ")
end
