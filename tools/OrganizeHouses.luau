local root = assert(workspace:FindFirstChild("Houses"), "workspace.Houses não encontrada")

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local houses = {}
local counts = {}
local used = {}
for _, obj in root:GetChildren() do
	if obj:IsA("Model") then
		table.insert(houses, obj)
		counts[obj.Name] = (counts[obj.Name] or 0) + 1
	else
		used[obj.Name] = true
	end
end

-- Numera casas de mesmo nome pela posição no mapa.
table.sort(houses, function(a: Model, b: Model): boolean
	if a.Name ~= b.Name then return a.Name < b.Name end
	local p, q = a:GetPivot().Position, b:GetPivot().Position
	if p.X ~= q.X then return p.X < q.X end
	if p.Z ~= q.Z then return p.Z < q.Z end
	return p.Y < q.Y
end)

local nextIndex = {}
local function getName(name: string): string
	if name ~= "Model" and counts[name] == 1 and not used[name] then
		return name
	end

	local base = if name == "Model" then "House" else name
	local index = nextIndex[base] or 1
	local candidate
	repeat
		candidate = string.format("%s_%02d", base, index)
		index += 1
	until not used[candidate] and not counts[candidate]
	nextIndex[base] = index
	return candidate
end

local function isInteractable(obj: Instance): boolean
	return obj:IsA("Model") and (obj:HasTag("Door") or obj:HasTag("Windows"))
end

for _, house in houses do
	local name = getName(house.Name)
	used[name] = true
	local group = folder(root, name)
	local unions = folder(group, "Unions")
	local interactable: Folder? = nil

	-- Seleciona os modelos inteiros antes de alterar a hierarquia.
	local models = {}
	for _, obj in house:QueryDescendants("Model") do
		if not isInteractable(obj) then continue end
		local parent = obj.Parent
		while parent and parent ~= house and not isInteractable(parent) do
			parent = parent.Parent
		end
		if parent == house then
			table.insert(models, obj)
		end
	end

	for _, obj in models do
		interactable = interactable or folder(group, "Interactable")
		obj.Parent = interactable
	end

	for _, obj in house:QueryDescendants("UnionOperation") do
		obj.Parent = unions
	end

	local interior = house:FindFirstChild("Interior")
	if interior and interior:IsA("Folder") then
		interior.Parent = group
	else
		folder(group, "Interior")
	end

	house.Name = "House"
	house.Parent = group
end

print(string.format("%d casas organizadas.", #houses))
