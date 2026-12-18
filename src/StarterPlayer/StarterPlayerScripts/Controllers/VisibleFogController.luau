local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local VisibleFogController = Knit.CreateController({ Name = "VisibleFogController" })

type Cloud = { Part: BasePart, Textures: { Texture }, Speed: number }

local Player = Players.LocalPlayer
local Folder: Folder?
local Update: RBXScriptConnection?

local function Render(Clouds: { Cloud }, Position: Vector3, Delta: number)
	for _, Cloud in Clouds do
		local Part = Cloud.Part
		local Offset = (Part.Position - Position) * Vector3.new(1, 0, 1)
		local Alpha = math.clamp((Offset.Magnitude - 50) / 78, 0, 1)
		Part.Transparency = if Part.Name == "Cloud" then 0.65 + 0.35 * Alpha else 1
		for _, Texture in Cloud.Textures do
			Texture.Transparency = if Texture.Name == "Clouds" then 0.4 + 0.6 * Alpha else Alpha
			if Alpha < 1 then
				Texture.OffsetStudsU += Delta * Cloud.Speed
			end
		end
	end
end

local function Refresh()
	if not Player:GetAttribute("FirstMissionActive") then
		if Update then
			Update:Disconnect()
			Update = nil
		end
		if Folder then
			Folder:Destroy()
			Folder = nil
		end
		return
	end
	if Folder then
		return
	end

	local Quests = ReplicatedStorage.Assets:FindFirstChild("Quests")
	local FirstMission = Quests and Quests:FindFirstChild("FirstMission")
	local Template = FirstMission and FirstMission:FindFirstChild("VisibleFog") :: Folder?
	if not Template then
		return
	end

	local Clone = Template:Clone()
	local Clouds: { Cloud } = {}
	for _, Instance in Clone:QueryDescendants("BasePart") do
		local Part = Instance :: BasePart
		CollectionService:RemoveTag(Part, "CloudZone")
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
		Part.Anchored = true
		Part.Transparency = 1
		local Textures = {} :: { Texture }
		for _, Child in Part:GetChildren() do
			if Child:IsA("Texture") then
				Child.Transparency = 1
				Child.OffsetStudsU = math.random(1, 999999)
				table.insert(Textures, Child)
			end
		end
		local Speed = if Part.Name == "Cloud2" then 1.5 elseif Part.Name == "Cloud3" then 0.5 else 3
		table.insert(Clouds, { Part = Part, Textures = Textures, Speed = Speed })
	end
	Clone.Parent = workspace
	Folder = Clone

	Update = RunService.PreRender:Connect(function(Delta: number)
		local Camera = workspace.CurrentCamera
		if Camera then
			Render(Clouds, Camera.CFrame.Position, Delta)
		end
	end)
end

function VisibleFogController.KnitStart()
	Player:GetAttributeChangedSignal("FirstMissionActive"):Connect(Refresh)
	Refresh()
end

return VisibleFogController
