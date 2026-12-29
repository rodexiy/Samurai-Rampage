local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local WeaponVisuals = require(ReplicatedStorage.Shared.Utils.WeaponVisuals)

local ShapeshiftService = Knit.CreateService({
	Name = "ShapeshiftService",
	Client = {
		Transform = Knit.CreateSignal(),
		BreakDisguise = Knit.CreateSignal(),
	},
})

type Visual = BasePart | Decal
type Disguise = {
	Appearance: Folder,
	OriginalAvatar: Folder,
	CopiedAvatar: { Instance },
	Hidden: { [Visual]: number },
	Connections: { RBXScriptConnection },
}

local Active: { [Model]: Disguise } = {}
local LastRequest: { [Player]: number } = {}
local InventoryService
local EquipmentService
local RenderService
local WeaponService
local BowService

local function IsAvatarItem(Item: Instance): boolean
	return Item:IsA("Accessory") or Item:IsA("Clothing") or Item:IsA("ShirtGraphic")
end

local function MakeCosmetic(Part: BasePart)
	Part.Anchored = false
	Part.Massless = true
	Part.CanCollide = false
	Part.CanTouch = false
	Part.CanQuery = false
	Part.RootPriority = -127
end

local function AttachAccessory(Copy: Accessory, Character: Model, Target: Model, Humanoid: Humanoid)
	local Attached = false
	for _, Joint: JointInstance | WeldConstraint in Copy:QueryDescendants("JointInstance, WeldConstraint") do
		local Internal0 = Joint.Part0 and Joint.Part0:IsDescendantOf(Copy)
		local Internal1 = Joint.Part1 and Joint.Part1:IsDescendantOf(Copy)
		if not Joint.Part0 or not Joint.Part1 or not (Internal0 or Internal1) then
			Joint:Destroy()
			continue
		end
		local External = if not Internal1 then Joint.Part1 elseif not Internal0 then Joint.Part0 else nil
		if not External then
			continue
		end

		local Mount = if External.Parent == Target then Character:FindFirstChild(External.Name) else nil
		if not Mount or not Mount:IsA("BasePart") then
			Joint:Destroy()
			continue
		end
		if Joint.Part1 == External then
			Joint.Part1 = Mount
		else
			Joint.Part0 = Mount
		end
		Attached = true
	end

	if Attached then
		Copy.Parent = Character
	else
		Humanoid:AddAccessory(Copy)
	end
end

local function CopyAvatar(Character: Model, Target: Model, State: Disguise, Humanoid: Humanoid)
	for _, Item in Character:GetChildren() do
		if IsAvatarItem(Item) then
			Item.Parent = State.OriginalAvatar
		end
	end

	for _, Item in Target:GetChildren() do
		if not Item.Archivable or not IsAvatarItem(Item) then
			continue
		end
		local Copy = Item:Clone()
		for _, Script in Copy:QueryDescendants("LuaSourceContainer") do
			Script:Destroy()
		end
		table.insert(State.CopiedAvatar, Copy)

		if Copy:IsA("Accessory") then
			for _, Part: BasePart in Copy:QueryDescendants("BasePart") do
				MakeCosmetic(Part)
			end
			for _, Constraint in Copy:QueryDescendants("Constraint") do
				Constraint:Destroy()
			end
			AttachAccessory(Copy, Character, Target, Humanoid)
		else
			Copy.Parent = Character
		end
	end
end

local function GetMountOffset(Joint: JointInstance | WeldConstraint, Part: BasePart, Target: Model): (BasePart?, CFrame?)
	local Reversed = Joint.Part0 == Part
	if not Reversed and Joint.Part1 ~= Part then
		return nil, nil
	end
	local Mount = if Reversed then Joint.Part1 else Joint.Part0
	if not Mount or Mount.Parent ~= Target then
		return nil, nil
	end

	local Offset = Mount.CFrame:ToObjectSpace(Part.CFrame)
	if Joint:IsA("JointInstance") then
		Offset = if Reversed then Joint.C1 * Joint.C0:Inverse() else Joint.C0 * Joint.C1:Inverse()
	end
	return Mount, Offset
