local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)

return function(Registry: any)
	local Names = { HorseConfig.DefaultCoat }
	for _, Coat in HorseConfig.Coats do
		table.insert(Names, Coat.Name)
	end

	Registry:RegisterType("horseCoat", Registry.Cmdr.Util.MakeEnumType("horse coat", Names))
end
