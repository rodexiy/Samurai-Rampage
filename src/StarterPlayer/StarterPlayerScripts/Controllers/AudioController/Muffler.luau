local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

-- Makes everything that is playing sound far away and dull, as if heard through a wall. Audio takes
-- two roads to the speakers and both are covered: the audio API (the 3D world, heard by the
-- camera's AudioListener) and the old Sounds (music, ambience and the ones with no group).
local Muffler = {}

type Equalizer = AudioEqualizer | EqualizerSoundEffect

local FADE_IN = TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local FADE_OUT = TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
-- Decibels taken from each range. Both kinds of equalizer share these property names.
local MUFFLED = { LowGain = -3, MidGain = -16, HighGain = -40 }
local CLEAR = { LowGain = 0, MidGain = 0, HighGain = 0 }

local Muffled = false
local Revision = 0
local Equalizers: { Equalizer } = {}
local Fades: { Tween } = {}
-- The engine wires the listener straight to the speakers; this puts that wire back.
local RestoreListener: (() -> ())? = nil

local function Add(ClassName: "AudioEqualizer" | "EqualizerSoundEffect", Parent: Instance): Equalizer
	local Created = Instance.new(ClassName) :: Equalizer
	Created.Name = "Muffle"
	for Property, Gain in CLEAR do
		(Created :: any)[Property] = Gain
	end
	Created.Parent = Parent
	table.insert(Equalizers, Created)

	return Created
end

local function RouteListener()
	local Camera = workspace.CurrentCamera
	local Listener = Camera and Camera:FindFirstChildWhichIsA("AudioListener")
	local ListenerWire = Listener and Listener:FindFirstChildWhichIsA("Wire")
	local Speakers = ListenerWire and ListenerWire.TargetInstance
	if not ListenerWire or not Speakers then
		return
	end

	local Equalizer = Add("AudioEqualizer", SoundService)
	local OutputWire = Instance.new("Wire")
	OutputWire.SourceInstance = Equalizer
	OutputWire.TargetInstance = Speakers
	OutputWire.Parent = Equalizer
	ListenerWire.TargetInstance = Equalizer

	RestoreListener = function()
		ListenerWire.TargetInstance = Speakers
	end
end

local function AddToSounds()
	-- A group also passes through its parent's effects, so only the outer ones get their own.
	for _, Group in SoundService:QueryDescendants("SoundGroup") do
		if not Group:FindFirstAncestorWhichIsA("SoundGroup") then
			Add("EqualizerSoundEffect", Group)
		end
	end

	for _, Sound in SoundService:QueryDescendants("Sound") do
		if (Sound :: Sound).Playing and not (Sound :: Sound).SoundGroup then
			Add("EqualizerSoundEffect", Sound)
		end
	end
end

local function CleanUp()
	if RestoreListener then
		RestoreListener()
		RestoreListener = nil
	end

	for _, Equalizer in Equalizers do
		Equalizer:Destroy()
	end
	table.clear(Equalizers)
	table.clear(Fades)
end

local function FadeTo(Info: TweenInfo, Gains: { [string]: number })
	for _, Fade in Fades do
		Fade:Cancel()
	end
	table.clear(Fades)

	for _, Equalizer in Equalizers do
		local Fade = TweenService:Create(Equalizer, Info, Gains)
		table.insert(Fades, Fade)
		Fade:Play()
	end
end

function Muffler.Set(Active: boolean)
	if Active == Muffled then
		return
	end
	Muffled = Active
	Revision += 1

	if Active then
		-- Muffled again before the last one faded out: what it added is still in place.
		if #Equalizers == 0 then
			RouteListener()
			AddToSounds()
		end
		FadeTo(FADE_IN, MUFFLED)
		return
	end

	FadeTo(FADE_OUT, CLEAR)
	local Current = Revision
	task.delay(FADE_OUT.Time, function()
		if Revision == Current then
			CleanUp()
		end
	end)
end

return Muffler
