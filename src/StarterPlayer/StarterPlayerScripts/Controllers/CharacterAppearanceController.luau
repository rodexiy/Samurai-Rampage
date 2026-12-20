local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

local CharacterAppearanceController = Knit.CreateController({ Name = "CharacterAppearanceController" })

local Player = Players.LocalPlayer
local LoadDistanceSquared = 640 ^ 2
local UnloadDistanceSquared = 720 ^ 2
local PreloadDistanceSquared = 320 ^ 2
local ViewGracePeriod = 2
local UpdateInterval = 0.1
local ChangesPerUpdate = 6

type CharacterState = { Loaded: boolean, LastSeen: number, AncestryConnection: RBXScriptConnection }
type Candidate = { Character: Model, State: CharacterState, DistanceSquared: number }

local Characters: { [Model]: CharacterState } = {}
local Folders: { [Instance]: RBXScriptConnection } = {}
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
		if Root and DistanceSquared <= Limit and LayerUtil.CanLocalPlayerSee(Character)
			and (DistanceSquared <= PreloadDistanceSquared or IsInView(Camera, Root)) then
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

local function Untrack(Character: Model)
	local State = Characters[Character]
	if not State then
		return
	end

	Characters[Character] = nil
	State.AncestryConnection:Disconnect()
	SetLoaded(Character, State, false)
end

local function Track(Child: Instance)
	if not Child:IsA("Model") or Characters[Child]
		or (Child ~= Player.Character and not Child:IsDescendantOf(workspace)) then
		return
	end

	local State: CharacterState = {
		Loaded = false,
		LastSeen = 0,
		AncestryConnection = Child.AncestryChanged:Connect(function()
			if Child ~= Player.Character and not Child:IsDescendantOf(workspace) then
				Untrack(Child)
			end
		end),
	}
	Characters[Child] = State
	if Child == Player.Character then
		SetLoaded(Child, State, true)
	end
end

local function TrackFolder(Folder: Instance)
	if Folders[Folder] or (Folder.Name ~= "Entity" and Folder.Name ~= "NPCs") then
		return
	end

	Folders[Folder] = Folder.ChildAdded:Connect(Track)
	for _, Child in Folder:GetChildren() do
		Track(Child)
	end
end

local function UntrackFolder(Folder: Instance)
	local Connection = Folders[Folder]
	if Connection then
		Folders[Folder] = nil
		Connection:Disconnect()
	end
end

function CharacterAppearanceController.KnitInit()
	EquipmentController = Knit.GetController("EquipmentController")
	WeaponVisualController = Knit.GetController("WeaponVisualController")
end

function CharacterAppearanceController.KnitStart()
	Player.CharacterAdded:Connect(Track)
	Player.CharacterRemoving:Connect(Untrack)
	if Player.Character then
		Track(Player.Character)
	end

	CollectionService:GetInstanceAddedSignal(LayerUtil.EntityTag):Connect(Track)
	for _, Entity in CollectionService:GetTagged(LayerUtil.EntityTag) do
		Track(Entity)
	end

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
