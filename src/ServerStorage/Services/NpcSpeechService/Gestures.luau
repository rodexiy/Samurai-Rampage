-- The gesture that goes with a line: read from its stage directions ("*bows* Welcome, {Sir}."), in the
-- English text the line was written in. Each name is an emote of ReplicatedStorage.Assets.Animations.Emotes.
local Gestures = {}

type Rule = { Gesture: string, Words: { string } }

-- The word that comes first in the stage direction decides; %f[%a] and %f[%A] are where a word starts and ends.
local Rules: { Rule } = {
	{ Gesture = "Kneel", Words = { "%f[%a]kneels?%f[%A]" } },
	{ Gesture = "Bow", Words = { "%f[%a]bows?%f[%A]" } },
	{ Gesture = "NodYes", Words = { "%f[%a]nods?%f[%A]" } },
	{ Gesture = "NodNo", Words = { "%f[%a]shakes? %a*%s?head" } },
	{ Gesture = "Laugh", Words = { "%f[%a]laugh", "%f[%a]giggl", "%f[%a]chuckl" } },
	{ Gesture = "Cry", Words = { "%f[%a]tears%f[%A]", "%f[%a]sobs?%f[%A]", "%f[%a]weeps?%f[%A]", "wipes eyes", "eyes wet", "eyes fill" } },
	{
		Gesture = "Shy",
		Words = {
			"%f[%a]blush", "%f[%a]flushe", "hides face", "covers face", "hides a smile", "red%-faced", "bright red",
			"goes red", "red to the ears", "crimson", "looks away, smiling", "smiles at the ground",
		},
	},
	{ Gesture = "GetCoin", Words = { "clutches the coins", "pockets it", "takes it quickly", "then takes it" } },
	{
		Gesture = "GiveCoin",
		Words = {
			"offers coin", "%f[%a]hands over", "%f[%a]hands %a+ over", "presses .*coin", "holds out .*coin",
			"counts out", "slides coins", "drops? .*coin",
		},
	},
}
-- What makes a bow a deep one.
local DeepWords = { "deep", "%f[%a]low", "waist", "to the ground", "holds the bow", "holds it", "forehead" }

local Cache: { [string]: string | false } = {}

local function Contains(Direction: string, Words: { string }): boolean
	for _, Word in Words do
		if Direction:find(Word) then
			return true
		end
	end
	return false
end

local function Read(Direction: string): string?
	if Direction:find("doesn't") then
		return nil
	end
	-- "acknowledges the bow with the barest nod"
	if Direction:find("%f[%a]nod%f[%A]") then
		return "NodYes"
	end

	local First: string? = nil
	local FirstAt = math.huge
	for _, Rule in Rules do
		for _, Word in Rule.Words do
			local At = Direction:find(Word)
			if At and At < FirstAt then
				First, FirstAt = Rule.Gesture, At
			end
		end
	end

	return if First == "Bow" and Contains(Direction, DeepWords) then "BowDeep" else First
end

-- The gesture of the line's first stage direction that has one.
function Gestures.FromText(Text: string): string?
	local Known = Cache[Text]
	if Known ~= nil then
		return Known or nil
	end

	local Found: string? = nil
	for Direction in Text:gmatch("%*([^%*]+)%*") do
		Found = Read(Direction:lower())
		if Found then
			break
		end
	end
	Cache[Text] = Found or false
	return Found
end

return Gestures
