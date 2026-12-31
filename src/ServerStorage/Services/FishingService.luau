local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local FishingMinigame = require(ReplicatedStorage.Shared.FishingMinigame)
local FishingRodRig = require(ReplicatedStorage.Shared.Utils.FishingRodRig)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

-- Owns each player's fishing session: where the bobber landed, when a fish bites, which fish it
-- is and whether the submitted inputs caught it.
-- Characters carry the replicated state so every client can draw bobbers and lines:
--   Fishing (boolean) locks movement, FishingPhase is the current Phase, FishingBobber is a Vector3.
local FishingService = Knit.CreateService({
	Name = "FishingService",
	Client = {
		SubmitReel = Knit.CreateSignal(),
		CatchResult = Knit.CreateSignal(),
	},
})

-- Fires with the player and the fish's name when they land one.
local Caught = Instance.new("BindableEvent")
FishingService.Caught = Caught.Event

type Session = {
	Character: Model,
	Token: number,
	Phase: FishingConfig.Phase,
	Fish: FishingConfig.Fish?,
	Seed: number?,
	ReelStartedAt: number,
	Connections: { RBXScriptConnection },
}

export type ReelResult = "Hooked" | "ReeledIn" | "None"
type Hook = { Name: string, Token: number, Seed: number }

local BLOCKING_ATTRIBUTES = { "Died", "Downed", "Ragdoll", "Mounted", "Carried", "PostureBreak", "InCell", "InLabor" }
local STOP_ATTRIBUTES = { "Died", "Downed", "Ragdoll", "Mounted", "Carried", "InWater" }

local Sessions: { [Player]: Session } = {}
local NextToken = 0
local Rng = Random.new()
local InventoryService
local ItemService
local RenderService
local ToolService

local WaterParams = RaycastParams.new()
WaterParams.FilterType = Enum.RaycastFilterType.Exclude
WaterParams.IgnoreWater = false

local function GetRod(Character: Model): Tool?
	local Tool = Character:FindFirstChildWhichIsA("Tool")

	return if Tool and Tool.Name == FishingConfig.ToolName then Tool else nil
end

local function CanFish(Character: Model): boolean
	for _, Attribute in BLOCKING_ATTRIBUTES do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	return GetRod(Character) ~= nil and not Water.BlocksActions(Character)
end

local function SetPhase(Session: Session, Phase: FishingConfig.Phase)
	Session.Phase = Phase
	Session.Character:SetAttribute("FishingPhase", Phase)
end

-- Finds the water surface below a point, from Terrain water or the animated ocean.
local function FindWaterSurface(Character: Model, Position: Vector3): Vector3?
	local Excluded: { Instance } = { Character }
	local Entities = workspace:FindFirstChild("Entity")
	if Entities then
		table.insert(Excluded, Entities)
	end
	WaterParams.FilterDescendantsInstances = Excluded

	local Depth = FishingConfig.Cast.WaterSearchDepth
	local Hit = workspace:Raycast(Position, -Vector3.yAxis * Depth, WaterParams)
	if Hit and Hit.Material == Enum.Material.Water then
		return Hit.Position
	end

	local WaveY = Water.GetWaveSurfaceY(Position, Depth, Hit)
	return if WaveY then Vector3.new(Position.X, WaveY, Position.Z) else nil
end

local function PickFish(): FishingConfig.Fish
	local Total = 0
	for _, Fish in FishingConfig.Fish do
		Total += Fish.Weight
	end

	local Roll = Rng:NextNumber(0, Total)
	for _, Fish in FishingConfig.Fish do
		Roll -= Fish.Weight
		if Roll <= 0 then
			return Fish
		end
	end

	return FishingConfig.Fish[1]
end

function FishingService:Stop(Player: Player)
	local Session = Sessions[Player]
	if not Session then
		return
	end

	Sessions[Player] = nil
	for _, Connection in Session.Connections do
		Connection:Disconnect()
	end

	local Character = Session.Character
	Character:SetAttribute("Fishing", nil)
	Character:SetAttribute("FishingPhase", nil)
	Character:SetAttribute("FishingBobber", nil)
end

