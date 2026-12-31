local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

local Character = script.Parent
local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
CharacterShared:BindPlayerJumpState(Character, Humanoid)

Knit.OnStart():await()

Character:WaitForChild("HumanoidRootPart")

local Controllers = {}

repeat
	task.wait()
until Character:GetAttribute("Loaded")

Humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
Humanoid:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
Humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)

local Player = game.Players.LocalPlayer
Player.CameraMaxZoomDistance = 24

repeat
	task.wait()
until #game.StarterPlayer.StarterCharacterScripts.Client:GetDescendants() <= #Character.Client:GetDescendants()

for _, controller in script:GetDescendants() do
	if not controller:IsA("ModuleScript") then
		continue
	end
	Controllers[controller.Name] = require(controller)
end

for _, controller in Controllers do
	if controller.Init then
		controller.Init(Controllers)
	end

	task.spawn(function()
		if controller.Start then
			controller.Start(Controllers)
		end
	end)
end
