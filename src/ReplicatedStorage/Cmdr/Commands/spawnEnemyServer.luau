local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local MAX_AMOUNT = 20
local PER_ROW = 5
local SPACING = 4
local DISTANCE = 6

-- Lays the enemies out in rows in front of the player, all facing them.
local function GetSpawnLocation(Origin: CFrame, Index: number, Amount: number): CFrame
	local Row = (Index - 1) // PER_ROW
	local Column = (Index - 1) % PER_ROW
	local RowCount = math.min(PER_ROW, Amount - Row * PER_ROW)
	local X = (Column - (RowCount - 1) / 2) * SPACING

	return Origin * CFrame.new(X, 0, -DISTANCE - Row * SPACING) * CFrame.Angles(0, math.pi, 0)
end

return function(Context: { Executor: Player }, EnemyName: string, Amount: number?): string
	local Character = Context.Executor.Character
	local RootPart = Character and Character.PrimaryPart
	if not RootPart then
		return "Your character must be spawned first."
	end

	local AIService = Knit.GetService("AIService")
	local Count = math.clamp(Amount or 1, 1, MAX_AMOUNT)
	local Look = RootPart.CFrame.LookVector * Vector3.new(1, 0, 1)
	local Origin = CFrame.lookAt(RootPart.Position, RootPart.Position + Look)

	local Spawned = 0
	for Index = 1, Count do
		if AIService:SpawnEnemy(EnemyName, GetSpawnLocation(Origin, Index, Count)) then
			Spawned += 1
		end
	end

	if Spawned == 0 then
		return `Could not spawn {EnemyName}.`
	end

	return `Spawned {Spawned}x {EnemyName}.`
end
