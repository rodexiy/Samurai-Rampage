local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)
local Validate = require(ReplicatedStorage.Shared.Validate)

-- Races with the DevourHeal trait eat whoever lies beaten in front of them instead of executing them. It
-- takes longer than an execution, heals the eater at the end, and a blow or a dodge interrupts it.
local DevourService = Knit.CreateService({
	Name = "DevourService",
	Client = {},
})

local BITES = 3
local BITE_INTERVAL = 0.85
local MAX_DISTANCE = 8
local STRONG_ATTACK_COOLDOWN = 2
local LOCKS = { "SkillLockMovement", "UsingSkillCantAttack" }
local INTERRUPTERS: { [string]: boolean } = {
	BeenHitted = true, Blocking = true, Died = true, Downed = true, Mounted = true,
	PostureBreak = true, Ragdoll = true, Rolling = true,
}

type Meal = {
	Victim: Model,
	Tracks: { AnimationTrack },
	Unlocks: { () -> () },
	Connections: { RBXScriptConnection },
}

local Meals: { [Model]: Meal } = {}

local AnimationService
local DebounceService
local ExecutionService
local HungerService
local RenderService
local SoundEffectService

local function IsBeingEaten(Character: Model): boolean
	for _, Meal in Meals do
		if Meal.Victim == Character then
			return true
		end
	end

	return false
end

local function GetDistance(Attacker: Model, Victim: Model): number
	return (Attacker:GetPivot().Position - Victim:GetPivot().Position).Magnitude
end

local function FindVictim(Attacker: Model): Model?
	local Closest: Model? = nil
	local ClosestDistance = math.huge
	for _, Character in ExecutionService:GetCharactersInRange(Attacker) do
		local Distance = GetDistance(Attacker, Character)
		if Distance < ClosestDistance and not IsBeingEaten(Character) and ExecutionService:CanExecute(Attacker, Character) then
			Closest = Character
			ClosestDistance = Distance
		end
	end

	return Closest
end

local function FaceVictim(Attacker: Model, Victim: Model)
	local Position = Attacker:GetPivot().Position
	local Offset = (Victim:GetPivot().Position - Position) * Vector3.new(1, 0, 1)
	if Offset.Magnitude > 0.1 then
		Attacker:PivotTo(CFrame.lookAlong(Position, Offset.Unit))
	end
end

local function PlayAnimations(Attacker: Model): { AnimationTrack }
	local Animations = ReplicatedStorage.Assets.Animations.Races.Devour
	local Tracks: { AnimationTrack } = {}
	for Name, Priority in { Body = Enum.AnimationPriority.Action2, Bite = Enum.AnimationPriority.Action3 } do
		local Track = AnimationService:PlayAnimation(Attacker, Animations:FindFirstChild(Name))
		if Track then
			Track.Priority = Priority
			Track.Looped = true
			table.insert(Tracks, Track)
		end
	end

	return Tracks
end

local function RenderBite(Attacker: Model, Victim: Model)
	RenderService:RenderNearby("Combat", "Blood", {
		Character = Victim,
		Attacker = Attacker,
		AttackerPosition = Attacker:GetPivot().Position,
	})
	SoundEffectService:PlayRandomFromFolder(SoundService.SoundServicePackage.Misc.Consumables, true, Attacker.PrimaryPart)
end

function DevourService:Stop(Attacker: Model)
	local Meal = Meals[Attacker]
	if not Meal then
		return
	end

	Meals[Attacker] = nil
	for _, Connection in Meal.Connections do
		Connection:Disconnect()
	end
	for _, Unlock in Meal.Unlocks do
		Unlock()
	end
	for _, Track in Meal.Tracks do
		Track:Stop()
	end
end

local function Bite(Attacker: Model, Meal: Meal, Count: number)
	if Meals[Attacker] ~= Meal then
		return
	end

	local Victim = Meal.Victim
	if not ExecutionService:CanExecute(Attacker, Victim) or GetDistance(Attacker, Victim) > MAX_DISTANCE then
		DevourService:Stop(Attacker)
		return
	end

	if Count == BITES then
		DevourService:Stop(Attacker)

		local Traits = RaceTraits.Get(Attacker)
		local HungerRestore = Traits.DevourHungerRestore
		local CanReward = not Victim:GetAttribute("NoRewards") and not Victim:GetAttribute("WisdomWorldMob")
		local Executed = ExecutionService:Execute(Attacker, Victim, false, Traits.DevourHeal)
		if Executed and CanReward and HungerRestore then
			local Player = Players:GetPlayerFromCharacter(Attacker)
			if Player then
				HungerService:RestoreHunger(Player, HungerRestore)
			end
		end

		SoundEffectService:PlayRandomFromFolder(SoundService.SoundServicePackage.Misc.Consumables, true, Attacker.PrimaryPart)
		return
	end

	RenderBite(Attacker, Victim)
	task.delay(BITE_INTERVAL, Bite, Attacker, Meal, Count + 1)
end

-- Starts eating whoever lies in front. False when there is nobody to eat, so the attack goes on as usual.
function DevourService:TryDevour(Attacker: Model): boolean
	if not RaceTraits.Get(Attacker).DevourHeal or Meals[Attacker] or not Validate:CanStrongAttack(Attacker) then
		return false
	end

	local Victim = FindVictim(Attacker)
	if not Victim then
		return false
	end

	local Duration = BITES * BITE_INTERVAL
	local Meal: Meal = { Victim = Victim, Tracks = {}, Unlocks = {}, Connections = {} }
	Meals[Attacker] = Meal
	for _, Lock in LOCKS do
		table.insert(Meal.Unlocks, DebounceService:AddDebounce(Attacker, Lock, Duration + 1))
	end
	DebounceService:AddDebounce(Attacker, "StrongAttackDebounce", STRONG_ATTACK_COOLDOWN)

	table.insert(Meal.Connections, Attacker.AttributeChanged:Connect(function(Attribute: string)
		if INTERRUPTERS[Attribute] and Attacker:GetAttribute(Attribute) then
			self:Stop(Attacker)
		end
	end))
	table.insert(Meal.Connections, Attacker.Destroying:Connect(function()
		self:Stop(Attacker)
	end))

	FaceVictim(Attacker, Victim)
	Meal.Tracks = PlayAnimations(Attacker)
	task.delay(BITE_INTERVAL, Bite, Attacker, Meal, 1)

	return true
end

function DevourService.KnitInit()
	AnimationService = Knit.GetService("AnimationService")
	DebounceService = Knit.GetService("DebounceService")
	ExecutionService = Knit.GetService("ExecutionService")
	HungerService = Knit.GetService("HungerService")
	RenderService = Knit.GetService("RenderService")
	SoundEffectService = Knit.GetService("SoundEffectService")
end

return DevourService
