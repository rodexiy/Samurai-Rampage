local ServerStorage = game:GetService("ServerStorage")

local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

local function AttachLoosePart(Part: Instance?, BodyPart: Instance?)
	if not Part or not Part:IsA("BasePart") or not BodyPart or not BodyPart:IsA("BasePart") or #Part:GetJoints() > 0 then
		return
	end

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = BodyPart
	Weld.Part1 = Part
	Weld.Parent = Part
	Part.Massless = true
	Part.CanCollide = false
	Part.Anchored = false
end

local function PrepareRig(Character: Model)
	local Head = Character:FindFirstChild("Head")
	local Pants = Character:FindFirstChild("VillagerPants")
	AttachLoosePart(Head and Head:FindFirstChild("Hair"), Head)
	AttachLoosePart(Pants and Pants:FindFirstChildWhichIsA("BasePart"), Character:FindFirstChild("Torso"))
end

local BedsideOffset = CFrame.new(0, 0, 4)
-- The remedies marker is on the low table, which she can't walk onto; she stops at the cushion
-- in front of it.
local RemediesSeatOffset = CFrame.new(0, 0, 4.5)

local Definition: Types.Definition = {
	ModelNames = { "Takehime", "Taki-hime", "Take-Hime" },
	MarkerFolder = "Takehime",
	WalkSpeed = 12,
	CanRun = false,
	RunSpeed = 24,
	PrepareRig = PrepareRig,
	Animations = {
		Sleeping = "rbxassetid://74056325005812",
		TendingPlant = "rbxassetid://131262648684073",
		PreparingRemedies = "rbxassetid://119260561892866",
	},
	Stages = {
		{
			Minute = 4 * 60,
			Activity = "Waking",
			Marker = "Bed",
			LocalOffset = BedsideOffset,
			AfterArrival = {
				{ AfterSeconds = 4, Activity = "GettingReady" },
				{ AfterSeconds = 18, Activity = "Idle" },
			},
		},
		{
			Minute = 6 * 60,
			Activity = "TendingPlant",
			Marker = "Plant",
			LocalOffset = CFrame.new(0, 0, 2.5),
			FaceMarker = false,
			Patrol = { StaySeconds = 22, RetrySeconds = 3 },
		},
		{
			Minute = 9 * 60 + 30,
			Activity = "PreparingRemedies",
			Marker = "PreparingRemedies",
			MarkerAliases = { "Preparing remedies" },
			LocalOffset = RemediesSeatOffset,
		},
		{
			Minute = 11 * 60,
			Activity = "TalkWithFisherman",
			Marker = "TalkWithFisherman",
		},
		{
			Minute = 13 * 60,
			Activity = "Idle",
			Marker = "PreparingRemedies",
			MarkerAliases = { "Preparing remedies" },
			LocalOffset = RemediesSeatOffset,
		},
		{
			Minute = 20 * 60,
			Activity = "Sleeping",
			Marker = "Bed",
			LocalOffset = BedsideOffset,
			-- The sleep clip lowers the torso into the mattress.
			SleepOffset = Vector3.new(0, 1.5, 0),
		},
	},
}

return Definition
