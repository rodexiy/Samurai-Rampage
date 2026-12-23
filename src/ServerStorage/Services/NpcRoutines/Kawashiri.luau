local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local Animations = ReplicatedStorage.Assets.Animations.Misc.NpcRoutines

local function PrepareRig(Character: Model)
	if Character:FindFirstChild("FishingPierAccess") then
		return
	end

	local Access = Instance.new("Folder")
	Access.Name = "FishingPierAccess"
	for _, Barrier in CollectionService:GetTagged("KawashiriFishingBarrier") do
		if not Barrier:IsA("BasePart") then
			continue
		end
		for _, Part in Character:QueryDescendants("BasePart") do
			local Constraint = Instance.new("NoCollisionConstraint")
			Constraint.Part0 = Part
			Constraint.Part1 = Barrier
			Constraint.Parent = Access
		end
	end
	Access.Parent = Character
end

local Definition: Types.Definition = {
	ModelNames = { "Kawashiri" },
	MarkerFolder = "Kawashiri",
	WalkSpeed = 10,
	CanRun = false,
	PrepareRig = PrepareRig,
	Animations = {
		Sleeping = Animations.Sleeping.AnimationId,
		MessingWithHay = Animations.MoveHands.AnimationId,
		Fishing = ReplicatedStorage.Assets.Tools.FishingRod.Animations.Reel.AnimationId,
	},
	Stages = {
		{
			Minute = 6 * 60,
			Activity = "MessingWithHay",
			Marker = "MessingWithHay",
			Patrol = { StaySeconds = 22, RetrySeconds = 3 },
		},
		{
			Minute = 11 * 60 + 25,
			Activity = "TalkWithTakehime",
			Marker = "TalkWithTakehime",
		},
		{
			Minute = 13 * 60,
			Activity = "Fishing",
			Marker = "Fishing",
		},
		{
			Minute = 18 * 60,
			Activity = "HangingLaundry",
			Marker = "HangingLaundry",
		},
		{
			Minute = 21 * 60,
			Activity = "Sleeping",
			Marker = "Bed",
			LocalOffset = CFrame.new(4, 0, 0),
			SleepOffset = Vector3.new(0, 1.5, 0),
		},
	},
}

return Definition
