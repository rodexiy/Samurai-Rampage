local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local WeaponVisuals = require(ReplicatedStorage.Shared.Utils.WeaponVisuals)

local BloodService = Knit.CreateService({
	Name = "BloodService",
	Client = {},
})

function BloodService:GetBlades(Character: Model)
	local Assets = Character:FindFirstChild("Assets")
	local WeaponFolder = Assets and Assets:FindFirstChild("Weapon")
	if not WeaponFolder then
		return {}
	end

	local Blades = {}
	for _, WeaponName in { "Weapon", "LeftWeapon" } do
		local Weapon = WeaponFolder:FindFirstChild(WeaponName)
		if not Weapon then
			continue
		end

		for _, Part in Weapon:GetDescendants() do
			if Part.Name == "Blade" and Part:IsA("BasePart") then
				table.insert(Blades, Part)
			end
		end
	end

	return Blades
end

function BloodService:HasBloodOnBlade(Character: Model): boolean
	local Blades = self:GetBlades(Character)
	if #Blades == 0 then
		return false
	end

	for _, Blade in Blades do
		if not Blade:GetAttribute(WeaponVisuals.BloodAttribute) then
			return false
		end
	end

	return true
end

function BloodService:ApplyBloodOnBlade(Character: Model)
	for _, Blade in self:GetBlades(Character) do
		Blade:SetAttribute(WeaponVisuals.BloodAttribute, true)
	end
end

function BloodService:RemoveBloodFromBlade(Character: Model)
	for _, Blade in self:GetBlades(Character) do
		Blade:SetAttribute(WeaponVisuals.BloodAttribute, nil)
	end
end

function BloodService.KnitInit() end

function BloodService.KnitStart() end

return BloodService
