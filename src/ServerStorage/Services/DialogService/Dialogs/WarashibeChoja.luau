local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)
local BackpackUpgradeService = Knit.GetService("BackpackUpgradeService")
local DataService = Knit.GetService("DataService")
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
				{
					text = "Where can I find the reinforced bag blueprint?",
					nextDialog = 6,
					validateAnswer = function(Player: Player): boolean
						local Data = DataService:GetData(Player)
						local Backpack = Data and Data.Backpack
						return Backpack ~= nil and Backpack.Tier == 2
					end,
				},
				-- Others may thank a raijin with better prices; he pays everyone the same.
				{
					text = "Would you pay a raijin a little more?",
					nextDialog = 7,
					validateAnswer = function(Player: Player): boolean
						return RaceTraits.GetApparentRace(Player.Character) == "Raijin"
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
		{
			npcName = NPCName,
			npcText = "You can find the blueprint in chests around town.",
			answers = { { text = "Thanks." } },
		},
		{
			npcName = NPCName,
			npcText = "Raijin or rice farmer, a trinket is worth what it is worth. I pay for the goods, not the drums.",
			answers = {
				{ text = "Sell all trinkets", nextDialog = RequestOffer },
				{ text = "Maybe later." },
			},
		},
	}
end

return {
	NPCNames = { "WarashibeChoja" },
	DisplayName = NPCName,
	SetHumanoidDisplayName = true,
	BuildTree = BuildTree,
}
