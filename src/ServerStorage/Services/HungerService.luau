local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local HungerConfig = require(ReplicatedStorage.Shared.HungerConfig)

local HungerService = Knit.CreateService({ Name = "HungerService", Client = {} })

local DataService
local InventoryService
local ItemService
local DialogService
local DebounceService
local ValuesService
local RenderService

local FOOD_COOLDOWN = 1
local ActiveSeconds: { [Player]: number } = {}

type HungerData = { Hunger: number?, WellFed: boolean? }

local function GetHunger(Data: HungerData): number
	local Value = Data.Hunger
	if typeof(Value) ~= "number" or Value ~= Value then
		return HungerConfig.FullHunger
	end

	return math.clamp(math.floor(Value), 0, HungerConfig.MaxHunger)
end

local function ApplyHunger(Player: Player, Data: HungerData, Value: number): boolean
	local PreviousHunger = Player:GetAttribute("Hunger")
	local WasStarving = typeof(PreviousHunger) == "number" and PreviousHunger < HungerConfig.StarvingThreshold
	local IsStarving = Value < HungerConfig.StarvingThreshold
	local WellFed = Value > HungerConfig.FullHunger and (Value == HungerConfig.MaxHunger or Data.WellFed == true)

	Data.Hunger = Value
	Data.WellFed = WellFed
	if PreviousHunger ~= Value then
		Player:SetAttribute("Hunger", Value)
	end
	if Player:GetAttribute("WellFed") ~= WellFed then
		Player:SetAttribute("WellFed", WellFed)
	end

	local Character = Player.Character
	if WasStarving ~= IsStarving and Character and Character:GetAttribute("Loaded") then
		ValuesService:UpdateMaxPosture(Character)
	end

	return WellFed
end

function HungerService:SetHunger(Player: Player, Value: number): (boolean, string?)
	if typeof(Value) ~= "number" or Value < 0 or Value > HungerConfig.MaxHunger or Value % 1 ~= 0 then
		return false, string.format("Hunger must be a whole number from 0 to %d.", HungerConfig.MaxHunger)
	end

	local Data = DataService:GetData(Player)
	if not Data then
		return false, "Player data is not loaded."
	end

	ActiveSeconds[Player] = nil
	ApplyHunger(Player, Data, Value)
	return true
end

function HungerService:RestoreHunger(Player: Player, Amount: number)
	local Data = DataService:GetData(Player)
	if not Data then
		return
	end

	local Hunger = GetHunger(Data)
	if Hunger < HungerConfig.MaxHunger then
		ActiveSeconds[Player] = nil
		ApplyHunger(Player, Data, math.min(Hunger + Amount, HungerConfig.MaxHunger))
	end
end

local function CanUseHunger(Player: Player, Character: Model): boolean
	return Player.Character == Character
		and Character:IsDescendantOf(workspace)
		and Character:GetAttribute("Loaded") == true
		and not Character:GetAttribute("Died")
		and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("CameraCutscene")
		and not Character:GetAttribute("RealmTeleporting")
		and not Player:GetAttribute("InIntroCutscene")
		and not DialogService:IsInDialog(Player)
end

function HungerService:Update(Player: Player, Character: Model, DeltaTime: number): (number?, boolean)
	local Data = DataService:GetData(Player)
	if not Data then
		return nil, false
	end

	local Value = GetHunger(Data)
	if Value > 0 and DeltaTime > 0 and CanUseHunger(Player, Character) then
		local Seconds = (ActiveSeconds[Player] or 0) + DeltaTime
		local SecondsPerPoint = HungerConfig.SecondsPerPoint
		if Value > HungerConfig.FullHunger then
			local Rate = HungerConfig.OverfedDecayMultiplier
			local Points = math.min(Value - HungerConfig.FullHunger, math.floor(Seconds * Rate / SecondsPerPoint))
			Value -= Points
			Seconds = math.max(0, Seconds - Points * SecondsPerPoint / Rate)
		end

		if Value <= HungerConfig.FullHunger then
			Value = math.max(0, Value - math.floor(Seconds / SecondsPerPoint))
			Seconds %= SecondsPerPoint
		end
		ActiveSeconds[Player] = if Value > 0 then Seconds else nil
	end

	return Value, ApplyHunger(Player, Data, Value)
end

function HungerService:GetStaminaRegenMultiplier(Hunger: number, WellFed: boolean): number
	if Hunger < HungerConfig.StarvingThreshold then
		return HungerConfig.StarvingStaminaRegenMultiplier
	end
	if Hunger <= HungerConfig.HungryThreshold then
		return HungerConfig.HungryStaminaRegenMultiplier
	end
	if WellFed then
		return HungerConfig.WellFedStaminaRegenMultiplier
	end

	return 1
end

function HungerService:Eat(Player: Player, Character: Model)
	if not CanUseHunger(Player, Character) or Character:GetAttribute("FoodDebounce") then
		return
	end

	local Data = DataService:GetData(Player)
	if not Data then
		return
	end

	local Hunger = GetHunger(Data)
	if Hunger >= HungerConfig.MaxHunger then
		return
	end

	local Tool = Character:FindFirstChildWhichIsA("Tool")
	local StackId = Tool and Tool:GetAttribute("Id")
	if not Tool or typeof(StackId) ~= "string" then
		return
	end

	local Stack = InventoryService:GetRawPlayerStack(Player, StackId)
	if not Stack or Stack.Name ~= Tool.Name or Stack.Stack < 1 then
		return
	end

	local Item = ItemService:GetItemData(Stack.Name)
	if not Item or Item.Class ~= "Usable" or Item.Type ~= "Food" or not Item.HungerRestore then
		return
	end

	DebounceService:AddDebounce(Character, "FoodDebounce", FOOD_COOLDOWN)
	InventoryService:RemoveItemFromPlayer(Player, Stack.Name, 1, false, StackId)
	self:RestoreHunger(Player, Item.HungerRestore)
	RenderService:RenderForPlayer(Player, "Misc", "Eat", { Character = Character })
end

function HungerService.KnitInit()
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	DialogService = Knit.GetService("DialogService")
	DebounceService = Knit.GetService("DebounceService")
	ValuesService = Knit.GetService("ValuesService")
	RenderService = Knit.GetService("RenderService")
end

function HungerService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		ActiveSeconds[Player] = nil
	end)
end

return HungerService
