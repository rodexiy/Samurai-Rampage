local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local FirePitPlacement = require(ReplicatedStorage.Shared.FirePitPlacement)
local RainExposure = require(ReplicatedStorage.Shared.Utils.RainExposure)
local Water = require(ReplicatedStorage.Shared.Utils.Water)

local FirePitService = Knit.CreateService({
	Name = "FirePitService",
	Client = {
		OpenCooking = Knit.CreateSignal(),
	},
})

local BURN_TIME = 5 * 60
local ASH_TIME = 5 * 60
local RAIN_TIME = 10
local CHECK_INTERVAL = 0.5
local ASH_SURFACE_OFFSET = 0.2

type FirePitState = { Lit: boolean, ExpiresAt: number, RainSince: number? }

local FirePits: { [Model]: FirePitState } = {}
local FirePitsByOwner: { [number]: Model } = {}
local FirePitFolder: Folder
local CheckingFirePits = false
local SkyParams = RaycastParams.new()

local InventoryService
local WeatherService
local AlertService
local LayerService

local function GetUsableCharacter(Player: Player): Model?
	local Character = Player.Character
	if
		not Character
		or not Character.PrimaryPart
		or not Character:IsDescendantOf(workspace)
		or Character:GetAttribute("Died")
		or Player:GetAttribute("InIntroCutscene")
		or Water.BlocksActions(Character)
	then
		return nil
	end

	return Character
end

local function Extinguish(FirePit: Model, State: FirePitState, Now: number)
	State.Lit = false
	State.ExpiresAt = Now + ASH_TIME
	State.RainSince = nil

	FirePit:SetAttribute("HasAsh", true)
	FirePit:SetAttribute("Lit", false)
end

local function CheckFirePits()
	local Now = os.clock()
	local Raining = WeatherService:IsRaining()
	if Raining then
		local Excluded: { Instance } = { FirePitFolder }
		for _, Player in Players:GetPlayers() do
			if Player.Character then
				table.insert(Excluded, Player.Character)
			end
		end
		RainExposure.ConfigureFilter(SkyParams, Excluded)
	end

	for FirePit, State in FirePits do
		if Now >= State.ExpiresAt then
			if State.Lit then
				Extinguish(FirePit, State, Now)
			else
				FirePits[FirePit] = nil
				FirePit:Destroy()
			end
		elseif State.Lit then
			if Raining and not RainExposure.FindSurface(FirePit:GetPivot().Position, 0, SkyParams) then
				State.RainSince = State.RainSince or Now
				if Now - State.RainSince >= RAIN_TIME then
					Extinguish(FirePit, State, Now)
				end
			else
				State.RainSince = nil
			end
		end
	end

	CheckingFirePits = next(FirePits) ~= nil
	if CheckingFirePits then
		task.delay(CHECK_INTERVAL, CheckFirePits)
	end
end

function FirePitService:CanUse(Player: Player, Target: Model?): boolean
	if typeof(Target) ~= "Instance" or not Target:IsA("Model") or Target.Parent ~= FirePitFolder then
		return false
	end

	local State = FirePits[Target]
	local Character = GetUsableCharacter(Player)
	local Root = Character and Character.PrimaryPart
	if not State or not Root or not Character or (not State.Lit and os.clock() >= State.ExpiresAt) then
		return false
	end

	local Direction = Target:GetPivot().Position - Root.Position
	if Direction.Magnitude > FirePitPlacement.UseDistance then
		return false
	end

	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude
	Params.FilterDescendantsInstances = { Character, Target }
	Params.RespectCanCollide = true
	return workspace:Raycast(Root.Position, Direction, Params) == nil
end

function FirePitService:OnCrafted(FirePit: Model, UsesCookingPot: boolean)
	local State = FirePits[FirePit]
	if not State then
		return
	end

	State.Lit = true
	State.ExpiresAt = os.clock() + BURN_TIME
	FirePit:SetAttribute("Lit", true)
	if UsesCookingPot then
		FirePit:SetAttribute("HasPot", true)
	end
end

