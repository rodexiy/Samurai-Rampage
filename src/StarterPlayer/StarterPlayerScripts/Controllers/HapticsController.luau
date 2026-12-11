local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HapticConfig = require(ReplicatedStorage.Shared.HapticConfig)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

-- Plays the vibrations listed in HapticConfig on the player's gamepad.
local HapticsController = Knit.CreateController({ Name = "HapticsController" })

export type PlayOptions = {
	-- Multiplies the whole waveform's intensity (distance falloff, impact strength).
	Scale: number?,
	-- From -1 (left) to 1 (right): which side of the gamepad vibrates harder.
	Side: number?,
	-- Stretches the waveform to last this many seconds.
	Duration: number?,
}

type Defaults = { Position: Vector3, Radius: number }

local SETTING = "Vibration"
local SIDE_RADIUS = 0.75
local MIN_SCALE = 0.05

local Player = Players.LocalPlayer
local Effects: { [string]: HapticEffect } = {}
local LastPlayed: { [string]: number } = {}

local Folder = Instance.new("Folder")
Folder.Name = "Haptics"
Folder.Parent = workspace

local Probe = Instance.new("HapticEffect")
local Defaults: Defaults = { Position = Probe.Position, Radius = Probe.Radius }
Probe:Destroy()

local function IsEnabled(): boolean
	return Player:GetAttribute(SETTING) ~= false and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end

local function GetEffect(Name: string): HapticEffect
	local Effect = Effects[Name]
	if Effect then
		return Effect
	end

	Effect = Instance.new("HapticEffect")
	Effect.Name = Name
	Effect.Type = Enum.HapticEffectType.Custom
	Effect.Parent = Folder
	Effects[Name] = Effect

	return Effect
end

local function BuildKeys(Keys: { HapticConfig.Key }, Scale: number, Duration: number?): { FloatCurveKey }
	local Length = Keys[#Keys][1]
	local Stretch = if Duration and Length > 0 then Duration * 1000 / Length else 1

	local Curve = table.create(#Keys)
	for Index, Key in Keys do
		Curve[Index] = FloatCurveKey.new(Key[1] * Stretch, math.clamp(Key[2] * Scale, 0, 1), Enum.KeyInterpolationMode.Linear)
	end

	return Curve
end

local function ApplySide(Effect: HapticEffect, Side: number?)
	if not Side then
		Effect.Position = Defaults.Position
		Effect.Radius = Defaults.Radius
		return
	end

	Effect.Position = Vector3.new(0.5 + math.clamp(Side, -1, 1) * 0.5, 0.5, 0)
	Effect.Radius = SIDE_RADIUS
end

function HapticsController:Play(Name: string, Options: PlayOptions?)
	local Preset = HapticConfig[Name]
	if not Preset then
		warn(`Unknown haptic "{Name}"`)
		return
	end
	if not IsEnabled() then
		return
	end

	local Strength = (SettingsConfig.Read(Player, "VibrationStrength") :: number) / 100
	local Scale = (if Options and Options.Scale then Options.Scale else 1) * Strength
	if Scale < MIN_SCALE then
		return
	end

	local Now = os.clock()
	if Preset.Cooldown and Now - (LastPlayed[Name] or -math.huge) < Preset.Cooldown then
		return
	end
	LastPlayed[Name] = Now

	local Effect = GetEffect(Name)
	Effect:Stop()
	Effect:SetWaveformKeys(BuildKeys(Preset.Keys, Scale, Options and Options.Duration))
	ApplySide(Effect, Options and Options.Side)
	Effect:Play()
end

-- Plays only when Character is the local player's character, like RenderController:ExecuteForCharacter.
function HapticsController:PlayForCharacter(Character: Model?, Name: string, Options: PlayOptions?)
	if Character and Character == Player.Character then
		self:Play(Name, Options)
	end
end

-- Plays with an intensity that fades to nothing at MaxDistance from the local character.
function HapticsController:PlayAt(Name: string, Position: Vector3, MaxDistance: number, Options: PlayOptions?)
	local Character = Player.Character
	if not Character then
		return
	end

	local Distance = (Character:GetPivot().Position - Position).Magnitude
	local Falloff = 1 - math.clamp(Distance / MaxDistance, 0, 1)
	local Scaled: PlayOptions = if Options then table.clone(Options) else {}
	Scaled.Scale = (Scaled.Scale or 1) * Falloff * Falloff
	Scaled.Side = Scaled.Side or self:GetSide(Position)

	self:Play(Name, Scaled)
end

-- Which side of the screen a world position is on, from -1 (left) to 1 (right).
function HapticsController:GetSide(Position: Vector3): number
	local Camera = workspace.CurrentCamera
	if not Camera then
		return 0
	end

	local Offset = Position - Camera.CFrame.Position
	local Flat = Vector3.new(Offset.X, 0, Offset.Z)
	if Flat.Magnitude < 1e-3 then
		return 0
	end

	return Flat.Unit:Dot(Camera.CFrame.RightVector)
end

function HapticsController:Stop(Name: string)
	local Effect = Effects[Name]
	if Effect then
		Effect:Stop()
	end
end

function HapticsController:StopAll()
	for _, Effect in Effects do
		Effect:Stop()
	end
end

function HapticsController.KnitStart()
	local function StopWhenDisabled()
		if not IsEnabled() then
			HapticsController:StopAll()
		end
	end

	Player:GetAttributeChangedSignal(SETTING):Connect(StopWhenDisabled)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(StopWhenDisabled)

	-- A light tick each time gamepad navigation moves to another button.
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		if GuiService.SelectedObject then
			HapticsController:Play("UIHover")
		end
	end)
end

return HapticsController
