local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Localization = require(ReplicatedStorage.Shared.Localization)

-- Writes what NPCs say in the language of the player who hears it. The lines live here on the server,
-- in LocalizationService/<Language>/*, each a table from the English template to its translation.
--
-- A translated template keeps the {Placeholders} of the English one, in any order and as often as it
-- needs, and can also pick a word by someone's gender: {N?ele|ela}, or {Me?obrigado|obrigada} for the
-- one speaking. The values themselves (a trade, a direction, an item) are translated too; a value
-- that changes with the gender of its person is written {?padeiro|padeira}. In Portuguese a value may
-- start with its article, which joins the preposition written before the placeholder ("em {N.Workplace}"
-- becomes "nos arrozais").
local LocalizationService = Knit.CreateService({
	Name = "LocalizationService",
	Client = {},
})

export type Values = { [string]: string }

-- Joins two templates into one line; each is translated on its own.
LocalizationService.Joint = "\31"

-- Portuguese prepositions joined with the article that follows them.
local Contractions: { [string]: { [string]: string } } = {
	de = { o = "do", a = "da", os = "dos", as = "das" },
	em = { o = "no", a = "na", os = "nos", as = "nas" },
	a = { o = "ao", a = "à", os = "aos", as = "às" },
	por = { o = "pelo", a = "pela", os = "pelos", as = "pelas" },
}

local Dictionaries: { [string]: Localization.Dictionary } = {}

local function GetDictionary(Language: string): Localization.Dictionary
	local Existing = Dictionaries[Language]
	if Existing then
		return Existing
	end

	local Merged: Localization.Dictionary = {}
	local Folder = script:FindFirstChild(Language)
	for _, Module in if Folder then Folder:GetChildren() else {} do
		for Key, Text in (require :: any)(Module) :: Localization.Dictionary do
			Merged[Key] = Text
		end
	end

	Dictionaries[Language] = Merged
	return Merged
end

local function IsWoman(Person: string, Values: Values?): boolean
	if not Values then
		return false
	end
	return Values[Person .. ".Gender"] == "Female" or Values[Person .. ".He"] == "she"
end

-- {N?ele|ela}: the first word for a man, the second for a woman.
local function PickGenders(Text: string, Values: Values?): string
	return (Text:gsub("{([%w%.]+)%?([^|{}]*)|([^{}]*)}", function(Person: string, Man: string, Woman: string): string
		return if IsWoman(Person, Values) then Woman else Man
	end))
end

function LocalizationService:GetLanguage(Player: Player): string
	return Localization.GetLanguage(Player)
end

-- A single word or phrase: a trade, a direction, an item, a header. Names come back as they are.
-- Gender is that of the person it speaks of.
function LocalizationService:Word(Language: string, Text: string, Gender: string?): string
	if Language == Localization.Source then
		return Text
	end

	local Word = GetDictionary(Language)[Text] or Localization.Translate(Text, Language)
	return (Word:gsub("{%?([^|{}]*)|([^{}]*)}", if Gender == "Female" then "%2" else "%1"))
end

-- Value, already in Language, as it goes after Preposition: the preposition with the value's article
-- joined to it, and the rest of the value. Nil when the two don't join.
function LocalizationService:Join(Language: string, Preposition: string, Value: string): string?
	local Forms = if Language == "Portuguese" then Contractions[Preposition:lower()] else nil
	local Article, Rest = Value:match("^(%a+) (.+)$")
	local Joined = Forms and Article and Forms[Article]
	if not Joined then
		return nil
	end

	local IsCapital = Preposition:sub(1, 1) ~= Preposition:sub(1, 1):lower()
	return (if IsCapital then Localization.Capitalize(Joined) else Joined) .. " " .. Rest
end

-- The template a line is written from in Language; its {Placeholders} are still to be filled in.
function LocalizationService:Template(Language: string, Text: string, Values: Values?): string
	local Parts = string.split(Text, LocalizationService.Joint)
	if Language ~= Localization.Source then
		local Dictionary = GetDictionary(Language)
		for Index, Part in Parts do
			Parts[Index] = PickGenders(Dictionary[Part] or Part, Values)
		end
	end

	return table.concat(Parts)
end

return LocalizationService
