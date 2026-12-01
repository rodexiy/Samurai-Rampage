local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)

local RaceController = Knit.CreateController({
	Name = "RaceController",
})

local RaceAssets = ReplicatedStorage.Assets.Races

local CharacterConnections = {}
local OriginalBodyColors = {}

type HairColors = {
	Color: Color3,
	TextureId: string,
	VertexColor: Vector3?,
	Surfaces: Folder?,
}

local OriginalHairColors: { [BasePart]: HairColors } = setmetatable({}, { __mode = "k" })

local function UpdateHairPart(Part: BasePart, IsOni: boolean)
	local Mesh = Part:FindFirstChildWhichIsA("SpecialMesh")
	if not Mesh and not Part:IsA("MeshPart") then
		return
	end

	local Original = OriginalHairColors[Part]
	if IsOni then
		if not Original then
			Original = {
				Color = Part.Color,
				TextureId = if Mesh then Mesh.TextureId else (Part :: MeshPart).TextureID,
				VertexColor = if Mesh then Mesh.VertexColor else nil,
			}
			OriginalHairColors[Part] = Original
		end

		if Mesh then
			Mesh.TextureId = ""
			Mesh.VertexColor = Vector3.one
		else
			(Part :: MeshPart).TextureID = ""
			for _, Surface in Part:GetChildren() do
				if Surface:IsA("SurfaceAppearance") then
					if not Original.Surfaces then
						Original.Surfaces = Instance.new("Folder")
						Original.Surfaces.Parent = Part
					end
					Surface.Parent = Original.Surfaces
				end
			end
		end
		Part.Color = Color3.fromRGB(222, 222, 222)
	elseif Original then
		OriginalHairColors[Part] = nil
		Part.Color = Original.Color
		if Mesh then
			Mesh.TextureId = Original.TextureId
			Mesh.VertexColor = Original.VertexColor or Vector3.one
		else
			(Part :: MeshPart).TextureID = Original.TextureId
		end
		if Original.Surfaces then
			for _, Surface in Original.Surfaces:GetChildren() do
				Surface.Parent = Part
			end
			Original.Surfaces:Destroy()
		end
	end
end

local function UpdateHair(Hair: Accessory, IsOni: boolean)
	if Hair.Name ~= "Hair" and Hair.AccessoryType ~= Enum.AccessoryType.Hair then
		return
	end

	for _, Part: BasePart in Hair:QueryDescendants("BasePart") do
		UpdateHairPart(Part, IsOni)
	end
end

local function GetOrCreateRaceFolder(Character: Model)
	local Assets = Character:WaitForChild("Assets", 5)
	if not Assets then
		return
	end

	local RaceFolder = Assets:FindFirstChild("Race")
	if not RaceFolder then
		RaceFolder = Instance.new("Folder")
		RaceFolder.Name = "Race"
		RaceFolder.Parent = Assets
	end

	return RaceFolder
end

local function GetRaceModel(Character: Model)
	local RaceName = Appearance.GetAttribute(Character, "Race")
	local RaceVariant = Appearance.GetAttribute(Character, "RaceVariant")
	if not RaceName or not RaceVariant then
		return
	end

	local Race = RaceAssets:FindFirstChild(RaceName)
	if not Race then
		return
	end

	return Race:FindFirstChild(RaceVariant)
end

local function CacheOriginalBodyColors(Character: Model, NeedsOverride: boolean)
	if OriginalBodyColors[Character] then
		return
	end

	local BodyColors = Character:FindFirstChildWhichIsA("BodyColors")
	if BodyColors then
		OriginalBodyColors[Character] = BodyColors:Clone()
	elseif NeedsOverride then
		local Colors = Instance.new("BodyColors")
		for Property, PartName in Appearance.BodyParts do
			local Part = Character:FindFirstChild(PartName)
			if Part and Part:IsA("BasePart") then
				Colors[Property] = Part.Color
			end
		end
		OriginalBodyColors[Character] = Colors
	end
end

local function RestoreOriginalBodyColors(Character: Model)
	local BodyColors = Character:FindFirstChildWhichIsA("BodyColors")
	if BodyColors and BodyColors:GetAttribute("ClientRaceBodyColors") then
		BodyColors:Destroy()
	end

	if not Character:FindFirstChildWhichIsA("BodyColors") and OriginalBodyColors[Character] then
		local RestoredBodyColors = OriginalBodyColors[Character]:Clone()
		RestoredBodyColors.Parent = Character
	end
end

function RaceController:UnloadRace(Character: Model)
	local RaceFolder = GetOrCreateRaceFolder(Character)
	if not RaceFolder then
		return
	end

	local Equipables = RaceFolder.Parent and RaceFolder.Parent:FindFirstChild("Equipables")
	for _, Model in RaceFolder:GetChildren() do
		if Model:GetAttribute("HidePart0") then
			local CharacterPart = Character:FindFirstChild(Model.Name)
			if CharacterPart and CharacterPart:IsA("BasePart") then
				local HiddenByEquipment = false
				for _, Slot in if Equipables then Equipables:GetChildren() else {} do
					if Appearance.HidesBodyPart(Slot, Model.Name) then
						HiddenByEquipment = true
						break
					end
				end
				CharacterPart.Transparency = if HiddenByEquipment then 1 else 0
			end
		end

		for _, Asset in Model:GetDescendants() do
			Asset:RemoveTag("SmartBone")
		end
	end

	RaceFolder:ClearAllChildren()
	RestoreOriginalBodyColors(Character)
end

