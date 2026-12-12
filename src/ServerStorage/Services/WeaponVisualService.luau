local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local WeaponVisuals = require(ReplicatedStorage.Shared.Utils.WeaponVisuals)

local WeaponVisualService = Knit.CreateService({ Name = "WeaponVisualService", Client = {} })

local SourceIndex = "WeaponVisualSourceIndex"
local EmptyMesh = Instance.new("MeshPart")
local Rigs: { [Model]: Model } = {}

local function HasVisual(Part: BasePart): boolean
	if Part:IsA("MeshPart") and Part.MeshId ~= "" or Part.Transparency < 1 then
		return true
	end

	for _, Child in Part:GetChildren() do
		if WeaponVisuals.IsSurfaceDetail(Child) then
			return true
		end
	end
	return false
end

local function BuildRig(Template: Model): Model
	local Sources: { BasePart } = {}
	for _, Part: BasePart in Template:QueryDescendants("BasePart") do
		if Part.Archivable and HasVisual(Part) then
			table.insert(Sources, Part)
			Part:SetAttribute(SourceIndex, #Sources)
		end
	end

	-- Clone carries the indices even when parts share a name or have non-archivable siblings.
	local Rig = Template:Clone()
	for _, Source in Sources do
		Source:SetAttribute(SourceIndex, nil)
	end

	for _, Part: BasePart in Rig:QueryDescendants("BasePart") do
		local Index = Part:GetAttribute(SourceIndex)
		if typeof(Index) ~= "number" then
			continue
		end

		Part:SetAttribute(SourceIndex, nil)
		Part.Transparency = 1
		if Part:IsA("MeshPart") then
			local Size = Part.Size
			Part:ApplyMesh(EmptyMesh)
			Part.Size = Size
		end
		for _, Child in Part:GetChildren() do
			if WeaponVisuals.IsSurfaceDetail(Child) then
				Child:Destroy()
			end
		end

		local Source = Instance.new("ObjectValue")
		Source.Name = WeaponVisuals.SourceName
		Source.Value = Sources[Index]
		Source.Parent = Part
	end

	return Rig
end

function WeaponVisualService:CloneRig(Template: Model): Model
	local Rig = Rigs[Template]
	if not Rig then
		Rig = BuildRig(Template)
		Rigs[Template] = Rig
	end
	return Rig:Clone()
end

return WeaponVisualService
