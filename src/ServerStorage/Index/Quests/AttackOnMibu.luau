local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KanedaQuestService

return {
	CanAbandon = false,
	Init = function()
		KanedaQuestService = Knit.GetService("KanedaQuestService")
	end,
	OnStart = function(Player: Player): boolean
		return KanedaQuestService:StartAttempt(Player)
	end,
	OnRemove = function(Player: Player)
		KanedaQuestService:RemoveAttempt(Player)
	end,
	Reset = function(Player: Player): boolean
		return KanedaQuestService:Reset(Player)
	end,
	Died = function(Player: Player)
		KanedaQuestService:Cancel(Player)
	end,
	PlayerLeaving = function(Player: Player)
		KanedaQuestService:Cancel(Player)
	end,
	CharacterReady = function(_Quest, Player: Player)
		KanedaQuestService:CharacterReady(Player)
	end,
	Cleanup = function(_Quest, Player: Player)
		KanedaQuestService:Cancel(Player)
		Player:SetAttribute("KanedaSmokeUntil", nil)
	end,
}
