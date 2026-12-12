local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KeybindConfig = require(ReplicatedStorage.Shared.KeybindConfig)

-- Saves the player's rebound gameplay inputs, per device, and mirrors each change to a Player attribute.
-- Only binds that differ from the default are saved, so a new default reaches everyone who kept theirs.
local KeybindService = Knit.CreateService({
	Name = "KeybindService",
	Client = {
		SetKeybind = Knit.CreateSignal(),
		ResetKeybinds = Knit.CreateSignal(),
	},
})

local DataService

local function GetSaved(Player: Player): KeybindConfig.Saved?
	local PlayerData = DataService:GetData(Player)
	if not PlayerData then
		return nil
	end

	PlayerData.Keybinds = KeybindConfig.Sanitize(PlayerData.Keybinds)
	return PlayerData.Keybinds
end

local function Publish(Player: Player, Saved: KeybindConfig.Saved)
	for _, Device in KeybindConfig.Devices do
		for _, Bind in KeybindConfig.Binds do
			Player:SetAttribute(KeybindConfig.Attribute(Device, Bind.Action), Saved[Device][Bind.Action])
		end
	end
end

function KeybindService:LoadKeybinds(Player: Player)
	local Saved = GetSaved(Player)
	if Saved then
		Publish(Player, Saved)
	end
end

-- Rebinds one action. Refused when the input is reserved or another bind already uses it.
function KeybindService:Set(Player: Player, Device: KeybindConfig.Device, Action: string, InputName: string): boolean
	local Bind = KeybindConfig.Get(Action)
	local Input = KeybindConfig.Parse(Device, InputName)
	local Saved = GetSaved(Player)
	if not Bind or not Input or not Saved or not KeybindConfig.IsAllowed(Bind, Device, Input) then
		return false
	end

	local Overrides = Saved[Device]
	local function Resolve(Other: KeybindConfig.Bind): KeybindConfig.Input?
		return KeybindConfig.Parse(Device, Overrides[Other.Action]) or KeybindConfig.GetDefault(Other, Device)
	end
	if KeybindConfig.FindConflict(Bind, Device, Input, Resolve) then
		return false
	end

	Overrides[Action] = if Input == KeybindConfig.GetDefault(Bind, Device) then nil else Input.Name
	Player:SetAttribute(KeybindConfig.Attribute(Device, Action), Overrides[Action])
	return true
end

function KeybindService:Reset(Player: Player, Device: KeybindConfig.Device)
	local Saved = GetSaved(Player)
	if Saved then
		table.clear(Saved[Device])
		Publish(Player, Saved)
	end
end

function KeybindService.KnitInit()
	DataService = Knit.GetService("DataService")
end

function KeybindService.KnitStart()
	KeybindService.Client.SetKeybind:Connect(function(Player: Player, Device: any, Action: any, InputName: any)
		if KeybindConfig.IsDevice(Device) and typeof(Action) == "string" and typeof(InputName) == "string" then
			KeybindService:Set(Player, Device, Action, InputName)
		end
	end)
	KeybindService.Client.ResetKeybinds:Connect(function(Player: Player, Device: any)
		if KeybindConfig.IsDevice(Device) then
			KeybindService:Reset(Player, Device)
		end
	end)
end

return KeybindService
