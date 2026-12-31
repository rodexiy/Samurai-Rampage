local GroupService = game:GetService("GroupService")
local RunService = game:GetService("RunService")

-- Who can use the Cmdr commands, by their roles in the group. Admins can use all of them. Testers can
-- use the ones in TesterCommands, and only on themselves.
local CommandPermissions = {}

export type Access = "Admin" | "Tester"

local GROUP_ID = 32878451
local ADMIN_RANK = 250
local ATTEMPTS = 3
local RETRY_DELAY = 1

-- Roles with tester access. Ids stay the same when a role is renamed or moved.
local TesterRoles: { [number]: boolean } = {
	--[219438119] = true, -- Tester
	--[692823100] = true, -- Contributor
}

-- Names in lower case.
local TesterCommands: { [string]: boolean } = {
	["help"] = true,
	["clear"] = true,
	["history"] = true,

	["changerace"] = true,
	["roll-tattoos"] = true,
	["set-eye-color"] = true,

	["heal"] = true,
	["die"] = true,
	["resetcd"] = true,
	["set-hunger"] = true,
	["set-fear"] = true,
	["take-damage"] = true,
	["dummy"] = true,
	["enemy"] = true,

	["set-horse-level"] = true,
	["set-horse-coat"] = true,
	["give-fishing-rod"] = true,

	["go-to"] = true,
	["tp-npc"] = true,

	["settime"] = true,
	["set-weather"] = true,
}

type Role = { Id: number, Name: string, Rank: number }

local function GetRoles(Player: Player): { Role }
	for Attempt = 1, ATTEMPTS do
		local Success, Result = pcall(GroupService.GetRolesInGroupAsync, GroupService, Player.UserId, GROUP_ID)
		if Success then
			return Result.Roles
		end

		if Attempt < ATTEMPTS then
			task.wait(RETRY_DELAY)
		else
			warn("Could not get the group roles of " .. Player.Name .. ": " .. tostring(Result))
		end
	end

	return {}
end

-- Yields the first time it is called for a player.
function CommandPermissions.GetAccess(Player: Player): Access?
	if RunService:IsStudio() then
		return "Admin"
	end

	local Access: Access? = nil
	for _, Role in GetRoles(Player) do
		if Role.Rank >= ADMIN_RANK then
			return "Admin"
		elseif TesterRoles[Role.Id] then
			Access = "Tester"
		end
	end

	return Access
end

function CommandPermissions.IsTesterCommand(Name: string): boolean
	return TesterCommands[string.lower(Name)] == true
end

return CommandPermissions
