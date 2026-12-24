local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Invites from a player in their Mental Realm to others in the server. Accepting takes the guest there; they
-- leave the way everyone leaves a realm, by meditating.
local RealmInviteService = Knit.CreateService({
	Name = "RealmInviteService",
	Client = {
		-- (Host, seconds the invite lasts)
		Invited = Knit.CreateSignal(),
	},
})

export type AcceptResult = "Joined" | "Busy" | "Unavailable"
type Invite = { SentAt: number, Open: boolean }

local INVITE_DURATION = 60
-- Seconds before the same player can be invited again after declining or visiting
local REINVITE_DELAY = 15

local AlertService, RealmService, LayerService
local Invites: { [Player]: { [Player]: Invite } } = {}

local function IsPlayer(Value: any): boolean
	return typeof(Value) == "Instance" and Value:IsA("Player") and Value.Parent == Players
end

local function GetOpenInvite(Host: Player, Guest: Player): Invite?
	local Sent = Invites[Host]
	local Invite = Sent and Sent[Guest]
	return if Invite and Invite.Open and os.clock() - Invite.SentAt < INVITE_DURATION then Invite else nil
end

-- Players in a private layer (a quest of their own) cannot be reached
local function ShareLayer(Host: Player, Guest: Player): boolean
	return Host.Character ~= nil and Guest.Character ~= nil and LayerService:CanInteract(Host.Character, Guest.Character) == true
end

function RealmInviteService:Invite(Host: Player, Guest: Player): boolean
	if not IsPlayer(Guest) or Guest == Host then
		return false
	end
	if not RealmService:IsHosting(Host) then
		AlertService:AlertPlayer(Host, "You must be in your Mental Realm to invite players.", "Warn")
		return false
	end
	if RealmService:IsInRealm(Guest, Host) then
		AlertService:AlertPlayer(Host, Guest.DisplayName .. " is already in your realm.", "Warn")
		return false
	end
	if not ShareLayer(Host, Guest) then
		AlertService:AlertPlayer(Host, Guest.DisplayName .. " can't be invited right now.", "Warn")
		return false
	end

	Invites[Host] = Invites[Host] or {}
	local Previous = Invites[Host][Guest]
	local Delay = if Previous and Previous.Open then INVITE_DURATION else REINVITE_DELAY
	if Previous and os.clock() - Previous.SentAt < Delay then
		AlertService:AlertPlayer(Host, "Wait before inviting " .. Guest.DisplayName .. " again.", "Warn")
		return false
	end

	Invites[Host][Guest] = { SentAt = os.clock(), Open = true }
	self.Client.Invited:Fire(Guest, Host, INVITE_DURATION)
	AlertService:AlertPlayer(Host, "Invited " .. Guest.DisplayName .. " to your realm!", "Success")

	return true
end

function RealmInviteService:Accept(Guest: Player, Host: Player): AcceptResult
	local Invite = if IsPlayer(Host) then GetOpenInvite(Host, Guest) else nil
	if not Invite or not RealmService:IsHosting(Host) or not ShareLayer(Host, Guest) then
		AlertService:AlertPlayer(Guest, "This realm invite is no longer available.", "Warn")
		return "Unavailable"
	end
	if not RealmService:CanVisit(Guest) then
		AlertService:AlertPlayer(Guest, "You can't visit a realm right now.", "Warn")
		return "Busy"
	end

	if not RealmService:VisitRealm(Guest, Host) then
		return "Busy"
	end

	Invite.Open = false
	if Host.Parent == Players then
		AlertService:AlertPlayer(Host, Guest.DisplayName .. " entered your realm!", "Success")
	end

	return "Joined"
end

function RealmInviteService:Decline(Guest: Player, Host: Player)
	local Invite = if IsPlayer(Host) then GetOpenInvite(Host, Guest) else nil
	if not Invite then
		return
	end

	Invite.Open = false
	AlertService:AlertPlayer(Host, Guest.DisplayName .. " declined your realm invite.", "Info")
end

function RealmInviteService.Client:Invite(Host: Player, Guest: Player): boolean
	return self.Server:Invite(Host, Guest)
end

function RealmInviteService.Client:Accept(Guest: Player, Host: Player): AcceptResult
	return self.Server:Accept(Guest, Host)
end

function RealmInviteService.Client:Decline(Guest: Player, Host: Player)
	self.Server:Decline(Guest, Host)
end

function RealmInviteService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	RealmService = Knit.GetService("RealmService")
	LayerService = Knit.GetService("LayerService")
end

function RealmInviteService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		Invites[Player] = nil
		for _, Sent in Invites do
			Sent[Player] = nil
		end
	end)
end

return RealmInviteService
