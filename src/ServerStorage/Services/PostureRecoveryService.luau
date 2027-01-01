local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local PostureConfig = require(ServerStorage.Services.Services.PostureConfig)
local TalentConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)

local PostureRecoveryService = Knit.CreateService({
	Name = "PostureRecoveryService",
	Client = {},
})

local PostureService
local ValuesService

type State = {
	Settings: PostureConfig.Settings,
	RecoverFrom: number,
	GuardExchange: boolean,
	DodgeUsed: boolean,
}

local States: { [Model]: State } = setmetatable({}, { __mode = "k" })
local Active: { [Model]: State } = setmetatable({}, { __mode = "k" })
local ActionDelays = {
	Attack = "AttackDelay",
	Attacking = "AttackDelay",
	Kicking = "AttackDelay",
	SkillState = "SkillDelay",
	UsingSkillCantAttack = "SkillDelay",
	Rolling = "RollDelay",
}
local Paused = {
	"Downed", "Ragdoll", "PostureBreak", "BeenHitted", "BeenDeflected", "HeavyDeflect", "Clashed", "CounterLocked",
}

local function DelayRecovery(State: State, Seconds: number)
	State.RecoverFrom = math.max(State.RecoverFrom, os.clock() + Seconds)
end

local function RecoveryRate(Character: Model, State: State): number
	for Attribute in ActionDelays do
		if Character:GetAttribute(Attribute) then
			return 0
		end
	end
	for _, Attribute in Paused do
		if Character:GetAttribute(Attribute) then
			return 0
		end
	end

	local Settings = State.Settings
	local Blocking = Character:GetAttribute("Blocking")
	local Rate = Settings.OutOfCombatRecovery
	if Character:GetAttribute("InCombat") or State.GuardExchange then
		Rate = if Blocking then Settings.BlockRecovery
			elseif Character:GetAttribute("Running") then Settings.RunRecovery
			else Settings.Recovery
	end

	if Rate > 0 and not Blocking and Character:GetAttribute("TalentRecomposeGuard") then
		Rate += TalentConfig.Effects.GuardRecoveryBonus
	end
	return Rate
end

local function UpdateRecovery(Now: number)
	for Character, State in Active do
		if not Character.Parent or Character:GetAttribute("Died") or Character:GetAttribute("Posture") <= 0 then
			Active[Character] = nil
			continue
		end

		local Elapsed = Now - State.RecoverFrom
		if Elapsed <= 0 then
			continue
		end

		State.RecoverFrom = Now
		local Rate = RecoveryRate(Character, State)
		if Rate > 0 then
			PostureService:RecoverPostureDamage(Character, Character:GetAttribute("MaxPosture") * Rate * Elapsed)
		end
	end
end

function PostureRecoveryService:Bind(Character: Model)
	if States[Character] then
		return
	end

	local State: State = {
		Settings = if Character:GetAttribute("IsAI") then PostureConfig.NPC else PostureConfig.Player,
		RecoverFrom = os.clock(),
		GuardExchange = false,
		DodgeUsed = false,
	}
	States[Character] = State

	local function OnPostureChanged()
		if Character:GetAttribute("Posture") <= 0 then
			Active[Character] = nil
			State.GuardExchange = false
		elseif not Active[Character] then
			DelayRecovery(State, 0)
			Active[Character] = State
		end
	end

	Character:GetAttributeChangedSignal("Posture"):Connect(OnPostureChanged)
	OnPostureChanged()

	Character:GetAttributeChangedSignal("InCombat"):Connect(function()
		State.GuardExchange = false
	end)
	for Attribute, Field in ActionDelays do
		Character:GetAttributeChangedSignal(Attribute):Connect(function()
			if not Character:GetAttribute(Attribute) then
				DelayRecovery(State, State.Settings[Field])
				if Attribute == "Rolling" then
					State.DodgeUsed = false
				end
			end
		end)
	end
end

function PostureRecoveryService:ConfigureNPC(Character: Model, Enemy: { [string]: number }?, Life: { [string]: number }?)
	self:Bind(Character)
	local State = States[Character]
	local Settings = PostureConfig.ForNPC(Enemy, Life)
	State.Settings = Settings
	State.RecoverFrom = os.clock()
	State.GuardExchange = false

	if Character:GetAttribute("NpcMaxPosture") ~= Settings.Max then
		Character:SetAttribute("NpcMaxPosture", Settings.Max)
		ValuesService:UpdateMaxPosture(Character)
	end
end

local function OnHitResolved(Character: Model, Attacker: Model, Result: string, _Data: { [string]: any }, Damage: number)
	local State = States[Character]
	if not State or Damage <= 0 or Character == Attacker then
		return
	end

	if Result == "Block" or Result == "Deflect" then
		-- Guard-only exchanges can happen before a hit sets the global combat flag.
		State.GuardExchange = true
		DelayRecovery(State, if Result == "Block" then State.Settings.BlockDelay else State.Settings.ParryDelay)
		local AttackerState = States[Attacker]
		if AttackerState then
			AttackerState.GuardExchange = true
			DelayRecovery(AttackerState, AttackerState.Settings.AttackDelay)
		end
	elseif Result == "Dodge" and Character:GetAttribute("RollIFrame") and not State.DodgeUsed then
		State.DodgeUsed = true
		PostureService:RecoverPostureDamage(Character, State.Settings.DodgeRecovery)
	end
end

function PostureRecoveryService.KnitInit()
	PostureService = Knit.GetService("PostureService")
	ValuesService = Knit.GetService("ValuesService")
end

function PostureRecoveryService.KnitStart()
	Knit.GetService("DamageService"):ObserveDamage(function(Character: Model)
		local State = States[Character]
		if State then
			DelayRecovery(State, State.Settings.RecoveryDelay)
		end
	end)
	Knit.GetService("HitService").HitResolved.Event:Connect(OnHitResolved)

	local NextUpdate = 0
	RunService.Heartbeat:Connect(function()
		local Now = os.clock()
		if Now >= NextUpdate then
			NextUpdate = Now + 0.2
			UpdateRecovery(Now)
		end
	end)
end

return PostureRecoveryService
