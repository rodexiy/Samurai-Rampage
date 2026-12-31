local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local FishingRodRig = require(ReplicatedStorage.Shared.Utils.FishingRodRig)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local WaveFunction = require(ReplicatedStorage.Shared.WaveFunction)

-- Draws fishing lines and bobbers, and shows confirmed catches in the angler's hand.
local FishingBobberController = Knit.CreateController({ Name = "FishingBobberController" })

local AudioController

type Visual = {
	Character: Model,
	Folder: Folder,
	Bobber: BasePart,
	Cap: BasePart,
	Tip: Attachment,
	Float: Attachment,
	Line: Beam,
	Surface: Vector3,
	CastFrom: Vector3,
	StartedAt: number,
	Landed: boolean,
	LastPhase: string?,
	WaveOrigin: Vector3?,
}

type CatchVisual = {
	Fish: BasePart,
	Hand: BasePart,
	GripOffset: CFrame,
	Origin: Vector3,
	ArcHeight: number,
	StartedAt: number,
}

local BOBBER_SIZE = 0.6
local CAP_OFFSET = Vector3.new(0, BOBBER_SIZE * 0.32, 0)
local ARC_HEIGHT = 7
local BOB_HEIGHT = 0.08
local BOB_SPEED = 2.2
local BITE_DEPTH = 0.35
local BITE_SHAKE = 0.14
local BITE_SPEED = 26
local REEL_SHAKE = 0.25
local REEL_SPEED = 14
local LINE_SAG = 2.5
local LINE_COLOR = Color3.fromRGB(235, 235, 225)
local BOBBER_COLOR = Color3.fromRGB(70, 42, 0)
local CAP_COLOR = Color3.fromRGB(70, 42, 0)
local RIPPLE_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RIPPLE_START = 0.6
local RIPPLE_END = 4.5
local NPC_CAST_DISTANCE = 12
local CATCH_FLIGHT_TIME = 0.45
-- On an NPC for as long as it fishes with a player (NpcFishingTripService).
local FISHING_NPC_TAG = "FishingNpc"

local Visuals: { [Model]: Visual } = {}
local Catches: { [Model]: CatchVisual } = {}
local NpcRods: { [Model]: Model } = {}
local NpcConnections: { [Instance]: { RBXScriptConnection } } = {}
local Container: Folder
local RenderConnection: RBXScriptConnection? = nil

local function NewPart(Name: string, Shape: Enum.PartType, Size: Vector3, Color: Color3): Part
	local Part = Instance.new("Part")
	Part.Name = Name
	Part.Shape = Shape
	Part.Size = Size
	Part.Color = Color
	Part.Material = Enum.Material.SmoothPlastic
	Part.Anchored = true
	Part.CanCollide = false
	Part.CanQuery = false
	Part.CanTouch = false
	Part.CastShadow = false

	return Part
end

local function SpawnRipple(Position: Vector3)
	local Ring = NewPart("Ripple", Enum.PartType.Cylinder, Vector3.new(0.05, RIPPLE_START, RIPPLE_START), CAP_COLOR)
	Ring.Transparency = 0.35
	Ring.CFrame = CFrame.new(Position) * CFrame.Angles(0, 0, math.rad(90))
	Ring.Parent = Container

	local Tween = TweenService:Create(Ring, RIPPLE_INFO, {
		Size = Vector3.new(0.05, RIPPLE_END, RIPPLE_END),
		Transparency = 1,
	})
	Tween.Completed:Once(function()
		Ring:Destroy()
	end)
	Tween:Play()
end

local function GetRodTip(Character: Model): Vector3?
	local Rod = Character:FindFirstChild(FishingConfig.ToolName)
	local Mesh = Rod and Rod:FindFirstChild(FishingConfig.RodPartName)
	if not Mesh or not Mesh:IsA("BasePart") then
		return nil
	end

	local Tip = Mesh:FindFirstChild(FishingConfig.LineAttachmentName)
	return if Tip and Tip:IsA("Attachment") then Tip.WorldPosition else Mesh.Position
end

