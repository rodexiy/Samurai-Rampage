local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local DummyTemplate = require(ServerStorage.Services.Services.AIService.DummyTemplate)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

local MobService = Knit.CreateService({
	Name = "MobService",
	Client = {},
})

local CharacterService
local ValuesService
local WeaponService
local EquipmentService
local HitboxService
local LayerService
local MobData = require(ReplicatedStorage.Shared.Index.Mobs)
local OutfitConfig = require(ReplicatedStorage.Shared.OutfitConfig)

local SkinPicker = Random.new()
local FacePicker = Random.new()
-- What is left of each config's shuffled skins, so all of them show up before any repeats.
local SkinDecks: { [string]: { string } } = {}

local function ScaleModel(Model: Model, Scale: number)
	-- Native scaling preserves built-in Head meshes instead of enlarging them twice.
	Model:ScaleTo(Model:GetScale() * Scale)
	Model:SetAttribute("AppliedModelScale", Scale)
end

function MobService:SetNetworkOwner(Mob: Model)
	local Root = Mob.PrimaryPart
	if Root and Root:CanSetNetworkOwnership() then
		Root:SetNetworkOwner(nil)
	end
end

function MobService:GetMobData(Character: Model)
	return MobData[Character:GetAttribute("MobName") or Character.Name]
end

function MobService:LoadAssets(Character: Model)
	WeaponService:LoadWeapon(Character)
	EquipmentService:LoadEquipmentFromCharacter(Character)
end

function MobService:CreateAssetsFolder(Mob: Model)
	local Assets = Mob:FindFirstChild("Assets") or Instance.new("Folder")
	Assets.Name = "Assets"
	Assets.Parent = Mob

	local Weapon = Assets:FindFirstChild("Weapon") or Instance.new("Folder")
	Weapon.Name = "Weapon"
	Weapon.Parent = Assets

	local Equipables = Assets:FindFirstChild("Equipables") or Instance.new("Folder")
	Equipables.Name = "Equipables"
	Equipables.Parent = Assets
end

