local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: { Executor: Player }, LayerId: number): string
	if typeof(LayerId) ~= "number" or LayerId ~= LayerId then
		return "Layer ID must be a number."
	end

	local LayerService = Knit.GetService("LayerService")
	local Info = LayerService:GetLayerInfo(LayerId)
	local Success, Reason = LayerService:DestroyLayer(LayerId)
	if not Success then
		return Reason or "Could not destroy the Layer."
	end

	return string.format(
		"Destroyed Layer %d (%s). %d players returned to Layer 0.",
		LayerId,
		Info.Name,
		#Info.Players
	)
end
