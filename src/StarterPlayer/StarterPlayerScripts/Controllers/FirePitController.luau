local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FirePitPlacement = require(ReplicatedStorage.Shared.FirePitPlacement)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local FirePitController = Knit.CreateController({ Name = "FirePitController" })

local Player = Players.LocalPlayer
local VALID_COLOR = Color3.fromRGB(92, 208, 117)
local INVALID_COLOR = Color3.fromRGB(229, 75, 59)
local FISH_SPACING = 2
local FISH_MOUNT_OVERLAP = 0.23
-- MainStick's local Z is the fire pit's vertical axis.
local FISH_MOUNT_ROTATION = CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(math.pi / 2, 0, 0)
local EffectCleanups: { [Instance]: () -> () } = {}
local OwnedFirePit: Model?
local Preview: Model?
local PreviewConnection: RBXScriptConnection?

type HangingFish = { Part: BasePart, Rotation: CFrame, Length: number }

local function CloneHangingFish(Item: Instance): HangingFish?
	local FishName = Item:GetAttribute("RawItemName")
	if typeof(FishName) ~= "string" then
		return nil
	end

	local Tool = ReplicatedStorage.Assets.Tools:FindFirstChild(FishName)
	local Handle = Tool and Tool:FindFirstChild("Handle")
	local Mesh = Tool and Tool:FindFirstChild("Fish")
	if not Handle or not Handle:IsA("BasePart") or not Mesh or not Mesh:IsA("BasePart") then
		return nil
	end

	local Fish = Mesh:Clone()
	Fish.Name = FishName
	Fish.Anchored = true
	Fish.CanCollide = false
	Fish.CanTouch = false
	Fish.CanQuery = false

	-- The tool handles give every species a common hanging axis.
	return {
		Part = Fish,
		Rotation = FISH_MOUNT_ROTATION * Handle.CFrame:ToObjectSpace(Mesh.CFrame).Rotation,
		Length = math.max(Mesh.Size.X, Mesh.Size.Y, Mesh.Size.Z),
	}
end

