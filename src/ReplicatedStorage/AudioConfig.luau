-- How 3D audio reacts to where it plays and to what it is.
-- Reverb, occlusion and nearby reflections come from Roblox's acoustic simulation
-- (SoundService.AcousticSimulationEnabled). On top of it, sounds in the open get a late echo
-- rolling back from far hills, which the simulation can't hear; each sound's category says how
-- loud that echo is.
export type EffectProperties = { [string]: any }
export type Environment = {
	-- AudioEcho properties, or nil for no added echo.
	Echo: EffectProperties?,
}
export type Category = {
	-- dB added to the environment's echo wet level, or false for no echo.
	Echo: number | false,
}
export type Rule = { Category: string, Words: { string } }

local AudioConfig = {}

AudioConfig.DefaultCategory = "Effect"
AudioConfig.LoopedCategory = "Ambience"
-- Sounds with this AudioCategory attribute keep playing through the old Sound object.
AudioConfig.NativeCategory = "Native"

-- Surroundings probe around the sound: a roof check above and a ring of rays around it.
AudioConfig.Probe = {
	-- Raised from the sound's position so sounds at the feet don't hit the floor.
	Height = 2,
	RoofDistance = 60,
	WallDistance = 80,
	WallRays = 12,
	-- Share of ring rays that must hit for the place to count as enclosed.
	EnclosedRatio = 0.5,
	-- Most ring rays a place may have hitting buildings and still count as open field. Terrain
	-- (hills, cliffs) doesn't count: that is what sends the echo back. Streets and squares
	-- between buildings fail this, so they get no added echo.
	OpenRatio = 0.2,
	-- Results are shared by sounds in the same cell for a few seconds.
	CellSize = 6,
	CacheTime = 4,
}

-- Added echo for each kind of place. Levels are in dB. Under a roof, between walls or among
-- buildings the simulation already reflects sound off the real geometry, so nothing is added.
AudioConfig.Environments = {
	Indoor = {},
	Enclosed = {},
	Open = {
		Echo = { DelayTime = 0.55, Feedback = 0.3, DryLevel = 0, WetLevel = -10 },
	},
} :: { [string]: Environment }

AudioConfig.Categories = {
	-- Only loud sounds that carry far are heard coming back from distant hills.
	Gunshot = { Echo = 4 },
	Thunder = { Echo = 2 },
	-- A whistle or a shout meant to be heard far away.
	Signal = { Echo = 0 },
	-- Everything else only gets the acoustic simulation.
	Impact = { Echo = false },
	Magic = { Echo = false },
	Voice = { Echo = false },
	Weapon = { Echo = false },
	Effect = { Echo = false },
	Interaction = { Echo = false },
	Footstep = { Echo = false },
	Ambience = { Echo = false },
	Weather = { Echo = false },
} :: { [string]: Category }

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