local function BuildVisual(Character: Model, Surface: Vector3, Landed: boolean): Visual
	local Folder = Instance.new("Folder")
	Folder.Name = Character.Name

	local Bobber = NewPart("Bobber", Enum.PartType.Ball, Vector3.one * BOBBER_SIZE, BOBBER_COLOR)
	local Cap = NewPart("Cap", Enum.PartType.Ball, Vector3.one * BOBBER_SIZE * 0.55, CAP_COLOR)
	Cap.Material = Enum.Material.Wood
	Bobber.Material = Enum.Material.Wood

	Cap.Parent = Folder

	-- Both ends point down, so the beam's curve makes the line sag between rod and bobber.
	local Down = CFrame.fromMatrix(Vector3.zero, -Vector3.yAxis, Vector3.xAxis)
	local Tip = Instance.new("Attachment")
	Tip.Name = "FishingLineTip"
	Tip.CFrame = Down
	Tip.Parent = workspace.Terrain

	local Float = Instance.new("Attachment")
	Float.Name = "LineAttachment"
	Float.CFrame = Down
	Float.Position = Vector3.new(0, BOBBER_SIZE * 0.4, 0)
	Float.Parent = Bobber

	local Line = Instance.new("Beam")
	Line.Name = "Line"
	Line.Attachment0 = Tip
	Line.Attachment1 = Float
	Line.Width0 = 0.04
	Line.Width1 = 0.04
	Line.Segments = 16
	Line.FaceCamera = true
	Line.LightInfluence = 1
	Line.Color = ColorSequence.new(LINE_COLOR)
	Line.Transparency = NumberSequence.new(0.15)
	Line.Parent = Bobber

	local CastFrom = GetRodTip(Character) or Surface
	local Position = if Landed then Surface else CastFrom
	Bobber.CFrame = CFrame.new(Position)
	Cap.CFrame = CFrame.new(Position + CAP_OFFSET)
	Tip.WorldPosition = CastFrom
	Bobber.Parent = Folder
	Folder.Parent = Container

	return {
		Character = Character,
		Folder = Folder,
		Bobber = Bobber,
		Cap = Cap,
		Tip = Tip,
		Float = Float,
		Line = Line,
		Surface = Surface,
		CastFrom = CastFrom,
		StartedAt = os.clock() - (if Landed then FishingConfig.Cast.LandDelay else 0),
		Landed = Landed,
		LastPhase = nil,
	}
end

local function GetFloatOffset(Phase: string?, Time: number): Vector3
	if Phase == "Bite" then
		return Vector3.new(0, -BITE_DEPTH + math.sin(Time * BITE_SPEED) * BITE_SHAKE, 0)
	elseif Phase == "Reeling" then
		return Vector3.new(
			math.sin(Time * REEL_SPEED) * REEL_SHAKE,
			-BITE_DEPTH * 0.6,
			math.cos(Time * REEL_SPEED * 0.8) * REEL_SHAKE
		)
	end

	return Vector3.new(0, math.sin(Time * BOB_SPEED) * BOB_HEIGHT, 0)
end

local function UpdateVisual(Visual: Visual, Now: number)
	local Tip = GetRodTip(Visual.Character) or Visual.CastFrom
	Visual.Tip.WorldPosition = Tip

	local Elapsed = Now - Visual.StartedAt
	local Flight = FishingConfig.Cast.LandDelay
	local Position: Vector3
	if Elapsed < Flight then
		local Alpha = Elapsed / Flight
		Position = Visual.CastFrom:Lerp(Visual.Surface, Alpha) + Vector3.yAxis * (4 * ARC_HEIGHT * Alpha * (1 - Alpha))
	else
		if not Visual.Landed then
			Visual.Landed = true
			SpawnRipple(Visual.Surface)
			AudioController:Play3D(FishingConfig.Sounds.Splash, Visual.Bobber)
		end
		local Phase = Visual.Character:GetAttribute("FishingPhase")
		if Phase ~= Visual.LastPhase then
			Visual.LastPhase = Phase
			if Phase == "Bite" then
				SpawnRipple(Visual.Surface)
			end
		end
		local Surface = Visual.Surface
		if Visual.WaveOrigin then
			local Y = Water.GetWaveSurfaceY(Visual.WaveOrigin, FishingConfig.Cast.WaterSearchDepth, nil)
			local Rest = Vector3.new(Surface.X, WaveFunction.OceanPivotY, Surface.Z)
			local Displacement = WaveFunction:GetDisplacement(Rest, workspace:GetServerTimeNow())
			Surface = Vector3.new(Surface.X + Displacement.X, Y or Surface.Y, Surface.Z + Displacement.Z)
		end
		Position = Surface + GetFloatOffset(Phase, Now)
	end
	Visual.Bobber.CFrame = CFrame.new(Position)
	Visual.Cap.CFrame = CFrame.new(Position + CAP_OFFSET)

	-- Less sag as the line stretches out over a long cast.
	local Sag = math.min(LINE_SAG, (Tip - Position).Magnitude * 0.25)
	Visual.Line.CurveSize0 = Sag
	Visual.Line.CurveSize1 = -Sag * 0.3
end

local function StopRenderingIfIdle()
	if next(Visuals) == nil and next(Catches) == nil and RenderConnection then
		RenderConnection:Disconnect()
		RenderConnection = nil
	end
end