local function IsCurrent(Player: Player, Session: Session): boolean
	return Sessions[Player] == Session
end

-- Waits a random time, then lets a fish bite. A bite left unhooked swims off and the wait restarts.
local function ScheduleBite(Player: Player, Session: Session, ExtraDelay: number)
	NextToken += 1
	local Token = NextToken
	Session.Token = Token

	local Wait = Rng:NextNumber(FishingConfig.Bite.MinWait, FishingConfig.Bite.MaxWait) + ExtraDelay
	task.delay(Wait, function()
		if not IsCurrent(Player, Session) or Session.Token ~= Token or Session.Phase ~= "Waiting" then
			return
		end

		SetPhase(Session, "Bite")
		task.delay(FishingConfig.Bite.HookWindow, function()
			if IsCurrent(Player, Session) and Session.Token == Token and Session.Phase == "Bite" then
				SetPhase(Session, "Waiting")
				ScheduleBite(Player, Session, 0)
			end
		end)
	end)
end

local function WatchCharacter(Player: Player, Session: Session)
	local Character = Session.Character
	local function StopNow()
		FishingService:Stop(Player)
	end

	table.insert(Session.Connections, Character.ChildRemoved:Connect(function(Child: Instance)
		if Child:IsA("Tool") and Child.Name == FishingConfig.ToolName then
			StopNow()
		end
	end))
	table.insert(Session.Connections, Character.AncestryChanged:Connect(function()
		if not Character:IsDescendantOf(workspace) then
			StopNow()
		end
	end))
	for _, Attribute in STOP_ATTRIBUTES do
		table.insert(Session.Connections, Character:GetAttributeChangedSignal(Attribute):Connect(function()
			if Character:GetAttribute(Attribute) then
				StopNow()
			end
		end))
	end
end

-- Throws the bobber in front of the player. Power (0-1) sets the distance.
function FishingService:Cast(Player: Player, Power: number): (boolean, string?)
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	if not Character or not Root or Sessions[Player] or not CanFish(Character) then
		return false, "Busy"
	end
	if typeof(Power) ~= "number" or Power ~= Power then
		return false, "Invalid"
	end

	local Settings = FishingConfig.Cast
	local Distance = Settings.MinDistance + (Settings.MaxDistance - Settings.MinDistance) * math.clamp(Power, 0, 1)
	local Forward = Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if Forward.Magnitude < 0.01 then
		return false, "Invalid"
	end
	local Landing = Root.Position + Forward.Unit * Distance + Vector3.yAxis * 4

	local Surface = FindWaterSurface(Character, Landing)
	if not Surface then
		return false, "NoWater"
	end

	local Session: Session = {
		Character = Character,
		Token = 0,
		Phase = "Waiting",
		Fish = nil,
		ReelStartedAt = 0,
		Connections = {},
	}
	Sessions[Player] = Session
	Character:SetAttribute("Fishing", true)
	Character:SetAttribute("FishingBobber", Surface)
	SetPhase(Session, "Waiting")
	WatchCharacter(Player, Session)
	ScheduleBite(Player, Session, Settings.LandDelay)

	return true, nil
end

-- The use button while the bobber is out: hooks a biting fish, otherwise reels the line back in.
function FishingService:Reel(Player: Player): (ReelResult, Hook?)
	local Session = Sessions[Player]
	if not Session then
		return "None", nil
	end

	if Session.Phase == "Bite" then
		local Fish = PickFish()
		local Seed = Rng:NextInteger(1, 2 ^ 31 - 1)
		Session.Fish = Fish
		Session.Seed = Seed
		Session.ReelStartedAt = os.clock()
		SetPhase(Session, "Reeling")

		local Token = Session.Token
		task.delay(FishingConfig.MinigameTimeout, function()
			if IsCurrent(Player, Session) and Session.Token == Token and Session.Phase == "Reeling" then
				self:Stop(Player)
			end
		end)

		return "Hooked", { Name = Fish.Name, Seed = Seed, Token = Token }
	elseif Session.Phase == "Waiting" then
		self:Stop(Player)
		return "ReeledIn", nil
	end

	return "None", nil
end

