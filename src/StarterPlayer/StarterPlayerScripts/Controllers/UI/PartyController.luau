local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Collector = require(ReplicatedStorage.Shared.Collector)

local PartyController = Knit.CreateController({
	Name = "PartyController",
})

local Player = Players.LocalPlayer
local PartyHud
local PartyMenu
local Request: ImageLabel

local PartyService

local PartyData = nil
local InviteFrom: Player?

function PartyController:RemovePlayer(PlayerName: string)
	local Template = PartyHud.content:FindFirstChild(PlayerName)
	if Template then
		Template:Destroy()
	end

	self:RemovePartyBillboard(PlayerName)
end

local Billboards = {}
local Connections = {}

function PartyController:RemovePartyBillboard(PlayerName: string)
	local Billboard = Billboards[PlayerName]
	if Billboard then
		Billboards[PlayerName] = nil
		Billboard:Destroy()
	end

	local Connection = Connections[PlayerName]
	if Connection then
		Connections[PlayerName] = nil
		Connection:Destroy()
	end
end

function PartyController:AddPartyBillboard(Member: Player)
	local Character = Member.Character
	local Existing = Billboards[Member.Name]
	if Existing then
		if Character and Existing.Parent == Character then
			return
		end
		Existing:Destroy()
		Billboards[Member.Name] = nil
	end

	if not Connections[Member.Name] then
		local PlayerName = Member.Name
		local MemberConnections = Collector.new()
		Connections[PlayerName] = MemberConnections
		local function OnCharacterAdded(NewCharacter: Model)
			if NewCharacter.PrimaryPart then
				self:AddPartyBillboard(Member)
			else
				MemberConnections:Add(NewCharacter:GetPropertyChangedSignal("PrimaryPart"):Once(function()
					if Member.Character == NewCharacter then
						self:AddPartyBillboard(Member)
					end
				end))
			end
		end
		MemberConnections:Add(Member.CharacterAdded:Connect(OnCharacterAdded))

		MemberConnections:Add(Member.Destroying:Connect(function()
			self:RemovePlayer(PlayerName)
		end))
		if Character and not Character.PrimaryPart then
			OnCharacterAdded(Character)
		end
	end

	local Root = Character and Character.PrimaryPart
	if not Root then
		return
	end

	local Billboard: BillboardGui = ReplicatedStorage.Assets.Billboards.Party:Clone()
	Billboard.Adornee = Root
	Billboard.PlayerToHideFrom = Member
	Billboard.Icon.ImageColor3 = Member:GetAttribute("PartyColor") or Color3.fromRGB(255, 255, 255)
	Billboard.Parent = Character

	Billboards[Member.Name] = Billboard
end

function PartyController:LoadParty()
	if not PartyData then
		return
	end

	for _, Template in PartyHud.content:GetChildren() do
		if Template:IsA("ImageLabel") then
			local found = false
			for _, Member in PartyData.Members do
				if Member.Name == Template.Name then
					found = true
					break
				end
			end

			if not found then
				PartyController:RemovePlayer(Template.Name)
			end
		end
	end

	for _, Member in PartyData.Members do
		self:AddPartyBillboard(Member)
		if PartyHud.content:FindFirstChild(Member.Name) then
			continue
		end

		local Template = PartyHud.Template:Clone()
		Template.Name = Member.Name
		Template.PlayerName.TextColor3 = Member:GetAttribute("PartyColor") or Color3.fromRGB(255, 255, 255)
		Template.PlayerName.Text = Member.Name
		Template.Icon.ImageColor3 = Member:GetAttribute("PartyColor") or Color3.fromRGB(255, 255, 255)
		if Member.Name == PartyData.Leader.Name then
			Template.Icon.Leader.Visible = true
		end
		Template.Visible = true
		Template.Parent = PartyHud.content
	end
end

function PartyController:CreateParty()
	local Party = PartyService:CreateParty()
	if not Party then
		return
	end

	PartyData = Party
	self:Joined()
	PartyMenu.InviteBG.Visible = true
	PartyMenu.Invite.Visible = true
	self:LoadParty()
