local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServerStorage = game:GetService("ServerStorage")

local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local Animations = ReplicatedStorage.Assets.Animations.Misc.NpcRoutines

local Scheduled: { Types.Definition } = {
	require(ServerStorage.Services.Services.NpcRoutines.Takehime),
	require(ServerStorage.Services.Services.NpcRoutines.Kawashiri),
	require(ServerStorage.Services.Services.NpcRoutines.Minokichi),
	require(ServerStorage.Services.Services.NpcRoutines.Yagyu),
	require(ServerStorage.Services.Services.NpcRoutines.Kotetsu),
}

local Stationary: { [string]: string } = {
	WarashibeChoja = Animations.WarashibeChoja.AnimationId,
}

return {
	Scheduled = Scheduled,
	Stationary = Stationary,
}
