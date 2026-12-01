local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClothCutConfig = require(ReplicatedStorage.Shared.ClothCutConfig)
if not ClothCutConfig.Enabled then
	return {}
end

local Knit = require(ReplicatedStorage.Packages.Knit)
local ClothGeometry = require(ReplicatedStorage.Shared.Utils.ClothGeometry)
local MeshWork = require(ReplicatedStorage.Shared.Utils.TreeMeshWork)

local ClothController = Knit.CreateController({ Name = "ClothController" })

local ARROW_HOLE_RADIUS = 0.18
local BULLET_HOLE_RADIUS = 0.3
local SWORD_CUT_WIDTH = 0.06
local REGENERATION_TIME = 60
local REGENERATION_DISTANCE = 1000
local PREPARATION_DISTANCE = 120
local MAX_PREPARED_MESHES = 3
local DISTANCE_CHECK_INTERVAL = 1
local PREPARATION_RETRY_TIME = 5
local HIT_REPLAY_TIME = 6
local MAX_PENDING_HITS = 24
local EPSILON = 1e-7
local SWEEP_BOUNDS_PADDING = Vector3.one * 1e-4

type Vertex = { Position: Vector3, Bones: { number }, Weights: { number } }
type Binding = { Bone: Bone, Inverse: CFrame }
type State = {
	Mesh: MeshPart, Editable: EditableMesh, Prepared: MeshPart, Original: MeshPart,
	Scale: Vector3, Vertices: { [number]: Vertex }, Faces: { [number]: { number } },
	Bindings: { [number]: Binding }, Applied: boolean,
	FaceGroups: { [number]: number },
	FaceOrigins: { [number]: number },
	RegeneratesAt: number?,
}
type FaceStyle = { UVs: { Vector2 }, Normals: { Vector3 }, Colors: { Color3 }, Alphas: { number } }
type Cut = { Face: number, Triangle: { number }, Polygons: { ClothGeometry.Polygon } }
type Stroke = { Start: Vector3, Finish: Vector3, Width: number }
type Pose = { Frame: CFrame, Bones: { [string]: CFrame } }
type Sweep = { A: Vector3, B: Vector3, C: Vector3, D: Vector3, Pose: Pose }
type Checkpoint = () -> ()
type HitAction = (State, Checkpoint?) -> boolean
type PendingHit = { Expires: number, Apply: HitAction }
export type BladeBatch = { [MeshPart]: { Sweep } }

local States: { [MeshPart]: State } = {}
local WorkingOn: { [MeshPart]: State } = {}
local Loading: { [MeshPart]: {} } = {}
local Failed: { [MeshPart]: number } = {}
local DistantMeshes: { [MeshPart]: boolean } = {}
local EligibleMeshes: { [MeshPart]: boolean } = {}
local PendingHits: { [MeshPart]: { PendingHit } } = {}
local RootConnections: { [Instance]: { RBXScriptConnection } } = {}
local RefreshPending = false
local PreparationActive = false
local MemoryBlockedUntil = 0
local BudgetWarningShown = false
local ScheduleRefresh: () -> ()
local CutWorkerActive = false
local ScheduleCutWork: () -> ()

local function IsEnabled(): boolean
	return Players.LocalPlayer:GetAttribute("ClothCut") ~= false
end

local function DestroyState(State: State)
	if WorkingOn[State.Mesh] == State then
		return
	end

	if State.Applied and State.Mesh.Parent then
		local Texture = State.Mesh.TextureContent
		State.Mesh:ApplyMesh(State.Original)
		State.Mesh.TextureContent = Texture
	end

	State.Prepared:Destroy()
	State.Original:Destroy()
	State.Editable:Destroy()
	MemoryBlockedUntil = 0
end

local function RunHit(State: State, Apply: HitAction, Budgeted: boolean?): boolean
	local Mesh = State.Mesh
	local function Check()
		MeshWork.Checkpoint()
		if States[Mesh] ~= State or not IsEnabled() or not Mesh:IsDescendantOf(workspace) then
			error("Cloth changed while cutting", 0)
		end
	end

	WorkingOn[Mesh] = State
	local Success, Result = pcall(Apply, State, if Budgeted then Check else nil)
	WorkingOn[Mesh] = nil
	if States[Mesh] ~= State then
		DestroyState(State)
		ScheduleRefresh()
		return false
	end
	if not Success then
		States[Mesh] = nil
		DestroyState(State)
		if IsEnabled() and Mesh:IsDescendantOf(workspace) then
			Failed[Mesh] = os.clock() + PREPARATION_RETRY_TIME
			warn("[ClothController] Cannot cut " .. Mesh:GetFullName() .. ": " .. tostring(Result))
		end
		ScheduleRefresh()
		return false
	end

	return Result
