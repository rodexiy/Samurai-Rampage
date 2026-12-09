local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local CarryController = Knit.CreateController({ Name = "CarryController" })

function CarryController.KnitStart()
	local Player = Players.LocalPlayer
	local CarryService = Knit.GetService("CarryService")
	local Carrier: Model? = nil

	CarryService.Carry:Connect(function()
		local Character = Player.Character
		local CarriedValue = Character and Character:FindFirstChild("Carried") :: ObjectValue?
		local Carried = CarriedValue and CarriedValue.Value
		local Root = Carried and Carried:IsA("Model") and Carried.PrimaryPart
		local Camera = workspace.CurrentCamera
		if not Root or not Camera then
			return
		end

		Carrier = Character
		Camera.CameraSubject = Root
	end)

	UserInputService.InputBegan:Connect(function(Input: InputObject)
		local Character = Carrier
		if Input.KeyCode ~= Enum.KeyCode.C or not Character or Character ~= Player.Character then
			return
		end

		Carrier = nil
		CarryService.Release:Fire()

		local Camera = workspace.CurrentCamera
		local Subject: Instance? = Character:FindFirstChildWhichIsA("Humanoid")
		if Player:GetAttribute("AnimationsInfluence") then
			Subject = Character:FindFirstChild("HeadSubject")
		end
		if Camera and Subject then
			Camera.CameraSubject = Subject
		end
	end)

	Player.CharacterRemoving:Connect(function()
		Carrier = nil
	end)
end

return CarryController
