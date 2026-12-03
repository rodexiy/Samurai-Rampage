local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WaveFunction = { OceanPivotY = 0 }

local TAU = 2 * math.pi
local DEFAULT_GRAVITY_SCALE = 1

-- 0 = flat water, 1 = full wave height.
local WAVE_HEIGHT_SCALE = 0.65

local gravityScale = workspace:GetAttribute("Gravity") or DEFAULT_GRAVITY_SCALE

workspace:GetAttributeChangedSignal("Gravity"):Connect(function()
	gravityScale = workspace:GetAttribute("Gravity") or DEFAULT_GRAVITY_SCALE
end)

type Wave = {
	K: number,
	Speed: number,
	Amplitude: number,
	DirectionX: number,
	DirectionZ: number,
}

local function createWave(wavelength: number, steepness: number, wind: Vector2): Wave
	local k = TAU / wavelength
	local direction = wind.Unit

	return {
		K = k,
		Speed = math.sqrt(9.8 / k),
		Amplitude = steepness / k,
		DirectionX = direction.X,
		DirectionZ = direction.Y,
	}
end

-- These values are built once. The old implementation rebuilt this table and
-- normalized every direction for every bone on every frame.
local WAVES = table.freeze({
	createWave(200, 0.10, Vector2.new(1, 1)),
	createWave(200, 0.10, Vector2.new(-1, 1)),
	createWave(150, 0.08, Vector2.new(0.5, 1)),
	createWave(160, 0.10, Vector2.new(-0.5, -1)),
	createWave(120, 0.09, Vector2.new(1, 0)),
	createWave(170, 0.11, Vector2.new(0, -1)),
	createWave(170, 0.07, Vector2.new(1, -0.5)),
	createWave(140, 0.12, Vector2.new(-1, -0.5)),
})

local function trackWaveZones(container: Instance): { BasePart }
	local areas: { BasePart } = {}
	local activeFolder: Instance?
	local addedConnection: RBXScriptConnection?
	local removedConnection: RBXScriptConnection?

	local function addArea(child: Instance)
		if child:IsA("BasePart") then
			table.insert(areas, child)
		end
	end

	local function removeArea(child: Instance)
		if child:IsA("BasePart") then
			local index = table.find(areas, child)
			if index then
				table.remove(areas, index)
			end
		end
	end

	local function bind(waveZones: Instance?)
		if addedConnection and removedConnection then
			addedConnection:Disconnect()
			removedConnection:Disconnect()
		end

		activeFolder = waveZones
		table.clear(areas)
		if not waveZones then
			return
		end

		for _, child in waveZones:GetChildren() do
			addArea(child)
		end
		addedConnection = waveZones.ChildAdded:Connect(addArea)
		removedConnection = waveZones.ChildRemoved:Connect(removeArea)
	end

	container.ChildAdded:Connect(function(child: Instance)
		if child.Name == "WaveZones" then
			bind(child)
		end
	end)
	container.ChildRemoved:Connect(function(child: Instance)
		if child == activeFolder then
			bind(container:FindFirstChild("WaveZones"))
		end
	end)
	bind(container:FindFirstChild("WaveZones"))

	return areas
end

local workspaceAreas = trackWaveZones(workspace)
local replicatedAreas = trackWaveZones(ReplicatedStorage)

local function getAreaIntensity(position: Vector3, areas: { BasePart }): number?
	for _, area in areas do
		local radius = area:GetAttribute("Radius")
		if typeof(radius) ~= "number" or radius <= 0 then
			continue
		end

		local offset = position - area.Position
		local distanceSquared = offset:Dot(offset)
		if distanceSquared <= radius * radius then
			local intensity = area:GetAttribute("Intensity")
			if typeof(intensity) ~= "number" then
				continue
			end

			local innerRadius = area:GetAttribute("InnerRadius")
			local inner = if typeof(innerRadius) == "number" and innerRadius > 0 and innerRadius < radius then innerRadius else 0
			local alpha = (radius - math.max(math.sqrt(distanceSquared), inner)) / (radius - inner)
			return 1 + (intensity - 1) * alpha
		end
	end

	return nil
