local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local KillPartService = Knit.CreateService({
	Name = "KillPartService",
	Client = {},
})

local TAG = "KillPart"
local OVERLAP_INTERVAL = 0.1
local Overlap = OverlapParams.new()
local Parts: { [BasePart]: { Touch: RBXScriptConnection, CanTouch: boolean } } = {}
local OverlapConnection: RBXScriptConnection?
local CharacterService

local function KillPlayerTouching(Part: BasePart)
	local Character = Part.Parent
	if Character and Character:IsA("Model") and Character:GetAttribute("Loaded")
		and not Character:GetAttribute("Died") and Players:GetPlayerFromCharacter(Character) then
		CharacterService:KillCharacter(Character)
	end
end

local function CheckOverlaps()
	local Characters = {}
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and Character:GetAttribute("Loaded") and not Character:GetAttribute("Died") then
			table.insert(Characters, Character)
		end
	end

	if #Characters == 0 then
		return
	end

	Overlap.IncludeInstances = Characters
	for Part in Parts do
		if Part:IsDescendantOf(workspace) then
			for _, OtherPart in workspace:GetPartsInPart(Part, Overlap) do
				KillPlayerTouching(OtherPart)
			end
		end
	end
	Overlap.IncludeInstances = nil
end

local function TrackPart(Part: Instance)
	if not Part:IsA("BasePart") or Parts[Part] then
		return
	end

	local CanTouch = Part.CanTouch
	Part.CanTouch = true
	local Touch = Part.Touched:Connect(function(OtherPart: BasePart)
		if Part:IsDescendantOf(workspace) and Part:HasTag(TAG) then
			KillPlayerTouching(OtherPart)
		end
	end)
	Parts[Part] = { Touch = Touch, CanTouch = CanTouch }

	if not OverlapConnection then
		local Elapsed = 0
		OverlapConnection = RunService.PostSimulation:Connect(function(DeltaTime: number)
			Elapsed += DeltaTime
			if Elapsed >= OVERLAP_INTERVAL then
				Elapsed %= OVERLAP_INTERVAL
				CheckOverlaps()
			end
		end)
	end
end

local function UntrackPart(Part: Instance)
	if not Part:IsA("BasePart") then
		return
	end

	local State = Parts[Part]
	if not State then
		return
	end

	Parts[Part] = nil
	State.Touch:Disconnect()
	if Part:IsDescendantOf(game) then
		Part.CanTouch = State.CanTouch
	end

	if not next(Parts) and OverlapConnection then
		OverlapConnection:Disconnect()
		OverlapConnection = nil
	end
end

function KillPartService.KnitInit()
	CharacterService = Knit.GetService("CharacterService")
end

function KillPartService.KnitStart()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(TrackPart)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(UntrackPart)

	for _, Part in CollectionService:GetTagged(TAG) do
		TrackPart(Part)
	end
end

return KillPartService
