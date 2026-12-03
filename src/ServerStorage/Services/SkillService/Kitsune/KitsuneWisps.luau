local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)

local DebounceService = Knit.GetService("DebounceService")
local RenderService = Knit.GetService("RenderService")

local KitsuneWisps = {}
local ActiveSummons: { [Model]: { RBXScriptConnection } } = {}
local Cooldown = 1

local function ClearSummon(Character: Model)
	local Connections = ActiveSummons[Character]
	if not Connections then
		return
	end

	ActiveSummons[Character] = nil
	Character:RemoveTag("KitsuneWisps")
	for _, Connection in Connections do
		Connection:Disconnect()
	end
end

local function Summon(Character: Model)
	local function OnCharacterChanged()
		if Character:GetAttribute("Died") or Character:GetAttribute("Race") ~= "Kitsune" then
			ClearSummon(Character)
		end
	end

	ActiveSummons[Character] = {
		Character:GetAttributeChangedSignal("Died"):Connect(OnCharacterChanged),
		Character:GetAttributeChangedSignal("Race"):Connect(OnCharacterChanged),
		Character.Destroying:Connect(function()
			ActiveSummons[Character] = nil
		end),
	}
	Character:AddTag("KitsuneWisps")
end

function KitsuneWisps.Caller(Character: Model, Data: { InputState: Enum.UserInputState? })
	if Data.InputState ~= Enum.UserInputState.Begin
		or Character:GetAttribute("Race") ~= "Kitsune"
		or not Character:GetAttribute("Loaded")
		or Character:GetAttribute("Died")
		or not Character.PrimaryPart
	then
		return
	end

	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Humanoid
		or Humanoid.Health <= 0
		or DebounceService:HaveDebounce(Character, "KitsuneWispsDebounce")
		or not Validate:CanUseSkill(Character, 0)
	then
		return
	end

	DebounceService:AddDebounce(Character, "KitsuneWispsDebounce", Cooldown, true)

	if ActiveSummons[Character] then
		ClearSummon(Character)
	else
		Summon(Character)
	end

	RenderService:RenderForAllPlayers("KitsuneWispController", "Sync", { Character = Character })
end

return KitsuneWisps
