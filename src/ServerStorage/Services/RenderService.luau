local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)

local RenderService = Knit.CreateService({
	Name = "RenderService",
	Client = {
		Render = Knit.CreateSignal(),
	},
})

local EFFECT_RADIUS = 250
local CosmeticEvent: UnreliableRemoteEvent
local LayerService

-- Where an effect comes from, for the Layer filter. Effects bound to an entity use that entity.
-- Position-only effects must say so with Data.Layer (a Layer id); with neither, the effect is global.
function RenderService:GetLayerSource(Data: { [string]: any }?): (Instance | number)?
	if typeof(Data) ~= "table" then
		return nil
	end
	if typeof(Data.Layer) == "number" then
		return Data.Layer
	end

	for _, Key in { "Attacker", "Character" } do
		local Subject = Data[Key]
		if typeof(Subject) == "Instance" and Subject ~= ReplicatedStorage.Assets.RenderHolder then
			return Subject
		end
	end
	return nil
end

-- Every entity bound to the effect must be perceivable by the player, not only its source.
function RenderService:CanPlayerReceive(Player: Player, Data: { [string]: any }?): boolean
	if typeof(Data) ~= "table" then
		return true
	end
	if typeof(Data.Layer) == "number" and not LayerService:CanPlayerSee(Player, Data.Layer) then
		return false
	end

	for _, Key in { "Attacker", "Character" } do
		local Subject = Data[Key]
		if typeof(Subject) == "Instance" and Subject ~= ReplicatedStorage.Assets.RenderHolder
			and not LayerService:CanPlayerSee(Player, Subject) then
			return false
		end
	end
	return true
end

-- Players within Radius of any position that share the Layer of Source. Source defaults to the
-- listed characters; pass a Layer id for effects that only have a position.
function RenderService:GetNearbyPlayers(
	Positions: { Vector3 },
	Radius: number,
	Characters: { Model }?,
	Source: (Instance | number)?
): { [Player]: boolean }
	local Recipients: { [Player]: boolean } = {}
	local Sources: { Instance | number } = if Source ~= nil then { Source } else {}
	for _, Character in Characters or {} do
		if Source == nil then
			table.insert(Sources, Character)
		end
	end

	local function CanReceive(Player: Player): boolean
		for _, Item in Sources do
			if not LayerService:CanPlayerSee(Player, Item) then
				return false
			end
		end
		return true
	end

	for _, Character in Characters or {} do
		local Player = Players:GetPlayerFromCharacter(Character)
		if Player and CanReceive(Player) then
			Recipients[Player] = true
		end
	end

	local RadiusSquared = Radius * Radius
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		local Root = Character and Character.PrimaryPart
		if Recipients[Player] or not Root or not Root:IsDescendantOf(workspace) or not CanReceive(Player) then
			continue
		end

		for _, Position in Positions do
			local Offset = Root.Position - Position
			if Offset:Dot(Offset) <= RadiusSquared then
				Recipients[Player] = true
				break
			end
		end
	end

	return Recipients
end

function RenderService:WeldConstraint(Part0: BasePart, Part1: BasePart)
	if Part0:IsA("Model") then
		Part0 = Part0.PrimaryPart or Part0:FindFirstChildWhichIsA("BasePart")
	end
	if Part1:IsA("Model") then
		Part1 = Part1.PrimaryPart or Part1:FindFirstChildWhichIsA("BasePart")
	end
	local Constraint = Instance.new("WeldConstraint")
	Constraint.Part0 = Part0
	Constraint.Part1 = Part1
	Constraint.Parent = Part1

	Part1.Anchored = false
	return Constraint
end

local function CreateRenderData(Module: string, Effect: string, Data: { any })
	local Data = Data or {}
	if typeof(Data) == "table" then
		if not Data.RootCFrame and Data.Attacker then
			Data.RootCFrame = Data.Attacker:GetPivot()
		end
		if not Data.RootCFrame and Data.Character then
			Data.RootCFrame = Data.Character:GetPivot()
		end
	end

	local RenderData = {
		Module = Module,
		Effect = Effect,
	}

	for key, value in Data do
		RenderData[key] = value
	end

	-- Clients drop effects from a Layer they already left while the event was in transit.
	local Source = RenderService:GetLayerSource(RenderData)
	RenderData.Layer = if typeof(Source) == "number" then Source elseif Source then LayerService:GetLayer(Source) else nil

	return RenderData
end

function RenderService:RenderForPlayer(Player: Player, Module: string, Effect: string, Data: { any })
	if Player:IsA("Model") then
		Player = Players:GetPlayerFromCharacter(Player)
	end

	if not Player then
		return
	end

	local Data = Data or {}
	if not Data.Character then
		Data.Character = Player.Character
	end
	if not RenderService:CanPlayerReceive(Player, Data) then
		return
	end
	RenderService.Client.Render:Fire(Player, CreateRenderData(Module, Effect, Data))