function FishingService:Finish(
	Player: Player,
	Token: number,
	FirstHolding: unknown,
	Runs: unknown
): (FishingMinigame.CatchOutcome, string?)
	local Session = Sessions[Player]
	if not Session or Session.Phase ~= "Reeling" or Session.Token ~= Token then
		return "Escaped", nil
	end

	local Elapsed = os.clock() - Session.ReelStartedAt
	local Surface = Session.Character:GetAttribute("FishingBobber")
	self:Stop(Player)

	local Fish, Seed = Session.Fish, Session.Seed
	if
		not Fish
		or not Seed
		or Elapsed > FishingConfig.MinigameTimeout
		or Player.Character ~= Session.Character
		or not CanFish(Session.Character)
	then
		return "Escaped", nil
	end
	if FishingMinigame.Replay(Fish, Seed, FirstHolding, Runs, Elapsed) ~= "Caught" then
		return "Escaped", nil
	end

	local Item = ItemService:CreateItem(Fish.Name, 1)
	if not Item then
		return "Escaped", nil
	end

	local DisplayName = ItemService:GetItemData(Fish.Name).DisplayName
	local Character = Session.Character
	local Rod = GetRod(Character)
	local AmountAdded, StackId = InventoryService:GiveItemToPlayer(Player, Item)
	Caught:Fire(Player, DisplayName)
	if AmountAdded == 1 and typeof(Surface) == "Vector3" and Player.Character == Session.Character then
		RenderService:RenderNearby("Misc", "FishingCatch", {
			Character = Session.Character,
			FishName = Fish.Name,
			Surface = Surface,
		}, Surface)
	end

	if AmountAdded == 1 and StackId and Rod and Rod.Parent == Character then
		local Switched = false
		local Connection = Rod.Unequipped:Once(function()
			Switched = true
		end)
		task.delay(FishingConfig.CatchDisplayTime, function()
			Connection:Disconnect()
			if not Switched and Player.Character == Character and GetRod(Character) == Rod
				and not Sessions[Player] and CanFish(Character) then
				ToolService:EquipInventoryStack(Player, StackId)
			end
		end)
	end

	return if AmountAdded == 1 then "Caught" else "InventoryFull", DisplayName
end

function FishingService.Client:Cast(Player: Player, Power: number): (boolean, string?)
	return self.Server:Cast(Player, Power)
end

function FishingService.Client:Reel(Player: Player): (ReelResult, Hook?)
	return self.Server:Reel(Player)
end

function FishingService.Client:Stop(Player: Player)
	self.Server:Stop(Player)
end

local function WatchRodEquip(Character: Model)
	Character.ChildAdded:Connect(function(Child: Instance)
		if Child:IsA("Tool") and Child.Name == FishingConfig.ToolName then
			FishingRodRig.Attach(Character, Child)
		end
	end)
	Character.ChildRemoved:Connect(function(Child: Instance)
		if Child:IsA("Tool") and Child.Name == FishingConfig.ToolName then
			FishingRodRig.Detach(Character, Child)
		end
	end)

	local Rod = GetRod(Character)
	if Rod then
		FishingRodRig.Attach(Character, Rod)
	end
end

local function WatchPlayer(Player: Player)
	Player.CharacterAdded:Connect(WatchRodEquip)
	if Player.Character then
		WatchRodEquip(Player.Character)
	end
end

function FishingService.KnitInit()
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	RenderService = Knit.GetService("RenderService")
	ToolService = Knit.GetService("ToolService")
end

function FishingService.KnitStart()
	FishingService.Client.SubmitReel:Connect(function(Player: Player, Token: unknown, FirstHolding: unknown, Runs: unknown)
		if typeof(Token) == "number" then
			local Outcome, Name = FishingService:Finish(Player, Token, FirstHolding, Runs)
			FishingService.Client.CatchResult:Fire(Player, Token, Outcome, Name)
		end
	end)

	Players.PlayerAdded:Connect(WatchPlayer)
	for _, Player in Players:GetPlayers() do
		WatchPlayer(Player)
	end

	Players.PlayerRemoving:Connect(function(Player: Player)
		FishingService:Stop(Player)
	end)
end

return FishingService
