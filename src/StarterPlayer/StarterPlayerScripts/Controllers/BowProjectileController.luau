local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BowConfig = require(ReplicatedStorage.Shared.BowConfig)
local ClothCutConfig = require(ReplicatedStorage.Shared.ClothCutConfig)
local RangedWeaponConfig = require(ReplicatedStorage.Shared.RangedWeaponConfig)
local BowRaycast = require(ReplicatedStorage.Shared.Utils.BowRaycast)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local FastCast = require(ReplicatedStorage.Assets.Libraries.FastCast)
local BowProjectileController = Knit.CreateController({ Name = "BowProjectileController" })

type ClothTrace = { Position: Vector3, HitCloths: { [MeshPart]: boolean } }
type BodyImpact = { Frame: CFrame, IsAnimal: boolean }
type Shot = {
	Arrow: BasePart, Trail: Trail, Cast: any?,
	IsFirearm: boolean, CleanupAt: number?, Hit: boolean?,
	ClothTrace: ClothTrace?,
	Harmless: boolean?,
}
local Caster = FastCast.new()
local Shots: { [number]: Shot } = {}
local Container: Folder
local Template: BasePart
local TracerTemplate: BasePart
local AnimalController
local BirdController
local ClothController

local function RemoveHighlight(Arrow: BasePart)
	local Highlight = Arrow:FindFirstChild("OwnArrowHighlight")
	if Highlight then
		Highlight:Destroy()
	end
end

local function TraceCloth(Shot: Shot, Position: Vector3)
	local Trace = Shot.ClothTrace
	if not Trace or not ClothController then
		return
	end

	ClothController:HitByProjectile(Trace.Position, Position - Trace.Position, Shot.IsFirearm, Trace.HitCloths, true)
	Trace.Position = Position
end

local function FinishClothTrace(Shot: Shot, Position: Vector3, Velocity: Vector3)
	local Trace = Shot.ClothTrace
	if Trace and (Position - Trace.Position):Dot(Velocity) >= 0 then
		TraceCloth(Shot, Position)
	end
	Shot.ClothTrace = nil
end

local function DestroyShot(Id: number, Shot: Shot)
	if Shots[Id] ~= Shot then
		return
	end

	Shots[Id] = nil
	Shot.Arrow:Destroy()
end

local function WeldArrow(Arrow: BasePart, Part: BasePart)
	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Part
	Weld.Part1 = Arrow
	Weld.Parent = Arrow
	Arrow.Anchored = false
end

local function EmbedArrow(Arrow: BasePart, Part: BasePart, Impact: BodyImpact): boolean
	local Size = Part.Size
	local Thickness = if Impact.IsAnimal then Size.X else math.min(Size.X, Size.Y, Size.Z)
	local Depth = math.min(Arrow.Size.Z * 0.45, Thickness * 0.65)
	if Impact.IsAnimal then
		return AnimalController:AttachArrow(Part, Arrow, Impact.Frame, Depth)
	end

	Arrow.CFrame = Part.CFrame * Impact.Frame * CFrame.new(0, 0, Arrow.Size.Z * 0.5 - Depth)
	Arrow.Parent = Part
	WeldArrow(Arrow, Part)
	return true
end

local function ShowArrowImpact(Position: Vector3, Velocity: Vector3, Part: BasePart?, Impact: BodyImpact?)
	if not Part or not Part:IsA("BasePart") or not Part:IsDescendantOf(workspace) then
		return
	end

	local Arrow = Template:Clone()
	local Facing = if Velocity.Magnitude > 0.001 then Velocity else Vector3.zAxis
	Arrow.CFrame = BowConfig.GetArrowCFrame(Position, Facing, Arrow.Size.Z)
	Arrow.Parent = Container
	if Impact then
		if not EmbedArrow(Arrow, Part, Impact) then
			Arrow:Destroy()
			return
		end
	elseif not Part:IsA("Terrain") then
		WeldArrow(Arrow, Part)
	end
	Debris:AddItem(Arrow, 6)
end

local function FinishTracer(Id: number, Shot: Shot)
	local Deadline = os.clock() + Shot.Trail.Lifetime
	Shot.CleanupAt = Deadline
	task.delay(Shot.Trail.Lifetime, function()
		if Shot.CleanupAt == Deadline then
			DestroyShot(Id, Shot)
		end
	end)
end

