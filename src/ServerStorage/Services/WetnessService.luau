local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RainExposure = require(ReplicatedStorage.Shared.Utils.RainExposure)

local WetnessService = Knit.CreateService({ Name = "WetnessService", Client = {} })
local WeatherService

local CHECK_INTERVAL = 1
local DRY_TIME = 30

type WetState = { Character: Model, DryAt: number? }
local WetPlayers: { [Player]: WetState } = {}
local Params = RaycastParams.new()

local function clearWet(Player: Player)
	local State = WetPlayers[Player]
	if State then
		WetPlayers[Player] = nil
		State.Character:SetAttribute("Wet", nil)
		State.Character:SetAttribute("InRain", nil)
	end
end

function WetnessService:Soak(Player: Player, Character: Model)
	local State = WetPlayers[Player]
	if State and State.Character == Character then
		State.DryAt = nil
		return
	end

	clearWet(Player)
	WetPlayers[Player] = { Character = Character }
	Character:SetAttribute("Wet", true)
end

local function isExposed(Character: Model): boolean
	local Head = Character:FindFirstChild("Head")
	return Head ~= nil and Head:IsA("BasePart") and RainExposure.FindSurface(Head.Position, 0, Params) == nil
end

local function updateWetness()
	local Raining = WeatherService:IsRaining()
	if not Raining and next(WetPlayers) == nil then
		return
	end

	local ActivePlayers = Players:GetPlayers()
	if Raining then
		local Excluded: { Instance } = {}
		for _, Player in ActivePlayers do
			if Player.Character then
				table.insert(Excluded, Player.Character)
			end
		end
		RainExposure.ConfigureFilter(Params, Excluded)
	end

	local Now = os.clock()
	for _, Player in ActivePlayers do
		local Character = Player.Character
		local State = WetPlayers[Player]
		if State and State.Character ~= Character then
			clearWet(Player)
			State = nil
		end
		if not Character or not Character:IsDescendantOf(workspace) or Character:GetAttribute("Died") then
			clearWet(Player)
			continue
		end

		local InWater = Character:GetAttribute("InWater") == true
		local InRain = Raining and not InWater and isExposed(Character)
		Character:SetAttribute("InRain", if InRain then true else nil)

		if InWater or InRain then
			WetnessService:Soak(Player, Character)
		elseif State then
			local DryAt = State.DryAt or (Now + DRY_TIME)
			if Now >= DryAt then
				clearWet(Player)
			else
				State.DryAt = DryAt
			end
		end
	end
end

function WetnessService.KnitInit()
	WeatherService = Knit.GetService("WeatherService")
end

function WetnessService.KnitStart()
	Players.PlayerRemoving:Connect(clearWet)

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed >= CHECK_INTERVAL then
			Elapsed %= CHECK_INTERVAL
			updateWetness()
		end
	end)
end

return WetnessService
