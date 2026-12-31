local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KickConfig = require(ReplicatedStorage.Shared.KickConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)

local EnemyReactionService = Knit.CreateService({
	Name = "EnemyReactionService",
	Client = { Dodged = Knit.CreateSignal() },
})

local MovementService
local KnockbackService
local PostureService
local RenderService
local HitboxService
local DODGE_EFFECT_RADIUS = 150

type ReactionConfig = {
	ActionChance: number?,
	DeflectChance: number?,
	RollChance: number?,
	Actions: { string }?,
}

-- How well a swordsman defends itself, drawn anew for each one: out of 100 blows it sees coming, how many
-- it parries, and how many more than that it merely blocks. The rest land.
export type Defense = {
	Parry: NumberRange,
	BlockMargin: NumberRange,
}

-- Nobody stops more than this many blows out of 100.
local MAX_DEFENDED = 92
local PARRY_HOLD = 0.2
local BLOCK_HOLD = 0.35

local Guards: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local Rolls = Random.new()

type DodgeDirection = "Left" | "Right" | "Backward"

local function CanReact(Character: Model, Attacker: Model): boolean
	if not Character:IsDescendantOf(workspace) or not Attacker:IsDescendantOf(workspace)
		or not Character.PrimaryPart or not Attacker.PrimaryPart
		or not Attacker:GetAttribute("Kicking") or Character:GetAttribute("IntroTutorialActive")
		or not HitboxService:CanHit(Attacker, Character) then
		return false
	end

	for _, Attribute in { "Died", "Downed", "Ragdoll", "BeenHitted", "PostureBreak", "BeenDeflected", "UsingSkillCantAttack" } do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	local Offset = Attacker.PrimaryPart.Position - Character.PrimaryPart.Position
	return Offset.Magnitude <= KickConfig.HitboxSize.Magnitude
		and Character:GetPivot().LookVector:Dot(Offset) > 0
end

function EnemyReactionService:Dodge(Character: Model, Direction: DodgeDirection?)
	local Root = Character.PrimaryPart
	if not Root or not Character:IsDescendantOf(workspace) or not Validate:CanRoll(Character) then
		return
	end

	local RollDirection = Direction or (if math.random(1, 2) == 1 then "Left" else "Right")
	local Offset = if RollDirection == "Backward"
		then Root.CFrame.LookVector * -5
		else Root.CFrame.RightVector * (if RollDirection == "Left" then -5 else 5)
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character }
	Params.RespectCanCollide = true
	if HitboxService:LayerRaycast(Character, Root.Position, Offset, Params) then
		return
	end

	MovementService:Roll(Character, RollDirection, Root.CFrame)
	KnockbackService:Push(Character, Offset / 0.2, 0.2)
	for Observer in RenderService:GetNearbyPlayers({ Root.Position }, DODGE_EFFECT_RADIUS, { Character }) do
		self.Client.Dodged:Fire(Observer, Character, RollDirection)
	end
end

function EnemyReactionService:ReactToKick(Character: Model, Attacker: Model, Config: ReactionConfig, TimeUntilHit: number)
	if not CanReact(Character, Attacker) or math.random(1, 100) > (Config.ActionChance or 0) then
		return
	end

	local ShouldDodge = table.find(Config.Actions or {}, "Roll") ~= nil
		and math.random(1, 100) <= (Config.RollChance or 0) and Validate:CanRoll(Character)
	local ShouldParry = math.random(1, 100) <= (Config.DeflectChance or 0)
	-- A late guard opens the parry window at contact; an early guard becomes a normal block.
	local Delay = if ShouldDodge or ShouldParry then math.max(0, TimeUntilHit - 0.08) else 0
	task.delay(Delay, function()
		if not CanReact(Character, Attacker) then
			return
		end

		if ShouldDodge then
			self:Dodge(Character)
			return
		end

		if not Validate:CanBlock(Character) or not PostureService:Block(Character, true) then
			return
		end

		task.delay(math.max(0, TimeUntilHit - Delay) + KickConfig.Duration, function()
			if Character.Parent then
				PostureService:Block(Character, false)
			end
		end)
	end)
end

-- Draws how well this one defends itself. Its chances are kept as the attributes ParryChance and
-- BlockChance, and it always blocks more than it parries.
function EnemyReactionService:DrawDefense(Character: Model, Defense: Defense)
	local Margin = Rolls:NextNumber(Defense.BlockMargin.Min, Defense.BlockMargin.Max)
	local Parry = Rolls:NextNumber(Defense.Parry.Min, Defense.Parry.Max)
	Parry = math.min(Parry, (MAX_DEFENDED - Margin) / 2)

	Character:SetAttribute("ParryChance", math.round(Parry))
	Character:SetAttribute("BlockChance", math.round(Parry + Margin))
end

local function RaiseGuard(Character: Model, Parry: boolean): boolean
	-- A guard already up has no parry window left: it is raised again.
	if Parry then
		PostureService:Block(Character, false)
	end
	if not PostureService:Block(Character, true, not Parry) then
		return false
	end

	local Guard = (Guards[Character] or 0) + 1
	Guards[Character] = Guard
	task.delay(if Parry then PARRY_HOLD else BLOCK_HOLD, function()
		if Guards[Character] == Guard then
			PostureService:Block(Character, false)
		end
	end)
	return true
end

function EnemyReactionService:Parry(Character: Model): boolean
	if not Validate:CanBlock(Character) then
		return false
	end

	PostureService:OpenParryWindow(Character)
	return true
end

-- A blow is about to land: parries it, blocks it or takes it, by the chances DrawDefense drew. False for
-- a character without any, which defends itself its own way.
function EnemyReactionService:Defend(Character: Model): boolean
	local ParryChance = Character:GetAttribute("ParryChance")
	local BlockChance = Character:GetAttribute("BlockChance")
	if not ParryChance or not BlockChance then
		return false
	end

	local Roll = Rolls:NextNumber(0, 100)
	if Roll < ParryChance + BlockChance then
		RaiseGuard(Character, Roll < ParryChance)
	end
	return true
end

function EnemyReactionService.KnitInit()
	RenderService = Knit.GetService("RenderService")
	MovementService = Knit.GetService("MovementService")
	KnockbackService = Knit.GetService("KnockbackService")
	PostureService = Knit.GetService("PostureService")
	HitboxService = Knit.GetService("HitboxService")
end

return EnemyReactionService
