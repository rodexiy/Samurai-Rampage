-- Indoor acoustic probe settings and categories for sound templates.
export type Rule = { Category: string, Words: { string } }

local AudioConfig = {}

AudioConfig.DefaultCategory = "Effect"
AudioConfig.LoopedCategory = "Ambience"
-- Sounds with this AudioCategory attribute keep playing through the old Sound object.
AudioConfig.NativeCategory = "Native"

-- Indoor probe: a roof check above and a ring of rays around the position.
AudioConfig.Probe = {
	RoofDistance = 60,
	WallDistance = 80,
	WallRays = 12,
	-- Share of wall rays that must hit beneath a roof for the area to count as indoor.
	EnclosedRatio = 0.5,
}

-- Picks a category from a sound's name (or its folder's name). The first rule with a word
-- found in the name wins, so more specific rules come first. Words are matched in lowercase.
AudioConfig.Rules = {
	{ Category = "Footstep", Words = { "footstep", "hoof", "running", "jumping", "landing" } },
	{ Category = "Thunder", Words = { "thunder", "lightning", "tsunami" } },
	{ Category = "Gunshot", Words = { "gunshot", "tanegashimashot" } },
	{ Category = "Signal", Words = { "whistle" } },
	{ Category = "Weather", Words = { "rain", "wind", "storm" } },
	{ Category = "Ambience", Words = { "ambience", "torch", "river", "ocean", "forest", "creak", "seagull", "waterfall", "campfire" } },
	{ Category = "Impact", Words = { "impact", "hit", "kick", "break", "fall", "chop", "pickaxe", "ragdoll", "deflect", "block", "parry", "posture" } },
	{ Category = "Magic", Words = { "skill", "artifact", "flame", "fire", "molten", "kitsune", "shapeshift", "ego", "devspec", "slashcut" } },
	{ Category = "Weapon", Words = { "swing", "woosh", "slash", "equip", "draw", "sheath", "roll", "dodge", "kanji", "bow", "arrow", "tanegashima", "combat" } },
	{ Category = "Voice", Words = { "enemy", "detected", "animal", "voice", "scream", "growl" } },
	{ Category = "Interaction", Words = { "door", "coin", "eat", "chest", "reward", "levelup", "obtained", "item", "realm" } },
} :: { Rule }

local function MatchName(Name: string): string?
	local Lower = string.lower(Name)
	for _, Rule in AudioConfig.Rules do
		for _, Word in Rule.Words do
			if string.find(Lower, Word, 1, true) then
				return Rule.Category
			end
		end
	end

	return nil
end

local function GetExplicit(Sound: Instance): string?
	local Explicit = Sound:GetAttribute("AudioCategory")

	return if typeof(Explicit) == "string" then Explicit else nil
end

-- Category of a sound playing in the world: its AudioCategory attribute, then its name,
-- then its parent's name. Looping sounds default to ambience.
function AudioConfig.GetCategory(Sound: Sound): string
	local Explicit = GetExplicit(Sound)
	if Explicit then
		return Explicit
	end

	local Parent = Sound.Parent
	local Matched = MatchName(Sound.Name) or (Parent and MatchName(Parent.Name))
	if Matched then
		return Matched
	end

	return if Sound.Looped then AudioConfig.LoopedCategory else AudioConfig.DefaultCategory
end

-- Category of a template sound, such as one in SoundService: checks the template's name and
-- then each folder above it, so "Combat/Hit/Hit2" is an impact. Copy it onto clones.
function AudioConfig.GetTemplateCategory(Template: Sound): string
	local Explicit = GetExplicit(Template)
	if Explicit then
		return Explicit
	end

	local Current: Instance? = Template
	while Current and Current.Parent and Current.Parent ~= game do
		local Matched = MatchName(Current.Name)
		if Matched then
			return Matched
		end

		Current = Current.Parent
	end

	return if Template.Looped then AudioConfig.LoopedCategory else AudioConfig.DefaultCategory
end

return AudioConfig
