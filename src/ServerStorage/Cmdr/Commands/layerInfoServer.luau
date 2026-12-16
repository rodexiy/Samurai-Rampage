local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local MAX_LISTED = 25

local function Describe(Title: string, Items: { Instance }): string
	local Names: { string } = {}
	for Index, Item in Items do
		if Index > MAX_LISTED then
			table.insert(Names, string.format("... and %d more", #Items - MAX_LISTED))
			break
		end
		table.insert(Names, if Item:IsA("Player") then Item.Name else Item:GetFullName())
	end

	return string.format("%s (%d): %s", Title, #Items, if #Names > 0 then table.concat(Names, ", ") else "none")
end

return function(_Context: { Executor: Player }, LayerId: number): string
	if typeof(LayerId) ~= "number" or LayerId ~= LayerId then
		return "Layer ID must be a number."
	end

	local LayerService = Knit.GetService("LayerService")
	local Info = LayerService:GetLayerInfo(LayerId)
	if not Info then
		return string.format("Layer %d does not exist. Use list-layers to see the active ones.", LayerId)
	end

	return table.concat({
		string.format("Layer %d (%s)%s", Info.Id, Info.Name, if Info.Permanent then ", permanent" else ""),
		Describe("Players", Info.Players),
		Describe("Entities", Info.Entities),
		Describe("Hidden shared NPCs", Info.HiddenShared),
	}, "\n")
end
