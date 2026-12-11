local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Plays one-shot audio with Roblox's audio API: AudioPlayer -> effects -> AudioEmitter (3D)
-- or AudioDeviceOutput (2D), connected with Wires. Everything it creates is destroyed once the
-- audio and its effect tail (echo, reverb) have finished.
local AudioController = Knit.CreateController({ Name = "AudioController" })

-- An audio effect to put in the chain, such as AudioReverb or AudioEcho, and its properties.
export type Effect = {
	ClassName: string,
	Properties: { [string]: any }?,
}

export type PlayOptions = {
	Volume: number?,
	PlaybackSpeed: number?,
	-- Applied in order between the player and the output.
	Effects: { Effect }?,
	-- Seconds to keep the effects alive after the audio ends, so echoes and reverb fade out.
	Tail: number?,
	-- 3D only: distance at which the audio starts to fade, and where it is no longer heard.
	MinDistance: number?,
	MaxDistance: number?,
	AttenuationMode: Enum.DistanceAttenuationMode?,
}

local DEFAULT_TAIL = 0.5
local LOAD_TIMEOUT = 10

local Output: AudioDeviceOutput

local function Wire(Source: Instance, Target: Instance, Parent: Instance)
	local Connection = Instance.new("Wire")
	Connection.SourceInstance = Source
	Connection.TargetInstance = Target
	Connection.Parent = Parent
end

local function CreateEffect(Effect: Effect, Parent: Instance): Instance
	local Instance_ = Instance.new(Effect.ClassName)
	for Key, Value in Effect.Properties or {} do
		(Instance_ :: any)[Key] = Value
	end

	Instance_.Parent = Parent

	return Instance_
end

-- Builds AudioPlayer -> effects -> Target inside Container and returns the player.
local function BuildChain(Asset: string, Target: Instance, Container: Instance, Options: PlayOptions): AudioPlayer
	local Player = Instance.new("AudioPlayer")
	Player.Asset = Asset
	Player.Volume = Options.Volume or 1
	Player.PlaybackSpeed = Options.PlaybackSpeed or 1
	Player.Parent = Container

	local Previous: Instance = Player
	for _, Effect in Options.Effects or {} do
		local Node = CreateEffect(Effect, Container)
		Wire(Previous, Node, Container)
		Previous = Node
	end

	Wire(Previous, Target, Container)

	return Player
end

-- Plays as soon as the asset is ready, and destroys Container after the audio and its tail.
local function PlayAndCleanUp(Player: AudioPlayer, Container: Instance, Options: PlayOptions)
	local Tail = Options.Tail or DEFAULT_TAIL
	Player.Ended:Once(function()
		task.delay(Tail, function()
			Container:Destroy()
		end)
	end)

	if Player.IsReady then
		Player:Play()
		return
	end

	local ReadyConnection: RBXScriptConnection
	ReadyConnection = Player:GetPropertyChangedSignal("IsReady"):Connect(function()
		if Player.IsReady then
			ReadyConnection:Disconnect()
			Player:Play()
		end
	end)

	task.delay(LOAD_TIMEOUT, function()
		if Container.Parent and not Player.IsPlaying and not Player.IsReady then
			Container:Destroy()
		end
	end)
end

-- Plays audio from a part or attachment in the world. Returns the AudioPlayer.
function AudioController:Play3D(Asset: string, Parent: BasePart | Attachment, Options: PlayOptions?): AudioPlayer
	local Settings = Options or {}

	local Emitter = Instance.new("AudioEmitter")
	Emitter.Name = "OneShotAudio"
	if Settings.MinDistance or Settings.MaxDistance then
		Emitter.DistanceAttenuationMode = Settings.AttenuationMode or Enum.DistanceAttenuationMode.InverseTapered
		Emitter.DistanceAttenuationBounds = NumberRange.new(Settings.MinDistance or 4, Settings.MaxDistance or 10000)
	end

	local Player = BuildChain(Asset, Emitter, Emitter, Settings)
	Emitter.Parent = Parent
	PlayAndCleanUp(Player, Emitter, Settings)

	return Player
end

-- Plays audio straight to the player's speakers, with no position. Returns the AudioPlayer.
function AudioController:Play2D(Asset: string, Options: PlayOptions?): AudioPlayer
	local Settings = Options or {}

	local Container = Instance.new("Folder")
	Container.Name = "OneShotAudio"
	local Player = BuildChain(Asset, Output, Container, Settings)
	Container.Parent = SoundService
	PlayAndCleanUp(Player, Container, Settings)

	return Player
end

function AudioController.KnitInit()
	Output = Instance.new("AudioDeviceOutput")
	Output.Name = "AudioController2D"
	Output.Parent = SoundService
end

return AudioController
