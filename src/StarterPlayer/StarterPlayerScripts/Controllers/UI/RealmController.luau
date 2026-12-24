local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local RealmController = Knit.CreateController({
	Name = "RealmController",
})

local AlertController
local CameraController
local RealmService

local Player = game.Players.LocalPlayer
local PlayerGui
local Menu
local Meditate
local FastTravelBackground
local MentalRealmButton

local TeleportCharacter = require(ReplicatedStorage.Shared.Utils.TeleportCharacter)
local TileTransition =
	require(ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Libraries"):WaitForChild("TileTransition"))

local Debounce = false

local Info = TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local Camera = workspace.CurrentCamera

-- Plays the travel effect around Request, which asks the server to move the character: in or out of the player's own
-- realm when omitted
function RealmController:Travel(Request: (() -> ())?)

	if Player:GetAttribute("InCombat") then
		AlertController:Alert("Can't teleport while in combat", "Error")
		return
	end

	if Debounce then
		return
	end

	Debounce = true

	TweenService:Create(Camera, Info, { FieldOfView = 1 }):Play()

	local Character = Player.Character
	if Character then
		Character:SetAttribute("RealmTeleporting", true)
	end

	task.wait(0.5)
	if Request then
		Request()
	else
		RealmService:Teleport()
	end
	task.wait(0.5)
	TweenService:Create(Camera, Info, { FieldOfView = CameraController:GetDefaultFieldOfView() }):Play()

	if Character then
		Character:SetAttribute("RealmTeleporting", false)
	end

	task.wait(5)
	Debounce = false
end

function RealmController:GetRealm(Player: Player)
	Player = Player or Players.LocalPlayer
	for _, Realm in workspace.Realms:GetChildren() do
		if Realm:GetAttribute("OwnerId") == Player.UserId then
			return Realm
		end
	end
end

function RealmController.KnitInit()
	RealmService = Knit.GetService("RealmService")
	AlertController = Knit.GetController("AlertController")
	CameraController = Knit.GetController("CameraController")
end

function RealmController.KnitStart()
	PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	Menu = PlayerGui:WaitForChild("Menu")
	Meditate = Menu:WaitForChild("Meditate") :: ScreenGui
	FastTravelBackground = Meditate:WaitForChild("FastTravelBackground") :: Frame
	MentalRealmButton = Meditate:FindFirstChild("MentalRealm") :: GuiButton?
	if not MentalRealmButton then
		return
	end

	MentalRealmButton.Activated:Connect(function()
		RealmController:Travel()
	end)
end

return RealmController
