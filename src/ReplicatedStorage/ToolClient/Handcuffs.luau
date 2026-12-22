local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Handcuffs = {}

local Player = Players.LocalPlayer

local Collector = require(ReplicatedStorage.Shared.Collector)

local SharedConstants = require(ReplicatedStorage.Shared.Constants)
local PRISON_BOUNTY = SharedConstants.PRISON_BOUNTY

function Handcuffs.Activated(_Character: Model, _Tool: Tool) end

local CuffsPrompts = {}
local Connections = Collector.new()

function Handcuffs.Equipped(_Character: Model, _Tool: Tool)
	if not SharedConstants.PRISON_ENABLED then
		return
	end

	local function CreatePrompt(CharacterToCuff: Model, PlayerToCuff: Player)
		local Bounty = PlayerToCuff:GetAttribute("Bounty")
		if not Bounty or Bounty < PRISON_BOUNTY then
			return
		end

		local Prompt = Instance.new("ProximityPrompt")
		Prompt.Style = Enum.ProximityPromptStyle.Custom
		Prompt.ActionText = "Cuff"
		Prompt.HoldDuration = 0
		Prompt.RequiresLineOfSight = false
		Prompt.KeyboardKeyCode = Enum.KeyCode.F

		Prompt:SetAttribute("callback", "Cuff")
		table.insert(CuffsPrompts, Prompt)

		Prompt.Parent = CharacterToCuff
	end

	for _, PlayerToCuff in Players:GetPlayers() do
		if PlayerToCuff == Player then
			continue
		end

		local CharacterToCuff = PlayerToCuff.Character

		if CharacterToCuff then
			if CharacterToCuff:GetAttribute("Downed") then
				CreatePrompt(CharacterToCuff, PlayerToCuff)
			else
				Connections:Add(CharacterToCuff:GetAttributeChangedSignal("Downed"):Connect(function()
					if CharacterToCuff:GetAttribute("Downed") then
						CreatePrompt(CharacterToCuff, PlayerToCuff)
					else
						for _, Prompt in CuffsPrompts do
							if Prompt.Parent == CharacterToCuff then
								Prompt:Destroy()
							end
						end
					end
				end))
			end
		end
	end
end

function Handcuffs.Unequipped(_Character: Model, _Tool: Tool)
	Connections:DisconnectAll()
	for _, Prompt in CuffsPrompts do
		Prompt:Destroy()
	end
	table.clear(CuffsPrompts)
end

return Handcuffs
