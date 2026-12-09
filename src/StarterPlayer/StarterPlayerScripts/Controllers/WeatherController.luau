local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Knit = require(ReplicatedStorage.Packages.Knit)
local IntroCutsceneConfig = require(ReplicatedStorage.Shared.IntroCutsceneConfig)
local RainController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.RainController)

local WeatherController = Knit.CreateController({
	Name = "WeatherController",
})

local RenderController
local WeatherService

local serverHumidity: number?
local serverWeatherOverride: string?
local CurrentWeather = "Clear"
local ActivePrecipitation = "Clear"
local PrecipitationHidden = false

local Effect: Model?
local StopRain: (() -> ())?

local BREATH_CHECK_INTERVAL = 0.25
local BREATH_RENDER_DISTANCE = 150

type BreathData = {
	Effect: Model,
	NextEmission: number,
}

local BreathEffects: { [Model]: BreathData } = {}
local BreathConnection: RBXScriptConnection? = nil

local function stopBreathSchedulerIfEmpty()
	if next(BreathEffects) == nil and BreathConnection then
		BreathConnection:Disconnect()
		BreathConnection = nil
	end
end

function WeatherController:RemoveBreathEffect(Character: Model?)
	if not Character then
		return
	end

	local Data = BreathEffects[Character]
	if Data then
		BreathEffects[Character] = nil
		Data.Effect:Destroy()
	end

	stopBreathSchedulerIfEmpty()
end

local function updateBreathEffects()
	local Now = os.clock()
	local CurrentCamera = workspace.CurrentCamera

	for Character, Data in BreathEffects do
		if not Data.Effect:IsDescendantOf(workspace) or Character:GetAttribute("Died") then
			WeatherController:RemoveBreathEffect(Character)
			continue
		end

		if Now < Data.NextEmission then
			continue
		end

		Data.NextEmission = Now + math.random(250, 600) / 100
		local Head = Data.Effect.PrimaryPart
		if CurrentCamera and Head then
			local Offset = Head.Position - CurrentCamera.CFrame.Position
			if Offset:Dot(Offset) <= BREATH_RENDER_DISTANCE * BREATH_RENDER_DISTANCE then
				RenderController:EmitParticles(Data.Effect)
			end
		end
	end
end

local function startBreathScheduler()
	if BreathConnection then
		return
	end

	local Elapsed = 0
	BreathConnection = RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed < BREATH_CHECK_INTERVAL then
			return
		end

		Elapsed %= BREATH_CHECK_INTERVAL
		updateBreathEffects()
	end)
end

function WeatherController:AddBreathEffect(Character: Model)
	local Existing = BreathEffects[Character]
	if Existing then
		if Existing.Effect:IsDescendantOf(Character) then
			return
		end

		WeatherController:RemoveBreathEffect(Character)
	end

	if workspace:GetAttribute("Season") ~= "Winter" then
		return
	end

	local Head = Character:WaitForChild("Head", 5) :: BasePart?
	if not Head or not Head:IsA("BasePart") or not Character:IsDescendantOf(workspace) then
		return
	end

	-- Waiting for the head can overlap another request, a death, or a season change.
	if BreathEffects[Character] or Character:GetAttribute("Died") or workspace:GetAttribute("Season") ~= "Winter" then
		return
	end

	local BreathEffect = ReplicatedStorage.Assets.VFX.Weather.Breath:Clone() :: Model
	if not BreathEffect.PrimaryPart then
		BreathEffect:Destroy()
		return
	end

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Head
	Weld.Part1 = BreathEffect.PrimaryPart
	Weld.Parent = BreathEffect

	BreathEffect:PivotTo(Head.CFrame)
	BreathEffect.Parent = Character
	BreathEffects[Character] = {
		Effect = BreathEffect,
		NextEmission = os.clock() + math.random(250, 600) / 100,
	}

	BreathEffect.Destroying:Connect(function()
		local Data = BreathEffects[Character]
		if Data and Data.Effect == BreathEffect then
			BreathEffects[Character] = nil
			stopBreathSchedulerIfEmpty()
		end
	end)

	startBreathScheduler()
end

local function bindCharacter(Character: Model)
	Character:GetAttributeChangedSignal("Died"):Connect(function()
		if Character:GetAttribute("Died") then
			WeatherController:RemoveBreathEffect(Character)
		end
	end)

	WeatherController:AddBreathEffect(Character)
end

local function bindPlayer(Player: Player)
	Player.CharacterAdded:Connect(bindCharacter)
	Player.CharacterRemoving:Connect(function(Character: Model)
		WeatherController:RemoveBreathEffect(Character)
	end)

	if Player.Character then
		task.spawn(bindCharacter, Player.Character)
	end
end

