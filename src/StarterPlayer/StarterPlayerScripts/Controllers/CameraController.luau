local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)
local CameraShaker = require(ReplicatedStorage.Assets.Libraries.CameraShaker)
local BowConfig = require(ReplicatedStorage.Shared.BowConfig)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local RangedWeaponConfig = require(ReplicatedStorage.Shared.RangedWeaponConfig)
local ShouldFaceAim = require(ReplicatedStorage.Shared.Utils.ShouldFaceAim)
local MountedAim = require(ReplicatedStorage.Shared.Utils.MountedAim)
local LayerQuery = require(ReplicatedStorage.Shared.Utils.LayerQuery)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local FirstPersonController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.FirstPersonController)
local HorseCameraFollowController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseController.HorseCameraFollowController)
local CameraUtils = require(Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")
	:WaitForChild("CameraModule"):WaitForChild("CameraUtils") :: ModuleScript)

local CameraController = Knit.CreateController({ Name = "CameraController" })

local COMBAT_MIN_ZOOM = 4
local COMBAT_MAX_ZOOM = 12
local GAMEPAD_ZOOM = 12
local GAMEPAD_STICK_THRESHOLD = 0.5
local RANGED_MIN_ZOOM = 0.5
local SHOULDER_OFFSET = Vector2.new(2.15, 0.25)
local SHOULDER_RESPONSE = 10
local DIALOG_CAMERA_OFFSET = Vector3.new(3.35, 1.9, 3.2)
local DIALOG_CAMERA_RESPONSE = 6
local DIALOG_FIELD_OF_VIEW = 50
-- How fast the camera turns toward a look target (SetLookTarget), and how far down it then looks.
local LOOK_TARGET_RESPONSE = 2.2
local LOOK_TARGET_PITCH = math.rad(-12)
-- Talking to a look target: the camera sits behind the player's left shoulder (X is to the right, Z is
-- back), aims this far above the native line of sight, and zooms in a little.
local TALK_CAMERA_OFFSET = Vector3.new(-3.4, 0.9, 4.2)
local TALK_CAMERA_AIM_HEIGHT = 0.8
local TALK_CAMERA_RESPONSE = 4
local TALK_FOV_REDUCTION = 12
local VERTICAL_ANIMATION_INFLUENCE = 0.18
local MAX_CAMERA_ROLL = math.rad(0.35)
local AIM_TURN_RESPONSE = 32
local POST_ATTACK_FACING_DURATION = 2
local COLLISION_RADIUS = 0.35
local HORSE_CAMERA_MIN_SPEED = 1
local HORSE_CAMERA_MAX_SPEED = 80
local HORSE_FOV_MAX_OFFSET = 12
local HORSE_BOB_MAX_OFFSET = 0.36

local Player = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Character: Model? = nil
local Humanoid: Humanoid? = nil
local RootPart: BasePart? = nil
local Torso: BasePart? = nil
local HeadSubject: BasePart? = nil
local camShake
local LerpAlpha = 0.35
local HeadSubjectCFrame: CFrame? = nil
local CustomOffsetCFrame: CFrame? = nil
local SmoothedOffset = Vector3.new(0, 0.9, 0)
local UseMountCameraSubject = false
local ShoulderSide = 1
local SmoothedShoulderSide = 1
local ShoulderBlend = 0
local CameraRoll = 0
local CharacterRotation: CFrame? = nil
local RotationAutoRotate: boolean? = nil
local WasMeleeAttacking = false
local AttackFacingUntil = 0
local TransitionCapture: CFrame? = nil
local TransitionFocusCapture: Vector3? = nil
local TransitionOffset: CFrame? = nil
local TransitionFocusOffset = Vector3.zero
local TransitionWeight = 0
local SavedZoomBounds: Vector2? = nil
local ZoomRestoreBounds: Vector2? = nil
local PendingZoomDistance: number? = nil
local UsingGamepad = false
local CameraGamepad: Enum.UserInputType?
local AppliedCamera: Camera? = nil
local NativeCFrame: CFrame? = nil
local NativeFocus: CFrame? = nil
local PresentedCFrame: CFrame? = nil
local ShakeCamera: Camera? = nil
local UnshakenCFrame: CFrame? = nil
local ShakenCFrame: CFrame? = nil
local FovPulse: Tween? = nil
local FovPulseRevision = 0
local ForcedShiftLocks: { [string]: boolean } = {}
local SavedMouseIcon: boolean? = nil
local ForcedMouseApplied = false
local MenuMouseApplied = false
local SavedMenuMouseIcon: boolean? = nil
local SavedShiftLockCursor: string? = nil
local HotbarController
local MenuController
local CursorController
local KeybindController
local IntroCutsceneController
local HorseAnimationController
local GuardFacingController
local BowDrawStarted: number? = nil
local BowDrawSeed = 0
local BowFocusZoom = false
local BowFovTween: Tween? = nil
local BowFovCamera: Camera? = nil
local BowFovBase: number? = nil
local SavedBowSensitivity: number? = nil
local AppliedBowSensitivity: number? = nil
local SmoothedBowSway = CFrame.identity
local LastShakeTime: number? = nil
local FearShakeStrength = 0
local HorseBobOffset = 0
local HorseFovOffset = 0
local HorseFovCamera: Camera?
local HorseFovBase: number?
local HorseFovPresented: number?
local DialogTarget: PVInstance?
local LookTarget: PVInstance?
local DialogPose: CFrame?
local DialogFocus: Vector3?
local DialogBlend = 0
local TalkBlend = 0
local TalkDistance = 0
local DialogFovCamera: Camera?
local DialogFovBase: number?
local DialogFovPresented: number?
local PresentationOffset = Vector3.zero

local function IsMenuMouseUnlocked(): boolean
	if Player:GetAttribute("InDialog") or (MenuController and MenuController:IsCursorMenuOpen()) then
		return true
	end

	local PlayerGui = Player:FindFirstChildWhichIsA("PlayerGui")
	local Shapeshift = PlayerGui and PlayerGui:FindFirstChild("Shapeshift") :: ScreenGui?
	local WheelOpen = Player:GetAttribute("ActionWheelOpen") == true and not UserInputService.TouchEnabled
	local ShapeshiftOpen = Shapeshift ~= nil and Shapeshift.Enabled
	local GameplayMenuMouseUnlocked = (WheelOpen or ShapeshiftOpen)
		and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)

	return GameplayMenuMouseUnlocked or (HotbarController ~= nil and HotbarController:IsSelectingSlot())
end

function CameraController:IsMouseUnlocked(): boolean
	return IsMenuMouseUnlocked()
end

local function IsNativeShiftLocked(): boolean
	return Camera ~= nil and Camera.CameraType == Enum.CameraType.Custom and Player:GetAttribute("MouseLocked") == true
end

local function IsShiftLocked(): boolean
	return not IsMenuMouseUnlocked() and (Player:GetAttribute("MouseLocked") == true or next(ForcedShiftLocks) ~= nil)
end

function CameraController:IsFacingCamera(): boolean
	if not Character or HorseConfig.IsMounted(Character) or Water.BlocksActions(Character) then
		WasMeleeAttacking = false
		AttackFacingUntil = 0
		return false
	end

	local FacingAim, MeleeAttacking = ShouldFaceAim(Character)
	local Now = os.clock()
	if WasMeleeAttacking and not MeleeAttacking then
		AttackFacingUntil = Now + POST_ATTACK_FACING_DURATION
	end
	WasMeleeAttacking = MeleeAttacking

	return not IsMenuMouseUnlocked()
		and (FacingAim or Now < AttackFacingUntil or Character:GetAttribute("LockedOnEnemy") == true)
