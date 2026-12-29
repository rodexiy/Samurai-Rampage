local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local HorseMountedAnimationController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseMountedAnimationController)

-- Animates the NPCs riding behind a horse's owner (HorseService:MountNpc). A player's own client animates
-- them on the horse; an NPC has no client of its own, so every player's does it.
local HorsePassengerController = Knit.CreateController({ Name = "HorsePassengerController" })

local HorseAnimationController
local Riding: { [Model]: HorseMountedAnimationController.State } = {}
local Stepping: RBXScriptConnection? = nil

-- The NPC in the horse's passenger seat, once it exists on this client.
local function GetPassenger(Horse: Model): Model?
	local Root = Horse.PrimaryPart
	local Weld = Root and Root:FindFirstChild("PassengerWeld") :: Weld?
	local Part = Weld and Weld.Part1
	return if Part then Part:FindFirstAncestorWhichIsA("Model") else nil
end

local function Step()
	for Horse, State in Riding do
		local JumpPhase, RiseTime = HorseAnimationController:GetJump(Horse)
		HorseMountedAnimationController.Update(State, GetPassenger(Horse), Horse, JumpPhase, RiseTime)
	end
end

local function StopRiding(Horse: Model)
	local State = Riding[Horse]
	if not State then
		return
	end

	Riding[Horse] = nil
	HorseMountedAnimationController.Reset(State)
	if Stepping and next(Riding) == nil then
		Stepping:Disconnect()
		Stepping = nil
	end
end

local function StartRiding(Horse: Model)
	if Riding[Horse] then
		return
	end

	Riding[Horse] = HorseMountedAnimationController.Create()
	if not Stepping then
		Stepping = RunService.PreAnimation:Connect(Step)
	end
end

local function TrackHorse(Horse: Instance)
	if not Horse:IsA("Model") then
		return
	end

	local function Refresh()
		if Horse:GetAttribute("PassengerUserId") == HorseConfig.NpcPassengerId then
			StartRiding(Horse)
		else
			StopRiding(Horse)
		end
	end

	Horse:GetAttributeChangedSignal("PassengerUserId"):Connect(Refresh)
	Refresh()
end

function HorsePassengerController.KnitInit()
	HorseAnimationController = Knit.GetController("HorseAnimationController")
end

function HorsePassengerController.KnitStart()
	CollectionService:GetInstanceAddedSignal(HorseConfig.Tag):Connect(TrackHorse)
	CollectionService:GetInstanceRemovedSignal(HorseConfig.Tag):Connect(function(Horse: Instance)
		StopRiding(Horse :: Model)
	end)
	for _, Horse in CollectionService:GetTagged(HorseConfig.Tag) do
		TrackHorse(Horse)
	end
end

return HorsePassengerController
