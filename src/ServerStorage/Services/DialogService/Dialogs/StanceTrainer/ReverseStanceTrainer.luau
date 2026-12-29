local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RaceTraits = require(ReplicatedStorage.Shared.Utils.RaceTraits)

local InventoryService = Knit.GetService("InventoryService")
local AlertService = Knit.GetService("AlertService")
local DataService = Knit.GetService("DataService")
local TetsuService = Knit.GetService("TetsuService")
local StanceService = Knit.GetService("StanceService")

local LESSON_PRICE = 10000

local function GetPrice(Player: Player): number
	return RaceTraits.GetServicePrice(Player.Character, LESSON_PRICE)
end

-- "10k"
local function GetPriceText(Player: Player): string
	return string.format("%gk", GetPrice(Player) / 1000)
end

local ReverseStanceTrainer = {
	Normal = {
		[1] = {
			npcName = "Reverse Stance Trainer",
			customText = function(Player: Player): string
				return "If you want to learn the Reverse Stance, give me " .. GetPriceText(Player) .. " Tetsu."
			end,
			answers = {
				[1] = {
					customText = function(Player: Player): string
						return "Learn [" .. GetPriceText(Player) .. " Tetsu]."
					end,
					visual = "GreenOutline",

					callback = function(player)
						if TetsuService:RemoveTetsu(player, GetPrice(player)) then
							StanceService:GiveStance(player, "Reverse")
						end
					end,
					validateAnswer = function(Player)
						return TetsuService:HaveTetsu(Player, GetPrice(Player))
					end,
				},
				[2] = { text = "Cancel.", visual = "DeathStroke" },
			},
		},

		priority = 0,
	},
	
	Learned = {
		[1] = {
			npcName = "Reverse Stance Trainer",
			npcText = "You already learned the Reverse Stance.",
			answers = {
				[1] = { text = "..." },
			},
		},

		priority = 1,
		
		validation = function(Player)
			return StanceService:HaveStance(Player, "Reverse")
		end,
	},
}

return ReverseStanceTrainer
