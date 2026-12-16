local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local DeepCopy = require(ReplicatedStorage.Shared.Utils.DeepCopy)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

local FloorDropService = Knit.CreateService({
	Name = "FloorDropService",
	Client = {},
})

local RenderService
local InventoryService
local ItemService
local LayerService

local EXPIRATION = 10 * 60
local RADIUS = 8
local TRIES = 10

local DropItems = {}

local DropItemClass = {}
DropItemClass.__index = DropItemClass

-- A drop belongs to the Layer it was dropped in: Layer when given, else the owner's, else the public world.
function DropItemClass.new(Name: string, Amount: number, Position: Vector3, Player: Player?, Layer: number?)
	local self = setmetatable({}, DropItemClass)
	self.Name = Name
	self.Amount = Amount
	self.Position = Position
	self.UserId = Player and Player.UserId or 0
	self.Layer = Layer or (Player and LayerService:GetLayer(Player)) or LayerUtil.PublicLayerId
	self.Id = HttpService:GenerateGUID(false):gsub("-", ""):sub(1, 8)
	self.ExpirationTask = self:StartExpiration()

	DropItems[self.Id] = self

	return self
end

-- Layer makes RenderService deliver the drop only to players of its Layer. The holder stands in for
-- a character so the drop also reaches a player whose character has not spawned yet.
function DropItemClass:GetRenderData(): { [string]: any }
	return {
		Name = self.Name,
		Amount = self.Amount,
		Id = self.Id,
		Position = self.Position,
		UseDroppedItem = self.UseDroppedItem,
		Layer = self.Layer,
		Character = ReplicatedStorage.Assets.RenderHolder,
		RootCFrame = CFrame.new(self.Position),
	}
end

function DropItemClass:CanBeSeenBy(Player: Player): boolean
	return (self.UserId == 0 or self.UserId == Player.UserId) and LayerService:GetLayer(Player) == self.Layer
end

function DropItemClass:Render()
	if self.UserId == 0 then
		RenderService:RenderForAllPlayers("FloorDrop", "Drop", self:GetRenderData())
		return
	end
	local Player = Players:GetPlayerByUserId(self.UserId)
	if not Player then
		return
	end
	RenderService:RenderForPlayer(Player, "FloorDrop", "Drop", self:GetRenderData())
end

function DropItemClass:StartExpiration()
	return task.delay(EXPIRATION, function()
		if self and self.Id then
			self:Destroy()
		end
	end)
end

function DropItemClass:Destroy()
	DropItems[self.Id] = nil

	RenderService:RenderForAllPlayers("FloorDrop", "Remove", { Id = self.Id, Layer = self.Layer })
	pcall(function()
		task.cancel(self.ExpirationTask)
	end)

	for index in self do
		self[index] = nil
	end
end

function DropItemClass:Claim(Player: Player)
	if self.Claimed or (self.UserId ~= 0 and self.UserId ~= Player.UserId) then
		return
	end
	if LayerService:GetLayer(Player) ~= self.Layer then
		return
	end
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	if not Root or not Humanoid or Humanoid.Health <= 0 or (Root.Position - self.Position).Magnitude > 12 then
		return
	end
	local Data = if self.ItemData then DeepCopy(self.ItemData) else ItemService:CreateItem(self.Name, self.Amount)
	if not Data then
		return
	end
	Data.Stack = self.Amount

	self.Claimed = true
	local Added = InventoryService:GiveItemToPlayer(Player, Data)
	if Added >= self.Amount then
		self:Destroy()
	else
		self.Amount -= Added
		self.Claimed = false
		if Added > 0 then
			self:Render()
		end
	end
end
local RayParams = RaycastParams.new()
RayParams.FilterType = Enum.RaycastFilterType.Exclude

function FloorDropService:GetAvailablePosition(Position: Vector3, tryCount: number?): Vector3
	tryCount = tryCount or TRIES
	RayParams.FilterDescendantsInstances = { workspace.Entity, workspace.NPCs, workspace.FaceHeadFolder }
	local RadiusOffset =
		Vector3.new(math.random(-RADIUS * 10, RADIUS * 10) / 10, RADIUS, math.random(-RADIUS * 10, RADIUS * 10) / 10)

	local ray = workspace:Raycast(Position + RadiusOffset, Vector3.new(0, -RADIUS * 2, 0), RayParams)
	if ray then
		return ray.Position
	end

	if tryCount > 0 then
		return self:GetAvailablePosition(Position, tryCount - 1)
	end

	return Position
end

-- Layer is the Layer of whoever dropped the item; it defaults to the public world.
function FloorDropService:DropInventoryItem(ItemData: { [string]: any }, Amount: number, Position: Vector3, Layer: number?): boolean
	local Template = ReplicatedStorage.Assets.Models:FindFirstChild("DroppedItem")
	if not Template or not Template:IsA("Model") or not Template:FindFirstChildWhichIsA("BasePart", true) then
		return false
	end

	local AvailablePosition = self:GetAvailablePosition(Position, TRIES)
	local Item = DropItemClass.new(ItemData.Name, Amount, AvailablePosition, nil, Layer)
	Item.ItemData = DeepCopy(ItemData)
	Item.ItemData.Stack = Amount
	Item.UseDroppedItem = true
	Item:Render()
	return true
end

-- Drops land in Layer when given, else in the Layer of Player, else in the public world.
function FloorDropService:DropItems(
	Items: { { Name: string, Amount: number } },
	Position: Vector3,
	Player: Player?,
	Layer: number?
)
	for _, ItemData in Items do
		local AvailablePosition = self:GetAvailablePosition(Position, TRIES)
		if not AvailablePosition then
			continue
		end

		local Item = DropItemClass.new(ItemData.Name, ItemData.Amount, AvailablePosition, Player, Layer)
		Item:Render()
	end
end

-- Sends every drop the player is allowed to see in the Layer they are in now. The client clears the
-- drops of the Layer it left by itself.
function FloorDropService:RenderDropsForPlayer(Player: Player)
	for _, Item in DropItems do
		if Item:CanBeSeenBy(Player) then
			RenderService:RenderForPlayer(Player, "FloorDrop", "Drop", Item:GetRenderData())
		end
	end
end

function FloorDropService:ClaimItem(Player: Player, Id: string)
	if typeof(Id) ~= "string" then
		return
	end
	local Item = DropItems[Id]
	if Item then
		Item:Claim(Player)
	end
end
function FloorDropService.Client:ClaimItem(Player: Player, Id: string)
	self.Server:ClaimItem(Player, Id)
end

function FloorDropService.KnitInit()
	RenderService = Knit.GetService("RenderService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	LayerService = Knit.GetService("LayerService")
end

function FloorDropService.KnitStart()
	LayerService:OnLayerChanged(function(Subject: Instance)
		if Subject:IsA("Player") then
			FloorDropService:RenderDropsForPlayer(Subject)
		end
	end)

	-- Drops that already exist reach a joining player once their client can render them.
	Players.PlayerAdded:Connect(function(Player: Player)
		Player:GetAttributeChangedSignal("KnitClientLoaded"):Once(function()
			FloorDropService:RenderDropsForPlayer(Player)
		end)
	end)
end

return FloorDropService
