local Pickaxe = {}

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local AnimationService = Knit.GetService("AnimationService")
local DebounceService = Knit.GetService("DebounceService")
local ResourceService = Knit.GetService("ResourceService")
local RenderService = Knit.GetService("RenderService")
local RealmService = Knit.GetService("RealmService")

local OresParams = OverlapParams.new()
OresParams.FilterType = Enum.RaycastFilterType.Include
local ImpactParams = RaycastParams.new()
ImpactParams.FilterType = Enum.RaycastFilterType.Include

local HITBOX_SIZE = Vector3.new(5, 5, 5)
local SWING_FACE = Vector3.new(HITBOX_SIZE.X, HITBOX_SIZE.Y, 0.05)
local ORE_MAX_HEALTH_RANGE = { 2, 4 }

local function GetImpactFrame(Swing: CFrame, Ore: Model, Parts: { BasePart }): CFrame
	ImpactParams.FilterDescendantsInstances = { Ore }
	local Direction = Swing.LookVector * HITBOX_SIZE.Z
	local Hit = workspace:Raycast(Swing.Position, Direction, ImpactParams)
		or workspace:Blockcast(Swing, SWING_FACE, Direction, ImpactParams)
	local Position, Normal = Swing.Position, -Swing.LookVector
	if Hit then
		Position, Normal = Hit.Position, Hit.Normal
	else
		-- A cast can miss an ore that already overlaps the start of the swing.
		local Distance = math.huge
		for _, Part in Parts do
			local Probe = Swing.Position
			local Point = Part:GetClosestPointOnSurface(Probe)
			if (Point - Probe).Magnitude < 0.001 then
				Probe -= Swing.LookVector * (Part.Size.Magnitude + 0.05)
				Point = Part:GetClosestPointOnSurface(Probe)
			end
			local CandidateDistance = (Point - Swing.Position).Magnitude
			if CandidateDistance < Distance then
				Distance = CandidateDistance
				Position, Normal = Point, (Probe - Point).Unit
			end
		end
	end

	local Reference = if math.abs(Swing.LookVector:Dot(Normal)) > 0.99 then Swing.RightVector else Swing.LookVector
	return CFrame.lookAlong(Position, Reference - Normal * Reference:Dot(Normal), Normal)
end

function Pickaxe.Activated(Character: Model, _Data: { any })
	local Tool = Character:FindFirstChildWhichIsA("Tool")
	if
		not Tool
		or Character:GetAttribute("PickaxePick")
		or Character:GetAttribute("Died")
		or Character:GetAttribute("Ragdoll")
		or Character:GetAttribute("Stamina") < 15
	then
		return
	end

	local PickAnimation = Tool:FindFirstChild("Activated", true)
	if not PickAnimation then
		return
	end

	DebounceService:AddDebounce(Character, "PickaxePick", 1)
	local Track = AnimationService:PlayAnimation(Character, PickAnimation)
	Track.Priority = Enum.AnimationPriority.Action4

	local Player = Players:GetPlayerFromCharacter(Character)
	if not Player then
		return
	end

	task.wait(0.3)
	if Player.Character ~= Character then
		return
	end

	local Targets = CollectionService:GetTagged("Ore")
	local WorldOres = workspace:FindFirstChild("Ores")
	if WorldOres then
		table.insert(Targets, WorldOres)
	end
	OresParams.FilterDescendantsInstances = Targets

	local Swing = Character:GetPivot()
	local Hitbox = Swing * CFrame.new(0, 0, -HITBOX_SIZE.Z / 2)
	local Ores: { [Model]: { BasePart } } = {}
	for _, Part in workspace:GetPartBoundsInBox(Hitbox, HITBOX_SIZE, OresParams) do
		local Ore = Part:FindFirstAncestorWhichIsA("Model")
		if Ore then
			local Parts = Ores[Ore] or {}
			table.insert(Parts, Part)
			Ores[Ore] = Parts
		end
	end

	for Ore, Parts in Ores do
		if not Ore:IsDescendantOf(workspace) or Ore:GetAttribute("Broken") then
			continue
		end

		if not RealmService:HasOwnership(Player, Ore) then
			continue
		end

		if not Ore:GetAttribute("Health") then
			local MaxHealth = math.random(ORE_MAX_HEALTH_RANGE[1], ORE_MAX_HEALTH_RANGE[2])
			Ore:SetAttribute("MaxHealth", MaxHealth)
			Ore:SetAttribute("Health", MaxHealth)
		end

		local Impact = GetImpactFrame(Swing, Ore, Parts)
		RenderService:RenderForAllPlayers("Resource", "Pick", { Character = Character, ImpactCFrame = Impact })
		local Health = Ore:GetAttribute("Health") - 1
		Ore:SetAttribute("Health", Health)

		if Health <= 0 then
			Ore:SetAttribute("Broken", true)
			ResourceService:BreakResource(Player, Ore)
		else
			RenderService:RenderForAllPlayers("Resource", "Shake", { Character = Character, Resource = Ore })
		end
	end
end

return Pickaxe
