local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local EquipmentController = Knit.CreateController({
	Name = "EquipmentController",
})

local Items = require(ReplicatedStorage.Shared.Index.Items)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local OutfitConfig = require(ReplicatedStorage.Shared.OutfitConfig)
local Equipables = ReplicatedStorage.Assets.Equipables

local RaceController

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

local CharacterConnections: { [Model]: { RBXScriptConnection } } = {}
local CharacterReplacements: { [Model]: PartReplacements } = {}
local EquipmentModels: { [string]: Instance } = {}
local HiddenBodyTransparency: { [Instance]: number } = setmetatable({}, { __mode = "k" })
local HiddenHairTransparency: { [Model]: { [BasePart]: number } } = {}
-- What a character is trying on in each slot, shown instead of what it has equipped.
local Previews: { [Model]: { [string]: string } } = {}

local function GetEquipmentModel(EquipmentName: string): Instance?
	local Model = EquipmentModels[EquipmentName]
	if not Model or not Model:IsDescendantOf(Equipables) then
		Model = Equipables:FindFirstChild(EquipmentName, true)
		EquipmentModels[EquipmentName] = Model
	end
	return Model
end

local function GetEquipmentName(Character: Model, Type: string): string?
	local Preview = Previews[Character]
	local EquipmentName = Preview and Preview[Type] or Appearance.GetAttribute(Character, Type)
	return if typeof(EquipmentName) == "string" then EquipmentName else nil
end

local function GetEquipmentLayout(Character: Model): ({ [string]: Instance }, PartReplacements)
	local Models: { [string]: Instance } = {}
	local Replacements: PartReplacements = {}
	for _, Type in EquipmentTypes do
		local EquipmentName = GetEquipmentName(Character, Type)
		local EquipmentModel = if EquipmentName then GetEquipmentModel(EquipmentName) else nil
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

local function GetEquipmentFolder(Character: Model, Type: string, Create: boolean?): Folder?
	local Assets = Character:FindFirstChild("Assets")
	if not Assets then
		return nil
	end

	local EquipablesFolder = Assets:FindFirstChild("Equipables") :: Folder?
	if not EquipablesFolder and Create then
		EquipablesFolder = Instance.new("Folder")
		EquipablesFolder.Name = "Equipables"
		EquipablesFolder.Parent = Assets
	end
	if not EquipablesFolder then
		return nil
	end

	local TypeFolder = EquipablesFolder:FindFirstChild(Type) :: Folder?
	if not TypeFolder and Create then
		TypeFolder = Instance.new("Folder")
		TypeFolder.Name = Type
		TypeFolder.Parent = EquipablesFolder
	end

	return TypeFolder
end

local function HideHair(Character: Model)
	local Original: { [BasePart]: number } = {}
	for _, Hair in Character:GetChildren() do
		if Hair.Name ~= "Hair" then
			continue
		end

		for _, Part: BasePart in Hair:QueryDescendants("BasePart") do
			Original[Part] = Part.Transparency
			Part.Transparency = 1
		end
	end
	HiddenHairTransparency[Character] = Original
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
	if Type == "Head" and HiddenHairTransparency[Character] then
		for Part, Transparency in HiddenHairTransparency[Character] do
			Part.Transparency = Transparency
		end
		HiddenHairTransparency[Character] = nil
	end

	local TypeFolder = GetEquipmentFolder(Character, Type)
	if not TypeFolder then
		return
	end

	local Assets = Character:FindFirstChild("Assets")
	local Race = Assets and Assets:FindFirstChild("Race")
	for _, Model in TypeFolder:GetChildren() do
		local Transparency = HiddenBodyTransparency[Model]
		if Transparency ~= nil then
			HiddenBodyTransparency[Model] = nil
			local CharacterPart = Character:FindFirstChild(Model.Name)
			if CharacterPart and CharacterPart:IsA("BasePart") then
				CharacterPart.Transparency = if Appearance.HidesBodyPart(Race, Model.Name) then 1 else Transparency
			end
		end

		for _, Asset in Model:GetDescendants() do
			Asset:RemoveTag("SmartBone")
		end
	end

	TypeFolder:Destroy()
