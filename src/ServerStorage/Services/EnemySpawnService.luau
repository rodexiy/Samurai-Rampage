local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local EnemySpawnService = Knit.CreateService({ Name = "EnemySpawnService", Client = {} })
local AIService
local RespawnSeconds = 30

local function SpawnUndead(Point: BasePart, Folder: Folder)
	if not Point:IsDescendantOf(Folder) or not Folder:IsDescendantOf(ReplicatedStorage) then
		return
	end

	local _, Yaw = Point.CFrame:ToOrientation()
	local Frame = CFrame.new(Point.Position) * CFrame.Angles(0, Yaw, 0)
	local Enemy = AIService:SpawnEnemy("Undead", Frame)
	if not Enemy then
		warn(`Could not spawn an Undead at {Point:GetFullName()}`)
		return
	end

	Enemy.Destroying:Once(function()
		task.delay(RespawnSeconds, SpawnUndead, Point, Folder)
	end)
end

function EnemySpawnService.KnitInit()
	AIService = Knit.GetService("AIService")
end

function EnemySpawnService.KnitStart()
	local EnemySpawns = ReplicatedStorage:FindFirstChild("EnemySpawns")
	local UndeadSpawns = EnemySpawns and EnemySpawns:FindFirstChild("Undead")
	if not UndeadSpawns or not UndeadSpawns:IsA("Folder") then
		return
	end

	for _, Point in UndeadSpawns:QueryDescendants("BasePart") do
		SpawnUndead(Point :: BasePart, UndeadSpawns)
	end
end

return EnemySpawnService
