local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local EquipmentController = Knit.CreateController({
	Name = "EquipmentController",
})

local Items = require(ReplicatedStorage.Shared.Index.Items)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local Equipables = ReplicatedStorage.Assets.Equipables

local EquipmentTypes = {
	"Head",
	"Face",
	"Torso",
	"Legs",
	"Back",
	"Eyes",
	"Waist",
	"Prosthetic",
	"Artifact",
}

type PartReplacements = { [string]: Instance }

local CharacterConnections = {}
local CharacterReplacements: { [Model]: PartReplacements } = {}

local function GetEquipmentModel(EquipmentName: string): Instance?
	return Equipables:FindFirstChild(EquipmentName, true)
end

local function GetEquipmentLayout(Character: Model): ({ [string]: Instance }, PartReplacements)
	local Models: { [string]: Instance } = {}
	local Replacements: PartReplacements = {}
	for _, Type in EquipmentTypes do
		local EquipmentName = Appearance.GetAttribute(Character, Type)
		local EquipmentModel = if typeof(EquipmentName) == "string" then GetEquipmentModel(EquipmentName) else nil
		if not EquipmentModel then
			continue
		end
		Models[Type] = EquipmentModel

		for _, Part in EquipmentModel:GetChildren() do
			if Part.Name ~= "Parts" and not Replacements[Part.Name] and Part:GetAttribute("HidePart0") and Part.Archivable
				and (Part:IsA("BasePart") or (Part:IsA("Model") and Part.PrimaryPart)) then
				Replacements[Part.Name] = Part
			end
		end
	end

	return Models, Replacements
end

local function HasReplacementChange(EquipmentModel: Instance?, Previous: PartReplacements, Current: PartReplacements): boolean
	if not EquipmentModel then
		return false
	end

	for _, Part in EquipmentModel:GetChildren() do
		if Previous[Part.Name] ~= Current[Part.Name] then
			return true
		end
	end

	return false
end

local function GetOrCreateEquipmentFolder(Character: Model, Type: string)
	local Assets = Character:WaitForChild("Assets", 5)
	if not Assets then
		return
	end

	local EquipablesFolder = Assets:FindFirstChild("Equipables")
	if not EquipablesFolder then
		EquipablesFolder = Instance.new("Folder")
		EquipablesFolder.Name = "Equipables"
		EquipablesFolder.Parent = Assets
	end

	local TypeFolder = EquipablesFolder:FindFirstChild(Type)
	if not TypeFolder then
		TypeFolder = Instance.new("Folder")
		TypeFolder.Name = Type
		TypeFolder.Parent = EquipablesFolder
	end

	return TypeFolder
end

local function SetHairTransparency(Character: Model, Transparency: number)
	for _, Hair in Character:GetChildren() do
		if Hair.Name ~= "Hair" then
			continue
		end

		for _, Part in Hair:GetDescendants() do
			if Part:IsA("BasePart") then
				Part.Transparency = Transparency
			end
		end
	end
end

local function GetCharacterModelScale(Character: Model): number
	local ModelScale = Character:GetAttribute("ModelScale")
	if typeof(ModelScale) == "number" then
		return ModelScale
	end

	return Character:GetScale()
end

local function ScaleEquipmentClone(EquipmentClone: Instance, ModelScale: number)
	if math.abs(ModelScale - 1) < 0.001 then
		return
	end

	if EquipmentClone:IsA("Model") then
		EquipmentClone:ScaleTo(EquipmentClone:GetScale() * ModelScale)
	elseif EquipmentClone:IsA("BasePart") then
		EquipmentClone.Size *= ModelScale

		for _, Descendant in EquipmentClone:GetDescendants() do
			if Descendant:IsA("Attachment") then
				Descendant.Position *= ModelScale
			elseif Descendant:IsA("SpecialMesh") then
				Descendant.Scale *= ModelScale
			end
		end
	end
end

function EquipmentController:UnloadEquipment(Character: Model, Type: string)
	local TypeFolder = GetOrCreateEquipmentFolder(Character, Type)
	if not TypeFolder then
		return
	end

	local Assets = Character:FindFirstChild("Assets")
	local Race = Assets and Assets:FindFirstChild("Race")
	for _, Model in TypeFolder:GetChildren() do
		if Model:GetAttribute("HidePart0") then
			local CharacterPart = Character:FindFirstChild(Model.Name)
			if CharacterPart and CharacterPart:IsA("BasePart") then
				CharacterPart.Transparency = if Appearance.HidesBodyPart(Race, Model.Name) then 1 else 0
			end
		end

		for _, Asset in Model:GetDescendants() do
			Asset:RemoveTag("SmartBone")
		end
	end

	if Type == "Head" then
		SetHairTransparency(Character, 0)
	end

	TypeFolder:ClearAllChildren()
end