end

function EquipmentController:ApplyFlag(Character: Model)
	if Appearance.GetAttribute(Character, "Back") ~= "Flag" then
		return
	end

	local TypeFolder = GetEquipmentFolder(Character, "Back")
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
	local EquipmentName = GetEquipmentName(Character, Type)
	if not EquipmentName then
		return
	end

	local ItemData = Items[EquipmentName]
	local HeadReplacement = Replacements.Head
	if ItemData and ItemData.HideHair and Type == "Head" and (not HeadReplacement or HeadReplacement.Parent == EquipmentModel) then
		HideHair(Character)
	end

	if not EquipmentModel then
		return
	end
	local TypeFolder = GetEquipmentFolder(Character, Type, true)
	if not TypeFolder then
		return
	end
	local Assets = Character:FindFirstChild("Assets")
	local Race = Assets and Assets:FindFirstChild("Race")

	-- Villagers carry a seed that dyes their clothes, so each one can be told apart.
	local OutfitSeed = Character:GetAttribute(OutfitConfig.SeedAttribute)
	local DyeMap = if typeof(OutfitSeed) == "number" then OutfitConfig.GetDyeMap(EquipmentModel, OutfitSeed, Type) else nil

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
		if DyeMap then
			OutfitConfig.Dye(PartClone, DyeMap)
		end

		if PartClone:IsA("BasePart") then
			PartClone.CanCollide = false
			PartClone.CanQuery = false
			PartClone.CanTouch = false
			PartClone.Anchored = false
			PartClone.Massless = true
		end
		for _, Descendant: BasePart in PartClone:QueryDescendants("BasePart") do
			Descendant.CanCollide = false
			Descendant.CanQuery = false
			Descendant.CanTouch = false
			Descendant.Anchored = false
			Descendant.Massless = true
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
			HiddenBodyTransparency[PartClone] = if Appearance.HidesBodyPart(Race, Part.Name) then 0 else CharacterPart.Transparency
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
	if not CharacterConnections[Character] then
		return
	end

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

	RaceController:UpdateCoveredParts(Character)
end

function EquipmentController:LoadEquipment(Character: Model, Type: string)
	self:LoadEquipments(Character, Type)
end

-- Shows the character wearing EquipmentName, only on this client, until it is called without a name.
function EquipmentController:SetPreview(Character: Model, Type: string, EquipmentName: string?)
	local Preview = Previews[Character] or {}
	if Preview[Type] == EquipmentName then
		return
	end

	Preview[Type] = EquipmentName
	Previews[Character] = if next(Preview) then Preview else nil
	self:LoadEquipment(Character, Type)
end

function EquipmentController:BindCharacter(Character: Model)
	if CharacterConnections[Character] then
		return
	end

	local Connections = {}
	CharacterConnections[Character] = Connections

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

	local ReloadQueued = false
	local function UpdateAppearance(Child: Instance)
		if ReloadQueued or not (Child:IsA("BasePart") or Child.Name == "Assets"
			or Child.Name == Appearance.Name or Child.Name == "Hair") then
			return
		end

		ReloadQueued = true
		task.defer(function()
			ReloadQueued = false
			if CharacterConnections[Character] == Connections then
				self:LoadEquipments(Character)
			end
		end)
	end
	table.insert(Connections, Character.ChildAdded:Connect(UpdateAppearance))
	table.insert(Connections, Character.ChildRemoved:Connect(UpdateAppearance))

	self:LoadEquipments(Character)
end

function EquipmentController:UnbindCharacter(Character: Model)
	local Connections = CharacterConnections[Character]
	if not Connections then
		return
	end

	CharacterConnections[Character] = nil
	CharacterReplacements[Character] = nil
	Previews[Character] = nil
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	for _, Type in EquipmentTypes do
		self:UnloadEquipment(Character, Type)
	end

	RaceController:UpdateCoveredParts(Character)
end

function EquipmentController.KnitInit()
	RaceController = Knit.GetController("RaceController")
end

return EquipmentController
