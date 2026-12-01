local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local PartyService = Knit.CreateService({
	Name = "PartyService",
	Client = {
		Invited = Knit.CreateSignal(),
		Update = Knit.CreateSignal(),
		LeftParty = Knit.CreateSignal(),
		Joined = Knit.CreateSignal(),
	},
})

local AlertService

type PartyData = {
	Leader: Player,
	Members: { Player },
	Invited: { Player },
}

local Parties: { PartyData } = {}

local function ClearInvites(Player: Player)
	for _, Party in Parties do
		local Index = table.find(Party.Invited, Player)
		if Index then
			table.remove(Party.Invited, Index)
		end
	end
end

function PartyService:UpdateParty(Party: PartyData)
	for _, Player in Party.Members do
		if Player.Parent == Players then
			self.Client.Update:Fire(Player, Party)
		end
	end
end

function PartyService:GetPlayerParty(Player: Player?): PartyData?
	if not Player then
		return nil
	end
	for _, Party in Parties do
		for _, Member in Party.Members do
			if Member == Player then
				return Party
			end
		end
	end
	return nil
end

function PartyService:ArePartyMembers(First: Player?, Second: Player?): boolean
	if not First or not Second then
		return false
	end

	local Party = self:GetPlayerParty(First)
	return Party ~= nil and table.find(Party.Members, Second) ~= nil
end

function PartyService:GetLeaderParty(Player: Player): PartyData?
	local Party = self:GetPlayerParty(Player)
	if not Party then
		return nil
	end

	if Party.Leader == Player then
		return Party
	end
	return nil
end

function PartyService:CreateParty(Leader: Player): PartyData?
	if self:GetPlayerParty(Leader) then
		return nil
	end

	ClearInvites(Leader)
	local Party: PartyData = {
		Leader = Leader,
		Members = {},
		Invited = {},
	}
	Leader:SetAttribute("PartyColor", Color3.fromRGB(math.random(0, 255), math.random(0, 255), math.random(0, 255)))
	table.insert(Party.Members, Leader)
	table.insert(Parties, Party)
	return Party
end
function PartyService.Client:CreateParty(Leader: Player): PartyData?
	return self.Server:CreateParty(Leader)
end

function PartyService:InvitePlayer(Leader: Player, Invited: Player): boolean
	if typeof(Invited) ~= "Instance" or not Invited:IsA("Player") or Invited.Parent ~= Players then
		return false
	end

	local Party = self:GetLeaderParty(Leader)
	if not Party then
		return false
	end

	if self:GetPlayerParty(Invited) then
		return false
	end

	if table.find(Party.Invited, Invited) then
		return false
	end

	AlertService:AlertPlayer(Leader, "Invited " .. Invited.Name .. " to a party!", "Success")
	table.insert(Party.Invited, Invited)

	self.Client.Invited:Fire(Invited, Leader)
	return true
end
function PartyService.Client:InvitePlayer(Leader: Player, Invited: Player): boolean
	return self.Server:InvitePlayer(Leader, Invited)
end

function PartyService:DeclineInvite(Player: Player, Leader: Player)
	local Party = self:GetLeaderParty(Leader)
	if not Party then
		return
	end

	local InvitedIndex = table.find(Party.Invited, Player)
	if InvitedIndex then
		table.remove(Party.Invited, InvitedIndex)
	end
end
function PartyService.Client:DeclineInvite(Player: Player, Leader: Player)
	self.Server:DeclineInvite(Player, Leader)
end

function PartyService:JoinParty(Player: Player, Leader: Player): boolean
	local Party = self:GetLeaderParty(Leader)
	if not Party or Leader.Parent ~= Players or self:GetPlayerParty(Player) or not table.find(Party.Invited, Player) then
		return false
	end

	ClearInvites(Player)
	table.insert(Party.Members, Player)
	Player:SetAttribute("PartyColor", Color3.fromRGB(math.random(0, 255), math.random(0, 255), math.random(0, 255)))

	self:UpdateParty(Party)

	self.Client.Joined:Fire(Player)
	return true
end
function PartyService.Client:JoinParty(Player: Player, Leader: Player): boolean
	local Joined = self.Server:JoinParty(Player, Leader)
	if not Joined then
		AlertService:AlertPlayer(Player, "This party invite is no longer available.", "Warn")
	end
	return Joined
end

function PartyService:LeaveParty(Player: Player)
	ClearInvites(Player)
	local Party = self:GetPlayerParty(Player)
	if not Party then
		return
	end

	local LeaderLeft = false
	if Party.Leader == Player then
		LeaderLeft = true
		for _, Member in Party.Members do
			if Member ~= Player and Member.Parent == Players then
				AlertService:AlertPlayer(Member, "Leader left the party!", "Warn")
			end
		end

		table.remove(Parties, table.find(Parties, Party))
	end

	if LeaderLeft then
		local Members = Party.Members

		Party.Members = {}

		for _, Member in Members do
			Member:SetAttribute("PartyColor", nil)
			if Member.Parent == Players then
				self.Client.LeftParty:Fire(Member)
			end
		end
	else
		table.remove(Party.Members, table.find(Party.Members, Player))
		Player:SetAttribute("PartyColor", nil)
		if Player.Parent == Players then
			self.Client.LeftParty:Fire(Player)
		end
		self:UpdateParty(Party)
	end
end
function PartyService.Client:LeaveParty(Player: Player)
	self.Server:LeaveParty(Player)
end

function PartyService.KnitInit()
	AlertService = Knit.GetService("AlertService")
end

return PartyService
