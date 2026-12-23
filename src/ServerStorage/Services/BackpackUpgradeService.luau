local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BackpackUpgradeConfig = require(ReplicatedStorage.Shared.BackpackUpgradeConfig)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)

type State = BackpackUpgradeConfig.State
type Session = { Merchant: Model, Character: Model }

local BackpackUpgradeService = Knit.CreateService({
	Name = "BackpackUpgradeService",
	Client = { Opened = Knit.CreateSignal() },
})

local INTERACTION_DISTANCE = 12
local Sessions: { [Player]: Session } = {}
local DataService
local DialogService
local InventoryGridService
local InventoryService
local LayerService

local function CanTrade(Player: Player, Session: Session): boolean
	local Character = Session.Character
	local Merchant = Session.Merchant
	local Root = Character.PrimaryPart
	return Player.Character == Character
		and Root ~= nil
		and not Character:GetAttribute("Died")
		and not Merchant:GetAttribute("Died")
		and Merchant:IsDescendantOf(workspace)
		and LayerService:CanInteract(Player, Merchant)
		and (Root.Position - Merchant:GetPivot().Position).Magnitude <= INTERACTION_DISTANCE
end

local function GetState(Player: Player): State?
	local Data = DataService:GetData(Player)
	if not Data then
		return nil
	end

	local Layout = InventoryGridService:GetLayout(Player)
	local Counts = {}
	local Upgrade = BackpackUpgradeConfig.Upgrades[Layout.Tier + 1]
	if Upgrade then
		for _, Requirement in Upgrade.Requirements do
			Counts[Requirement.Name] = InventoryStacks.Count(Data.Inventory, Requirement.Name)
		end
	end

	return { Tier = Layout.Tier, Counts = Counts, Revision = Layout.Revision }
end

function BackpackUpgradeService:Open(Player: Player, Merchant: Model?)
	local Character = Player.Character
	if not Character or not Merchant or not DialogService:IsTalkingTo(Player, Merchant) then
		return
	end

	local Session = { Merchant = Merchant, Character = Character }
	local State = if CanTrade(Player, Session) then GetState(Player) else nil
	if State then
		Sessions[Player] = Session
		self.Client.Opened:Fire(Player, State)
	end
end

function BackpackUpgradeService:Upgrade(Player: Player, ExpectedTier: number): State?
	local Session = Sessions[Player]
	if not Session or not CanTrade(Player, Session) then
		Sessions[Player] = nil
		return nil
	end

	local State = GetState(Player)
	if not State or State.Tier ~= ExpectedTier or not BackpackUpgradeConfig.CanUpgrade(State) then
		return State
	end

	local NextTier = State.Tier + 1
	if not InventoryGridService:SetBackpackTier(Player, NextTier) then
		return State
	end

	for _, Requirement in BackpackUpgradeConfig.Upgrades[NextTier].Requirements do
		InventoryService:RemoveItemFromPlayer(Player, Requirement.Name, Requirement.Amount, false, nil, true)
	end
	InventoryService:UpdateUI(Player, true)
	DataService:Checkpoint(Player)

	return GetState(Player)
end

function BackpackUpgradeService.Client:Upgrade(Player: Player, ExpectedTier: number): State?
	return self.Server:Upgrade(Player, ExpectedTier)
end

function BackpackUpgradeService.KnitInit()
	DataService = Knit.GetService("DataService")
	DialogService = Knit.GetService("DialogService")
	InventoryGridService = Knit.GetService("InventoryGridService")
	InventoryService = Knit.GetService("InventoryService")
	LayerService = Knit.GetService("LayerService")

	Players.PlayerRemoving:Connect(function(Player: Player)
		Sessions[Player] = nil
	end)
end

return BackpackUpgradeService
