local WeaponVisuals = {
	SourceName = "WeaponVisualSource",
	BloodAttribute = "WeaponBladeBlood",
}

function WeaponVisuals.IsSurfaceDetail(Object: Instance): boolean
	return Object:IsA("DataModelMesh") or Object:IsA("Decal") or Object:IsA("SurfaceAppearance")
end

return WeaponVisuals
