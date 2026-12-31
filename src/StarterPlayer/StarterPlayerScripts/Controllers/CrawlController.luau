local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local TiltController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.TiltController)

local CrawlController = Knit.CreateController({ Name = "CrawlController" })
local Player = Players.LocalPlayer
local FADE_TIME = 0.15

local function LoadTrack(Animator: Animator, Animation: Animation): AnimationTrack
	local Track = Animator:LoadAnimation(Animation)
	Track.Priority = Enum.AnimationPriority.Action4
	Track.Looped = true
	return Track
end

function CrawlController.StartNpc(Character: Model, Animator: Animator): () -> ()
	local Track = LoadTrack(Animator, ReplicatedStorage.Assets.Animations.Misc.Crawl.Idle)
	Track:Play(FADE_TIME)

	local Tilt = TiltController.Create(Character)
	local Connection: RBXScriptConnection?
	if Tilt then
		Connection = RunService.PreSimulation:Connect(function(DeltaTime: number)
			TiltController.Update(Tilt, Vector3.zero, DeltaTime)
		end)
	end

	return function()
		if Connection then
			Connection:Disconnect()
		end
		if Tilt then
			TiltController.Reset(Tilt)
		end
		Track:Stop(FADE_TIME)
		Track:Destroy()
	end
end

local function BindCharacter(Character: Model, Idle: Animation, Walk: Animation)
	local Humanoid = Character:WaitForChild("Humanoid") :: Humanoid
	local Animator = Humanoid:WaitForChild("Animator") :: Animator
	if Player.Character ~= Character then
		return
	end

	local IdleTrack: AnimationTrack?
	local WalkTrack: AnimationTrack?
	local CurrentTrack: AnimationTrack?
	local SeatWasEnabled: boolean?

	local function Update()
		local Crawling = Character:GetAttribute("Crawling") == true and not Character:GetAttribute("Died")
		if Crawling and SeatWasEnabled == nil then
			SeatWasEnabled = Humanoid:GetStateEnabled(Enum.HumanoidStateType.Seated)
			Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
			Humanoid.Sit = false
		elseif not Crawling and SeatWasEnabled ~= nil then
			Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, SeatWasEnabled)
			SeatWasEnabled = nil
		end

		local NextTrack: AnimationTrack?
		if Crawling and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Carried") then
			IdleTrack = IdleTrack or LoadTrack(Animator, Idle)
			WalkTrack = WalkTrack or LoadTrack(Animator, Walk)
			NextTrack = if Humanoid.MoveDirection.Magnitude > 0.05 then WalkTrack else IdleTrack
		end
		if NextTrack == CurrentTrack and (not NextTrack or NextTrack.IsPlaying) then
			return
		end

		if CurrentTrack then
			CurrentTrack:Stop(FADE_TIME)
		end
		CurrentTrack = NextTrack
		if NextTrack then
			NextTrack:Play(FADE_TIME)
		end
	end

	for _, Attribute in { "Crawling", "Carried", "Ragdoll", "Died" } do
		Character:GetAttributeChangedSignal(Attribute):Connect(Update)
	end
	Humanoid:GetPropertyChangedSignal("MoveDirection"):Connect(Update)
	Update()
end

function CrawlController.KnitStart()
	local Animations = ReplicatedStorage.Assets.Animations.Misc:WaitForChild("Crawl") :: Folder
	local Idle = Animations:WaitForChild("Idle") :: Animation
	local Walk = Animations:WaitForChild("Walk") :: Animation

	Player.CharacterAdded:Connect(function(Character: Model)
		BindCharacter(Character, Idle, Walk)
	end)
	if Player.Character then
		BindCharacter(Player.Character, Idle, Walk)
	end
end

return CrawlController
