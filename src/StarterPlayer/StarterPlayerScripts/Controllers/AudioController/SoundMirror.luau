local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local AudioConfig = require(ReplicatedStorage.Shared.AudioConfig)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local Chain = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.Chain)
local Environment = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.AudioController.Environment)

-- Plays every Sound in the 3D world through the audio API instead, so it gets the acoustic
-- simulation and the distant echo for its category. The Sound itself keeps running muted, so
-- code and replication that drive it (Play, Stop, Volume, Ended, server-played sounds) keep
-- working unchanged.
local SoundMirror = {}

type Mirror = {
	Sound: Sound,
	Category: string,
	-- Where the audio is emitted from. Lives in Terrain so the echo tail survives the source.
	Anchor: Attachment?,
	Emitter: AudioEmitter?,
	Nodes: Chain.Nodes?,
	OriginalGroup: SoundGroup?,
	-- Whether the Sound sat in the 3D world when last checked.
	Positional: boolean,
	Tail: number,
	LastStart: number,
	-- Cancels a play still waiting for its asset to load.
	CancelPlay: (() -> ())?,
	Connections: { RBXScriptConnection },
}

local LOAD_TIMEOUT = 10
local RESTART_GAP = 0.05
-- A Sound that stops this close to its end finished on its own.
local END_MARGIN = 0.1
-- Folder in SoundService holding the sound templates that get cloned into the world.
local TEMPLATE_FOLDER = "SoundServicePackage"

local Mirrors: { [Sound]: Mirror } = {}
local Following: { [Mirror]: true } = {}
local MutedGroup: SoundGroup
local MusicGroup: SoundGroup?
local SettingGroup = false

local ATTENUATION_MODES = {
	[Enum.RollOffMode.Inverse] = Enum.DistanceAttenuationMode.Inverse,
	[Enum.RollOffMode.Linear] = Enum.DistanceAttenuationMode.Linear,
	[Enum.RollOffMode.LinearSquare] = Enum.DistanceAttenuationMode.LinearSquared,
	[Enum.RollOffMode.InverseTapered] = Enum.DistanceAttenuationMode.InverseTapered,
}

local function GetSourcePosition(Sound: Sound): Vector3?
	local Parent = Sound.Parent
	if Parent and Parent:IsA("Attachment") then
		return Parent.WorldPosition
	elseif Parent and Parent:IsA("BasePart") then
		return Parent.Position
	end

	return nil
end

local function IsPositional(Sound: Sound): boolean
	return GetSourcePosition(Sound) ~= nil and Sound:IsDescendantOf(workspace)
end

local function IsMusic(Group: SoundGroup?): boolean
	return Group ~= nil and MusicGroup ~= nil and (Group == MusicGroup or Group:IsDescendantOf(MusicGroup))
end

local function ShouldMirror(Sound: Sound): boolean
	return Sound:GetAttribute("AudioCategory") ~= AudioConfig.NativeCategory
		and not Sound:GetAttribute("CombatMusic")
		and not IsMusic(Sound.SoundGroup)
end

-- Silences the Sound locally by routing it to a muted group; its own Volume stays untouched.
local function UpdateMute(State: Mirror)
	local Sound = State.Sound
	State.Positional = IsPositional(Sound)
	local Target = if State.Positional then MutedGroup else State.OriginalGroup
	if Sound.SoundGroup ~= Target then
		SettingGroup = true
		Sound.SoundGroup = Target
		SettingGroup = false
	end
end

local function GetVolume(State: Mirror): number
	local Group = State.OriginalGroup

	return State.Sound.Volume * (if Group then Group.Volume else 1)
end

-- PitchShiftSoundEffect has no audio API twin on a Sound, so its octave scales the speed.
local function GetSpeed(Sound: Sound): number
	local Pitch = Sound:FindFirstChildWhichIsA("PitchShiftSoundEffect")

	return Sound.PlaybackSpeed * (if Pitch then Pitch.Octave else 1)
end

local function SyncSettings(State: Mirror)
	local Nodes = State.Nodes
	if not Nodes then
		return
	end

	local Sound = State.Sound
	Nodes.Player.Volume = GetVolume(State)
	Nodes.Player.PlaybackSpeed = GetSpeed(Sound)
	Nodes.Player.Looping = Sound.Looped
	if Nodes.Player.Asset ~= Sound.SoundId then
		Nodes.Player.Asset = Sound.SoundId
	end
end

local function SyncAttenuation(State: Mirror)
	local Emitter = State.Emitter
	if not Emitter then
		return
	end

	local Sound = State.Sound
	Emitter.DistanceAttenuationMode = ATTENUATION_MODES[Sound.RollOffMode] or Enum.DistanceAttenuationMode.Inverse
	local Minimum = math.max(Sound.RollOffMinDistance, 0.1)
	Emitter.DistanceAttenuationBounds = NumberRange.new(Minimum, math.max(Sound.RollOffMaxDistance, Minimum))
end