local function RemoveCatch(Character: Model)
	local Catch = Catches[Character]
	if Catch then
		Catches[Character] = nil
		Catch.Fish:Destroy()
		StopRenderingIfIdle()
	end
end

local function UpdateCatch(Character: Model, Catch: CatchVisual, Now: number)
	local Elapsed = Now - Catch.StartedAt
	if Elapsed >= FishingConfig.CatchDisplayTime or not Character:IsDescendantOf(workspace)
		or not Catch.Hand:IsDescendantOf(Character) or Character:GetAttribute("Died")
		or Character:GetAttribute("Downed") or Character:GetAttribute("Ragdoll") then
		RemoveCatch(Character)
		return
	end

	local Target = Catch.Hand.CFrame * Catch.GripOffset
	local Alpha = math.min(Elapsed / CATCH_FLIGHT_TIME, 1)
	local Lift = 4 * Catch.ArcHeight * Alpha * (1 - Alpha)
	local Position = Catch.Origin:Lerp(Target.Position, Alpha) + Vector3.yAxis * Lift
	Catch.Fish.CFrame = CFrame.new(Position) * Target.Rotation
end

local function RenderStep()
	local Now = os.clock()
	for _, Visual in Visuals do
		UpdateVisual(Visual, Now)
	end
	for Character, Catch in Catches do
		UpdateCatch(Character, Catch, Now)
	end
end

local function StartRendering()
	if not RenderConnection then
		RenderConnection = RunService.RenderStepped:Connect(RenderStep)
	end
end

local function RemoveVisual(Character: Model)
	local Visual = Visuals[Character]
	if not Visual then
		return
	end

	Visuals[Character] = nil
	Visual.Tip:Destroy()
	Visual.Folder:Destroy()
	StopRenderingIfIdle()
end

local function ShowVisual(Character: Model, Surface: Vector3, Landed: boolean): Visual
	local Visual = BuildVisual(Character, Surface, Landed)
	Visuals[Character] = Visual
	StartRendering()
	return Visual
end

function FishingBobberController:ShowCatch(Character: Model, FishName: string, Surface: Vector3)
	if not Container or not Character:IsDescendantOf(workspace) then
		return
	end

	local Hand = Character:FindFirstChild("LeftHand") or Character:FindFirstChild("Left Arm")
	local Tool = ReplicatedStorage.Assets.Tools:FindFirstChild(FishName)
	if not Hand or not Hand:IsA("BasePart") or not Tool or not Tool:IsA("Tool") then
		return
	end

	local Handle = Tool:FindFirstChild("Handle")
	local Mesh = Tool:FindFirstChild("Fish")
	if not Handle or not Handle:IsA("BasePart") or not Mesh or not Mesh:IsA("BasePart") then
		return
	end

	local Grip = Hand:FindFirstChild("LeftGripAttachment")
	local GripFrame = if Grip and Grip:IsA("Attachment") then Grip.CFrame else CFrame.new(0, -Hand.Size.Y * 0.5, 0)
	local Offset = GripFrame * Tool.Grip:Inverse() * Handle.CFrame:ToObjectSpace(Mesh.CFrame)
	local Bobber = Visuals[Character]
	local Origin = if Bobber and Bobber.Surface == Surface then Bobber.Bobber.Position else Surface

	RemoveCatch(Character)
	local Fish = Mesh:Clone()
	Fish.Name = "FishingCatch"
	Fish.Anchored = true
	Fish.CanCollide = false
	Fish.CanQuery = false
	Fish.CanTouch = false
	Fish.CFrame = CFrame.new(Origin) * (Hand.CFrame * Offset).Rotation
	Fish.Parent = Container
	Catches[Character] = {
		Fish = Fish,
		Hand = Hand,
		GripOffset = Offset,
		Origin = Origin,
		ArcHeight = math.clamp((Origin - Hand.Position).Magnitude * 0.18, 2, 5),
		StartedAt = os.clock(),
	}
	StartRendering()
end

local function Refresh(Character: Model)
	local Surface = Character:GetAttribute("FishingBobber")
	if typeof(Surface) ~= "Vector3" or not Character:IsDescendantOf(workspace) then
		RemoveVisual(Character)
		return
	end

	RemoveVisual(Character)
	ShowVisual(Character, Surface, false)
	-- The local player already heard their own cast when they let go.
	local Root = Character.PrimaryPart
	if Root and Character ~= Players.LocalPlayer.Character then
		AudioController:Play3D(FishingConfig.Sounds.Cast, Root)
	end
end

