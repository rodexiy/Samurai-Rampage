-- Directions as people say them: "north", "south-west"... North is -Z.
local Compass = {}

local Directions = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

-- Which way To lies, seen from From.
function Compass.GetDirection(From: Vector3, To: Vector3): string
	local Offset = To - From
	local Angle = math.deg(math.atan2(Offset.X, -Offset.Z)) % 360
	return Directions[math.floor((Angle + 22.5) / 45) % 8 + 1]
end

return Compass
