local ShapeshiftAppearance = {}

ShapeshiftAppearance.Name = "ShapeshiftAppearance"
ShapeshiftAppearance.BodyParts = {
	HeadColor3 = "Head",
	TorsoColor3 = "Torso",
	LeftArmColor3 = "Left Arm",
	RightArmColor3 = "Right Arm",
	LeftLegColor3 = "Left Leg",
	RightLegColor3 = "Right Leg",
}

function ShapeshiftAppearance.GetAttribute(Character: Model, Attribute: string): any
	local Appearance = Character:FindFirstChild(ShapeshiftAppearance.Name)
	return (Appearance or Character):GetAttribute(Attribute)
end

function ShapeshiftAppearance.SetAnimationPreset(Character: Model, Preset: string?)
	local Disguise = Character:FindFirstChild(ShapeshiftAppearance.Name)
	if Disguise then
		Disguise:SetAttribute("OriginalAnimationPreset", Preset)
	else
		Character:SetAttribute("AnimationPreset", Preset)
	end
end

function ShapeshiftAppearance.IsEquipped(Character: Model): boolean
	local Tool = Character:FindFirstChild("Shapeshift")
	return Tool ~= nil and Tool:IsA("Tool") and Tool:GetAttribute("Class") == "Skill"
end

function ShapeshiftAppearance.HidesBodyPart(Visuals: Instance?, PartName: string): boolean
	local Visual = Visuals and Visuals:FindFirstChild(PartName)
	return Visual ~= nil and Visual:GetAttribute("HidePart0") == true
end

return ShapeshiftAppearance
