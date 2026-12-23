local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local TeleportCharacter = require(ReplicatedStorage.Shared.Utils.TeleportCharacter)

local function Normalize(Name: string): string
	return (Name:lower():gsub("[%s%-_]", ""))
end

local function FindNpc(Player: Player, Origin: Vector3, Query: string): Model?
	local LayerService = Knit.GetService("LayerService")
	local NpcChatterService = Knit.GetService("NpcChatterService")
	local Candidates = CollectionService:GetTagged("Npc")
	for _, Entity in CollectionService:GetTagged("Entity") do
		if Entity:GetAttribute("WanderingNpc") then
			table.insert(Candidates, Entity)
		end
	end

	local Closest: Model? = nil
	local BestDistance = math.huge
	local ExactMatch = false
	for _, NPC in Candidates do
		if not NPC:IsA("Model") or not NPC:IsDescendantOf(workspace) or not LayerService:CanSee(Player, NPC) then
			continue
		end

		local Humanoid = NPC:FindFirstChildWhichIsA("Humanoid")
		if not Humanoid or Humanoid.Health <= 0 or NPC:GetAttribute("Died") then
			continue
		end

		local Prompt = NPC:FindFirstChildWhichIsA("ProximityPrompt", true)
		local Names = {
			NPC.Name,
			NPC:GetAttribute("DisplayName"),
			Humanoid.DisplayName,
			Prompt and Prompt.ObjectText,
			NpcChatterService:GetName(NPC),
		}
		local Distance = (Origin - NPC:GetPivot().Position).Magnitude
		for _, Name in Names do
			local Key = Normalize(Name)
			local Exact = Key == Query
			if not Key:find(Query, 1, true) or (ExactMatch and not Exact) then
				continue
			end

			if Exact ~= ExactMatch or Distance < BestDistance then
				Closest = NPC
				BestDistance = Distance
				ExactMatch = Exact
			end
		end
	end
	return Closest
end

return function(Context: { Executor: Player }, Name: string): string
	local Player = Context.Executor
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	if not Character or not Root or not Humanoid or Humanoid.Health <= 0 then
		return "Your character is not ready."
	end

	local Query = Normalize(Name)
	local NPC = if Query ~= "" then FindNpc(Player, Root.Position, Query) else nil
	if not NPC then
		return string.format("No NPC matching %q in your layer.", Name)
	end

	local CharacterService = Knit.GetService("CharacterService")
	local Frame = NPC:GetPivot()
	local Forward = Frame.LookVector * Vector3.new(1, 0, 1)
	Forward = if Forward.Magnitude > 0.001 then Forward.Unit else -Vector3.zAxis
	local Front = Frame.Position + Forward * 5
	local Destination = CharacterService:GetGroundedCFrame(Character, CFrame.lookAlong(Front, -Forward), { NPC }, {
		Origin = Front + Vector3.yAxis * 2,
		Distance = 12,
	})

	TeleportCharacter(Character, Destination)
	return string.format("Teleported to %s.", NPC:GetAttribute("DisplayName") or NPC.Name)
end
