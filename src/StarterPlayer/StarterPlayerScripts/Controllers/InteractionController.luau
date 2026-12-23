local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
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
local CraftingService

local PrisonService

local ProximityPromptService = game:GetService("ProximityPromptService")

local callbacks = {
	OpenCityBoard = function(Player: Player, _Prompt: ProximityPrompt)
		MissionBoardController:OpenBoard(Player)
	end,

	Cuff = function(_Player: Player, Prompt: ProximityPrompt)
		PrisonService:Arrested(Prompt.Parent)
	end,
}

function InteractionController.ButtonTriggered(ProximityPrompt: ProximityPrompt, Player: Player)
	if not LayerUtil.CanLocalPlayerSee(ProximityPrompt) then
		return
	end

	local callback = ProximityPrompt:GetAttribute("callback")
	if callback and callbacks[callback] then
		callbacks[callback](Player, ProximityPrompt)
	end
end

function InteractionController:EnablePrompt(ProximityPrompt: ProximityPrompt, state: boolean?)
	if ProximityPrompt then
		ProximityPrompt.Enabled = state or false
	end
end

function InteractionController.KnitInit()
	MissionBoardController = Knit.GetController("MissionBoardController")
	MenuController = Knit.GetController("MenuController")
	InteractionService = Knit.GetService("InteractionService")
	CraftingService = Knit.GetService("CraftingService")

	PrisonService = Knit.GetService("PrisonService")
end

function InteractionController.KnitStart()
	ProximityPromptService.PromptTriggered:Connect(InteractionController.ButtonTriggered)
	CraftingService.ForgeOpened:Connect(function()
		MenuController:OpenMenu("Forge")
	end)
	InteractionService.EnablePrompt:Connect(function(...)
		InteractionController:EnablePrompt(...)
	end)
end

return InteractionController