end

local function ReleaseFirstPersonRotation()
	if Humanoid and RotationAutoRotate ~= nil and not Humanoid.AutoRotate and not HorseConfig.IsMounted(Character) then
		Humanoid.AutoRotate = RotationAutoRotate
	end
	RotationAutoRotate = nil
end

function CameraController:ReleaseRotation()
	ReleaseFirstPersonRotation()
end

local function ReleaseForcedMouse()
	if not ForcedMouseApplied then
		return
	end

	-- Restoring the shared override would briefly unlock the native shift lock.
	if not IsNativeShiftLocked() then
		CameraUtils.restoreMouseBehavior()
	end
	if SavedMouseIcon ~= nil then
		CursorController:SetEnabled(SavedMouseIcon)
	end
	SavedMouseIcon = nil
	ForcedMouseApplied = false
end

local function UpdateMenuCursor(MouseUnlocked: boolean)
	local ShiftLocked = Player:GetAttribute("MouseLocked") == true
	local SkillTree = if ShiftLocked and not MouseUnlocked and MenuController then MenuController:GetMenu("SkillTree") else nil

	if ShiftLocked and (MouseUnlocked or (SkillTree and SkillTree.Enabled)) then
		local Cursor = UserInputService.MouseIcon
		if Cursor ~= "" then
			SavedShiftLockCursor = Cursor
			CameraUtils.setMouseIconOverride("")
		end
	elseif SavedShiftLockCursor then
		if ShiftLocked and UserInputService.MouseIcon == "" then
			CameraUtils.setMouseIconOverride(SavedShiftLockCursor)
		end
		SavedShiftLockCursor = nil
	end
end

local function UpdateMenuMouse()
	local MouseUnlocked = IsMenuMouseUnlocked()
	UpdateMenuCursor(MouseUnlocked)

	local RightMouseHeld = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	local Meditate = if MouseUnlocked and RightMouseHeld and MenuController then MenuController:GetMenu("Meditate") else nil
	local Orbiting = Meditate and Meditate.Enabled and Camera and Camera.CameraType == Enum.CameraType.Custom
		and not Player:GetAttribute("InDialog") and not UserInputService:GetFocusedTextBox()

	if MouseUnlocked and not Orbiting then
		if not MenuMouseApplied then
			ReleaseForcedMouse()
			SavedMenuMouseIcon = CursorController:IsEnabled()
			MenuMouseApplied = true
		end

		CameraUtils.setMouseBehaviorOverride(Enum.MouseBehavior.Default)
		CursorController:SetEnabled(true)
	elseif MenuMouseApplied then
		CameraUtils.restoreMouseBehavior()
		if SavedMenuMouseIcon ~= nil then
			CursorController:SetEnabled(SavedMenuMouseIcon)
		end
		SavedMenuMouseIcon = nil
		MenuMouseApplied = false
	end

	-- A previous override (bow or lock-on) must never become the free-camera baseline.
	if not MouseUnlocked and Camera and Character and Camera.CameraType == Enum.CameraType.Custom
		and not Character:GetAttribute("CameraCutscene") and not Character:GetAttribute("RealmTeleporting")
		and not Character:GetAttribute("LockedOnEnemy") and not IsShiftLocked()
		and not FirstPersonController.IsFirstPerson(Camera, Character)
		and not RightMouseHeld
		and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		CameraUtils.restoreMouseBehavior()
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		CameraUtils.setMouseBehaviorOverride(Enum.MouseBehavior.Default)
	end
end

function CameraController:SetForcedShiftLock(Source: string, Enabled: boolean)
	if (ForcedShiftLocks[Source] == true) == Enabled then
		return
	end

	if Enabled then
		ForcedShiftLocks[Source] = true
	else
		ForcedShiftLocks[Source] = nil
		if next(ForcedShiftLocks) == nil then
			ReleaseForcedMouse()
		end
	end
end

local CollisionParams = RaycastParams.new()
CollisionParams.FilterType = Enum.RaycastFilterType.Exclude
CollisionParams.RespectCanCollide = true
CollisionParams.IgnoreWater = true

-- Entities hidden by the Layer system must not push the camera in.
local function RefreshCollisionFilter()
	if not Character then
		return
	end

	local Excluded: { Instance } = LayerQuery.AppendHidden({ Character })
	for _, Name in { "Entity", "VFX" } do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Excluded, Folder)
		end
	end

	CollisionParams.FilterDescendantsInstances = Excluded
end

local function SmoothingAlpha(Response: number, DeltaTime: number): number
	return 1 - math.exp(-Response * math.max(DeltaTime, 0))
end

local function IsGameplayCamera(): boolean
	if not Camera or not Character or not Character.Parent then
		return false
	end
	if Character:GetAttribute("CameraCutscene") or Character:GetAttribute("RealmTeleporting") then
		return false
	end

	return Camera.CameraType == Enum.CameraType.Custom or Character:GetAttribute("LockedOnEnemy") == true
end

-- The resting field of view, chosen by the player in the Field of View setting.
function CameraController:GetDefaultFieldOfView(): number
	return SettingsConfig.Read(Player, "FieldOfView") :: number
end

function CameraController:GetBaseFieldOfView(Target: Camera): number
	local FieldOfView = Target.FieldOfView
	if Target == DialogFovCamera and FieldOfView == DialogFovPresented and DialogFovBase then
		FieldOfView = DialogFovBase
	end

	-- An intervening zoom tween may already have written a new base for this frame.
	if Target == HorseFovCamera and FieldOfView == HorseFovPresented and HorseFovBase then
		return HorseFovBase
	end
	return FieldOfView
end

local function ClearDialogFieldOfView()
	if DialogFovCamera and DialogFovCamera.FieldOfView == DialogFovPresented and DialogFovBase then
		DialogFovCamera.FieldOfView = DialogFovBase
	end
	DialogFovCamera, DialogFovBase, DialogFovPresented = nil, nil, nil
end

local function ResetDialogView()
	ClearDialogFieldOfView()
	DialogPose, DialogFocus, DialogBlend = nil, nil, 0
	TalkBlend = 0
end

local function ClearHorseFieldOfView()
	if HorseFovCamera and HorseFovCamera.FieldOfView == HorseFovPresented and HorseFovBase then
		HorseFovCamera.FieldOfView = HorseFovBase
	end
	HorseFovCamera, HorseFovBase, HorseFovPresented = nil, nil, nil
end

local function ResetHorseCamera()
	ClearHorseFieldOfView()
	HorseBobOffset, HorseFovOffset = 0, 0
end