end

local function GetMount(Part: BasePart, Target: Model): (BasePart?, CFrame?)
	for _, Joint in Part:GetJoints() do
		if not (Joint:IsA("JointInstance") or Joint:IsA("WeldConstraint")) or not Joint.Enabled then
			continue
		end

		local Mount, Offset = GetMountOffset(Joint, Part, Target)
		if Mount then
			return Mount, Offset
		end
	end
	return nil, nil
end

local function GetStowedMount(Weapon: Model, Root: BasePart, Target: Model): (BasePart?, CFrame?)
	if Weapon.Name == "BowModel" then
		return BowService:GetBackMount(Target)
	end

	local SheathWeld = WeaponService:GetSheathedWeaponWeld(Weapon)
	if SheathWeld then
		return GetMountOffset(SheathWeld, Root, Target)
	end
	return nil, nil
end

local function CopyWeapon(Character: Model, Target: Model, Weapon: Instance, AppearanceFolder: Folder)
	local Root = if Weapon:IsA("Model") then Weapon.PrimaryPart else nil
	local RootMount, RootOffset = nil, nil
	if Weapon:IsA("Model") and (Weapon.Name == "Weapon" or Weapon.Name == "LeftWeapon" or Weapon.Name == "BowModel") then
		if not Root then
			return
		end
		RootMount, RootOffset = GetStowedMount(Weapon, Root, Target)
		if not RootMount or not RootOffset then
			return
		end
	elseif Root then
		RootMount, RootOffset = GetMount(Root, Target)
	end

	for _, Part: BasePart in Weapon:QueryDescendants("BasePart") do
		if not Part.Archivable then
			continue
		end

		local Mount, Offset = RootMount, RootOffset
		if Root and Offset then
			Offset *= Root.CFrame:ToObjectSpace(Part.CFrame)
		else
			Mount, Offset = GetMount(Part, Target)
		end
		local BodyPart = Mount and Character:FindFirstChild(Mount.Name)
		if not Offset or not BodyPart or not BodyPart:IsA("BasePart") then
			continue
		end

		local Copy = Part:Clone()
		for _, Child in Copy:GetChildren() do
			if Child.Name ~= WeaponVisuals.SourceName and not (WeaponVisuals.IsSurfaceDetail(Child) or Child:IsA("Bone")) then
				Child:Destroy()
			end
		end
		for _, Tag in Copy:GetTags() do
			Copy:RemoveTag(Tag)
		end

		MakeCosmetic(Copy)
		Copy.CFrame = BodyPart.CFrame * Offset

		local Weld = Instance.new("Weld")
		Weld.C0 = Offset
		Weld.Part0 = BodyPart
		Weld.Part1 = Copy
		Weld:SetAttribute("NotRagdoll", true)
		Weld.Parent = Copy
		Copy.Parent = AppearanceFolder
	end
end

local function GetWeaponFolder(Character: Model): Instance?
	local Assets = Character:FindFirstChild("Assets")
	return Assets and Assets:FindFirstChild("Weapon")
end

local function CopyWeapons(Character: Model, Target: Model, State: Disguise)
	local TargetDisguise = Active[Target]
	if TargetDisguise then
		CopyWeapon(Character, Target, TargetDisguise.Appearance, State.Appearance)
		return
	end

	local Folder = GetWeaponFolder(Target)
	if Folder then
		for _, Weapon in Folder:GetChildren() do
			if Weapon:IsA("Model") then
				CopyWeapon(Character, Target, Weapon, State.Appearance)
			end
		end
	end
	local Bow = Target:FindFirstChild("BowModel")
	if Bow and Bow:IsA("Model") then
		CopyWeapon(Character, Target, Bow, State.Appearance)
	end
end

