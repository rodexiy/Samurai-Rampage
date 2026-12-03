local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

type WispGroup = {
	Center: Vector3?,
	Wisps: { BasePart },
}

local KitsuneWispController = {}
local Player = Players.LocalPlayer
local Groups: { [Model]: WispGroup } = {}
local RenderConnection: RBXScriptConnection?
local Template: BasePart?

local WispCount = 3
local FullOrbit = math.pi * 2
local OrbitSpeed = 0.5
local AngleStep = FullOrbit / WispCount
local RenderDistanceSquared = 160 ^ 2
local SnapDistanceSquared = 45 ^ 2

local function ClearWisps(Group: WispGroup)
	for _, Wisp in Group.Wisps do
		Wisp:Destroy()
	end
	table.clear(Group.Wisps)
	Group.Center = nil
end

local function Untrack(Character: Model)
	local Group = Groups[Character]
	if Group then
		ClearWisps(Group)
		Groups[Character] = nil
	end
end

local function UpdateWisps(Group: WispGroup, Position: Vector3, Angle: number, Alpha: number)
	local VFX: Instance?
	if #Group.Wisps == 0 then
		VFX = workspace:FindFirstChild("VFX")
		if not VFX or not Template then
			return
		end

		for Index = 1, WispCount do
			local Wisp = Template:Clone()
			Wisp.Anchored = true
			Wisp.CanCollide = false
			Wisp.CanTouch = false
			Wisp.CanQuery = false
			Wisp.CastShadow = false
			Group.Wisps[Index] = Wisp
		end
	end

	local Center = Group.Center
	if Center then
		local Offset = Position - Center
		if Offset:Dot(Offset) < SnapDistanceSquared then
			Position = Center:Lerp(Position, Alpha)
		end
	end
	Group.Center = Position

	for Index, Wisp in Group.Wisps do
		local Phase = Angle + (Index - 1) * AngleStep
		Wisp.Position = Position + Vector3.new(
			math.cos(Phase) * 3.5,
			1.25 + math.sin(Phase * 2) * 0.55,
			math.sin(Phase) * 3.5
		)
		if VFX then
			Wisp.Parent = VFX
		end
	end
end

local function Step(DeltaTime: number)
	local Angle = (workspace:GetServerTimeNow() * OrbitSpeed) % FullOrbit
	local Alpha = 1 - math.exp(-8 * DeltaTime)
	local Camera = workspace.CurrentCamera
	local CameraPosition = if Camera then Camera.CFrame.Position else nil

	for Character, Group in Groups do
		if not Character:IsDescendantOf(workspace) or Character:GetAttribute("Died") then
			Untrack(Character)
			continue
		end

		local Root = Character.PrimaryPart
		if Root and CameraPosition then
			local Position = Root.Position
			local Offset = Position - CameraPosition
			if Character == Player.Character or Offset:Dot(Offset) <= RenderDistanceSquared then
				UpdateWisps(Group, Position, Angle, Alpha)
				continue
			end
		end

		if Group.Center then
			ClearWisps(Group)
		end
	end

	if not next(Groups) and RenderConnection then
		RenderConnection:Disconnect()
		RenderConnection = nil
	end
end

local function SyncCharacter(Character: Instance)
	if not Template or not Character:IsA("Model") then
		return
	end

	if not Character:HasTag("KitsuneWisps") or not Character:IsDescendantOf(workspace) then
		Untrack(Character)
		return
	end

	if Groups[Character] then
		return
	end

	Groups[Character] = { Wisps = {} }
	if not RenderConnection then
		RenderConnection = RunService.PreRender:Connect(Step)
	end
end

function KitsuneWispController.Sync(Data: { Character: Model })
	SyncCharacter(Data.Character)
end

function KitsuneWispController.Start()
	local Wisp = ReplicatedStorage.Assets.VFX.Races.Kitsune:FindFirstChild("Wisp")
	if not Wisp or not Wisp:IsA("BasePart") then
		return
	end
	Template = Wisp

	-- The tag also restores active summons for late joins and characters that stream back in.
	CollectionService:GetInstanceAddedSignal("KitsuneWisps"):Connect(SyncCharacter)
	CollectionService:GetInstanceRemovedSignal("KitsuneWisps"):Connect(SyncCharacter)

	for _, Character in CollectionService:GetTagged("KitsuneWisps") do
		SyncCharacter(Character)
	end
end

return KitsuneWispController
