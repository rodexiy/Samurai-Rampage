local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BowConfig = require(ReplicatedStorage.Shared.BowConfig)
local SkillTreeConfig = require(ReplicatedStorage.Shared.SkillTreeConfig)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local Shared = {}
Shared.CrawlWalkSpeed = 3

local NO_WEAPON_WALK_SPEED_MULTIPLIER = 1.2
local LOW_HEALTH_RUN_THRESHOLD = 0.2
local LOW_HEALTH_RUN_MULTIPLIER = 0.75
local COMBAT_JUMP_COOLDOWN = 1
local M1MovementOverrides = {
	"PostureBreak",
	"Meditating",
	"Bandaging",
	"BeenHitted",
	"Blocking",
	"BeenDeflected",
	"Running",
}

local function GetBlockWalkSpeed(Character: Model): number
	return if Character:GetAttribute("TalentMobileGuard") then SkillTreeConfig.Effects.GuardWalkSpeed else 8
end

local function HasInventoryWeaponEquipped(Character: Model): boolean
	return Character:GetAttribute("Weapon") ~= nil or Character:GetAttribute("LeftWeapon") ~= nil
end

local function ApplyNoWeaponWalkSpeedBonus(Character: Model, walkspeed: number): number
	if not Players:GetPlayerFromCharacter(Character) then
		return walkspeed
	end

	if HasInventoryWeaponEquipped(Character) then
		return walkspeed
	end

	return walkspeed * NO_WEAPON_WALK_SPEED_MULTIPLIER
end

function Shared:GetRunSpeed(Character: Model): number
	local Speed = (Character:GetAttribute("RunningWalkSpeed") or 24) * (Character:GetAttribute("RunSpeedMultiplier") or 1)
		+ (Character:GetAttribute("RunSpeedIncrease") or 0)

	local Health = Character:GetAttribute("Health")
	local MaxHealth = Character:GetAttribute("MaxHealth")
	if not Character:GetAttribute("IsAI") and typeof(Health) == "number" and typeof(MaxHealth) == "number"
		and MaxHealth > 0 and Health < MaxHealth * LOW_HEALTH_RUN_THRESHOLD
		and not RaceTraits.Get(Character).FightsToDeath then
		Speed *= LOW_HEALTH_RUN_MULTIPLIER
	end

	return Speed
end

function Shared:GetM1WalkSpeed(Character: Model): number?
	local Multiplier = Character:GetAttribute("M1WalkSpeedMultiplier")
	if typeof(Multiplier) ~= "number" or Character:GetAttribute("StrongAttack")
		or not (Character:GetAttribute("Attack") or Character:GetAttribute("Attacking")) then
		return nil
	end

	return (Character:GetAttribute("DefaultWalkSpeed") or 12) * Multiplier
end

function Shared:ChangeWalkSpeed(Character: Model, amount: number?, overwrite: string?)
	local humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not humanoid then
		return
	end

	if Character:GetAttribute("Crawling") then
		if Character:GetAttribute("IsAI") then
			humanoid.WalkSpeed = 0
			return
		end
		Character:SetAttribute("TargetWalkSpeed", Shared.CrawlWalkSpeed)
		humanoid.WalkSpeed = Shared.CrawlWalkSpeed
		return
	end

	local function SetWalkSpeed(Speed: number)
		if Character:GetAttribute("EgoCutscene") then
			Speed = 0
		elseif Character:GetAttribute("EgoActive") then
			Speed = math.min(Speed, Character:GetAttribute("DefaultWalkSpeed") or 16)
		end

		if Character:GetAttribute("Kicking") then
			Speed = math.min(Speed, GetBlockWalkSpeed(Character))
		end

		if Character:GetAttribute("BowDrawing") then
			Speed = math.min(Speed, BowConfig.DrawWalkSpeed)
		end

		Speed *= Character:GetAttribute("FearWalkSpeedMultiplier") or 1
		Speed *= Character:GetAttribute("DaySpeedMultiplier") or 1
		Speed *= Character:GetAttribute("StormSpeedMultiplier") or 1

		if Character:GetAttribute("IsAI") or Character:GetAttribute("NpcCanRun") ~= nil then
			humanoid.WalkSpeed = Speed
		else
			Character:SetAttribute("TargetWalkSpeed", Speed)
		end
	end

	local function change(toChange: string, walkspeed: number)
		SetWalkSpeed(if toChange == overwrite and amount then amount else walkspeed)
	end

	if Character:GetAttribute("InDialog") or Character:GetAttribute("SkillLockMovement") or Character:GetAttribute("Emoting") then
		SetWalkSpeed(0)
		return
	end

	local Walkspeeds = {
		Kicking = function()
			change("Kicking", GetBlockWalkSpeed(Character))
		end,
		Bandaging = function()
			change("Bandaging", 4)
		end,
		Meditating = function()
			change("Meditating", 0)
		end,

		Fishing = function()
			change("Fishing", 0)
		end,

		HeavyDeflect = function()
			change("HeavyDeflect", 0)
		end,

		PostureBreak = function()
			change("PostureBreak", 0)
		end,

		BeenHitted = function()
			change("BeenHitted", 4)
		end,

		Attack = function()
			change("Attack", 6)
		end,

		Attacking = function()
			change("Attacking", 6)
		end,

		Blocking = function()
			change("Blocking", GetBlockWalkSpeed(Character))
		end,

		BeenDeflected = function()
			change("BeenDeflected", 8)
		end,

		Running = function()
			change("Running", self:GetRunSpeed(Character))
		end,

		Default = function()
			local target = amount or Character:GetAttribute("DefaultWalkSpeed") or humanoid.WalkSpeed
			target = ApplyNoWeaponWalkSpeedBonus(Character, target)
			SetWalkSpeed(target)
		end,
	}

	if Character:GetAttribute("HeavyDeflect") then
		Walkspeeds.HeavyDeflect()
		return
	end

	local M1WalkSpeed = self:GetM1WalkSpeed(Character)
	if M1WalkSpeed then
		for _, Attribute in M1MovementOverrides do
			if Character:GetAttribute(Attribute) then
				Walkspeeds[Attribute]()
				return
			end
		end

		change(if Character:GetAttribute("Attack") then "Attack" else "Attacking", M1WalkSpeed)
		return
	end

	local set = false
	for attributeName, func in pairs(Walkspeeds) do
		if not Character:GetAttribute(attributeName) == true then
			continue
		end
		set = true
		func()
		break
	end

	if not set then
		Walkspeeds.Default()
	end