end

ScheduleCutWork = function()
	if CutWorkerActive then
		return
	end

	CutWorkerActive = true
	task.defer(function()
		while IsEnabled() do
			local Ready: State?
			local Hit: PendingHit?
			for Mesh, Hits in PendingHits do
				local State = States[Mesh]
				if State and not WorkingOn[Mesh] and Mesh:IsDescendantOf(workspace) then
					Ready = State
					Hit = table.remove(Hits, 1)
					if #Hits == 0 then
						PendingHits[Mesh] = nil
					end
					break
				end
			end
			if not Ready or not Hit then
				break
			end

			if Hit.Expires > os.clock() then
				RunHit(Ready, Hit.Apply, true)
			end
		end
		CutWorkerActive = false
		ScheduleRefresh()
	end)
end

local function LoadMesh(Mesh: MeshPart, Requested: boolean)
	local Now = os.clock()
	if PreparationActive or MemoryBlockedUntil > Now or not IsEnabled() or States[Mesh] or Loading[Mesh] or WorkingOn[Mesh]
		or (Failed[Mesh] or 0) > Now or (not Requested and DistantMeshes[Mesh]) then
		return
	end
	local Character = Players.LocalPlayer.Character
	local Root = Character and Character.PrimaryPart
	if not Root or not Character:GetAttribute("Loaded") then
		return
	end
	local Offset = Mesh.Position - Root.Position
	local Distance = if Requested then REGENERATION_DISTANCE else PREPARATION_DISTANCE
	if Offset:Dot(Offset) >= Distance * Distance then
		if not Requested then
			DistantMeshes[Mesh] = true
		end
		return
	end

	local Token = {}
	Loading[Mesh] = Token
	PreparationActive = true
	task.spawn(function()
		local Editable: EditableMesh?
		local Prepared: MeshPart?
		local Original: MeshPart?
		local Success, Result = pcall(function(): State
			local function Check()
				MeshWork.Checkpoint()
				if Loading[Mesh] ~= Token or not IsEnabled() then
					error("Cloth preparation was cancelled", 0)
				end
			end

			Editable = AssetService:CreateEditableMeshAsync(Mesh.MeshContent, { FixedSize = false })
			assert(Editable, "EditableMesh memory budget exhausted")
			Prepared = AssetService:CreateMeshPartAsync(Content.fromObject(Editable))
			Original = Mesh:Clone()
			Original:ClearAllChildren()

			local Scale = Mesh.Size / Mesh.MeshSize
			local Bones: { [string]: Bone } = {}
			for _, Bone in Mesh:QueryDescendants("Bone") :: { Bone } do
				Bones[Bone.Name] = Bone
			end

			local Bindings: { [number]: Binding } = {}
			for _, Id in Editable:GetBones() do
				Check()
				local Bone = Bones[Editable:GetBoneName(Id)]
				if Bone then
					local Bind = Editable:GetBoneCFrame(Id)
					Bindings[Id] = { Bone = Bone, Inverse = (CFrame.new(Bind.Position * Scale) * Bind.Rotation):Inverse() }
				end
			end

			local Vertices: { [number]: Vertex } = {}
			for _, Id in Editable:GetVertices() do
				Check()
				Vertices[Id] = {
					Position = Editable:GetPosition(Id), Bones = Editable:GetVertexBones(Id),
					Weights = Editable:GetVertexBoneWeights(Id),
				}
			end

			local Faces: { [number]: { number } } = {}
			local FaceOrigins: { [number]: number } = {}
			for _, Id in Editable:GetFaces() do
				Check()
				Faces[Id] = Editable:GetFaceVertices(Id)
				FaceOrigins[Id] = Id
			end

			local Positions: { [number]: Vector3 } = {}
			for Id, Vertex in Vertices do
				Check()
				Positions[Id] = Vertex.Position * Scale
			end
			local FaceGroups: { [number]: number } = {}
			for Group, Component in ClothGeometry.GetConnectedComponents(Faces, Positions, nil, Check) do
				for _, Face in Component.Faces do
					FaceGroups[Face] = Group
				end
			end

			return {
				Mesh = Mesh, Editable = Editable, Prepared = Prepared, Original = Original,
				Scale = Scale, Bindings = Bindings, Vertices = Vertices, Faces = Faces, Applied = false,
				FaceGroups = FaceGroups,
				FaceOrigins = FaceOrigins,
			}
		end)

		local Active = Loading[Mesh] == Token
		PreparationActive = false
		if Active then
			Loading[Mesh] = nil
		end
		if Success and Active and IsEnabled() and Mesh:IsDescendantOf(workspace) then
			States[Mesh] = Result
			Failed[Mesh] = nil
			if PendingHits[Mesh] then
				ScheduleCutWork()
			end
			ScheduleRefresh()
			return
		end

		if Prepared then
			Prepared:Destroy()
		end
		if Original then
			Original:Destroy()
		end
		if Editable then
			Editable:Destroy()
		end
		if not Active and Editable then
			MemoryBlockedUntil = 0
		end
		if not Success and Active then
			local Message = string.lower(tostring(Result))
			if string.find(Message, "budget", 1, true) or string.find(Message, "memory", 1, true) then
				MemoryBlockedUntil = os.clock() + PREPARATION_RETRY_TIME
				if not BudgetWarningShown then
					BudgetWarningShown = true
					warn("[ClothController] EditableMesh budget reached; cloth preparation will retry.")
				end
			else
				Failed[Mesh] = os.clock() + PREPARATION_RETRY_TIME
				warn("[ClothController] Cannot prepare " .. Mesh:GetFullName() .. ": " .. tostring(Result))
			end
		end
		ScheduleRefresh()
	end)
