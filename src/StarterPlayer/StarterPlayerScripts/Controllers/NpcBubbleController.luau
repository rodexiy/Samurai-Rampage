local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

local NpcBubbleController = Knit.CreateController({ Name = "NpcBubbleController" })

local ANCHOR_NAME = "NpcBubbleAnchor"
local HEIGHT_OFFSET = Vector3.new(0, 1.5, 0)

local function GetAnchor(Head: BasePart): BasePart
	local Existing = Head:FindFirstChild(ANCHOR_NAME)
	if Existing and Existing:IsA("BasePart") then
		return Existing
	end

	local Anchor = Instance.new("Part")
	Anchor.Name = ANCHOR_NAME
	Anchor.Size = Head.Size
	Anchor.CFrame = Head.CFrame + HEIGHT_OFFSET
	Anchor.Transparency = 1
	Anchor.Massless = true
	Anchor.CanCollide = false
	Anchor.CanTouch = false
	Anchor.CanQuery = false

	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = Head
	Weld.Part1 = Anchor
	Weld.Parent = Anchor

	Anchor.Parent = Head
	return Anchor
end

function NpcBubbleController:Show(Character: Model, Message: string): boolean
	local Head = Character:FindFirstChild("Head")
	if not Head or not Head:IsA("BasePart") or not Head:IsDescendantOf(workspace) then
		return false
	end
	if not LayerUtil.CanLocalPlayerSee(Character) then
		return false
	end

	TextChatService:DisplayBubble(GetAnchor(Head), Message)
	return true
end

function NpcBubbleController.KnitStart()
	local BubbleEvent = ReplicatedStorage.Assets.Public.BubbleEvent :: RemoteEvent
	BubbleEvent.OnClientEvent:Connect(function(Message: string, Position: Vector3)
		for _, Part in workspace:GetPartBoundsInRadius(Position, 2) do
			local Character = Part.Parent
			if not Character or not Character:IsA("Model") or not Character:GetAttribute("IsAI")
				or Character:GetAttribute("WorkBubble") then
				continue
			end

			if NpcBubbleController:Show(Character, Message) then
				Character:SetAttribute("WorkBubble", true)
				task.delay(1, function()
					Character:SetAttribute("WorkBubble", nil)
				end)
			end
		end
	end)
end

return NpcBubbleController
