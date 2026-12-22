local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryHotbarSlots = {}

function InventoryHotbarSlots.IsValidIndex(Index: any): boolean
	return typeof(Index) == "number" and Index >= 0 and Index <= 9 and Index % 1 == 0
end

function InventoryHotbarSlots.GetToolTemplate(Item: { [string]: any }): Tool?
	local Tools = ReplicatedStorage.Assets.Tools
	local Tool = Tools:FindFirstChild(Item.Name)
	if not Tool and typeof(Item.ToolAssetName) == "string" then
		Tool = Tools:FindFirstChild(Item.ToolAssetName)
	end

	if Tool and Tool:IsA("Tool") then
		return Tool
	end

	return nil
end

function InventoryHotbarSlots.Accepts(Item: { [string]: any }?): boolean
	if not Item or typeof(Item.Name) ~= "string" or Item.Class == "Weapon" or Item.Class == "Equipable"
		or Item.Class == "Stance" or Item.Type == "Ammunition" or Item.Type == "Bow" or Item.Type == "Trinket" then
		return false
	end

	return Item.Class == "Skill" or (Item.Class == "Usable" and Item.Type == "Placeable")
		or InventoryHotbarSlots.GetToolTemplate(Item) ~= nil
end

return InventoryHotbarSlots
