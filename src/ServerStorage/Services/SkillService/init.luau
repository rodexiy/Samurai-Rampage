local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local SkillService = Knit.CreateService({
	Name = "SkillService",
	Client = {},
})

local InventoryService
local ItemService
local RaceService
local ArtifactService
local DataService
local StatService
local LayerService
local HitboxService
local Progression = require(ReplicatedStorage.Shared.StatProgression)

local Skills = {}
local SkillDatas = {}
local AttackOverwrites = {}

function SkillService:GetAttackOverwrite(Character: Model)
	return AttackOverwrites[Character]
end

-- Source is the caster (or a captured Layer id): ground that only exists for another Layer is ignored.
function SkillService:GetGroundInMousePosition(MousePosition: Vector3, AmountDown: number, Source: (Instance | number)?)
	AmountDown = AmountDown or 10
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { workspace.Entity, workspace.FaceHeadFolder }

	local Direction = Vector3.new(0, -AmountDown, 0)
	local RaycastResult = if Source ~= nil
		then HitboxService:LayerRaycast(Source, MousePosition, Direction, Params)
		else workspace:Raycast(MousePosition, Direction, Params)

	if RaycastResult then
		return RaycastResult.Position, RaycastResult
	end
end

function SkillService:GetPositionInRange(Reference: Vector3, MousePosition: Vector3, MaxDistance: number)
	MaxDistance = MaxDistance or 80
	local Distance = math.min((Reference - MousePosition).Magnitude, MaxDistance)

	return (CFrame.new(Reference, MousePosition) * CFrame.new(0, 0, -Distance)).Position
end

local WaitingForRelease = {}
function SkillService:WaitForRelease(Character: Model, Skill: string)
	if WaitingForRelease[Character] == Skill then
		return
	end

	WaitingForRelease[Character] = Skill
	repeat
		task.wait(0.1)
	until SkillService:GetSkillState(Character, Skill) ~= "Charge"

	WaitingForRelease[Character] = nil

	if SkillService:GetSkillState(Character, Skill) == nil then
		return false
	end

	return true
end

function SkillService:UseSkill(Character: Model, SkillName: string, Data: { any })
	local Player = Players:GetPlayerFromCharacter(Character)
	if Validate:IsInDialog(Character) or (Player and Player:GetAttribute("InIntroCutscene")) then
		return
	end

	if Character:GetAttribute("CounterLocked") or Character:GetAttribute("RealmEditing")
		or Water.BlocksActions(Character) or not Skills[SkillName] then
		return
	end

	if not Character:GetAttribute("IsAI") then
		local _Player = Players:GetPlayerFromCharacter(Character)
		if _Player and not InventoryService:GetPlayerItemByName(_Player, SkillName) then
			return
		end
	end

	if not Data then
		Data = {
			RootCFrame = Character:GetPivot(),
			MousePosition = Character:GetAttribute("MousePosition"),
		}
	end
	if not Data.RootCFrame then
		Data.RootCFrame = Character:GetPivot()
		Data.MousePosition = Character:GetAttribute("MousePosition")
	end

	if not Data.MousePosition then
		if Data.MouseHit then
			Data.MousePosition = Data.MouseHit.Position
		else
			Data.MousePosition = Character:GetAttribute("MousePosition")
		end
	end

	-- Skills hand this to their hitboxes, so a delayed hit stays in the Layer the cast started in.
	Data.Layer = LayerService:GetLayer(Character)

	return Skills[SkillName].Caller(Character, Data)
end
function SkillService.Client:UseSkill(Player: Player, SkillName: string, Data: { any })
	local Character = Player.Character
	if not Character or type(SkillName) ~= "string" or (Data ~= nil and type(Data) ~= "table") then
		return
	end
	if Data and Data.ChargeId ~= nil then
		local Id = Data.ChargeId
		if type(Id) ~= "number" or Id < 1 or Id > 2 ^ 53 or Id % 1 ~= 0 or Data.Character ~= Character then
			return
		end
	end
	if Data and Data.InputState == Enum.UserInputState.Cancel then
		local Skill = Skills[SkillName]
		if Skill and Skill.CancelCharge then
			Skill.CancelCharge(Character, Data.ChargeId)
		end
		return
	end
	if Character:GetAttribute("CounterLocked") or Validate:IsInDialog(Character) then
		return
	end

	if Skills[SkillName] and type(Data) == "table" and Data.InputState == Enum.UserInputState.Begin
		and Character:FindFirstChild("ShapeshiftAppearance") then
		local Item = ItemService:GetItemData(SkillName)
		local SkillType = Item and Item.Type
		if SkillType == "Kendo" or SkillType == "DevSpec"
			or (SkillType == "Artifact" and SkillName ~= "WindVault" and SkillName ~= "BladeIgnition") then
			Knit.GetService("ShapeshiftService"):Clear(Character)
		end
	end

	return self.Server:UseSkill(Character, SkillName, Data)
