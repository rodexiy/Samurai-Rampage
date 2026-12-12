local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

return function(_Context: { Executor: Player }, Player: Player, Side: string, Color: Color3): string
	local CharacterService = Knit.GetService("CharacterService")
	local Success, Reason = CharacterService:SetEyeColor(Player, Side, Color)
	if not Success then
		return Reason or "Could not change eye color."
	end

	return string.format("Set %s's %s eye color.", Player.Name, Side)
end
