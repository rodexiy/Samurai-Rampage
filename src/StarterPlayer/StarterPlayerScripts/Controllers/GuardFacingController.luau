local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Raising the guard turns the player to the enemy whose turn it is to strike them, and the lock-on, when
-- it is on, goes to that enemy too. When to press is still up to the player. The server tags whoever is
-- striking.
local GuardFacingController = Knit.CreateController({ Name = "GuardFacingController" })

local Player = Players.LocalPlayer

local StrikingTag = "Striking"
local MaxDistance = 20

-- A quick tap still finishes the turn.
local LingerSeconds = 0.25

local Facing: Model? = nil
local WasBlocking = false
local LingerUntil = 0

local function IsStrikingMe(Enemy: Model): boolean
	return CollectionService:HasTag(Enemy, StrikingTag) and Enemy:GetAttribute("StrikeTarget") == Player.UserId
end

local function GetOffset(Root: BasePart, Enemy: Model): Vector3
	return (Enemy:GetPivot().Position - Root.Position) * Vector3.new(1, 0, 1)
end

-- The one that started first, as its blow lands first.
local function FindStriker(Root: BasePart): Model?
	local First: Model? = nil
	local FirstAt = math.huge
	for _, Enemy in CollectionService:GetTagged(StrikingTag) do
		if not Enemy:IsA("Model") or not Enemy:IsDescendantOf(workspace) or not IsStrikingMe(Enemy)
			or GetOffset(Root, Enemy).Magnitude > MaxDistance then
			continue
		end

		local StrikeAt = Enemy:GetAttribute("StrikeAt") or 0
		if StrikeAt < FirstAt then
			First, FirstAt = Enemy, StrikeAt
		end
	end
	return First
end

local function IsValid(Root: BasePart, Enemy: Model): boolean
	return Enemy:IsDescendantOf(workspace) and not Enemy:GetAttribute("Died") and not Enemy:GetAttribute("Downed")
		and GetOffset(Root, Enemy).Magnitude <= MaxDistance
end

-- Keeps the last striker while the guard stays up, so the player doesn't swing back between two strikes.
local function UpdateFacing(Character: Model, Root: BasePart)
	local Blocking = Character:GetAttribute("ClientBlocking") == true
	if Blocking and not WasBlocking then
		Facing = nil
	elseif WasBlocking and not Blocking then
		LingerUntil = os.clock() + LingerSeconds
	end
	WasBlocking = Blocking

	if Blocking then
		if not Facing or not IsStrikingMe(Facing) then
			Facing = FindStriker(Root) or Facing
		end
	elseif os.clock() >= LingerUntil or Character:GetAttribute("ClientAttacking")
		or Character:GetAttribute("ClientStrongAttack") then
		Facing = nil
	end

	if Facing and not IsValid(Root, Facing) then
		Facing = nil
	end
end

-- The enemy the guard is raised against, or nil. Whoever turns the character or the lock-on calls it on
-- every frame.
function GuardFacingController:GetTarget(Character: Model): Model?
	local Root = Character.PrimaryPart
	if not Root then
		return nil
	end

	UpdateFacing(Character, Root)
	return Facing
end

-- Where the character should face for its guard, flat on the ground, or nil when it is free to face
-- anywhere.
function GuardFacingController:GetDirection(Character: Model): Vector3?
	local Root = Character.PrimaryPart
	local Target = self:GetTarget(Character)
	local Offset = if Root and Target then GetOffset(Root, Target) else nil
	return if Offset and Offset.Magnitude > 0.1 then Offset.Unit else nil
end

return GuardFacingController
