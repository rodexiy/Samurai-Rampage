local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local RealmBuilding = require(ReplicatedStorage.Shared.RealmBuilding)

local QuestTargetController = Knit.CreateController({
	Name = "QuestTargetController",
})

local TargetTemplate = ReplicatedStorage.Assets.Billboards.QuestTarget :: BillboardGui
-- How a target at a position glides to a new one; the server moves it about once a second.
local MoveTween = TweenInfo.new(1, Enum.EasingStyle.Linear)
local TouchSize = UDim2.fromOffset(160, 160)

local Targets: { BillboardGui } = {}
local TargetAdded = Instance.new("BindableEvent")
local TargetRemoved = Instance.new("BindableEvent")

QuestTargetController.TargetAdded = TargetAdded.Event
QuestTargetController.TargetRemoved = TargetRemoved.Event

local QuestService

local Player = Players.LocalPlayer
local ClientTargetsFolder = workspace:FindFirstChild("ClientQuestTargets") or Instance.new("Folder")
ClientTargetsFolder.Name = "ClientQuestTargets"
ClientTargetsFolder.Parent = workspace

local function GetTargetSize(): UDim2
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then TouchSize else TargetTemplate.Size
end

function QuestTargetController:IsVisible(Target: BillboardGui): boolean
	if Player:GetAttribute("FirstMissionActive") and Target:GetAttribute("QuestTargetGroup") ~= "FirstMission" then
		return false
	end

	local Character = Player.Character
	if not Character or not Character:GetAttribute("InRealm") then
		return true
	end

	-- RealmService parents the character under the active realm's Players folder.
	local CharacterFolder = Character.Parent
	local Realm = CharacterFolder and CharacterFolder.Parent
	local Realms = workspace:FindFirstChild("Realms")
	local Adornee = Target.Adornee or Target.Parent
	if not Realm or not Realm:IsA("Model") or not Realms or Realm.Parent ~= Realms or not Adornee then
		return false
	end

	if Adornee:IsDescendantOf(Realm) then
		return true
	end

	-- Position targets use a local part outside the realm hierarchy.
	return Adornee:IsA("BasePart") and Adornee.Parent == ClientTargetsFolder
		and RealmBuilding.IsInside(Realm, Adornee.CFrame, Vector3.zero)
end

function QuestTargetController:CreateTarget(Title: string, Parent: Instance?, Options: any): BillboardGui?
	if not Parent then
		return
	end

	local Target = TargetTemplate:Clone()
	Target.Name = Title
	Target.Size = GetTargetSize()
	Target.Info.Text = Title:find("DONTSHOW") and "" or Title

	if typeof(Options) == "table" then
		if typeof(Options.Group) == "string" then
			Target:SetAttribute("QuestTargetGroup", Options.Group)
		end
		if Options.CompassOnly == true then
			Target:SetAttribute("CompassOnly", true)
		end
		if Options.CompassIconOnly == true then
			Target:SetAttribute("CompassIconOnly", true)
		end
		if typeof(Options.CompassMode) == "string" then
			Target:SetAttribute("CompassMode", Options.CompassMode)
		end
		if typeof(Options.CompassLabel) == "string" then
			Target:SetAttribute("CompassLabel", Options.CompassLabel)
		end
		if typeof(Options.CompassIconText) == "string" then
			Target:SetAttribute("CompassIconText", Options.CompassIconText)
		end
		if typeof(Options.CompassIconImage) == "string" then
			Target:SetAttribute("CompassIconImage", Options.CompassIconImage)
		end
		if typeof(Options.CompassMaxDistance) == "number" then
			Target:SetAttribute("CompassMaxDistance", Options.CompassMaxDistance)
		end
		if typeof(Options.WorldMaxDistance) == "number" then
			Target.MaxDistance = Options.WorldMaxDistance
		end
		if typeof(Options.WorldStudsOffset) == "Vector3" then
			Target.StudsOffset = Options.WorldStudsOffset
		end
		if typeof(Options.WorldIconImage) == "string" then
			local TargetIcon = Target:FindFirstChild("TargetIcon")
			if TargetIcon and TargetIcon:IsA("ImageLabel") then
				TargetIcon.Image = Options.WorldIconImage
			end
		end
		if typeof(Options.WorldIconColor) == "Color3" then
			local TargetIcon = Target:FindFirstChild("TargetIcon")
			if TargetIcon and TargetIcon:IsA("ImageLabel") then
				TargetIcon.ImageColor3 = Options.WorldIconColor
			end
		end
		if typeof(Options.WorldLabel) == "string" then
			Target.Info.Text = Options.WorldLabel
			Target.Info.Visible = true
		end
		if Options.WorldHideDistance == true then
			Target.Distance.Visible = false
		end
		if Options.WorldIconOnly == true then
			Target.Info.Visible = false
			Target.Distance.Visible = false
		end
	end

	Target.Parent = Parent
	Target.Enabled = not Target:GetAttribute("CompassOnly") and self:IsVisible(Target)

	table.insert(Targets, Target)
	TargetAdded:Fire(Target)
	return Target
