local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Localization = require(ReplicatedStorage.Shared.Localization)

-- Shows the UI in the player's language (the Language setting). The rest of the code keeps writing
-- English on the labels: this controller swaps each text for its translation as it is written, and
-- again when the language changes. Nothing is watched while the game is played in English.
--
-- A label with the NoTranslate attribute is left alone, and so is everything under it. The speech
-- bubbles arrive from the server already translated (LocalizationService).
local LocalizationController = Knit.CreateController({ Name = "LocalizationController" })

type TextObject = TextLabel & TextButton & TextBox

-- The English text of a label and the translation put in its place, kept on the label itself so that
-- they follow its clones.
local SOURCE = "EnglishText"
local SHOWN = "ShownText"
local SKIP = "NoTranslate"
local TEXT_OBJECTS = "TextLabel, TextButton, TextBox"

local Player = Players.LocalPlayer
local Language = Localization.Source
local Watching = false
local Changed = Instance.new("BindableEvent")
-- Fires with the new language after the labels on the screen have changed.
LocalizationController.Changed = Changed.Event

local function IsTextObject(Object: Instance): boolean
	return Object:IsA("TextLabel") or Object:IsA("TextButton") or Object:IsA("TextBox")
end

-- What a player types in a box is theirs; only its placeholder is the game's.
local function GetProperty(Object: Instance): string
	return if Object:IsA("TextBox") then "PlaceholderText" else "Text"
end

local function IsSkipped(Object: Instance): boolean
	local Current: Instance? = Object
	while Current and Current ~= game do
		if Current:GetAttribute(SKIP) then
			return true
		end
		Current = Current.Parent
	end

	return false
end

local function Refresh(Object: TextObject)
	local Property = GetProperty(Object)
	local Text = (Object :: any)[Property] :: string
	local IsOurs = Text == Object:GetAttribute(SHOWN)
	local Source = if IsOurs then Object:GetAttribute(SOURCE) :: string else Text
	local Translated = Localization.Translate(Source, Language)
	if Translated == Source then
		if IsOurs then
			Object:SetAttribute(SHOWN, nil)
			Object:SetAttribute(SOURCE, nil)
		end
	else
		Object:SetAttribute(SOURCE, Source)
		Object:SetAttribute(SHOWN, Translated)
	end

	if Translated ~= Text then
		(Object :: any)[Property] = Translated
	end
end

local Watched: { [Instance]: RBXScriptConnection } = {}

local function Watch(Object: Instance)
	if Watched[Object] or not IsTextObject(Object) or IsSkipped(Object) then
		return
	end

	local Label = Object :: TextObject
	Watched[Object] = Label:GetPropertyChangedSignal(GetProperty(Label)):Connect(function()
		Refresh(Label)
	end)
	Refresh(Label)
end

local function Unwatch(Object: Instance)
	local Connection = Watched[Object]
	if Connection then
		Watched[Object] = nil
		Connection:Disconnect()
	end
end

local function StartWatching()
	Watching = true
	for _, Root in { Player:WaitForChild("PlayerGui"), workspace } do
		Root.DescendantAdded:Connect(Watch)
		Root.DescendantRemoving:Connect(Unwatch)
		for _, Object in Root:QueryDescendants(TEXT_OBJECTS) do
			Watch(Object)
		end
	end
end

local function UpdateLanguage()
	local New = Localization.GetLanguage(Player)
	if New == Language then
		return
	end

	Language = New
	if Watching then
		for Object in table.clone(Watched) do
			Refresh(Object :: TextObject)
		end
	else
		StartWatching()
	end
	Changed:Fire(Language)
end

function LocalizationController:GetLanguage(): string
	return Language
end

-- For code that needs the translated text before it is on a label, to measure or type it out.
function LocalizationController:Translate(Text: string): string
	return Localization.Translate(Text, Language)
end

function LocalizationController.KnitStart()
	Player:GetAttributeChangedSignal(Localization.Setting):Connect(UpdateLanguage)
	UpdateLanguage()
end

return LocalizationController
