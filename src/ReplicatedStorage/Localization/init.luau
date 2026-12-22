local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

-- The game's own translations. English is what the code and the UI are written in, and every other
-- language is a table from the English text to its translation (Localization/<Language>). A text with
-- no translation stays in English.
--
-- A key can hold {1}, {2}... for the parts the game fills in ("Deliver to {1}"); they match any text,
-- which is translated in turn. A text in capitals finds the entry written normally, and a text of
-- several lines is translated line by line when it has no entry of its own.
-- What NPCs say is translated on the server instead (LocalizationService).
export type Dictionary = { [string]: string }
type Pattern = { Match: string, Result: string, Weight: number }
type Loaded = {
	Exact: Dictionary,
	Upper: Dictionary,
	Patterns: { Pattern },
	UpperPatterns: { Pattern },
	Cache: Dictionary,
	Cached: number,
}

local Localization = {}

Localization.Source = "English"
Localization.Setting = "Language"

local CACHE_LIMIT = 3000
-- The accented letters string.upper leaves alone.
local ACCENTS = {
	["á"] = "Á", ["à"] = "À", ["â"] = "Â", ["ã"] = "Ã", ["é"] = "É", ["ê"] = "Ê", ["í"] = "Í",
	["ó"] = "Ó", ["ô"] = "Ô", ["õ"] = "Õ", ["ú"] = "Ú", ["ü"] = "Ü", ["ç"] = "Ç", ["ō"] = "Ō", ["ū"] = "Ū",
}
-- What the Auto setting picks for each Roblox locale ("pt-br", "ja-jp").
local LOCALES = { pt = "Portuguese", ja = "Japanese" }

local Languages: { [string]: Loaded } = {}

function Localization.Upper(Text: string): string
	return (string.upper(Text):gsub("[\xC3\xC5][\x80-\xBF]", ACCENTS))
end

function Localization.Capitalize(Text: string): string
	local First = Text:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
	return Localization.Upper(First) .. Text:sub(#First + 1)
end

local function ToPattern(Key: string, Result: string): Pattern
	local Escaped = Key:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	local Match, Holes = Escaped:gsub("{%d}", "(.+)")
	return { Match = "^" .. Match .. "$", Result = Result, Weight = #Key - Holes * 3 }
end

-- The most specific pattern is tried first.
local function ByWeight(A: Pattern, B: Pattern): boolean
	return if A.Weight == B.Weight then A.Match < B.Match else A.Weight > B.Weight
end

local function Load(Language: string): Loaded?
	if Languages[Language] then
		return Languages[Language]
	end

	local Module = script:FindFirstChild(Language) :: ModuleScript?
	if not Module then
		return nil
	end

	local Created: Loaded = {
		Exact = {},
		Upper = {},
		Patterns = {},
		UpperPatterns = {},
		Cache = {},
		Cached = 0,
	}
	for Key, Result in (require :: any)(Module) :: Dictionary do
		if Key:find("{%d}") then
			table.insert(Created.Patterns, ToPattern(Key, Result))
			table.insert(Created.UpperPatterns, ToPattern(string.upper(Key), Localization.Upper(Result)))
		else
			Created.Exact[Key] = Result
			Created.Upper[string.upper(Key)] = Localization.Upper(Result)
		end
	end
	table.sort(Created.Patterns, ByWeight)
	table.sort(Created.UpperPatterns, ByWeight)

	Languages[Language] = Created
	return Created
end

local function MatchPattern(Patterns: { Pattern }, Text: string, Language: string): string?
	for _, Pattern in Patterns do
		local Parts = { Text:match(Pattern.Match) }
		if #Parts > 0 then
			return (Pattern.Result:gsub("{(%d)}", function(Index: string): string
				return Localization.Translate(Parts[tonumber(Index) :: number] or "", Language)
			end))
		end
	end

	return nil
end

local function TranslateLines(Text: string, Language: string): string
	local Lines = string.split(Text, "\n")
	for Index, Line in Lines do
		Lines[Index] = Localization.Translate(Line, Language)
	end

	return table.concat(Lines, "\n")
end

local function Find(Loaded: Loaded, Text: string, Language: string): string
	local Exact = Loaded.Exact[Text]
	if Exact then
		return Exact
	end

	-- Spaces around a text are part of the layout, not of the entry.
	local Before, Trimmed, After = Text:match("^(%s*)(.-)(%s*)$")
	if Trimmed ~= Text then
		return Before .. Localization.Translate(Trimmed, Language) .. After
	end

	local IsUpper = string.upper(Text) == Text
	local Found = if IsUpper then Loaded.Upper[Text] else nil
	Found = Found or MatchPattern(Loaded.Patterns, Text, Language)
	if not Found and IsUpper then
		Found = MatchPattern(Loaded.UpperPatterns, Text, Language)
	end

	return Found or (if Text:find("\n") then TranslateLines(Text, Language) else Text)
end

-- Text in the given language, or as it is when there is no translation for it.
function Localization.Translate(Text: string, Language: string): string
	if Language == Localization.Source or not Text:find("%a") then
		return Text
	end

	local Loaded = Load(Language)
	if not Loaded then
		return Text
	end

	local Cached = Loaded.Cache[Text]
	if Cached then
		return Cached
	end

	local Result = Find(Loaded, Text, Language)
	if Loaded.Cached >= CACHE_LIMIT then
		table.clear(Loaded.Cache)
		Loaded.Cached = 0
	end
	Loaded.Cache[Text] = Result
	Loaded.Cached += 1
	return Result
end

-- The language the player reads the game in: the one picked in the settings, or their Roblox one.
function Localization.GetLanguage(Player: Player): string
	local Choice = SettingsConfig.Read(Player, Localization.Setting) :: string
	if Choice ~= "Auto" then
		return Choice
	end

	return LOCALES[Player.LocaleId:sub(1, 2):lower()] or Localization.Source
end

return Localization
