-- Recovery rates are fractions of MaxPosture removed per second. Delays are in seconds.
-- NPCs inherit these fields individually. Override Posture on the enemy or on a single life.
-- Example in AIService/Configs: Posture = { Max = 150, Recovery = 0.07, RecoveryDelay = 3.5 }
-- Omit Max to keep the usual equipment and Resistance calculation. Zero disables a rate or delay.
local PostureConfig = {}

PostureConfig.Player = {
	Recovery = 0.07,
	BlockRecovery = 0.12,
	RunRecovery = 0.03,
	OutOfCombatRecovery = 0.25,
	DodgeRecovery = 5, -- Flat points, once per successful roll.

	RecoveryDelay = 4, -- After taking damage.
	BlockDelay = 3.5,
	ParryDelay = 2,
	AttackDelay = 2.5,
	SkillDelay = 3,
	RollDelay = 2,
}

PostureConfig.NPC = {
	Recovery = 0.04,
	BlockRecovery = 0.07,
	RunRecovery = 0.02,
	OutOfCombatRecovery = 0.25,
	DodgeRecovery = 5,

	RecoveryDelay = 5,
	BlockDelay = 4,
	ParryDelay = 2.5,
	AttackDelay = 3,
	SkillDelay = 3.5,
	RollDelay = 2.5,
}

export type Settings = typeof(PostureConfig.NPC) & { Max: number? }
type Overrides = { [string]: number }

local function Apply(Settings: Overrides, Custom: Overrides?)
	if not Custom then
		return
	end

	for Field, Value in Custom do
		if (Field == "Max" or PostureConfig.NPC[Field] ~= nil)
			and typeof(Value) == "number" and Value >= 0 and Value < math.huge
			and (Field ~= "Max" or Value > 0) then
			Settings[Field] = Value
		else
			warn("Invalid NPC posture setting", Field, Value)
		end
	end
end

function PostureConfig.ForNPC(Enemy: Overrides?, Life: Overrides?): Settings
	local Settings = table.clone(PostureConfig.NPC)
	Apply(Settings, Enemy)
	Apply(Settings, Life)
	return Settings
end

return PostureConfig
