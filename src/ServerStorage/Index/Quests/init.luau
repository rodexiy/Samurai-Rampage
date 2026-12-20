local ServerStorage = game:GetService("ServerStorage")

local Quests: { [string]: any } = {}

for _, Module in ServerStorage.Services.Index.Quests:GetChildren() do
	if Module:IsA("ModuleScript") then
		Quests[Module.Name] = require(ServerStorage.Services.Index.Quests[Module.Name])
	end
end

return Quests
