local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnemyCatalog = require(ReplicatedStorage.Shared.EnemyCatalog)

-- Enemy names that start with the typed text, ignoring case.
local function FindMatches(Text: string): { string }
	local Matches = {}
	local Lower = string.lower(Text)
	for _, Name in EnemyCatalog.Names do
		if string.sub(string.lower(Name), 1, #Lower) == Lower then
			table.insert(Matches, Name)
		end
	end

	return Matches
end

local function FindEnemy(Text: string): string?
	for _, Name in EnemyCatalog.Names do
		if string.lower(Name) == string.lower(Text) then
			return Name
		end
	end

	local Matches = FindMatches(Text)

	return if #Matches == 1 then Matches[1] else nil
end

local EnemyType = {
	DisplayName = "Enemy",
	Validate = function(Text: string): (boolean, string?)
		return FindEnemy(Text) ~= nil, `Unknown enemy. Options: {table.concat(EnemyCatalog.Names, ", ")}`
	end,
	Autocomplete = function(Text: string): { string }
		return FindMatches(Text)
	end,
	Parse = function(Text: string): string?
		return FindEnemy(Text)
	end,
}

return {
	Name = "spawn-enemy",
	Aliases = { "enemy", "spawnenemy" },
	Description = "Spawns enemies with their AI in front of you.",
	Group = "Admin",
	Args = {
		{
			Type = EnemyType,
			Name = "enemy",
			Description = "Which enemy to spawn.",
		},
		{
			Type = "integer",
			Name = "amount",
			Description = "How many to spawn (1-20). Defaults to 1.",
			Optional = true,
			Default = 1,
		},
	},
}
