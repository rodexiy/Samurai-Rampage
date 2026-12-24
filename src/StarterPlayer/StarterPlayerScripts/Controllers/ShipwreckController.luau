local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local ShipwreckController = Knit.CreateController({ Name = "ShipwreckController" })
local Player = Players.LocalPlayer

type Debris = { Target: Instance, Parent: Instance, Prompt: ProximityPrompt, Marker: BillboardGui? }
type State = { Active: boolean, Cleaned: { [string]: boolean } }

function ShipwreckController.KnitStart()
	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	local Template = Quests and Quests:FindFirstChild("Shipwreck")
	if not Template or not Template:IsA("Folder") then
		return
	end

	local Shipwreck = Template:Clone()
	for _, Instance in Shipwreck:QueryDescendants("BasePart") do
		local Part = Instance :: BasePart
		Part.Anchored = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
	end

	local QuestService = Knit.GetService("QuestService")
	local QuestTargets = Knit.GetController("QuestTargetController")
	local DebrisById: { [string]: Debris } = {}
	for _, Container in { Shipwreck, Shipwreck:FindFirstChild("Folder") } do
		for _, Target in Container:GetChildren() do
			local Prompt = Target:FindFirstChild("ShipwreckCleanupPrompt", true) :: ProximityPrompt?
			local Id = Prompt and Prompt:GetAttribute("ShipwreckDebrisId")
			if Prompt and typeof(Id) == "string" then
				DebrisById[Id] = { Target = Target, Parent = Container, Prompt = Prompt }
				Prompt.Triggered:Connect(function(Who: Player)
					if Who == Player and Prompt.Enabled then
						QuestService.CleanShipwreckDebris:Fire(Id)
					end
				end)
			end
		end
	end

	local Received = false
	local function Apply(State: State?)
		for Id, Debris in DebrisById do
			local Cleaned = State ~= nil and State.Cleaned[Id] == true
			local Available = State ~= nil and State.Active and not Cleaned
			Debris.Target.Parent = if Cleaned then nil else Debris.Parent
			Debris.Prompt.Enabled = Available

			if Available and not Debris.Marker then
				Debris.Marker = QuestTargets:CreateTarget("DONTSHOW_ShipwreckCleanup_" .. Id, Debris.Prompt.Parent, {
					WorldIconOnly = true,
					WorldStudsOffset = Vector3.yAxis * 3,
				})
			elseif not Available and Debris.Marker then
				QuestTargets:RemoveTarget(Debris.Marker.Name)
				Debris.Marker = nil
			end
		end
	end

	QuestService.ShipwreckChanged:Connect(function(State: State?)
		Received = true
		Apply(State)
	end)
	local Initial: State? = QuestService:GetShipwreckState()
	if not Received then
		Apply(Initial)
	end
	Shipwreck.Parent = workspace
end

return ShipwreckController
