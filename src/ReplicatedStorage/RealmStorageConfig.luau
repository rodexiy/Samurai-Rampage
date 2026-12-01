export type Dimensions = { Columns: number, Rows: number }

local RealmStorageConfig = {
	Range = 10,
	SimpleChest = { Columns = 6, Rows = 6 },
}

function RealmStorageConfig.GetDimensions(Asset: { Tab: string, Category: string, Name: string }): Dimensions?
	if Asset.Tab == "Utility" and Asset.Category == "Storage" and Asset.Name == "SimpleChest" then
		return RealmStorageConfig.SimpleChest
	end

	return nil
end

return RealmStorageConfig
