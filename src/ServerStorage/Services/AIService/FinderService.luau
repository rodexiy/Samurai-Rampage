local Players = game:GetService("Players")
local Knit = require(game.ReplicatedStorage.Packages.Knit)

local FinderService = Knit.CreateService({
	Name = "FinderService",
	Client = {},
})

local LayerService

function FinderService:IsOnDot(from: Humanoid, humanoid: Humanoid, debug): boolean
	if not humanoid:IsDescendantOf(workspace) then
		return false
	end

	local npcToCharacter = (humanoid.RootPart.Position - from.RootPart.Position).Unit :: Vector3
	local npcLook = from.RootPart.CFrame.LookVector

	local dotProduct = npcToCharacter:Dot(npcLook)

	if debug then
		local hasDot = tostring(dotProduct):find(".")
		local isNegative = dotProduct < 0

		local sub = 1
		if isNegative then
			sub += 1
		end
		if hasDot then
			sub += 2
		end

		local dot = tostring(dotProduct)
		if hasDot then
			dot = dot:sub(1, dot:find(".") + sub)
		end
	end

	if dotProduct > 0.5 then
		return dotProduct
	else
		return false
	end
end

-- Layer gate shared by every Runner: a target the mob cannot perceive does not exist for it.
-- Runners call it before adopting an attacker and on every tick for the target they already have.
function FinderService:IsValidTarget(Character: Model, Target: Model?): boolean
	return Target ~= nil and LayerService:CanInteract(Character, Target)
end

-- Whether the mob may pick a fight with the entity: alive, unprotected, perceived, and its owner's when
-- the mob belongs to one player.
local function CanTarget(Character: Model, Entity: Model?): boolean
	local WisdomWorldOwnerId = Character:GetAttribute("WisdomWorldOwnerId")
	if not Entity or Entity == Character or Entity:GetAttribute("Died")
		or (Entity:GetAttribute("ForceField") and not WisdomWorldOwnerId)
		or not FinderService:IsValidTarget(Character, Entity) then
		return false
	end

	local OwnerId = WisdomWorldOwnerId or Character:GetAttribute("IntroOwnerUserId")
	if not OwnerId then
		return true
	end

	local Player = Players:GetPlayerFromCharacter(Entity)
	return Player ~= nil and Player.UserId == OwnerId
end

-- The players' characters the mob may fight within MaxDistance of it.
function FinderService:GetPlayerTargets(Character: Model, MaxDistance: number): { Model }
	local Targets: { Model } = {}
	local Position = Character:GetPivot().Position
	for _, Player in Players:GetPlayers() do
		local Entity = Player.Character
		if Entity and CanTarget(Character, Entity) and (Entity:GetPivot().Position - Position).Magnitude <= MaxDistance then
			table.insert(Targets, Entity)
		end
	end
	return Targets
end

function FinderService:GetClosestTarget(
	Character: Model,
	MaxDistance: number?,
	OtherAIs: boolean?,
	DetectionCFrame: CFrame?
)
	local MaxDistance = MaxDistance or math.huge
	local DetectionCFrame = DetectionCFrame or Character:GetPivot()
	local Target
	local ClosestDistance

	local function CheckCandidate(Entity: Model)
		if not CanTarget(Character, Entity) then
			return
		end

		local Distance = (Entity:GetPivot().Position - DetectionCFrame.Position).Magnitude
		if Distance > MaxDistance then
			return
		end

		if ClosestDistance == nil or Distance < ClosestDistance then
			ClosestDistance = Distance
			Target = Entity
		end
	end

	for _, Player in Players:GetPlayers() do
		CheckCandidate(Player.Character)
	end

	if OtherAIs then
		for _, Entity in workspace.Entity:GetChildren() do
			if Entity:GetAttribute("IsAI") then
				CheckCandidate(Entity)
			end
		end
	end

	return Target, ClosestDistance
end

function FinderService.KnitInit()
	LayerService = Knit.GetService("LayerService")
end

function FinderService.KnitStart() end

return FinderService