local Hairs = game.ReplicatedStorage.Assets.Hairs
function MobService:LoadRandomHair(Character: Model, Gender: string): Instance
	local RandomHair = Hairs[Gender]:GetChildren()[math.random(1, #Hairs[Gender]:GetChildren())]
	local Hair = RandomHair:Clone()
	Hair.Parent = Character

	return Hair
end

-- Gives a layered face its own eyes, and the skin around them the colour of the head.
function MobService:PaintFace(Character: Model)
	local Head = Character:FindFirstChild("Head") :: BasePart?
	if not Head then
		return
	end

	local EyeColor = OutfitConfig.PickEyeColor(FacePicker)
	for _, Name in { "EyeR", "EyeL" } do
		local Eye = Head:FindFirstChild(Name) :: Decal?
		if Eye then
			Eye.Color3 = EyeColor
		end
	end
	Character:SetAttribute("EyesColor", EyeColor)

	local Mask = Head:FindFirstChild("Mask") :: Decal?
	local BodyColors = Character:FindFirstChildWhichIsA("BodyColors")
	if Mask then
		Mask.Color3 = if BodyColors then BodyColors.HeadColor3 else Head.Color
	end
end

function MobService:LoadRandomFace(Character: Model, Gender: string)
	local RandomFace = game.ReplicatedStorage.Assets.Faces[Gender]:GetChildren()[math.random(
		1,
		#game.ReplicatedStorage.Assets.Faces[Gender]:GetChildren()
	)]
	local FaceHolder = RandomFace:Clone()

	for _, Decal in FaceHolder:GetChildren() do
		Decal.Parent = Character.Head
	end

	FaceHolder:Destroy()
	MobService:PaintFace(Character)
end

-- Every mob is a layered entity: public world (Layer 0) unless LayerId names a private Layer.
-- Mobs created inside a temporary Layer are destroyed together with it.
local function AssignLayer(Mob: Model, LayerId: number?): boolean
	local Target = LayerId or LayerUtil.PublicLayerId
	local Info = LayerService:GetLayerInfo(Target)
	if Info and not Info.Permanent then
		return (LayerService:RegisterTemporaryEntity(Mob, Target))
	end

	return (LayerService:SetLayer(Mob, Target))
end

-- Config.Skin is one name in Mobs.CustomSkins, or a list of them to deal out.
local function PickSkinName(ConfigName: string, Skin: string | { string }): string?
	if typeof(Skin) == "string" then
		return Skin
	end

	local Deck = SkinDecks[ConfigName]
	if not Deck or #Deck == 0 then
		Deck = table.clone(Skin)
		SkinPicker:Shuffle(Deck)
		SkinDecks[ConfigName] = Deck
	end

	return table.remove(Deck)
end

local function FindSkin(Mobs: Folder, ConfigName: string?, Config: { [string]: any }?): Model?
	local Skins = Mobs:FindFirstChild("CustomSkins")
	local SkinName = if Skins and ConfigName and Config and Config.Skin then PickSkinName(ConfigName, Config.Skin) else nil
	local Skin = if Skins and SkinName then Skins:FindFirstChild(SkinName) else nil

	return if Skin and Skin:IsA("Model") and Skin.PrimaryPart then Skin else nil
end

function MobService:CreateMob(MobName: string, Equipment: string?, LayerId: number?): Model?
	local Mobs = ServerStorage.ServerAssets:FindFirstChild("Mobs") :: Folder?
	if not Mobs then
		return nil
	end
	local Mob = if MobName == "Dummy" then DummyTemplate.Ensure(Mobs) else Mobs:FindFirstChild(MobName)
	if not Mob and MobName == "Ronin" then
		Mob = Mobs:FindFirstChild("Bandit")
	end
	if not Mob or not Mob:IsA("Model") then
		return nil
	end

	local Config
	if Equipment then
		local ConfigModule = ServerStorage.Services.Services.AIService.Configs:FindFirstChild(Equipment)

		if not ConfigModule or not ConfigModule:IsA("ModuleScript") then
			return nil
		end

		Config = require(ServerStorage.Services.Services.AIService.Configs[Equipment])
	end

	local Skin = FindSkin(Mobs, Equipment, Config)
	local UseSkin = Skin ~= nil
	local MobClone = if Skin then Skin:Clone() else Mob:Clone()
	MobClone.Name = MobName
	MobClone.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	if MobName == "Ronin" then
		MobClone:SetAttribute("HideName", false)
	end
	MobClone:PivotTo(CFrame.new(0, 0, 0))

	local RootPart = MobClone.PrimaryPart
	if not RootPart then
		MobClone:Destroy()
		return nil
	end

	-- The Layer comes first so the mob never exists in the Workspace for another Layer.
	if not AssignLayer(MobClone, LayerId) then
		MobClone:Destroy()
		return nil
	end

	MobClone.Parent = workspace
	MobClone:SetAttribute("IsAI", true)
	if Skin then
		MobClone:SetAttribute("Skin", Skin.Name)
	end
	if MobName == "Default" or UseSkin then
		MobClone:AddTag("Entity")
	end

	MobClone:SetAttribute("MobId", MobName .. "_" .. HttpService:GenerateGUID(false))

	MobService:CreateAssetsFolder(MobClone)

	CharacterService:SetAttributes(MobClone)

	if MobClone:GetAttribute("HitboxType") == "R6" then
		HitboxService:LoadR6Hitbox(MobClone)
	end

	local ModelScale = Config and Config.ModelScale
	if typeof(ModelScale) == "number" and ModelScale > 0 and ModelScale ~= 1 then
		MobClone:SetAttribute("ModelScale", ModelScale)
		ScaleModel(MobClone, ModelScale)
	end

	if Config then
		for Attribute, Equipments in Config.Equipment or {} do
			-- A skin wears what it was made with; only its weapon comes from the config.
			if UseSkin and Attribute ~= "Weapon" then
				continue
			end

			local SelectedEquipment = Equipments[math.random(1, #Equipments)]

			if SelectedEquipment == "None" then
				SelectedEquipment = nil
			end

			MobClone:SetAttribute(Attribute, SelectedEquipment)
		end
	end

	MobService:SetNetworkOwner(MobClone)

	CharacterService:SetStates(MobClone)
	CharacterService:BindEvents(MobClone)
	ValuesService:UpdateAll(MobClone, true)
	CharacterService:BindRegeneration(MobClone)

	MobService:LoadAssets(MobClone)

	MobClone:SetAttribute("MobName", MobName)

	CharacterService:SetCollisionGroup(MobClone)

	MobService:SetNetworkOwner(MobClone)
	MobClone.Parent = nil

	MobClone:GetPropertyChangedSignal("Parent"):Connect(function()
		if MobClone and MobClone.Parent == workspace.Entity then
			MobService:SetNetworkOwner(MobClone)
		end
	end)

	RootPart:GetPropertyChangedSignal("Anchored"):Connect(function()
		if not RootPart.Anchored then
			MobService:SetNetworkOwner(MobClone)
		end
	end)

	local Humanoid: Humanoid = MobClone:FindFirstChild("Humanoid")
	Humanoid.NameOcclusion = Enum.NameOcclusion.OccludeAll
	Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	Humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff

	if not UseSkin and (MobName == "Bandit" or MobName == "Ronin" or MobName == "Default") then
		MobService:LoadRandomHair(MobClone, "Male")
		MobService:LoadRandomFace(MobClone, "Male")
	end

	return MobClone
end

function MobService:SpawnMob(MobName: string, Location: CFrame, Equipment: string?, LayerId: number?): Model?
	local MobClone = MobService:CreateMob(MobName, Equipment, LayerId)
	if not MobClone then
		return nil
	end

	MobClone:PivotTo(Location)
	MobClone.Parent = workspace.Entity

	return MobClone
end

function MobService.KnitInit()
	CharacterService = Knit.GetService("CharacterService")
	ValuesService = Knit.GetService("ValuesService")
	WeaponService = Knit.GetService("WeaponService")
	EquipmentService = Knit.GetService("EquipmentService")
	HitboxService = Knit.GetService("HitboxService")
	LayerService = Knit.GetService("LayerService")
end

function MobService.KnitStart() end

return MobService
