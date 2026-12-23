local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

return function(Registry: any)
	-- The client may not have streamed in the NPC it wants to visit.
	if RunService:IsServer() then
		local Names = {}
		local NPCs = workspace:FindFirstChild("NPCs")
		for _, NPC in if NPCs then NPCs:GetChildren() else {} do
			local Name = NPC:GetAttribute("DisplayName") or NPC.Name
			if NPC:IsA("Model") and NPC:FindFirstChildWhichIsA("Humanoid") and not table.find(Names, Name) then
				table.insert(Names, Name)
			end
		end
		table.sort(Names)
		script:SetAttribute("NpcNames", HttpService:JSONEncode(Names))
	end

	-- Accept free text too, including NPCs spawned after registration.
	local Names = HttpService:JSONDecode(script:GetAttribute("NpcNames") or "[]")
	Registry:RegisterType("npcName", {
		Autocomplete = Registry.Cmdr.Util.MakeFuzzyFinder(Names),
	})
end