function RaceController:UpdatePupilColor(Character: Model)
	local RaceFolder = GetOrCreateRaceFolder(Character)
	if not RaceFolder then
		return
	end

	local Pupil = RaceFolder:FindFirstChild("Pupil", true)
	if Pupil and Pupil:IsA("BasePart") then
		local EyesColor = Appearance.GetAttribute(Character, "EyesColor")
		if typeof(EyesColor) == "Color3" then
			Pupil.Color = EyesColor
		end
	end
end

function RaceController:LoadRace(Character: Model)
	local RaceModel = GetRaceModel(Character)
	local RaceBodyColors = RaceModel and RaceModel:FindFirstChildWhichIsA("BodyColors")
	local Disguise = Character:FindFirstChild(Appearance.Name)
	CacheOriginalBodyColors(Character, RaceBodyColors ~= nil or Disguise ~= nil)
	self:UnloadRace(Character)

	local IsOni = Appearance.GetAttribute(Character, "Race") == "Oni"
	for _, Accessory in Character:GetChildren() do
		if Accessory:IsA("Accessory") then
			UpdateHair(Accessory, IsOni)
		end
	end

	if RaceBodyColors or Disguise then
		local BodyColorsClone = if RaceBodyColors then RaceBodyColors:Clone() else Instance.new("BodyColors")
		if Disguise and not RaceBodyColors then
			for Property in Appearance.BodyParts do
				local Color = Disguise:GetAttribute(Property)
				if typeof(Color) == "Color3" then
					BodyColorsClone[Property] = Color
				end
			end
		end

		local BodyColors = Character:FindFirstChildWhichIsA("BodyColors")
		if BodyColors then
			BodyColors:Destroy()
		end

		BodyColorsClone:SetAttribute("ClientRaceBodyColors", true)
		BodyColorsClone.Parent = Character
	end

	if not RaceModel then
		return
	end

	local RaceFolder = GetOrCreateRaceFolder(Character)
	if not RaceFolder then
		return
	end

	for _, Part in RaceModel:GetChildren() do
		if Part:IsA("BodyColors") or Part.Name == "Parts" then
			continue
		end

		local CharacterPart = Character:FindFirstChild(Part.Name)
		if not CharacterPart or not CharacterPart:IsA("BasePart") then
			continue
		end

		local PartClone = Part:Clone()

		for _, Descendant in PartClone:GetDescendants() do
			if Descendant:IsA("BasePart") then
				Descendant.CanCollide = false
				Descendant.Anchored = false
				Descendant.Massless = true
			end
		end

		local Weld = Instance.new("WeldConstraint")
		Weld.Part0 = CharacterPart

		if PartClone:IsA("Model") then
			if not PartClone.PrimaryPart then
				PartClone:Destroy()
				Weld:Destroy()
				continue
			end

			Weld.Part1 = PartClone.PrimaryPart
			Weld.Parent = PartClone.PrimaryPart
		else
			Weld.Part1 = PartClone
			Weld.Parent = PartClone
		end

		if PartClone:GetAttribute("HidePart0") then
			CharacterPart.Transparency = 1
		end

		PartClone:PivotTo(CharacterPart:GetPivot())
		PartClone.Parent = RaceFolder
	end

	self:UpdatePupilColor(Character)
end

function RaceController:BindCharacter(Character: Model)
	if CharacterConnections[Character] then
		return
	end

	local Connections = {}
	CharacterConnections[Character] = Connections

	if not Character:WaitForChild("Assets", 5) then
		CharacterConnections[Character] = nil
		return
	end

	self:LoadRace(Character)

	table.insert(Connections, Character:GetAttributeChangedSignal("Race"):Connect(function()
		self:LoadRace(Character)
	end))

	table.insert(Connections, Character:GetAttributeChangedSignal("RaceVariant"):Connect(function()
		self:LoadRace(Character)
	end))

	table.insert(Connections, Character:GetAttributeChangedSignal("EyesColor"):Connect(function()
		self:UpdatePupilColor(Character)
	end))

	local function UpdateDisguise(Child: Instance)
		if Child.Name == Appearance.Name then
			self:LoadRace(Character)
		end
	end
	table.insert(Connections, Character.ChildAdded:Connect(UpdateDisguise))
	table.insert(Connections, Character.ChildRemoved:Connect(UpdateDisguise))
	table.insert(Connections, Character.DescendantAdded:Connect(function(Child: Instance)
		if not (Child:IsA("BasePart") or Child:IsA("SpecialMesh") or Child:IsA("SurfaceAppearance")) then
			return
		end

		local Hair = Child:FindFirstAncestorWhichIsA("Accessory")
		if Hair and Hair.Parent == Character then
			UpdateHair(Hair, Appearance.GetAttribute(Character, "Race") == "Oni")
		end
	end))

	table.insert(Connections, Character.Destroying:Connect(function()
		for _, Connection in Connections do
			Connection:Disconnect()
		end
		CharacterConnections[Character] = nil
		if OriginalBodyColors[Character] then
			OriginalBodyColors[Character]:Destroy()
		end
		OriginalBodyColors[Character] = nil
	end))
end

function RaceController.KnitStart()
	local Entity = workspace:WaitForChild("Entity")

	for _, Character in Entity:GetChildren() do
		if Character:IsA("Model") then
			task.spawn(function()
				RaceController:BindCharacter(Character)
			end)
		end
	end

	Entity.ChildAdded:Connect(function(Character)
		if Character:IsA("Model") then
			RaceController:BindCharacter(Character)
		end
	end)
end

return RaceController