local function UpdateHorseCamera(CurrentCamera: Camera, MountedRoot: BasePart?, DeltaTime: number): number
	local MountSpeed = if MountedRoot then (MountedRoot.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude else 0
	local SpeedRatio = (MountSpeed - HORSE_CAMERA_MIN_SPEED) / (HORSE_CAMERA_MAX_SPEED - HORSE_CAMERA_MIN_SPEED)
	local FovTarget = HORSE_FOV_MAX_OFFSET * math.clamp(SpeedRatio, 0, 1)
	HorseFovOffset = if Player:GetAttribute("FovEffects")
		then HorseFovOffset + (FovTarget - HorseFovOffset) * SmoothingAlpha(6, DeltaTime) else 0
	if HorseFovOffset > 0.01 then
		local Base = CameraController:GetBaseFieldOfView(CurrentCamera)
		CurrentCamera.FieldOfView = math.clamp(Base + HorseFovOffset, 1, 120)
		HorseFovCamera, HorseFovBase, HorseFovPresented = CurrentCamera, Base, CurrentCamera.FieldOfView
	else
		HorseFovOffset = 0
		ClearHorseFieldOfView()
	end

	if Player:GetAttribute("CameraShake") then
		local GaitBounce = MountedRoot and HorseAnimationController:GetRiderGaitBounce(MountedRoot)
		HorseBobOffset = if GaitBounce then math.clamp(GaitBounce, -HORSE_BOB_MAX_OFFSET, HORSE_BOB_MAX_OFFSET)
			else HorseBobOffset * (1 - SmoothingAlpha(12, DeltaTime))
	else
		HorseBobOffset = 0
	end

	if math.abs(HorseBobOffset) < 0.001 then
		HorseBobOffset = 0
	end
	return HorseBobOffset
end

local function ClearBowFieldOfView(Restore: boolean)
	local PreviousTween, PreviousCamera, PreviousBase = BowFovTween, BowFovCamera, BowFovBase
	BowFovTween = nil
	BowFovCamera = nil
	BowFovBase = nil

	local CanRestore = not PreviousTween or PreviousTween.PlaybackState ~= Enum.PlaybackState.Cancelled
	if PreviousTween then
		PreviousTween:Cancel()
	end
	if Restore and CanRestore and PreviousCamera and PreviousBase then
		ClearHorseFieldOfView()
		PreviousCamera.FieldOfView = PreviousBase
	end
end

local function UpdateBowSensitivity()
	if not IsGameplayCamera() or (BowDrawStarted == nil and not BowFocusZoom) then
		if SavedBowSensitivity ~= nil and UserInputService.MouseDeltaSensitivity == AppliedBowSensitivity then
			UserInputService.MouseDeltaSensitivity = SavedBowSensitivity
		end
		SavedBowSensitivity = nil
		AppliedBowSensitivity = nil
		return
	end

	if SavedBowSensitivity == nil then
		SavedBowSensitivity = UserInputService.MouseDeltaSensitivity
	end
	local Multiplier = if BowFocusZoom then BowConfig.FocusSensitivityMultiplier else BowConfig.AimSensitivityMultiplier
	UserInputService.MouseDeltaSensitivity = SavedBowSensitivity * Multiplier
	AppliedBowSensitivity = UserInputService.MouseDeltaSensitivity
end

local function UpdateBowFieldOfView(TransitionTime: number?)
	if BowFovCamera and (BowFovCamera ~= Camera or not IsGameplayCamera()) then
		ClearBowFieldOfView(true)
	end
	local EffectsEnabled = Player:GetAttribute("FovEffects") == true and IsGameplayCamera()
	local Drawing = BowDrawStarted ~= nil and EffectsEnabled
	local Focusing = BowFocusZoom and EffectsEnabled
	local Active = Drawing or Focusing
	if not Active and not BowFovCamera then
		return
	end
	ClearDialogFieldOfView()
	ClearHorseFieldOfView()
	if Active and not BowFovCamera then
		BowFovCamera = Camera
		BowFovBase = Camera.FieldOfView
	end
	if not BowFovCamera or not BowFovBase then
		return
	end

	local PreviousTween = BowFovTween
	BowFovTween = nil
	if PreviousTween then
		PreviousTween:Cancel()
	end

	local Target = BowFovBase - (if Drawing then BowConfig.DrawFovReduction else 0)
		- (if Focusing then BowConfig.FocusFovReduction else 0)
	local Config = RangedWeaponConfig.GetForCharacter(Player.Character)
	local Duration = TransitionTime or (if Drawing then Config.AimTransitionTime or BowConfig.FullChargeTime else BowConfig.DrawFovRestoreTime)
	local Tween = TweenService:Create(BowFovCamera, TweenInfo.new(Duration, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
		FieldOfView = math.clamp(Target, 1, 120),
	})
	BowFovTween = Tween
	Tween.Completed:Once(function(State: Enum.PlaybackState)
		if BowFovTween == Tween and (not Active or State ~= Enum.PlaybackState.Completed) then
			ClearBowFieldOfView(false)
		end
	end)
	Tween:Play()
end

function CameraController:SetBowFocusZoom(Enabled: boolean)
	if BowFocusZoom == Enabled then
		return
	end

	BowFocusZoom = Enabled
	UpdateBowSensitivity()
	UpdateBowFieldOfView(BowConfig.FocusFovTransitionTime)
end

function CameraController:SetBowDrawSway(StartedAt: number?, Seed: number?)
	local WasDrawing = BowDrawStarted ~= nil
	BowDrawStarted = StartedAt
	BowDrawSeed = Seed or 0

	if WasDrawing ~= (StartedAt ~= nil) then
		UpdateBowSensitivity()
		UpdateBowFieldOfView()
	end
end

local function ApplyForcedShiftLock()
	if not IsMenuMouseUnlocked() and next(ForcedShiftLocks) ~= nil and IsGameplayCamera() and Character
		and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Meditating") then
		if not ForcedMouseApplied then
			SavedMouseIcon = CursorController:IsEnabled()
			ForcedMouseApplied = true
		end
		if not IsNativeShiftLocked() then
			CameraUtils.setMouseBehaviorOverride(Enum.MouseBehavior.LockCenter)
		end
		CursorController:SetEnabled(false)
	else
		ReleaseForcedMouse()
	end
end

-- How far last frame's displayed camera sat from the native camera (shoulder offset, bob, collision).
function CameraController:GetPresentationOffset(): Vector3
	return PresentationOffset
end

function CameraController:GetShoulderSide(): number
	return SmoothedShoulderSide
end

function CameraController:SwapShoulder()
	ShoulderSide = -ShoulderSide
end

function CameraController:SetDialogTarget(Target: PVInstance?)
	DialogTarget = Target
end

-- Eases the regular camera around until it looks at Target, keeping its distance and the player's
-- framing; the player can still look around, it just drifts back. Meanwhile the view moves over the
-- player's shoulder, so their body doesn't hide Target (ApplyTalkView). nil stops it.
function CameraController:SetLookTarget(Target: PVInstance?)
	LookTarget = Target
end

local function WrapAngle(Angle: number): number
	return (Angle + math.pi) % (2 * math.pi) - math.pi
end

-- Runs on the native camera result, like FollowMountedCamera, so the turn carries into the next frame.
local function FollowLookTarget(DeltaTime: number)
	local Target = LookTarget
	if not Target or not Target.Parent or not Camera or not IsGameplayCamera()
		or Camera.CameraType ~= Enum.CameraType.Custom then
		return
	end

	local Focus = Camera.Focus.Position
	local Distance = (Camera.CFrame.Position - Focus).Magnitude
	local Toward = (Target:GetPivot().Position - Focus) * Vector3.new(1, 0, 1)
	if Toward.Magnitude < 0.5 then
		return
	end

	local Look = Camera.CFrame.LookVector
	local Yaw = math.atan2(-Look.X, -Look.Z)
	local Pitch = math.asin(math.clamp(Look.Y, -1, 1))
	local Alpha = SmoothingAlpha(LOOK_TARGET_RESPONSE, DeltaTime)
	Yaw += WrapAngle(math.atan2(-Toward.X, -Toward.Z) - Yaw) * Alpha
	Pitch += (LOOK_TARGET_PITCH - Pitch) * Alpha

	local Rotation = CFrame.fromEulerAnglesYXZ(Pitch, Yaw, 0)
	Camera.CFrame = CFrame.new(Focus - Rotation.LookVector * Distance) * Rotation
end

-- Zooms the displayed view in, keeping the field of view from before this frame's first zoom to restore.
local function ApplyViewZoom(CurrentCamera: Camera, Target: number, Blend: number)
	local Current = CurrentCamera.FieldOfView
	local Base = if DialogFovCamera == CurrentCamera and DialogFovBase then DialogFovBase else Current

	CurrentCamera.FieldOfView = Current + (math.min(Current, Target) - Current) * Blend
	DialogFovCamera, DialogFovBase, DialogFovPresented = CurrentCamera, Base, CurrentCamera.FieldOfView
end

-- Only changes what is displayed: the native camera keeps orbiting underneath, and its look direction
-- still decides where the shoulder view points.
local function ApplyTalkView(
	CurrentCamera: Camera, Native: CFrame, Anchor: Vector3, Pose: CFrame, Focus: Vector3, DeltaTime: number
): (CFrame, Vector3)
	local Target = LookTarget
	local Talking = Target ~= nil and Target.Parent ~= nil and not HorseConfig.IsMounted(Character)
	if Talking then
		TalkDistance = ((Target :: PVInstance):GetPivot().Position - Anchor).Magnitude
	end

	TalkBlend += ((if Talking then 1 else 0) - TalkBlend) * SmoothingAlpha(TALK_CAMERA_RESPONSE, DeltaTime)
	if not Talking and TalkBlend < 0.001 then
		TalkBlend = 0
		return Pose, Focus
	end

	local Aim = Anchor + Native.LookVector * TalkDistance + Vector3.yAxis * TALK_CAMERA_AIM_HEIGHT
	local Shoulder = Anchor + Native:VectorToWorldSpace(TALK_CAMERA_OFFSET)
	local Blended = Pose:Lerp(CFrame.lookAt(Shoulder, Aim), TalkBlend)
	local Position = CameraController:GetCollisionSafePosition(Anchor, Blended.Position)
	ApplyViewZoom(CurrentCamera, CurrentCamera.FieldOfView - TALK_FOV_REDUCTION, TalkBlend)

	return CFrame.new(Position) * Blended.Rotation, Focus:Lerp(Aim, TalkBlend)
end

local function GetDialogDirection(Root: BasePart): Vector3?
	local Target = DialogTarget
	if not Target or not Target.Parent then
		return nil
	end

	local Direction = (Target:GetPivot().Position - Root.Position) * Vector3.new(1, 0, 1)
	return if Direction.Magnitude > 0.001 then Direction else nil
end

local function ApplyDialogView(
	CurrentCamera: Camera,
	Root: BasePart,
	Pose: CFrame,
	Focus: Vector3,
	DeltaTime: number
): (CFrame, Vector3)
	local Target = DialogTarget
	local Direction = GetDialogDirection(Root)
	local PlayerFocus = Root.Position + Vector3.yAxis * 1.5
	if Target and Direction then
		local Facing = CFrame.lookAt(Root.Position, Root.Position + Direction)
		local Position = CameraController:GetCollisionSafePosition(PlayerFocus, Facing:PointToWorldSpace(DIALOG_CAMERA_OFFSET))
		local Head = Target:FindFirstChild("Head")
		local TargetFocus = if Head and Head:IsA("BasePart") then Head.Position else Target:GetPivot().Position + Vector3.yAxis * 1.5
		DialogFocus = TargetFocus:Lerp(PlayerFocus, 0.12)
		DialogPose = CFrame.lookAt(Position, DialogFocus)
	end

	local TargetBlend = if Target and Direction then 1 else 0
	DialogBlend += (TargetBlend - DialogBlend) * SmoothingAlpha(DIALOG_CAMERA_RESPONSE, DeltaTime)
	if DialogBlend < 0.001 and TargetBlend == 0 then
		DialogPose, DialogFocus, DialogBlend = nil, nil, 0
		return Pose, Focus
	end
	if TargetBlend == 1 and DialogBlend > 0.999 then
		DialogBlend = 1
	end

	if not DialogPose or not DialogFocus then
		return Pose, Focus
	end

	ApplyViewZoom(CurrentCamera, DIALOG_FIELD_OF_VIEW, DialogBlend)

	if DialogBlend == 1 then
		return DialogPose, DialogFocus
	end

	local BlendedPose = Pose:Lerp(DialogPose, DialogBlend)
	local Position = CameraController:GetCollisionSafePosition(PlayerFocus, BlendedPose.Position)
	return CFrame.new(Position) * BlendedPose.Rotation, Focus:Lerp(DialogFocus, DialogBlend)
end

local function ClearTransition()
	TransitionCapture = nil
	TransitionFocusCapture = nil
	TransitionOffset = nil
	TransitionWeight = 0
end

local function ClearAppliedFrame()
	AppliedCamera = nil
	NativeCFrame = nil
	NativeFocus = nil
	PresentedCFrame = nil
end

function CameraController:BlendFromCurrentCamera()
	if not Camera then
		return
	end

	TransitionCapture = if ShakeCamera == Camera and Camera.CFrame == ShakenCFrame and UnshakenCFrame
		then UnshakenCFrame else Camera.CFrame
	TransitionFocusCapture = Camera.Focus.Position
	TransitionOffset = nil
	TransitionWeight = 1
end

local function SetZoomBounds(Minimum: number, Maximum: number)
	Player.CameraMinZoomDistance = math.min(Player.CameraMinZoomDistance, Minimum)
	Player.CameraMaxZoomDistance = Maximum
	Player.CameraMinZoomDistance = Minimum
end

local function RestoreZoomBounds()
	local Bounds = SavedZoomBounds or ZoomRestoreBounds
	if Bounds then
		SetZoomBounds(Bounds.X, Bounds.Y)
	end
	SavedZoomBounds = nil
	ZoomRestoreBounds = nil
	PendingZoomDistance = nil
end

function CameraController:GetCombatZoomLimits(): (number, number)
	local Minimum = if Character and Character:GetAttribute("BowEquipped") == true then RANGED_MIN_ZOOM else COMBAT_MIN_ZOOM

	return Minimum, COMBAT_MAX_ZOOM
end

function CameraController:GetCombatZoomDistance(): number
	local Distance = if NativeCFrame and NativeFocus and AppliedCamera == Camera
		then (NativeCFrame.Position - NativeFocus.Position).Magnitude
		else (Camera.CFrame.Position - Camera.Focus.Position).Magnitude

	local Minimum, Maximum = self:GetCombatZoomLimits()

	return math.clamp(Distance, Minimum, Maximum)
end

function CameraController:SetZoomDistance(Distance: number)
	PendingZoomDistance = Distance
end

function CameraController:SetCombatZoomDistance(Distance: number)
	local Minimum, Maximum = self:GetCombatZoomLimits()
	self:SetZoomDistance(math.clamp(Distance, Minimum, Maximum))
end

-- Gamepads have no zoom input, so switching to one resets the camera to a fixed distance.
-- Only deliberate gamepad input counts: a drifting stick must not undo mouse-wheel zoom.
local function SetUsingGamepad(Value: boolean, Gamepad: Enum.UserInputType?)
	CameraGamepad = if Value then Gamepad or CameraGamepad else nil
	if UsingGamepad == Value then
		return
	end

	UsingGamepad = Value
	if Value then
		CameraController:SetZoomDistance(GAMEPAD_ZOOM)
	end
end

local function IsGamepadType(InputType: Enum.UserInputType): boolean
	return string.find(InputType.Name, "Gamepad", 1, true) ~= nil
end

local function IsStick(Input: InputObject): boolean
	return Input.KeyCode == Enum.KeyCode.Thumbstick1 or Input.KeyCode == Enum.KeyCode.Thumbstick2
end

local function DetectInputBegan(Input: InputObject)
	if IsGamepadType(Input.UserInputType) then
		if not IsStick(Input) then
			SetUsingGamepad(true, Input.UserInputType)
		end
	elseif Input.UserInputType == Enum.UserInputType.Keyboard
		or Input.UserInputType == Enum.UserInputType.MouseButton1
		or Input.UserInputType == Enum.UserInputType.MouseButton2 then
		SetUsingGamepad(false)
	end
end

local function DetectInputChanged(Input: InputObject)
	if IsGamepadType(Input.UserInputType) then
		if IsStick(Input) and Input.Position.Magnitude > GAMEPAD_STICK_THRESHOLD then
			SetUsingGamepad(true, Input.UserInputType)
		end
	elseif Input.UserInputType == Enum.UserInputType.MouseMovement
		or Input.UserInputType == Enum.UserInputType.MouseWheel then
		SetUsingGamepad(false)
	end
end

local function UpdateCombatZoom()
	if ZoomRestoreBounds then
		SetZoomBounds(ZoomRestoreBounds.X, ZoomRestoreBounds.Y)
		ZoomRestoreBounds = nil
	end

	local Active = Character and IsGameplayCamera()
		and (IsShiftLocked() or Character:GetAttribute("LockedOnEnemy") == true)
	local Bounds = Vector2.new(Player.CameraMinZoomDistance, Player.CameraMaxZoomDistance)

	if Active then
		if not SavedZoomBounds then
			SavedZoomBounds = Bounds
		end

		local Minimum, Maximum = CameraController:GetCombatZoomLimits()
		Bounds = Vector2.new(Minimum, Maximum)
	elseif SavedZoomBounds then
		Bounds = SavedZoomBounds
		SavedZoomBounds = nil
	end

	if PendingZoomDistance and IsGameplayCamera() then
		local Distance = math.clamp(PendingZoomDistance, Bounds.X, Bounds.Y)
		ZoomRestoreBounds = Bounds
		PendingZoomDistance = nil
		SetZoomBounds(Distance, Distance)
	else
		SetZoomBounds(Bounds.X, Bounds.Y)
	end
end

local function ApplyTransition(Pose: CFrame, Focus: Vector3, DeltaTime: number): (CFrame, Vector3)
	if TransitionCapture then
		if (Pose.Position - TransitionCapture.Position).Magnitude > 40 then
			ClearTransition()
			return Pose, Focus
		end

		TransitionOffset = Pose:ToObjectSpace(TransitionCapture)
		TransitionFocusOffset = (TransitionFocusCapture or Focus) - Focus
		TransitionCapture = nil
		TransitionFocusCapture = nil
	elseif TransitionOffset then
		TransitionWeight *= math.exp(-12 * math.max(DeltaTime, 0))
	end

	if not TransitionOffset then
		return Pose, Focus
	end
	if TransitionWeight < 0.001 then
		ClearTransition()
		return Pose, Focus
	end

	return Pose * TransitionOffset:Lerp(CFrame.identity, 1 - TransitionWeight), Focus + TransitionFocusOffset * TransitionWeight
end

function CameraController:GetCollisionSafePosition(Origin: Vector3, Position: Vector3): Vector3
	local Direction = Position - Origin
	if Direction.Magnitude < 0.001 then
		return Position
	end

	local Hit = workspace:Spherecast(Origin, COLLISION_RADIUS, Direction, CollisionParams)
	return if Hit then Origin + Direction.Unit * math.max(0, Hit.Distance - 0.1) else Position
end

function CameraController:SetFearShake(Strength: number)
	FearShakeStrength = math.clamp(Strength, 0, 1)
end

function CameraController:Shake(Preset: any)
	if camShake and Player:GetAttribute("CameraShake") and IsGameplayCamera() then
		camShake:Shake(Preset)
	end
end

function CameraController:ShakeOnce(Magnitude: number, Roughness: number, FadeInTime: number, FadeOutTime: number)
	if not camShake or not Player:GetAttribute("CameraShake") or not IsGameplayCamera() then
		return
	end

	camShake:ShakeOnce(
		math.clamp(Magnitude, 0, 12),
		math.clamp(Roughness, 0, 30),
		math.max(FadeInTime, 0),
		math.max(FadeOutTime, 0.08),
		Vector3.new(0.1, 0.09, 0.06),
		Vector3.new(0.8, 0.65, 0.3)
	)
end

function CameraController:StartShake(Magnitude: number, Roughness: number): (() -> ())?
	if not camShake or not Player:GetAttribute("CameraShake") or not IsGameplayCamera() then
		return nil
	end

	local Shake = camShake:StartShake(
		math.clamp(Magnitude, 0, 12),
		math.clamp(Roughness, 0, 30),
		0.12,
		Vector3.new(0.1, 0.09, 0.06),
		Vector3.new(0.8, 0.65, 0.3)
	)
	return function()
		Shake:StartFadeOut(0)
	end
end

function CameraController:PulseFieldOfView(Offset: number, Duration: number)
	if not Player:GetAttribute("FovEffects") or not IsGameplayCamera() then
		return
	end

	FovPulseRevision += 1
	local Revision = FovPulseRevision
	if FovPulse then
		FovPulse:Cancel()
	end
	ClearHorseFieldOfView()

	local PulseCamera = Camera
	FovPulse = TweenService:Create(
		PulseCamera,
		TweenInfo.new(Duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FieldOfView = math.clamp(CameraController:GetDefaultFieldOfView() + Offset, 1, 120) }
	)
	FovPulse.Completed:Once(function(State: Enum.PlaybackState)
		if State ~= Enum.PlaybackState.Completed or Revision ~= FovPulseRevision or Camera ~= PulseCamera then
			return
		end

		ClearHorseFieldOfView()
		FovPulse = TweenService:Create(
			PulseCamera,
			TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ FieldOfView = CameraController:GetDefaultFieldOfView() }
		)
		FovPulse:Play()
	end)
	FovPulse:Play()
