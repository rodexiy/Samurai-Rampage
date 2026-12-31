local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local Player = Players.LocalPlayer
local Character = Player.Character
assert(Character, "[Climb] Character was not available.")

local Humanoid = Character:FindFirstChildWhichIsA("Humanoid") or Character:WaitForChild("Humanoid", 5) :: Humanoid?
assert(Humanoid, "[Climb] Humanoid was not available.")

local StaminaService
local MovementService
local DeviceController
local AnimationController
local SkillTreeController
local AlertController
local MoveVector

local Validate = require(ReplicatedStorage.Shared.Validate)

local AlignPosition: AlignPosition?
local AlignOrientation: AlignOrientation?

local ClimbSpeed = 10
local MaxClimbNormalY = 0.75
local MinimumWallDot = math.cos(math.rad(50))
local WallOffset = 1.5
local WallProbeDepth = 3
local SeamProbeOffset = 0.55
local SmallSurfaceTolerance = 0.35
local ContactGrace = 0.15
local CornerSettleTime = 0.5
local MaxFrameTravel = 0.85

local SeamProbes = {
	Vector3.xAxis * SeamProbeOffset,
	-Vector3.xAxis * SeamProbeOffset,
	Vector3.yAxis * SeamProbeOffset,
	-Vector3.yAxis * SeamProbeOffset,
	Vector3.new(1, 1, 0) * SeamProbeOffset,
	Vector3.new(-1, 1, 0) * SeamProbeOffset,
	Vector3.new(1, -1, 0) * SeamProbeOffset,
	Vector3.new(-1, -1, 0) * SeamProbeOffset,
}

local MoveAnimation: AnimationTrack
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local LayerQuery = require(ReplicatedStorage.Shared.Utils.LayerQuery)

local function StopClimb(DontApplyForce: boolean?)
	local PositionConstraint = AlignPosition
	if not PositionConstraint then
		return
	end

	AlignPosition = nil
	RunService:UnbindFromRenderStep("Climbing")
	PositionConstraint:Destroy()
	if AlignOrientation then
		AlignOrientation:Destroy()
		AlignOrientation = nil
	end

	if MoveAnimation then
		MoveAnimation:Stop()
	end

	Humanoid.PlatformStand = false
	Character:SetAttribute("Climbing", false)
	SetAutoRotate(Character, true)

	local Root = Character.PrimaryPart
	if not DontApplyForce and Root and not Root.Anchored then
		Root:ApplyImpulse(Vector3.yAxis * (2 * Root.AssemblyMass))
	end

	task.spawn(function()
		if MovementService then
			MovementService:Climb(false)
		end
	end)
end

local RayParams = RaycastParams.new()
RayParams.RespectCanCollide = true
RayParams.FilterType = Enum.RaycastFilterType.Exclude

local function refreshFilters()
	local Filter: { Instance } = LayerQuery.AppendHidden({ Character })
	local Entity = workspace:FindFirstChild("Entity")

	if Entity then
		table.insert(Filter, Entity)
	end

	for _, Instance in CollectionService:GetTagged("Unclimbable") do
		table.insert(Filter, Instance)
	end

	RayParams.FilterDescendantsInstances = Filter
end

refreshFilters()

local function GetPosition(Ray: RaycastResult): Vector3
	return Ray.Position + Ray.Normal * WallOffset
end

local function setupMoveVector()
	local PlayerScripts = Player:WaitForChild("PlayerScripts", 5)
	if not PlayerScripts then
		warn("[Climb] PlayerScripts was not available; falling back to keyboard climb input.")
		return
	end

	local PlayerModule = PlayerScripts:WaitForChild("PlayerModule", 5)
	if not PlayerModule then
		warn("[Climb] PlayerModule was not available; falling back to keyboard climb input.")
		return
	end

	local ControlModule = PlayerModule:WaitForChild("ControlModule", 5)
	if not ControlModule then
		warn("[Climb] ControlModule was not available; falling back to keyboard climb input.")
		return
	end

	MoveVector = require(ControlModule)
end

local function GetClimbInput(): Vector2
	if Humanoid.MoveDirection.Magnitude == 0 then
		return Vector2.zero
	end

	local Direction = if MoveVector then MoveVector:GetMoveVector() else Vector3.zero
	local X, Y = Direction.X, -Direction.Z
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		X = 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		X = -1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		Y = 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		Y = -1
	end

	return Vector2.new(X, Y)
end

local function GetExtentAlong(Part: BasePart, Axis: Vector3): number
	local Frame, Size = Part.CFrame, Part.Size
	return math.abs(Frame.RightVector:Dot(Axis)) * Size.X
		+ math.abs(Frame.UpVector:Dot(Axis)) * Size.Y
		+ math.abs(Frame.LookVector:Dot(Axis)) * Size.Z
