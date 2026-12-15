local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)

-- Draws every player's bobber and fishing line from the attributes FishingService replicates:
-- FishingBobber (where it landed) and FishingPhase (how it should move).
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
local BOBBER_COLOR = Color3.fromRGB(220, 50, 45)
local CAP_COLOR = Color3.fromRGB(245, 245, 240)
local RIPPLE_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RIPPLE_START = 0.6
local RIPPLE_END = 4.5

local Visuals: { [Model]: Visual } = {}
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

local function BuildVisual(Character: Model, Surface: Vector3): Visual
	local Folder = Instance.new("Folder")
	Folder.Name = Character.Name

	local Bobber = NewPart("Bobber", Enum.PartType.Ball, Vector3.one * BOBBER_SIZE, BOBBER_COLOR)
	local Cap = NewPart("Cap", Enum.PartType.Ball, Vector3.one * BOBBER_SIZE * 0.55, CAP_COLOR)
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
	Bobber.CFrame = CFrame.new(CastFrom)
	Cap.CFrame = CFrame.new(CastFrom + CAP_OFFSET)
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
		StartedAt = os.clock(),
		Landed = false,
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
		Position = Visual.Surface + GetFloatOffset(Phase, Now)
	end
	Visual.Bobber.CFrame = CFrame.new(Position)
	Visual.Cap.CFrame = CFrame.new(Position + CAP_OFFSET)

	-- Less sag as the line stretches out over a long cast.
	local Sag = math.min(LINE_SAG, (Tip - Position).Magnitude * 0.25)
	Visual.Line.CurveSize0 = Sag
	Visual.Line.CurveSize1 = -Sag * 0.3
end

local function RenderStep()
	local Now = os.clock()
	for _, Visual in Visuals do
		UpdateVisual(Visual, Now)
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
	if next(Visuals) == nil and RenderConnection then
		RenderConnection:Disconnect()
		RenderConnection = nil
	end
end

local function Refresh(Character: Model)
	local Surface = Character:GetAttribute("FishingBobber")
	if typeof(Surface) ~= "Vector3" or not Character:IsDescendantOf(workspace) then
		RemoveVisual(Character)
		return
	end

	RemoveVisual(Character)
	Visuals[Character] = BuildVisual(Character, Surface)
	-- The local player already heard their own cast when they let go.
	local Root = Character.PrimaryPart
	if Root and Character ~= Players.LocalPlayer.Character then
		AudioController:Play3D(FishingConfig.Sounds.Cast, Root)
	end
	if not RenderConnection then
		RenderConnection = RunService.RenderStepped:Connect(RenderStep)
	end
end

local function WatchCharacter(Character: Model)
	Character:GetAttributeChangedSignal("FishingBobber"):Connect(function()
		Refresh(Character)
	end)
	Character.Destroying:Connect(function()
		RemoveVisual(Character)
	end)
	Character.AncestryChanged:Connect(function()
		if not Character:IsDescendantOf(workspace) then
			RemoveVisual(Character)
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
end

return FishingBobberController