end

local function UpdateSubject()
	if Camera and Humanoid and HeadSubject then
		Camera.CameraSubject = if UseMountCameraSubject or Player:GetAttribute("AnimationsInfluence")
			then HeadSubject
			else Humanoid
	end
end

local function UpdateFollowSubject(DeltaTime: number)
	if not RootPart or not RootPart.Parent or not Torso or not HeadSubject then
		return
	end

	local Offset = (CustomOffsetCFrame or CameraController:GetDefaultCameraSubjectCFrameOffset()).Position
	local FollowMountAnimation = Camera ~= nil and Camera.CameraType == Enum.CameraType.Custom
		and HorseConfig.IsMounted(Character) and HorseAnimationController ~= nil
		and HorseAnimationController:IsRiderMounting(RootPart)
	if UseMountCameraSubject ~= FollowMountAnimation then
		UseMountCameraSubject = FollowMountAnimation
		UpdateSubject()
	end
	if FollowMountAnimation then
		local Focus = Torso.Position + Offset
		SmoothedOffset = Focus - RootPart.Position
		HeadSubject.CFrame = CFrame.new(Focus)
		return
	end

	if Player:GetAttribute("AnimationsInfluence") then
		local TorsoOffset = Torso.CFrame:PointToWorldSpace(Offset) - RootPart.Position
		local VerticalMotion = math.clamp(Torso.Position.Y - RootPart.Position.Y, -1, 1)
		Offset = Vector3.new(TorsoOffset.X, Offset.Y + VerticalMotion * VERTICAL_ANIMATION_INFLUENCE, TorsoOffset.Z)
	end
	if HeadSubjectCFrame then
		Offset = HeadSubjectCFrame.Position - RootPart.Position
	end

	local Alpha = 1 - (1 - LerpAlpha) ^ (math.max(DeltaTime, 0) * 60)
	SmoothedOffset = SmoothedOffset:Lerp(Offset, Alpha)
	HeadSubject.CFrame = CFrame.new(RootPart.Position + SmoothedOffset)
