local ServerStorage = game:GetService("ServerStorage")

local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local Definitions: { Types.Definition } = {
	require(ServerStorage.Services.Services.NpcRoutines.Takehime),
	require(ServerStorage.Services.Services.NpcRoutines.Kawashiri),
}

return Definitions