-- Builds the anchor, emitter and chain as soon as the Sound is tracked, so the asset is loaded
-- before the first play. Online, loading on the first play made short sounds start late or not
-- at all.
local function EnsureChain(State: Mirror, Position: Vector3)
	if State.Nodes then
		return
	end

	local Effects, Tail = Environment.GetEffects(State.Category, Position, true)
	State.Tail = Tail

	local Anchor = Instance.new("Attachment")
	Anchor.Name = "SoundMirror"
	Anchor.WorldPosition = Position
	local Emitter = Instance.new("AudioEmitter")
	Emitter.Parent = Anchor
	State.Anchor = Anchor
	State.Emitter = Emitter
	State.Nodes = Chain.Build(Effects, Emitter, Emitter)
	SyncAttenuation(State)
	SyncSettings(State)
	Anchor.Parent = workspace.Terrain
end

local function Start(State: Mirror)
	local Sound = State.Sound
	local Position = GetSourcePosition(Sound)
	if not Position or not Sound:IsDescendantOf(workspace) or Sound.SoundId == "" then
		return
	end
	-- The Sound stays muted and nothing is mirrored for sources in a Layer this player is not in.
	if not LayerUtil.CanLocalPlayerSee(Sound) then
		return
	end

	local Now = os.clock()
	if Now - State.LastStart < RESTART_GAP then
		return
	end
	State.LastStart = Now

	EnsureChain(State, Position)
	local Anchor = State.Anchor :: Attachment
	local Nodes = State.Nodes :: Chain.Nodes

	-- Reused sounds (footsteps, hits) can move between plays: refresh the surroundings.
	local Effects, Tail = Environment.GetEffects(State.Category, Position, true)
	Chain.UpdateEffects(Nodes, Effects)
	State.Tail = Tail

	Anchor.WorldPosition = Position
	SyncSettings(State)
	if State.CancelPlay then
		State.CancelPlay()
	end
	Nodes.Player:Stop()
	State.CancelPlay = Chain.PlayWhenReady(Nodes.Player, LOAD_TIMEOUT, Sound.TimePosition)
	Following[State] = true
end

-- Whether the Sound ran to its end rather than being stopped early.
local function FinishedOnItsOwn(State: Mirror): boolean
	local Sound = State.Sound
	local Duration = Sound.TimeLength / math.max(Sound.PlaybackSpeed, 0.01)

	return not Sound.Looped and Duration > 0 and os.clock() - State.LastStart >= Duration - END_MARGIN
end

local function Stop(State: Mirror)
	-- A play that hasn't started by now would come late and out of place: drop it.
	if State.CancelPlay then
		State.CancelPlay()
		State.CancelPlay = nil
	end

	-- When the Sound ended by itself, the mirror may be a moment behind (a different speed or a
	-- later start): let it ring out instead of cutting its end.
	if FinishedOnItsOwn(State) then
		return
	end

	if State.Nodes then
		State.Nodes.Player:Stop()
	end
	Following[State] = nil
end

local function OnPlayingChanged(State: Mirror)
	if State.Sound.Playing then
		Start(State)
	else
		Stop(State)
	end
end

-- Lets what is still playing finish with its tail, then removes the chain.
local function Release(State: Mirror)
	local Sound = State.Sound
	Mirrors[Sound] = nil
	for _, Connection in State.Connections do
		Connection:Disconnect()
	end

	local Anchor = State.Anchor
	if not Anchor then
		return
	end

	local Nodes = State.Nodes :: Chain.Nodes
	local Remaining = 0
	if Nodes.Player.IsPlaying then
		if Nodes.Player.Looping then
			Nodes.Player:Stop()
		else
			local Speed = math.max(Nodes.Player.PlaybackSpeed, 0.01)
			Remaining = math.max(Nodes.Player.TimeLength - Nodes.Player.TimePosition, 0) / Speed
		end
	end

	Following[State] = nil
	task.delay(Remaining + State.Tail, function()
		Anchor:Destroy()
	end)
end

local function PlayOnRemove(State: Mirror)
	local Position = State.Anchor and State.Anchor.WorldPosition
	local Sound = State.Sound
	if not Sound.PlayOnRemove or not State.Positional or not Position or Sound.SoundId == "" then
		return
	end

	local Effects, Tail = Environment.GetEffects(State.Category, Position)
	local Anchor = Instance.new("Attachment")
	Anchor.Name = "SoundMirrorRemoved"
	Anchor.WorldPosition = Position
	local Emitter = Instance.new("AudioEmitter")
	Emitter.Parent = Anchor
	local Nodes = Chain.Build(Effects, Emitter, Emitter)
	State.Emitter = Emitter
	SyncAttenuation(State)
	Nodes.Player.Asset = Sound.SoundId
	Nodes.Player.Volume = GetVolume(State)
	Nodes.Player.PlaybackSpeed = GetSpeed(Sound)
	Anchor.Parent = workspace.Terrain
	Nodes.Player.Ended:Once(function()
		task.delay(Tail, function()
			Anchor:Destroy()
		end)
	end)
	task.delay(LOAD_TIMEOUT, function()
		if Anchor.Parent and not Nodes.Player.IsReady then
			Anchor:Destroy()
		end
	end)
	Chain.PlayWhenReady(Nodes.Player, LOAD_TIMEOUT)
