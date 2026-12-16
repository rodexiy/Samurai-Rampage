local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: { Executor: Player }, Player: Player): string
	if typeof(Player) ~= "Instance" or not Player:IsA("Player") or Player.Parent ~= Players then
		return "Player is not in the server."
	end

	local LayerService = Knit.GetService("LayerService")
	local LayerId = LayerService:GetLayer(Player)
	local Info = LayerId and LayerService:GetLayerInfo(LayerId)
	if not Info then
		return string.format("%s has no Layer assigned yet.", Player.Name)
	end

	return string.format("%s is in Layer %d (%s).", Player.Name, Info.Id, Info.Name)
end
