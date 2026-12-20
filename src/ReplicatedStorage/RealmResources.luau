local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Items = require(ReplicatedStorage.Shared.Index.Items)

local RealmResources = {}

export type Cost = { [string]: number }

function RealmResources.IsTutorialChest(Asset: PVInstance, Player: Player): boolean
	return Asset.Name == "SimpleChest" and Player:GetAttribute("ShrineOfferingStage") == "Build"
		and Asset == ReplicatedStorage.Assets.RealmAssets.Utility.Storage.SimpleChest
end

function RealmResources.GetCost(Asset: PVInstance, Player: Player?): Cost?
	local Cost = {}
	for Attribute, Amount in Asset:GetAttributes() do
		local Name = string.match(Attribute, "^Cost_(.+)$")
		if Name then
			Cost[Name] = Amount
		end
	end

	if not RealmResources.IsValid(Cost) then
		return nil
	end

	return if Player and RealmResources.IsTutorialChest(Asset, Player) then {} else Cost
end

function RealmResources.IsValid(Cost: any): boolean
	if typeof(Cost) ~= "table" then
		return false
	end
	for Name, Amount in Cost do
		local Item = Items[Name]
		if not Item or Item.Class ~= "Resource" or typeof(Amount) ~= "number" or Amount ~= Amount
			or Amount <= 0 or Amount >= math.huge or Amount % 1 ~= 0 then
			return false
		end
	end

	return true
end

function RealmResources.GetNames(Cost: Cost): { string }
	local Names = {}
	for Name in Cost do
		table.insert(Names, Name)
	end
	table.sort(Names)

	return Names
end

return RealmResources
