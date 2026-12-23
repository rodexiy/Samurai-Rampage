local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local BackpackUpgradeService = Knit.GetService("BackpackUpgradeService")
local TrinketService = Knit.GetService("TrinketService")

local NPCName = "Warashibe Choja"

local function BuildTree(_Player: Player, Merchant: Model?): { [number]: any }
	local Offer

	local function RequestOffer(Seller: Player): number
		Offer = TrinketService:GetOffer(Seller)
		return if Offer then 2 else 4
	end

	return {
		{
			npcName = NPCName,
			npcText = "I collect trinkets from all over Mibu.",
			answers = {
				{ text = "Sell all trinkets", nextDialog = RequestOffer },
				{
					text = "Upgrade Bag",
					callback = function(Player: Player)
						BackpackUpgradeService:Open(Player, Merchant)
					end,
				},
				{ text = "Maybe later." },
			},
		},
		{
			npcName = NPCName,
			npcText = "",
			customText = function(): string
				return `I'll pay {Offer.Total} Tetsu for all your trinkets. Do we have a deal?`
			end,
			answers = {
				[3] = {
					text = "Accept",
					nextDialog = function(Seller: Player): number
						return if TrinketService:SellAll(Seller, Offer) then 3 else 5
					end,
				},
				[4] = { text = "Decline", nextDialog = 1 },
			},
		},
		{
			npcName = NPCName,
			npcText = "",
			customText = function(): string
				return `A deal, then. Here's your {Offer.Total} Tetsu.`
			end,
			answers = { { text = "Thanks." } },
		},
		{
			npcName = NPCName,
			npcText = "I buy trinkets. Come see me if you find any worth selling.",
			answers = { { text = "Maybe later." } },
		},
		{
			npcName = NPCName,
			npcText = "I need to appraise your trinkets again. Shall I take another look?",
			answers = { { text = "Get a new offer", nextDialog = RequestOffer } },
		},
	}
end

return {
	NPCNames = { "WarashibeChoja" },
	DisplayName = NPCName,
	SetHumanoidDisplayName = true,
	BuildTree = BuildTree,
}
