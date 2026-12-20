local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local WaterService = Knit.CreateService({ Name = "WaterService" })
local SkillService, CarryService, HorseService, WetnessService
local SAMPLE_INTERVAL = 0.15
local NPC_INTERVAL = 0.3
local OCEAN_ENTRY_DEPTH = 1.25
local OCEAN_EXIT_DEPTH = 5.5
local MOUNTED_WATER_DEPTH = 0.25
local MOUNTED_GROUND_DEPTH = 12
local RAGDOLL_WATER_DRAG = 0.65

type WaterHandler = () -> boolean
type NPCState = { Spawn: CFrame, LastPosition: Vector3?, OnWater: WaterHandler? }
local NPCs: { [Model]: NPCState } = {}
local Floats: { [Model]: AlignPosition } = setmetatable({}, { __mode = "k" })
local Params = RaycastParams.new()
Params.RespectCanCollide = true

local function GetSurface(Character: Model, Part: BasePart, Depth: number, WaveDepth: number, GroundDepth: number, Horse: Model?): (number?, boolean)
	local Entities = workspace:FindFirstChild("Entity")
	local Excluded: { Instance } = if Entities then { Character, Entities } else { Character }
	if Horse then
		table.insert(Excluded, Horse)
	end
	Params.FilterDescendantsInstances = Excluded
	local Position = Part.Position
	local Surface = Water.GetSurfaceY(Position, Params, Depth)
	if Surface then
		return Surface, false
	end
	Surface = Water.GetWaveContactY(Position, Params, WaveDepth, GroundDepth)
	return Surface, Surface ~= nil
end

function WaterService:TrackNPC(Character: Model, OnWater: WaterHandler?)
	local State = NPCs[Character]
	if State then
		if OnWater then
			State.OnWater = OnWater
		end
		return
	end
	if not Character.PrimaryPart then
		return
	end

	NPCs[Character] = { Spawn = Character:GetPivot(), OnWater = OnWater }
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	end
	Character.Destroying:Once(function()
		NPCs[Character] = nil
	end)
end

local function RecoverNPC(Character: Model, State: NPCState)
	local Root = Character.PrimaryPart
	if not Root or not Character:IsDescendantOf(workspace) or Character:GetAttribute("Died")
		or Root.Position == State.LastPosition then
		return
	end
	State.LastPosition = Root.Position
	if not GetSurface(Character, Root, 2, OCEAN_ENTRY_DEPTH, 4) then
		return
	end
	if State.OnWater and State.OnWater() then
		return
	end

	local Spawn = Character:GetAttribute("SpawnCFrame")
	local Destination = if typeof(Spawn) == "CFrame" then Spawn else State.Spawn
	Character:PivotTo(Destination)
	for _, Part in Character:QueryDescendants("BasePart") :: { BasePart } do
		Part.AssemblyLinearVelocity = Vector3.zero
		Part.AssemblyAngularVelocity = Vector3.zero
	end
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Humanoid:MoveTo(Root.Position)
	end
end

local function GetRagdollWeight(Character: Model): number
	local Seen: { [BasePart]: boolean } = {}
	local Mass = 0
	for _, Part in Character:GetChildren() do
		if Part:IsA("BasePart") then
			local Assembly = Part.AssemblyRootPart
			if Assembly and not Assembly.Anchored and not Seen[Assembly] then
				Seen[Assembly] = true
				Mass += Assembly.AssemblyMass
			end
		end
	end
	return Mass * workspace.Gravity
end

local function AddRagdollDrag(Root: BasePart, Attachment: Attachment, Weight: number)
	-- Brake the horizontal plane on the physics owner while the float supports height.
	local Drag = Instance.new("LinearVelocity")
	Drag.Name = "WaterRagdollDrag"
	Drag.Attachment0 = Attachment
	Drag.RelativeTo = Enum.ActuatorRelativeTo.World
	Drag.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	Drag.PrimaryTangentAxis = Vector3.xAxis
	Drag.SecondaryTangentAxis = Vector3.zAxis
	Drag.PlaneVelocity = Vector2.zero
	Drag.ForceLimitsEnabled = true
	Drag.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	Drag.MaxForce = Weight * RAGDOLL_WATER_DRAG

	-- Let the short knockback actuator finish pushing before applying resistance to the remaining motion.
	local function UpdateDrag(Child: Instance)
		if Child.Name == "Knockback" then
			Drag.Enabled = Root:FindFirstChild("Knockback") == nil
		end
	end
	Drag.Enabled = Root:FindFirstChild("Knockback") == nil
	Drag.Parent = Attachment
	local Added = Root.ChildAdded:Connect(UpdateDrag)
	local Removed = Root.ChildRemoved:Connect(UpdateDrag)
	Attachment.Destroying:Once(function()
		Added:Disconnect()
		Removed:Disconnect()
	end)
end

local function SetFloating(Character: Model, Root: BasePart, Body: BasePart, Surface: number?)
	local Float = Floats[Character]
	if Float and (Surface == nil or Float.Parent ~= Body) then
		local Attachment = Float.Attachment0
		Float:Destroy()
		if Attachment then
			Attachment:Destroy()
		end
		Floats[Character] = nil
		Float = nil
	end
	if Surface == nil then
		return
	end
	if not Float then
		local Attachment = Instance.new("Attachment")
		Attachment.Name = "WaterFloatAttachment"
		Attachment.Parent = Body
		local Weight = GetRagdollWeight(Character)
		Float = Instance.new("AlignPosition")
		Float.Name = "WaterFloat"
		Float.Attachment0 = Attachment
		Float.Mode = Enum.PositionAlignmentMode.OneAttachment
		Float.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		Float.ForceRelativeTo = Enum.ActuatorRelativeTo.World
		Float.ApplyAtCenterOfMass = true
		Float.MaxAxesForce = Vector3.yAxis * (Weight * 4)
		Float.MaxVelocity = 30
		Float.Responsiveness = 15
		Float.Parent = Body
		Floats[Character] = Float

		AddRagdollDrag(Root, Attachment, Weight)
	end
	Float.Position = Vector3.new(Body.Position.X, Surface + 0.2, Body.Position.Z)