end

function RenderService:RenderForCharacter(Character: Model, Module: string, Effect: string, Data: { any })
	local Player = Players:GetPlayerFromCharacter(Character)
	if not Player or not RenderService:CanPlayerReceive(Player, Data) then
		return
	end
	RenderService.Client.Render:Fire(Player, CreateRenderData(Module, Effect, Data))
end

function RenderService:RenderForCharacters(Characters: { Model }, Module: string, Effect: string, Data: { any })
	for _, Character in Characters do
		RenderService:RenderForCharacter(Character, Module, Effect, Data)
	end
end

function RenderService:RenderForPlayers(Players: { Player }, Module: string, Effect: string, Data: { any })
	local Players = Players or game.Players:GetPlayers()
	for _, Player in Players do
		if RenderService:CanPlayerReceive(Player, Data) then
			RenderService.Client.Render:Fire(Player, CreateRenderData(Module, Effect, Data))
		end
	end
end

-- Reaches every player that shares the Layer of the effect. Effects with no entity and no
-- Data.Layer are global and reach everyone.
function RenderService:RenderForAllPlayers(Module: string, Effect: string, Data: { any })
	local RenderData = CreateRenderData(Module, Effect, Data)
	if not Data.Character then
		RenderData.Character = ReplicatedStorage.Assets.RenderHolder
	end
	if RenderService:GetLayerSource(Data) == nil then
		RenderService.Client.Render:FireAll(RenderData)
		return
	end

	for _, Player in Players:GetPlayers() do
		if RenderService:CanPlayerReceive(Player, Data) then
			RenderService.Client.Render:Fire(Player, RenderData)
		end
	end
end

function RenderService:RenderNearby(
	Module: string,
	Effect: string,
	Data: { [string]: any },
	Position: Vector3?,
	Cosmetic: boolean?
)
	local Character = Data.Character
	local Attacker = Data.Attacker
	local Origin = if Character then Character:GetPivot().Position elseif Attacker then Attacker:GetPivot().Position else Position
	if not Origin then
		return
	end

	local Positions = if Position then { Origin, Position } else { Origin }
	local Recipients = self:GetNearbyPlayers(Positions, EFFECT_RADIUS, { [1] = Character, [2] = Attacker }, Data.Layer)
	local RenderData = CreateRenderData(Module, Effect, Data)
	RenderData.Character = Character or ReplicatedStorage.Assets.RenderHolder
	for Player in Recipients do
		if not self:CanPlayerReceive(Player, Data) then
			continue
		end
		if Cosmetic then
			CosmeticEvent:FireClient(Player, RenderData)
		else
			self.Client.Render:Fire(Player, RenderData)
		end
	end
end

function RenderService:Emit(particle)
	local function emitParticle()
		if particle:GetAttribute("EmitDuration") and particle:GetAttribute("EmitDuration") > 0 then
			particle.Enabled = true
			task.delay(particle:GetAttribute("EmitDuration"), function()
				particle.Enabled = false
			end)
		end

		particle:Emit(particle:GetAttribute("EmitCount"))
	end

	if particle:GetAttribute("EmitDelay") then
		task.delay(particle:GetAttribute("EmitDelay"), function()
			emitParticle()
		end)
	else
		emitParticle()
	end
end

function RenderService:StopParticles(parent)
	for _, Particle in parent:GetDescendants() do
		if Particle:IsA("ParticleEmitter") then
			Particle.Enabled = false
		end
	end
end

function RenderService:EmitParticles(parent)
	for i, v in ipairs(parent:GetDescendants()) do
		if not v:IsA("ParticleEmitter") then
			continue
		end

		RenderService:Emit(v)
	end
end

function RenderService.KnitInit()
	LayerService = Knit.GetService("LayerService")

	local Assets = ReplicatedStorage.Assets
	local Events = Assets:FindFirstChild("Events")
	if not Events then
		Events = Instance.new("Folder")
		Events.Name = "Events"
		Events.Parent = Assets
	end

	local Existing = Events:FindFirstChild("CombatCosmetics")
	if Existing then
		assert(Existing:IsA("UnreliableRemoteEvent"), "Assets.Events.CombatCosmetics must be an UnreliableRemoteEvent")
		CosmeticEvent = Existing
	else
		CosmeticEvent = Instance.new("UnreliableRemoteEvent")
		CosmeticEvent.Name = "CombatCosmetics"
		CosmeticEvent.Parent = Events
	end

	local VFXFolder = Instance.new("Folder")
	VFXFolder.Name = "VFX"
	VFXFolder.Parent = workspace
end

return RenderService