local function BindCookingVisuals(FirePit: Model): () -> ()
	local CookingItems = FirePit.CookingItems :: Folder
	local PotParts = FirePit.Cooking.Pot:QueryDescendants("BasePart") :: { BasePart }
	local Sticks = FirePit.Cooking.Sticks :: Folder
	local StickParts = Sticks:QueryDescendants("BasePart") :: { BasePart }
	local MainStick = Sticks.MainStick :: BasePart
	local FishByItem: { [Instance]: HangingFish } = {}

	local function UpdateCooking()
		local HasPot, HasSticks = false, false
		local FishOnStick: { HangingFish } = {}
		for _, Item in CookingItems:GetChildren() do
			local Method = Item:GetAttribute("CookingMethod")
			if Method == "Sticks" then
				HasSticks = true
				local Fish = FishByItem[Item] or CloneHangingFish(Item)
				if Fish then
					FishByItem[Item] = Fish
					table.insert(FishOnStick, Fish)
				end
			elseif Method == "Pot" then
				HasPot = true
			end
		end

		for _, Part in PotParts do
			Part.Transparency = if HasPot and not HasSticks and Part.Name ~= "Part" then 0 else 1
		end
		for _, Part in StickParts do
			Part.Transparency = if HasSticks then 0 else 1
		end

		-- MainStick's local Y runs along the rack and its local Z points up.
		local Center = (#FishOnStick + 1) / 2
		for Index, Fish in FishOnStick do
			local AlongStick = (Index - Center) * FISH_SPACING
			local BelowStick = (MainStick.Size.Z + Fish.Length) / 2 - FISH_MOUNT_OVERLAP
			Fish.Part.CFrame = MainStick.CFrame * CFrame.new(0, AlongStick, -BelowStick) * Fish.Rotation
			Fish.Part.Parent = MainStick
		end
	end

	local Added = CookingItems.ChildAdded:Connect(UpdateCooking)
	local Removed = CookingItems.ChildRemoved:Connect(function(Item: Instance)
		local Fish = FishByItem[Item]
		if Fish then
			FishByItem[Item] = nil
			Fish.Part:Destroy()
		end
		UpdateCooking()
	end)
	UpdateCooking()

	return function()
		Added:Disconnect()
		Removed:Disconnect()
		for _, Fish in FishByItem do
			Fish.Part:Destroy()
		end
	end
end

local function BindEffects(Instance: Instance)
	if not Instance:IsA("Model") or EffectCleanups[Instance] then
		return
	end

	local FirePit = Instance
	if FirePit:GetAttribute("OwnerUserId") == Player.UserId then
		OwnedFirePit = FirePit
	end

	local FlameEffects = {}
	for _, Source in FirePit.VFX:GetChildren() do
		if Source.Name == "Fire" then
			for _, Effect in Source:QueryDescendants("ParticleEmitter, Light, Sound") do
				table.insert(FlameEffects, Effect)
			end
		end
	end

	local Logs = FirePit.Logs:QueryDescendants("BasePart")
	local AshParts = FirePit.Ash:QueryDescendants("BasePart") :: { BasePart }
	local AshDecals = FirePit.Ash:QueryDescendants("Decal") :: { Decal }

	local function UpdateFire()
		local Lit = FirePit:GetAttribute("Lit") == true
		for _, Effect in FlameEffects do
			if Effect:IsA("Sound") then
				Effect.Playing = Lit
			elseif Effect:IsA("Light") or Effect:IsA("ParticleEmitter") then
				Effect.Enabled = Lit
			end
		end

		for _, Log in Logs do
			Log.LocalTransparencyModifier = if Lit then 0 else 1
		end
	end

	local function UpdateAsh()
		local Transparency = if FirePit:GetAttribute("HasAsh") == true then 0 else 1
		for _, Part in AshParts do
			Part.Transparency = Transparency
		end
		for _, Decal in AshDecals do
			Decal.Transparency = Transparency
		end
	end

	local FireChanged = FirePit:GetAttributeChangedSignal("Lit"):Connect(UpdateFire)
	local AshChanged = FirePit:GetAttributeChangedSignal("HasAsh"):Connect(UpdateAsh)
	local CleanupCooking = BindCookingVisuals(FirePit)
	EffectCleanups[FirePit] = function()
		FireChanged:Disconnect()
		AshChanged:Disconnect()
		CleanupCooking()
	end

	UpdateFire()
	UpdateAsh()
end

local function UnbindEffects(Instance: Instance)
	if OwnedFirePit == Instance then
		OwnedFirePit = nil
	end

	local Cleanup = EffectCleanups[Instance]
	if Cleanup then
		EffectCleanups[Instance] = nil
		Cleanup()
	end
end

local function ClearPreview()
	if PreviewConnection then
		PreviewConnection:Disconnect()
		PreviewConnection = nil
	end
	if Preview then
		Preview:Destroy()
		Preview = nil
	end
end

local function StartPreview(Character: Model)
	if Preview then
		return
	end

	local Ghost = FirePitPlacement.ClonePreview()
	Ghost.Name = "FirePitPreview"
	local PreviewParts = Ghost:QueryDescendants("BasePart") :: { BasePart }
	for _, Part in PreviewParts do
		Part.Anchored = true
		Part.CanCollide = false
		Part.CanTouch = false
		Part.CanQuery = false
		Part.CastShadow = false
		Part.LocalTransparencyModifier = 0.45
		Part.Material = Enum.Material.Neon
		if Part:IsA("MeshPart") then
			Part.TextureID = ""
		end
	end

	local Highlight = Instance.new("Highlight")
	Highlight.Adornee = Ghost
	Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	Highlight.FillTransparency = 0.7
	Highlight.Parent = Ghost

	local PreviousFirePit = OwnedFirePit
	local Query = FirePitPlacement.CreateQuery(Character, PreviousFirePit)
	local DisplayedColor: Color3?
	local Elapsed = 0
	local function Update(DeltaTime: number)
		Elapsed += DeltaTime
		if Elapsed < 1 / 30 then
			return
		end
		Elapsed %= 1 / 30

		local Root = Character.PrimaryPart
		if not Root or Character:GetAttribute("Died") or Water.BlocksActions(Character) then
			Ghost.Parent = nil
			return
		end

		if PreviousFirePit ~= OwnedFirePit then
			PreviousFirePit = OwnedFirePit
			Query = FirePitPlacement.CreateQuery(Character, PreviousFirePit)
		end

		local Pivot, CanPlace = FirePitPlacement.Resolve(Root.CFrame, Query)
		Ghost:PivotTo(Pivot)
		local Color = if CanPlace then VALID_COLOR else INVALID_COLOR
		if Color ~= DisplayedColor then
			DisplayedColor = Color
			for _, Part in PreviewParts do
				Part.Color = Color
			end
			Highlight.FillColor = Color
			Highlight.OutlineColor = Color
		end
		Ghost.Parent = workspace
	end

	Preview = Ghost
	Update(1 / 30)
	PreviewConnection = RunService.RenderStepped:Connect(Update)
end

local function BindCharacter(Character: Model)
	ClearPreview()

	local function UpdateTool(Child: Instance)
		if Player.Character ~= Character or not Child:IsA("Tool") or Child.Name ~= FirePitPlacement.ItemName then
			return
		end

		if Child.Parent == Character then
			StartPreview(Character)
		else
			ClearPreview()
		end
	end

	Character.ChildAdded:Connect(UpdateTool)
	Character.ChildRemoved:Connect(UpdateTool)
	local Tool = Character:FindFirstChildWhichIsA("Tool")
	if Tool then
		UpdateTool(Tool)
	end
end

function FirePitController.KnitStart()
	CollectionService:GetInstanceAddedSignal(FirePitPlacement.Tag):Connect(BindEffects)
	CollectionService:GetInstanceRemovedSignal(FirePitPlacement.Tag):Connect(UnbindEffects)
	for _, FirePit in CollectionService:GetTagged(FirePitPlacement.Tag) do
		BindEffects(FirePit)
	end

	Player.CharacterAdded:Connect(BindCharacter)
	Player.CharacterRemoving:Connect(ClearPreview)
	if Player.Character then
		BindCharacter(Player.Character)
	end
end

return FirePitController
