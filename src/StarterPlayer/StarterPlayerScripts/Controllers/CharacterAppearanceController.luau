local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local CharacterAppearanceController = Knit.CreateController({ Name = "CharacterAppearanceController" })

local Player = Players.LocalPlayer
local LoadDistanceSquared = 160 ^ 2
local UnloadDistanceSquared = 185 ^ 2
local ViewGracePeriod = 1.25
local UpdateInterval = 0.1
local ChangesPerUpdate = 3

type CharacterState = { Loaded: boolean, LastSeen: number }
type Candidate = { Character: Model, State: CharacterState, DistanceSquared: number }

local Characters: { [Model]: CharacterState } = {}
local Folders: { [Instance]: { RBXScriptConnection } } = {}
local EquipmentController
local WeaponVisualController

local function SetLoaded(Character: Model, State: CharacterState, Loaded: boolean)
	if State.Loaded == Loaded then
		return
	end

	State.Loaded = Loaded
	if Loaded then
		EquipmentController:BindCharacter(Character)
		WeaponVisualController:BindCharacter(Character)
	else
		EquipmentController:UnbindCharacter(Character)
		WeaponVisualController:UnbindCharacter(Character)
	end
end

local function IsInView(Camera: Camera, Root: BasePart): boolean
	local Point = Camera:WorldToViewportPoint(Root.Position)
	if Point.Z <= 0 then
		return false
	end

	local Viewport = Camera.ViewportSize
	local Margin = math.min(8 + Viewport.Y * Root.Size.Magnitude / Point.Z, Viewport.Y * 0.18)
	return Point.X >= -Margin and Point.X <= Viewport.X + Margin
		and Point.Y >= -Margin and Point.Y <= Viewport.Y + Margin
end

local function UpdateVisibility(Camera: Camera, Now: number)
	local Origin = Camera.CFrame.Position
	local Candidates: { Candidate } = {}
	local Unloaded = 0
	for Character, State in Characters do
		if Character == Player.Character then
			SetLoaded(Character, State, true)
			continue
		end

		local Root = Character.PrimaryPart
		local Offset = Root and (Root.Position - Origin)
		local DistanceSquared = if Offset then Offset:Dot(Offset) else math.huge
		local Limit = if State.Loaded then UnloadDistanceSquared else LoadDistanceSquared
		if Root and DistanceSquared <= Limit and IsInView(Camera, Root) then
			State.LastSeen = Now
			if not State.Loaded then
				table.insert(Candidates, { Character = Character, State = State, DistanceSquared = DistanceSquared })
			end
		elseif State.Loaded and Unloaded < ChangesPerUpdate
			and (DistanceSquared > UnloadDistanceSquared or Now - State.LastSeen >= ViewGracePeriod) then
			SetLoaded(Character, State, false)
			Unloaded += 1
		end
	end

	table.sort(Candidates, function(A: Candidate, B: Candidate): boolean
		return A.DistanceSquared < B.DistanceSquared
	end)
	for Index = 1, math.min(#Candidates, ChangesPerUpdate) do
		local Candidate = Candidates[Index]
		SetLoaded(Candidate.Character, Candidate.State, true)
	end
end

local function Track(Child: Instance)
	if not Child:IsA("Model") or Characters[Child] then
		return
	end

	local State: CharacterState = { Loaded = false, LastSeen = 0 }
	Characters[Child] = State
	if Child == Player.Character then
		SetLoaded(Child, State, true)
	end
end

local function Untrack(Child: Instance)
	if Child:IsA("Model") and Characters[Child] then
		SetLoaded(Child, Characters[Child], false)
		Characters[Child] = nil
	end
end

local function TrackFolder(Folder: Instance)
	if Folders[Folder] or (Folder.Name ~= "Entity" and Folder.Name ~= "NPCs") then
		return
	end

	Folders[Folder] = {
		Folder.ChildAdded:Connect(Track),
		Folder.ChildRemoved:Connect(Untrack),
	}
	for _, Child in Folder:GetChildren() do
		Track(Child)
	end
end

local function UntrackFolder(Folder: Instance)
	local Connections = Folders[Folder]
	if not Connections then
		return
	end

	Folders[Folder] = nil
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	for _, Child in Folder:GetChildren() do
		Untrack(Child)
	end
end

function CharacterAppearanceController.KnitInit()
	EquipmentController = Knit.GetController("EquipmentController")
	WeaponVisualController = Knit.GetController("WeaponVisualController")
end

function CharacterAppearanceController.KnitStart()
	workspace.ChildAdded:Connect(TrackFolder)
	workspace.ChildRemoved:Connect(UntrackFolder)
	for _, Child in workspace:GetChildren() do
		TrackFolder(Child)
	end

	local NextUpdate = 0
	RunService.Heartbeat:Connect(function()
		local Now = os.clock()
		local Camera = workspace.CurrentCamera
		if Camera and Camera.ViewportSize.Y > 0 and Now >= NextUpdate then
			NextUpdate = Now + UpdateInterval
			UpdateVisibility(Camera, Now)
		end
	end)
end

return CharacterAppearanceController
