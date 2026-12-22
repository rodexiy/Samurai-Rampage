local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Knit = require(ReplicatedStorage.Packages.Knit)

local PrisonService = Knit.CreateService({
	Name = "PrisonService",
	Client = {},
})

local DataService
local SharedConstants = require(ReplicatedStorage.Shared.Constants)
local TeleportCharacter = require(ReplicatedStorage.Shared.Utils.TeleportCharacter)
local WeaponService
local InCombatService
local InventoryService
local AlertService
local TetsuService
local RenderService
local PlaceService
local LayerService
local VillageStandingService
local PRISON_ENABLED = SharedConstants.PRISON_ENABLED
local PRISON_BOUNTY = SharedConstants.PRISON_BOUNTY

local PRISON_DURATION = 30

type Sentence = {
	Cell: PVInstance,
	Character: Model,
	EndsAt: number,
}

local Cells: { PVInstance } = {}
local Sentences: { [Player]: Sentence } = {}

local function GetAvailableCell(): PVInstance?
	if #Cells == 0 then
		return nil
	end

	local FreeCells: { PVInstance } = {}
	for _, Cell in Cells do
		if not Cell:GetAttribute("Occupied") then
			table.insert(FreeCells, Cell)
		end
	end

	local Candidates = if #FreeCells > 0 then FreeCells else Cells
	return Candidates[math.random(#Candidates)]
end

local function ClearSentence(Player: Player, Sentence: Sentence)
	Sentences[Player] = nil
	if Sentence.Character.Parent then
		Sentence.Character:SetAttribute("InCell", nil)
	end

	for _, OtherSentence in Sentences do
		if OtherSentence.Cell == Sentence.Cell then
			return
		end
	end

	Sentence.Cell:SetAttribute("Occupied", false)
end

local function FinishSentence(Player: Player, Sentence: Sentence)
	if Sentences[Player] ~= Sentence then
		return
	end

	local PlayerData = DataService:GetData(Player)
	if PlayerData then
		PlayerData.Prison.PrisonTime = 0
	end
	ClearSentence(Player, Sentence)

	local Character = Sentence.Character
	if Player.Parent and Player.Character == Character and Character.Parent then
		local CellPivot = Sentence.Cell:GetPivot()
		TeleportCharacter(Character, CellPivot + CellPivot.LookVector * 15)
	end
end

function PrisonService:SendToCell(Character: Model, Duration: number)
	if not PRISON_ENABLED then
		return
	end

	local Player = Players:GetPlayerFromCharacter(Character)
	if not Player then
		return
	end

	local PlayerData = DataService:GetData(Player)
	if not PlayerData then
		return
	end

	local Sentence = Sentences[Player]
	if Sentence and Sentence.Character == Character then
		return
	end

	if Sentence then
		Sentence.Character = Character
	else
		local Cell = GetAvailableCell()
		if not Cell then
			PlayerData.Prison.PrisonTime = 0
			return
		end

		local NewSentence = { Cell = Cell, Character = Character, EndsAt = os.clock() + Duration }
		Sentence = NewSentence
		Sentences[Player] = NewSentence
		Cell:SetAttribute("Occupied", true)
		PlayerData.Prison.PrisonTime = Duration
		task.delay(Duration, FinishSentence, Player, NewSentence)
	end

	Character:SetAttribute("InCell", true)
	WeaponService:Equip(Character, false)
	TeleportCharacter(Character, Sentence.Cell:GetPivot())
	if Sentences[Player] == Sentence and Player.Character == Character then
		RenderService:RenderForPlayer(Player, "Misc", "Countdown", {
			Character = Character,
			InitialValue = math.max(0, math.ceil(Sentence.EndsAt - os.clock())),
		})
	end
end

function PrisonService:AwardArrest(Player: Player, PlayerToJail: Player)
	local PlayerToJailData = DataService:GetData(PlayerToJail)
	local Bounty = PlayerToJailData.Bounty
	PlayerToJailData.Bounty = 0

	TetsuService:AddTetsu(Player, Bounty)
	local Character = Player.Character
	if Character then
		VillageStandingService:RecordAt("Arrest", Character, Player, {
			Name = VillageStandingService:GetName(Player),
			Culprit = VillageStandingService:GetName(PlayerToJail),
		})
	end
	AlertService:AlertPlayer(
		Player,
		"You received " .. Bounty .. " Tetsu for arresting " .. PlayerToJail.Name,
		"Default"
	)
end

function PrisonService:PunishArrest(PlayerToJail: Player)
	local PlayerToJailData = DataService:GetData(PlayerToJail)
	PlayerToJailData.Bounty = 0
	PlayerToJailData.Prison.PrisonTime = PRISON_DURATION
	PlayerToJail:SetAttribute("Bounty", 0)
end

function PrisonService:Arrested(CharacterWhoSent: Model, CharacterToJail: Model)
	if not PRISON_ENABLED then
		return
	end

	if not LayerService:CanInteract(CharacterWhoSent, CharacterToJail) then
		return
	end

	if (CharacterWhoSent:GetPivot().Position - CharacterToJail:GetPivot().Position).Magnitude > 10 then
		return
	end
	local PlayerToJail = Players:GetPlayerFromCharacter(CharacterToJail)
	if not PlayerToJail then
		return
	end
	if
		PlayerToJail:GetAttribute("Bounty") >= PRISON_BOUNTY
		and CharacterToJail:GetAttribute("Downed")
		and not CharacterToJail:GetAttribute("Died")
		and not Sentences[PlayerToJail]
	then
		local Player = Players:GetPlayerFromCharacter(CharacterWhoSent)
		if PlayerToJail and Player then
			PrisonService:AwardArrest(Player, PlayerToJail)
		end

		PrisonService:PunishArrest(PlayerToJail)
		PrisonService:SendToCell(CharacterToJail, PRISON_DURATION)
	end
end

function PrisonService.Client:Arrested(Player: Player, CharacterToJail: Model)
	if not PRISON_ENABLED or not PlaceService:IsSHURA() then
		return
	end
	
	if not Player.Character or not CharacterToJail then
		return
	end
	self.Server:Arrested(Player.Character, CharacterToJail)
end

function PrisonService:CheckJoin(Player: Player)
	if not PRISON_ENABLED or not PlaceService:IsSHURA() then
		return
	end

	local PlayerData = DataService:GetData(Player)
	local Character = Player.Character
	if not PlayerData or not Player.Parent or not Character then
		return
	end

	local Sentence = Sentences[Player]
	if PlayerData.Prison.PrisonTime > 0 then
		self:SendToCell(Character, PlayerData.Prison.PrisonTime)
	elseif Sentence then
		ClearSentence(Player, Sentence)
	end
end

function PrisonService:HandlePlayerLeave(Player: Player)
	if not PRISON_ENABLED or not PlaceService:IsSHURA() then
		return
	end

	local PlayerData = DataService:GetData(Player)
	local Sentence = Sentences[Player]
	if Sentence then
		if PlayerData and PlayerData.Prison.PrisonTime > 0 then
			PlayerData.Prison.PrisonTime = math.max(0, math.ceil(Sentence.EndsAt - os.clock()))
		end
		ClearSentence(Player, Sentence)
		return
	end

	if not PlayerData or RunService:IsStudio() or PlayerData.Bounty < PRISON_BOUNTY then
		return
	end

	local isEligibleForArrest = Player:GetAttribute("InCombat") and PlayerData.Prison.PrisonTime == 0
	if not isEligibleForArrest then
		return
	end

	local CombatOpponents = InCombatService:GetInCombatWith(Player.Character)
	if not CombatOpponents then
		return
	end

	local LeftInCombatWithPlayer = false
	for _, OpponentCharacter in CombatOpponents do
		-- Skip AI
		if OpponentCharacter:GetAttribute("IsAI") then
			continue
		end

		local OpponentPlayer = Players:GetPlayerFromCharacter(OpponentCharacter)
		if not OpponentPlayer then
			continue
		end

		-- Check if opponent has handcuffs in hotbar
		local HasHandcuffs = InventoryService:GetItemHotbarIndex(OpponentPlayer, "Handcuffs")
		if not HasHandcuffs then
			LeftInCombatWithPlayer = true
			continue
		end

		-- Arrest logic
		PrisonService:AwardArrest(OpponentPlayer, Player)
		PrisonService:PunishArrest(Player)
		LeftInCombatWithPlayer = false
		break
	end

	if LeftInCombatWithPlayer then
		PlayerData.Prison.PrisonTime = PRISON_DURATION
	end
end

function PrisonService.KnitInit()
	if not PRISON_ENABLED then
		return
	end

	PlaceService = Knit.GetService("PlaceService")
	DataService = Knit.GetService("DataService")
	WeaponService = Knit.GetService("WeaponService")
	InCombatService = Knit.GetService("InCombatService")
	InventoryService = Knit.GetService("InventoryService")
	AlertService = Knit.GetService("AlertService")
	TetsuService = Knit.GetService("TetsuService")
	VillageStandingService = Knit.GetService("VillageStandingService")
	RenderService = Knit.GetService("RenderService")
	LayerService = Knit.GetService("LayerService")

	local Map = workspace:FindFirstChild("Map")
	local Prison = Map and Map:FindFirstChild("Prison")
	local CellFolder = Prison and Prison:FindFirstChild("Cells")
	if CellFolder then
		for _, Cell in CellFolder:GetChildren() do
			if Cell:IsA("PVInstance") then
				table.insert(Cells, Cell)
			end
		end
	end
end

return PrisonService
