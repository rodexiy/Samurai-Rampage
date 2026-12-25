local InputMode = {}

export type Mode = "Keyboard" | "Gamepad" | "Touch"

function InputMode.FromPreference(Preferred: Enum.PreferredInput): Mode
	if Preferred == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	elseif Preferred == Enum.PreferredInput.Touch then
		return "Touch"
	end
	return "Keyboard"
end

function InputMode.IsGamepad(InputType: Enum.UserInputType): boolean
	return InputType.Name:match("^Gamepad%d+$") ~= nil
end

return InputMode
