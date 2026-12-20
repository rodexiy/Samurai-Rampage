local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES_ATTRIBUTE = "QuestNames"

return function(Registry: any)
	if RunService:IsServer() then
		local Knit = require(ReplicatedStorage.Packages.Knit)
		local QuestService = Knit.GetService("QuestService")
		script:SetAttribute(NAMES_ATTRIBUTE, HttpService:JSONEncode(QuestService:GetResettableQuestNames()))
	end

	local CachedNames: string?
	local EnumType = Registry.Cmdr.Util.MakeEnumType("quest", {})

	local function GetEnum(): any
		local Names = script:GetAttribute(NAMES_ATTRIBUTE)
		if typeof(Names) == "string" and Names ~= CachedNames then
			CachedNames = Names
			EnumType = Registry.Cmdr.Util.MakeEnumType("quest", HttpService:JSONDecode(Names))
		end
		return EnumType
	end

	Registry:RegisterType("quest", {
		Validate = function(Text: string): (boolean, string?)
			return GetEnum().Validate(Text)
		end,
		Autocomplete = function(Text: string): { string }
			return GetEnum().Autocomplete(Text)
		end,
		Parse = function(Text: string): string?
			return GetEnum().Parse(Text)
		end,
	})
end
