local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Assets = ReplicatedStorage:WaitForChild("Assets")
local Animations = Assets:WaitForChild("Animations")
local Stances = Animations:WaitForChild("Stances")
local Presets = Assets:WaitForChild("Presets")
local KendoSkills = Animations:WaitForChild("Skills"):WaitForChild("Kendo")
local Horse = Animations:WaitForChild("Horse")
local InitialAnimations = { Horse:WaitForChild("HorseMountRight"), Horse:WaitForChild("HorseMountLeft") }

for _, Folder in {
	Presets:WaitForChild("Default"),
	Stances:WaitForChild("Beginner"),
	Animations:WaitForChild("Combat"),
	KendoSkills:WaitForChild("ShinkageCounter"),
} do
	for _, Animation in Folder:QueryDescendants("Animation") do
		table.insert(InitialAnimations, Animation)
	end
end

ContentProvider:PreloadAsync(InitialAnimations)
