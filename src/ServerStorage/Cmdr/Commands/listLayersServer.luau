local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: { Executor: Player }): string
	local LayerService = Knit.GetService("LayerService")
	local Lines: { string } = {}

	for _, Info in LayerService:GetLayers() do
		table.insert(Lines, string.format(
			"[%d] %s%s: %d players, %d entities",
			Info.Id,
			Info.Name,
			if Info.Permanent then " (permanent)" else "",
			#Info.Players,
			#Info.Entities
		))
	end

	return table.concat(Lines, "\n")
end