end

local function getIntensity(position: Vector3): number
	return getAreaIntensity(position, workspaceAreas) or getAreaIntensity(position, replicatedAreas) or 1
end

function WaveFunction:GetDisplacement(position: Vector3, serverTime: number): Vector3
	local intensity = getIntensity(position)
	local x = 0
	local y = 0
	local z = 0

	for _, wave in WAVES do
		local phase = wave.K
			* (wave.DirectionX * position.X + wave.DirectionZ * position.Z - wave.Speed * serverTime * gravityScale)
		local horizontal = wave.Amplitude * intensity * math.cos(phase)

		x += wave.DirectionX * horizontal
		y += wave.Amplitude * intensity * math.sin(phase) * WAVE_HEIGHT_SCALE
		z += wave.DirectionZ * horizontal
	end

	return Vector3.new(x, y, z)
end

-- Cache spatial phases once. Optional indices update only selected bones; an offset
-- moves the sample grid without rebuilding the cache when the ocean recenters.
function WaveFunction:CreateDisplacementSampler(positions: { Vector3 }): (number, { number }?, Vector3?) -> { Vector3 }
	local samplePositions = table.clone(positions)
	local spatialSines: { { number } } = {}
	local spatialCosines: { { number } } = {}
	local timeSines: { number } = table.create(#WAVES, 0)
	local timeCosines: { number } = table.create(#WAVES, 0)
	local displacements: { Vector3 } = table.create(#samplePositions, Vector3.zero)

	for index, position in samplePositions do
		local sines: { number } = {}
		local cosines: { number } = {}

		for waveIndex, wave in WAVES do
			local phase = wave.K * (wave.DirectionX * position.X + wave.DirectionZ * position.Z)
			sines[waveIndex] = math.sin(phase)
			cosines[waveIndex] = math.cos(phase)
		end

		spatialSines[index] = sines
		spatialCosines[index] = cosines
	end

	-- The returned array is reused. Callers should consume it before sampling again.
	return function(serverTime: number, indices: { number }?, offset: Vector3?): { Vector3 }
		local translation = offset or Vector3.zero
		for waveIndex, wave in WAVES do
			local phase = wave.K * (wave.Speed * serverTime * gravityScale
				- wave.DirectionX * translation.X - wave.DirectionZ * translation.Z)
			timeSines[waveIndex] = math.sin(phase)
			timeCosines[waveIndex] = math.cos(phase)
		end

		for selectedIndex = 1, if indices then #indices else #samplePositions do
			local index = if indices then indices[selectedIndex] else selectedIndex
			local position = samplePositions[index] + translation
			local sines = spatialSines[index]
			local cosines = spatialCosines[index]
			local x, y, z = 0, 0, 0

			for waveIndex, wave in WAVES do
				local sine = sines[waveIndex] * timeCosines[waveIndex] - cosines[waveIndex] * timeSines[waveIndex]
				local cosine = cosines[waveIndex] * timeCosines[waveIndex] + sines[waveIndex] * timeSines[waveIndex]
				local horizontal = wave.Amplitude * cosine

				x += wave.DirectionX * horizontal
				y += wave.Amplitude * sine
				z += wave.DirectionZ * horizontal
			end

			displacements[index] = Vector3.new(x, y * WAVE_HEIGHT_SCALE, z) * getIntensity(position)
		end

		return displacements
	end
end

function WaveFunction:GetGerstner(position: Vector3, serverTime: number): CFrame
	return CFrame.new(self:GetDisplacement(position, serverTime))
end

-- Preserve the existing API for any callers outside this repository.
WaveFunction.getgerstner = WaveFunction.GetGerstner

return WaveFunction
