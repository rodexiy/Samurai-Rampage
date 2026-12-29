local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local AnimalConfig = require(ReplicatedStorage.Shared.AnimalConfig)
local Compass = require(ReplicatedStorage.Shared.Utils.Compass)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local Favors = require(ServerStorage.Services.Services.NpcFavorService.Favors)
local Letters = require(ServerStorage.Services.Services.NpcFavorService.Letters)
local Rides = require(ServerStorage.Services.Services.NpcRideService.Rides)

-- Favors village NPCs ask of players during a conversation (NpcSocialService drives the talk). An
-- NPC proposes something that fits its trade, the season and what the world offers right now: bring
-- it items (fish, logs, bandages), hunt the fox raiding the coops, drive
-- off a ronin near the village, find a thing it lost, carry a letter to
-- someone of the story, which the player can read on the way, or take the NPC itself to one of them
-- (NpcRideService), which is thanked for and paid there. A player has one favor at a time.
-- Accepting shows an objective; the favor becomes Ready when its goal is met and is handed in with
-- Complete, which pays the player and fires Completed. Trust and honor are the caller's business.
local NpcFavorService = Knit.CreateService({
	Name = "NpcFavorService",
	Client = {
		-- The letter the player carries, in their language, or nil once it is out of their hands.
		LetterChanged = Knit.CreateSignal(),
	},
})

export type Text = { Text: string, Values: { [string]: string }? }
export type Offer = { Kind: string, Ask: { Text }, Data: any }
-- A letter as the player reads it.
export type ReadableLetter = { Recipient: string, Message: string, Signature: string }
export type State = "None" | "Active" | "Ready" | "Failed"

-- What an offer is about, kept from MakeOffer to Accept.
type OfferData = {
	Npc: Model,
	Player: Player,
	-- Item favors: the item names that count and how many are needed.
	Items: { string }?,
	Count: number?,
	-- Ronin and lost item favors: where the ronin appears or the thing lies.
	Position: Vector3?,
	-- Deliveries and rides: the letter or what the NPC goes for, and who to.
	Recipient: Model?,
	Letter: Letters.Letter?,
	Ride: Rides.Ride?,
	Reward: number,
	-- What the objective says: "Bring 2 salmon to Gonbei".
	Objective: string,
	Values: { [string]: string },
}

type Favor = {
	Id: string,
	Kind: string,
	Npc: Model,
	Player: Player,
	State: State,
	Data: OfferData,
	ObjectiveName: string,
	Targets: { string },
	Connections: { RBXScriptConnection },
	Threads: { thread },
	-- What the favor put in the world (the ronin, the lost thing), removed when it ends.
	Spawned: { Instance },
	-- The ronin still to be dealt with (RoninCampService).
	Mob: Model?,
}

type Weights = { [string]: number }
type Errand = Letters.Letter | Rides.Ride

local MaxActive = 1
local Rolls = Random.new()
local ObjectiveTitle = "Favor"
local CountWords = { "one", "two", "three" }
local TickSeconds = 0.5
local ArriveRadius = 10
local ArriveHeight = 10
local RoninMinutes = 15
local MaxRonins = 4
-- Whoever is closer than this needs no one to carry them a letter, or to take the NPC there.
local MinDeliveryDistance = 100
-- Tetsu a letter or a ride pays for each stud of the way, on top of its base, and the most that adds.
local DistancePay = 0.03
local MaxDistancePay = 60
local GroundTries = 10

-- How often each kind comes up for anyone, and how much more for some trades.
local BaseWeights: Weights = {
	Medicine = 1.5,
	Fox = 1.5,
	Ronin = 1,
	LostItem = 1.5,
	Delivery = 2,
	Ride = 2,
}
local JobWeights: { [string]: Weights } = {
	["fisherman"] = { Fish = 5 },
	["cook"] = { Fish = 4 },
	["ferryman"] = { Fish = 2, Delivery = 1 },
	["tofu maker"] = { Fish = 1 },
	["carpenter"] = { Wood = 5 },
	["charcoal burner"] = { Wood = 5 },
	["cooper"] = { Wood = 5 },
	["potter"] = { Wood = 4 },
	["woodcutter"] = { Wood = 2 },
	["rice farmer"] = { Fox = 2 },
	["silk farmer"] = { Fox = 2 },
	["peddler"] = { Delivery = 3, LostItem = 1 },
	["porter"] = { Delivery = 3 },
	["sake brewer"] = { Delivery = 1, Wood = 1 },
	["blacksmith"] = { Medicine = 2 },
	["guard"] = { Ronin = 4, Medicine = 2, Delivery = 1, LostItem = -1 },
}

-- Fish the river gives in each season; rarer fish are asked for one at a time.
local SeasonFish: { [string]: { string } } = {
	Spring = { "CommonCarp", "RedSnapper", "BloodfinTetra", "Damselfish" },
	Summer = { "SailfinTang", "RedParrotfish", "GoldSeverum", "BloodfinTetra" },
	Autumn = { "Salmon", "CommonCarp", "Knifejaw", "Sheephead" },
	Winter = { "CommonCarp", "Knifejaw", "Sheephead", "RedSnapper" },
}
-- How the NPCs say an item: { singular, plural }. Fish keep their name in both.
local Spoken: { [string]: { string } } = {
	WoodLog = { "log", "logs" },
	Bandage = { "bandage", "bandages" },
}
-- Tetsu paid per item brought. A fish pays FishPay, plus FishDifficultyPay for each point of its difficulty.
local FishPay = 12
local FishDifficultyPay = 0.3
local ItemRewards: { [string]: number } = {
	WoodLog = 10,
	Bandage = 15,
}
local KindRewards: { [string]: number } = {
	Fox = 50,
	Ronin = 90,
	LostItem = 40,
	Delivery = 40,
	Ride = 50,
}
-- What some trades add to the coins, now and then.
local JobGifts: { [string]: { Item: string, Count: number } } = {
	["rice farmer"] = { Item = "Rice", Count = 3 },
	["fisherman"] = { Item = "Fish Coocked Meat", Count = 2 },
	["cook"] = { Item = "Medium Cooked Meat", Count = 2 },
	["woodcutter"] = { Item = "WoodLog", Count = 2 },
}
local GiftChance = 0.5

