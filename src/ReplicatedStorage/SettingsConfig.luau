local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClothCutConfig = require(ReplicatedStorage.Shared.ClothCutConfig)
local Constants = require(ReplicatedStorage.Shared.Constants)

-- Single source of truth for the player's settings: their tabs, controls, defaults and limits.
-- The server saves each value in the profile and copies it to a Player attribute of the same name.
export type Value = boolean | number | string
export type Kind = "Toggle" | "Slider" | "Carousel" | "Dropdown"
export type Device = "Keyboard" | "Gamepad" | "Touch"
export type Option = { Value: string, Label: string }
export type Setting = {
	Key: string,
	Label: string,
	Description: string?,
	Kind: Kind,
	Default: Value,
	-- Slider limits. Values snap to Step.
	Min: number?,
	Max: number?,
	Step: number?,
	Suffix: string?,
	-- Carousel and Dropdown choices.
	Options: { Option }?,
	-- For a setting that used to be a toggle: the option a saved true or false becomes.
	FromToggle: { On: string, Off: string }?,
	-- Only shown while the player uses one of these devices.
	Devices: { Device }?,
	-- A setting turned off is hidden and never saved.
	Enabled: boolean?,
}
export type Tab = { Name: string, Label: string, Settings: { Setting } }

local SettingsConfig = {}

SettingsConfig.Tabs = {
	{
		Name = "Gameplay",
		Label = "Gameplay",
		Settings = {
			{
				Key = "Language",
				Label = "Language",
				Description = "The language the game is shown in. Automatic follows your Roblox language.",
				Kind = "Dropdown",
				Default = "Auto",
				Options = {
					{ Value = "Auto", Label = "Automatic" },
					{ Value = "English", Label = "English" },
					{ Value = "Portuguese", Label = "Português" },
					{ Value = "Japanese", Label = "日本語" },
				},
			},
			{
				Key = "FollowCamera",
				Label = "Follow Camera",
				Description = "Your character turns to face where the camera looks.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "AimAssist",
				Label = "Aim Assist",
				Description = "How strongly ranged weapons pull toward nearby targets.",
				Kind = "Carousel",
				Default = "Normal",
				Options = {
					{ Value = "Off", Label = "Off" },
					{ Value = "Low", Label = "Low" },
					{ Value = "Normal", Label = "Normal" },
					{ Value = "High", Label = "High" },
				},
				Devices = { "Gamepad", "Touch" },
			},
			{
				Key = "ControlHints",
				Label = "Control Hints",
				Description = "Show the button hints at the bottom of the screen.",
				Kind = "Toggle",
				Default = true,
				Devices = { "Keyboard", "Gamepad" },
			},
			{
				Key = "LagCompensation",
				Label = "Lag Compensation",
				Description = "Makes hits register where you saw them on high ping.",
				Kind = "Toggle",
				Default = true,
			},
		},
	},
	{
		Name = "Camera",
		Label = "Camera",
		Settings = {
			{
				Key = "FieldOfView",
				Label = "Field of View",
				Description = "How wide the camera sees.",
				Kind = "Slider",
				Default = Constants.DEFAULT_FIELD_OF_VIEW,
				Min = 60,
				Max = 100,
				Step = 1,
			},
			{
				Key = "CameraShake",
				Label = "Camera Shake",
				Description = "Shake the camera on hits and impacts.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "CameraTilt",
				Label = "Camera Tilt",
				Description = "Tilt the camera when strafing.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "FovEffects",
				Label = "FOV Effects",
				Description = "Briefly zoom the camera when blocking, aiming and dashing.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "AnimationsInfluence",
				Label = "Animations Influence",
				Description = "Let your character's animations sway the camera.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "LockSwitchMouse",
				Label = "Target Switch Sensitivity",
				Description = "While locked on, how small a mouse flick switches to the next enemy.",
				Kind = "Slider",
				Default = 5,
				Min = 1,
				Max = 10,
				Step = 1,
				Devices = { "Keyboard" },
			},
			{
				Key = "LockSwitchGamepad",
				Label = "Target Switch Sensitivity",
				Description = "While locked on, how far to push the right stick to switch to the next enemy.",
				Kind = "Slider",
				Default = 5,
				Min = 1,
				Max = 10,
				Step = 1,
				Devices = { "Gamepad" },
			},
			{
				Key = "TalkModeKeyboard",
				Label = "Talk Focus",
				Description = "Press once to start and end a conversation, or hold the key while you talk.",
				Kind = "Carousel",
				Default = "Toggle",
				Options = {
					{ Value = "Toggle", Label = "Toggle" },
					{ Value = "Hold", Label = "Hold" },
				},
				Devices = { "Keyboard" },
			},
			{
				Key = "TalkModeGamepad",
				Label = "Talk Focus",
				Description = "Press once to start and end a conversation, or hold the button while you talk.",
				Kind = "Carousel",
				Default = "Hold",
				Options = {
					{ Value = "Toggle", Label = "Toggle" },
					{ Value = "Hold", Label = "Hold" },
				},
				Devices = { "Gamepad" },
			},
		},
	},
	{
		Name = "Graphics",
		Label = "Graphics",
		Settings = {
			{
				Key = "LowGraphics",
				Label = "Low Graphics",
				Description = "Simplify materials for better performance. Rejoin to turn it off.",
				Kind = "Toggle",
				Default = false,
			},
			{
				Key = "Shadows",
				Label = "Shadows",
				Description = "Objects cast shadows. Off gives the biggest performance boost.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "SurfaceDetail",
				Label = "Surface Detail",
				Description = "Wood grain and wear drawn over houses and props. Off hides it for better performance.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "LanternEffects",
				Label = "Lantern Effects",
				Description = "Glow and sparks around the lanterns at night. Off keeps only their light, for better performance.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "Waves",
				Label = "Ocean Waves",
				Description = "The sea rolls with waves. Low updates them less often far away. Off keeps the sea flat for the best performance.",
				Kind = "Carousel",
				Default = "High",
				Options = {
					{ Value = "Off", Label = "Off" },
					{ Value = "Low", Label = "Low" },
					{ Value = "High", Label = "High" },
				},
				FromToggle = { On = "High", Off = "Off" },
			},
			{
				Key = "Birds",
				Label = "Birds",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "ScreenParticles",
				Label = "Screen Particles",
				Description = "Rain, dust and sparks drawn over the screen.",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "BloodFX",
				Label = "Blood Effects",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "SmartBone",
				Label = "Cloth & Hair Physics",
				Description = "Hair, clothes, tails and banners sway with movement and wind. Low updates them less often and only up close. Off keeps them still for the best performance.",
				Kind = "Carousel",
				Default = "High",
				Options = {
					{ Value = "Off", Label = "Off" },
					{ Value = "Low", Label = "Low" },
					{ Value = "High", Label = "High" },
				},
				FromToggle = { On = "High", Off = "Off" },
			},
			{
				Key = "ClothCut",
				Label = "Cloth Cutting",
				Description = "Clothes tear where they are slashed.",
				Kind = "Toggle",
				Default = true,
				Enabled = ClothCutConfig.Enabled,
			},
		},
	},
	{
		Name = "Audio",
		Label = "Audio",
		Settings = {
			{
				Key = "OST",
				Label = "Music",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "MusicVolume",
				Label = "Music Volume",
				Kind = "Slider",
				Default = 100,
				Min = 0,
				Max = 100,
				Step = 1,
				Suffix = "%",
			},
			{
				Key = "Ambience",
				Label = "Ambience",
				Kind = "Toggle",
				Default = true,
			},
			{
				Key = "AmbienceVolume",
				Label = "Ambience Volume",
				Kind = "Slider",
				Default = 100,
				Min = 0,
				Max = 100,
				Step = 1,
				Suffix = "%",
			},
		},
	},
	{
		Name = "Controls",
		Label = "Controls",
		Settings = {
			{
				Key = "ButtonPrompts",
				Label = "Button Prompts",
				Description = "Which controller's buttons the game shows.",
				Kind = "Dropdown",
				Default = "Auto",
				Options = {
					{ Value = "Auto", Label = "Automatic" },
					{ Value = "Xbox", Label = "Xbox" },
					{ Value = "PlayStation", Label = "PlayStation" },
				},
				Devices = { "Gamepad" },
			},
			{
				Key = "Vibration",
				Label = "Vibration",
				Kind = "Toggle",
				Default = true,
				Devices = { "Gamepad" },
			},
			{
				Key = "VibrationStrength",
				Label = "Vibration Strength",
				Kind = "Slider",
				Default = 100,
				Min = 0,
				Max = 100,
				Step = 5,
				Suffix = "%",
				Devices = { "Gamepad" },
			},
		},
	},
} :: { Tab }

