local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- What Kawashiri remembers of each player for his dialog (DialogService/Dialogs/Kawashiri): when they last
-- talked, and whether he asked them to look after Takehime. He also speaks up when a player watches the sea
-- by his side.
local KawashiriService = Knit.CreateService({
	Name = "KawashiriService",
	Client = {},
})

local FishingActivity = "Fishing"

-- How long a player has to be gone for him to greet them as someone who came back.
local ReturnSeconds = 10 * 60

local SeaRadius = 30
local SeaSeconds = 10
local SeaCooldown = 120
-- How closely the player has to look the same way he does, toward the water.
local SeaFacing = 0.7
local StillSpeed = 1
local StillWaterLine = "The water is very still today."
local SeaLines = {
	"Are you waiting for something?",
	"Don't expect him to answer.",
	StillWaterLine,
	"Look at the birds. They know when it is time to leave.",
	"The horizon lies. It looks close until you try to reach it.",
}

local LastTalks: { [Player]: number } = {}
local WatchingSince: { [Player]: number } = {}
local Unsaid: { string } = {}
local NextSeaLineAt = 0
local WatchingSea = false
local Rolls = Random.new()

local DataService
local NpcSpeechService
local WeatherService

local function IsFishing(Npc: Model): boolean
	return Npc:IsDescendantOf(workspace) and Npc:GetAttribute("RoutineActivity") == FishingActivity
end

local function IsWatchingSea(Npc: Model, Player: Player): boolean
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local NpcRoot = Npc.PrimaryPart
	if not Character or not Root or not NpcRoot or Character:GetAttribute("InDialog")
		or Character:GetAttribute("Died") or Character:GetAttribute("Downed") then
		return false
	end

	return (Root.Position - NpcRoot.Position).Magnitude <= SeaRadius
		and Root.AssemblyLinearVelocity.Magnitude <= StillSpeed
		and Root.CFrame.LookVector:Dot(NpcRoot.CFrame.LookVector) >= SeaFacing
end

-- Every line once, in a new order each round.
local function DrawSeaLine(): string
	if #Unsaid == 0 then
		Unsaid = table.clone(SeaLines)
		Rolls:Shuffle(Unsaid)
	end

	local Line = table.remove(Unsaid) :: string
	return if Line == StillWaterLine and WeatherService:IsRaining() then DrawSeaLine() else Line
end

local function UpdateWatcher(Npc: Model, Player: Player)
	if not IsWatchingSea(Npc, Player) then
		WatchingSince[Player] = nil
		return
	end

	local Now = os.clock()
	WatchingSince[Player] = WatchingSince[Player] or Now
	if Now - WatchingSince[Player] >= SeaSeconds and Now >= NextSeaLineAt then
		NextSeaLineAt = Now + SeaCooldown
		NpcSpeechService:Say(Npc, DrawSeaLine(), SeaRadius)
	end
end

-- Runs only while he is fishing.
local function WatchSea(Npc: Model)
	if WatchingSea or not IsFishing(Npc) then
		return
	end

	WatchingSea = true
	while IsFishing(Npc) do
		for _, Player in Players:GetPlayers() do
			UpdateWatcher(Npc, Player)
		end
		task.wait(1)
	end
	WatchingSea = false
	table.clear(WatchingSince)
end

function KawashiriService:RememberTalk(Player: Player)
	LastTalks[Player] = os.clock()

	local Data = DataService:GetData(Player)
	if Data then
		Data.NPCs.MetKawashiri = true
	end
end

-- Whether he already knows the player and hasn't talked to them for a while.
function KawashiriService:IsReturning(Player: Player): boolean
	local LastTalk = LastTalks[Player]
	if LastTalk then
		return os.clock() - LastTalk >= ReturnSeconds
	end

	local Data = DataService:GetData(Player)
	return Data ~= nil and (Data.NPCs.MetKawashiri == true or Data.FirstMission.Stage == "Complete")
end

function KawashiriService:RememberFavor(Player: Player)
	local Data = DataService:GetData(Player)
	if Data then
		Data.NPCs.AskedAboutTakehime = true
	end
end

-- Whether he already asked the player to look after Takehime.
function KawashiriService:HasAskedFavor(Player: Player): boolean
	local Data = DataService:GetData(Player)
	return Data ~= nil and Data.NPCs.AskedAboutTakehime == true
end

function KawashiriService.KnitInit()
	DataService = Knit.GetService("DataService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	WeatherService = Knit.GetService("WeatherService")
end

function KawashiriService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		LastTalks[Player] = nil
		WatchingSince[Player] = nil
	end)

	local Npcs = workspace:FindFirstChild("NPCs")
	local Npc = Npcs and Npcs:FindFirstChild("Kawashiri") :: Model?
	if Npc then
		Npc:GetAttributeChangedSignal("RoutineActivity"):Connect(function()
			WatchSea(Npc)
		end)
		task.spawn(WatchSea, Npc)
	end
end

return KawashiriService
