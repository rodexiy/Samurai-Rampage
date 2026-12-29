local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ThunderWrath = {}

local Knit = require(ReplicatedStorage.Packages.Knit)
local HitboxService
local RenderService
local SkillService
local DebounceService

local HitService
local BuffService
local AnimationService
local LagCompensationService
local DamageService

local Validate = require(ReplicatedStorage.Shared.Validate)

local Cooldown = 1
local Stamina = 20
type ChargeData = {
	ChargeId: number?, RootCFrame: CFrame, MousePosition: Vector3, Layer: number?,
}
type Charge = { Id: number?, Release: ChargeData?, Ready: boolean }
local PendingCharges: { [Model]: Charge } = setmetatable({}, { __mode = "k" })
local LatestIds: { [Model]: number } = setmetatable({}, { __mode = "k" })

local function Confirm(Character: Model, Charge: Charge)
	if PendingCharges[Character] ~= Charge or not Charge.Ready or not Charge.Release then
		return
	end
	PendingCharges[Character] = nil
	if Character:GetAttribute("Died") or Validate:IsInDialog(Character)
		or Character:GetAttribute("RealmEditing") or SkillService:GetSkillState(Character, "ThunderWrath") ~= "Charged" then
		if SkillService:GetSkillState(Character, "ThunderWrath") == "Charged" then
			SkillService:ClearChargeState(Character, "ThunderWrath")
		end
		return
	end
	ThunderWrath.Strike(Character, Charge.Release)
end

function ThunderWrath.Charge(Character: Model, Data: ChargeData)
	local Charge: Charge = { Id = Data.ChargeId, Ready = false }
	PendingCharges[Character] = Charge
	SkillService:SetSkillData(Character, "ThunderWrath", "Charge")
	task.delay(0.5, function()
		if PendingCharges[Character] == Charge and SkillService:GetSkillState(Character, "ThunderWrath") == "Charge" then
			Charge.Ready = true
			SkillService:SetSkillData(Character, "ThunderWrath", "Charged")
			Confirm(Character, Charge)
		end
	end)
	task.delay(10, function()
		if PendingCharges[Character] == Charge then
			ThunderWrath.CancelCharge(Character, Charge.Id)
		end
	end)
end

function ThunderWrath.Strike(Character: Model, Data: ChargeData)
	if Validate:IsInDialog(Character)
		or (SkillService:GetSkillState(Character, "ThunderWrath") ~= "Charged" and not Character:GetAttribute("IsAI")) then
		return
	end

	AnimationService:StopAnimationFind(Character, "ThunderWrathStart")
	SkillService:SetSkillData(Character, "ThunderWrath", "Active")
	DebounceService:AddDebounce(Character, "ThunderWrathDebounce", Cooldown, true)

	DebounceService:AddDebounce(Character, "UsingSkillCantAttack", 1.35)

	AnimationService:PlayAnimation(
		Character,
		ReplicatedStorage.Assets.Animations.Skills.Artifacts.ThunderHeart.ThunderWrathRelease
	)

	local MaxPosition = SkillService:GetPositionInRange(Data.RootCFrame.Position, Data.MousePosition, 80)
	local End = SkillService:GetGroundInMousePosition(MaxPosition, nil, Character) or MaxPosition

	RenderService:RenderNearby("ThunderWrath", "Strike", { Attacker = Character, End = End }, End)

	local _, ry = Data.RootCFrame:ToOrientation()
	local Size = Vector3.new(15, 35, 15)

	HitboxService:CreatePartHitbox(Character, {
		CFrame = CFrame.new(End) * CFrame.new(0, Size.Y / 2, 0) * CFrame.Angles(0, ry, 0),
		Size = Size,
		DontWeld = true,
		Frames = 5,
		Layer = Data.Layer,
	}, function(Enemy: Model)
		RenderService:RenderForPlayer(Enemy, "Combat", "IncomingHit", { Character = Character })
	end)

	task.wait(0.75)

	for _ = 1, 5 do
		HitboxService:CreatePartHitbox(Character, {
			CFrame = CFrame.new(End) * CFrame.new(0, Size.Y / 2, 0) * CFrame.Angles(0, ry, 0),
			Size = Size,
			DontWeld = true,
			Frames = 5,
			Layer = Data.Layer,
		}, function(Enemy: Model)
			task.delay(LagCompensationService:GetCompensation(Enemy), function()
				-- The buff below does not go through HitService, so the delayed hit is checked here.
				if not HitboxService:CanHit(Character, Enemy, Data.Layer) then
					return
				end

				local Damage = DamageService:CalculateDamage(Character, Enemy, 10, { "Artifact", "Electric" })
				HitService:NormalHit(Enemy, Character, Damage, { By = "Skill", DontApplyForce = true, Ranged = true })
				BuffService:AddBuff(Enemy, "Electrified", "Electrified", 0, 0.5, "int")
			end)
		end)

		task.wait(0.15)
	end

	SkillService:SetSkillData(Character, "ThunderWrath", nil)
end

function ThunderWrath.Cancel(Character: Model)
	PendingCharges[Character] = nil
	DebounceService:RemoveDebounce(Character, "UsingSkill")
	DebounceService:RemoveDebounce(Character, "SkillLockMovement")
end

function ThunderWrath.CancelCharge(Character: Model, Id: number?): boolean
	local Charge = PendingCharges[Character]
	if not Charge or Charge.Id ~= Id or Charge.Release then
		return false
	end
	PendingCharges[Character] = nil
	local State = SkillService:GetSkillState(Character, "ThunderWrath")
	if State == "Charge" or State == "Charged" then
		SkillService:ClearChargeState(Character, "ThunderWrath")
	end
	return true
end

function ThunderWrath.Caller(Character: Model, Data: { any }): boolean
	if DebounceService:HaveDebounce(Character, "ThunderWrathDebounce") then
		return false
	end

	if Character:GetAttribute("IsAI") and Validate:CanUseSkill(Character, Stamina) then
		task.spawn(ThunderWrath.Strike, Character, Data)
		return true
	end

	if Data.InputState == Enum.UserInputState.Begin then
		local Id = Data.ChargeId
		if (Id and Id <= (LatestIds[Character] or 0)) or not Validate:CanUseSkill(Character, Stamina) then
			return false
		end
		if Id then
			LatestIds[Character] = Id
		end
		ThunderWrath.Charge(Character, Data)
		return true
	end

	local Charge = PendingCharges[Character]
	if Data.InputState ~= Enum.UserInputState.End or not Charge or Charge.Id ~= Data.ChargeId or Charge.Release
		or typeof(Data.MousePosition) ~= "Vector3" or typeof(Data.RootCFrame) ~= "CFrame" then
		return false
	end
	Charge.Release = Data
	task.spawn(Confirm, Character, Charge)
	return true
end

function ThunderWrath.Start()
	DebounceService = Knit.GetService("DebounceService")
	SkillService = Knit.GetService("SkillService")
	HitboxService = Knit.GetService("HitboxService")
	RenderService = Knit.GetService("RenderService")
	HitService = Knit.GetService("HitService")
	BuffService = Knit.GetService("BuffService")
	AnimationService = Knit.GetService("AnimationService")
	LagCompensationService = Knit.GetService("LagCompensationService")
	DamageService = Knit.GetService("DamageService")
end

return ThunderWrath
