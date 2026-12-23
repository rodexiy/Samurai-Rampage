local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)
local OneMindConfig = require(ReplicatedStorage.Shared.OneMindConfig)
local Validate = require(ReplicatedStorage.Shared.Validate)

local AnimationService = Knit.GetService("AnimationService")
local DamageService = Knit.GetService("DamageService")
local DebounceService = Knit.GetService("DebounceService")
local HitboxService = Knit.GetService("HitboxService")
local HitService = Knit.GetService("HitService")
local LagCompensationService = Knit.GetService("LagCompensationService")
local PartyService = Knit.GetService("PartyService")
local RenderService = Knit.GetService("RenderService")
local SkillService = Knit.GetService("SkillService")
local StaminaService = Knit.GetService("StaminaService")

local OneMind = {}

local SKILL_NAME = "OneMind"
local RUNNING_TAG = "OneMindRunning"
local COOLDOWN = 25
local CAST_TIMEOUT = 6
local RUN_SKIP_TIME = 1.30
local RUN_MAX_ACCELERATION = 2000
local BARRAGE_INTERVAL = 0.35
local SLASH_SIZE = Vector3.new(1.5, 9, 11)
local BARRAGE_SIZE = Vector3.new(7, 22, 22)
local VERTICAL_ROTATION = CFrame.Angles(0, 0, math.rad(-18))
local HORIZONTAL_ROTATION = CFrame.Angles(0, 0, math.rad(90))

-- Match OneMindRelease when the loaded clip has no marker events.
local MARKER_TIMES = {
	StartRun = 18 / 60,
	EndRunAndSlash = 126 / 60,
	StartBarrage = 184 / 60,
	EndBarrage = 226 / 60,
	FinalSlash = 245 / 60,
}

local CancelCasts: { [Model]: () -> () } = {}

local function GetHitboxCFrame(Root: BasePart, Size: Vector3, Rotation: CFrame): CFrame
	return Root.CFrame * CFrame.new(0, 0, -Size.Z / 2) * Rotation
end

local function Strike(
	Attacker: Model,
	Frame: CFrame,
	Size: Vector3,
	BaseDamage: number,
	Final: boolean,
	Layer: number?,
	Shape: Enum.PartType?
)
	HitboxService:CreatePartHitbox(Attacker, {
		Size = Size,
		Shape = Shape,
		CFrame = Frame,
		Frames = 5,
		IgnoreCheck = true,
		Layer = Layer,
	}, function(Target: Model)
		local Damage = DamageService:CalculateDamage(Attacker, Target, BaseDamage, { "Weapon" })
		task.delay(LagCompensationService:GetCompensation(Target), function()
			if Attacker:IsDescendantOf(workspace) and not Attacker:GetAttribute("Died") then
				HitService:NormalHit(Target, Attacker, Damage, { By = "Weapon", DontApplyForce = not Final })
			end
		end)
	end)
end

