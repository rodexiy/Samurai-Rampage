local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

-- Reacts to the emotes players do. Whoever bows to a race that returns bows gets the same bow back.
local EmoteService = Knit.CreateService({
	Name = "EmoteService",
	Client = {
		-- A player did an emote of the emote wheel (EmoteController).
		Performed = Knit.CreateSignal(),
		-- The player has to bow back to someone.
		ReturnBow = Knit.CreateSignal(),
	},
})

local BOWS: { [string]: boolean } = { Bow = true, BowDeep = true }
local BOW_DISTANCE = 14
-- How directly the one bowing has to face the other (dot product).
local BOW_FACING = 0.6
local RETURN_COOLDOWN = 20
local BLOCKING_ATTRIBUTES = { "Died", "Downed", "Ragdoll", "InCombat" }

local LastReturns: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

local LayerService

local function IsFree(Character: Model): boolean
	for _, Attribute in BLOCKING_ATTRIBUTES do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	return Character:IsDescendantOf(workspace)
end

local function CanReturnBow(Player: Player, Character: Model): boolean
	return RaceTraits.Get(Character).ReturnsBow == true and IsFree(Character)
		and os.clock() - (LastReturns[Player] or -math.huge) >= RETURN_COOLDOWN
end

-- Studs from Character to Other when it is close and in front, or nil.
local function GetBowDistance(Character: Model, Other: Model): number?
	local Root, OtherRoot = Character.PrimaryPart, Other.PrimaryPart
	if not Root or not OtherRoot then
		return nil
	end

	local Offset = (OtherRoot.Position - Root.Position) * Vector3.new(1, 0, 1)
	local Look = Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if (OtherRoot.Position - Root.Position).Magnitude > BOW_DISTANCE or Offset.Magnitude < 0.01 or Look.Magnitude < 0.01 then
		return nil
	end

	return if Look.Unit:Dot(Offset.Unit) >= BOW_FACING then Offset.Magnitude else nil
end

local function FindBowedTo(Player: Player, Character: Model): Player?
	local Closest: Player? = nil
	local ClosestDistance = math.huge
	for _, Other in Players:GetPlayers() do
		local OtherCharacter = Other.Character
		if Other == Player or not OtherCharacter or not CanReturnBow(Other, OtherCharacter)
			or not LayerService:CanInteract(Character, OtherCharacter) then
			continue
		end

		local Distance = GetBowDistance(Character, OtherCharacter)
		if Distance and Distance < ClosestDistance then
			Closest, ClosestDistance = Other, Distance
		end
	end

	return Closest
end

function EmoteService:OnPerformed(Player: Player, Name: any)
	local Character = Player.Character
	if typeof(Name) ~= "string" or not BOWS[Name] or not Character or not IsFree(Character) then
		return
	end

	local Other = FindBowedTo(Player, Character)
	if Other then
		LastReturns[Other] = os.clock()
		self.Client.ReturnBow:Fire(Other, Name, Character)
	end
end

function EmoteService.KnitInit()
	LayerService = Knit.GetService("LayerService")
end

function EmoteService.KnitStart()
	EmoteService.Client.Performed:Connect(function(Player: Player, Name: any)
		EmoteService:OnPerformed(Player, Name)
	end)
end

return EmoteService