local function HideWeapons(Character: Model, State: Disguise)
	local function HideVisual(Object: Instance)
		if (Object:IsA("BasePart") or Object:IsA("Decal")) and State.Hidden[Object] == nil then
			State.Hidden[Object] = Object.Transparency
			Object.Transparency = 1
		end
	end

	local function HideModel(Model: Instance)
		for _, Object in Model:QueryDescendants("BasePart, Decal") do
			HideVisual(Object)
		end
		table.insert(State.Connections, Model.DescendantAdded:Connect(HideVisual))
	end

	local Folder = GetWeaponFolder(Character)
	if Folder then
		HideModel(Folder)
	end
	local Bow = Character:FindFirstChild("BowModel")
	if Bow then
		HideModel(Bow)
	end
	table.insert(State.Connections, Character.ChildAdded:Connect(function(Child: Instance)
		if Child.Name == "BowModel" then
			HideModel(Child)
		end
	end))
end

local function RenderTransition(Character: Model, Transformed: boolean)
	if not Character:IsDescendantOf(workspace) then
		return
	end

	local Torso = Character:FindFirstChild("Torso") :: BasePart?
	RenderService:RenderForAllPlayers("KitsuneShapeshift", "Transition", {
		Character = Character,
		RootCFrame = if Torso then Torso.CFrame else Character:GetPivot(),
		Transformed = Transformed,
	})
end

local function RestoreAppearance(Character: Model, Removing: boolean?): boolean
	local State = Active[Character]
	if not State then
		return false
	end
	Active[Character] = nil

	for _, Connection in State.Connections do
		Connection:Disconnect()
	end

	if not Removing then
		local OriginalPreset = State.Appearance:GetAttribute("OriginalAnimationPreset")
		for _, Item in State.CopiedAvatar do
			Item:Destroy()
		end
		for _, Item in State.OriginalAvatar:GetChildren() do
			Item.Parent = Character
		end
		for Object, Transparency in State.Hidden do
			if Object.Parent then
				Object.Transparency = Transparency
			end
		end
		State.Appearance:Destroy()
		Character:SetAttribute("AnimationPreset", OriginalPreset)
	end
	State.OriginalAvatar:Destroy()
	return true
end

function ShapeshiftService:Clear(Character: Model)
	if RestoreAppearance(Character) then
		RenderTransition(Character, false)
	end
end

local function WatchDisguise(Character: Model, Humanoid: Humanoid, State: Disguise)
	local PreviousHealth = Character:GetAttribute("Health")
	local PreviousHumanoidHealth = Humanoid.Health
	table.insert(State.Connections, Character:GetAttributeChangedSignal("Health"):Connect(function()
		local Health = Character:GetAttribute("Health")
		if typeof(Health) == "number" and typeof(PreviousHealth) == "number" and Health < PreviousHealth then
			ShapeshiftService:Clear(Character)
		end
		PreviousHealth = Health
	end))
	table.insert(State.Connections, Humanoid.HealthChanged:Connect(function(Health: number)
		if Health < PreviousHumanoidHealth then
			ShapeshiftService:Clear(Character)
		end
		PreviousHumanoidHealth = Health
	end))
	table.insert(State.Connections, Character:GetAttributeChangedSignal("Died"):Connect(function()
		if Character:GetAttribute("Died") then
			ShapeshiftService:Clear(Character)
		end
	end))
	table.insert(State.Connections, Character:GetAttributeChangedSignal("Race"):Connect(function()
		ShapeshiftService:Clear(Character)
	end))
	table.insert(State.Connections, Character.Destroying:Connect(function()
		RestoreAppearance(Character, true)
	end))
	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		table.insert(State.Connections, Player.CharacterRemoving:Connect(function(Removing: Model)
			if Removing == Character then
				RestoreAppearance(Character)
			end
		end))
	end
end