end

function PartyController:LeftParty()
	PartyData = nil
	PartyMenu.CreateParty.Visible = true
	PartyMenu.CreateParty.Active = true

	PartyMenu.LeaveParty.Visible = false
	PartyMenu.InviteBG.Visible = false

	PartyMenu.LeaveParty.Active = false
	PartyMenu.Invite.Text = ""
	PartyMenu.InvitePlaceholder.Text = ""
	PartyMenu.Invite.Visible = false
	for _, Template in PartyHud.content:GetChildren() do
		if Template:IsA("ImageLabel") then
			PartyController:RemovePlayer(Template.Name)
		end
	end
end

function PartyController:ReceivedInvite(Leader: Player)
	if not Leader or PartyData then
		return
	end

	InviteFrom = Leader
	Request.Message.Text = Leader.Name .. " invited you to a party!"
	Request.Visible = true
end

local function CloseInvite(): Player?
	local Leader = InviteFrom
	InviteFrom = nil
	Request.Visible = false
	return Leader
end

function PartyController:PartyAccept()
	local Leader = CloseInvite()
	if Leader then
		PartyService:JoinParty(Leader)
	end
end
function PartyController:PartyDecline()
	local Leader = CloseInvite()
	if Leader then
		PartyService:DeclineInvite(Leader)
	end
end

function PartyController:Joined()
	CloseInvite()
	PartyMenu.CreateParty.Visible = false
	PartyMenu.CreateParty.Active = false
	PartyMenu.LeaveParty.Visible = true
	PartyMenu.LeaveParty.Active = true
end

function PartyController.KnitInit()
	PartyService = Knit.GetService("PartyService")
end

local function Autofill(Text: string): string
	if Text == "" then
		return ""
	end
	local Query = string.lower(Text)
	local Suggestion = ""
	for _, Candidate in Players:GetPlayers() do
		if Candidate == Player then
			continue
		end
		local Name = string.lower(Candidate.Name)
		if Name == Query then
			return Candidate.Name
		end
		if Suggestion == "" and string.find(Name, Query, 1, true) then
			Suggestion = Candidate.Name
		end
	end
	return Suggestion
end

function PartyController:BindInviteBox()
	local Invite: TextBox = PartyMenu.Invite

	local PlayerNameToInvite = ""
	Invite:GetPropertyChangedSignal("Text"):Connect(function()
		PlayerNameToInvite = Autofill(Invite.Text)
		PartyMenu.InvitePlaceholder.Text = PlayerNameToInvite
	end)

	Invite.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			local Invited = Players:FindFirstChild(PlayerNameToInvite)
			if Invited and Invited:IsA("Player") then
				PartyService:InvitePlayer(Invited)
			end
			PlayerNameToInvite = ""
			PartyMenu.Invite.Text = PlayerNameToInvite
			PartyMenu.InvitePlaceholder.Text = PlayerNameToInvite
		end
	end)
end

function PartyController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui")
	local Hud = PlayerGui:WaitForChild("Hud")
	local Menu = PlayerGui:WaitForChild("Menu")
	PartyHud = Hud:WaitForChild("Party")
	PartyMenu = Menu:WaitForChild("Meditate")
	Request = PartyHud:WaitForChild("Request") :: ImageLabel
	local Accept = Request:WaitForChild("Accept") :: TextButton
	local Decline = Request:WaitForChild("Decline") :: TextButton
	Accept.Activated:Connect(function()
		PartyController:PartyAccept()
	end)
	Decline.Activated:Connect(function()
		PartyController:PartyDecline()
	end)

	PartyService.Update:Connect(function(Party)
		PartyData = Party
		PartyController:LoadParty()
	end)
	PartyService.LeftParty:Connect(function()
		PartyController:LeftParty()
	end)
	PartyService.Invited:Connect(function(Leader: Player)
		PartyController:ReceivedInvite(Leader)
	end)
	PartyService.Joined:Connect(function()
		PartyController:Joined()
	end)
	PartyController:BindInviteBox()
end

return PartyController
