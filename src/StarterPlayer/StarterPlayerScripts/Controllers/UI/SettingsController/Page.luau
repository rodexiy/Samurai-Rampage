local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- What a tab of the settings menu provides: its rows, built for the device the player is using.
export type RowSpec = {
	Label: string,
	Description: string?,
	Control: Theme.Control,
	-- A Player attribute that holds the row's value; the control follows it when it changes.
	Watch: string?,
	Read: () -> any,
	-- Puts the row back to its default. Pages with their own Reset leave it out.
	Reset: (() -> ())?,
}

export type Hint = { Text: string, Inputs: { ControlBindings.Input } }

export type Page = {
	Label: string,
	Shows: (Device: SettingsConfig.Device) -> boolean,
	Build: (Device: SettingsConfig.Device) -> { RowSpec },
	-- Puts the whole tab back to its defaults at once.
	Reset: ((Device: SettingsConfig.Device) -> ())?,
	-- Footer hints for the tab, in place of the usual Move / Change / Select.
	Hints: ((Device: SettingsConfig.Device) -> { Hint })?,
}

return {}
