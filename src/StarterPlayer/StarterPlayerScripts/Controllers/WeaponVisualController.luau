local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local WeaponVisuals = require(ReplicatedStorage.Shared.Utils.WeaponVisuals)

local WeaponVisualController = Knit.CreateController({ Name = "WeaponVisualController" })

type Visual = {
	Geometry: BasePart,
	BloodConnection: RBXScriptConnection?,
}

type CharacterVisuals = {
	Connections: { RBXScriptConnection },
	Sources: { [ObjectValue]: RBXScriptConnection },
	Loaded: { [ObjectValue]: Visual },
}

local Characters: { [Model]: CharacterVisuals } = {}
local BloodTextures = ReplicatedStorage.Assets.VFX.SwordBlood["1"]

local function GetSource(Object: Instance): ObjectValue?
	if Object.Name == WeaponVisuals.SourceName and Object:IsA("ObjectValue") then
		return Object
	end
	return nil
end

local function UnloadVisual(State: CharacterVisuals, Reference: ObjectValue)
	local Visual = State.Loaded[Reference]
	if not Visual then
		return
	end

	State.Loaded[Reference] = nil
	if Visual.BloodConnection then
		Visual.BloodConnection:Disconnect()
	end
	Visual.Geometry:Destroy()
end

local function BindBlood(Part: BasePart, Geometry: BasePart): RBXScriptConnection
	local Blood: { Instance } = {}
	local function Update()
		for _, Texture in Blood do
			Texture:Destroy()
		end
		table.clear(Blood)

		if Part:GetAttribute(WeaponVisuals.BloodAttribute) then
			for _, Texture in BloodTextures:GetChildren() do
				local Copy = Texture:Clone()
				Copy.Parent = Geometry
				table.insert(Blood, Copy)
			end
		end
	end

	Update()
	return Part:GetAttributeChangedSignal(WeaponVisuals.BloodAttribute):Connect(Update)
end

local function UpdateVisual(Character: Model, State: CharacterVisuals, Reference: ObjectValue)
	local Part, Source = Reference.Parent, Reference.Value
	local Disguise = Character:FindFirstChild(Appearance.Name)
	if not Part or not Part:IsA("BasePart") or not Source or not Source:IsA("BasePart")
		or not Reference:IsDescendantOf(Character) or (Disguise and not Reference:IsDescendantOf(Disguise)) then
		UnloadVisual(State, Reference)
		return
	end
	if State.Loaded[Reference] then
		return
	end

	local Geometry = Instance.fromExisting(Source) :: BasePart
	Geometry.Name = "WeaponGeometry"
	Geometry.Anchored = false
	Geometry.CanCollide = false
	Geometry.CanTouch = false
	Geometry.CanQuery = false
	Geometry.Massless = true
	Geometry.RootPriority = -127
	Geometry.Size = Part.Size
	Geometry.CFrame = Part.CFrame
	for _, Tag in Geometry:GetTags() do
		Geometry:RemoveTag(Tag)
	end

	for _, Child in Source:GetChildren() do
		if not Child.Archivable or not WeaponVisuals.IsSurfaceDetail(Child) then
			continue
		end

		local Detail = Child:Clone()
		if Detail:IsA("SpecialMesh") then
			Detail.Scale *= Part.Size / Source.Size
		end
		Detail.Parent = Geometry
	end

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Part
	Weld.Part1 = Geometry
	Weld.Parent = Geometry
	Geometry.Parent = Part
	State.Loaded[Reference] = {
		Geometry = Geometry,
		BloodConnection = if Part.Name == "Blade" then BindBlood(Part, Geometry) else nil,
	}
end

function WeaponVisualController:BindCharacter(Character: Model)
	if Characters[Character] then
		return
	end

	local State: CharacterVisuals = { Connections = {}, Sources = {}, Loaded = {} }
	Characters[Character] = State

	local function Add(Object: Instance)
		local Reference = GetSource(Object)
		if not Reference or State.Sources[Reference] then
			return
		end

		State.Sources[Reference] = Reference:GetPropertyChangedSignal("Value"):Connect(function()
			UnloadVisual(State, Reference)
			UpdateVisual(Character, State, Reference)
		end)
		UpdateVisual(Character, State, Reference)
	end

	local function UpdateDisguise(Child: Instance)
		if Child.Name == Appearance.Name then
			for Reference in State.Sources do
				UpdateVisual(Character, State, Reference)
			end
		end
	end

	table.insert(State.Connections, Character.DescendantAdded:Connect(Add))
	table.insert(State.Connections, Character.DescendantRemoving:Connect(function(Object: Instance)
		local Reference = GetSource(Object)
		local Connection = Reference and State.Sources[Reference]
		if Reference and Connection then
			State.Sources[Reference] = nil
			Connection:Disconnect()
			UnloadVisual(State, Reference)
		end
	end))
	table.insert(State.Connections, Character.ChildAdded:Connect(UpdateDisguise))
	table.insert(State.Connections, Character.ChildRemoved:Connect(UpdateDisguise))

	for _, Reference in Character:QueryDescendants("ObjectValue") do
		Add(Reference)
	end
end

function WeaponVisualController:UnbindCharacter(Character: Model)
	local State = Characters[Character]
	if not State then
		return
	end

	Characters[Character] = nil
	for _, Connection in State.Connections do
		Connection:Disconnect()
	end
	for Reference, Connection in State.Sources do
		Connection:Disconnect()
		UnloadVisual(State, Reference)
	end
end

return WeaponVisualController
