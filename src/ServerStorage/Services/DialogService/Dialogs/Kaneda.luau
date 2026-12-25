local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local KanedaQuestService = Knit.GetService("KanedaQuestService")
local QuestService = Knit.GetService("QuestService")

local NPC = "Kaneda"

return {
	NPCNames = { NPC },
	DisplayName = NPC,
	BuildTree = function(Player: Player, Guard: Model?): { [number]: any }
		if not Guard or not KanedaQuestService:IsGuard(Guard) then
			return {}
		end

		local Stage = KanedaQuestService:GetStage(Player)
		if Stage == "Return" then
			return {
				{
					npcName = NPC,
					npcText = "Did you stop the attack?",
					answers = {{ text = "The attack is over.", nextDialog = 2 }},
				},
				{
					npcName = NPC,
					npcText = "You stopped the attack. Thank you. I'll open the gate for you.",
					autoAnswer = 1,
					answers = {{ callback = function(Speaker: Player)
						KanedaQuestService:Complete(Speaker)
					end }},
				},
			}
		end
		if Stage ~= "Offer" or not KanedaQuestService:CanOffer(Player) then
			return {{
				npcName = NPC,
				npcText = if Stage == "Complete" then "You may enter."
					elseif Stage == "Attack" then "We still need your help with the bandits."
					else "Finish your other quest before you come back.",
				answers = {{ text = "I understand." }},
			}}
		end

		return {
			{
				npcName = NPC,
				npcText = "The gate is closed to strangers. I can't trust you.",
				answers = {{ text = "Is there no way in?", nextDialog = 2 }},
			},
			{
				npcName = NPC,
				npcText = "No.",
				autoAnswer = 1,
				answers = {{ nextDialog = function(Speaker: Player, IsCurrent: () -> boolean): number?
					return if KanedaQuestService:PlayAttack(Speaker, IsCurrent) then 3 else nil
				end }},
			},
			{
				npcName = NPC,
				npcText = "If you help, I can let you into the village.",
				hideExit = true,
				answers = {{ text = "Accept", callback = function(Speaker: Player)
					if KanedaQuestService:CanOffer(Speaker) then
						QuestService:GiveQuest(Speaker, "AttackOnMibu")
					end
				end }},
			},
		}
	end,
}