end

function SkillService:GetSkillsDataForCharacter(Character: Model)
	if not SkillDatas[Character] then
		SkillDatas[Character] = {}
	end

	return SkillDatas[Character]
end
function SkillService:GetSkillState(Character: Model, Skill: string)
	if not SkillDatas[Character] then
		SkillDatas[Character] = {}
	end

	return SkillDatas[Character][Skill]
end

function SkillService:SetSkillData(Character: Model, skillName: string, state: string)
	local SkillData = SkillService:GetSkillsDataForCharacter(Character)
	if state and not SkillData[skillName] then
		local Player = Players:GetPlayerFromCharacter(Character)
		local Item = ItemService:GetItemData(skillName)
		if Player and Item and Item.Type == "Artifact" then
			StatService:GiveXP(Player, "Spirit", Progression.Training.ArtifactSkill)
		end
	end

	SkillData[skillName] = state
	Character:SetAttribute("SkillState", state)
	return SkillData[skillName]
end

function SkillService:ClearChargeState(Character: Model, Skill: string)
	local SkillsForCharacter = self:GetSkillsDataForCharacter(Character)
	local State = SkillsForCharacter[Skill]
	SkillsForCharacter[Skill] = nil
	if Character:GetAttribute("SkillState") == State then
		local _, OtherState = next(SkillsForCharacter)
		Character:SetAttribute("SkillState", OtherState)
	end
end

--skill no state Charge poderão ser canceladas
function SkillService:TryCancelSkillData(Character: Model, IncludeCharged: boolean?)
	local SkillData = SkillDatas[Character]
	if not SkillData then
		return
	end

	for skill, state in pairs(SkillData) do
		if state == "Charge" or (IncludeCharged and state == "Charged") then
			Character:SetAttribute("SkillLockMovement", false)
			Character:SetAttribute("UnlockMouse", true)
			task.delay(0.25, function()
				Character:SetAttribute("UnlockMouse", nil)
			end)

			SkillService:SetSkillData(Character, skill, nil)

			if Skills[skill] and Skills[skill].Cancel then
				Skills[skill].Cancel(Character)
			end
		end
	end
end
-- usar quando o humanoid morrer

function SkillService:ClearSkillData(Character: Model)
	if not SkillDatas[Character] then
		return
	end
	for k in SkillDatas[Character] do
		SkillDatas[Character][k] = nil
	end

	self:RemoveAttackOverwrite(Character)

	SkillDatas[Character] = nil
end

function SkillService:SetAttackOverwrite(Character: Model, func: any)
	AttackOverwrites[Character] = func
end
function SkillService:RemoveAttackOverwrite(Character: Model)
	AttackOverwrites[Character] = nil
end

function SkillService:LoadSkills(Player: Player)
	local Character = Player.Character
	if not Character then
		return
	end

	local PlayerData = DataService:GetData(Player)

	local RaceSkills = RaceService:GetRaceData(Character:GetAttribute("Race")).Skills
	local ArtifactData = ArtifactService:GetArtifactData(PlayerData.Artifact)

	for _, skill in PlayerData.Inventory do
		local skillData = ItemService:GetItemData(skill.Name)
		if
			skillData.Requirements
			and skillData.Requirements.Race
			and skillData.Requirements.Race ~= Character:GetAttribute("Race")
		then
			InventoryService:RemoveItemFromPlayer(Player, skill.Name, skill.Stack)
		end
	end

	if RaceSkills then
		for _, skill in RaceSkills do
			if InventoryService:GetPlayerItemByName(Player, skill) then
				continue
			end

			InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(skill, 1))
		end
	end

	if ArtifactData then
		for _, skill in ArtifactData.Skills or {} do
			if InventoryService:GetPlayerItemByName(Player, skill) then
				continue
			end

			InventoryService:GiveItemToPlayer(Player, ItemService:CreateItem(skill, 1))
		end
	end
end

local MousePositionUpdater = ReplicatedStorage.Assets.Public.MousePositionUpdater :: UnreliableRemoteEvent

function SkillService.KnitInit()
	DataService = Knit.GetService("DataService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	RaceService = Knit.GetService("RaceService")
	ArtifactService = Knit.GetService("ArtifactService")
	StatService = Knit.GetService("StatService")
	LayerService = Knit.GetService("LayerService")
	HitboxService = Knit.GetService("HitboxService")
end

function SkillService.KnitStart()
	for _, v in script:GetDescendants() do
		if v:IsA("ModuleScript") then
			Skills[v.Name] = require(v)
		end
	end

	for _, v in Skills do
		if v.Start then
			v.Start(Skills)
		end
	end

	MousePositionUpdater.OnServerEvent:Connect(function(Player, Position)
		local Character = Player.Character
		if not Character then
			return
		end

		Character:SetAttribute("MousePosition", Position)
	end)
end

return SkillService