function ShapeshiftService:Apply(Character: Model, Humanoid: Humanoid, Target: Model, Name: string)
	RestoreAppearance(Character)

	if Character:GetAttribute("WeaponEquipped") then
		WeaponService:SetEquippedState(Character, false)
	end
	local Player = Players:GetPlayerFromCharacter(Character)
	if Player then
		BowService:SetInHand(Player, false)
	end

	local Folder = Instance.new("Folder")
	Folder.Name = Appearance.Name
	Folder:SetAttribute("DisplayName", Appearance.GetAttribute(Target, "DisplayName") or Name)
	for _, Attribute in { "Race", "RaceVariant", "RaceTattoos", "EyesColor", "LeftEyeColor", "RightEyeColor", "FlagColor", "FlagImage" } do
		Folder:SetAttribute(Attribute, Appearance.GetAttribute(Target, Attribute))
	end
	Folder:SetAttribute("AnimationPreset", "Default")
	Folder:SetAttribute("OriginalAnimationPreset", Character:GetAttribute("AnimationPreset"))
	for _, Slot in EquipmentService.EquipmentTypes do
		Folder:SetAttribute(Slot, Appearance.GetAttribute(Target, Slot))
	end
	local Colors = Target:FindFirstChildWhichIsA("BodyColors")
	local TargetDisguise = Active[Target]
	for Property, PartName in Appearance.BodyParts do
		local Part = Target:FindFirstChild(PartName)
		if TargetDisguise then
			Folder:SetAttribute(Property, TargetDisguise.Appearance:GetAttribute(Property))
		elseif Colors then
			Folder:SetAttribute(Property, Colors[Property])
		elseif Part and Part:IsA("BasePart") then
			Folder:SetAttribute(Property, Part.Color)
		end
	end

	local State: Disguise = {
		Appearance = Folder,
		OriginalAvatar = Instance.new("Folder"),
		CopiedAvatar = {},
		Hidden = {},
		Connections = {},
	}
	Active[Character] = State
	CopyAvatar(Character, Target, State, Humanoid)
	CopyWeapons(Character, Target, State)
	HideWeapons(Character, State)
	WatchDisguise(Character, Humanoid, State)
	Folder.Parent = Character
	Character:SetAttribute("AnimationPreset", Folder:GetAttribute("AnimationPreset"))
	RenderTransition(Character, true)
end

function ShapeshiftService:Transform(Player: Player, TargetUserId: number)
	local Character = Player.Character
	if not Character or not Character:GetAttribute("Loaded") or Character:GetAttribute("Race") ~= "Kitsune"
		or Player:GetAttribute("InIntroCutscene") or Player:GetAttribute("InDialog")
		or Character:GetAttribute("Died") or Character:GetAttribute("Downed")
		or Water.BlocksActions(Character) or Character:GetAttribute("Attacking") then
		return
	end
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	if not Appearance.IsEquipped(Character) or not Humanoid or Humanoid.Health <= 0 or not Validate:CanUseSkill(Character, 0)
		or not InventoryService:GetRawPlayerItemByName(Player, "Shapeshift") then
		return
	end

	local TargetPlayer = Players:GetPlayerByUserId(TargetUserId)
	local Target = TargetPlayer and TargetPlayer.Character
	if not TargetPlayer or TargetPlayer == Player or not Target or not Target:GetAttribute("Loaded")
		or Target:GetAttribute("Died") then
		return
	end

	self:Apply(Character, Humanoid, Target, TargetPlayer.DisplayName)
	Humanoid:UnequipTools()
end

function ShapeshiftService.KnitInit()
	InventoryService = Knit.GetService("InventoryService")
	EquipmentService = Knit.GetService("EquipmentService")
	RenderService = Knit.GetService("RenderService")
	WeaponService = Knit.GetService("WeaponService")
	BowService = Knit.GetService("BowService")
end

function ShapeshiftService.KnitStart()
	ShapeshiftService.Client.Transform:Connect(function(Player: Player, TargetUserId: any)
		if typeof(TargetUserId) ~= "number" or TargetUserId % 1 ~= 0 or math.abs(TargetUserId) > 2 ^ 53 then
			return
		end
		local Now = os.clock()
		if LastRequest[Player] and Now - LastRequest[Player] < 0.35 then
			return
		end
		LastRequest[Player] = Now
		ShapeshiftService:Transform(Player, TargetUserId)
	end)
	ShapeshiftService.Client.BreakDisguise:Connect(function(Player: Player)
		if Player.Character then
			ShapeshiftService:Clear(Player.Character)
		end
	end)
	Players.PlayerRemoving:Connect(function(Player: Player)
		LastRequest[Player] = nil
	end)
end

return ShapeshiftService
