local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: { Executor: Player }, Player: Player): string
	Knit.GetService("RaceService"):RollTattoos(Player)

	local Names = Player.Character and Player.Character:GetAttribute("RaceTattoos")
	return if Names and Names ~= "" then string.format("%s now has %s.", Player.Name, Names)
		else string.format("%s has no tattoos.", Player.Name)
end