end

local function filterPart(Ray: RaycastResult, AllowSmallSurface: boolean?): boolean
	local Part = Ray.Instance

	if not Part or math.abs(Ray.Normal.Y) > MaxClimbNormalY or CollectionService:HasTag(Part, "Unclimbable") then
		return false
	end

	local Surface: Instance? = Part
	while Surface and Surface ~= workspace do
		if Surface:HasTag("Door") or Surface:HasTag("Windows") then
			return false
		end

		Surface = Surface.Parent
	end

	if Part:IsA("Terrain") then
		return Ray.Material ~= Enum.Material.Water
	end

	if not Part:IsA("BasePart") then
		return false
	end
	if AllowSmallSurface then
		return true
	end

	local Face = CFrame.lookAlong(Ray.Position, -Ray.Normal)
	return GetExtentAlong(Part, Face.RightVector) > 0.35 and GetExtentAlong(Part, Face.UpVector) > 0.35
end

local function IsWallContact(Hit: RaycastResult?, Facing: Vector3): boolean
	return Hit ~= nil and Hit.Normal:Dot(-Facing) >= MinimumWallDot
		and filterPart(Hit, math.abs(Hit.Distance - WallOffset) <= SmallSurfaceTolerance)
end

local function FindWall(Frame: CFrame): RaycastResult?
	local Direction = Frame.LookVector * WallProbeDepth
	local Hit = workspace:Raycast(Frame.Position, Direction, RayParams)
	if IsWallContact(Hit, Frame.LookVector) then
		return Hit
	end

	-- A ray through the seam can miss while the player's hands still have a nearby face to hold.
	for _, Offset in SeamProbes do
		Hit = workspace:Raycast(Frame:PointToWorldSpace(Offset), Direction, RayParams)
		if IsWallContact(Hit, Frame.LookVector) then
			return Hit
		end
	end

	return nil
end

local function FindCorner(Origin: Vector3, Side: Vector3): RaycastResult?
	local Hit = workspace:Raycast(Origin, Side * WallOffset, RayParams)
	if Hit and Hit.Normal:Dot(-Side) >= MinimumWallDot and filterPart(Hit) then
		return Hit
	end

	return nil
end

local function FindOutsideCorner(Frame: CFrame, Side: Vector3): RaycastResult?
	local Inset = Frame.LookVector * (WallOffset + 0.25)
	local Origin = Frame.Position + Inset
	if workspace:Raycast(Origin, -Inset, RayParams) then
		return nil
	end

	return FindCorner(Origin, -Side)
end

local function IsGroundBelow(Position: Vector3): boolean
	local Hit = workspace:Raycast(Position, -Vector3.yAxis * 2, RayParams)
	return Hit ~= nil and Hit.Normal.Y > MaxClimbNormalY
end

