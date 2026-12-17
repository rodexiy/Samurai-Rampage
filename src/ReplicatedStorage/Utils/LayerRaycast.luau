local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

-- Casts that go through entities of another Layer instead of stopping on them. Shared by server and
-- client: the caller supplies the rule (LayerService on the server, LayerUtil on the client).
local LayerRaycast = {}

export type CanHit = (Target: Instance) -> boolean
export type Cast = (Params: RaycastParams) -> RaycastResult?

-- Entities of other Layers stacked on a single line; past this the cast counts as a miss.
local MAX_PASSES = 8

-- Runs an Exclude-filtered cast again, without the entity behind each hit that CanHit rejects, until
-- it reaches something valid or nothing at all. The filter of Params is restored before returning.
function LayerRaycast.Resolve(Params: RaycastParams, CanHit: CanHit, Cast: Cast): RaycastResult?
	local Result = Cast(Params)
	if not Result or CanHit(Result.Instance) then
		return Result
	end

	local OriginalFilter = Params.FilterDescendantsInstances
	local Excluded = table.clone(OriginalFilter)
	local Blocker: RaycastResult = Result
	local Found: RaycastResult? = nil
	for _ = 1, MAX_PASSES do
		-- Linked instances (faces, detached props) live outside the entity that owns them.
		table.insert(Excluded, Blocker.Instance)
		table.insert(Excluded, LayerUtil.FindEntity(Blocker.Instance) or Blocker.Instance)
		Params.FilterDescendantsInstances = Excluded

		local Next = Cast(Params)
		if not Next or CanHit(Next.Instance) then
			Found = Next
			break
		end
		Blocker = Next
	end

	Params.FilterDescendantsInstances = OriginalFilter
	return Found
end

function LayerRaycast.Raycast(Origin: Vector3, Direction: Vector3, Params: RaycastParams, CanHit: CanHit): RaycastResult?
	return LayerRaycast.Resolve(Params, CanHit, function(Current: RaycastParams): RaycastResult?
		return workspace:Raycast(Origin, Direction, Current)
	end)
end

function LayerRaycast.Blockcast(
	Frame: CFrame,
	Size: Vector3,
	Direction: Vector3,
	Params: RaycastParams,
	CanHit: CanHit
): RaycastResult?
	return LayerRaycast.Resolve(Params, CanHit, function(Current: RaycastParams): RaycastResult?
		return workspace:Blockcast(Frame, Size, Direction, Current)
	end)
end

return LayerRaycast