end

local function PrepareNativeCamera(DeltaTime: number)
	ClearDialogFieldOfView()
	UpdateMenuMouse()
	if not IsNativeShiftLocked() then
		ReleaseForcedMouse()
	end
	-- Capture transitions from the displayed view, then remove last frame's visual offsets.
	UpdateCombatZoom()

	if Camera and Camera.CameraType == Enum.CameraType.Custom and AppliedCamera == Camera
		and Camera.CFrame == PresentedCFrame and NativeCFrame and NativeFocus
	then
		Camera.CFrame = NativeCFrame
		Camera.Focus = NativeFocus
	end
	ClearAppliedFrame()

	UpdateFollowSubject(DeltaTime)
end

local function ConstrainMountedCamera()
	if Camera and Camera.CameraType == Enum.CameraType.Custom and RootPart and MountedAim.IsActive(Character) then
		Camera.CFrame = MountedAim.ClampCamera(RootPart.CFrame, Camera.CFrame, Camera.Focus.Position)
	end
end

-- Runs on the native camera result so the swing persists into the next frame's orbit.
local function FollowMountedCamera(DeltaTime: number)
	if not Camera or not Character or not RootPart or not IsGameplayCamera()
		or Camera.CameraType ~= Enum.CameraType.Custom or not HorseConfig.IsMounted(Character)
		or MountedAim.IsActive(Character) or Character:GetAttribute("LockedOnEnemy") or DialogTarget
		or FirstPersonController.IsFirstPerson(Camera, Character)
	then
		HorseCameraFollowController.Reset()
		return
	end

	-- Only forward travel swings the camera: while backing up it holds still, so the stick keeps its direction.
	local Speed = math.max(0, RootPart.AssemblyLinearVelocity:Dot(RootPart.CFrame.LookVector))
	Camera.CFrame = HorseCameraFollowController.Apply(Camera.CFrame, Camera.Focus.Position, RootPart.CFrame, Speed, DeltaTime)
