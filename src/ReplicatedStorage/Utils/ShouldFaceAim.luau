return function(Character: Model): (boolean, boolean)
	if Character:GetAttribute("WeaponEquipped") == true then
		for _, Attribute in { "Attacking", "StrongAttack", "ClientAttacking", "ClientStrongAttack" } do
			if Character:GetAttribute(Attribute) == true then
				return true, true
			end
		end
		if Character:GetAttribute("Attack") == true or Character:GetAttribute("Blocking") == true
			or Character:GetAttribute("ClientBlocking") == true then
			return true, false
		end
	end

	if Character:GetAttribute("BowDrawing") == true or Character:GetAttribute("Kicking") == true then
		return true, false
	end

	local Root = Character.PrimaryPart
	local LookAtMouse = Root and Root:FindFirstChild("LookAtMouse") :: AlignOrientation?
	return LookAtMouse ~= nil and LookAtMouse.Enabled, false
end
