local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local CreateMeshHumanoid = require(ReplicatedStorage.Shared.Utils.CreateMeshHumanoid)
local HorseRigController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseRigController)
local HorseHoofSoundController = require(Players.LocalPlayer.PlayerScripts.Client.Controllers.HorseAnimationController.HorseHoofSoundController)

local HorseAnimationController = Knit.CreateController({ Name = "HorseAnimationController" })
local Settings = HorseConfig.Animation
local Tracked: { [Model]: boolean } = {}
local Rigs: { [Model]: HorseRigController.Rig } = {}
local Hidden: { [Model]: boolean } = {}
local LayerController
local LocalMountedRig: HorseRigController.Rig?
local TargetFolder: Folder
local LookEvent: UnreliableRemoteEvent
local LookModel: Model? = nil
local LastLook: Vector3? = nil
local LookElapsed = 0
local LastLookTime = -math.huge

-- The meshes have a model of their own, so the AnimationController of the horse keeps playing.
local function KeepMeshTogether(Model: Model)
	local Meshes = Model:FindFirstChild(HorseConfig.MeshModelName) :: Model?
	if Meshes and not Meshes:FindFirstChildWhichIsA("Humanoid") then
		CreateMeshHumanoid(Meshes)
	end
end

local function GetRiderLook(Model: Model, Root: BasePart, Camera: Camera, DeltaTime: number, Now: number): Vector3?
	if Model:GetAttribute("RiderUserId") ~= Players.LocalPlayer.UserId then
		return nil
	end
	local Look = Settings.RiderLook
	if (Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude > Look.MaximumSpeed then
		LastLook = nil
		LookElapsed = Look.Interval
		return nil
	end
	if LookModel ~= Model then
		LookModel, LastLook = Model, nil
		LookElapsed = Look.Interval
	end
	LookElapsed += DeltaTime
	local Direction = Camera.CFrame.LookVector
	local Changed = not LastLook or LastLook:Dot(Direction) < math.cos(Look.MinimumChange)
	if LookElapsed >= Look.Interval and (Changed or Now - LastLookTime >= Look.KeepAlive) then
		LookElapsed = 0
		LastLook, LastLookTime = Direction, Now
		LookEvent:FireServer(Direction)
	end

	return Direction
end

local function RemoveRig(Model: Model): HorseRigController.Rig?
	local Rig = Rigs[Model]
	if not Rig then
		return nil
	end

	if LocalMountedRig == Rig then
		LocalMountedRig = nil
	end
	HorseRigController.Destroy(Rig)
	Rigs[Model] = nil

	return Rig
end

-- The rig's sounds and effects live outside the server model, so a horse in another Layer keeps no rig.
local function RefreshVisibility(Model: Model)
	if LayerUtil.CanLocalPlayerSee(Model) then
		Hidden[Model] = nil
		return
	end

	Hidden[Model] = true
	local Rig = RemoveRig(Model)
	if Rig then
		-- Particles already emitted would otherwise outlive the horse in the Layer it left.
		Rig.Targets:Destroy()
	end
end

local function RefreshEntity(Entity: Instance)
	for Model in Tracked do
		if Model == Entity or Model:IsDescendantOf(Entity) then
			RefreshVisibility(Model)
		end
	end
end

local function TrackHorse(Object: Instance)
	if Object:IsA("Model") then
		Tracked[Object] = true
		RefreshVisibility(Object)
	end
end

local function RemoveHorse(Object: Instance)
	if not Object:IsA("Model") then
		return
	end

	RemoveRig(Object)
	Tracked[Object] = nil
	Hidden[Object] = nil
end

local function GetQuality(Root: BasePart, Camera: Camera): number
	local Offset = Root.Position - Camera.CFrame.Position
	local Distance = Offset.Magnitude
	if Distance > Settings.MaxDistance then
		return 0
	end
	if Distance > 30 and Offset.Unit:Dot(Camera.CFrame.LookVector) < -0.15 then
		return if Distance <= HorseConfig.HoofSounds.RollOffMaxDistance then 1 else 0
	end

	return if Distance <= Settings.FullDistance then 2 else 1
end

local function Animate(DeltaTime: number, RenderPass: boolean)
	local Camera = workspace.CurrentCamera
	if not Camera then
		return
	end

	local Now = workspace:GetServerTimeNow()
	for Model in Tracked do
		if Hidden[Model] or not Model:IsDescendantOf(workspace) then
			continue
		end
		local LocalRider = Model:GetAttribute("RiderUserId") == Players.LocalPlayer.UserId
		local LocalPassenger = Model:GetAttribute("PassengerUserId") == Players.LocalPlayer.UserId
		local LocalMounted = LocalRider or LocalPassenger
		local Smooth = Settings.SmoothLocalRider and LocalMounted
		if Smooth ~= RenderPass then
			continue
		end

		local Rig = Rigs[Model]
		if not Rig then
			KeepMeshTogether(Model)
			Rig = HorseRigController.Create(Model, TargetFolder)
			Rigs[Model] = Rig
		end
		if not Rig or not Rig.Root.Parent then
			continue
		end
		if LocalMounted then
			LocalMountedRig = Rig
		end

		local Quality = if Smooth then 2 else GetQuality(Rig.Root, Camera)
		if Quality == 0 then
			HorseRigController.SetQuality(Rig, 0)
			continue
		end

		Rig.Elapsed += DeltaTime
		if Quality == 2 or Rig.Elapsed >= Settings.DistantInterval or Rig.Quality ~= Quality then
			local Elapsed = Rig.Elapsed
			Rig.Elapsed = 0
			local Look = GetRiderLook(Model, Rig.Root, Camera, Elapsed, Now)
			HorseRigController.Update(Rig, Elapsed, Now, Quality, Smooth, Look)
		end
	end
end

-- The local driver's jump, shown at once instead of waiting for the server.
function HorseAnimationController:PlayJump(Model: Model, Duration: number)
	local Rig = Rigs[Model]
	if Rig then
		HorseRigController.Jump(Rig, Duration)
	end
end

-- The part of the jump the horse is in, so its rider moves along with it.
function HorseAnimationController:GetJump(Model: Model?): (HorseRigController.JumpPhase?, number)
	local Rig = Model and Rigs[Model]
	if not Rig or Rig.Quality ~= 2 then
		return nil, 0
	end

	return HorseRigController.GetJump(Rig)
end

function HorseAnimationController:GetRiderGaitBounce(RiderRoot: BasePart): number?
	local Rig = LocalMountedRig
	if not Rig or Rig.Quality <= 0 then
		return nil
	end

	local UserId = Players.LocalPlayer.UserId
	local Joint = if Rig.Model:GetAttribute("RiderUserId") == UserId then Rig.Rider.Joint
		elseif Rig.Model:GetAttribute("PassengerUserId") == UserId then Rig.Passenger.Joint else nil
	if Joint and Joint.Parent and Joint.Part1 == RiderRoot then
		return Rig.GaitBounce
	end
	return nil
end

function HorseAnimationController:IsRiderMounting(RiderRoot: BasePart): boolean
	local Rig = LocalMountedRig
	if not Rig or Rig.Quality <= 0 then
		return false
	end

	for _, Rider in { Rig.Rider, Rig.Passenger } do
		if Rider.Joint and Rider.Joint.Parent and Rider.Joint.Part1 == RiderRoot then
			return Rider.Mounting == true
		end
	end
	return false
end

function HorseAnimationController.KnitInit()
	LayerController = Knit.GetController("LayerController")
end

function HorseAnimationController.KnitStart()
	HorseHoofSoundController.Preload()
	LookEvent = ReplicatedStorage.Assets.Events:WaitForChild("HorseLook") :: UnreliableRemoteEvent
	TargetFolder = Instance.new("Folder")
	TargetFolder.Name = "ClientHorseAnimation"
	TargetFolder.Parent = workspace

	CollectionService:GetInstanceAddedSignal(HorseConfig.Tag):Connect(TrackHorse)
	CollectionService:GetInstanceRemovedSignal(HorseConfig.Tag):Connect(RemoveHorse)
	for _, Model in CollectionService:GetTagged(HorseConfig.Tag) do
		TrackHorse(Model)
	end
	LayerController:OnVisibilityChanged(RefreshEntity)

	RunService.PreSimulation:Connect(function(DeltaTime: number)
		Animate(DeltaTime, false)
	end)
	-- Update the mounted pose before the camera samples this frame's gait motion.
	RunService:BindToRenderStep("LocalHorseAnimation", Enum.RenderPriority.Camera.Value - 3, function(DeltaTime: number)
		Animate(DeltaTime, true)
	end)
end

return HorseAnimationController
