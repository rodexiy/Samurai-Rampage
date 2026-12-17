local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(game.ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

--[[
    Recebe inputs de proximity prompts e executa seus callbacks
]]

local InteractionController = Knit.CreateController({
	Name = "InteractionController",
	Client = {},
})

local MissionBoardController
local MenuController
local InteractionService

local PrisonService

local ProximityPromptService = game:GetService("ProximityPromptService")

local callbacks = {
	OpenCityBoard = function(Player: Player, Prompt: ProximityPrompt)
		MissionBoardController:OpenBoard(Player)
	end,

	Cuff = function(Player: Player, Prompt: ProximityPrompt)
		PrisonService:Arrested(Prompt.Parent)
	end,

	OpenForgeMenu = function(Player: Player, Prompt: ProximityPrompt)
		MenuController:OpenMenu("Forge")
	end,
}

function InteractionController.ButtonTriggered(ProximityPrompt: ProximityPrompt, Player: Player)
	local Character = Player.Character

	if not LayerUtil.CanLocalPlayerSee(ProximityPrompt) then
		return
	end

	local callback = ProximityPrompt:GetAttribute("callback")
	if callback and callbacks[callback] then
		callbacks[callback](Player, ProximityPrompt)
	end
end

function InteractionController:EnablePrompt(ProximityPrompt: ProximityPrompt, state: boolean)
	local state = state or false
	if ProximityPrompt then
		ProximityPrompt.Enabled = state
	end
end

function InteractionController.KnitInit()
	MissionBoardController = Knit.GetController("MissionBoardController")
	MenuController = Knit.GetController("MenuController")
	InteractionService = Knit.GetService("InteractionService")

	PrisonService = Knit.GetService("PrisonService")
end

function InteractionController.KnitStart()
	ProximityPromptService.PromptTriggered:Connect(InteractionController.ButtonTriggered)
	InteractionService.EnablePrompt:Connect(function(...)
		InteractionController:EnablePrompt(...)
	end)
end

return InteractionController
