local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local OceanService = Knit.CreateService({
	Name = "OceanService",
	Client = {},
})

function OceanService:GenerateArea(Name: string, Radius: number, Intensity: number, Position: Vector3, InnerRadius: number?): BasePart
	-- Keep the zone available to clients even when its center is streamed out.
	local Zones = ReplicatedStorage:FindFirstChild("WaveZones")
	if not Zones then
		Zones = Instance.new("Folder")
		Zones.Name = "WaveZones"
		Zones.Parent = ReplicatedStorage
	end

	local Zone = Instance.new("Part")
	Zone.Name = Name
	Zone.Size = Vector3.one
	Zone.Position = Position
	Zone.Anchored = true
	Zone.CanCollide = false
	Zone.CanQuery = false
	Zone.CanTouch = false
	Zone.Transparency = 1
	Zone:SetAttribute("Radius", Radius)
	Zone:SetAttribute("InnerRadius", InnerRadius)
	Zone:SetAttribute("Intensity", Intensity)
	Zone.Parent = Zones

	return Zone
end

return OceanService
