local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FirePitService = Knit.GetService("FirePitService")

local FirePit = {}

function FirePit.Activated(Character: Model)
	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		FirePitService:Place(Player)
	end
end

return FirePit
