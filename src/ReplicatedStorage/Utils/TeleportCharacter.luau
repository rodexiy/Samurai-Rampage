local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaceCharacter = require(ReplicatedStorage.Shared.Utils.PlaceCharacter)

-- Yields until the destination has loaded, so the pivot must not depend on where the character is now.
return function(Character: Model, Pivot: CFrame)
	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		Player:RequestStreamAroundAsync(Pivot.Position, 5)
	end

	PlaceCharacter(Character, Pivot)
end
