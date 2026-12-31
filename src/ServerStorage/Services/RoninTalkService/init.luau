local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Dialogue = require(ServerStorage.Services.Services.RoninTalkService.Dialogue)

-- The conversation with a ronin met on the road, shown in the same box as the villagers' (NpcTalkController)
-- but with its own things to say (Dialogue): where it goes, what it saw on the way, why it fights. The player
-- can challenge it at any point, once. One that called out for a duel first wants an answer to that.
-- RoninService says who may talk to it and for how long, and runs the duel itself.
local RoninTalkService = Knit.CreateService({
	Name = "RoninTalkService",
	Client = {},
})

export type OptionInfo = { Id: string, Label: string }
-- What the player's talk box shows (NpcSocialService.FocusInfo).
export type TalkInfo = { Name: string, Title: string, Options: { OptionInfo }, Busy: boolean }
-- How a talk ended.
export type Outcome = "Duel" | "End"

type Talk = { Mob: Model, Challenged: boolean, Busy: boolean }

-- Topics on offer at a time, next to the duel and the farewell: the box has four buttons.
local TopicsShown = 2
local LineRadius = 50
local EndDelay = 0.8
local MetFlag = "RoadMet"
local DueledFlag = "Dueled"

local Talks: { [Player]: Talk } = {}
local Rolls = Random.new()

local LocalizationService
local NpcMemoryService
local NpcSpeechService

local function Pick(Lines: { string }): string
	return Lines[Rolls:NextInteger(1, #Lines)]
end

local function GetGroup(Player: Player, Mob: Model): { Model }
	return if Player.Character then { Mob, Player.Character } else { Mob }
end

local function WasTold(Mob: Model, Player: Player, Id: string): boolean
	return NpcMemoryService:WasTold(Mob, Player, Id) > 0
end

local function GetTopics(Mob: Model, Player: Player): { Dialogue.Topic }
	local Open: { Dialogue.Topic } = {}
	for _, Topic in Dialogue.Topics do
		local Ready = Topic.After == nil or WasTold(Mob, Player, Topic.After)
		if #Open < TopicsShown and Ready and not WasTold(Mob, Player, Topic.Id) then
			table.insert(Open, Topic)
		end
	end
	return Open
end

-- What the player can say now, by option id, in the order shown.
local function GetExchanges(Talk: Talk, Player: Player): { { Id: string, Exchange: Dialogue.Exchange } }
	if Talk.Challenged then
		return { { Id = "Accept", Exchange = Dialogue.Accept }, { Id = "Decline", Exchange = Dialogue.Decline } }
	end

	local Exchanges = {}
	for _, Topic in GetTopics(Talk.Mob, Player) do
		table.insert(Exchanges, { Id = Topic.Id, Exchange = Topic :: any })
	end
	if not NpcMemoryService:HasFlag(Talk.Mob, Player, DueledFlag) then
		table.insert(Exchanges, { Id = "Duel", Exchange = Dialogue.Duel })
	end
	table.insert(Exchanges, { Id = "Farewell", Exchange = Dialogue.Farewell })
	return Exchanges
end

local function MakeInfo(Talk: Talk, Player: Player): TalkInfo
	local Language = LocalizationService:GetLanguage(Player)
	local Options: { OptionInfo } = {}
	for _, Entry in GetExchanges(Talk, Player) do
		table.insert(Options, { Id = Entry.Id, Label = LocalizationService:Word(Language, Entry.Exchange.Label) })
	end

	return {
		Name = Talk.Mob:GetAttribute("DisplayName") :: string,
		Title = LocalizationService:Word(Language, "Ronin"),
		Options = if Talk.Busy then {} else Options,
		Busy = Talk.Busy,
	}
end

local function Greet(Mob: Model, Player: Player)
	local Lines = Dialogue.Greetings
	if NpcMemoryService:HasFlag(Mob, Player, DueledFlag) then
		Lines = Dialogue.GreetingsAfterDuel
	elseif NpcMemoryService:HasFlag(Mob, Player, MetFlag) then
		Lines = Dialogue.GreetingsAgain
	end

	NpcMemoryService:SetFlag(Mob, Player, MetFlag)
	NpcSpeechService:Say(Mob, Pick(Lines), LineRadius, nil, nil, nil, GetGroup(Player, Mob))
end

-- The ronin asks a passing player for a duel; that is what the talk is about once they turn to it.
function RoninTalkService:CallOut(Player: Player, Mob: Model)
	Talks[Player] = { Mob = Mob, Challenged = true, Busy = false }
	NpcMemoryService:SetFlag(Mob, Player, MetFlag)
	NpcSpeechService:Say(Mob, Pick(Dialogue.Challenges), LineRadius, nil, nil, nil, GetGroup(Player, Mob))
end

-- The player turned to the ronin: it greets them, unless they were already at it.
function RoninTalkService:Open(Player: Player, Mob: Model): TalkInfo
	local Talk = Talks[Player]
	if not Talk or Talk.Mob ~= Mob then
		Talk = { Mob = Mob, Challenged = false, Busy = false }
		Talks[Player] = Talk
		Greet(Mob, Player)
	end
	return MakeInfo(Talk, Player)
end

-- Both say their part. Returns what the box shows next, or how the talk ended; neither if it was cut short.
function RoninTalkService:Choose(Player: Player, Mob: Model, Id: string): (TalkInfo?, Outcome?)
	local Talk = Talks[Player]
	local Character = Player.Character
	if not Talk or Talk.Mob ~= Mob or Talk.Busy or not Character then
		return nil, nil
	end

	local Exchange: Dialogue.Exchange? = nil
	for _, Entry in GetExchanges(Talk, Player) do
		if Entry.Id == Id then
			Exchange = Entry.Exchange
		end
	end
	if not Exchange then
		return MakeInfo(Talk, Player), nil
	end

	local Group = { Mob, Character }
	Talk.Busy = true
	NpcSpeechService:Say(Character, Pick(Exchange.Player), LineRadius, nil, "Player", nil, Group)
	NpcSpeechService:WaitTurn(Group)
	if Talks[Player] ~= Talk then
		return nil, nil
	end

	if #Exchange.Replies > 0 then
		NpcSpeechService:Say(Mob, Pick(Exchange.Replies), LineRadius, nil, nil, nil, Group)
		task.wait(NpcSpeechService:GetWriteWait({ Mob }))
		if Talks[Player] ~= Talk then
			return nil, nil
		end
	end
	Talk.Busy = false

	local Duels = Id == "Accept" or Id == "Duel"
	if Duels or Id == "Decline" or Id == "Farewell" then
		task.wait(EndDelay)
		if Talks[Player] ~= Talk then
			return nil, nil
		end
		return nil, if Duels then "Duel" else "End"
	end

	NpcMemoryService:MarkTold(Mob, Player, Id)
	return MakeInfo(Talk, Player), nil
end

function RoninTalkService:Close(Player: Player)
	Talks[Player] = nil
end

function RoninTalkService.KnitInit()
	LocalizationService = Knit.GetService("LocalizationService")
	NpcMemoryService = Knit.GetService("NpcMemoryService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
end

function RoninTalkService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		Talks[Player] = nil
	end)
end

return RoninTalkService
