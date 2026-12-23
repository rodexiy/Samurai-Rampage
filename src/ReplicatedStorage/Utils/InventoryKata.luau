local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Index.Items)

export type Loadout = { Used: number, SlotCosts: { [string]: number } }

local InventoryKata = {
	Capacity = 10,
}

function InventoryKata.GetCost(Name: string): number
	local Item = Items[Name]
	return if Item and Item.Class == "Skill" then Item.KataCost or 1 else 0
end

function InventoryKata.GetLoadout(Hotbar: { [string]: string }): Loadout
	local Used = 0
	local SlotCosts = {}
	for Slot, Name in Hotbar do
		local Cost = InventoryKata.GetCost(Name)
		if Cost > 0 then
			SlotCosts[Slot] = Cost
			Used += Cost
		end
	end

	return { Used = Used, SlotCosts = SlotCosts }
end

function InventoryKata.Project(
	Loadout: Loadout,
	Assignments: { [string]: string },
	Name: string,
	Id: string,
	Index: number?
): number
	local Used = Loadout.Used + InventoryKata.GetCost(Name)
	local Target = if Index ~= nil then tostring(Index) else nil
	for Slot, Cost in Loadout.SlotCosts do
		if Slot == Target or Assignments[Slot] == Id then
			Used -= Cost
		end
	end

	return Used
end

function InventoryKata.CanAssign(Used: number, Projected: number): boolean
	return Projected <= InventoryKata.Capacity or Projected <= Used
end

return InventoryKata