function WeatherController:AddWinterEffect()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			task.spawn(function()
				WeatherController:AddBreathEffect(character)
			end)
		end
	end

	local NPCs = workspace:FindFirstChild("NPCs")
	if NPCs then
		for _, NPC in NPCs:GetChildren() do
			if NPC:IsA("Model") then
				task.spawn(function()
					WeatherController:AddBreathEffect(NPC)
				end)
			end
		end
	end
end

function WeatherController:RemoveWinterEffect()
	for Character in BreathEffects do
		WeatherController:RemoveBreathEffect(Character)
	end
end

local function updatePrecipitation()
	local Weather = if PrecipitationHidden then "Clear" else CurrentWeather
	if ActivePrecipitation == Weather then
		return
	end

	ActivePrecipitation = Weather
	RunService:UnbindFromRenderStep("RainEffect")

	if StopRain then
		StopRain()
		StopRain = nil
	end
	if Effect then
		Effect:Destroy()
		Effect = nil
	end

	if Weather == "Clear" then
		return
	end

	local Assets = ReplicatedStorage.Assets.VFX.Weather
	if Weather == "Rain" then
		StopRain = RainController.Start(Assets.Rain)
		return
	end

	local ActiveEffect = Assets.Snow:Clone() :: Model

	for _, Part in ActiveEffect:QueryDescendants("BasePart") :: { BasePart } do
		Part.Anchored = true
	end

	ActiveEffect.Parent = workspace
	Effect = ActiveEffect
	RunService:BindToRenderStep("RainEffect", Enum.RenderPriority.Camera.Value + 1, function()
		local Camera = workspace.CurrentCamera
		if Camera then
			ActiveEffect:PivotTo(CFrame.new(Camera.CFrame.Position))
		end
	end)
end

function WeatherController:SetPrecipitationHidden(Hidden: boolean)
	PrecipitationHidden = Hidden
	updatePrecipitation()
end

local Cloud: Clouds = workspace.Terrain.Clouds
local CoverTweenInfo = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CoverTween: Tween?

function WeatherController:UpdateWeather()
	if workspace:GetAttribute("InMainMenu") then
		return
	end

	local LocalHumidity = workspace:GetAttribute("ClientHumidity")
	local Humidity = LocalHumidity or serverHumidity
	if typeof(Humidity) ~= "number" then
		return
	end

	local Weather = if LocalHumidity then nil else serverWeatherOverride
	if not Weather then
		Weather = if Humidity <= 0.8 then "Clear" elseif workspace:GetAttribute("Season") == "Winter" then "Snow" else "Rain"
	end
	CurrentWeather = Weather
	updatePrecipitation()
	workspace:SetAttribute("Weather", if Weather == "Clear" then "Clear" else "Rain")

	if CoverTween then
		CoverTween:Cancel()
		CoverTween = nil
	end

	if Players.LocalPlayer:GetAttribute("InIntroStorm") then
		Cloud.Cover = IntroCutsceneConfig.Environment.CloudCover
	else
		CoverTween = TweenService:Create(Cloud, CoverTweenInfo, { Cover = Humidity })
		CoverTween:Play()
	end
end

function WeatherController.KnitInit()
	RenderController = Knit.GetController("RenderController")
	WeatherService = Knit.GetService("WeatherService")
end

function WeatherController.KnitStart()
	Players.LocalPlayer:GetAttributeChangedSignal("InIntroStorm"):Connect(function()
		WeatherController:UpdateWeather()
	end)

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(function(Player: Player)
		WeatherController:RemoveBreathEffect(Player.Character)
	end)

	for _, Player in Players:GetPlayers() do
		bindPlayer(Player)
	end

	workspace:GetAttributeChangedSignal("Season"):Connect(function()
		if workspace:GetAttribute("Season") == "Winter" then
			WeatherController:AddWinterEffect()
		else
			WeatherController:RemoveWinterEffect()
		end
		WeatherController:UpdateWeather()
	end)

	WeatherService.HumidityChanged:Connect(function(Humidity: number, Override: string?)
		serverHumidity = Humidity
		serverWeatherOverride = Override
		WeatherController:UpdateWeather()
	end)
	workspace:GetAttributeChangedSignal("ClientHumidity"):Connect(function()
		WeatherController:UpdateWeather()
	end)
	workspace:GetAttributeChangedSignal("InMainMenu"):Connect(function()
		WeatherController:UpdateWeather()
	end)

	if workspace:GetAttribute("Season") == "Winter" then
		WeatherController:AddWinterEffect()
	end

	local Weather = WeatherService:GetWeather()
	if serverHumidity == nil then
		serverHumidity = Weather.Humidity
		serverWeatherOverride = Weather.Override
	end

	WeatherController:UpdateWeather()
end

return WeatherController
