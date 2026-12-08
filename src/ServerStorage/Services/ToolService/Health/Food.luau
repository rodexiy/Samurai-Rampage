local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HungerService = Knit.GetService("HungerService")

local Food = {}

function Food.Activated(Character: Model)
	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		HungerService:Eat(Player, Character)
	end
end

return Food