local function AddTrail(Arrow: BasePart, Config: any): Trail
	local Width = if Config.IsFirearm then Config.TracerWidth else Config.ArrowTrailWidth
	local Attachments: { Attachment } = {}
	for _, Side in { -1, 1 } do
		local Attachment = Instance.new("Attachment")
		Attachment.Name = if Side < 0 then "ArrowTrailLeft" else "ArrowTrailRight"
		Attachment.Position = Vector3.new(Side * Width * 0.5, 0, Arrow.Size.Z * 0.5)
		Attachment.Parent = Arrow
		table.insert(Attachments, Attachment)
	end

	local Trail = Instance.new("Trail")
	Trail.Name = if Config.IsFirearm then "TanegashimaShotTrail" else "ArrowTrail"
	Trail.Attachment0 = Attachments[1]
	Trail.Attachment1 = Attachments[2]
	Trail.Lifetime = if Config.IsFirearm then Config.TracerLifetime else Config.ArrowTrailLifetime
	Trail.MaxLength = if Config.IsFirearm then Config.TracerLength else 0
	Trail.MinLength = 0.05
	Trail.FaceCamera = true
	Trail.LightEmission = if Config.IsFirearm then 1 else 0.7
	Trail.Color = ColorSequence.new(if Config.IsFirearm then Config.TracerColor else Color3.fromRGB(235, 235, 235))
	Trail.Transparency = NumberSequence.new(0.25, 1)
	Trail.WidthScale = NumberSequence.new(1, 0)
	Trail.Parent = Arrow
	return Trail
end

local function Launch(Id: number, Shooter: Player?, Origin: Vector3, Velocity: Vector3, Acceleration: Vector3,
	_ServerTime: number, ItemName: string?, Options: any?)
	local Config = RangedWeaponConfig.Get(ItemName)
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	local Character = if Options then Options.Character else Shooter and Shooter.Character
	local Excluded = BowRaycast.GetExclusions(Character)
	if Options then
		for _, Protected in Options.ProtectedCharacters do
			table.insert(Excluded, Protected)
		end
	end
	table.insert(Excluded, Container)
	if ClothController then
		-- ClothController tests the deformed triangles; the static collision mesh can truncate the segment before them.
		for _, Cloth in CollectionService:GetTagged("Cloth") do
			if Cloth:IsDescendantOf(workspace) then
				table.insert(Excluded, Cloth)
			end
		end
	end
	Params.FilterDescendantsInstances = Excluded

	local Behavior = FastCast.newBehavior()
	Behavior.Acceleration = Acceleration
	Behavior.MaxDistance = if Options then Options.MaxDistance else Config.MaxDistance
	Behavior.RaycastParams = Params
	Behavior.CanPierceFunction = BowRaycast.CanPierce
	Behavior.CosmeticBulletTemplate = if Config.IsFirearm then TracerTemplate else Template
	Behavior.CosmeticBulletContainer = Container
	local Cast = Caster:Fire(Origin, Velocity.Unit, Velocity, Behavior)
	Cast.UserData.Id = Id
	-- The server only replicates projectiles of the local player's Layer, so local visibility is its rule.
	Cast.UserData.CanHit = LayerUtil.CanLocalPlayerSee
	Cast.UserData.Harmless = Options and Options.Harmless
	Cast.UserData.ProtectedCharacters = Options and Options.ProtectedCharacters
	Cast.UserData.ProtectedPlayers = Options and Options.ProtectedPlayers
	local Arrow = Cast.RayInfo.CosmeticBulletObject :: BasePart
	Arrow.CFrame = BowConfig.GetArrowCFrame(Origin, Velocity, Arrow.Size.Z)
	if Shooter == Players.LocalPlayer and not Config.IsFirearm then
		local Highlight = Instance.new("Highlight")
		Highlight.Name = "OwnArrowHighlight"
		Highlight.Adornee = Arrow
		Highlight.FillColor = Color3.fromRGB(255, 40, 40)
		Highlight.OutlineColor = Color3.fromRGB(255, 40, 40)
		Highlight.FillTransparency = 0.5
		Highlight.OutlineTransparency = 0
		Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		Highlight.Parent = Arrow
	end
	local Shot: Shot = {
		Arrow = Arrow, Trail = AddTrail(Arrow, Config), Cast = Cast,
		IsFirearm = Config.IsFirearm,
		ClothTrace = if ClothController and Shooter == Players.LocalPlayer and not (Options and Options.Harmless)
			then { Position = Origin, HitCloths = {} } else nil,
		Harmless = Options and Options.Harmless,
	}
	Shots[Id] = Shot
	local FlightTime = if Options then Options.MaxFlightTime else Config.MaxFlightTime
	Debris:AddItem(Arrow, FlightTime + 6)
	task.delay(FlightTime + 6, function()
		if Shots[Id] == Shot then
			if Shot.Cast then
				Shot.Cast:Terminate()
			end
			DestroyShot(Id, Shot)
		end
	end)
end

function BowProjectileController.KnitInit()
	AnimalController = Knit.GetController("AnimalController")
	BirdController = Knit.GetController("BirdController")
	if ClothCutConfig.Enabled then
		ClothController = Knit.GetController("ClothController")
	end
