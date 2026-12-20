local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Lines = require(ServerStorage.Services.Services.NpcSpeechService.Lines)
local Villages = require(ServerStorage.Services.Services.WanderingNpcService.Villages)

-- The single place NPC speech bubbles come from. Every NPC keeps a short gap between any two
-- things it says and a cooldown per category. A line is drawn among those that fit the weather,
-- season and time of day, leaving out the ones the category used most recently.
local NpcSpeechService = Knit.CreateService({
	Name = "NpcSpeechService",
	Client = { Speak = Knit.CreateSignal() },
})

export type Values = { [string]: string }
export type Condition = Lines.Condition
export type Context = {
	Weather: string,
	Season: string,
	Time: string,
}

local MinimumGap = 2.5
local DefaultRadius = 80

local LastSpoken: { [Model]: number } = {}
local CategoryTimes: { [Model]: { [string]: number } } = {}
local CrowdTimes: { [string]: number } = {}
local RecentPicks: { [string]: { number } } = {}
local Picker = Random.new()

local LayerService
local WeatherService

local function Forget(Npc: Model)
	LastSpoken[Npc] = nil
	CategoryTimes[Npc] = nil
end

local function Track(Npc: Model)
	if LastSpoken[Npc] ~= nil then
		return
	end

	LastSpoken[Npc] = -math.huge
	CategoryTimes[Npc] = {}
	Npc.Destroying:Connect(function()
		Forget(Npc)
	end)
end

local function GetTimeOfDay(): string
	local Hour = Lighting.ClockTime
	if Hour >= 5 and Hour < 11 then
		return "Morning"
	elseif Hour >= 11 and Hour < 17 then
		return "Day"
	elseif Hour >= 17 and Hour < 20 then
		return "Evening"
	end
	return "Night"
end

local function Allows(Options: { string }?, Value: string): boolean
	return Options == nil or table.find(Options, Value) ~= nil
end

local function GetEntry(Entry: Lines.Entry): (string, Condition?)
	if typeof(Entry) == "string" then
		return Entry, nil
	end
	return Entry.Text, Entry.When
end

-- A line of the category that fits the moment, avoiding the last half of the lines it fits.
local function Draw(Name: string, Category: Lines.Category, Context: Context): string?
	local Fitting: { number } = {}
	for Index, Entry in Category.Lines do
		local _, When = GetEntry(Entry)
		if NpcSpeechService:Fits(When, Context) then
			table.insert(Fitting, Index)
		end
	end
	if #Fitting == 0 then
		return nil
	end

	local Recent = RecentPicks[Name] or {}
	RecentPicks[Name] = Recent

	local Fresh: { number } = {}
	for _, Index in Fitting do
		if not table.find(Recent, Index) then
			table.insert(Fresh, Index)
		end
	end

	local Pool = if #Fresh > 0 then Fresh else Fitting
	local Index = Pool[Picker:NextInteger(1, #Pool)]
	table.insert(Recent, Index)
	while #Recent > math.max(1, math.floor(#Fitting / 2)) do
		table.remove(Recent, 1)
	end

	return (GetEntry(Category.Lines[Index]))
end

local function GetVillageName(Npc: Model): string
	local Village = Villages[Npc:GetAttribute("NodeLocation") :: string]
	return if Village then Village.DisplayName else "the village"
end

-- The weather, season and time of day NPC lines are chosen for.
function NpcSpeechService:GetContext(): Context
	return {
		Weather = WeatherService:GetWeather(),
		Season = workspace:GetAttribute("Season") or "Spring",
		Time = GetTimeOfDay(),
	}
end

-- True when a line or conversation that asks for When fits Context; no When fits everything.
function NpcSpeechService:Fits(When: Condition?, Context: Context): boolean
	if not When then
		return true
	end

	return Allows(When.Weather, Context.Weather) and Allows(When.Season, Context.Season)
		and Allows(When.Time, Context.Time)
end

-- Replaces every {Key} of Text with its value; {Village} defaults to the NPC's own village.
function NpcSpeechService:Fill(Npc: Model, Text: string, Values: Values?): string
	return (Text:gsub("{([%w%.]+)}", function(Key: string): string?
		if Values and Values[Key] then
			return Values[Key]
		end
		if Key == "Village" then
			return GetVillageName(Npc)
		end
		return nil
	end))
end

-- Shows Text above the NPC to every player near enough who can see it. False when the NPC spoke
-- less than MinimumGap ago, unless Urgent (a cry of pain or alarm cuts whatever it was saying).
function NpcSpeechService:Say(Npc: Model, Text: string, Radius: number?, Urgent: boolean?): boolean
	local Root = Npc.PrimaryPart
	if not Root or not Npc:IsDescendantOf(workspace) or Npc:GetAttribute("Died") then
		return false
	end

	Track(Npc)
	local Now = os.clock()
	if not Urgent and Now - LastSpoken[Npc] < MinimumGap then
		return false
	end
	LastSpoken[Npc] = Now

	local Range = Radius or DefaultRadius
	for _, Player in LayerService:GetObservers(Npc) do
		local Character = Player.Character
		if Character and (Character:GetPivot().Position - Root.Position).Magnitude <= Range then
			self.Client.Speak:Fire(Player, Npc, Text)
		end
	end

	return true
end

-- Seconds until the NPC may speak again (see MinimumGap).
function NpcSpeechService:GetWait(Npc: Model): number
	local Last = LastSpoken[Npc]
	return if Last then math.max(0, MinimumGap - (os.clock() - Last)) else 0
end

-- Says a line of the category unless the NPC, or anyone on the server, said one too recently.
-- A line of the category, filled in for the NPC but not said, for callers that say it themselves.
-- Ignores the category's cooldowns.
function NpcSpeechService:DrawLine(Npc: Model, Name: string, Values: Values?): string?
	local Category = Lines[Name]
	local Text = Category and Draw(Name, Category, self:GetContext())
	return if Text then self:Fill(Npc, Text, Values) else nil
end

function NpcSpeechService:SayLine(Npc: Model, Name: string, Values: Values?): boolean
	local Category = Lines[Name]
	if not Category then
		warn(string.format("[NpcSpeechService] Unknown line category %s", Name))
		return false
	end

	Track(Npc)
	local Now = os.clock()
	local Times = CategoryTimes[Npc]
	if Now - (Times[Name] or -math.huge) < Category.Cooldown
		or Now - (CrowdTimes[Name] or -math.huge) < Category.CrowdGap then
		return false
	end

	local Text = Draw(Name, Category, self:GetContext())
	if not Text or not self:Say(Npc, self:Fill(Npc, Text, Values), Category.Radius, Category.Urgent) then
		return false
	end

	Times[Name] = Now
	CrowdTimes[Name] = Now
	return true
end

function NpcSpeechService.KnitInit()
	LayerService = Knit.GetService("LayerService")
	WeatherService = Knit.GetService("WeatherService")
end

return NpcSpeechService
