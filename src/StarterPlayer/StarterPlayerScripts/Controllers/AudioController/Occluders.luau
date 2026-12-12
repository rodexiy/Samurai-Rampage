-- Every part blocks and reflects sound in the acoustic simulation by default. This lets sound
-- pass through parts that shouldn't: invisible ones (hitboxes, triggers, effects) and bodies
-- (players, NPCs, horses), which sounds play from inside. Only changes what this client hears.
local Occluders = {}

local BODY_FOLDERS = { "Entity", "Horses" }
local PARTS_PER_FRAME = 2000

local function IsBody(Part: BasePart): boolean
	for _, Name in BODY_FOLDERS do
		local Folder = workspace:FindFirstChild(Name)
		if Folder and Part:IsDescendantOf(Folder) then
			return true
		end
	end

	local Model = Part:FindFirstAncestorWhichIsA("Model")
	while Model do
		if Model:FindFirstChildWhichIsA("Humanoid") then
			return true
		end
		Model = Model:FindFirstAncestorWhichIsA("Model")
	end

	return false
end

local function Update(Part: BasePart)
	if Part.AudioCanCollide and (Part.Transparency >= 1 or IsBody(Part)) then
		Part.AudioCanCollide = false
	end
end

function Occluders.Start()
	workspace.DescendantAdded:Connect(function(Descendant: Instance)
		if Descendant:IsA("BasePart") then
			Update(Descendant)
		end
	end)

	-- Spread over frames: the map has many parts.
	task.spawn(function()
		for Index, Part in workspace:QueryDescendants("BasePart") do
			Update(Part :: BasePart)
			if Index % PARTS_PER_FRAME == 0 then
				task.wait()
			end
		end
	end)
end

return Occluders
