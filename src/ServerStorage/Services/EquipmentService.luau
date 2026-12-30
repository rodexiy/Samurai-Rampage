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

-- What the player wears in the slot when nothing is equipped there.
function EquipmentService:GetDefault(Player: Player, Type: string): string?
	if Type == "Torso" and DataService:GetData(Player).Shirtless then
		return nil
	end

	return ClothingShopConfig.Defaults[Type]
end

function EquipmentService:SetShirtless(Player: Player, Shirtless: boolean)
	local PlayerData = DataService:GetData(Player)
	PlayerData.Shirtless = Shirtless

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
end

function EquipmentService.KnitStart() end

return EquipmentService