local Climb = {
	callback = function(inputState: Enum.UserInputState, _inputObject: InputObject?)
		if inputState ~= Enum.UserInputState.Begin then
			return
		end

		if Character:GetAttribute("LearningWallRun") then
			AlertController:Alert("Cannot climb while learning wall run", "Error")
			return
		end
		if AlignPosition then
			StopClimb(true)
			return
		end

		if not Validate:CanClimb(Character) or Humanoid.PlatformStand then
			return
		end

		local Root = Character.PrimaryPart
		local RootAttachment = Root and Root:FindFirstChild("RootAttachment")
		if not RootAttachment or not RootAttachment:IsA("Attachment") then
			return
		end

		refreshFilters()

		local FindRay = workspace:Raycast(Character:GetPivot().Position, Character:GetPivot().LookVector * 3, RayParams)

		if not FindRay then
			return
		end

		if not filterPart(FindRay) then
			return
		end

		task.spawn(function()
			MovementService:Climb(true)
		end)
		Character:SetAttribute("Climbing", true)

		if SkillTreeController:IsSkillUnlocked("Climb Speed") then
			ClimbSpeed = 15
		else
			ClimbSpeed = 10
		end

		Humanoid.PlatformStand = true
		SetAutoRotate(Character, false)

		local PositionConstraint = Instance.new("AlignPosition")
		PositionConstraint.Mode = Enum.PositionAlignmentMode.OneAttachment
		PositionConstraint.Attachment0 = RootAttachment
		PositionConstraint.RigidityEnabled = true
		PositionConstraint.Position = GetPosition(FindRay)
		PositionConstraint.Parent = Character
		AlignPosition = PositionConstraint

		local OrientationConstraint = Instance.new("AlignOrientation")
		OrientationConstraint.Mode = Enum.OrientationAlignmentMode.OneAttachment
		OrientationConstraint.Attachment0 = RootAttachment
		OrientationConstraint.RigidityEnabled = true
		OrientationConstraint.CFrame = CFrame.lookAlong(FindRay.Position, -FindRay.Normal)
		OrientationConstraint.Parent = Character
		AlignOrientation = OrientationConstraint

		task.spawn(function()
			local Drain = SkillTreeController:IsSkillUnlocked("No Climb Stamina Drain")
			while Character:GetAttribute("Climbing") do
				if not Drain or Character:GetAttribute("InCombat") then
					StaminaService:RemoveStamina(2.5)
				end
				task.wait(1)
			end
		end)

		if MoveAnimation and not MoveAnimation.IsPlaying then
			MoveAnimation:Play()
		end

		local MissingContact = 0
		local CornerTime = 0

		local function TurnCorner(Hit: RaycastResult)
			PositionConstraint.Position = GetPosition(Hit)
			OrientationConstraint.CFrame = CFrame.lookAlong(Hit.Position, -Hit.Normal)
			MissingContact = 0
			CornerTime = CornerSettleTime
		end

		RunService:BindToRenderStep("Climbing", Enum.RenderPriority.Character.Value + 1, function(Delta: number)
			if Character:GetAttribute("Stamina") < 1 or Character:GetAttribute("BeenHitted") then
				StopClimb(true)
				return
			end

			local Pivot = Character:GetPivot()
			local Facing = OrientationConstraint.CFrame.LookVector
			if CornerTime > 0 then
				CornerTime -= Delta
				if CornerTime > 0 and ((Pivot.Position - PositionConstraint.Position).Magnitude > 0.5
					or (Pivot.LookVector - Facing).Magnitude > 0.5) then
					return
				end
				CornerTime = 0
			end

			local Input = GetClimbInput()
			if Input.Y < 0 and IsGroundBelow(Pivot.Position) then
				StopClimb()
				return
			end

			local Frame = CFrame.lookAlong(Pivot.Position, Facing)
			if Input.Y > 0 and workspace:Raycast(Frame.Position, Frame.UpVector * WallOffset, RayParams) then
				Input = Vector2.new(Input.X, 0)
			end

			local Side = Frame.RightVector * math.sign(Input.X)
			if Input.X ~= 0 then
				-- Test at body depth so shallow trim between panels does not trigger a corner turn.
				local Corner = FindCorner(Frame.Position, Side)
				if Corner then
					TurnCorner(Corner)
					return
				end
			end

			local Travel = math.min(Delta * ClimbSpeed, MaxFrameTravel)
			local Step = if Input.Magnitude > 0 then Input.Unit * Travel else Vector2.zero
			local NextFrame = Frame * CFrame.new(Step.X, Step.Y, 0)
			local Wall = FindWall(NextFrame)
			if Wall then
				-- Keep movement at the intended center, even when only an offset ray hits the wall.
				local Depth = (Wall.Position - NextFrame.Position):Dot(Wall.Normal)
				PositionConstraint.Position = NextFrame.Position + Wall.Normal * (Depth + WallOffset)
				OrientationConstraint.CFrame = CFrame.lookAlong(Wall.Position, -Wall.Normal)
				MissingContact = 0

				if MoveAnimation then
					local Speed = if Input.Y ~= 0 then Input.Y elseif Input.X ~= 0 then 1 else 0
					MoveAnimation:AdjustSpeed(Speed)
				end
				return
			end

			if Input.X ~= 0 then
				local Corner = FindOutsideCorner(NextFrame, Side)
				if Corner then
					TurnCorner(Corner)
					return
				end
			end

			if MoveAnimation then
				MoveAnimation:AdjustSpeed(0)
			end
			MissingContact += Delta
			if MissingContact >= ContactGrace then
				StopClimb()
			end
		end)
	end,

	keys = { Enum.KeyCode.G },
}

function Climb.Start()
	StaminaService = Knit.GetService("StaminaService")
	MovementService = Knit.GetService("MovementService")
	DeviceController = Knit.GetController("DeviceController")
	AnimationController = Knit.GetController("AnimationController")
	SkillTreeController = Knit.GetController("SkillTreeController")
	AlertController = Knit.GetController("AlertController")

	local Animator = AnimationController:GetAnimator(Character)
	MoveAnimation = Animator:LoadAnimation(ReplicatedStorage.Assets.Animations.Misc.Climb.Move)

	task.spawn(setupMoveVector)

	DeviceController:BindAction("Climb", Climb.callback, "Climb", UDim2.fromScale(0.1, 0.2))

	Character:GetAttributeChangedSignal("Climbing"):Connect(function()
		if not Character:GetAttribute("Climbing") then
			StopClimb(true)
		end
	end)
	Character:GetAttributeChangedSignal("Downed"):Connect(function()
		if Character:GetAttribute("Downed") then
			StopClimb(true)
		end
	end)
end

return Climb