local function CreateFirePit(Pivot: CFrame, OwnerUserId: number): Model
	local FirePit = FirePitPlacement.GetTemplate():Clone()
	FirePit.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	FirePit:PivotTo(Pivot)
	FirePit:SetAttribute("OwnerUserId", OwnerUserId)
	FirePit:SetAttribute("Lit", true)
	FirePit:SetAttribute("HasAsh", false)
	FirePit:SetAttribute("HasPot", false)

	-- The ash decal's top face is the placement reference plane.
	local AshOffset = Pivot.UpVector * ASH_SURFACE_OFFSET
	for _, Part in FirePit.Ash:QueryDescendants("BasePart") :: { BasePart } do
		Part.CFrame += AshOffset
	end

	for _, Part in FirePit:QueryDescendants("BasePart") do
		Part.Anchored = true
		if not Part:IsDescendantOf(FirePit.Rocks) then
			Part.CanCollide = false
			Part.CanTouch = false
			Part.CanQuery = false
		end
	end

	local PromptPart = Instance.new("Part")
	PromptPart.Name = "CookingPrompt"
	PromptPart.Size = Vector3.one
	PromptPart.CFrame = Pivot
	PromptPart.Anchored = true
	PromptPart.Transparency = 1
	PromptPart.CanCollide = false
	PromptPart.CanTouch = false
	PromptPart.CanQuery = false
	PromptPart.Parent = FirePit
	FirePit.PrimaryPart = PromptPart

	local Prompt = Instance.new("ProximityPrompt")
	Prompt.ObjectText = "Fire Pit"
	Prompt.ActionText = "Cook"
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt.KeyboardKeyCode = Enum.KeyCode.F
	Prompt.MaxActivationDistance = FirePitPlacement.UseDistance
	Prompt.Triggered:Connect(function(Player: Player)
		if LayerService:CanInteract(Player, FirePit) and FirePitService:CanUse(Player, FirePit) then
			FirePitService.Client.OpenCooking:Fire(Player, FirePit)
		end
	end)
	Prompt.Parent = FirePit

	FirePit.Destroying:Connect(function()
		FirePits[FirePit] = nil
		if FirePitsByOwner[OwnerUserId] == FirePit then
			FirePitsByOwner[OwnerUserId] = nil
		end
	end)
	CollectionService:AddTag(FirePit, FirePitPlacement.Tag)
	return FirePit
end

function FirePitService:Place(Player: Player)
	local Character = GetUsableCharacter(Player)
	local Root = Character and Character.PrimaryPart
	local Tool = Character and Character:FindFirstChildWhichIsA("Tool")
	if not Character or not Root or not Tool or Tool.Name ~= FirePitPlacement.ItemName then
		return
	end

	local StackId = Tool:GetAttribute("Id")
	local Stack = if typeof(StackId) == "string" then InventoryService:GetPlayerStack(Player, StackId) else nil
	if not Stack or Stack.Name ~= FirePitPlacement.ItemName or Stack.Stack < 1 then
		return
	end

	local OwnerUserId = Player.UserId
	local PreviousFirePit = FirePitsByOwner[OwnerUserId]
	local Query = FirePitPlacement.CreateQuery(Character, PreviousFirePit)
	local Pivot, CanPlace = FirePitPlacement.Resolve(Root.CFrame, Query)
	if not CanPlace then
		AlertService:AlertPlayer(Player, "Find clear, solid ground for the fire pit.", "Warn")
		return
	end

	local FirePit = CreateFirePit(Pivot, OwnerUserId)
	InventoryService:RemoveItemFromPlayer(Player, Stack.Name, 1, false, StackId)

	PreviousFirePit = FirePitsByOwner[OwnerUserId]
	FirePitsByOwner[OwnerUserId] = FirePit
	FirePits[FirePit] = { Lit = true, ExpiresAt = os.clock() + BURN_TIME }
	FirePit.Parent = FirePitFolder
	if PreviousFirePit then
		FirePits[PreviousFirePit] = nil
		PreviousFirePit:Destroy()
	end

	if not CheckingFirePits then
		CheckFirePits()
	end
end

function FirePitService.KnitInit()
	InventoryService = Knit.GetService("InventoryService")
	WeatherService = Knit.GetService("WeatherService")
	AlertService = Knit.GetService("AlertService")
	LayerService = Knit.GetService("LayerService")

	FirePitFolder = Instance.new("Folder")
	FirePitFolder.Name = "FirePits"
	FirePitFolder.Parent = workspace
end

return FirePitService