local function BeginCast(Attacker: Model, Root: BasePart, Track: AnimationTrack, Layer: number?)
	local Connections: { RBXScriptConnection } = {}
	local TimedMarkers: { { Time: number, Invoke: () -> () } } = {}
	local RunCheck: RBXScriptConnection?
	local RunAttachment: Attachment?
	local UnlockMovement: (() -> ())?
	local WindingUp = true
	local Active = true
	local FirstStarEmitted = false

	local ClearAttackLock = DebounceService:AddDebounce(Attacker, "UsingSkillCantAttack", CAST_TIMEOUT)
	local ClearCooldown = DebounceService:AddDebounce(Attacker, "OneMindDebounce", COOLDOWN, true)

	local function Render(Effect: string, Cosmetic: boolean?, TimePosition: number?)
		RenderService:RenderNearby(SKILL_NAME, Effect, {
			Character = Attacker,
			RootCFrame = Root.CFrame,
			TimePosition = TimePosition,
		}, nil, Cosmetic)
	end

	local function StopRun()
		if not RunAttachment then
			return
		end

		RunAttachment:Destroy()
		RunAttachment = nil
		if RunCheck then
			RunCheck:Disconnect()
			RunCheck = nil
		end

		Attacker:RemoveTag(RUNNING_TAG)
		if Root:IsDescendantOf(workspace) then
			Root.AssemblyLinearVelocity = Vector3.new(0, Root.AssemblyLinearVelocity.Y, 0)
		end
	end

	local function Finish()
		if not Active then
			return
		end

		Active = false
		CancelCasts[Attacker] = nil
		StopRun()
		for _, Connection in Connections do
			Connection:Disconnect()
		end

		if Track.IsPlaying then
			Track:Stop(0.05)
		end
		Track:Destroy()
		SkillService:SetSkillData(Attacker, SKILL_NAME, nil)
		ClearAttackLock()
		if UnlockMovement then
			UnlockMovement()
		end
		if WindingUp then
			ClearCooldown()
		end
	end

	local function EndApproach()
		StopRun()
		if not UnlockMovement then
			UnlockMovement = DebounceService:AddDebounce(Attacker, "SkillLockMovement", CAST_TIMEOUT)
			Render("Escorregando")
		end
	end

	local function EmitFirstStar()
		if not FirstStarEmitted then
			FirstStarEmitted = true
			Render("Star")
		end
	end

	local function OnMarker(Name: string, Callback: () -> ())
		local Triggered = false
		local function Invoke()
			if not Active or Triggered then
				return
			end

			Triggered = true
			Callback()
		end

		table.insert(Connections, Track:GetMarkerReachedSignal(Name):Once(Invoke))
		local Time = MARKER_TIMES[Name]
		if Time then
			table.insert(TimedMarkers, { Time = Time, Invoke = Invoke })
		end
	end

	CancelCasts[Attacker] = Finish
	SkillService:SetSkillData(Attacker, SKILL_NAME, "Charge")
	table.insert(Connections, Track.Stopped:Once(Finish))
	table.insert(Connections, Root.Destroying:Once(Finish))
	for _, Attribute in { "Died", "Downed", "Ragdoll", "PostureBreak" } do
		table.insert(Connections, Attacker:GetAttributeChangedSignal(Attribute):Connect(function()
			if Attacker:GetAttribute(Attribute) then
				Finish()
			end
		end))
	end
	table.insert(Connections, DamageService:ObserveDamage(function(Target: Model, Source: Model?)
		if WindingUp and Target == Attacker and Source and Source ~= Attacker then
			Finish()
		end
	end))

	OnMarker("StartRun", function()
		WindingUp = false
		SkillService:SetSkillData(Attacker, SKILL_NAME, "Release")

		local Attachment = Instance.new("Attachment")
		Attachment.Name = "OneMindRun"

		local RunSpeed = CharacterShared:GetRunSpeed(Attacker) * OneMindConfig.RunSpeedMultiplier
		local Velocity = Instance.new("LinearVelocity")
		Velocity.Attachment0 = Attachment
		Velocity.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
		Velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		Velocity.VectorVelocity = Vector3.new(0, 0, -RunSpeed)
		Velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		Velocity.MaxAxesForce = Vector3.new(1, 0, 1) * (Root.AssemblyMass * RUN_MAX_ACCELERATION)
		Velocity.Parent = Attachment
		Attachment.Parent = Root
		RunAttachment = Attachment
		Attacker:AddTag(RUNNING_TAG)

		local Params = OverlapParams.new()
		Params.FilterType = Enum.RaycastFilterType.Include
		Params.FilterDescendantsInstances = CollectionService:GetTagged("HitboxDetectable")
		local AttackingPlayer = Players:GetPlayerFromCharacter(Attacker)
		RunCheck = RunService.PostSimulation:Connect(function()
			local SlashCFrame = GetHitboxCFrame(Root, SLASH_SIZE, VERTICAL_ROTATION)
			for _, Target in HitboxService:GetCharactersInBoxArea(SlashCFrame, SLASH_SIZE, Params, Attacker) do
				if Target == Attacker or Target.Parent == workspace.NPCs
					or Target:GetAttribute("Downed") or not DamageService:CanDamage(Target, Attacker)
					or PartyService:ArePartyMembers(AttackingPlayer, Players:GetPlayerFromCharacter(Target)) then
					continue
				end

				if Track.TimePosition < RUN_SKIP_TIME then
					Track.TimePosition = RUN_SKIP_TIME
					Render("SkipRun", false, RUN_SKIP_TIME)
				end
				EndApproach()
				break
			end
		end)
	end)

	OnMarker("Star", EmitFirstStar)
	OnMarker("EndRunAndSlash", function()
		EndApproach()
		EmitFirstStar()
		Render("FirstSlash")
		Strike(Attacker, GetHitboxCFrame(Root, SLASH_SIZE, VERTICAL_ROTATION), SLASH_SIZE, 7, false, Layer)
	end)

	OnMarker("StartBarrage", function()
		Render("Barrage", true)
		local function BarrageStrike(Index: number)
			if Active then
				RenderService:RenderNearby(SKILL_NAME, "BarrageSound", { Character = Attacker, Index = Index })
				local Frame = CFrame.new(Root.Position) * HORIZONTAL_ROTATION
				Strike(Attacker, Frame, BARRAGE_SIZE, 9, false, Layer, Enum.PartType.Cylinder)
			end
		end

		BarrageStrike(1)
		task.delay(BARRAGE_INTERVAL, BarrageStrike, 2)
		task.delay(2 * BARRAGE_INTERVAL, BarrageStrike, 3)
	end)

	OnMarker("EndBarrage", function()
		Render("Star")
	end)

	OnMarker("FinalSlash", function()
		Render("FinalSlash")
		Strike(Attacker, GetHitboxCFrame(Root, SLASH_SIZE, HORIZONTAL_ROTATION), SLASH_SIZE, 11, true, Layer)
	end)

	local NextMarker = 1
	local Timeline: RBXScriptConnection
	Timeline = RunService.PostSimulation:Connect(function()
		if not Track.IsPlaying then
			return
		end

		local Position = Track.TimePosition
		while NextMarker <= #TimedMarkers and Position >= TimedMarkers[NextMarker].Time do
			TimedMarkers[NextMarker].Invoke()
			NextMarker += 1
		end
		if NextMarker > #TimedMarkers then
			Timeline:Disconnect()
		end
	end)
	table.insert(Connections, Timeline)

	task.delay(CAST_TIMEOUT, Finish)
end

function OneMind.Cancel(Attacker: Model)
	local Finish = CancelCasts[Attacker]
	if Finish then
		Finish()
	end
end

function OneMind.Caller(Attacker: Model, Data: { InputState: Enum.UserInputState?, Layer: number? }): boolean
	local Root = Attacker.PrimaryPart
	local SwordCost = Attacker:GetAttribute("SwordStaminaCost")
	if Data.InputState == Enum.UserInputState.End
		or not Root or type(SwordCost) ~= "number"
		or Attacker:GetAttribute("WeaponType") ~= "Katana"
		or not Attacker:GetAttribute("WeaponEquipped")
		or Attacker:GetAttribute("OneMindDebounce") or CancelCasts[Attacker]
		or not Validate:CanUseSkill(Attacker, SwordCost * 4) then
		return false
	end

	local Track = AnimationService:PlayAnimation(Attacker, "OneMindRelease")
	if not Track then
		return false
	end

	Track.Priority = Enum.AnimationPriority.Action4
	Track.Looped = false
	BeginCast(Attacker, Root, Track, Data.Layer)
	StaminaService:RemoveStamina(Attacker, SwordCost * 4)
	RenderService:RenderNearby("Combat", "Kanji", { Character = Attacker })
	return true
end

return OneMind
