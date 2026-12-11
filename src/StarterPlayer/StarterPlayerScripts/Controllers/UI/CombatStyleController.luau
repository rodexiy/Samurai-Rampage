local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local Races = require(ReplicatedStorage.Shared.Index.Races)

local CombatStyleController = Knit.CreateController({ Name = "CombatStyleController" })
local Player = Players.LocalPlayer

function CombatStyleController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	local Menu = PlayerGui:WaitForChild("Menu")
	local Meditate = Menu:WaitForChild("Meditate") :: ScreenGui
	local InfoBackground = Meditate:WaitForChild("InfoBackground")
	local Corner = InfoBackground:WaitForChild("Corner")
	local Race = Corner:WaitForChild("Race") :: TextLabel
	local RaceVariant = Corner:WaitForChild("RaceVariant") :: TextLabel
	local RaceDescription = Corner:WaitForChild("RaceDescription") :: TextLabel
	local SwordStyle = Corner:WaitForChild("SwordStyle") :: TextLabel
	local FightingStyle = Corner:WaitForChild("FightingStyle") :: TextLabel

	local function RefreshRace()
		local Character = Player.Character
		local RaceName = Character and Character:GetAttribute("Race")
		local Variant = Character and Character:GetAttribute("RaceVariant")
		local RaceData = if typeof(RaceName) == "string" then Races[RaceName] else nil

		Race.Text = "RACE: " .. tostring(RaceName or "—")
		RaceVariant.Text = "VARIANT: " .. tostring(Variant or "—")
		RaceDescription.Text = if RaceData then RaceData.Description else ""
	end

	local function RefreshStyles()
		local Style = Player:GetAttribute("FightingStyle")

		SwordStyle.Text = "SWORD STYLE: " .. tostring(Player:GetAttribute("SwordStyle") or "Beginner")
		FightingStyle.Text = "FIGHTING STYLE: " .. (if typeof(Style) == "string" and Style ~= "" then Style else "None")
	end

	local function WatchCharacter(Character: Model)
		Character:GetAttributeChangedSignal("Race"):Connect(RefreshRace)
		Character:GetAttributeChangedSignal("RaceVariant"):Connect(RefreshRace)
		RefreshRace()
	end

	Player:GetAttributeChangedSignal("SwordStyle"):Connect(RefreshStyles)
	Player:GetAttributeChangedSignal("FightingStyle"):Connect(RefreshStyles)
	RefreshStyles()

	Player.CharacterAdded:Connect(WatchCharacter)
	if Player.Character then
		WatchCharacter(Player.Character)
	else
		RefreshRace()
	end
end

return CombatStyleController