local function WatchCharacter(Character: Model)
	Character:GetAttributeChangedSignal("FishingBobber"):Connect(function()
		Refresh(Character)
	end)
	Character.Destroying:Connect(function()
		RemoveVisual(Character)
		RemoveCatch(Character)
	end)
	Character.AncestryChanged:Connect(function()
		if not Character:IsDescendantOf(workspace) then
			RemoveVisual(Character)
			RemoveCatch(Character)
		end
	end)
	if Character:GetAttribute("FishingBobber") then
		Refresh(Character)
	end
end

local function WatchPlayer(Player: Player)
	Player.CharacterAdded:Connect(WatchCharacter)
	if Player.Character then
		WatchCharacter(Player.Character)
	end
end

local function CreateNpcRod(Character: Model): Model?
	local Template = ReplicatedStorage.Assets.Tools.FishingRod:Clone()
	local Rod = Instance.new("Model")
	Rod.Name = FishingConfig.ToolName
	for _, Part in Template:GetChildren() do
		if Part:IsA("BasePart") then
			Part.Anchored = false
			Part.CanCollide = false
			Part.CanTouch = false
			Part.CanQuery = false
			Part.Massless = true
			Part.Parent = Rod
		end
	end
	Template:Destroy()

	if not FishingRodRig.Attach(Character, Rod) then
		Rod:Destroy()
		return nil
	end

	Rod.Parent = Character
	return Rod
end

local function ClearNpcFishing(Character: Model)
	RemoveVisual(Character)
	local Rod = NpcRods[Character]
	if Rod then
		NpcRods[Character] = nil
		FishingRodRig.Detach(Character, Rod)
		Rod:Destroy()
	end
end

local function RefreshNpcFishing(Character: Model)
	if Character:GetAttribute("RoutineActivity") ~= "Fishing" or Character:GetAttribute("Died") then
		ClearNpcFishing(Character)
		return
	end

	local Root = Character.PrimaryPart
	if NpcRods[Character] or not Root then
		return
	end

	local Rod = CreateNpcRod(Character)
	if not Rod then
		return
	end
	NpcRods[Character] = Rod

	local Origin = Root.Position + Root.CFrame.LookVector * NPC_CAST_DISTANCE + Vector3.yAxis * 4
	local Depth = FishingConfig.Cast.WaterSearchDepth
	local Probe = RaycastParams.new()
	Probe.RespectCanCollide = true
	Probe.FilterDescendantsInstances = { Character }
	local Hit = workspace:Raycast(Origin, -Vector3.yAxis * Depth, Probe)
	if Hit and Hit.Material == Enum.Material.Water then
		ShowVisual(Character, Hit.Position, true)
		return
	end

	local Y = Water.GetWaveSurfaceY(Origin, Depth, Hit)
	if Y then
		local Visual = ShowVisual(Character, Vector3.new(Origin.X, Y, Origin.Z), true)
		Visual.WaveOrigin = Origin
	end
end

local function WatchNpc(Instance: Instance)
	if not Instance:IsA("Model") or NpcConnections[Instance] then
		return
	end

	local function Update()
		RefreshNpcFishing(Instance)
	end
	NpcConnections[Instance] = {
		Instance:GetAttributeChangedSignal("RoutineActivity"):Connect(Update),
		Instance:GetAttributeChangedSignal("Died"):Connect(Update),
		Instance:GetPropertyChangedSignal("PrimaryPart"):Connect(Update),
	}
	Update()
end

-- Among the NPCs with a routine, only Kawashiri fishes.
local function WatchFisherman(Npc: Instance)
	if Npc.Name == "Kawashiri" then
		WatchNpc(Npc)
	end
end

local function UnwatchNpc(Instance: Instance)
	local Connections = NpcConnections[Instance]
	if not Connections then
		return
	end

	NpcConnections[Instance] = nil
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	ClearNpcFishing(Instance :: Model)
end

function FishingBobberController.KnitInit()
	AudioController = Knit.GetController("AudioController")
end

function FishingBobberController.KnitStart()
	Container = Instance.new("Folder")
	Container.Name = "FishingVisuals"
	Container.Parent = workspace

	Players.PlayerAdded:Connect(WatchPlayer)
	for _, Player in Players:GetPlayers() do
		WatchPlayer(Player)
	end

	CollectionService:GetInstanceAddedSignal("Npc"):Connect(WatchFisherman)
	CollectionService:GetInstanceRemovedSignal("Npc"):Connect(UnwatchNpc)
	for _, Npc in CollectionService:GetTagged("Npc") do
		WatchFisherman(Npc)
	end

	CollectionService:GetInstanceAddedSignal(FISHING_NPC_TAG):Connect(WatchNpc)
	CollectionService:GetInstanceRemovedSignal(FISHING_NPC_TAG):Connect(UnwatchNpc)
	for _, Npc in CollectionService:GetTagged(FISHING_NPC_TAG) do
		WatchNpc(Npc)
	end
end

return FishingBobberController
