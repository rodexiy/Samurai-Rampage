local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Who an AI in a fight should be fighting, shared by the Runners. Of everyone it could go after, the
-- one that is the most trouble right now: hitting it lately, close, sword in hand, in the middle of a
-- swing. Someone who backed off or went down matters less than whoever is still striking, and the
-- current target is kept unless another is clearly worse, so the AI doesn't dither between two.
local ThreatService = Knit.CreateService({
	Name = "ThreatService",
	Client = {},
})

type Pain = { Amount: number, Time: number }

local CheckSeconds = 0.4

-- What each blow landed on the AI counts for, up to MaxPain; it halves every PainHalfLife seconds.
local BlowPain = 14
local MaxPain = 50
local PainHalfLife = 4

-- Counted in full right next to the AI, and not at all this far away.
local NearThreat = 40
local NearRadius = 45

local ArmedThreat = 15
local SwingThreat = 10
local SwingRadius = 14
local DownedThreat = -80
local CurrentThreat = 15

local Pains: { [Model]: { [Model]: Pain } } = {}
local NextChecks: { [Model]: number } = {}

local DamageService

local function GetPain(Character: Model, Attacker: Model): number
	local Kept = Pains[Character]
	local Pain = Kept and Kept[Attacker]
	return if Pain then Pain.Amount * 0.5 ^ ((os.clock() - Pain.Time) / PainHalfLife) else 0
end

local function IsArmed(Character: Model): boolean
	return Character:GetAttribute("WeaponEquipped") == true or Character:GetAttribute("BowEquipped") == true
end

local function GetThreat(Character: Model, Other: Model): number
	local Distance = (Other:GetPivot().Position - Character:GetPivot().Position).Magnitude
	local Threat = GetPain(Character, Other) + NearThreat * (1 - math.min(1, Distance / NearRadius))
	if Other:GetAttribute("Downed") then
		Threat += DownedThreat
	end
	if IsArmed(Other) then
		Threat += ArmedThreat
	end
	if Other:GetAttribute("Attack") and Distance <= SwingRadius then
		Threat += SwingThreat
	end
	return Threat
end

-- The target Character should go on with: Current, or one of GetCandidates' that is worse trouble. It
-- looks around only every CheckSeconds, so Runners may call it on every tick.
function ThreatService:Pick(Character: Model, Current: Model, GetCandidates: () -> { Model }): Model
	local Now = os.clock()
	if Now < (NextChecks[Character] or 0) then
		return Current
	end
	NextChecks[Character] = Now + CheckSeconds

	local Worst = Current
	local WorstThreat = GetThreat(Character, Current) + CurrentThreat
	for _, Candidate in GetCandidates() do
		local Threat = if Candidate ~= Current then GetThreat(Character, Candidate) else -math.huge
		if Threat > WorstThreat then
			Worst, WorstThreat = Candidate, Threat
		end
	end
	return Worst
end

local function OnDamaged(Character: Model, Attacker: Model?)
	if not Attacker or Attacker == Character or not Character:GetAttribute("IsAI") then
		return
	end

	local Kept = Pains[Character]
	if not Kept then
		Kept = {}
		Pains[Character] = Kept
		Character.Destroying:Connect(function()
			Pains[Character] = nil
			NextChecks[Character] = nil
		end)
	end

	local Amount = math.min(MaxPain, GetPain(Character, Attacker) + BlowPain)
	for Other in Kept do
		if not Other:IsDescendantOf(workspace) then
			Kept[Other] = nil
		end
	end
	Kept[Attacker] = { Amount = Amount, Time = os.clock() }
end

function ThreatService.KnitInit()
	DamageService = Knit.GetService("DamageService")
end

function ThreatService.KnitStart()
	DamageService:ObserveDamage(OnDamaged)
end

return ThreatService