local PlayerFavors: { [Player]: { [Model]: Favor } } = {}
local PendingOffers: { [Player]: { [Model]: Offer } } = {}
local WatchedNpcs: { [Model]: boolean } = {}
local DeliveryTicking = false
-- The letters and rides each player already took on, so that new ones come first.
local KnownErrands: { [Player]: { [Errand]: boolean } } = {}
local CompletedEvent = Instance.new("BindableEvent")

NpcFavorService.Completed = CompletedEvent.Event

local AlertService
local AnimalService
local InventoryService
local ItemService
local LayerService
local NpcChatterService
local NpcRideService
local NpcRoutineService
local NpcSpeechService
local ObjectiveService
local QuestService
local RoninCampService
local TetsuService

local function Pick<T>(List: { T }): T
	return List[Rolls:NextInteger(1, #List)]
end

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function IsAlive(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and not Npc:GetAttribute("Died")
end

local function GetSeason(): string
	local Season = workspace:GetAttribute("Season")
	return if typeof(Season) == "string" and SeasonFish[Season] then Season else "Spring"
end

local function GetFavors(Player: Player): { [Model]: Favor }
	local List = PlayerFavors[Player]
	if not List then
		List = {}
		PlayerFavors[Player] = List
	end
	return List
end

local function CountActive(Player: Player): number
	local Count = 0
	for _, Favor in GetFavors(Player) do
		if Favor.State ~= "Failed" then
			Count += 1
		end
	end
	return Count
end

local function HasKind(Player: Player, Kind: string): boolean
	for _, Favor in GetFavors(Player) do
		if Favor.Kind == Kind and Favor.State ~= "Failed" then
			return true
		end
	end
	return false
end

-- How the NPCs name Count of an item: "two salmon", "one log".
local function SpeakItem(Key: string, Count: number): string
	local Forms = Spoken[Key]
	if Forms then
		return if Count == 1 then Forms[1] else Forms[2]
	end

	local Data = ItemService:GetItemData(Key)
	local Name = if Data and Data.DisplayName then Data.DisplayName else Key
	return string.lower(Name)
end

-- Every value a line about the favor can use: the NPC's own (NpcChatterService) and the favor's.
local function GetValues(Npc: Model, Data: OfferData): { [string]: string }
	local Values = NpcChatterService:GetValues(Npc)
	for Key, Value in Data.Values do
		Values[Key] = Value
	end
	return Values
end

local function Fits(Line: Favors.Line, Job: string?): boolean
	if typeof(Line) == "string" then
		return true
	end

	return not Line.Jobs or (Job ~= nil and table.find(Line.Jobs, Job) ~= nil)
end

-- A random line of the list that fits the NPC's trade, with its values.
local function DrawText(Lines: { Favors.Line }, Npc: Model, Data: OfferData): Text?
	local Job = NpcChatterService:GetJob(Npc)
	local Fitting: { string } = {}
	for _, Line in Lines do
		if Fits(Line, Job) then
			table.insert(Fitting, if typeof(Line) == "string" then Line else Line.Text)
		end
	end

	if #Fitting == 0 then
		return nil
	end
	return { Text = Pick(Fitting), Values = GetValues(Npc, Data) }
end

local function ToBubbles(Lines: { string }, Values: { [string]: string }): { Text }
	local Bubbles: { Text } = {}
	for _, Line in Lines do
		table.insert(Bubbles, { Text = Line, Values = Values })
	end
	return Bubbles
end

-- The bubbles of one way to ask for the favor; trade-specific ways win half of the time.
local function DrawAsk(Kind: string, Npc: Model, Data: OfferData): { Text }
	local Values = GetValues(Npc, Data)
	local Errand = Data.Letter or Data.Ride
	if Errand then
		return ToBubbles(Errand.Ask, Values)
	end

	local Job = NpcChatterService:GetJob(Npc)
	local Specific: { Favors.Ask } = {}
	local Generic: { Favors.Ask } = {}
	for _, Ask in Favors.Kinds[Kind].Ask do
		if not Ask.Jobs or (Job ~= nil and table.find(Ask.Jobs, Job) ~= nil) then
			table.insert(if Ask.Jobs then Specific else Generic, Ask)
		end
	end

	local Pool = if #Specific > 0 and (#Generic == 0 or Rolls:NextNumber() < 0.5) then Specific else Generic
	if #Pool == 0 then
		return {}
	end

	return ToBubbles(Pick(Pool).Bubbles, Values)
end

local function GetGroundFilter(): { Instance }
	local Filter: { Instance } = {}
	for _, Name in { "Entity", "NPCs", "FirePits", AnimalConfig.RootFolder } do
		local Folder = workspace:FindFirstChild(Name)
		if Folder then
			table.insert(Filter, Folder)
		end
	end

	local Map = workspace:FindFirstChild("Map")
	local Vegetation = Map and Map:FindFirstChild("Vegetation")
	local Trees = Vegetation and Vegetation:FindFirstChild("Trees")
	if Trees then
		table.insert(Filter, Trees)
	end

	for _, Player in Players:GetPlayers() do
		if Player.Character then
			table.insert(Filter, Player.Character)
		end
	end
	return Filter
end

-- Open, dry, level ground between MinDistance and MaxDistance from Around (a standing NPC's pivot),
-- close to the height of its feet so it is not a roof.
local function FindGround(Around: Vector3, MinDistance: number, MaxDistance: number): Vector3?
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = GetGroundFilter()
	local Feet = Around.Y - 3

	for _ = 1, GroundTries do
		local Angle = Rolls:NextNumber(0, math.pi * 2)
		local Distance = Rolls:NextNumber(MinDistance, MaxDistance)
		local Point = Around + Vector3.new(math.cos(Angle) * Distance, 0, math.sin(Angle) * Distance)
		local Hit = workspace:Raycast(Point + Vector3.yAxis * 25, Vector3.yAxis * -80, Params)
		if Hit and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y > 0.7 and math.abs(Hit.Position.Y - Feet) < 8 then
			local Above = workspace:Raycast(Hit.Position + Vector3.yAxis * 0.5, Vector3.yAxis * 30, Params)
			if not Above then
				return Hit.Position
			end
		end
	end
	return nil
end

local function HasTrees(): boolean
	if #CollectionService:GetTagged("Tree") > 0 then
		return true
	end

	local Map = workspace:FindFirstChild("Map")
	local Vegetation = Map and Map:FindFirstChild("Vegetation")
	return Vegetation ~= nil and Vegetation:FindFirstChild("Trees") ~= nil
end

-- The closest spawn zone that can hold foxes (AnimalService), if any.
local function FindFoxZone(From: Vector3): BasePart?
	local Zones = ReplicatedStorage.Assets:FindFirstChild("AnimalSpawnZones")
	if not Zones then
		return nil
	end

	local Closest: BasePart?
	local ClosestDistance = math.huge
	for _, Zone in Zones:GetChildren() do
		if not Zone:IsA("BasePart") or Zone:GetAttribute("Enabled") == false then
			continue
		end

		local ProfileName = Zone:GetAttribute("SpawnProfile")
		local Profile = AnimalConfig.Profiles[if typeof(ProfileName) == "string" then ProfileName else "Forest"]
		local HasFox = false
		for _, Entry in Profile or {} do
			HasFox = HasFox or Entry.Species == "Fox"
		end

		local Distance = (Zone.Position - From).Magnitude
		if HasFox and Distance < ClosestDistance then
			Closest, ClosestDistance = Zone, Distance
		end
	end
	return Closest
end

local function NewData(Npc: Model, Player: Player, Reward: number, Objective: string): OfferData
	return {
		Npc = Npc,
		Player = Player,
		Reward = Reward,
		Objective = Objective,
		Values = {},
	}
end

-- An item favor: Count of the items in Items, spoken as Key.
local function BuildItems(Npc: Model, Player: Player, Key: string, Items: { string }, Count: number, Each: number): OfferData
	local Name = NpcChatterService:GetName(Npc) or "the villager"
	local Item = SpeakItem(Key, Count)
	local Data = NewData(Npc, Player, Each * Count, `Bring {Count} {Item} to {Name}`)
	Data.Items = Items
	Data.Count = Count
	Data.Values.Item = Item
	Data.Values.Count = CountWords[Count] or tostring(Count)
	return Data
end

local function BuildFish(Npc: Model, Player: Player): OfferData?
	local Name = Pick(SeasonFish[GetSeason()])
	local Fish = FishingConfig.GetFish(Name)
	if not Fish or not ItemService:GetItemData(Name) then
		return nil
	end

	local Most = if Fish.Weight >= 10 then 3 elseif Fish.Weight >= 5 then 2 else 1
	return BuildItems(Npc, Player, Name, { Name }, Rolls:NextInteger(1, Most), math.floor(FishPay + Fish.Difficulty * FishDifficultyPay))
end

local function BuildWood(Npc: Model, Player: Player): OfferData?
	if not HasTrees() then
		return nil
	end
	return BuildItems(Npc, Player, "WoodLog", { "WoodLog" }, Rolls:NextInteger(2, 3), ItemRewards.WoodLog)
end

local function BuildMedicine(Npc: Model, Player: Player): OfferData?
	if not ItemService:GetItemData("Bandage") then
		return nil
	end
	return BuildItems(Npc, Player, "Bandage", { "Bandage" }, Rolls:NextInteger(1, 2), ItemRewards.Bandage)
end

local function BuildFox(Npc: Model, Player: Player): OfferData?
	local Position = Npc:GetPivot().Position
	local Zone = FindFoxZone(Position)
	if not Zone or HasKind(Player, "Fox") then
		return nil
	end

	local Data = NewData(Npc, Player, KindRewards.Fox, "Hunt a fox")
	Data.Values.Direction = Compass.GetDirection(Position, Zone.Position)
	return Data
end

local function BuildRonin(Npc: Model, Player: Player): OfferData?
	if HasKind(Player, "Ronin") or RoninCampService:Count() >= MaxRonins then
		return nil
	end

	local Origin = Npc:GetPivot().Position
	local Position = FindGround(Origin, 45, 90)
	if not Position then
		return nil
	end

	local Data = NewData(Npc, Player, KindRewards.Ronin, "Drive off the ronin")
	Data.Position = Position
	Data.Values.Direction = Compass.GetDirection(Origin, Position)
	return Data
end

local function BuildLostItem(Npc: Model, Player: Player): OfferData?
	local Vases = ReplicatedStorage.Assets:FindFirstChild("Models") and ReplicatedStorage.Assets.Models:FindFirstChild("Vases")
	if not Vases or #Vases:GetChildren() == 0 then
		return nil
	end

	-- Somewhere in the village: around the NPC or one of its neighbours.
	local Village = NpcChatterService:GetVillage(Npc)
	local Neighbours = if Village then NpcChatterService:GetMembers(Village, "Villager") else {}
	local Around = if #Neighbours > 0 then Pick(Neighbours) else Npc
	local Origin = Npc:GetPivot().Position
	local Position = FindGround(Around:GetPivot().Position, 20, 60)
	if not Position then
		return nil
	end

	local Thing = Pick(Favors.LostThings)
	local Name = NpcChatterService:GetName(Npc) or "the villager"
	local Data = NewData(Npc, Player, KindRewards.LostItem, `Find {Name}'s lost {Thing}`)
	Data.Position = Position
	Data.Values.Item = Thing
	Data.Values.Direction = Compass.GetDirection(Origin, Position)
	return Data
end

-- Someone of the story as they stand in the world, if this place has them.
local function FindRecipient(Models: { string }): Model?
	local Npcs = workspace:FindFirstChild("NPCs")
	for _, Name in if Npcs then Models else {} do
		local Model = (Npcs :: Instance):FindFirstChild(Name)
		if Model and Model:IsA("Model") and Model.PrimaryPart and IsAlive(Model) then
			return Model
		end
	end
	return nil
end

type Route = { Name: string, Gender: string, Model: Model, Errand: Errand }

-- Adds a route for each of the errands, if this place has whoever they are with, far enough away.
local function AddRoutes(Routes: { Route }, Npc: Model, Person: { Models: { string }, Name: string, Gender: string }, Errands: { Errand })
	local Model = FindRecipient(Person.Models)
	if not Model or Flat(Model:GetPivot().Position - Npc:GetPivot().Position).Magnitude < MinDeliveryDistance then
		return
	end

	for _, Errand in Errands do
		table.insert(Routes, { Name = Person.Name, Gender = Person.Gender, Model = Model, Errand = Errand })
	end
end

-- Every letter the NPC could write.
local function FindLetters(Npc: Model): { Route }
	local IsGuard = NpcChatterService:GetJob(Npc) == "guard"
	local Routes: { Route } = {}
	for _, Recipient in Letters do
		local Fitting: { Errand } = {}
		for _, Letter in Recipient.Letters do
			if (Letter.Guard == true) == IsGuard then
				table.insert(Fitting, Letter)
			end
		end
		AddRoutes(Routes, Npc, Recipient, Fitting)
	end
	return Routes
end

-- Everyone the NPC could ask to be taken to. Nobody visits someone in bed.
local function FindRides(Npc: Model): { Route }
	local Job = NpcChatterService:GetJob(Npc)
	local Routes: { Route } = {}
	for _, Host in Rides.Hosts do
		local Model = FindRecipient(Host.Models)
		if not Model or NpcRoutineService:IsSleeping(Model) then
			continue
		end

		local Fitting: { Errand } = {}
		for _, Ride in Host.Rides do
			if not Ride.Except or not Job or not table.find(Ride.Except, Job) then
				table.insert(Fitting, Ride)
			end
		end
		AddRoutes(Routes, Npc, Host, Fitting)
	end
	return Routes
end

-- One of the routes, those the player has not taken yet first.
local function PickRoute(Player: Player, Routes: { Route }): Route?
	local Known = KnownErrands[Player] or {}
	local Fresh: { Route } = {}
	for _, Route in Routes do
		if not Known[Route.Errand] then
			table.insert(Fresh, Route)
		end
	end

	local Pool = if #Fresh > 0 then Fresh else Routes
	return if #Pool > 0 then Pick(Pool) else nil
end

local function RememberErrand(Player: Player, Errand: Errand)
	local Known = KnownErrands[Player] or {}
	Known[Errand] = true
	KnownErrands[Player] = Known
end

-- A favor that takes the player to the end of Route. It pays more the farther that is.
local function BuildRoute(Npc: Model, Player: Player, Route: Route, Pay: number, Objective: string): OfferData
	local Origin = Npc:GetPivot().Position
	local Destination = Route.Model:GetPivot().Position
	local DistanceBonus = math.min(Flat(Destination - Origin).Magnitude * DistancePay, MaxDistancePay)
	local Data = NewData(Npc, Player, math.floor(Pay + DistanceBonus), Objective)
	Data.Recipient = Route.Model
	Data.Values.Recipient = Route.Name
	Data.Values["Recipient.Gender"] = Route.Gender
	Data.Values.Direction = Compass.GetDirection(Origin, Destination)
	return Data
end

local function BuildDelivery(Npc: Model, Player: Player): OfferData?
	local Route = PickRoute(Player, FindLetters(Npc))
	if not Route then
		return nil
	end

	local Data = BuildRoute(Npc, Player, Route, KindRewards.Delivery, `Deliver the letter to {Route.Name}`)
	Data.Letter = Route.Errand :: Letters.Letter
	return Data
end

-- Guards don't leave their post, and there is room for one behind the player.
local function BuildRide(Npc: Model, Player: Player): OfferData?
	if NpcChatterService:GetRole(Npc) ~= "Villager" or not NpcRideService:CanStart(Npc, Player) then
		return nil
	end
	local Route = PickRoute(Player, FindRides(Npc))
	if not Route then
		return nil
	end

	local Name = NpcChatterService:GetName(Npc) or "the villager"
	local Data = BuildRoute(Npc, Player, Route, KindRewards.Ride, `Give {Name} a ride to {Route.Name}`)
	Data.Ride = Route.Errand :: Rides.Ride
	return Data
end

local Builders: { [string]: (Model, Player) -> OfferData? } = {
	Fish = BuildFish,
	Wood = BuildWood,
	Medicine = BuildMedicine,
	Fox = BuildFox,
	Ronin = BuildRonin,
	LostItem = BuildLostItem,
	Delivery = BuildDelivery,
	Ride = BuildRide,
}

local function GetWeights(Npc: Model): Weights
	local Weights = table.clone(BaseWeights)
	local Job = NpcChatterService:GetJob(Npc)
	for Kind, Bonus in (Job and JobWeights[Job]) or {} do
		Weights[Kind] = (Weights[Kind] or 0) + Bonus
	end
	return Weights
end

local function PickWeighted(Weights: Weights): string?
	local Total = 0
	for _, Weight in Weights do
		Total += math.max(Weight, 0)
	end
	if Total <= 0 then
		return nil
	end

	local Roll = Rolls:NextNumber(0, Total)
	for Kind, Weight in Weights do
		Roll -= math.max(Weight, 0)
		if Roll <= 0 and Weight > 0 then
			return Kind
		end
	end
	return nil
end

-- The kind to offer and its data: Hook first when it can be built, then weighted by the NPC's trade.
local function Build(Npc: Model, Player: Player, Hook: string?): (string?, OfferData?)
	if Hook and Builders[Hook] then
		local Data = Builders[Hook](Npc, Player)
		if Data then
			return Hook, Data
		end
	end

	local Weights = GetWeights(Npc)
	while true do
		local Kind = PickWeighted(Weights)
		if not Kind then
			return nil, nil
		end

		local Data = Builders[Kind](Npc, Player)
		if Data then
			return Kind, Data
		end
		Weights[Kind] = nil
	end
end

local function CountHeld(Player: Player, Items: { string }): number
	local Held = 0
	for _, Name in Items do
		local Item = InventoryService:GetPlayerItemByName(Player, Name)
		Held += if Item then Item.Stack or 0 else 0
	end
	return Held
end

local function IsItemFavor(Favor: Favor): boolean
	return Favor.Data.Items ~= nil
end

local function ShowObjective(Favor: Favor, Text: string, Target: number, Current: number)
	ObjectiveService:AddObjective(Favor.Player, Favor.ObjectiveName, {
		{ Name = Text, TargetAmount = Target, CurrentAmount = Current },
	}, ObjectiveTitle, false)
end

local function AddTarget(Favor: Favor, Title: string, Model: Model)
	table.insert(Favor.Targets, Title)
	QuestService:FollowTarget(Favor.Player, Title, Model)
end

local function AddTargetAt(Favor: Favor, Title: string, Position: Vector3)
	table.insert(Favor.Targets, Title)
	QuestService:CreateTargetAtPosition(Favor.Player, Title, Position)
end

local function RemoveTargets(Favor: Favor)
	for _, Title in Favor.Targets do
		QuestService:RemoveTarget(Favor.Player, Title)
	end
	table.clear(Favor.Targets)
end

-- The ronin leaves with its favor, unless it was already dealt with.
local function ReleaseRonin(Favor: Favor)
	local Mob = Favor.Mob
	if Mob then
		Favor.Mob = nil
		RoninCampService:SendOff(Mob)
	end
end

local function TakeLetter(Favor: Favor)
	if Favor.Data.Letter then
		NpcFavorService.Client.LetterChanged:Fire(Favor.Player, nil)
	end
end

-- Stops everything the favor runs and removes what it put in the world.
local function Teardown(Favor: Favor)
	for _, Connection in Favor.Connections do
		Connection:Disconnect()
	end
	table.clear(Favor.Connections)

	for _, Thread in Favor.Threads do
		if coroutine.status(Thread) == "suspended" then
			task.cancel(Thread)
		end
	end
	table.clear(Favor.Threads)

	for _, Spawned in Favor.Spawned do
		Spawned:Destroy()
	end
	table.clear(Favor.Spawned)

	ReleaseRonin(Favor)
	RemoveTargets(Favor)
	TakeLetter(Favor)
	if Favor.Kind == "Ride" then
		NpcRideService:Stop(Favor.Npc, Favor.Player)
	end
end

local function IsCurrent(Favor: Favor): boolean
	local List = PlayerFavors[Favor.Player]
	return List ~= nil and List[Favor.Npc] == Favor
end

-- Ends the favor for good: nothing more to say about it.
local function Clear(Favor: Favor, Completed: boolean)
	Teardown(Favor)
	if Favor.State ~= "Failed" or Completed then
		ObjectiveService:ClearObjective(Favor.Player, Favor.ObjectiveName, Completed)
	end

	local List = PlayerFavors[Favor.Player]
	if List and List[Favor.Npc] == Favor then
		List[Favor.Npc] = nil
	end
end

local function SetReady(Favor: Favor)
	if not IsCurrent(Favor) or Favor.State ~= "Active" then
		return
	end

	Favor.State = "Ready"
	RemoveTargets(Favor)
	local Name = NpcChatterService:GetName(Favor.Npc) or "the villager"
	ShowObjective(Favor, `Return to {Name}`, 1, 0)
	AddTarget(Favor, Name, Favor.Npc)
end

-- The favor can no longer be done; it waits for the NPC to hear of it (Dismiss).
local function SetFailed(Favor: Favor, Reason: string)
	if not IsCurrent(Favor) or Favor.State == "Failed" then
		return
	end

	Favor.State = "Failed"
	Teardown(Favor)
	ObjectiveService:ClearObjective(Favor.Player, Favor.ObjectiveName, false)
	AlertService:AlertPlayer(Favor.Player, Reason, "Error")
end

-- Item favors are Ready whenever the player carries enough.
local function RefreshItems(Favor: Favor)
	local Data = Favor.Data
	local Count = Data.Count :: number
	local Held = math.min(CountHeld(Favor.Player, Data.Items :: { string }), Count)
	ShowObjective(Favor, Data.Objective, Count, Held)

	local Name = NpcChatterService:GetName(Favor.Npc) or "the villager"
	local Marked = table.find(Favor.Targets, Name) ~= nil
	if Held >= Count and not Marked then
		AddTarget(Favor, Name, Favor.Npc)
	elseif Held < Count and Marked then
		RemoveTargets(Favor)
	end
end

-- Beaten by the player or talked into leaving: done. Beaten by someone else, or gone: failed.
local function OnRoninSettled(Favor: Favor, Outcome: string)
	Favor.Mob = nil
	if Favor.State ~= "Active" then
		return
	end

	if Outcome == "Left" or Outcome == "Beaten" then
		SetReady(Favor)
	elseif Outcome == "Taken" then
		SetFailed(Favor, "Someone else dealt with the ronin.")
	else
		SetFailed(Favor, "The ronin has moved on.")
	end
end

local function StartRonin(Favor: Favor): boolean
	local Data = Favor.Data
	local Position = Data.Position :: Vector3
	local Village = NpcChatterService:GetVillage(Favor.Npc)
	local Facing = Flat(Favor.Npc:GetPivot().Position - Position)
	local Frame = if Facing.Magnitude > 0.1
		then CFrame.lookAlong(Position + Vector3.yAxis * 3, Facing)
		else CFrame.new(Position + Vector3.yAxis * 3)
	local Mob = if Village
		then RoninCampService:Spawn(Village, Frame, Favor.Player, function(Outcome: string)
			OnRoninSettled(Favor, Outcome)
		end)
		else nil
	if not Mob then
		return false
	end

	Favor.Mob = Mob
	AddTarget(Favor, "Ronin", Mob)
	ShowObjective(Favor, Data.Objective, 1, 0)

	table.insert(Favor.Threads, task.delay(RoninMinutes * 60, function()
		if IsCurrent(Favor) and Favor.State == "Active" then
			SetFailed(Favor, "The ronin has moved on.")
		end
	end))
	return true
end

local function StartLostItem(Favor: Favor): boolean
	local Data = Favor.Data
	local Position = Data.Position :: Vector3
	local Vase = Pick(ReplicatedStorage.Assets.Models.Vases:GetChildren()):Clone() :: Model
	local Root = Vase.PrimaryPart
	if not Root then
		Vase:Destroy()
		return false
	end

	Vase:PivotTo(CFrame.new(Position + Vector3.yAxis * Root.Size.Y / 2) * CFrame.Angles(0, Rolls:NextNumber(0, math.pi * 2), 0))
	local Prompt = Instance.new("ProximityPrompt")
	Prompt.ActionText = "Pick lost item"
	Prompt.ObjectText = Data.Values.Item
	Prompt.RequiresLineOfSight = false
	Prompt.HoldDuration = 0
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.Parent = Root
	Vase.Parent = workspace
	table.insert(Favor.Spawned, Vase)

	Prompt.Triggered:Connect(function(Player: Player)
		local Character = Player.Character
		if Player ~= Favor.Player or not Character or not LayerService:CanInteract(Player, Prompt) then
			return
		end
		if (Character:GetPivot().Position - Root.Position).Magnitude > Prompt.MaxActivationDistance + 5 then
			return
		end

		Vase:Destroy()
		ObjectiveService:UpdateProgress(Player, Favor.ObjectiveName, 1, 1)
		SetReady(Favor)
	end)

	-- Only roughly where to look; the jar itself has to be found.
	local Angle = Rolls:NextNumber(0, math.pi * 2)
	local Offset = Vector3.new(math.cos(Angle), 0, math.sin(Angle)) * Rolls:NextNumber(8, 18)
	AddTargetAt(Favor, "Search here", Position + Offset + Vector3.yAxis * 4)
	ShowObjective(Favor, Data.Objective, 1, 0)
	return true
end

local function WriteLetter(Favor: Favor, Letter: Letters.Letter): ReadableLetter
	local Parts = { Recipient = "To {Recipient}", Message = Letter.Message, Signature = "{N}" }
	return NpcSpeechService:WriteLetter(Favor.Npc, Favor.Player, Parts, GetValues(Favor.Npc, Favor.Data))
end

local function Deliver(Favor: Favor, Recipient: Model)
	local Letter = Favor.Data.Letter :: Letters.Letter
	TakeLetter(Favor)
	NpcSpeechService:Say(Recipient, Letter.Reply, nil, true, nil, GetValues(Favor.Npc, Favor.Data))
	SetReady(Favor)
end

local function CheckArrival(Favor: Favor)
	local Character = Favor.Player.Character
	local Root = Character and Character.PrimaryPart
	local Recipient = Favor.Data.Recipient
	if not Root or not Recipient or not IsAlive(Recipient) then
		return
	end

	local Offset = Root.Position - Recipient:GetPivot().Position
	if Flat(Offset).Magnitude <= ArriveRadius and math.abs(Offset.Y) <= ArriveHeight then
		Deliver(Favor, Recipient)
	end
end

local function DeliveryTick()
	local Any = false
	for _, List in PlayerFavors do
		for _, Favor in List do
			if Favor.Kind == "Delivery" and Favor.State == "Active" then
				Any = true
				CheckArrival(Favor)
			end
		end
	end

	if Any then
		task.delay(TickSeconds, DeliveryTick)
	else
		DeliveryTicking = false
	end
end

local function StartDelivery(Favor: Favor): boolean
	local Data = Favor.Data
	local Recipient = Data.Recipient
	local Letter = Data.Letter
	if not Recipient or not Letter or not IsAlive(Recipient) then
		return false
	end

	RememberErrand(Favor.Player, Letter)
	ShowObjective(Favor, Data.Objective, 1, 0)
	-- Not just the name: a quest may already have a target on the same person.
	AddTarget(Favor, `Letter to {Data.Values.Recipient}`, Recipient)
	NpcFavorService.Client.LetterChanged:Fire(Favor.Player, WriteLetter(Favor, Letter))

	table.insert(Favor.Connections, Recipient.Destroying:Connect(function()
		if Favor.State == "Active" then
			SetFailed(Favor, `{Data.Values.Recipient} can no longer receive the letter.`)
		end
	end))

	if not DeliveryTicking then
		DeliveryTicking = true
		task.delay(TickSeconds, DeliveryTick)
	end
	return true
end

local function StartFox(Favor: Favor): boolean
	ShowObjective(Favor, Favor.Data.Objective, 1, 0)
	return true
end

local function StartItems(Favor: Favor): boolean
	RefreshItems(Favor)
	return true
end

local function Reward(Favor: Favor)
	local Player = Favor.Player
	TetsuService:AddTetsu(Player, Favor.Data.Reward)

	local Job = NpcChatterService:GetJob(Favor.Npc)
	local Gift = Job and JobGifts[Job]
	local Items = Favor.Data.Items
	if Gift and Rolls:NextNumber() < GiftChance and not (Items and table.find(Items, Gift.Item)) then
		local Item = ItemService:CreateItem(Gift.Item, Gift.Count)
		if Item then
			InventoryService:GiveItemToPlayer(Player, Item)
		end
	end
end

-- The favor is done: the player gets what it is worth.
local function Pay(Favor: Favor)
	Reward(Favor)
	Clear(Favor, true)
	CompletedEvent:Fire(Favor.Npc, Favor.Player, Favor.Kind)
end

local function StartRide(Favor: Favor): boolean
	local Data = Favor.Data
	local Host = Data.Recipient
	local Ride = Data.Ride
	if not Host or not Ride then
		return false
	end

	local Started = NpcRideService:Start(Favor.Npc, Favor.Player, Host, {
		Ride = Ride,
		Values = Data.Values,
		OnArrived = function()
			if IsCurrent(Favor) and Favor.State == "Active" then
				Pay(Favor)
			end
		end,
		OnFailed = function()
			SetFailed(Favor, `{NpcChatterService:GetName(Favor.Npc) or "The villager"} had to turn back.`)
		end,
	})
	if not Started then
		return false
	end

	RememberErrand(Favor.Player, Ride)
	ShowObjective(Favor, Data.Objective, 1, 0)
	AddTarget(Favor, `Ride to {Data.Values.Recipient}`, Host)
	return true
end

local Starters: { [string]: (Favor) -> boolean } = {
	Fish = StartItems,
	Wood = StartItems,
	Medicine = StartItems,
	Fox = StartFox,
	Ronin = StartRonin,
	LostItem = StartLostItem,
	Delivery = StartDelivery,
	Ride = StartRide,
}

-- When a favor's NPC dies or disappears, its favors with every player end.
local function ClearNpc(Npc: Model)
	for Player, List in PlayerFavors do
		local Favor = List[Npc]
		if Favor then
			local Name = NpcChatterService:GetName(Npc) or "The villager"
			Clear(Favor, false)
			AlertService:AlertPlayer(Player, `{Name} is gone. The favor no longer matters.`, "Error")
		end
	end
	WatchedNpcs[Npc] = nil
end

local function WatchNpc(Npc: Model)
	if WatchedNpcs[Npc] then
		return
	end

	WatchedNpcs[Npc] = true
	Npc.Destroying:Connect(function()
		ClearNpc(Npc)
	end)
	Npc:GetAttributeChangedSignal("Died"):Connect(function()
		if Npc:GetAttribute("Died") then
			ClearNpc(Npc)
		end
	end)
end

-- Takes the favor's items from the player; false when they do not carry enough.
local function TakeItems(Favor: Favor): boolean
	local Data = Favor.Data
	local Items = Data.Items :: { string }
	local Needed = Data.Count :: number
	if CountHeld(Favor.Player, Items) < Needed then
		return false
	end

	for _, Name in Items do
		if Needed <= 0 then
			break
		end

		local Item = InventoryService:GetPlayerItemByName(Favor.Player, Name)
		local Held = if Item then Item.Stack or 0 else 0
		if Held > 0 then
			Needed -= InventoryService:RemoveItemFromPlayer(Favor.Player, Name, math.min(Held, Needed))
		end
	end
	return Needed <= 0
end

local function GetFavor(Npc: Model, Player: Player): Favor?
	local List = PlayerFavors[Player]
	return if List then List[Npc] else nil
end

-- Whether the player can take one more favor on.
function NpcFavorService:HasRoom(Player: Player): boolean
	return CountActive(Player) < MaxActive
end

-- Something the NPC could ask of the player right now, or nil when nothing fits: it already has a
-- favor going with them, the player already has another, or the world has nothing to offer. Hook is the kind the
-- conversation leans toward ("Fish", "Wood", "Fox", "Ronin", "LostItem", "Delivery", "Medicine", "Ride").
function NpcFavorService:MakeOffer(Npc: Model, Player: Player, Hook: string?): Offer?
	if not NpcChatterService:IsMember(Npc) or not IsAlive(Npc) or Player.Parent ~= Players then
		return nil
	end
	if GetFavor(Npc, Player) or CountActive(Player) >= MaxActive then
		return nil
	end

	local Kind, Data = Build(Npc, Player, Hook)
	if not Kind or not Data then
		return nil
	end

	local Ask = DrawAsk(Kind, Npc, Data)
	if #Ask == 0 then
		return nil
	end

	local Offer: Offer = { Kind = Kind, Ask = Ask, Data = Data }
	local Pending = PendingOffers[Player]
	if not Pending then
		Pending = setmetatable({}, { __mode = "k" }) :: any
		PendingOffers[Player] = Pending
	end
	Pending[Npc] = Offer
	return Offer
end

-- Starts an offer MakeOffer made: shows its objective and tracks it. Returns what the NPC says, or nil
-- when the offer is stale or can no longer be started.
function NpcFavorService:Accept(Npc: Model, Player: Player, Offer: Offer): Text?
	local Pending = PendingOffers[Player]
	if not Pending or Pending[Npc] ~= Offer or not IsAlive(Npc) then
		return nil
	end
	Pending[Npc] = nil
	if GetFavor(Npc, Player) or CountActive(Player) >= MaxActive then
		return nil
	end

	local Favor: Favor = {
		Id = HttpService:GenerateGUID(false):sub(1, 8),
		Kind = Offer.Kind,
		Npc = Npc,
		Player = Player,
		State = "Active",
		Data = Offer.Data,
		ObjectiveName = "",
		Targets = {},
		Connections = {},
		Threads = {},
		Spawned = {},
		Mob = nil,
	}
	Favor.ObjectiveName = `NpcFavor_{Favor.Id}`
	GetFavors(Player)[Npc] = Favor

	if not Starters[Favor.Kind](Favor) then
		Clear(Favor, false)
		return nil
	end

	WatchNpc(Npc)
	return DrawText(Favors.Kinds[Favor.Kind].Accept, Npc, Favor.Data)
end

-- "None", "Active", "Ready" (Complete will hand it in) or "Failed" (waiting for Dismiss).
function NpcFavorService:GetState(Npc: Model, Player: Player): State
	local Favor = GetFavor(Npc, Player)
	if not Favor then
		return "None"
	end

	if Favor.State == "Active" and IsItemFavor(Favor) and CountHeld(Player, Favor.Data.Items :: { string }) >= (Favor.Data.Count :: number) then
		return "Ready"
	end
	return Favor.State
end

function NpcFavorService:GetKind(Npc: Model, Player: Player): string?
	local Favor = GetFavor(Npc, Player)
	return if Favor then Favor.Kind else nil
end

-- The NPC asks how the favor is going, whatever came of it.
function NpcFavorService:Check(Npc: Model, Player: Player): Text?
	local Favor = GetFavor(Npc, Player)
	return if Favor then DrawText(Favors.Kinds[Favor.Kind].Check, Npc, Favor.Data) else nil
end

-- What the NPC asked for, for a player who forgot.
function NpcFavorService:Recall(Npc: Model, Player: Player): Text?
	local Favor = GetFavor(Npc, Player)
	return if Favor then DrawText(Favors.Kinds[Favor.Kind].Recall, Npc, Favor.Data) else nil
end

-- The NPC's answer to "where?" or "how?" while the favor is going.
function NpcFavorService:Hint(Npc: Model, Player: Player): Text?
	local Favor = GetFavor(Npc, Player)
	if not Favor or Favor.State == "Failed" then
		return nil
	end

	-- The ronin may have wandered, and an NPC on a ride is somewhere else by now.
	local Place = Favor.Mob or Favor.Data.Recipient
	if Place and Place.Parent then
		Favor.Data.Values.Direction = Compass.GetDirection(Npc:GetPivot().Position, Place:GetPivot().Position)
	end
	return DrawText(Favors.Kinds[Favor.Kind].Hint, Npc, Favor.Data)
end

-- Hands in a Ready favor (an item favor whenever the player carries the items): takes the items, pays
-- the player, fires Completed and returns the NPC's thanks. Nil when there is nothing to hand in.
function NpcFavorService:Complete(Npc: Model, Player: Player): Text?
	local Favor = GetFavor(Npc, Player)
	if not Favor or Favor.State == "Failed" then
		return nil
	end

	if IsItemFavor(Favor) then
		if not TakeItems(Favor) then
			return nil
		end
	elseif Favor.State ~= "Ready" then
		return nil
	end

	local Thanks = DrawText(Favors.Kinds[Favor.Kind].Thanks, Npc, Favor.Data)
	Pay(Favor)
	return Thanks
end

-- Ends a Failed favor once the NPC hears of it, or one the player gives up. Returns what the NPC says.
function NpcFavorService:Dismiss(Npc: Model, Player: Player): Text?
	local Favor = GetFavor(Npc, Player)
	if not Favor then
		return nil
	end

	local Kind = Favors.Kinds[Favor.Kind]
	local Line = DrawText(if Favor.State == "Failed" then Kind.Failed else Kind.GiveUp, Npc, Favor.Data)
	Clear(Favor, false)
	return Line
end

local function OnAnimalKilled(Species: string?, Attacker: Model?)
	local Player = Attacker and Players:GetPlayerFromCharacter(Attacker)
	if Species ~= "Fox" or not Player then
		return
	end

	for _, Favor in GetFavors(Player) do
		if Favor.Kind == "Fox" and Favor.State == "Active" then
			ObjectiveService:UpdateProgress(Player, Favor.ObjectiveName, 1, 1)
			SetReady(Favor)
		end
	end
end

local function OnInventoryChanged(Player: Player)
	local List = PlayerFavors[Player]
	for _, Favor in List or {} do
		if Favor.State == "Active" and IsItemFavor(Favor) then
			RefreshItems(Favor)
		end
	end
end

local function OnPlayerRemoving(Player: Player)
	for _, Favor in PlayerFavors[Player] or {} do
		Teardown(Favor)
	end
	PlayerFavors[Player] = nil
	PendingOffers[Player] = nil
	KnownErrands[Player] = nil
end

function NpcFavorService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	AnimalService = Knit.GetService("AnimalService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	LayerService = Knit.GetService("LayerService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcRideService = Knit.GetService("NpcRideService")
	NpcRoutineService = Knit.GetService("NpcRoutineService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	ObjectiveService = Knit.GetService("ObjectiveService")
	QuestService = Knit.GetService("QuestService")
	RoninCampService = Knit.GetService("RoninCampService")
	TetsuService = Knit.GetService("TetsuService")
end

function NpcFavorService.KnitStart()
	AnimalService.Killed:Connect(OnAnimalKilled)
	InventoryService.Changed:Connect(OnInventoryChanged)
	Players.PlayerRemoving:Connect(OnPlayerRemoving)
end

return NpcFavorService