function EquipmentController:ApplyFlag(Character: Model)
	if Appearance.GetAttribute(Character, "Back") ~= "Flag" then
		return
	end

	local TypeFolder = GetOrCreateEquipmentFolder(Character, "Back")
	if not TypeFolder then
		return
	end

	local Color = Appearance.GetAttribute(Character, "FlagColor")
	for _, Part in TypeFolder:GetDescendants() do
		if Part:IsA("BasePart") and Part.Name == "Flag" then
			Part.Color = Color3.fromHex(Color or "ffffff")
		end
	end

	local ImagePart = TypeFolder:FindFirstChild("ImagePart", true)
	if not ImagePart then
		return
	end

	local Image = Appearance.GetAttribute(Character, "FlagImage")
	for _, Decal in ImagePart:GetDescendants() do
		if Decal:IsA("Decal") then
			Decal.Texture = if Image then "rbxassetid://" .. tostring(Image) else ""
		end
	end
end

local function LoadEquipmentSlot(Character: Model, Type: string, EquipmentModel: Instance?, Replacements: PartReplacements)
	local EquipmentName = Appearance.GetAttribute(Character, Type)
	if typeof(EquipmentName) ~= "string" then
		return
	end

	local ItemData = Items[EquipmentName]
	local HeadReplacement = Replacements.Head
	if ItemData and ItemData.HideHair and Type == "Head" and (not HeadReplacement or HeadReplacement.Parent == EquipmentModel) then
		SetHairTransparency(Character, 1)
	end

	if not EquipmentModel then
		return
	end
	local TypeFolder = GetOrCreateEquipmentFolder(Character, Type)
	if not TypeFolder then
		return
	end

	for _, Part in EquipmentModel:GetChildren() do
		local Replacement = Replacements[Part.Name]
		if Part.Name == "Parts" or (Replacement and Replacement ~= Part) then
			continue
		end

		local CharacterPart = Character:FindFirstChild(Part.Name)
		if not CharacterPart or not CharacterPart:IsA("BasePart")
			or not (Part:IsA("BasePart") or Part:IsA("Model")) or not Part.Archivable then
			continue
		end

		local PartClone = Part:Clone()
		ScaleEquipmentClone(PartClone, GetCharacterModelScale(Character))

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
		PartClone.Parent = TypeFolder
	end

	if EquipmentName == "Flag" then
		EquipmentController:ApplyFlag(Character)
	end
end

function EquipmentController:LoadEquipments(Character: Model, ChangedType: string?)
	local Models, Replacements = GetEquipmentLayout(Character)
	local Previous = CharacterReplacements[Character] or {}
	CharacterReplacements[Character] = Replacements

	-- Unload the previous replacements before the new ones update the body's transparency.
	local ReloadTypes: { string } = {}
	for _, Type in EquipmentTypes do
		if not ChangedType or Type == ChangedType or HasReplacementChange(Models[Type], Previous, Replacements) then
			table.insert(ReloadTypes, Type)
			self:UnloadEquipment(Character, Type)
		end
	end

	for _, Type in ReloadTypes do
		LoadEquipmentSlot(Character, Type, Models[Type], Replacements)
	end
end

function EquipmentController:LoadEquipment(Character: Model, Type: string)
	self:LoadEquipments(Character, Type)
end

function EquipmentController:BindCharacter(Character: Model)
	if CharacterConnections[Character] then
		return
	end

	local Connections = {}
	CharacterConnections[Character] = Connections

	local Assets = Character:WaitForChild("Assets", 5)
	if not Assets then
		CharacterConnections[Character] = nil
		return
	end

	if not Assets:FindFirstChild("Equipables") then
		local EquipablesFolder = Instance.new("Folder")
		EquipablesFolder.Name = "Equipables"
		EquipablesFolder.Parent = Assets
	end

	self:LoadEquipments(Character)

	for _, Type in EquipmentTypes do
		table.insert(Connections, Character:GetAttributeChangedSignal(Type):Connect(function()
			self:LoadEquipment(Character, Type)
		end))
	end

	table.insert(Connections, Character:GetAttributeChangedSignal("ModelScale"):Connect(function()
		self:LoadEquipments(Character)
	end))

	table.insert(Connections, Character:GetAttributeChangedSignal("FlagColor"):Connect(function()
		self:ApplyFlag(Character)
	end))

	table.insert(Connections, Character:GetAttributeChangedSignal("FlagImage"):Connect(function()
		self:ApplyFlag(Character)
	end))

	local function UpdateDisguise(Child: Instance)
		if Child.Name == Appearance.Name then
			self:LoadEquipments(Character)
		end
	end
	table.insert(Connections, Character.ChildAdded:Connect(UpdateDisguise))
	table.insert(Connections, Character.ChildRemoved:Connect(UpdateDisguise))

	table.insert(Connections, Character.Destroying:Connect(function()
		for _, Connection in Connections do
			Connection:Disconnect()
		end
		CharacterConnections[Character] = nil
		CharacterReplacements[Character] = nil
	end))
end

function EquipmentController.KnitStart()
	local Entity = workspace:WaitForChild("Entity")

	for _, Character in Entity:GetChildren() do
		if Character:IsA("Model") then
			task.spawn(function()
				EquipmentController:BindCharacter(Character)
			end)
		end
	end

	Entity.ChildAdded:Connect(function(Character)
		if Character:IsA("Model") then
			EquipmentController:BindCharacter(Character)
		end
	end)
end

return EquipmentController