end
function Shared:UpdateWalkspeed(Character: Model)
	Shared:ChangeWalkSpeed(Character)
end

-- Humanoid state permissions are local to each simulation. Bind on the server and owning client.
function Shared:BindPlayerJumpState(Character: Model, Humanoid: Humanoid)
	local Jumping = Enum.HumanoidStateType.Jumping
	local PreviousEnabled: boolean? = nil
	local UnlockTask: thread? = nil
	local FloorConnection: RBXScriptConnection? = nil

	local function UpdateJumpState()
		if UnlockTask or (Character:GetAttribute("Crawling") and not Character:GetAttribute("Died")) then
			if PreviousEnabled == nil then
				PreviousEnabled = Humanoid:GetStateEnabled(Jumping)
				Humanoid:SetStateEnabled(Jumping, false)
			end
			Humanoid.Jump = false
		elseif PreviousEnabled ~= nil then
			Humanoid:SetStateEnabled(Jumping, PreviousEnabled)
			PreviousEnabled = nil
		end
	end

	local function StopTimer()
		if UnlockTask then
			task.cancel(UnlockTask)
			UnlockTask = nil
		end
	end

	local function UpdateCombat()
		if not Character:GetAttribute("InCombat") then
			if FloorConnection then
				FloorConnection:Disconnect()
				FloorConnection = nil
			end
			StopTimer()
			UpdateJumpState()
			return
		end

		if FloorConnection then
			return
		end
		local WasAirborne = Humanoid.FloorMaterial == Enum.Material.Air
		FloorConnection = Humanoid:GetPropertyChangedSignal("FloorMaterial"):Connect(function()
			local Airborne = Humanoid.FloorMaterial == Enum.Material.Air
			if WasAirborne and not Airborne then
				StopTimer()
				UnlockTask = task.delay(COMBAT_JUMP_COOLDOWN, function()
					UnlockTask = nil
					UpdateJumpState()
				end)
				UpdateJumpState()
			end
			WasAirborne = Airborne
		end)
	end

	Character:GetAttributeChangedSignal("Crawling"):Connect(UpdateJumpState)
	Character:GetAttributeChangedSignal("Died"):Connect(UpdateJumpState)
	Character:GetAttributeChangedSignal("InCombat"):Connect(UpdateCombat)
	Humanoid.Destroying:Once(StopTimer)
	UpdateCombat()
	UpdateJumpState()
end

function Shared:ChangeJumpPower(Character: Model, amount: number?, overwrite: string?)
	local humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not humanoid then
		return
	end
	local Player = Players:GetPlayerFromCharacter(Character)
	if (Player and Player:GetAttribute("InIntroCutscene"))
		or Character:GetAttribute("Downed")
		or Character:GetAttribute("InDialog")
		or Character:GetAttribute("EgoCutscene")
		or Character:GetAttribute("SkillLockMovement") or Character:GetAttribute("Emoting")
		or Character:GetAttribute("Meditating") or Character:GetAttribute("BowDrawing")
		or Character:GetAttribute("Fishing")
		or Character:GetAttribute("Kicking") then
		humanoid.Jump = false
		humanoid.JumpPower = 0
		return
	end

	amount = amount or Character:GetAttribute("DefaultJumpPower")

	local function change(toChange, walkspeed)
		if toChange == overwrite then
			humanoid.JumpPower = amount
		else
			humanoid.JumpPower = walkspeed
		end
	end

	local JumpPowers = {
		PostureBreak = function()
			change("PostureBreak", 0)
		end,

		HeavyDeflect = function()
			change("HeavyDeflect", 0)
		end,

		BeenHitted = function()
			change("BeenHitted", 0)
		end,

		Attack = function()
			change("Attack", 0)
		end,

		Attacking = function()
			change("Attacking", 0)
		end,

		Blocking = function()
			change("Blocking", 0)
		end,

		BeenDeflected = function()
			change("BeenDeflected", 0)
		end,

		JumpDebounce = function()
			change("JumpDebounce", 0)
		end,

		Default = function()
			humanoid.JumpPower = amount or Character:GetAttribute("DefaultJumpPower") or 30
		end,
	}

	local set = false
	for attributeName, func in pairs(JumpPowers) do
		if not Character:GetAttribute(attributeName) == true then
			continue
		end
		set = true
		func()
		break
	end

	if not set then
		JumpPowers.Default()
	end
end
function Shared:UpdateJumpPower(Character: Model)
	Shared:ChangeJumpPower(Character)
end

function Shared:UpdateBoth(Character: Model)
	task.spawn(function()
		Shared:UpdateJumpPower(Character)
		Shared:UpdateWalkspeed(Character)
	end)
end

return Shared
