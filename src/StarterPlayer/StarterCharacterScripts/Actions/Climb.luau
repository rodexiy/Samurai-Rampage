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

local AlignPosition
local AlignOrientation
local CantMove = false
local MoveBlockId = 0

local ClimbSpeed = 10
local MaxClimbNormalY = 0.75
local MaxClimbAngle = math.rad(50)

local MoveAnimation: AnimationTrack
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local LayerQuery = require(ReplicatedStorage.Shared.Utils.LayerQuery)

local function StopClimb(DontApplyForce: boolean?)
	local PositionConstraint = AlignPosition
	if not PositionConstraint then
		return
	end

	AlignPosition = nil
	MoveBlockId += 1
	CantMove = false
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

local OverParams = OverlapParams.new()
OverParams.FilterType = Enum.RaycastFilterType.Exclude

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
	OverParams.FilterDescendantsInstances = Filter
end

refreshFilters()

local function GetPosition(ray)
	return (CFrame.new(ray.Position, ray.Position + ray.Normal) * CFrame.new(0, 0, -1.5)).Position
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

local function getMoveVector()
	if MoveVector then
		return MoveVector:GetMoveVector()
	end

	return Vector3.zero
end

local function blockMove()
	MoveBlockId += 1
	local BlockId = MoveBlockId
	local Timeout = os.clock() + 0.5

	CantMove = true
	task.spawn(function()
		while Character:GetAttribute("Climbing") and AlignPosition and AlignOrientation and os.clock() < Timeout do
			local diffPos = (Character:GetPivot().Position - AlignPosition.Position).Magnitude
			local diffRot = (Character:GetPivot().LookVector - AlignOrientation.CFrame.LookVector).Magnitude

			if diffPos <= 0.5 and diffRot <= 0.5 then
				break
			end

			task.wait()
		end

		if BlockId == MoveBlockId then
			CantMove = false
		end
	end)
end

local function isTerrain(ray)
	return ray.Instance == workspace.Terrain or ray.Instance:IsA("Terrain")
end

local function filterPart(ray: RaycastResult): boolean
	local Part = ray.Instance

	if not Part or math.abs(ray.Normal.Y) > MaxClimbNormalY or CollectionService:HasTag(Part, "Unclimbable") then
		return false
	end

	local Surface: Instance? = Part
	while Surface and Surface ~= workspace do
		if Surface:HasTag("Door") or Surface:HasTag("Windows") then
			return false
		end

		Surface = Surface.Parent
	end

	if isTerrain(ray) then
		return ray.Material ~= Enum.Material.Water
	end

	if not Part:IsA("BasePart") then
		return false
	end

	local size1 = Part.CFrame:VectorToWorldSpace(Part.Size)
	local size = CFrame.new(ray.Position, ray.Position + ray.Normal):VectorToWorldSpace(size1)
	local WorldSize = Vector3.new(math.abs(size.X), math.abs(size.Y), math.abs(size.Z))

	return WorldSize.X > 0.35 and WorldSize.Y > 0.35
end

local function isGroundBelow()
	local BottomParts = workspace:GetPartBoundsInBox(
		Character:GetPivot() * CFrame.new(0, -1, 0),
		Vector3.new(1, 0.5, 1),
		OverParams
	)
	if #BottomParts > 0 then
		return true
	end

	local BottomRay = workspace:Raycast(Character:GetPivot().Position, Vector3.new(0, -2, 0), RayParams)
	return BottomRay and isTerrain(BottomRay) and BottomRay.Normal.Y > MaxClimbNormalY
end