end

function WaterService:IsFloating(Character: Model): boolean
	local Float = Floats[Character]
	local Attachment = Float and Float.Attachment0
	return Float ~= nil and Attachment ~= nil and math.abs(Attachment.WorldPosition.Y - Float.Position.Y) <= 3
end

local function SetInWater(Player: Player, Character: Model, Humanoid: Humanoid, Wet: boolean)
	if Wet == (Character:GetAttribute("InWater") == true) then
		return
	end
	Character:SetAttribute("InWater", Wet)
	if not Wet then
		return
	end

	WetnessService:Soak(Player, Character)

	for _, Attribute in { "Running", "Blocking", "Climbing", "WallRunning", "Vaulting", "Rolling" } do
		if Character:GetAttribute(Attribute) then
			Character:SetAttribute(Attribute, false)
		end
	end
	SkillService:TryCancelSkillData(Character)
	Humanoid:UnequipTools()
	CarryService:Release(Character)
end

local function UpdatePlayer(Player: Player, Character: Model)
	local Root = Character.PrimaryPart
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Root or not Humanoid or not Character:IsDescendantOf(workspace) then
		return
	end

	local Ragdoll = Character:GetAttribute("Ragdoll") == true
	local Torso = Character:FindFirstChild("Torso")
	local Body = if Ragdoll and Torso and Torso:IsA("BasePart") then Torso else Root
	local WasSwimming = Character:GetAttribute("OceanSwimming") == true
	local Active = Humanoid.Health > 0 and not Character:GetAttribute("Died")
		and not Character:GetAttribute("Carried") and not Character:GetAttribute("CameraCutscene")
		and not Character:GetAttribute("RealmTeleporting")
	local Horse = HorseService:GetMountedHorse(Player)
	local Surface: number?
	local Ocean = false
	if Active then
		local WaveDepth = if WasSwimming or Floats[Character] then OCEAN_EXIT_DEPTH else OCEAN_ENTRY_DEPTH
		local LegHeight = if Humanoid.RigType == Enum.HumanoidRigType.R6 then Root.Size.Y else 0
		local GroundDepth = if Ragdoll then Body.Size.Y * 0.5 + 0.75
			else Root.Size.Y * 0.5 + Humanoid.HipHeight + LegHeight + 0.35
		if Horse then
			Surface, Ocean = GetSurface(Character, Body, MOUNTED_WATER_DEPTH, MOUNTED_WATER_DEPTH, MOUNTED_GROUND_DEPTH, Horse)
		else
			Surface, Ocean = GetSurface(Character, Body, if Ragdoll then 0.75 else 1.5, WaveDepth, GroundDepth)
		end
	end

	local Wet = Active and (Surface ~= nil or Humanoid:GetState() == Enum.HumanoidStateType.Swimming)
	if Wet and Horse then
		HorseService:Dismount(Player, "Water")
	end
	SetInWater(Player, Character, Humanoid, Wet)
	local Swimming = Ocean and not Ragdoll and not Character:GetAttribute("RagdollRecoveryId") and not Humanoid.SeatPart
	if Swimming ~= WasSwimming then
		Character:SetAttribute("OceanSwimming", Swimming == true)
	end
	SetFloating(Character, Root, Body, if Ragdoll then Surface else nil)
end

local function DisableWaterBarrier(Object: Instance)
	if Object:IsA("BasePart") and Object.Transparency == 1 then
		Object.CanCollide = false
		Object.CanQuery = false
	end
end

function WaterService.KnitInit()
	SkillService = Knit.GetService("SkillService")
	CarryService = Knit.GetService("CarryService")
	HorseService = Knit.GetService("HorseService")
	WetnessService = Knit.GetService("WetnessService")
end

function WaterService.KnitStart()
	local Barriers = workspace:FindFirstChild("WaterParts")
	if Barriers then
		Barriers.DescendantAdded:Connect(DisableWaterBarrier)
		for _, Part in Barriers:QueryDescendants("BasePart") do
			DisableWaterBarrier(Part)
		end
	end

	local StaticNPCs = workspace:FindFirstChild("NPCs")
	if StaticNPCs then
		local function Track(Humanoid: Instance)
			local Model = Humanoid.Parent
			if Humanoid:IsA("Humanoid") and Model and Model:IsA("Model") then
				task.defer(function()
					if Model:IsDescendantOf(StaticNPCs) then
						WaterService:TrackNPC(Model)
					end
				end)
			end
		end
		StaticNPCs.DescendantAdded:Connect(Track)
		for _, Humanoid in StaticNPCs:QueryDescendants("Humanoid") do
			Track(Humanoid)
		end
	end

	local Elapsed, NPCElapsed = 0, 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		NPCElapsed += DeltaTime
		if Elapsed >= SAMPLE_INTERVAL then
			Elapsed %= SAMPLE_INTERVAL
			for _, Player in Players:GetPlayers() do
				local Character = Player.Character
				if Character and Character:GetAttribute("Loaded") then
					UpdatePlayer(Player, Character)
				end
			end
		end
		if NPCElapsed >= NPC_INTERVAL then
			NPCElapsed %= NPC_INTERVAL
			for Character, State in NPCs do
				RecoverNPC(Character, State)
			end
		end
	end)
end

return WaterService
