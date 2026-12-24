local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Topbar buttons to invite players of the server to the Mental Realm, and to answer the invites of others.
local RealmInviteController = Knit.CreateController({ Name = "RealmInviteController" })

type PendingInvite = { Host: Player, ExpiresAt: number }

local INVITE_IMAGE = 11656483170
-- A received invite comes first: on a phone the last buttons are out of sight until the player scrolls the topbar
local RECEIVED_ORDER = -20
local MAX_ROWS = 5
local ALERT_DURATION = 8

local Player = Players.LocalPlayer
local AlertController, LocalizationController, RealmController, RealmEditorController, RealmInviteService
local TopbarPlus: any = nil
local InviteIcon: any = nil
local EmptyIcon: any = nil
local PlayerIcons: { [Player]: any } = {}
local ReceivedIcons: { [Player]: any } = {}
-- Invites that arrive before the topbar is ready, in the main menu
local Pending: { PendingInvite } = {}

-- The topbar sizes a button by the text it is given, so it gets the translation instead of the English text
local function SetLabel(Icon: any, Text: string)
	Icon:setLabel(LocalizationController:Translate(Text))
end

local function IsInOwnRealm(): boolean
	local Character = Player.Character
	local Realm = RealmEditorController:GetRealm()
	return Character ~= nil and Realm ~= nil and Character:GetAttribute("InRealm") == true and Character:IsDescendantOf(Realm)
end

local function UpdateAvailability()
	if not InviteIcon then
		return
	end

	local Available = IsInOwnRealm() and not RealmEditorController:IsOpen()
	if not Available then
		InviteIcon:deselect()
	end
	InviteIcon:setEnabled(Available)
end

-- The list says so when there is nobody to invite
local function UpdateEmptyRow()
	local IsEmpty = next(PlayerIcons) == nil
	if IsEmpty and not EmptyIcon then
		EmptyIcon = TopbarPlus.new():lock()
		SetLabel(EmptyIcon, "No other players")
		EmptyIcon:joinDropdown(InviteIcon)
	elseif not IsEmpty and EmptyIcon then
		EmptyIcon:destroy()
		EmptyIcon = nil
	end
end

local function AddPlayer(Guest: Player)
	if Guest == Player or PlayerIcons[Guest] then
		return
	end

	local Icon = TopbarPlus.new():setLabel(Guest.DisplayName):oneClick()
	Icon:joinDropdown(InviteIcon)
	Icon.selected:Connect(function()
		RealmInviteService:Invite(Guest)
	end)
	PlayerIcons[Guest] = Icon
	UpdateEmptyRow()
end

local function RemoveReceived(Host: Player)
	local Icon = ReceivedIcons[Host]
	if Icon then
		ReceivedIcons[Host] = nil
		Icon:destroy()
	end
end

local function RemovePlayer(Leaving: Player)
	RemoveReceived(Leaving)

	local Icon = PlayerIcons[Leaving]
	if Icon then
		PlayerIcons[Leaving] = nil
		Icon:destroy()
		UpdateEmptyRow()
	end
end

local function Accept(Host: Player)
	RealmController:Travel(function()
		if RealmInviteService:Accept(Host) ~= "Busy" then
			RemoveReceived(Host)
		end
	end)
end

local function Decline(Host: Player)
	RemoveReceived(Host)
	RealmInviteService:Decline(Host)
end

local function ShowReceived(Host: Player, Duration: number)
	if Host.Parent ~= Players or Duration <= 0 then
		return
	end

	RemoveReceived(Host)
	local Icon = TopbarPlus.new():setName("RealmInvite"):setOrder(RECEIVED_ORDER):setImage(INVITE_IMAGE)
	SetLabel(Icon, Host.DisplayName .. "'s realm")
	ReceivedIcons[Host] = Icon
	local AcceptIcon = TopbarPlus.new():oneClick()
	local DeclineIcon = TopbarPlus.new():oneClick()
	SetLabel(AcceptIcon, "Accept")
	SetLabel(DeclineIcon, "Decline")
	AcceptIcon:joinDropdown(Icon)
	DeclineIcon:joinDropdown(Icon)
	AcceptIcon.selected:Connect(function()
		Accept(Host)
	end)
	DeclineIcon.selected:Connect(function()
		Decline(Host)
	end)

	Icon:notify(Icon.selected)
	AlertController:Alert(Host.DisplayName .. " invited you to their Mental Realm! Answer in the top bar.", "Info", {
		Duration = ALERT_DURATION,
	})
	task.delay(Duration, function()
		if ReceivedIcons[Host] == Icon then
			RemoveReceived(Host)
		end
	end)
end

local function BindCharacter(Character: Model)
	Character:GetAttributeChangedSignal("InRealm"):Connect(UpdateAvailability)
	Character.AncestryChanged:Connect(UpdateAvailability)
	UpdateAvailability()
end

-- Creates the buttons once the topbar is ready. Returns the function that refreshes them after the realm editor,
-- which hides every other button, opens or closes.
function RealmInviteController:BindTopbar(Library: any): () -> ()
	TopbarPlus = Library
	InviteIcon = TopbarPlus.new():setName("RealmInvitePlayers"):setImage(INVITE_IMAGE)
	SetLabel(InviteIcon, "Invite")
	LocalizationController.Changed:Connect(function()
		SetLabel(InviteIcon, "Invite")
		if EmptyIcon then
			SetLabel(EmptyIcon, "No other players")
		end
	end)
	InviteIcon:getDropdown():SetAttribute("MaxIcons", MAX_ROWS)
	UpdateEmptyRow()

	for _, Guest in Players:GetPlayers() do
		AddPlayer(Guest)
	end
	Players.PlayerAdded:Connect(AddPlayer)

	RealmEditorController.AvailabilityChanged:Connect(UpdateAvailability)
	Player.CharacterAdded:Connect(BindCharacter)
	if Player.Character then
		BindCharacter(Player.Character)
	end
	UpdateAvailability()

	for _, Invite in Pending do
		ShowReceived(Invite.Host, Invite.ExpiresAt - os.clock())
	end
	table.clear(Pending)

	return UpdateAvailability
end

function RealmInviteController.KnitInit()
	AlertController = Knit.GetController("AlertController")
	LocalizationController = Knit.GetController("LocalizationController")
	RealmController = Knit.GetController("RealmController")
	RealmEditorController = Knit.GetController("RealmEditorController")
	RealmInviteService = Knit.GetService("RealmInviteService")
end

function RealmInviteController.KnitStart()
	Players.PlayerRemoving:Connect(RemovePlayer)
	RealmInviteService.Invited:Connect(function(Host: Player, Duration: number)
		if TopbarPlus then
			ShowReceived(Host, Duration)
		else
			table.insert(Pending, { Host = Host, ExpiresAt = os.clock() + Duration })
		end
	end)
end

return RealmInviteController
