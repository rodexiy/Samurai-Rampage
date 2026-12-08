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
local EffectConnections: { [Instance]: { RBXScriptConnection } } = {}
local OwnedFirePit: Model?
local Preview: Model?
local PreviewConnection: RBXScriptConnection?

local function BindEffects(Instance: Instance)
	if not Instance:IsA("Model") or EffectConnections[Instance] then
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
	local Pot = FirePit.Cooking.Pot:QueryDescendants("BasePart")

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

	local function UpdatePot()
		local Visible = FirePit:GetAttribute("HasPot") == true
		for _, Part in Pot do
			Part.Transparency = if Visible and Part.Name ~= "Part" then 0 else 1
		end
	end

	EffectConnections[FirePit] = {
		FirePit:GetAttributeChangedSignal("Lit"):Connect(UpdateFire),
		FirePit:GetAttributeChangedSignal("HasAsh"):Connect(UpdateAsh),
		FirePit:GetAttributeChangedSignal("HasPot"):Connect(UpdatePot),
	}
	UpdateFire()
	UpdateAsh()
	UpdatePot()
end

local function UnbindEffects(Instance: Instance)
	if OwnedFirePit == Instance then
		OwnedFirePit = nil
	end

	local Connections = EffectConnections[Instance]
	if Connections then
		for _, Connection in Connections do
			Connection:Disconnect()
		end
		EffectConnections[Instance] = nil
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
