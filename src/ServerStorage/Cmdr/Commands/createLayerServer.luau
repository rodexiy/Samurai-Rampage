local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local MAX_NAME_LENGTH = 40

return function(_Context: { Executor: Player }, Name: string): string
	if typeof(Name) ~= "string" or string.match(Name, "^%s*$") then
		return "Layer name cannot be empty."
	end
	if #Name > MAX_NAME_LENGTH then
		return string.format("Layer name must have at most %d characters.", MAX_NAME_LENGTH)
	end

	local LayerService = Knit.GetService("LayerService")
	local LayerId = LayerService:CreateLayer(Name)
	local Info = LayerService:GetLayerInfo(LayerId)

	return string.format("Created Layer %d (%s).", LayerId, Info.Name)
end