end

-- Puts the target on the tagged model while it exists on this client. The server's positions come late, so
-- they only serve while the model is too far away to be streamed in.
local function FollowTagged(Target: BillboardGui, Tag: string)
	local function Attach(Model: Instance)
		Target.Adornee = (Model :: Model).PrimaryPart or Model :: Model
	end

	local Added = CollectionService:GetInstanceAddedSignal(Tag):Connect(Attach)
	local Removed = CollectionService:GetInstanceRemovedSignal(Tag):Connect(function()
		Target.Adornee = nil
	end)
	Target.Destroying:Once(function()
		Added:Disconnect()
		Removed:Disconnect()
	end)

	local Model = CollectionService:GetTagged(Tag)[1]
	if Model then
		Attach(Model)
	end
end

function QuestTargetController:CreateTargetAtPosition(Title: string, Position: Vector3, Options: any)
	local TargetPart = Instance.new("Part")
	TargetPart.Name = Title .. "Target"
	TargetPart.Anchored = true
	TargetPart.CanCollide = false
	TargetPart.CanQuery = false
	TargetPart.CanTouch = false
	TargetPart.Transparency = 1
	TargetPart.Size = Vector3.new(1, 1, 1)
	TargetPart.Position = Position
	TargetPart.Parent = ClientTargetsFolder

	local Target = QuestTargetController:CreateTarget(Title, TargetPart, Options)

	if Target then
		Target:SetAttribute("DestroyParentOnRemove", true)
		if typeof(Options) == "table" and typeof(Options.FollowTag) == "string" then
			FollowTagged(Target, Options.FollowTag)
		end
	end
end

-- Moves a target made with CreateTargetAtPosition.
function QuestTargetController:MoveTarget(Title: string, Position: Vector3)
	for _, Target in Targets do
		local Part = Target.Parent
		if Target.Name == Title and Target:GetAttribute("DestroyParentOnRemove") and Part and Part:IsA("BasePart") then
			TweenService:Create(Part, MoveTween, { Position = Position }):Play()
		end
	end
end

function QuestTargetController:RemoveTarget(Title: string)
	for index = #Targets, 1, -1 do
		local Target = Targets[index]
		if Target.Name == Title then
			local Parent = Target.Parent
			local DestroyParent = Target:GetAttribute("DestroyParentOnRemove")
			TargetRemoved:Fire(Target)
			Target:Destroy()
			table.remove(Targets, index)

			if DestroyParent and Parent then
				Parent:Destroy()
			end
		end
	end
end

function QuestTargetController:GetTargets(): { BillboardGui }
	return table.clone(Targets)
end

function QuestTargetController:Update()
	local Character = Player.Character
	if not Character then
		return
	end

	for index = #Targets, 1, -1 do
		local Target = Targets[index]
		local Parent = Target.Parent
		if not Parent then
			TargetRemoved:Fire(Target)
			Target:Destroy()
			table.remove(Targets, index)
			continue
		end

		local Visible = not Target:GetAttribute("CompassOnly") and self:IsVisible(Target)
		Target.Enabled = Visible
		if not Visible or not Target.Distance.Visible then
			continue
		end

		local Adornee = Target.Adornee or Parent
		local Position = if Adornee:IsA("Attachment") then Adornee.WorldPosition
			elseif Adornee:IsA("PVInstance") then Adornee:GetPivot().Position else nil
		if Position then
			local Distance = (Position - Character:GetPivot().Position).Magnitude
			Target.Distance.Text = math.floor(Distance * 0.28) .. "M"
		end
	end
end

function QuestTargetController.KnitStart()
	QuestService = Knit.GetService("QuestService")

	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		local Size = GetTargetSize()
		for _, Target in Targets do
			Target.Size = Size
		end
	end)

	Player:GetAttributeChangedSignal("FirstMissionActive"):Connect(function()
		for _, Target in Targets do
			Target.Enabled = not Target:GetAttribute("CompassOnly") and QuestTargetController:IsVisible(Target)
		end
	end)

	QuestService.CreateTargetBillboard:Connect(function(Title: string, Parent: Instance, Options: any)
		QuestTargetController:CreateTarget(Title, Parent, Options)
	end)
	QuestService.CreateTargetBillboardAtPosition:Connect(function(Title: string, Position: Vector3, Options: any)
		QuestTargetController:CreateTargetAtPosition(Title, Position, Options)
	end)
	QuestService.MoveTargetBillboard:Connect(function(Title: string, Position: Vector3)
		QuestTargetController:MoveTarget(Title, Position)
	end)
	QuestService.RemoveTargetBillboard:Connect(function(Title: string)
		QuestTargetController:RemoveTarget(Title)
	end)

	local Elapsed = 0
	RunService.Heartbeat:Connect(function(Delta: number)
		Elapsed += Delta
		if Elapsed >= 0.1 then
			Elapsed %= 0.1
			QuestTargetController:Update()
		end
	end)
end

return QuestTargetController
