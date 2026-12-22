local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ReputationController = Knit.CreateController({ Name = "ReputationController" })

local GOOD_ICON = "rbxassetid://114703470488915"
local BAD_ICON = "rbxassetid://132591144929145"
local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(255, 43, 43)
local GOLD = Color3.fromRGB(255, 207, 131)
local NOTICE_SECONDS = 2.5

local ReputationService
local CutsceneUIController
local SoundEffectController

local GainSound = Instance.new("Sound")
GainSound.SoundId = "rbxassetid://92212740297452"

local LossSound = Instance.new("Sound")
LossSound.SoundId = "rbxassetid://137527811875345"

local function UpdateMeditate(Display: ImageLabel, Icon: ImageLabel, Reputation: number)
	Display.Position = UDim2.fromScale(Reputation / 100, 0.5)
	Icon.Image = if Reputation < 40 then BAD_ICON else GOOD_ICON
	if Reputation < 40 then
		Icon.ImageColor3 = WHITE:Lerp(RED, (40 - Reputation) / 40)
	elseif Reputation > 60 then
		Icon.ImageColor3 = WHITE:Lerp(GOLD, (Reputation - 60) / 40)
	else
		Icon.ImageColor3 = WHITE
	end
end

function ReputationController.KnitInit()
	ReputationService = Knit.GetService("ReputationService")
	CutsceneUIController = Knit.GetController("CutsceneUIController")
	SoundEffectController = Knit.GetController("SoundEffectController")
end

function ReputationController.KnitStart()
	local Player = Players.LocalPlayer
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	local Menu = PlayerGui:WaitForChild("Menu")
	local Meditate = Menu:WaitForChild("Meditate")
	local Meter = Meditate:WaitForChild("Reputation")
	local Gradient = Meter:WaitForChild("Gradient")
	local MeditateDisplay = Gradient:WaitForChild("Display") :: ImageLabel
	local MeditateIcon = MeditateDisplay:WaitForChild("ImageLabel") :: ImageLabel

	local function RefreshMeter()
		local Reputation = Player:GetAttribute("Reputation")
		if typeof(Reputation) == "number" then
			UpdateMeditate(MeditateDisplay, MeditateIcon, Reputation)
		end
	end

	Player:GetAttributeChangedSignal("Reputation"):Connect(RefreshMeter)
	RefreshMeter()

	local Hud = PlayerGui:WaitForChild("Hud")
	local Notice = Hud:WaitForChild("Reputation") :: ScreenGui
	local Display = Notice:WaitForChild("Display")
	local Icon = Display:WaitForChild("ImageLabel") :: ImageLabel
	local Title = (Display:FindFirstChild("Title") or Display:WaitForChild("Sign")) :: TextLabel
	local HideTask: thread?

	CutsceneUIController:SetGuiEnabled(Notice, false)
	ReputationService.Changed:Connect(function(Amount: number)
		if HideTask then
			task.cancel(HideTask)
		end

		local Gained = Amount > 0
		local Color = if Gained then GOLD else RED
		Icon.Image = if Gained then GOOD_ICON else BAD_ICON
		Icon.ImageColor3 = Color
		Title.Text = if Gained then "+" else "-"
		Title.TextColor3 = Color
		CutsceneUIController:SetGuiEnabled(Notice, true)
		SoundEffectController:PlaySoundEffect(if Gained then GainSound else LossSound, true, SoundService)

		HideTask = task.delay(NOTICE_SECONDS, function()
			HideTask = nil
			CutsceneUIController:SetGuiEnabled(Notice, false)
		end)
	end)
end

return ReputationController
