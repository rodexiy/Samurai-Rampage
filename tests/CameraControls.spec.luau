return function(ProductionSource: string): string
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Checks = 0
	local Fixture = Instance.new("Folder")
	Fixture.Parent = workspace
	local Character = Instance.new("Model")
	Character.Parent = Fixture
	local Root = Instance.new("Part")
	Root.Anchored = false
	Root.Parent = Character
	Character.PrimaryPart = Root
	local Torso = Instance.new("Part")
	Torso.Anchored = true
	Torso.Parent = Character
	local HeadSubject = Instance.new("Part")
	HeadSubject.Anchored = true
	HeadSubject.Parent = Character
	local Attributes = {}
	local FirstPerson, Menu, RightMouse = false, false, false
	local SkillTree = { Enabled = false }
	local Now = 0
	local GaitBounce = 0
	local Mounting = false
	local Player = {
		CameraMinZoomDistance = 0.5, CameraMaxZoomDistance = 12,
		GetAttribute = function(_Self: any, Name: string): any return Attributes[Name] end,
		FindFirstChildWhichIsA = function(): any return nil end,
	}
	local Input = { MouseBehavior = Enum.MouseBehavior.Default, MouseIcon = "", MouseIconEnabled = true }
	function Input:IsMouseButtonPressed(_Button: Enum.UserInputType): boolean
		return RightMouse
	end
	local SavedBehavior = Enum.MouseBehavior.Default
	local RotationType: Enum.RotationType? = nil
	local LastBehavior: Enum.MouseBehavior? = nil
	local SavedIcon = ""
	local LastIcon: string? = nil
	local Utils = {
		setRotationTypeOverride = function(Value: Enum.RotationType)
			RotationType = Value
		end,
		setMouseBehaviorOverride = function(Value: Enum.MouseBehavior)
			if Input.MouseBehavior ~= LastBehavior then
				SavedBehavior = Input.MouseBehavior
			end
			Input.MouseBehavior, LastBehavior = Value, Value
		end,
		restoreMouseBehavior = function()
			if Input.MouseBehavior == LastBehavior then
				Input.MouseBehavior = SavedBehavior
			end
			LastBehavior = nil
		end,
		setMouseIconOverride = function(Icon: string)
			if Input.MouseIcon ~= LastIcon then
				SavedIcon = Input.MouseIcon
			end
			Input.MouseIcon, LastIcon = Icon, Icon
		end,
		restoreMouseIcon = function()
			if Input.MouseIcon == LastIcon then
				Input.MouseIcon = SavedIcon
			end
			LastIcon = nil
		end,
	}
	local Humanoid = { AutoRotate = true, MoveDirection = Vector3.xAxis,
		GetState = function(): Enum.HumanoidStateType
			return Enum.HumanoidStateType.Running
		end }
	local Camera = { CameraType = Enum.CameraType.Custom, CFrame = CFrame.identity,
		Focus = CFrame.identity, CameraSubject = Humanoid, FieldOfView = 70 }
	local Dependencies = {
		Players = { LocalPlayer = Player }, Input = Input,
		Workspace = { CurrentCamera = Camera, Spherecast = function(): RaycastResult? return nil end },
		Knit = { CreateController = function(Controller: any): any return Controller end },
		Cursor = {
			IsEnabled = function(): boolean return Input.MouseIconEnabled end,
			SetEnabled = function(_Self: any, Value: boolean)
				Input.MouseIconEnabled = Value
			end,
		},
		CameraUtils = Utils,
		FirstPerson = { IsFirstPerson = function(): boolean return FirstPerson end },
		Clock = function(): number return Now end,
		Character = Character, Root = Root, Torso = Torso, Humanoid = Humanoid, HeadSubject = HeadSubject,
		Hotbar = { IsSelectingSlot = function(): boolean return Menu end },
		MenuController = {
			IsCursorMenuOpen = function(): boolean return false end,
			GetMenu = function(_Self: any, Name: string): any
				return if Name == "SkillTree" then SkillTree else nil
			end,
		},
		HorseAnimation = {
			IsRiderMounting = function(_Self: any, RiderRoot: BasePart): boolean
				assert(RiderRoot == Root, "The camera checks the mount animation of its own rider")
				return Mounting
			end,
			GetRiderGaitBounce = function(_Self: any, RiderRoot: BasePart): number
				assert(RiderRoot == Root, "The camera requests gait motion for its own rider")
				return GaitBounce
			end,
		},
	}
	local Source = string.gsub(ProductionSource, 'local Players = game:GetService%("Players"%)', "local Players = Dependencies.Players")
	Source = string.gsub(Source, 'local UserInputService = game:GetService%("UserInputService"%)', "local UserInputService = Dependencies.Input")
	Source = string.gsub(Source, "local Knit = require%(ReplicatedStorage%.Packages%.Knit%)", "local Knit = Dependencies.Knit")
	Source = string.gsub(Source, "local FirstPersonController = require%([^\n]+%)", "local FirstPersonController = Dependencies.FirstPerson")
	Source = string.gsub(Source, "local HorseCameraFollowController = require%([^\n]+%)", "local HorseCameraFollowController = nil")
	-- The native CameraUtils require spans two lines.
	local Start = string.find(Source, "local CameraUtils = require", 1, true)
	if Start then
		local Finish = assert(string.find(Source, ":: ModuleScript)", Start, true)) + #":: ModuleScript)" - 1
		Source = string.sub(Source, 1, Start - 1) .. "local CameraUtils = Dependencies.CameraUtils" .. string.sub(Source, Finish + 1)
	end
	Source = string.gsub(Source, "return CameraController%s*$", [[
Character, RootPart, Humanoid, HotbarController = Dependencies.Character, Dependencies.Root, Dependencies.Humanoid, Dependencies.Hotbar
Torso, HeadSubject = Dependencies.Torso, Dependencies.HeadSubject
HorseAnimationController = Dependencies.HorseAnimation
MenuController, CursorController = Dependencies.MenuController, Dependencies.Cursor
return { Controller=CameraController, Rotate=UpdateCharacterRotation, Mouse=UpdateMenuMouse,
 ReleaseForced=ReleaseForcedMouse, ApplyForced=ApplyForcedShiftLock, ReleaseRotation=ReleaseFirstPersonRotation,
 Prepare=PrepareNativeCamera, Present=UpdateShoulderCamera }
]])
	local Module = Instance.new("ModuleScript")
	Module.Name = "CameraControlsValidation"
	Module.Source = "return function(Dependencies)\nlocal workspace=Dependencies.Workspace\n"
		.. "local os={clock=Dependencies.Clock}\n" .. Source .. "\nend"
	Module.Parent = ReplicatedStorage
	local function Check(Condition: boolean, Message: string)
		assert(Condition, Message)
		Checks += 1
	end
	local Success, Error = pcall(function()
		local Test = require(ReplicatedStorage.CameraControlsValidation)(Dependencies)
		Check(not Test.Controller:IsFacingCamera(), "Free camera does not select directional combat dashes")
		Character:SetAttribute("WeaponEquipped", true)
		for _, Attribute in { "Attack", "Blocking", "ClientBlocking" } do
			Character:SetAttribute(Attribute, true)
			Check(Test.Controller:IsFacingCamera(), "Skills and blocking count as facing locks even with a free mouse")
			Character:SetAttribute(Attribute, false)
		end
		Character:SetAttribute("LockedOnEnemy", true)
		Check(Test.Controller:IsFacingCamera(), "The T target lock selects directional dashes")
		Character:SetAttribute("LockedOnEnemy", false)
		Attributes.MouseLocked = true
		local BeforeShiftLock = Root.CFrame.LookVector
		Camera.CFrame = CFrame.Angles(0, math.rad(90), 0)
		Test.Rotate(1)
		Check(not Test.Controller:IsFacingCamera(), "Shift lock alone does not select directional combat dashes")
		Check(Humanoid.AutoRotate and Root.CFrame.LookVector:Dot(BeforeShiftLock) > 0.999
			and RotationType == Enum.RotationType.MovementRelative,
			"Shift lock preserves movement rotation instead of facing the camera")
		Input.MouseBehavior = Enum.MouseBehavior.LockCenter
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter, "Shift lock keeps the cursor centered without owning body rotation")
		Character:SetAttribute("ClientBlocking", true)
		Test.Rotate(1)
		Check(Test.Controller:IsFacingCamera() and not Humanoid.AutoRotate and Root.CFrame.LookVector:Dot(Camera.CFrame.LookVector) > 0.999,
			"Blocking with shift lock still turns the character toward the camera")
		Character:SetAttribute("ClientBlocking", false)
		Test.Rotate(1)
		Check(Humanoid.AutoRotate and not Test.Controller:IsFacingCamera(), "Releasing block returns shift lock to movement rotation")
		Attributes.MouseLocked = false
		FirstPerson = true
		Root.CFrame = CFrame.Angles(0, math.rad(40), 0)
		Camera.CFrame = CFrame.Angles(0, math.rad(-90), 0)
		Test.Rotate(1)
		Check(not Humanoid.AutoRotate and Root.CFrame.LookVector:Dot(Humanoid.MoveDirection) > 0.999,
			"Entering first person uses movement direction without humanoid auto-rotation")
		Root.CFrame = CFrame.new(5, 0, 0) * CFrame.Angles(0, math.rad(-45), 0)
		Test.Rotate(1)
		Check(Root.Position.X == 5 and Root.CFrame.LookVector:Dot(Humanoid.MoveDirection) > 0.999,
			"Walking in first person faces movement without changing position")
		Camera.CFrame = CFrame.identity
		Character:SetAttribute("ClientAttacking", true)
		Test.Rotate(1)
		Check(Root.CFrame.LookVector:Dot(Camera.CFrame.LookVector) > 0.999,
			"An attack can still turn the body toward the aim direction")
		Character:SetAttribute("Attacking", true)
		Character:SetAttribute("ClientAttacking", false)
		Now = 3
		Test.Rotate(1)
		Check(Test.Controller:IsFacingCamera(), "The server attack keeps aim active after the local flag clears")
		Character:SetAttribute("Attacking", false)
		Test.Rotate(1)
		Now = 4.99
		Camera.CFrame = CFrame.Angles(0, math.rad(90), 0)
		Test.Rotate(1)
		Check(Root.CFrame.LookVector:Dot(Camera.CFrame.LookVector) > 0.999,
			"The body still follows the camera just before the two-second hold expires")
		Now = 5
		Test.Rotate(1)
		Check(not Test.Controller:IsFacingCamera() and Root.CFrame.LookVector:Dot(Humanoid.MoveDirection) > 0.999,
			"First person returns to facing movement after two seconds")
		FirstPerson = false
		Test.Rotate(1)
		Check(Humanoid.AutoRotate, "Leaving first person restores movement rotation")
		Character:SetAttribute("StrongAttack", true)
		Test.Rotate(1)
		Character:SetAttribute("StrongAttack", false)
		Test.Rotate(1)
		Now = 6
		Character:SetAttribute("ClientStrongAttack", true)
		Test.Rotate(1)
		Character:SetAttribute("ClientStrongAttack", false)
		Test.Rotate(1)
		Now = 7
		Test.Rotate(1)
		Check(not Humanoid.AutoRotate and Test.Controller:IsFacingCamera(), "A new heavy attack restarts the hold")
		Now = 8
		Test.Rotate(1)
		Check(Humanoid.AutoRotate and not Test.Controller:IsFacingCamera(), "Third person restores auto-rotation after the hold")
		Character:SetAttribute("ClientBlocking", true)
		Test.Rotate(1)
		Check(not Humanoid.AutoRotate and Root.CFrame.LookVector:Dot(Camera.CFrame.LookVector) > 0.999,
			"Third-person aim owns body rotation instead of fighting movement auto-rotation")
		Character:SetAttribute("ClientBlocking", false)
		Test.Rotate(1)
		Check(Humanoid.AutoRotate, "Releasing third-person aim returns body rotation to movement")

		Character:SetAttribute("ClientAttacking", true)
		Test.Rotate(1)
		Character:SetAttribute("ClientAttacking", false)
		Test.Rotate(1)
		Check(Test.Controller:IsFacingCamera(), "The attack hold is active before mounting")
		local HorseRoot = Instance.new("Part")
		HorseRoot.Anchored = true
		HorseRoot.Parent = Fixture
		local Saddle = Instance.new("Weld")
		Saddle.Part0, Saddle.Part1 = HorseRoot, Root
		Saddle.C0 = CFrame.new(0, 3, 0)
		Root.CFrame = HorseRoot.CFrame * Saddle.C0
		Saddle.Parent = HorseRoot
		local HorseHeading, SaddlePose = HorseRoot.CFrame, Root.CFrame
		Camera.CFrame = CFrame.Angles(0, math.rad(-90), 0)
		Character:SetAttribute("InHorse", true)
		Test.Rotate(1)
		Check(not Test.Controller:IsFacingCamera() and not Humanoid.AutoRotate,
			"Mounting during the attack hold discards camera rotation without restoring auto-rotation")
		Check(Root.CFrame == SaddlePose and HorseRoot.CFrame == HorseHeading,
			"The post-attack camera leaves the welded rider and horse in place")

		Character:SetAttribute("Mounted", true)
		Character:SetAttribute("InHorse", false)
		Character:SetAttribute("BowDrawing", true)
		FirstPerson = true
		Test.Rotate(1)
		Check(Root.CFrame == SaddlePose and HorseRoot.CFrame == HorseHeading,
			"Aiming in first person cannot turn the horse even when only Mounted is replicated")
		Character:SetAttribute("BowDrawing", false)
		Test.Rotate(1)
		Check(Root.CFrame == SaddlePose and HorseRoot.CFrame == HorseHeading,
			"First-person movement does not rotate the saddle")

		HorseRoot:Destroy()
		Character:SetAttribute("Mounted", false)
		Humanoid.AutoRotate = true
		FirstPerson = false
		Test.Rotate(1)
		Check(not Test.Controller:IsFacingCamera() and Humanoid.AutoRotate and Root.CFrame == SaddlePose,
			"Dismounting within the old attack window does not restore its facing lock")
		Character:SetAttribute("ClientAttacking", true)
		Test.Rotate(1)
		Check(Root.CFrame.LookVector:Dot(Camera.CFrame.LookVector) > 0.999,
			"A new attack on foot can face the camera again")
		Character:SetAttribute("ClientAttacking", false)
		Test.Rotate(1)
		Now += 3
		Test.Rotate(1)

		Input.MouseBehavior = Enum.MouseBehavior.LockCenter
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.Default, "Free third person clears a stale centered mouse")
		RightMouse = true
		Input.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition, "Dragging the camera keeps the native right mouse behavior")
		RightMouse = false
		FirstPerson = true
		Input.MouseBehavior = Enum.MouseBehavior.LockCenter
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter, "First person retains its intentional cursor lock")
		FirstPerson = false
		Character:SetAttribute("LockedOnEnemy", true)
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter, "Target lock retains its intentional cursor lock")
		Character:SetAttribute("LockedOnEnemy", false)
		Input.MouseBehavior = Enum.MouseBehavior.Default
		Test.Controller:SetForcedShiftLock("Bow", true)
		Test.ApplyForced()
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter, "Ranged aim applies a temporary mouse lock")
		Test.ReleaseForced()
		Test.ApplyForced()
		Test.Controller:SetForcedShiftLock("Bow", false)
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.Default, "Ending ranged aim releases the cursor after repeated native camera frames")

		Attributes.MouseLocked = true
		Utils.setMouseBehaviorOverride(Enum.MouseBehavior.LockCenter)
		Test.Controller:SetForcedShiftLock("Bow", true)
		Test.ApplyForced()
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter and not Input.MouseIconEnabled,
			"Equipping with native shift lock keeps the mouse centered and hides the icon for the ranged reticle")
		Test.Prepare(1 / 60)
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter,
			"The ranged mouse lock never releases native shift lock before a camera update")
		Test.ApplyForced()
		Test.Controller:SetForcedShiftLock("Bow", false)
		Check(Input.MouseBehavior == Enum.MouseBehavior.LockCenter and Input.MouseIconEnabled,
			"Unequipping restores the icon without recentering the native shift-lock mouse")
		Attributes.MouseLocked = false
		Utils.restoreMouseBehavior()

		Menu = true
		Input.MouseBehavior = Enum.MouseBehavior.LockCenter
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.Default and Input.MouseIconEnabled, "Menus always release the cursor")
		Menu = false
		Test.Mouse()
		Check(Input.MouseBehavior == Enum.MouseBehavior.Default, "Closing a menu cannot restore an obsolete centered mouse")

		local ShiftLockIcon = "rbxassetid://85123929661336"
		Attributes.MouseLocked = true
		Utils.setMouseBehaviorOverride(Enum.MouseBehavior.LockCenter)
		Utils.setMouseIconOverride(ShiftLockIcon)
		Menu = true
		Test.Mouse()
		Test.Mouse()
		Check(Input.MouseIcon == "" and Input.MouseBehavior == Enum.MouseBehavior.Default, "Menus show the default arrow during shift lock")
		Menu = false
		Test.Mouse()
		Check(Input.MouseIcon == ShiftLockIcon and Attributes.MouseLocked, "Closing a menu restores the shift-lock cursor")
		SkillTree.Enabled = true
		Input.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		Test.Mouse()
		Check(Input.MouseIcon == "" and Input.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition,
			"The skill tree shows the default arrow without interrupting its drag")
		SkillTree.Enabled = false
		Input.MouseBehavior = Enum.MouseBehavior.Default
		Test.Mouse()
		Check(Input.MouseIcon == ShiftLockIcon, "Closing the skill tree restores the shift-lock cursor")
		Menu = true
		Test.Mouse()
		Attributes.MouseLocked = false
		Utils.restoreMouseIcon()
		Menu = false
		Test.Mouse()
		Check(Input.MouseIcon == "" and Input.MouseBehavior == Enum.MouseBehavior.Default, "Disabling shift lock in a menu keeps the default arrow")
		Menu = true
		Attributes.MouseLocked = true
		Utils.setMouseIconOverride(ShiftLockIcon)
		Test.Mouse()
		Check(Input.MouseIcon == "", "Enabling shift lock in a menu keeps the default arrow")
		Menu = false
		Test.Mouse()
		Attributes.MouseLocked = false
		Utils.restoreMouseIcon()
		Test.Mouse()
		Check(Input.MouseIcon == "", "Restoring the shift-lock cursor preserves its original fallback")

		Attributes.CameraShake, Attributes.FovEffects = true, true
		Character:SetAttribute("InHorse", true)
		local Native = CFrame.new(0, 0, 10)
		Camera.CFrame, Camera.Focus = Native, CFrame.identity
		local function StepCamera(): number
			Test.Present(1 / 60)
			local Bob = Camera.CFrame.Position.Y
			assert(math.abs(Camera.Focus.Position.Y - Bob) < 0.001, "The focus follows the vertical bob")
			Test.Prepare(1 / 60)
			assert(Camera.CFrame == Native and Camera.Focus == CFrame.identity, "Mounted motion never accumulates in native camera input")
			return Bob
		end
		Root.AssemblyLinearVelocity = Vector3.new(0, -30, 0)
		Check(StepCamera() == 0 and Camera.FieldOfView == 70, "Vertical motion alone does not drive either mounted effect")
		Root.AssemblyLinearVelocity = Vector3.new(17.6, 0, 0)
		local MinBob, MaxBob = 0, 0
		for Frame = 1, 120 do
			GaitBounce = 0.15 * math.sin(Frame * 0.44)
			local Bob = StepCamera()
			assert(math.abs(Bob - GaitBounce) < 0.001, "The camera matches this frame's horse animation sample")
			MinBob, MaxBob = math.min(MinBob, Bob), math.max(MaxBob, Bob)
		end
		local TrotFov = Camera.FieldOfView
		Check(MinBob < -0.1 and MaxBob > 0.1 and TrotFov > 70, "Trotting bobs vertically and opens the field of view")
		Root.AssemblyLinearVelocity = Vector3.new(80, 0, 0)
		for _ = 1, 120 do
			StepCamera()
		end
		Check(Camera.FieldOfView > TrotFov and math.abs(Camera.FieldOfView - 82) < 0.001
			and Test.Controller:GetBaseFieldOfView(Camera) == 70, "Galloping widens FOV without accumulating into the base")
		Attributes.CameraShake = false
		Camera.FieldOfView = 62
		Check(StepCamera() == 0 and math.abs(Camera.FieldOfView - 74) < 0.001,
			"Camera shake can be disabled independently and FOV composes with the latest zoom")
		Character:SetAttribute("InHorse", false)
		Check(StepCamera() == 0 and Camera.FieldOfView > 62 and Camera.FieldOfView < 74, "Dismount smooths the FOV back down")
		for _ = 1, 120 do
			StepCamera()
		end
		Check(Camera.FieldOfView == 62, "Dismount restores the exact latest base FOV")
		Character:SetAttribute("InHorse", true)
		StepCamera()
		Attributes.FovEffects = false
		Check(StepCamera() == 0 and Camera.FieldOfView == 62, "The FOV setting removes the mounted zoom")
		Attributes.FovEffects = true
		StepCamera()
		Camera.CameraType = Enum.CameraType.Scriptable
		Test.Present(1 / 60)
		Check(Camera.FieldOfView == 62 and Camera.CFrame == Native, "Scripted cameras take over without either mounted effect")

		Character:SetAttribute("InHorse", false)
		Camera.CameraType = Enum.CameraType.Custom
		Camera.CameraSubject = HeadSubject
		Root.CFrame = CFrame.new(9, 3, 5)
		Torso.CFrame = Root.CFrame * CFrame.new(1.2, 0.5, -1.4) * CFrame.Angles(0.4, 0.8, -0.3)
		local LocalOffset = CFrame.new(0.35, 0.7, -0.45)
		Test.Controller:SetCustomCameraSubjectCFrameOffset(LocalOffset)
		Test.Prepare(1)
		Attributes.AnimationsInfluence = true
		local TorsoTarget = Torso.CFrame * LocalOffset
		local SubjectTarget = Vector3.new(TorsoTarget.X, Root.Position.Y + 0.7 + 0.5 * 0.18, TorsoTarget.Z)
		local Before = HeadSubject.Position
		Test.Prepare(1 / 60)
		Check((HeadSubject.Position - Before:Lerp(SubjectTarget, 0.35)).Magnitude < 0.0001,
			"The camera subject smooths both horizontal axes and keeps the vertical animation weighting")

		for _, ShiftLocked in { false, true } do
			Attributes.MouseLocked = ShiftLocked
			Test.Prepare(1)
			Check((HeadSubject.Position - SubjectTarget).Magnitude < 0.0001,
				"The camera subject uses the torso-local horizontal offset with or without shift lock")

			local NativeFocus = HeadSubject.Position + Vector3.xAxis * (if ShiftLocked then 1.75 else 0)
			Camera.Focus = CFrame.new(NativeFocus)
			Camera.CFrame = CFrame.new(NativeFocus + Vector3.zAxis * 10)
			Test.Present(1)
			local Focus = Camera.Focus.Position
			Check(math.abs(Focus.X - (SubjectTarget.X + (if ShiftLocked then 2.15 else 0))) < 0.001
				and math.abs(Focus.Z - SubjectTarget.Z) < 0.001,
				"Shoulder offset composes with the subject's horizontal movement")
		end

		local Override = CFrame.new(2, 4, 8)
		Test.Controller:LerpHeadSubject(Override, 1)
		Test.Prepare(1)
		Check((HeadSubject.Position - Override.Position).Magnitude < 0.0001, "Explicit subject overrides still take precedence")

		Test.Controller:SetDefaultCameraSubjectCFrameOffset()
		Attributes.AnimationsInfluence = false
		Camera.CameraSubject = Humanoid
		Character:SetAttribute("InHorse", true)
		Mounting = true
		Root.CFrame = CFrame.new(18, 5, 6)
		Torso.CFrame = CFrame.new(20, 6, 6)
		Test.Prepare(1 / 60)
		Check(Camera.CameraSubject == HeadSubject and (HeadSubject.Position - Vector3.new(20, 6.9, 6)).Magnitude < 0.0001,
			"Mounting follows the animated rider immediately even with camera sway disabled")
		Torso.CFrame = CFrame.new(21, 8, 6)
		Test.Prepare(1 / 60)
		Check((HeadSubject.Position - Vector3.new(21, 8.9, 6)).Magnitude < 0.0001,
			"The camera follows the animated climb while the rider root holds still")
		Mounting = false
		Test.Prepare(1 / 60)
		Check(Camera.CameraSubject == Humanoid, "The camera restores its regular subject after mounting")
	end)
	Fixture:Destroy()
	Module:Destroy()
	assert(Success, tostring(Error))

	return tostring(Checks) .. " camera control checks passed"
end