local ByKey: { [string]: Setting } = {}
for _, Tab in SettingsConfig.Tabs do
	for _, Setting in Tab.Settings do
		ByKey[Setting.Key] = Setting
	end
end

local function IsEnabled(Setting: Setting): boolean
	return Setting.Enabled ~= false
end

local function HasOption(Setting: Setting, Value: string): boolean
	for _, Option in Setting.Options or {} do
		if Option.Value == Value then
			return true
		end
	end

	return false
end

local function SanitizeNumber(Setting: Setting, Value: number): number?
	if Value ~= Value then
		return nil
	end

	local Min = Setting.Min or 0
	local Max = Setting.Max or 100
	local Step = Setting.Step or 1
	local Snapped = Min + math.round((Value - Min) / Step) * Step

	return math.clamp(Snapped, Min, Max)
end

-- Returns the definition of an enabled setting.
function SettingsConfig.Get(Key: string): Setting?
	local Setting = ByKey[Key]
	return if Setting and IsEnabled(Setting) then Setting else nil
end

function SettingsConfig.GetDefaults(): { [string]: Value }
	local Defaults = {}
	for Key, Setting in ByKey do
		if IsEnabled(Setting) then
			Defaults[Key] = Setting.Default
		end
	end

	return Defaults
end

-- Returns the value cleaned up to fit the setting, or nil when it can never fit.
function SettingsConfig.Sanitize(Key: string, Value: any): Value?
	local Setting = SettingsConfig.Get(Key)
	if not Setting then
		return nil
	end

	if Setting.Kind == "Toggle" then
		return if typeof(Value) == "boolean" then Value else nil
	elseif Setting.Kind == "Slider" then
		return if typeof(Value) == "number" then SanitizeNumber(Setting, Value) else nil
	end

	if typeof(Value) == "boolean" and Setting.FromToggle then
		return if Value then Setting.FromToggle.On else Setting.FromToggle.Off
	end

	return if typeof(Value) == "string" and HasOption(Setting, Value) then Value else nil
end

-- Reads a setting from the player's attributes, falling back to its default before it loads.
function SettingsConfig.Read(Player: Player, Key: string): Value?
	local Setting = SettingsConfig.Get(Key)
	if not Setting then
		return nil
	end

	local Value = SettingsConfig.Sanitize(Key, Player:GetAttribute(Key))
	if Value == nil then
		return Setting.Default
	end

	return Value
end

function SettingsConfig.IsShownOn(Setting: Setting, Device: Device): boolean
	if not IsEnabled(Setting) then
		return false
	end
	if not Setting.Devices then
		return true
	end

	return table.find(Setting.Devices, Device) ~= nil
end

return SettingsConfig