end

local function OnGroupChanged(State: Mirror)
	if SettingGroup then
		return
	end

	local Sound = State.Sound
	if Sound.SoundGroup ~= MutedGroup then
		State.OriginalGroup = Sound.SoundGroup
	end

	if IsMusic(State.OriginalGroup) then
		-- Became music after all: give the Sound back.
		SettingGroup = true
		Sound.SoundGroup = State.OriginalGroup
		SettingGroup = false
		Stop(State)
		Release(State)
		return
	end

	UpdateMute(State)
	SyncSettings(State)
end

local function OnAncestryChanged(State: Mirror)
	local Sound = State.Sound
	if not Sound.Parent then
		PlayOnRemove(State)
		Release(State)
		return
	end

	-- Pooled sounds (footsteps) wait outside the world between plays: keep their chain.
	UpdateMute(State)
	if not State.Positional then
		Stop(State)
	end
end

local function Track(Sound: Sound)
	if Mirrors[Sound] or not ShouldMirror(Sound) then
		return
	end

	local State: Mirror = {
		Sound = Sound,
		Category = AudioConfig.GetCategory(Sound),
		OriginalGroup = Sound.SoundGroup,
		Positional = false,
		Tail = 0,
		LastStart = -math.huge,
		Connections = {},
	}
	Mirrors[Sound] = State
	UpdateMute(State)
	EnsureChain(State, GetSourcePosition(Sound) or Vector3.zero)

	local function Connect(Signal: RBXScriptSignal, Callback: () -> ())
		table.insert(State.Connections, Signal:Connect(Callback))
	end
	Connect(Sound.Played, function()
		Start(State)
	end)
	Connect(Sound:GetPropertyChangedSignal("Playing"), function()
		OnPlayingChanged(State)
	end)
	for _, Property in { "Volume", "PlaybackSpeed", "Looped", "SoundId" } do
		Connect(Sound:GetPropertyChangedSignal(Property), function()
			SyncSettings(State)
		end)
	end
	for _, Property in { "RollOffMode", "RollOffMinDistance", "RollOffMaxDistance" } do
		Connect(Sound:GetPropertyChangedSignal(Property), function()
			SyncAttenuation(State)
		end)
	end
	Connect(Sound:GetPropertyChangedSignal("SoundGroup"), function()
		OnGroupChanged(State)
	end)
	Connect(Sound.AncestryChanged, function()
		OnAncestryChanged(State)
	end)

	if Sound.Playing then
		Start(State)
	end
end

-- Keeps each playing emitter on its source, which may move (characters, projectiles).
local function Follow()
	for State in Following do
		local Position = GetSourcePosition(State.Sound)
		local Anchor = State.Anchor
		local Nodes = State.Nodes
		if not Anchor or not Nodes or not Nodes.Player.IsPlaying and os.clock() - State.LastStart > LOAD_TIMEOUT then
			Following[State] = nil
		elseif Position and Anchor.WorldPosition ~= Position then
			Anchor.WorldPosition = Position
		end
	end
end

-- Cuts what is playing from a source that just became hidden for the local player, and brings
-- its looped sounds back when it is visible again.
function SoundMirror.SetSourceVisible(Root: Instance, Visible: boolean)
	for Sound, State in Mirrors do
		if Sound ~= Root and not Sound:IsDescendantOf(Root) then
			continue
		end

		if not Visible then
			if State.CancelPlay then
				State.CancelPlay()
				State.CancelPlay = nil
			end
			if State.Nodes then
				State.Nodes.Player:Stop()
			end
			Following[State] = nil
		elseif Sound.Playing and Sound.Looped then
			Start(State)
		end
	end
end

function SoundMirror.Start(Music: SoundGroup?)
	MusicGroup = Music
	MutedGroup = Instance.new("SoundGroup")
	MutedGroup.Name = "MirroredSounds"
	MutedGroup.Volume = 0
	MutedGroup.Parent = SoundService

	workspace.DescendantAdded:Connect(function(Descendant: Instance)
		if Descendant:IsA("Sound") then
			Track(Descendant)
		end
	end)
	for _, Sound in workspace:QueryDescendants("Sound") do
		Track(Sound)
	end

	-- Sounds made at runtime outside the world, such as pooled footsteps waiting in SoundService,
	-- get their chain early too. The templates in the sound package are left alone.
	local Templates = SoundService:FindFirstChild(TEMPLATE_FOLDER)
	local function TrackRuntime(Descendant: Instance)
		if Descendant:IsA("Sound") and not (Templates and Descendant:IsDescendantOf(Templates)) then
			Track(Descendant)
		end
	end
	SoundService.DescendantAdded:Connect(TrackRuntime)
	for _, Sound in SoundService:QueryDescendants("Sound") do
		TrackRuntime(Sound)
	end

	RunService.Heartbeat:Connect(Follow)
end

return SoundMirror
