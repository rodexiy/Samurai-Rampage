local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local TreeConfig = require(ReplicatedStorage.Shared.TreeCuttingConfig)
local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local Animations = ReplicatedStorage.Assets.Animations.Misc.NpcRoutines

local Sitting = ReplicatedStorage.Assets.Animations.Emotes.Sitting
local AxeTemplate = ReplicatedStorage.Assets.Tools.Axe :: Tool
local AxeIdle = AxeTemplate.Animations.Idle :: Animation
local SwingAnimation = AxeTemplate.Animations.Activated :: Animation
local EquipTime = 0.3
local SwingImpact = 0.5
local RetryDelay = 5
local Bedside = CFrame.new(0, 0, 4)

type Candidate = { Tree: Model, Distance: number }

local function Flat(Vector: Vector3): Vector3
	return Vector * Vector3.new(1, 0, 1)
end

local function FindChopStops(Context: Types.Work, Tree: Model): { CFrame }
	local TreeCuttingService = Knit.GetService("TreeCuttingService")
	local NpcPathService = Knit.GetService("NpcPathService")
	local Origin = Context.Character:GetPivot().Position
	local Base = Tree:GetPivot().Position
	local _, Size = Tree:GetBoundingBox()
	local Reach = Vector2.new(Size.X, Size.Z).Magnitude + 6
	local Offset = Flat(Origin - Base)
	local TowardNpc = if Offset.Magnitude > 0.01 then Offset.Unit else Vector3.xAxis
	local Stops: { CFrame } = {}

	for Index = 0, 7 do
		local Direction = CFrame.fromAxisAngle(Vector3.yAxis, Index * math.pi / 4):VectorToWorldSpace(TowardNpc)
		local Hit = TreeCuttingService:RaycastTrunk(Tree, Base + Direction * Reach, -Direction * Reach)
		if Hit then
			local Stand = Hit.Position + Direction * 3
			if NpcPathService:GetDistanceToAreas(Context.Paths, Stand) <= TreeConfig.AxeReach then
				table.insert(Stops, CFrame.lookAlong(Stand, -Direction))
			end
		end
	end
	return Stops
end

local function ChopTree(Context: Types.Work, Tree: Model): boolean
	local Character = Context.Character
	local TreeCuttingService = Knit.GetService("TreeCuttingService")
	for _, Stop in FindChopStops(Context, Tree) do
		if not Context.IsCurrent() or Tree:GetAttribute("Broken") then
			return false
		end
		if not Context.Visit(Stop, "Chopping", true) then
			continue
		end

		local Root = Character.PrimaryPart
		local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
		if not Root or not Humanoid or not TreeCuttingService:RaycastTrunk(Tree, Root.Position, Root.CFrame.LookVector * TreeConfig.AxeReach) then
			continue
		end

		local Axe = AxeTemplate:Clone()
		Axe.CanBeDropped = false
		Axe.Parent = Character
		Humanoid:EquipTool(Axe)
		Context.Animate("Chopping", AxeIdle.AnimationId)
		task.wait(EquipTime)

		local Fell = false
		for _ = 1, TreeConfig.MaxHits do
			if not Context.IsCurrent() or Tree:GetAttribute("Broken") then
				break
			end
			Context.Animate("Chopping", SwingAnimation.AnimationId, false)
			task.wait(SwingImpact)
			if not Context.IsCurrent() or not TreeCuttingService:SwingAtTree(Character, Tree) then
				break
			end
			Fell = Tree:GetAttribute("Broken") == true
			Context.Animate("Chopping", AxeIdle.AnimationId)
			task.wait(TreeConfig.SwingCooldown - SwingImpact)
			if Fell then
				break
			end
		end
		Axe:Destroy()
		return Fell
	end
	return false
end

local function FindTrees(Origin: Vector3): { Candidate }
	local Trees = workspace.Map.Vegetation.MinokichiTrees
	local Candidates: { Candidate } = {}
	for _, Tree in Trees:GetChildren() do
		if Tree:IsA("Model") and not Tree:GetAttribute("Broken") then
			table.insert(Candidates, { Tree = Tree, Distance = (Tree:GetPivot().Position - Origin).Magnitude })
		end
	end
	table.sort(Candidates, function(Left: Candidate, Right: Candidate): boolean
		return Left.Distance < Right.Distance
	end)
	return Candidates
end

local function WorkInForest(Context: Types.Work, ReturningToPile: boolean?)
	if not Context.IsCurrent() then
		return
	end

	if not ReturningToPile then
		for _, Candidate in FindTrees(Context.Character:GetPivot().Position) do
			if not Context.IsCurrent() or ChopTree(Context, Candidate.Tree) then
				break
			end
		end
	end

	local Arrived = Context.Visit(Context.Stop, "AtWoodPile", true)
	if Context.IsCurrent() then
		task.delay(RetryDelay, WorkInForest, Context, not Arrived)
	end
end

local Definition: Types.Definition = {
	ModelNames = { "Minokichi" },
	MarkerFolder = "Minokichi",
	WalkSpeed = 12,
	Animations = {
		Sleeping = Animations.Sleeping.AnimationId,
		WorkingOnTable = Animations.WorkingOnTable.AnimationId,
	},
	Stages = {
		{ Minute = 6 * 60, Activity = "Waking", Marker = "Bed", LocalOffset = Bedside },
		{ Minute = 6 * 60 + 15, Activity = "Chopping", Marker = "WoodPile", Work = WorkInForest },
		{
			Minute = 12 * 60,
			Activity = "Resting",
			Marker = "Resting",
			Sitting = { Start = Sitting.Start, Loop = Sitting.Loop, Duration = 1.17 },
		},
		{ Minute = 14 * 60, Activity = "WorkingOnTable", Marker = "WorkingOnTable" },
		{
			Minute = 21 * 60,
			Activity = "Sleeping",
			Marker = "Bed",
			LocalOffset = Bedside,
			SleepOffset = Vector3.new(0, 1.5, 0),
		},
	},
}

return Definition
