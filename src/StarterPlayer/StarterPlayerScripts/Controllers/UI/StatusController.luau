local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HungerConfig = require(ReplicatedStorage.Shared.HungerConfig)

local StatusController = Knit.CreateController({
	Name = "StatusController",
})

local Player = Players.LocalPlayer
local Character

local PlayerGui
local Hud
local DamageGui
local HungerBadge: ImageLabel?
local HungerLabel: TextLabel?

local Tween1
local Tween2
local DamageTransparency = 1
local lastDmgTick = 0
local HUNGRY_START_COLOR = Color3.new(1, 1, 1)
local HUNGRY_COLOR = Color3.fromRGB(235, 129, 0)
local STARVING_COLOR = Color3.fromRGB(216, 0, 0)
local WELL_FED_COLOR = Color3.fromRGB(111, 223, 133)
local HUNGRY_COLOR_RANGE = math.max(1, HungerConfig.HungryThreshold - HungerConfig.StarvingThreshold - 1)

local function UpdateHunger()
	if not HungerBadge or not HungerLabel or not HungerBadge:IsDescendantOf(Hud) then
		return
	end

	local Hunger = Player:GetAttribute("Hunger")
	if typeof(Hunger) ~= "number" then
		HungerBadge.Visible = false
		return
	end

	local WellFed = Hunger > HungerConfig.FullHunger and Player:GetAttribute("WellFed") == true
	local Visible = WellFed or Hunger <= HungerConfig.HungryThreshold
	if Visible then
		local Starving = Hunger <= HungerConfig.StarvingThreshold
		local Progress = math.clamp((HungerConfig.HungryThreshold - Hunger) / HUNGRY_COLOR_RANGE, 0, 1)
		local Color = if WellFed then WELL_FED_COLOR
			elseif Starving then STARVING_COLOR
			else HUNGRY_START_COLOR:Lerp(HUNGRY_COLOR, Progress)
		HungerLabel.Text = if WellFed then "WELL FED" elseif Starving then "STARVING" else "HUNGRY"
		HungerLabel.TextColor3 = Color
		HungerBadge.ImageColor3 = Color
	end
	HungerBadge.Visible = Visible
end

local function BindHungerStatus(Screen: Instance)
	if Screen.Name ~= "Status" or not Screen:IsA("ScreenGui") then
		return
	end

	local Content = Screen:WaitForChild("Content")
	local Badge = Content:WaitForChild("Hunger") :: ImageLabel
	local Label = Badge:WaitForChild("ItemName") :: TextLabel
	if Screen.Parent == Hud then
		HungerBadge = Badge
		HungerLabel = Label
		UpdateHunger()
	end
end

function easeOutQuart(x: number)
	return x * x * x
end

local PreviousHealth
function StatusController:UpdateHealth()
	if not PreviousHealth then
		PreviousHealth = Character:GetAttribute("MaxHealth")
	end

	local NewHealth = Character:GetAttribute("Health")

	DamageTransparency = (NewHealth / (Character:GetAttribute("MaxHealth") * 0.5))

	local CanvasGroup = DamageGui.CanvasGroup :: CanvasGroup
	local DamageTF = TweenInfo.new(0.1, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

	if PreviousHealth > NewHealth then
		local Difference = PreviousHealth - NewHealth
		local Multiplier = (1 / Difference) * (easeOutQuart(DamageTransparency))

		task.spawn(function()
			Tween1 = TweenService:Create(CanvasGroup, DamageTF, { GroupTransparency = Multiplier })
			Tween2 =
				TweenService:Create(CanvasGroup, DamageTF, { GroupTransparency = easeOutQuart(DamageTransparency) })

			Tween1:Play()
			task.wait(0.15)
			if tick() - lastDmgTick >= 0.1 then
				Tween2:Play()
			end
		end)
	else
		TweenService:Create(CanvasGroup, DamageTF, { GroupTransparency = easeOutQuart(DamageTransparency) }):Play()
	end

	PreviousHealth = NewHealth
end

function StatusController.KnitStart()
	PlayerGui = Player:WaitForChild("PlayerGui")
	Hud = PlayerGui:WaitForChild("Hud")
	DamageGui = Hud:WaitForChild("Damage")

	Player:GetAttributeChangedSignal("Hunger"):Connect(UpdateHunger)
	Player:GetAttributeChangedSignal("WellFed"):Connect(UpdateHunger)
	Hud.ChildAdded:Connect(BindHungerStatus)
	local Status = Hud:FindFirstChild("Status")
	if Status then
		BindHungerStatus(Status)
	end

	Character = Player.Character
	Player.CharacterAdded:Connect(function(character)
		Character = character
		PreviousHealth = nil
	end)
end

return StatusController
