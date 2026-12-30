local WeaponVisuals = {
	SourceName = "WeaponVisualSource",
	BloodAttribute = "WeaponBladeBlood",
	BladeAttribute = "WeaponBlade",
	HandWeldNames = { "HandWeld", "LeftHandWeld" },
	SheathNames = { Weapon = "Sheath", LeftWeapon = "LeftSheath" },
	-- When the tip goes into the sheath, in seconds of each sheathing animation.
	SheatheTimes = { Unequip = 1.27, FastUnequip = 1 },
}

function WeaponVisuals.IsSurfaceDetail(Object: Instance): boolean
	return Object:IsA("DataModelMesh") or Object:IsA("Decal") or Object:IsA("SurfaceAppearance")
end

function WeaponVisuals.IsHeld(Weapon: Instance): boolean
	for _, Name in WeaponVisuals.HandWeldNames do
		local Weld = Weapon:FindFirstChild(Name)
		if Weld and Weld:IsA("Weld") and Weld.Enabled then
			return true
		end
	end
	return false
end

return WeaponVisuals
