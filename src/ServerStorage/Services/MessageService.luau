local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local MessageConfig = require(ReplicatedStorage.Shared.MessageConfig)

-- Shows the central message box to a player: errors and important news the player has to close.
local MessageService = Knit.CreateService({
	Name = "MessageService",
	Client = {
		Show = Knit.CreateSignal(),
	},
})

function MessageService:Show(Player: Player, Message: MessageConfig.Message)
	local Sanitized = MessageConfig.Sanitize(Message)
	if Sanitized then
		self.Client.Show:Fire(Player, Sanitized)
	end
end

return MessageService