local function getSurfaceAngle(ray)
	local Dot = math.clamp(Character:GetPivot().LookVector:Dot(-ray.Normal), -1, 1)
	return math.acos(Dot)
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

		AlignPosition = Instance.new("AlignPosition")
		AlignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
		AlignPosition.Attachment0 = RootAttachment
		AlignPosition.RigidityEnabled = true
		AlignPosition.Position = GetPosition(FindRay)
		AlignPosition.Parent = Character

		AlignOrientation = Instance.new("AlignOrientation")
		AlignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
		AlignOrientation.Attachment0 = RootAttachment
		AlignOrientation.RigidityEnabled = true
		AlignOrientation.CFrame = CFrame.new(FindRay.Position, FindRay.Position - FindRay.Normal)
		AlignOrientation.Parent = Character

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

		RunService:BindToRenderStep("Climbing", Enum.RenderPriority.Character.Value + 1, function(dt)
			if Character:GetAttribute("Stamina") < 1 or Character:GetAttribute("BeenHitted") then
				StopClimb(true)
				return
			end

			local CharacterX = Character:GetPivot():ToOrientation()
			if math.abs(math.deg(CharacterX)) > 45 then
				StopClimb()
				return
			end

			if CantMove then
				return
			end
			if Humanoid.MoveDirection.Magnitude == 0 then
				if MoveAnimation then
					MoveAnimation:AdjustSpeed(0)
				end

				return
			end

			local Direction = getMoveVector()
			local X = Direction.X
			local Y = -Direction.Z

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

			local AnimationSpeed = 1
			if Y ~= 0 then
				AnimationSpeed = Y
			end

			if MoveAnimation then
				MoveAnimation:AdjustSpeed(AnimationSpeed)
			end

			local vector = Vector2.new(X, Y)
			if vector.Magnitude == 0 then
				if MoveAnimation then
					MoveAnimation:AdjustSpeed(0)
				end

				return
			end
			vector = vector.Unit

			if isGroundBelow() and Y < 0 then
				StopClimb()
				return
			end

			local TopRay = workspace:Raycast(
				Character:GetPivot().Position,
				Character:GetPivot().UpVector * 1.5,
				RayParams
			)
			if TopRay and Y > 0 then
				return
			end

			if X ~= 0 then
				local SideRay = workspace:Raycast(
					(Character:GetPivot() * CFrame.new(0, 0, -1)).Position,
					(Character:GetPivot().RightVector * X) * 1.5,
					RayParams
				)

				if SideRay then
					if not filterPart(SideRay) then
						StopClimb()
						return
					end

					AlignPosition.Position = (
						CFrame.new(SideRay.Position, SideRay.Position - SideRay.Normal)
						* CFrame.new((X * 1), 0, 1.5)
					).Position
					AlignOrientation.CFrame = CFrame.new(SideRay.Position, SideRay.Position - SideRay.Normal)
					blockMove()
					return
				end
			end

			local FrontRay =
				workspace:Raycast(Character:GetPivot().Position, Character:GetPivot().LookVector * 3, RayParams)
			if FrontRay then
				if not filterPart(FrontRay) then
					StopClimb()
					return
				end
				local NewCFrame = CFrame.new(FrontRay.Position, FrontRay.Position - FrontRay.Normal)

				local angle = getSurfaceAngle(FrontRay)

				if angle > MaxClimbAngle then
					StopClimb()
					return
				end

				local Position = GetPosition(FrontRay)
				AlignPosition.Position = (CFrame.new(Position, Position - FrontRay.Normal) * CFrame.new(
					vector.X * dt * ClimbSpeed,
					vector.Y * dt * ClimbSpeed,
					0
				)).Position

				AlignOrientation.CFrame = NewCFrame
				return
			end

			local turnOrigin = Character:GetPivot().Position + (Character:GetPivot().LookVector * 1.75)

			local CheckTurnOriginRay =
				workspace:Raycast(turnOrigin, -(Character:GetPivot().LookVector * 1.75), RayParams)

			local turnDirection = (UserInputService:IsKeyDown(Enum.KeyCode.D) and -Character:GetPivot().RightVector)
				or Character:GetPivot().RightVector

			local TurnRay = workspace:Raycast(turnOrigin, turnDirection, RayParams)

			if not CheckTurnOriginRay and TurnRay then
				if FrontRay and FrontRay.Instance ~= FrontRay.Instance then
					return
				end

				if not filterPart(TurnRay) then
					StopClimb()
					return
				end
				AlignPosition.Position = GetPosition(TurnRay)
				AlignOrientation.CFrame = CFrame.new(TurnRay.Position, TurnRay.Position - TurnRay.Normal)

				blockMove()
			end

			if not FrontRay and not TurnRay then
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
	MoveAnimation = Animator:LoadAnimation(game.ReplicatedStorage.Assets.Animations.Misc.Climb.Move)

	task.spawn(setupMoveVector)

	DeviceController:BindAction("Climb", Climb.callback, "Climb", UDim2.fromScale(0.1, 0.2))

	Character:GetAttributeChangedSignal("Climbing"):Connect(function()
		if not Character:GetAttribute("Climbing") then
			StopClimb(true)
		end
	end)
end

return Climb
