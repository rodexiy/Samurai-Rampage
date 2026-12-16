local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: { Executor: Player }, Player: Player, LayerId: number): string
	if typeof(Player) ~= "Instance" or not Player:IsA("Player") or Player.Parent ~= Players then
		return "Player is not in the server."
	end
	if typeof(LayerId) ~= "number" or LayerId ~= LayerId or LayerId % 1 ~= 0 or LayerId < 0 then
		return "Layer ID must be a whole number, 0 or greater."
	end

	local LayerService = Knit.GetService("LayerService")
	if not LayerService:LayerExists(LayerId) then
		return string.format("Layer %d does not exist. Use list-layers to see the active ones.", LayerId)
	end

	local Success, Reason = LayerService:SetLayer(Player, LayerId)
	if not Success then
		return string.format("Could not move %s: %s", Player.Name, Reason or "unknown error.")
	end

	local Info = LayerService:GetLayerInfo(LayerId)
	return string.format("%s is now in Layer %d (%s).", Player.Name, LayerId, Info.Name)
end
