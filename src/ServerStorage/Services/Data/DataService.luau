local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local ServerStorage = game:GetService("ServerStorage")

local STUDIO_DATA_STORE_KEY = "Rampage Studio 2"
local LIVE_DATA_STORE_KEY = "LIVE GAME 00001"
local DataStoreKey = if RunService:IsStudio() then STUDIO_DATA_STORE_KEY else LIVE_DATA_STORE_KEY

local Knit = require(ReplicatedStorage.Packages.Knit)
local ProfileStore = require(ServerStorage.ServerAssets.Libraries.ProfileStore)
local PROFILE_TEMPLATE = require(ServerStorage.Services.Services.Data.ProfileTemplate)
local DeepCopy = require(ReplicatedStorage.Shared.Utils.DeepCopy)
local InventoryGrid = require(ReplicatedStorage.Shared.Utils.InventoryGrid)
local InventoryStacks = require(ReplicatedStorage.Shared.Utils.InventoryStacks)
local PlayerStore = ProfileStore.New(DataStoreKey, PROFILE_TEMPLATE)
local Profiles: { [Player]: typeof(PlayerStore:StartSessionAsync()) } = {}

local DataService = Knit.CreateService({
	Name = "DataService",
})

local GamepassService
local RemovedItemService

local Gifts = {}

function DataService:GetData(Player: Player)
	if not Profiles[Player] then
		return nil
	end
	return Profiles[Player].Data
end

function DataService:IsDataLoaded(Player: Player)
	return Profiles[Player] ~= nil
end

function DataService:ResetData(Player: Player)
	local profile = Profiles[Player]
	if not profile then
		return nil
	end

	local FreshData = DeepCopy(PROFILE_TEMPLATE)
	table.clear(profile.Data)

	for Key, Value in FreshData do
		profile.Data[Key] = Value
	end

	return profile.Data
end

local function processReceipt(receipt_info)
	local userId = receipt_info.PlayerId

	local player = Players:GetPlayerByUserId(userId)
	if player then
		local PlayerToGiftId = player:GetAttribute("PlayerToGift")

		if Gifts and Gifts[player.UserId] and Gifts[player.UserId].PlayerToGift then
			local recipientPlayer = Gifts[player.UserId].PlayerToGift
			GamepassService:GrantProduct(recipientPlayer, receipt_info.ProductId)
			Gifts[player.UserId] = nil
			return Enum.ProductPurchaseDecision.PurchaseGranted
		elseif PlayerToGiftId then
			local PlayerToGift = Players:GetPlayerByUserId(PlayerToGiftId)
			if PlayerToGift then
				local GamepassName = GamepassService:GetGamepassName(receipt_info.ProductId)
				local RealId
				if GamepassName then
					DataService:GetData(PlayerToGift).Gamepass[GamepassName] = true
					RealId = GamepassService:GetRealId(GamepassName)
				else
					local ProductName = GamepassService:GetProductName(receipt_info.ProductId)
					RealId = GamepassService:GetRealId(ProductName)
				end

				GamepassService:GrantProduct(PlayerToGift, RealId, player)
				player:SetAttribute("PlayerToGift", nil)
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
		else
			GamepassService:GrantProduct(player, receipt_info.ProductId)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end

local RenamedItems: { [string]: string } = {
	["Fish Coocked Meat"] = "Fish Cooked Meat",
	SamuraiChestplate = "CrimsonArmorChestplate",
	SamuraiLegplate = "CrimsonArmorLegplate",
	SamuraiHelmet = "CrimsonArmorHelmet",
}

local function RenameItems(Inventory: { { [string]: any } })
	for _, Item in Inventory do
		local NewName = RenamedItems[Item.Name]
		if NewName then
			-- Preserve the stack ID used by saved grid positions and hotbar slots.
			Item.Id = Item.Id or Item.Name
			Item.Name = NewName
		end
	end
end

local function MigrateRenamedItems(Data: { [string]: any })
	RenameItems(Data.Inventory)
	for _, Chest in Data.Realm.Storage do
		RenameItems(Chest.Inventory)
	end

	for _, Assignments in { Data.Hotbar, Data.Equipped } do
		for Slot, Name in Assignments do
			if RenamedItems[Name] then
				Assignments[Slot] = RenamedItems[Name]
			end
		end
	end
end

local function MigrateInventorySizes(Data: { [string]: any })
	for _, Item in Data.Inventory do
		InventoryStacks.ClearSize(Item)
	end
	Data.Backpack.Positions = InventoryGrid.SavePositions(Data.Backpack.Positions)

	for _, Chest in Data.Realm.Storage do
		for _, Item in Chest.Inventory do
			InventoryStacks.ClearSize(Item)
		end
		Chest.Positions = InventoryGrid.SavePositions(Chest.Positions or {})
	end
end

function DataService:LoadData(player)
	local profile = PlayerStore:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if profile ~= nil then
		profile:AddUserId(player.UserId) -- GDPR compliance
		local Reputation = profile.Data.Reputation
		if not profile.Data.HasNpcReputation or typeof(Reputation) ~= "number" or Reputation ~= Reputation then
			profile.Data.Reputation = PROFILE_TEMPLATE.Reputation
			profile.Data.HasNpcReputation = true
		end
		profile:Reconcile() -- Fill in missing variables from PROFILE_TEMPLATE (optional)
		MigrateRenamedItems(profile.Data)
		RemovedItemService:Migrate(profile.Data)
		MigrateInventorySizes(profile.Data)

		profile.OnSessionEnd:Connect(function()
			Profiles[player] = nil
			player:Kick(`Profile session end - Please rejoin`)
		end)

		if player.Parent == Players then
			Profiles[player] = profile
			print(`Profile loaded for {player.DisplayName}!`, profile.Data)
		else
			profile:EndSession()
		end
	else
		player:Kick(`Profile load fail - Please rejoin`)
	end
end

function DataService.Client.GiftSelection(_, Player: Player, OreName: string, PlayerToGift: Player)
	Gifts[Player.UserId] = {
		Player = Player,
		OreName = OreName,
		PlayerToGift = PlayerToGift,
	}
end

function DataService.ClearGift(PlayerID: number)
	Gifts[PlayerID] = nil
end

function DataService:Checkpoint(Player: Player): boolean
	local Profile = Profiles[Player]
	if not Profile or not Profile:IsActive() then
		return false
	end

	Profile:Save()
	return true
end

function DataService:SaveData(Player: Player)
	local profile = Profiles[Player]
	if profile ~= nil then
		profile:EndSession()
	end
end

function DataService.KnitInit()
	MarketplaceService.ProcessReceipt = processReceipt
	GamepassService = Knit.GetService("GamepassService")
	RemovedItemService = Knit.GetService("RemovedItemService")
end

return DataService
