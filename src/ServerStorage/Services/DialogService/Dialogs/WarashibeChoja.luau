local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local TrinketService = Knit.GetService("TrinketService")

local NPCName = "Warashibe Choja"

local function BuildTree(Player: Player): { [number]: any }
	local Offers = TrinketService:GetOffers(Player)
	if #Offers == 0 then
		return {
			{
				npcName = NPCName,
				npcText = "I buy trinkets. Come see me if you find any worth selling.",
				answers = { { text = "Maybe later." } },
			},
		}
	end

	local Choices = {}
	local Tree: { [number]: any } = {
		{
			npcName = NPCName,
			npcText = "I collect trinkets from all over Mibu. What would you like me to appraise?",
			answers = Choices,
		},
		{
			npcName = NPCName,
			npcText = "Your trinkets have changed since we spoke. Show me what you have now and I'll make another offer.",
			answers = { { text = "I'll come back." } },
		},
	}
	local SellIndex = #Offers + 1
	local DeclineIndex = SellIndex + 1

	for Index, Offer in Offers do
		local QuoteNode = #Tree + 1
		local SoldNode = QuoteNode + 1
		local Total = Offer.UnitPrice * Offer.Amount

		Choices[Index] = { text = `{Offer.Amount}x {Offer.DisplayName}`, nextDialog = QuoteNode }
		Tree[QuoteNode] = {
			npcName = NPCName,
			npcText = `I'll pay {Offer.UnitPrice} Tetsu each for {Offer.DisplayName}. That's {Total} Tetsu for {Offer.Amount}.`,
			answers = {
				[SellIndex] = {
					text = `Sell for {Total} Tetsu.`,
					nextDialog = function(Seller: Player): number
						return if TrinketService:Sell(Seller, Offer) then SoldNode else 2
					end,
				},
				[DeclineIndex] = { text = "No, thanks.", nextDialog = 1 },
			},
		}
		Tree[SoldNode] = {
			npcName = NPCName,
			npcText = `A deal, then. Here's your {Total} Tetsu.`,
			answers = { { text = "Thanks." } },
		}
	end

	return Tree
end

return {
	NPCNames = { "WarashibeChoja" },
	DisplayName = NPCName,
	SetHumanoidDisplayName = true,
	BuildTree = BuildTree,
}
