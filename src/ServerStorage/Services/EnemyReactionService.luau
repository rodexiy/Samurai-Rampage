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

function EnemyReactionService.KnitInit()
	RenderService = Knit.GetService("RenderService")
	MovementService = Knit.GetService("MovementService")
	KnockbackService = Knit.GetService("KnockbackService")
	PostureService = Knit.GetService("PostureService")
	HitboxService = Knit.GetService("HitboxService")
end

return EnemyReactionService
