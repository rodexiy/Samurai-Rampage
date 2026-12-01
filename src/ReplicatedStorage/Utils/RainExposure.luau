local RainExposure = {}

local SKY_HEIGHT = 1024
local IGNORED_FOLDERS = { "Entity", "NPCs", "FaceHeadFolder" }

function RainExposure.ConfigureFilter(Params: RaycastParams, Excluded: { Instance })
	for _, Name in IGNORED_FOLDERS do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Excluded, Folder)
		end
	end

	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = Excluded
	Params.RespectCanCollide = true
end

function RainExposure.FindSurface(Position: Vector3, Depth: number, Params: RaycastParams): RaycastResult?
	return workspace:Raycast(Position + Vector3.yAxis * SKY_HEIGHT, -Vector3.yAxis * (SKY_HEIGHT + Depth), Params)
end

return RainExposure