end

local function UpdateShoulderCamera(DeltaTime: number)
	ApplyForcedShiftLock()
	SmoothedShoulderSide += (ShoulderSide - SmoothedShoulderSide) * SmoothingAlpha(SHOULDER_RESPONSE, DeltaTime)
	if not Camera or not RootPart or not HeadSubject or not Character then
		ResetHorseCamera()
		return
	end

	local Subject = Camera.CameraSubject
	if Camera.CameraType ~= Enum.CameraType.Custom or (Subject ~= Humanoid and Subject ~= HeadSubject) then
		CameraRoll = 0
		ResetHorseCamera()
		ResetDialogView()
		return
	end

	local HorseBob = 0
	if IsGameplayCamera() then
		local Mounted = Character:GetAttribute("InHorse") == true
		if Mounted or HorseFovOffset > 0 or HorseBobOffset ~= 0 then
			HorseBob = UpdateHorseCamera(Camera, if Mounted then RootPart else nil, DeltaTime)
		end
	else
		ResetHorseCamera()
	end

	local BaseCFrame = Camera.CFrame
	local BaseFocus = Camera.Focus.Position
	local CameraOffset = BaseCFrame.Position - BaseFocus
	local Distance = CameraOffset.Magnitude
	local FirstPerson = FirstPersonController.IsFirstPerson(Camera, Character)
	local FirstPersonHead = if FirstPerson then Character:FindFirstChild("Head") :: BasePart? else nil
	local Active = IsShiftLocked() and Distance > 1
	ShoulderBlend += ((if Active then 1 else 0) - ShoulderBlend) * SmoothingAlpha(SHOULDER_RESPONSE, DeltaTime)

	local RollTarget = 0
	if Player:GetAttribute("CameraTilt") and Active and Humanoid then
		local Strafe = Humanoid.MoveDirection:Dot(BaseCFrame.RightVector)
		RollTarget = -math.clamp(Strafe, -1, 1) * MAX_CAMERA_ROLL
	end
	CameraRoll += (RollTarget - CameraRoll) * SmoothingAlpha(9, DeltaTime)
	if Distance < 0.001 then
		return
	end

	-- Replace the native lateral offset so entering and swapping shoulders blend smoothly.
	local SubjectPosition = if Subject == HeadSubject then HeadSubject.Position else RootPart.Position
	local NativeOffset = if Active then (BaseFocus - SubjectPosition):Dot(BaseCFrame.RightVector) else 0
	local LateralOffset = SmoothedShoulderSide * SHOULDER_OFFSET.X * ShoulderBlend - NativeOffset
	local Offset = BaseCFrame.RightVector * LateralOffset + Vector3.yAxis * SHOULDER_OFFSET.Y * ShoulderBlend
	if FirstPersonHead then
		Offset = FirstPersonController.GetCameraPosition(BaseCFrame, FirstPersonHead) - BaseCFrame.Position
	elseif FirstPerson then
		Offset += FirstPersonController.GetCameraOffset(BaseCFrame)
	end
	Offset += Vector3.yAxis * HorseBob
	local Focus = BaseFocus + Offset
	local Pose = CFrame.new(BaseCFrame.Position + Offset) * BaseCFrame.Rotation * CFrame.Angles(0, 0, CameraRoll)
	Pose, Focus = ApplyTransition(Pose, Focus, DeltaTime)
	if MountedAim.IsActive(Character) then
		Pose = MountedAim.ClampCamera(RootPart.CFrame, Pose, Focus)
	end

	if FirstPerson or ShoulderBlend > 0.001 or TransitionOffset or HorseBob ~= 0 then
		local Origin = if FirstPersonHead then FirstPersonHead.Position
			elseif FirstPerson then BaseCFrame.Position else HeadSubject.Position
		local Position = CameraController:GetCollisionSafePosition(Origin, Pose.Position)
		if FirstPerson then
			Focus += Position - Pose.Position
		end
		Pose = CFrame.new(Position) * Pose.Rotation
	end

	if IntroCutsceneController and IsGameplayCamera() then
		Pose = IntroCutsceneController:ApplyCameraSway(Pose, DeltaTime)
	end

	if FirstPerson or not IsGameplayCamera() then
		TalkBlend = 0
	elseif LookTarget or TalkBlend > 0 then
		Pose, Focus = ApplyTalkView(Camera, BaseCFrame, HeadSubject.Position, Pose, Focus, DeltaTime)
	end

	if DialogTarget or DialogBlend > 0 then
		if IsGameplayCamera() then
			Pose, Focus = ApplyDialogView(Camera, RootPart, Pose, Focus, DeltaTime)
		else
			ResetDialogView()
		end
	end

	AppliedCamera = Camera
	NativeCFrame = BaseCFrame
	NativeFocus = Camera.Focus
	PresentationOffset = Pose.Position - BaseCFrame.Position
	Camera.Focus = CFrame.new(Focus)
	Camera.CFrame = Pose
	PresentedCFrame = Pose
