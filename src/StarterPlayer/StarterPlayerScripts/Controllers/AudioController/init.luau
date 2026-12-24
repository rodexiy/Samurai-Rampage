local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local AudioConfig = require(ReplicatedStorage.Shared.AudioConfig)
local Chain = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.Chain)
local Environment = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.Environment)
local Muffler = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.Muffler)
local Occluders = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.Occluders)
local SoundMirror = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.SoundMirror)

-- Plays audio with Roblox's audio API. 3D audio gets reverb and occlusion from the acoustic
-- simulation, plus a distant echo in the open scaled by its category (see AudioConfig). Any
-- Sound playing in the world is also played through here by SoundMirror, so older code that
-- creates Sounds gets the same treatment.
local AudioController = Knit.CreateController({ Name = "AudioController" })

export type Effect = Chain.Effect

export type PlayOptions = {
	Volume: number?,
	PlaybackSpeed: number?,
	Looping: boolean?,
	-- AudioConfig category; decides how loud the distant echo is. 3D only.
	Category: string?,
	-- Replaces the automatic echo with these effects, in order.
	Effects: { Effect }?,
	-- 3D only: overrides acoustic simulation on this sound's emitter.
	AcousticSimulationEnabled: boolean?,
	-- Seconds to keep the effects alive after the audio ends. Defaults to the effects' own tail.
	Tail: number?,
	-- 3D only: distance at which the audio starts to fade, and where it is no longer heard.
	MinDistance: number?,
	MaxDistance: number?,
	AttenuationMode: Enum.DistanceAttenuationMode?,
}

local LOAD_TIMEOUT = 10
local DEFAULT_TAIL = 0.5

local Output: AudioDeviceOutput

local function Configure(Player: AudioPlayer, Asset: string, Options: PlayOptions)
	Player.Asset = Asset
	Player.Volume = Options.Volume or 1
	Player.PlaybackSpeed = Options.PlaybackSpeed or 1
	Player.Looping = Options.Looping == true
end

-- Destroys Container once the audio and its effect tail are over. Looping audio lives until
-- the caller stops it.
local function CleanUpAfter(Player: AudioPlayer, Container: Instance, Tail: number)
	Player.Ended:Once(function()
		task.delay(Tail, function()
			Container:Destroy()
		end)
	end)

	task.delay(LOAD_TIMEOUT, function()
		if Container.Parent and not Player.IsReady then
			Container:Destroy()
		end
	end)
end

local function GetWorldPosition(Parent: BasePart | Attachment): Vector3
	return if Parent:IsA("Attachment") then Parent.WorldPosition else Parent.Position
end

-- Plays audio from a part or attachment in the world. Returns the AudioPlayer.
function AudioController:Play3D(Asset: string, Parent: BasePart | Attachment, Options: PlayOptions?): AudioPlayer
	local Settings = Options or {}

	local Effects, Tail = Settings.Effects, Settings.Tail
	if not Effects then
		local Automatic, AutomaticTail = Environment.GetEffects(Settings.Category or AudioConfig.DefaultCategory,
			GetWorldPosition(Parent))
		Effects = Automatic
		Tail = Tail or AutomaticTail
	end

	local Emitter = Instance.new("AudioEmitter")
	Emitter.Name = "OneShotAudio"
	if Settings.AcousticSimulationEnabled ~= nil then
		Emitter.AcousticSimulationEnabled = Settings.AcousticSimulationEnabled
	end
	if Settings.MinDistance or Settings.MaxDistance then
		Emitter.DistanceAttenuationMode = Settings.AttenuationMode or Enum.DistanceAttenuationMode.InverseTapered
		Emitter.DistanceAttenuationBounds = NumberRange.new(Settings.MinDistance or 4, Settings.MaxDistance or 10000)
	end

	local Nodes = Chain.Build(Effects, Emitter, Emitter)
	Configure(Nodes.Player, Asset, Settings)
	Emitter.Parent = Parent
	CleanUpAfter(Nodes.Player, Emitter, Tail or DEFAULT_TAIL)
	Chain.PlayWhenReady(Nodes.Player, LOAD_TIMEOUT)

	return Nodes.Player
end

-- Plays audio straight to the player's speakers, with no position. Returns the AudioPlayer.
function AudioController:Play2D(Asset: string, Options: PlayOptions?): AudioPlayer
	local Settings = Options or {}

	local Container = Instance.new("Folder")
	Container.Name = "OneShotAudio"
	local Nodes = Chain.Build(Settings.Effects or {}, Output, Container)
	Configure(Nodes.Player, Asset, Settings)
	Container.Parent = SoundService
	CleanUpAfter(Nodes.Player, Container, Settings.Tail or DEFAULT_TAIL)
	Chain.PlayWhenReady(Nodes.Player, LOAD_TIMEOUT)

	return Nodes.Player
end

-- Called by LayerController when an entity becomes hidden or visible for the local player.
function AudioController:SetSourceVisible(Root: Instance, Visible: boolean)
	SoundMirror.SetSourceVisible(Root, Visible)
end

-- Muffles everything that is playing until it is turned off again, to focus on something else.
function AudioController:SetMuffled(Active: boolean)
	Muffler.Set(Active)
end

function AudioController.KnitInit()
	Output = Instance.new("AudioDeviceOutput")
	Output.Name = "AudioController2D"
	Output.Parent = SoundService
end

function AudioController.KnitStart()
	Occluders.Start()
	SoundMirror.Start(Knit.GetController("AudioSettingsController"):GetMusicGroup())
end

return AudioController
