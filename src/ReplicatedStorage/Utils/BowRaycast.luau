local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HorseConfig = require(ReplicatedStorage.Shared.HorseConfig)
local AnimalConfig = require(ReplicatedStorage.Shared.AnimalConfig)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

local BowRaycast = {}

-- Layer rule of a projectile or aim ray. The server builds it from the Layer the shot was launched
-- from; the client uses what the local player can see.
export type CanHit = (Target: Instance) -> boolean

-- Clients give the meshes of a horse a Humanoid only to draw them (HorseAnimationController).
local function IsCharacter(Object: Instance): boolean
	if not Object:IsA("Model") or not Object:FindFirstChildWhichIsA("Humanoid") then
		return false
	end

	local Parent = Object.Parent
	return not Parent or not Parent:HasTag(HorseConfig.Tag)
end

function BowRaycast.GetCharacter(Part: Instance): Model?
	local Current: Instance? = Part
	while Current and Current ~= workspace do
		if IsCharacter(Current) then
			return Current
		end
		Current = Current.Parent
	end

	return nil
end

function BowRaycast.GetExclusions(Character: Model?): { Instance }
	local Excluded: { Instance } = {}
	if Character then
		table.insert(Excluded, Character)

		local Player = Players:GetPlayerFromCharacter(Character)
		if Player and Character:GetAttribute("InHorse") == true then
			for _, Horse in CollectionService:GetTagged(HorseConfig.Tag) do
				if Horse:GetAttribute("RiderUserId") == Player.UserId or Horse:GetAttribute("PassengerUserId") == Player.UserId then
					table.insert(Excluded, Horse)
					break
				end
			end
		end
	end

	local Effects = workspace:FindFirstChild("VFX")
	if Effects then
		table.insert(Excluded, Effects)
	end

	return Excluded
end

function BowRaycast.ShouldIgnore(Part: Instance): boolean
	if not Part:IsA("BasePart") or Part:IsA("Terrain") or Part.CanCollide or Part:HasTag(AnimalConfig.RootTag) then
		return false
	end

	local Ancestor = Part.Parent
	while Ancestor and Ancestor ~= workspace do
		if IsCharacter(Ancestor) then
			return false
		end
		Ancestor = Ancestor.Parent
	end

	return true
end

function BowRaycast.CanPierce(Cast: any, Result: RaycastResult, _Velocity: Vector3): boolean
	local Data = Cast.UserData
	-- Entities of another Layer do not exist for this projectile: it flies through them.
	if Data and Data.CanHit and not Data.CanHit(Result.Instance) then
		return true
	end

	if Data and Data.Harmless and Result.Instance:HasTag(AnimalConfig.RootTag) then
		return true
	end

	if Data and (Data.Harmless or Data.ProtectedCharacters) then
		local Character = BowRaycast.GetCharacter(Result.Instance)
		if Character then
			local Player = Players:GetPlayerFromCharacter(Character)
			if Data.Harmless or (Data.ProtectedCharacters and table.find(Data.ProtectedCharacters, Character))
				or (Player and Data.ProtectedPlayers and table.find(Data.ProtectedPlayers, Player)) then
				return true
			end
		end
	end
	return BowRaycast.ShouldIgnore(Result.Instance)
end

-- CanHit defaults to what the local player can see, which is everything on the server.
function BowRaycast.Aim(Origin: Vector3, Direction: Vector3, Params: RaycastParams, CanHit: CanHit?): RaycastResult?
	local Visible: CanHit = CanHit or LayerUtil.CanLocalPlayerSee
	local function ShouldSkip(Part: Instance): boolean
		return BowRaycast.ShouldIgnore(Part) or not Visible(Part)
	end

	local Hit = workspace:Raycast(Origin, Direction, Params)
	if not Hit or not ShouldSkip(Hit.Instance) then
		return Hit
	end

	-- Temporarily extend the aim ray's exclusions without retaining plants between frames.
	local OriginalFilter = Params.FilterDescendantsInstances
	local Excluded = table.clone(OriginalFilter)
	repeat
		table.insert(Excluded, Hit.Instance)
		if not Visible(Hit.Instance) then
			-- Drop the whole entity at once instead of one body part per cast.
			table.insert(Excluded, LayerUtil.FindEntity(Hit.Instance) or Hit.Instance)
		end

		Params.FilterDescendantsInstances = Excluded
		Hit = workspace:Raycast(Origin, Direction, Params)
	until not Hit or not ShouldSkip(Hit.Instance)

	Params.FilterDescendantsInstances = OriginalFilter
	return Hit
end

return BowRaycast