end

local function UpdateCharacterRotation(DeltaTime: number)
	local FirstPerson = Camera ~= nil and Character ~= nil and FirstPersonController.IsFirstPerson(Camera, Character)
	local GuardDirection = if Character and GuardFacingController then GuardFacingController:GetDirection(Character) else nil
	local Aiming = CameraController:IsFacingCamera() or GuardDirection ~= nil
	local DialogDirection = RootPart and GetDialogDirection(RootPart)
	if Camera and Camera.CameraType == Enum.CameraType.Custom and IsShiftLocked() and not FirstPerson and not Aiming then
		-- Native shift lock also changes Humanoid rotation; retain only its cursor/shoulder behavior.
		CameraUtils.setRotationTypeOverride(Enum.RotationType.MovementRelative)
	end

	-- The saddle weld joins the rider's root to the horse's physical assembly.
	if HorseConfig.IsMounted(Character) or Water.BlocksActions(Character) then
		ReleaseFirstPersonRotation()
		CharacterRotation = nil
		return
	end

	if not FirstPerson then
		if not Aiming and not DialogDirection then
			ReleaseFirstPersonRotation()
		end
	end

	if not Camera or not Character or not RootPart or not RootPart.Parent or RootPart.Anchored or not Humanoid
		or Camera.CameraType ~= Enum.CameraType.Custom or (not FirstPerson and not Aiming and not DialogDirection)
		or (not Humanoid.AutoRotate and RotationAutoRotate == nil) or Character:GetAttribute("LockedOnEnemy")
		or Character:GetAttribute("Died") or Character:GetAttribute("Downed")
		or Character:GetAttribute("Ragdoll") or Character:GetAttribute("PostureBreak")
		or Character:GetAttribute("HeavyDeflect") or Character:GetAttribute("Meditating")
		or RootPart:FindFirstChild("HeavyDeflectRotation")
		or Character:GetAttribute("Climbing") or Character:GetAttribute("WallRunning")
		or Character:GetAttribute("Rolling")
		or Character:GetAttribute("Vaulting") or Character:GetAttribute("CameraCutscene")
		or Character:GetAttribute("RealmTeleporting") or Character:GetAttribute("SkillLockMovement")
		or Humanoid:GetState() == Enum.HumanoidStateType.Seated
	then
		if not FirstPerson or not Character or not Character:GetAttribute("Rolling") then
			ReleaseFirstPersonRotation()
		end
		CharacterRotation = nil
		return
	end

	local MouseFacing = RootPart:FindFirstChild("LookAtMouse") :: AlignOrientation?
	if MouseFacing and MouseFacing.Enabled then
		ReleaseFirstPersonRotation()
		CharacterRotation = nil
		return
	end

	if RotationAutoRotate == nil then
		RotationAutoRotate = Humanoid.AutoRotate
	end
	Humanoid.AutoRotate = false

	local Direction = DialogDirection or GuardDirection or (if FirstPerson and not Aiming then Humanoid.MoveDirection else Camera.CFrame.LookVector)
	Direction *= Vector3.new(1, 0, 1)
	if Direction.Magnitude < 0.001 then
		CharacterRotation = RootPart.CFrame.Rotation
		return
	end

	local Target = CFrame.lookAt(Vector3.zero, Direction)
	CharacterRotation = (CharacterRotation or RootPart.CFrame.Rotation):Lerp(
		Target,
		SmoothingAlpha(if DialogDirection then DIALOG_CAMERA_RESPONSE * 2 else AIM_TURN_RESPONSE, DeltaTime)
	)
	RootPart.CFrame = CFrame.new(RootPart.Position) * CharacterRotation
end

function CameraController:BindShiftLock()
	self:UnbindShiftLock()

	RunService:BindToRenderStep("CameraUpdateFirst", Enum.RenderPriority.Camera.Value - 2, PrepareNativeCamera)
	RunService:BindToRenderStep("MountedAimCamera", Enum.RenderPriority.Camera.Value + 1, ConstrainMountedCamera)
	RunService:BindToRenderStep("MountedFollowCamera", Enum.RenderPriority.Camera.Value + 1, FollowMountedCamera)
	RunService:BindToRenderStep("LookTargetCamera", Enum.RenderPriority.Camera.Value + 1, FollowLookTarget)
	RunService:BindToRenderStep("CameraLockUpdate", Enum.RenderPriority.Camera.Value + 2, UpdateCharacterRotation)
	RunService:BindToRenderStep("CinematicShoulderCamera", Enum.RenderPriority.Camera.Value + 3, UpdateShoulderCamera)
end

function CameraController:UnbindShiftLock()
	RunService:UnbindFromRenderStep("MountedAimCamera")
	RunService:UnbindFromRenderStep("MountedFollowCamera")
	RunService:UnbindFromRenderStep("LookTargetCamera")
	RunService:UnbindFromRenderStep("CameraLockUpdate")
	RunService:UnbindFromRenderStep("CameraUpdateFirst")
	RunService:UnbindFromRenderStep("CinematicShoulderCamera")
end

function CameraController:LerpHeadSubject(Cframe: CFrame, Alpha: number)
	if HeadSubject then
		HeadSubjectCFrame = HeadSubject.CFrame:Lerp(Cframe, math.clamp(Alpha, 0, 1))
	end
end

function CameraController:SetCameraLerpAlpha(Alpha: number?)
	LerpAlpha = math.clamp(Alpha or 0.35, 0, 1)
end

function CameraController:SetDefaultCameraLerpAlpha()
	LerpAlpha = 0.35
end

function CameraController:SetCustomCameraSubjectCFrameOffset(Offset: CFrame?)
	CustomOffsetCFrame = Offset
end

function CameraController:GetDefaultCameraSubjectCFrameOffset(): CFrame
	return CFrame.new(0, 0.9, 0)
end

function CameraController:SetDefaultCameraSubjectCFrameOffset()
	HeadSubjectCFrame = nil
	CustomOffsetCFrame = nil
end

local function ResetCharacter()
	CameraController:UnbindShiftLock()
	DialogTarget = nil
	LookTarget = nil
	ResetDialogView()
	ResetHorseCamera()
	ReleaseFirstPersonRotation()
	table.clear(ForcedShiftLocks)
	ReleaseForcedMouse()
	CameraController:SetBowFocusZoom(false)
	CameraController:SetBowDrawSway(nil)
	ClearBowFieldOfView(true)
	SmoothedBowSway = CFrame.identity
	LastShakeTime = nil
	FearShakeStrength = 0
	FovPulseRevision += 1
	if FovPulse then
		FovPulse:Cancel()
		FovPulse = nil
	end

	Character = nil
	Humanoid = nil
	RootPart = nil
	Torso = nil
	HeadSubject = nil
	HeadSubjectCFrame = nil
	CustomOffsetCFrame = nil
	UseMountCameraSubject = false
	ShoulderBlend = 0
	CameraRoll = 0
	PresentationOffset = Vector3.zero
	CharacterRotation = nil
	WasMeleeAttacking = false
	AttackFacingUntil = 0
	ClearTransition()
	ClearAppliedFrame()
	RestoreZoomBounds()
	ShakeCamera = nil
	UnshakenCFrame = nil
	ShakenCFrame = nil
end