end

local function UpdateDistance()
	local Character = Players.LocalPlayer.Character
	local Root = Character and Character.PrimaryPart
	local Position = if Root and Character:GetAttribute("Loaded") then Root.Position else nil
	local Now = os.clock()
	for Mesh, State in States do
		local Limit = if State.Applied then REGENERATION_DISTANCE else PREPARATION_DISTANCE
		local IsDistant = Position ~= nil and (Mesh.Position - Position).Magnitude >= Limit
		if IsDistant or (not WorkingOn[Mesh] and State.RegeneratesAt and Now >= State.RegeneratesAt) then
			States[Mesh] = nil
			if IsDistant then
				DistantMeshes[Mesh] = true
			end
			DestroyState(State)
		end
	end

	if Position then
		for Mesh in DistantMeshes do
			if (Mesh.Position - Position).Magnitude < PREPARATION_DISTANCE then
				DistantMeshes[Mesh] = nil
			end
		end
	end
	ScheduleRefresh()
end

local function Refresh()
	RefreshPending = false
	local Eligible: { [MeshPart]: boolean } = {}
	for Root in RootConnections do
		if not IsEnabled() or not Root:IsDescendantOf(workspace) then
			continue
		end

		if Root:IsA("MeshPart") then
			Eligible[Root] = true
		end
		for _, Mesh in Root:QueryDescendants("MeshPart") :: { MeshPart } do
			Eligible[Mesh] = true
		end
	end
	EligibleMeshes = Eligible

	for Mesh, State in States do
		if not Eligible[Mesh] then
			States[Mesh] = nil
			DestroyState(State)
		end
	end
	for Mesh in Loading do
		if not Eligible[Mesh] then
			Loading[Mesh] = nil
		end
	end
	for Mesh in Failed do
		if not Eligible[Mesh] then
			Failed[Mesh] = nil
		end
	end
	for Mesh in DistantMeshes do
		if not Eligible[Mesh] then
			DistantMeshes[Mesh] = nil
		end
	end
	local Now = os.clock()
	for Mesh, Hits in PendingHits do
		if not Eligible[Mesh] or Hits[#Hits].Expires <= Now then
			PendingHits[Mesh] = nil
		end
	end
	if PreparationActive then
		return
	end

	local Ordered = {}
	for Mesh in Eligible do
		table.insert(Ordered, Mesh)
	end
	local Character = Players.LocalPlayer.Character
	local Root = Character and Character.PrimaryPart
	if Root then
		local Position = Root.Position
		table.sort(Ordered, function(A: MeshPart, B: MeshPart): boolean
			return (A.Position - Position).Magnitude < (B.Position - Position).Magnitude
		end)
	end
	local PreparedCount = 0
	local Evictable: State?
	for Index = #Ordered, 1, -1 do
		local State = States[Ordered[Index]]
		if State and not State.Applied then
			PreparedCount += 1
			if not WorkingOn[State.Mesh] and not PendingHits[State.Mesh] then
				Evictable = Evictable or State
			end
		end
	end

	for _, Mesh in Ordered do
		if not PendingHits[Mesh] or States[Mesh] or WorkingOn[Mesh] or (Failed[Mesh] or 0) > Now or not Root
			or (Mesh.Position - Root.Position).Magnitude >= REGENERATION_DISTANCE then
			continue
		end
		if Evictable and (PreparedCount >= MAX_PREPARED_MESHES or MemoryBlockedUntil > Now) then
			States[Evictable.Mesh] = nil
			DestroyState(Evictable)
		elseif PreparedCount >= MAX_PREPARED_MESHES then
			return
		end
		LoadMesh(Mesh, true)
		return
	end

	for _, Mesh in Ordered do
		if PreparationActive or MemoryBlockedUntil > Now or PreparedCount >= MAX_PREPARED_MESHES then
			break
		end
		LoadMesh(Mesh, false)
	end
end

local function ApplyOrQueue(Mesh: MeshPart, Apply: HitAction, Deferred: boolean?): boolean
	if not IsEnabled() or not EligibleMeshes[Mesh] or not Mesh:IsDescendantOf(workspace) then
		return false
	end

	local State = States[Mesh]
	if State and not WorkingOn[Mesh] and not Deferred and not PendingHits[Mesh] then
		return RunHit(State, Apply)
	end

	local Hits = PendingHits[Mesh]
	if not Hits then
		Hits = {}
		PendingHits[Mesh] = Hits
	end
	if #Hits >= MAX_PENDING_HITS then
		table.remove(Hits, 1)
	end
	table.insert(Hits, { Expires = os.clock() + HIT_REPLAY_TIME, Apply = Apply })
	if State then
		ScheduleCutWork()
	else
		ScheduleRefresh()
	end
	return false
end

ScheduleRefresh = function()
	if not RefreshPending then
		RefreshPending = true
		task.defer(Refresh)
	end
end

local function RefreshCharacter(Character: Model)
	if Character ~= Players.LocalPlayer.Character or not Character.PrimaryPart then
		return
	end

	-- Release unused preparation buffers; keep nearby cuts until normal regeneration.
	table.clear(Loading)
	table.clear(Failed)
	table.clear(PendingHits)
	MemoryBlockedUntil = 0
	for Mesh, State in States do
		if not State.Applied then
			States[Mesh] = nil
			DestroyState(State)
		end
	end
	UpdateDistance()
	ScheduleRefresh()
end

local function BindCharacter(Character: Model)
	if Character:GetAttribute("Loaded") then
		RefreshCharacter(Character)
		return
	end
	local Connection: RBXScriptConnection
	Connection = Character:GetAttributeChangedSignal("Loaded"):Connect(function()
		if Character:GetAttribute("Loaded") then
			Connection:Disconnect()
			RefreshCharacter(Character)
		end
	end)
end

local function TrackRoot(Root: Instance)
	if RootConnections[Root] then
		return
	end

	RootConnections[Root] = {
		Root.AncestryChanged:Connect(ScheduleRefresh),
		Root.DescendantAdded:Connect(ScheduleRefresh),
		Root.DescendantRemoving:Connect(ScheduleRefresh),
	}
	ScheduleRefresh()
end

local function CapturePose(Mesh: MeshPart): Pose
	local Bones: { [string]: CFrame } = {}
	for _, Bone in Mesh:QueryDescendants("Bone") :: { Bone } do
		Bones[Bone.Name] = Bone.TransformedWorldCFrame
	end
	return { Frame = Mesh.CFrame, Bones = Bones }
end

local function GetWorldVertices(State: State, PoseAtContact: Pose?, Check: Checkpoint?): { [number]: Vector3 }
	local Frame = if PoseAtContact then PoseAtContact.Frame else State.Mesh.CFrame
	local Transforms: { [number]: CFrame } = {}
	for Id, Binding in State.Bindings do
		local Transform = if PoseAtContact then PoseAtContact.Bones[Binding.Bone.Name] else Binding.Bone.TransformedWorldCFrame
		if Transform then
			Transforms[Id] = Transform * Binding.Inverse
		end
	end

	local Positions: { [number]: Vector3 } = {}
	for Id, Vertex in State.Vertices do
		if Check then
			Check()
		end
		local Position = Vertex.Position * State.Scale
		local World = Vector3.zero
		local Total = 0
		for Index, BoneId in Vertex.Bones do
			local Weight = Vertex.Weights[Index] or 0
			local Transform = Transforms[BoneId]
			if Transform and Weight > 0 then
				World += Transform:PointToWorldSpace(Position) * Weight
				Total += Weight
			end
		end

		Positions[Id] = if Total > EPSILON then World / Total else Frame:PointToWorldSpace(Position)
	end

	return Positions
end

local function ReadStyle(Editable: EditableMesh, Face: number): FaceStyle
	local Style: FaceStyle = { UVs = {}, Normals = {}, Colors = {}, Alphas = {} }
	for _, Id in Editable:GetFaceUVs(Face) do
		table.insert(Style.UVs, Editable:GetUV(Id))
	end
	for _, Id in Editable:GetFaceNormals(Face) do
		table.insert(Style.Normals, Editable:GetNormal(Id))
	end
	for _, Id in Editable:GetFaceColors(Face) do
		table.insert(Style.Colors, Editable:GetColor(Id))
		table.insert(Style.Alphas, Editable:GetColorAlpha(Id))
	end

	return Style
end

local function AddVertex(State: State, Triangle: { number }, Weights: Vector3): number
	local Position = Vector3.zero
	local Influences: { [number]: number } = {}
	for Index, Weight in { Weights.X, Weights.Y, Weights.Z } do
		local Vertex = State.Vertices[Triangle[Index]]
		Position += Vertex.Position * Weight
		for BoneIndex, BoneId in Vertex.Bones do
			Influences[BoneId] = (Influences[BoneId] or 0) + (Vertex.Weights[BoneIndex] or 0) * Weight
		end
	end

	local Sorted: { { Id: number, Weight: number } } = {}
	for Id, Weight in Influences do
		if Weight > EPSILON then
			table.insert(Sorted, { Id = Id, Weight = Weight })
		end
	end
	table.sort(Sorted, function(A: { Weight: number }, B: { Weight: number }): boolean
		return A.Weight > B.Weight
	end)

	local Bones, BoneWeights = {}, {}
	local Total = 0
	for Index = 1, math.min(4, #Sorted) do
		table.insert(Bones, Sorted[Index].Id)
		table.insert(BoneWeights, Sorted[Index].Weight)
		Total += Sorted[Index].Weight
	end
	for Index, Weight in BoneWeights do
		BoneWeights[Index] = Weight / Total
	end

	local Id = State.Editable:AddVertex(Position)
	if #Bones > 0 then
		State.Editable:SetVertexBones(Id, Bones)
		State.Editable:SetVertexBoneWeights(Id, BoneWeights)
	end
	State.Vertices[Id] = {
		Position = Position, Bones = State.Editable:GetVertexBones(Id),
		Weights = State.Editable:GetVertexBoneWeights(Id),
	}

	return Id
end

local function AddFace(State: State, Triangle: { number }, Weights: { Vector3 }, Style: FaceStyle, Group: number, Origin: number)
	local Vertices, UVs, Normals, Colors = {}, {}, {}, {}
	for _, Coordinate in Weights do
		table.insert(Vertices, AddVertex(State, Triangle, Coordinate))
		local UV, Normal, Color, Alpha = Vector2.zero, Vector3.zero, Vector3.zero, 0
		for Index, Weight in { Coordinate.X, Coordinate.Y, Coordinate.Z } do
			UV += (Style.UVs[Index] or Vector2.zero) * Weight
			Normal += (Style.Normals[Index] or Vector3.yAxis) * Weight
			local SourceColor = Style.Colors[Index] or Color3.new(1, 1, 1)
			Color += Vector3.new(SourceColor.R, SourceColor.G, SourceColor.B) * Weight
			Alpha += (Style.Alphas[Index] or 1) * Weight
		end

		table.insert(UVs, State.Editable:AddUV(UV))
		table.insert(Normals, State.Editable:AddNormal(if Normal.Magnitude > EPSILON then Normal.Unit else Vector3.yAxis))
		table.insert(Colors, State.Editable:AddColor(Color3.new(Color.X, Color.Y, Color.Z), Alpha))
	end

	local Face = State.Editable:AddTriangle(Vertices[1], Vertices[2], Vertices[3])
	State.Editable:SetFaceUVs(Face, UVs)
	State.Editable:SetFaceNormals(Face, Normals)
	State.Editable:SetFaceColors(Face, Colors)
	State.Faces[Face] = Vertices
	State.FaceGroups[Face] = Group
	State.FaceOrigins[Face] = Origin
end

local function RemoveDetachedPieces(State: State, Check: Checkpoint?)
	local Positions: { [number]: Vector3 } = {}
	for Id, Vertex in State.Vertices do
		if Check then
			Check()
		end
		Positions[Id] = Vertex.Position * State.Scale
	end

	local Components = ClothGeometry.GetConnectedComponents(State.Faces, Positions, State.FaceGroups, Check)
	local Largest: { [number]: ClothGeometry.Component } = {}
	for _, Component in Components do
		local Group = State.FaceGroups[Component.Faces[1]]
		local Previous = Largest[Group]
		if not Previous or Component.Area > Previous.Area then
			Largest[Group] = Component
		end
	end

	for _, Component in Components do
		local Group = State.FaceGroups[Component.Faces[1]]
		if Largest[Group] == Component then
			continue
		end

		for _, Face in Component.Faces do
			if Check then
				Check()
			end
			State.Editable:RemoveFace(Face)
			State.Faces[Face] = nil
			State.FaceGroups[Face] = nil
			State.FaceOrigins[Face] = nil
		end
	end
end

local function ApplyCuts(State: State, Cuts: { Cut }, Check: Checkpoint?)
	for _, Cut in Cuts do
		if Check then
			Check()
		end
		local Style = ReadStyle(State.Editable, Cut.Face)
		for _, Polygon in Cut.Polygons do
			for Index = 2, #Polygon - 1 do
				if Check then
					Check()
				end
				local Weights = { Polygon[1], Polygon[Index], Polygon[Index + 1] }
				local A, B = Weights[2] - Weights[1], Weights[3] - Weights[1]
				if A:Cross(B).Magnitude > EPSILON then
					AddFace(State, Cut.Triangle, Weights, Style, State.FaceGroups[Cut.Face], State.FaceOrigins[Cut.Face])
				end
			end
		end

		State.Editable:RemoveFace(Cut.Face)
		State.Faces[Cut.Face] = nil
		State.FaceGroups[Cut.Face] = nil
		State.FaceOrigins[Cut.Face] = nil
	end

	RemoveDetachedPieces(State, Check)
	if Check then
		Check()
	end
	State.Editable:RemoveUnused()
	local UsedVertices: { [number]: boolean } = {}
	for _, Triangle in State.Faces do
		if Check then
			Check()
		end
		for _, Id in Triangle do
			UsedVertices[Id] = true
		end
	end
	for Id in State.Vertices do
		if Check then
			Check()
		end
		if not UsedVertices[Id] then
			State.Vertices[Id] = nil
		end
	end

	if not State.Applied then
		if Check then
			Check()
		end
		local Texture = State.Mesh.TextureContent
		State.Mesh:ApplyMesh(State.Prepared)
		State.Applied = true
		State.Mesh.TextureContent = Texture
	end
end

local function CommitCuts(State: State, Cuts: { Cut }, Check: Checkpoint?): boolean
	if #Cuts == 0 then
		return false
	end

	ApplyCuts(State, Cuts, Check)
	State.RegeneratesAt = os.clock() + REGENERATION_TIME
	ScheduleRefresh()
	return true
end

local function PunchHole(
	State: State, Positions: { [number]: Vector3 }, Center: Vector3, Direction: Vector3, Radius: number, Check: Checkpoint?
): boolean
	local Cuts: { Cut } = {}
	for Face, Triangle in State.Faces do
		if Check then
			Check()
		end
		local World = { Positions[Triangle[1]], Positions[Triangle[2]], Positions[Triangle[3]] }
		local Polygons = ClothGeometry.CutTriangle(World, Center, Direction, Radius)
		if Polygons then
			table.insert(Cuts, { Face = Face, Triangle = Triangle, Polygons = Polygons })
		end
	end

	return CommitCuts(State, Cuts, Check)
end

local function MaterialPoint(State: State, Triangle: { number }, Coordinate: Vector3): Vector3
	return (State.Vertices[Triangle[1]].Position * Coordinate.X + State.Vertices[Triangle[2]].Position * Coordinate.Y
		+ State.Vertices[Triangle[3]].Position * Coordinate.Z) * State.Scale
end

local function GetSweepMarks(State: State, Sweeps: { Sweep }, Check: Checkpoint?): { [number]: { Stroke } }
	local MarksByOrigin: { [number]: { Stroke } } = {}
	for _, Sweep in Sweeps do
		local Triangles = { { Sweep.A, Sweep.B, Sweep.D }, { Sweep.A, Sweep.D, Sweep.C } }
		local SweepMin = Sweep.A:Min(Sweep.B):Min(Sweep.C):Min(Sweep.D) - SWEEP_BOUNDS_PADDING
		local SweepMax = Sweep.A:Max(Sweep.B):Max(Sweep.C):Max(Sweep.D) + SWEEP_BOUNDS_PADDING
		local Positions = GetWorldVertices(State, Sweep.Pose, Check)
		for Face, Triangle in State.Faces do
			if Check then
				Check()
			end

			local P0, P1, P2 = Positions[Triangle[1]], Positions[Triangle[2]], Positions[Triangle[3]]
			local FaceMin, FaceMax = P0:Min(P1):Min(P2), P0:Max(P1):Max(P2)
			if FaceMin.X > SweepMax.X or FaceMax.X < SweepMin.X or FaceMin.Y > SweepMax.Y or FaceMax.Y < SweepMin.Y
				or FaceMin.Z > SweepMax.Z or FaceMax.Z < SweepMin.Z then
				continue
			end

			local World = { P0, P1, P2 }
			local Start, Finish
			for _, SweptTriangle in Triangles do
				local A, B = ClothGeometry.IntersectTriangles(World, SweptTriangle)
				if A and B then
					if not Start then
						Start, Finish = A, B
					else
						local Points = { Start, Finish, A, B }
						local Longest = (Finish - Start).Magnitude
						for Index, Point in Points do
							for Other = Index + 1, #Points do
								local Distance = (Point - Points[Other]).Magnitude
								if Distance > Longest then
									Start, Finish, Longest = Point, Points[Other], Distance
								end
							end
						end
					end
				end
			end

			if Start and Finish then
				local A = ClothGeometry.Barycentric(Start, World)
				local B = ClothGeometry.Barycentric(Finish, World)
				local Normal = (World[2] - World[1]):Cross(World[3] - World[1])
				if not A or not B or Normal.Magnitude < EPSILON then
					continue
				end

				local Across = Normal.Unit:Cross((Finish - Start).Unit)
				local Offset = ClothGeometry.Barycentric(Start + Across * (SWORD_CUT_WIDTH * 0.5), World)
				if not Offset then
					continue
				end
				local Origin = State.FaceOrigins[Face]
				local Marks = MarksByOrigin[Origin]
				if not Marks then
					Marks = {}
					MarksByOrigin[Origin] = Marks
				end
				local RestStart = MaterialPoint(State, Triangle, A)
				table.insert(Marks, {
					Start = RestStart, Finish = MaterialPoint(State, Triangle, B),
					Width = (MaterialPoint(State, Triangle, Offset) - RestStart).Magnitude * 2,
				})
			end
		end
	end
	return MarksByOrigin
end

function ClothController:CollectBladeCuts(Batch: BladeBatch, PreviousBase: Vector3, PreviousTip: Vector3, Base: Vector3, Tip: Vector3): boolean
	if not IsEnabled() or ((Base - PreviousBase).Magnitude < EPSILON and (Tip - PreviousTip).Magnitude < EPSILON) then
		return false
	end

	local Center = (PreviousBase + PreviousTip + Base + Tip) * 0.25
	local SweepRadius = math.max((PreviousBase - Center).Magnitude, (PreviousTip - Center).Magnitude,
		(Base - Center).Magnitude, (Tip - Center).Magnitude)
	local Hit = false
	for Mesh in EligibleMeshes do
		if not Mesh:IsDescendantOf(workspace) or (Mesh.Position - Center).Magnitude > Mesh.Size.Magnitude * 1.5 + SweepRadius then
			continue
		end

		local Sweeps = Batch[Mesh]
		if not Sweeps then
			Sweeps = {}
			Batch[Mesh] = Sweeps
		end
		table.insert(Sweeps, { A = PreviousBase, B = PreviousTip, C = Base, D = Tip, Pose = CapturePose(Mesh) })
		Hit = true
	end
	return Hit
end

local function CutSweeps(State: State, Sweeps: { Sweep }, Check: Checkpoint?): boolean
	local MarksByOrigin = GetSweepMarks(State, Sweeps, Check)
	local Cuts: { Cut } = {}
	for Face, Triangle in State.Faces do
		if Check then
			Check()
		end
		local Marks = MarksByOrigin[State.FaceOrigins[Face]]
		if not Marks then
			continue
		end
		local Rest = { State.Vertices[Triangle[1]].Position * State.Scale,
			State.Vertices[Triangle[2]].Position * State.Scale, State.Vertices[Triangle[3]].Position * State.Scale }
		local Polygons: { ClothGeometry.Polygon } = { { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } }
		local Changed = false
		for _, Mark in Marks do
			local Remaining = {}
			for _, Polygon in Polygons do
				if Check then
					Check()
				end
				local Pieces = ClothGeometry.CutPolygonAlongSegment(Polygon, Rest, Mark.Start, Mark.Finish, Mark.Width)
				if not Pieces then
					table.insert(Remaining, Polygon)
					continue
				end

				Changed = true
				for _, Piece in Pieces do
					table.insert(Remaining, Piece)
				end
			end
			Polygons = Remaining
			if #Polygons == 0 then
				break
			end
		end
		if Changed then
			table.insert(Cuts, { Face = Face, Triangle = Triangle, Polygons = Polygons })
		end
	end
	return CommitCuts(State, Cuts, Check)
end

function ClothController:CommitBladeCuts(Batch: BladeBatch, Deferred: boolean?): boolean
	local Hit = false
	if IsEnabled() then
		for Mesh, Sweeps in Batch do
			if not ApplyOrQueue(Mesh, function(State: State, Check: Checkpoint?): boolean
				return CutSweeps(State, Sweeps, Check)
			end, Deferred) then
				continue
			end
			Hit = true
		end
	end

	table.clear(Batch)
	return Hit
end

function ClothController:CutByBlade(PreviousBase: Vector3, PreviousTip: Vector3, Base: Vector3, Tip: Vector3): boolean
	local Batch: BladeBatch = {}
	self:CollectBladeCuts(Batch, PreviousBase, PreviousTip, Base, Tip)
	return self:CommitBladeCuts(Batch)
end

function ClothController:HitByProjectile(Origin: Vector3, Displacement: Vector3,
	IsFirearm: boolean, HitCloths: { [MeshPart]: boolean }, Deferred: boolean?): boolean
	if not IsEnabled() or Displacement.Magnitude < EPSILON then
		return false
	end

	local Hit = false
	for Mesh in EligibleMeshes do
		if HitCloths[Mesh] or not Mesh:IsDescendantOf(workspace) then
			continue
		end

		local BoundsRadius = Mesh.Size.Magnitude * 1.5
		if ClothGeometry.SegmentDistanceSquared(Origin, Displacement, Mesh.Position) > BoundsRadius * BoundsRadius then
			continue
		end

		local State = States[Mesh]
		local PoseAtContact = if Deferred or not State or WorkingOn[Mesh] or PendingHits[Mesh] then CapturePose(Mesh) else nil
		if ApplyOrQueue(Mesh, function(Ready: State, Check: Checkpoint?): boolean
			if HitCloths[Mesh] then
				return false
			end

			local Positions = GetWorldVertices(Ready, PoseAtContact, Check)
			local Closest: number?
			for _, Triangle in Ready.Faces do
				if Check then
					Check()
				end
				local Alpha = ClothGeometry.IntersectTriangle(Origin, Displacement,
					{ Positions[Triangle[1]], Positions[Triangle[2]], Positions[Triangle[3]] })
				if Alpha and (not Closest or Alpha < Closest) then
					Closest = Alpha
				end
			end
			if not Closest or not PunchHole(Ready, Positions, Origin + Displacement * Closest, Displacement.Unit,
				if IsFirearm then BULLET_HOLE_RADIUS else ARROW_HOLE_RADIUS, Check) then
				return false
			end

			HitCloths[Mesh] = true
			return true
		end, Deferred) then
			Hit = true
		end
	end

	return Hit
end

function ClothController.KnitStart()
	Players.LocalPlayer:GetAttributeChangedSignal("ClothCut"):Connect(function()
		if not IsEnabled() then
			table.clear(Loading)
			table.clear(PendingHits)
			for Mesh in WorkingOn do
				States[Mesh] = nil
			end
		end
		ScheduleRefresh()
	end)
	Players.LocalPlayer.CharacterAdded:Connect(BindCharacter)
	if Players.LocalPlayer.Character then
		BindCharacter(Players.LocalPlayer.Character)
	end

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed >= DISTANCE_CHECK_INTERVAL then
			Elapsed %= DISTANCE_CHECK_INTERVAL
			UpdateDistance()
		end
	end)

	CollectionService:GetInstanceAddedSignal("Cloth"):Connect(TrackRoot)
	CollectionService:GetInstanceRemovedSignal("Cloth"):Connect(function(Root: Instance)
		local Connections = RootConnections[Root]
		if Connections then
			for _, Connection in Connections do
				Connection:Disconnect()
			end
			RootConnections[Root] = nil
		end
		ScheduleRefresh()
	end)

	for _, Root in CollectionService:GetTagged("Cloth") do
		TrackRoot(Root)
	end
end

return ClothController