end

function BowProjectileController.KnitStart()
	Container = Instance.new("Folder")
	Container.Name = "BowProjectiles"
	Container.Parent = workspace:FindFirstChild("VFX") or workspace
	Template = ReplicatedStorage.Assets.Models.Bow.Arrow:Clone() :: BasePart
	Template.Name = "Arrow"
	Template.Anchored = true
	Template.CanCollide = false
	Template.CanTouch = false
	Template.CanQuery = false
	Template.Massless = true
	Template.PivotOffset = CFrame.new(0, 0, -Template.Size.Z * 0.5)
	for _, Script in Template:QueryDescendants("LuaSourceContainer") do
		Script:Destroy()
	end

	TracerTemplate = Instance.new("Part")
	TracerTemplate.Name = "TanegashimaTracer"
	TracerTemplate.Size = Vector3.new(0.1, 0.1, 0.1)
	TracerTemplate.Transparency = 1
	TracerTemplate.Anchored = true
	TracerTemplate.CanCollide = false
	TracerTemplate.CanTouch = false
	TracerTemplate.CanQuery = false
	TracerTemplate.Massless = true

	Caster.LengthChanged:Connect(function(Cast: any, LastPoint: Vector3, Direction: Vector3, Length: number, Velocity: Vector3, Arrow: BasePart?)
		local Shot = Shots[Cast.UserData.Id]
		if not Shot or Shot.Hit then
			return
		end

		if not Shot.Harmless and BirdController:HitByProjectile(LastPoint, Direction * Length, Velocity) then
			RemoveHighlight(Shot.Arrow)
		end
		if Shot.ClothTrace then
			TraceCloth(Shot, LastPoint + Direction * Length)
		end

		if Arrow then
			local Facing = if Velocity.Magnitude > 0.001 then Velocity else Direction
			Arrow.CFrame = BowConfig.GetArrowCFrame(LastPoint + Direction * Length, Facing, Arrow.Size.Z)
		end
	end)
	Caster.CastTerminating:Connect(function(Cast: any)
		local Shot = Shots[Cast.UserData.Id]
		if Shot then
			Shot.Cast = nil
			Shot.Trail.Enabled = false
			if Shot.IsFirearm then
				FinishTracer(Cast.UserData.Id, Shot)
			end
		end
	end)
	Knit.GetService("BowService").Projectile:Connect(function(Action: string, Id: number, ...: any)
		if Action == "Launch" then
			Launch(Id, ...)
		elseif Action == "Deflect" then
			local NewId, Shooter, Position, Velocity, Acceleration, ServerTime, ItemName, Options = ...
			local Shot = Shots[Id]
			if Shot then
				if Shot.ClothTrace then
					FinishClothTrace(Shot, Options.ImpactPosition or Position, Options.IncomingVelocity or Velocity)
				end
				if Shot.Cast then
					Shot.Cast:Terminate()
				end
				DestroyShot(Id, Shot)
			end
			Launch(NewId, Shooter, Position, Velocity, Acceleration, ServerTime, ItemName, Options)
		elseif Action == "Hit" then
			local Position, Velocity, HitPart, _ImpactType, BodyImpact, ItemName = ...
			local Shot = Shots[Id]
			if not Shot then
				if not RangedWeaponConfig.Get(ItemName).IsFirearm then
					ShowArrowImpact(Position, Velocity, HitPart, BodyImpact)
				end
			elseif not Shot.Hit then
				Shot.Hit = true
				RemoveHighlight(Shot.Arrow)
				if Shot.ClothTrace then
					-- A close impact can arrive before the first local cast update.
					FinishClothTrace(Shot, Position, Velocity)
				end

				local Facing = if Velocity.Magnitude > 0.001 then Velocity else Shot.Arrow.CFrame.LookVector
				Shot.Arrow.CFrame = BowConfig.GetArrowCFrame(Position, Facing, Shot.Arrow.Size.Z)
				Shot.Trail.Enabled = false
				if Shot.Cast then
					Shot.Cast:Terminate()
				end
				if Shot.IsFirearm then
					FinishTracer(Id, Shot)
					return
				end
				if BodyImpact then
					if not HitPart or not HitPart:IsA("BasePart") or not HitPart:IsDescendantOf(workspace)
						or not EmbedArrow(Shot.Arrow, HitPart, BodyImpact) then
						DestroyShot(Id, Shot)
					end
					return
				end
				if HitPart and HitPart:IsA("BasePart") and not HitPart:IsA("Terrain") and HitPart:IsDescendantOf(workspace) then
					WeldArrow(Shot.Arrow, HitPart)
				end
			end
		end
	end)
end

return BowProjectileController
