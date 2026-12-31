local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ClothingShopConfig = require(ReplicatedStorage.Shared.ClothingShopConfig)

local EquipmentService = Knit.CreateService({
	Name = "EquipmentService",
	Client = {},
})

local DataService
local ItemService
local RaceService

local EquipmentTypes = {
	"Head",
	"Face",
	"Torso",
	"Legs",
	"Back",
	"Eyes",
	"Waist",
	"Prosthetic",
	"Artifact",
}

EquipmentService.EquipmentTypes = EquipmentTypes

function EquipmentService:GetEquipmentModel(EquipmentName: string)
	return game.ReplicatedStorage.Assets.Equipables:FindFirstChild(EquipmentName, true)
end

function EquipmentService:SetEquipmentAttribute(Character: Model, Type: string, EquipmentName: string?)
	Character:SetAttribute(Type, EquipmentName)
	EquipmentService:CheckForMetal(Character)
end

function EquipmentService:CheckForMetal(Character: Model)
	local HasMetal = false
	for _, Type in EquipmentTypes do
		local EquipmentName = Character:GetAttribute(Type)
		if typeof(EquipmentName) ~= "string" then
			continue
		end

		local ItemData = ItemService:GetItemData(EquipmentName)
		if ItemData and ItemData.MetalArmor then
			HasMetal = true
			break
		end
	end

	Character:SetAttribute("HasMetalArmor", HasMetal)
end

-- Whether the player's race wears no shirt by default.
local function IsBareChested(Player: Player): boolean
	local Race = RaceService:GetRaceData(DataService:GetData(Player).Race)
	return Race ~= nil and Race.BareChested == true
end

local function IsShirtless(Player: Player): boolean
	local PlayerData = DataService:GetData(Player)
	return if IsBareChested(Player) then not PlayerData.WearsDefaultShirt else PlayerData.Shirtless
end

-- The clothes the player has for free by slot, some of them their race's own.
function EquipmentService:GetDefaults(Player: Player): { [string]: string }
	local Defaults = table.clone(ClothingShopConfig.Defaults)
	local Race = RaceService:GetRaceData(DataService:GetData(Player).Race)
	for Type, EquipmentName in Race and Race.DefaultClothes or {} do
		Defaults[Type] = EquipmentName
	end

	return Defaults
end

-- What the player wears in the slot when nothing is equipped there.
function EquipmentService:GetDefault(Player: Player, Type: string): string?
	if Type == "Torso" and IsShirtless(Player) then
		return nil
	end

	return EquipmentService:GetDefaults(Player)[Type]
end

-- Puts on the default clothes of the player's race, after it changed.
function EquipmentService:RefreshDefaults(Player: Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local Equipped = DataService:GetData(Player).Equipped
	for Type in ClothingShopConfig.Defaults do
		if not Equipped[Type] then
			EquipmentService:UnloadEquipment(Character, Type)
		end
	end
end

function EquipmentService:SetShirtless(Player: Player, Shirtless: boolean)
	local PlayerData = DataService:GetData(Player)
	-- Kept apart, so that the choice made as one race doesn't undress or dress the next.
	if IsBareChested(Player) then
		PlayerData.WearsDefaultShirt = not Shirtless
	else
		PlayerData.Shirtless = Shirtless
	end

	local Character = Player.Character
	if Character and not PlayerData.Equipped.Torso then
		EquipmentService:UnloadEquipment(Character, "Torso")
	end
end

function EquipmentService:UnloadEquipment(Character: Model, Type: string)
	EquipmentService:SetEquipmentAttribute(Character, Type, nil)

	local Player = Players:GetPlayerFromCharacter(Character)

	if Player then
		local PlayerData = DataService:GetData(Player)
		local Default = EquipmentService:GetDefault(Player, Type)
		if Default and not PlayerData.Equipped[Type] then
			EquipmentService:LoadEquipment(Character, Type, Default)
		end
	end
end

function EquipmentService:CheckForShirtOrPants(Character: Model)
	local Player = Players:GetPlayerFromCharacter(Character)

	if Player then
		local PlayerData = DataService:GetData(Player)
		for Type in ClothingShopConfig.Defaults do
			local Default = EquipmentService:GetDefault(Player, Type)
			if Default and not PlayerData.Equipped[Type] then
				EquipmentService:LoadEquipment(Character, Type, Default)
			end
		end
	end
end

function EquipmentService:LoadEquipment(Character: Model, Type: string, EquipmentName: string)
	local Player = Players:GetPlayerFromCharacter(Character)

	if Player then
		local PlayerData = DataService:GetData(Player)
		if PlayerData.Equipped[Type] then
			if Type == "Torso" then
				PlayerData.Shirtless = false
				PlayerData.WearsDefaultShirt = false
			end
			EquipmentService:UnloadEquipment(Character, Type)
		end
	end

	EquipmentService:SetEquipmentAttribute(Character, Type, EquipmentName)
end

function EquipmentService:LoadEquipmentFromCharacter(Character: Model)
	for _, Type in EquipmentTypes do
		local EquipmentName = Character:GetAttribute(Type)
		if not EquipmentName then
			continue
		end
		EquipmentService:LoadEquipment(Character, Type, EquipmentName)
	end
end

function EquipmentService:LoadEquipments(Player: Player)
	local PlayerData = DataService:GetData(Player)

	local Character = Player.Character
	if not Character then
		return
	end
	for Type, Equipment in PlayerData.Equipped do
		Character:SetAttribute(Type, Equipment)
	end

	EquipmentService:CheckForMetal(Character)
	EquipmentService:CheckForShirtOrPants(Character)
end

function EquipmentService.KnitInit()
	DataService = Knit.GetService("DataService")
	ItemService = Knit.GetService("ItemService")
	RaceService = Knit.GetService("RaceService")
end

function EquipmentService.KnitStart() end

return EquipmentService
