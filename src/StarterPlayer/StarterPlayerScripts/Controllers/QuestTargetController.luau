local Knit = require(game.ReplicatedStorage.Packages.Knit)

local QuestTargetController = Knit.CreateController({
	Name = "QuestTargetController",
})

local TargetTemplate = game.ReplicatedStorage.Assets.Billboards.QuestTarget

local Targets = {}
local TargetAdded = Instance.new("BindableEvent")
local TargetRemoved = Instance.new("BindableEvent")

QuestTargetController.TargetAdded = TargetAdded.Event
QuestTargetController.TargetRemoved = TargetRemoved.Event

local QuestService

local Player = game.Players.LocalPlayer
local ClientTargetsFolder = workspace:FindFirstChild("ClientQuestTargets") or Instance.new("Folder")
ClientTargetsFolder.Name = "ClientQuestTargets"
ClientTargetsFolder.Parent = workspace

function QuestTargetController:IsVisible(Target: BillboardGui): boolean
	return not Player:GetAttribute("FirstMissionActive") or Target:GetAttribute("QuestTargetGroup") == "FirstMission"
end

function QuestTargetController:CreateTarget(Title: string, Parent: Instance?, Options)
	if not Parent then
		return
	end

	local Target = TargetTemplate:Clone()
	Target.Name = Title
	Target.Info.Text = Title:find("DONTSHOW") and "" or Title

	if typeof(Options) == "table" then
		if typeof(Options.Group) == "string" then
			Target:SetAttribute("QuestTargetGroup", Options.Group)
		end
		if Options.CompassOnly == true then
			Target:SetAttribute("CompassOnly", true)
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

function QuestTargetController:CreateTargetAtPosition(Title: string, Position: Vector3, Options)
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

function QuestTargetController:GetTargets()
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

		local Distance = (Parent:GetPivot().Position - Character:GetPivot().Position).Magnitude
		Target.Distance.Text = math.floor(Distance * 0.28) .. "M"
	end
end

function QuestTargetController.KnitStart()
	QuestService = Knit.GetService("QuestService")
	Player:GetAttributeChangedSignal("FirstMissionActive"):Connect(function()
		for _, Target in Targets do
			Target.Enabled = not Target:GetAttribute("CompassOnly") and QuestTargetController:IsVisible(Target)
		end
	end)

	QuestService.CreateTargetBillboard:Connect(function(Title: string, Parent: Instance, Options)
		QuestTargetController:CreateTarget(Title, Parent, Options)
	end)
	QuestService.CreateTargetBillboardAtPosition:Connect(function(Title: string, Position: Vector3, Options)
		QuestTargetController:CreateTargetAtPosition(Title, Position, Options)
	end)
	QuestService.RemoveTargetBillboard:Connect(function(Title: string)
		QuestTargetController:RemoveTarget(Title)
	end)

	while true do
		QuestTargetController:Update()
		task.wait(0.1)
	end
end

return QuestTargetController
