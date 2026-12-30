local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local WeaponVisuals = require(ReplicatedStorage.Shared.Utils.WeaponVisuals)

local WeaponVisualController = Knit.CreateController({ Name = "WeaponVisualController" })

type Visual = {
	Geometry: BasePart,
	BloodConnection: RBXScriptConnection?,
	-- What a blade inside its sheath looked like before it was hidden.
	Hidden: { [BasePart | Decal]: number }?,
}

type CharacterVisuals = {
	Connections: { RBXScriptConnection },
	Sources: { [ObjectValue]: RBXScriptConnection },
	Loaded: { [ObjectValue]: Visual },
	Watched: { [Instance]: RBXScriptConnection },
	Sheathing: AnimationTrack?,
}

local Characters: { [Model]: CharacterVisuals } = {}
local BloodTextures = ReplicatedStorage.Assets.VFX.SwordBlood["1"]

-- The server plays these, and a replicated track only carries the animation id.
local SheatheTimes: { [string]: number } = {}
for _, Animation: Animation in ReplicatedStorage.Assets.Animations.Combat:QueryDescendants("Animation") do
	SheatheTimes[Animation.AnimationId] = WeaponVisuals.SheatheTimes[Animation.Name]
end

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

local function GetWeapon(Character: Model, Part: Instance): Instance?
	local Assets = Character:FindFirstChild("Assets")
	local Folder = Assets and Assets:FindFirstChild("Weapon")
	if not Folder or not Part:IsDescendantOf(Folder) then
		return nil
	end

	local Weapon = Part
	while Weapon.Parent ~= Folder do
		Weapon = Weapon.Parent :: Instance
	end
	return Weapon
end

local function IsInSheath(Character: Model, State: CharacterVisuals, Part: Instance): boolean
	if not Part:GetAttribute(WeaponVisuals.BladeAttribute) then
		return false
	end

	local Weapon = GetWeapon(Character, Part)
	local SheathName = Weapon and WeaponVisuals.SheathNames[Weapon.Name]
	if not Weapon or not SheathName or not (Weapon.Parent :: Instance):FindFirstChild(SheathName) then
		return false
	end
	return State.Sheathing ~= nil or not WeaponVisuals.IsHeld(Weapon)
end

local function SetHidden(Visual: Visual, Hide: boolean)
	local Hidden = Visual.Hidden
	if Hide == (Hidden ~= nil) then
		return
	end

	if Hidden then
		for Object, Transparency in Hidden do
			Object.Transparency = Transparency
		end
		Visual.Hidden = nil
		return
	end

	local Shown: { [BasePart | Decal]: number } = { [Visual.Geometry] = Visual.Geometry.Transparency }
	for _, Detail: Decal in Visual.Geometry:QueryDescendants("Decal") do
		Shown[Detail] = Detail.Transparency
	end
	for Object in Shown do
		Object.Transparency = 1
	end
	Visual.Hidden = Shown
end

-- A blade in its sheath is hidden: the two move separately, and it would cut through the side.
local function UpdateBlades(Character: Model, State: CharacterVisuals)
	for Reference, Visual in State.Loaded do
		local Part = Reference.Parent
		if Part then
			SetHidden(Visual, IsInSheath(Character, State, Part))
		end
	end
end

local function WatchSheathing(Character: Model, State: CharacterVisuals, Animator: Animator): RBXScriptConnection
	return Animator.AnimationPlayed:Connect(function(Track: AnimationTrack)
		local SheatheTime = Track.Animation and SheatheTimes[Track.Animation.AnimationId]
		if not SheatheTime then
			return
		end

		task.delay(math.max(SheatheTime - Track.TimePosition, 0), function()
			if Characters[Character] ~= State or not Track.IsPlaying then
				return
			end

			State.Sheathing = Track
			UpdateBlades(Character, State)
			Track.Ended:Once(function()
				if State.Sheathing == Track then
					State.Sheathing = nil
					UpdateBlades(Character, State)
				end
			end)
		end)
	end)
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

	local Visual: Visual = {
		Geometry = Geometry,
		BloodConnection = if Part.Name == "Blade" then BindBlood(Part, Geometry) else nil,
	}
	State.Loaded[Reference] = Visual
	SetHidden(Visual, IsInSheath(Character, State, Part))
end

function WeaponVisualController:BindCharacter(Character: Model)
	if Characters[Character] then
		return
	end

	local State: CharacterVisuals = { Connections = {}, Sources = {}, Loaded = {}, Watched = {} }
	Characters[Character] = State

	local function Watch(Object: Instance)
		if State.Watched[Object] then
			return
		end

		if Object:IsA("Animator") then
			State.Watched[Object] = WatchSheathing(Character, State, Object)
		elseif Object:IsA("Weld") and table.find(WeaponVisuals.HandWeldNames, Object.Name) then
			State.Watched[Object] = Object:GetPropertyChangedSignal("Enabled"):Connect(function()
				if Object.Enabled then
					State.Sheathing = nil
				end
				UpdateBlades(Character, State)
			end)
			UpdateBlades(Character, State)
		elseif Object:IsA("Model") and (Object.Name == "Sheath" or Object.Name == "LeftSheath") then
			UpdateBlades(Character, State)
		end
	end

	local function Add(Object: Instance)
		Watch(Object)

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
		local Watched = State.Watched[Object]
		if Watched then
			State.Watched[Object] = nil
			Watched:Disconnect()
		end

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

	for _, Object in Character:QueryDescendants("ObjectValue, Weld, Animator") do
		Add(Object)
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
	for _, Connection in State.Watched do
		Connection:Disconnect()
	end
	for Reference, Connection in State.Sources do
		Connection:Disconnect()
		UnloadVisual(State, Reference)
	end
end

return WeaponVisualController
