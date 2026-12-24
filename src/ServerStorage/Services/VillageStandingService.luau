local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Villages = require(ServerStorage.Services.Services.WanderingNpcService.Villages)

-- What happens in each village, and what the village as a whole thinks of each player during this
-- session (it is not saved). A deed earns Honor (favors, arrests, fair duels, gifts) or Infamy
-- (murder, assault, kicks), but only in the eyes of those who know of it: NpcNewsService keeps who
-- does and carries the word from one to the next. The village's standing is the average of its people,
-- so it shifts as the news gets around.
local VillageStandingService = Knit.CreateService({
	Name = "VillageStandingService",
	Client = {},
})

export type Standing = "Revered" | "Respected" | "Unknown" | "Distrusted" | "Infamous"

-- See NpcNewsService.
type Deed = {
	Id: number,
	Kind: string,
	UserId: number?,
	Npc: Model?,
	Values: { [string]: string },
	Time: number,
	Unrewarded: boolean?,
}

export type Effect = { Honor: number?, Infamy: number? }

-- Honor and Infamy each kind of deed earns in the village where it happened.
local DeedEffects: { [string]: Effect } = {
	Murder = { Infamy = 25 },
	Assault = { Infamy = 6 },
	Kick = { Infamy = 1 },
	DuelWon = { Honor = 3 },
	DuelLost = {},
	Arrest = { Honor = 4 },
	Favor = { Honor = 5 },
	-- Saving a villager from a robber.
	Rescue = { Honor = 10 },
	Deliver = { Honor = 2 },
	Gift = { Honor = 1 },
	Apology = { Infamy = -2 },
}

-- Trust a stranger of the village starts out with toward a player of each standing.
local Biases: { [Standing]: number } = {
	Revered = 25,
	Respected = 10,
	Unknown = 0,
	Distrusted = -10,
	Infamous = -30,
}

-- The same deed again this soon after (another blow of the same fight) counts only once.
local RepeatSeconds = 90
-- How far from a village's people something still counts as happening in that village.
local VillageReach = 260

-- The last deed of each village.
local LastDeeds: { [string]: Deed } = {}
-- The standing each player was last told they have in each village.
local Announced: { [Player]: { [string]: Standing } } = {}
local NextDeedId = 0

local AlertService
local NpcChatterService
local NpcNewsService

-- The standing Honor and Infamy add up to.
function VillageStandingService:ToStanding(Honor: number, Infamy: number): Standing
	local Net = Honor - Infamy * 1.5
	if Infamy >= 40 and Net <= -40 then
		return "Infamous"
	elseif Net <= -12 then
		return "Distrusted"
	elseif Net >= 60 then
		return "Revered"
	elseif Net >= 18 then
		return "Respected"
	end
	return "Unknown"
end

function VillageStandingService:ToBias(Standing: Standing): number
	return Biases[Standing]
end

function VillageStandingService:GetEffect(Kind: string): Effect
	return DeedEffects[Kind] or {}
end

local function GetDisplayName(Village: string): string
	local Info = (Villages :: any)[Village]
	return if Info and Info.DisplayName then Info.DisplayName else Village
end

-- Word of the player got further around the village: tells them once it thinks differently of them.
function VillageStandingService:Refresh(UserId: number, Village: string)
	local Player = Players:GetPlayerByUserId(UserId)
	if not Player then
		return
	end

	local Told = Announced[Player] or {}
	Announced[Player] = Told
	local Standing = self:GetStanding(Player, Village)
	if Standing ~= (Told[Village] or "Unknown") then
		Told[Village] = Standing
		AlertService:AlertPlayer(Player, string.format("%s now sees you as %s.", GetDisplayName(Village), Standing), "Default")
	end
end

-- How villagers say the player's name: the first word of it, without the digits and underscores
-- Roblox names carry ("Kenta_RBX99" is "Kenta").
function VillageStandingService:GetName(Player: Player): string
	local Name = Player.DisplayName
	local Word = Name:match("%u%l+") or Name:match("%a+")
	if not Word or #Word < 2 then
		return Name
	end
	return Word:sub(1, 1):upper() .. Word:sub(2):lower()
end

-- The player's standing in the village as a whole.
function VillageStandingService:GetStanding(Player: Player, Village: string): Standing
	return self:ToStanding(NpcNewsService:GetAverage(Player.UserId, Village))
end

-- The village whose people live closest to Position, if any live near enough.
function VillageStandingService:GetVillageAt(Position: Vector3): string?
	local Closest: string? = nil
	local Best = VillageReach
	for _, Npc in NpcChatterService:GetMembers() do
		local Distance = (Npc:GetPivot().Position - Position).Magnitude
		if Distance < Best then
			Best = Distance
			Closest = NpcChatterService:GetVillage(Npc)
		end
	end
	return Closest
end

-- Whether this is still the village's last deed going on (another blow of one fight, say).
local function IsRepeat(Last: Deed?, Kind: string, Player: Player?, Values: { [string]: string }): boolean
	if not Last or Last.Kind ~= Kind or Last.UserId ~= (if Player then Player.UserId else nil)
		or os.time() - Last.Time >= RepeatSeconds then
		return false
	end

	for _, Key in { "Victim", "Target", "Winner", "Loser" } do
		if Last.Values[Key] ~= Values[Key] then
			return false
		end
	end
	return true
end

-- Something happened at Scene: a village NPC it was done to or by, or a player's character. Player is
-- who did it, if a player did. Those around know of it at once, the rest of the village once told.
-- Unrewarded deeds are talked about but earn no honor. With Witnesses, only they know of it at first.
function VillageStandingService:RecordAt(
	Kind: string,
	Scene: Model,
	Player: Player?,
	Values: { [string]: string }?,
	Unrewarded: boolean?,
	Witnesses: { Model }?
)
	local Village = NpcChatterService:GetVillage(Scene) or self:GetVillageAt(Scene:GetPivot().Position)
	if not Village then
		return
	end

	local Given = Values or {}
	local Last = LastDeeds[Village]
	if IsRepeat(Last, Kind, Player, Given) then
		NpcNewsService:Break(Last, Village, Scene, Witnesses)
		return
	end

	NextDeedId += 1
	local Deed: Deed = {
		Id = NextDeedId,
		Kind = Kind,
		UserId = if Player then Player.UserId else nil,
		Npc = if NpcChatterService:IsMember(Scene) then Scene else nil,
		Values = Given,
		Time = os.time(),
		Unrewarded = Unrewarded,
	}
	LastDeeds[Village] = Deed
	NpcNewsService:Break(Deed, Village, Scene, Witnesses)
end

function VillageStandingService.KnitInit()
	AlertService = Knit.GetService("AlertService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	NpcNewsService = Knit.GetService("NpcNewsService")
end

function VillageStandingService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		Announced[Player] = nil
	end)
end

return VillageStandingService
