local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local ResetRequested = Instance.new("BindableEvent")

for _, ui in game.ReplicatedStorage.Assets.UIS:GetChildren() do
	if ui:IsA("ScreenGui") then
		ui:Clone().Parent = StarterGui
	end
end

for _, ui in game.ReplicatedStorage.Assets.UIS:GetChildren() do
	if ui:IsA("ScreenGui") and not PlayerGui:FindFirstChild(ui.Name) then
		ui:Clone().Parent = PlayerGui
	end
end

task.spawn(function()
	repeat
		local success = pcall(function()
			StarterGui:SetCore("ResetButtonCallback", ResetRequested)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)

			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end)
		task.wait()
	until success
end)

local Knit = require(game.ReplicatedStorage.Packages.Knit)

for _, v in script:GetDescendants() do
	if v:IsA("ModuleScript") and v.Name:match("Controller$") then
		require(v)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cmdr = require(ReplicatedStorage:WaitForChild("CmdrClient"))
Cmdr:SetActivationKeys({})

repeat
	task.wait()
until Player:GetAttribute("Loaded")
Knit.Start({ ServicePromises = false }):catch(warn):await()
print("[KNIT]: Client started!")

local CharacterService = Knit.GetService("CharacterService")
ResetRequested.Event:Connect(function()
	local Character = Player.Character
	if Character then
		CharacterService.ResetRequested:Fire(Character)
	end
end)

local LoadingService = Knit.GetService("LoadingService")
LoadingService:KnitClientLoaded()