local function UpdateCharacter(NewCharacter: Model)
	local NewHumanoid = NewCharacter:WaitForChild("Humanoid", 15) :: Humanoid?
	local NewTorso = NewCharacter:WaitForChild("Torso", 15) :: BasePart?
	local NewRootPart = NewCharacter.PrimaryPart
	if Player.Character ~= NewCharacter or not NewCharacter.Parent or not NewHumanoid or not NewTorso or not NewRootPart then
		return
	end

	ResetCharacter()
	Character = NewCharacter
	Humanoid = NewHumanoid
	RootPart = NewRootPart
	Torso = NewTorso
	HeadSubject = NewCharacter:FindFirstChild("HeadSubject") :: BasePart?
	if not HeadSubject then
		HeadSubject = Instance.new("Part")
		HeadSubject.Name = "HeadSubject"
		HeadSubject.Size = Vector3.one
		HeadSubject.Transparency = 1
		HeadSubject.Anchored = true
		HeadSubject.Massless = true
		HeadSubject.Parent = NewCharacter
	end
	HeadSubject.CanCollide = false
	HeadSubject.CanTouch = false
	HeadSubject.CanQuery = false

	RefreshCollisionFilter()
	SmoothedOffset = CameraController:GetDefaultCameraSubjectCFrameOffset().Position
	HeadSubject.CFrame = CFrame.new(NewRootPart.Position + SmoothedOffset)

	UpdateSubject()
	CameraController:BindShiftLock()
end

function CameraController.KnitInit()
	HotbarController = Knit.GetController("HotbarController")
	MenuController = Knit.GetController("MenuController")
	CursorController = Knit.GetController("CursorController")
	KeybindController = Knit.GetController("KeybindController")
	IntroCutsceneController = Knit.GetController("IntroCutsceneController")
	HorseAnimationController = Knit.GetController("HorseAnimationController")
	GuardFacingController = Knit.GetController("GuardFacingController")
end

-- Moves a camera resting at the old default to the new one; effects in progress settle on it by themselves.
local function BindFieldOfViewSetting()
	local Applied = CameraController:GetDefaultFieldOfView()
	Player:GetAttributeChangedSignal("FieldOfView"):Connect(function()
		local Default = CameraController:GetDefaultFieldOfView()
		if math.abs(Camera.FieldOfView - Applied) < 0.5 then
			Camera.FieldOfView = Default
		end
		Applied = Default
	end)
end

function CameraController.KnitStart()
	-- Run after native camera and lock-on code so the open menu owns the cursor.
	RunService:BindToRenderStep("MenuMouseUnlock", Enum.RenderPriority.Last.Value, UpdateMenuMouse)
	Camera.FieldOfView = CameraController:GetDefaultFieldOfView()
	BindFieldOfViewSetting()
	Player.CharacterAdded:Connect(UpdateCharacter)
	LayerQuery.OnHiddenChanged(RefreshCollisionFilter)
	UserInputService.InputBegan:Connect(DetectInputBegan)
	UserInputService.InputChanged:Connect(DetectInputChanged)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		if CameraGamepad == Gamepad then
			SetUsingGamepad(false)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
			SetUsingGamepad(false)
		end
	end)
	SetUsingGamepad(UserInputService.PreferredInput == Enum.PreferredInput.Gamepad)


	Player.CharacterRemoving:Connect(function(RemovingCharacter: Model)
		if Character == RemovingCharacter then
			ResetCharacter()
		end
	end)
	if Player.Character then
		task.spawn(UpdateCharacter, Player.Character)
	end

	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		ClearAppliedFrame()
		ClearTransition()
		ResetDialogView()
		ResetHorseCamera()
		ClearBowFieldOfView(true)
		Camera = workspace.CurrentCamera
		UpdateSubject()
		UpdateBowSensitivity()
		UpdateBowFieldOfView()
	end)
	Player:GetAttributeChangedSignal("AnimationsInfluence"):Connect(UpdateSubject)
	Player:GetAttributeChangedSignal("FovEffects"):Connect(UpdateBowFieldOfView)

	local function SwapShoulderInput(_Action: string, State: Enum.UserInputState): Enum.ContextActionResult
		if State == Enum.UserInputState.Begin and IsGameplayCamera()
			and (IsShiftLocked() or (Character and Character:GetAttribute("LockedOnEnemy")))
			and not UserInputService:GetFocusedTextBox()
		then
			CameraController:SwapShoulder()
			return Enum.ContextActionResult.Sink
		end

		return Enum.ContextActionResult.Pass
	end
	local function BindSwapShoulder()
		ContextActionService:UnbindAction("SwapCameraShoulder")
		local Input = KeybindController:Get("SwapShoulder", "Keyboard")
		if Input then
			ContextActionService:BindAction("SwapCameraShoulder", SwapShoulderInput, false, Input)
		end
	end
	BindSwapShoulder()
	KeybindController.Changed:Connect(BindSwapShoulder)

	camShake = CameraShaker.new(Enum.RenderPriority.Camera.Value + 5, function(ShakeCFrame: CFrame)
		local Now = os.clock()
		local DeltaTime = if LastShakeTime then math.clamp(Now - LastShakeTime, 0, 0.1) else 1 / 60
		LastShakeTime = Now

		if not Camera or not IsGameplayCamera() or not Player:GetAttribute("CameraShake") then
			ShakeCamera = nil
			SmoothedBowSway = CFrame.identity
			return
		end

		local BowSway = CFrame.identity
		if BowDrawStarted and Character and Character:GetAttribute("BowEquipped") then
			local Config = RangedWeaponConfig.GetForCharacter(Player.Character)
			BowSway = Config.GetDrawCameraSway(workspace:GetServerTimeNow() - BowDrawStarted, BowDrawSeed)
		end
		SmoothedBowSway = SmoothedBowSway:Lerp(BowSway, SmoothingAlpha(BowConfig.CameraSwayResponse, DeltaTime))
		ShakeCFrame *= SmoothedBowSway

		if FearShakeStrength > 0 then
			local Time = Now * 9
			ShakeCFrame *= CFrame.new(
				math.noise(Time, 0, 0) * 0.05 * FearShakeStrength,
				math.noise(0, Time, 0) * 0.05 * FearShakeStrength,
				0
			) * CFrame.Angles(
				math.noise(Time, 10, 0) * math.rad(0.6) * FearShakeStrength,
				math.noise(0, Time, 10) * math.rad(0.6) * FearShakeStrength,
				math.noise(10, 0, Time) * math.rad(0.35) * FearShakeStrength
			)
		end

		local Position = ShakeCFrame.Position
		if Position.Magnitude > 0.6 then
			Position = Position.Unit * 0.6
		end
		local Pitch, Yaw, Roll = ShakeCFrame:ToOrientation()
		local BeforeShake = Camera.CFrame
		Camera.CFrame *= CFrame.new(Position) * CFrame.Angles(
			math.clamp(Pitch, -math.rad(4), math.rad(4)),
			math.clamp(Yaw, -math.rad(4), math.rad(4)),
			math.clamp(Roll, -math.rad(1.5), math.rad(1.5))
		)
		if DialogBlend == 0 then
			ConstrainMountedCamera()
		end
		ShakeCamera = Camera
		UnshakenCFrame = BeforeShake
		ShakenCFrame = Camera.CFrame

		if AppliedCamera == Camera and PresentedCFrame == BeforeShake then
			PresentedCFrame = Camera.CFrame
		end
	end)
	camShake:Start()
end

return CameraController
