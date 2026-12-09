local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Appearance = require(ReplicatedStorage.Shared.Utils.ShapeshiftAppearance)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)

local ShapeshiftController = Knit.CreateController({ Name = "ShapeshiftController" })
local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local ShapeshiftService

local Gui: ScreenGui?
local Search: TextBox?
local Target: Player?
local LastText = ""
local Query = ""
local CharacterConnections: { RBXScriptConnection } = {}

local function GetTargets(): { Player }
	local Targets = Players:GetPlayers()
	local LocalIndex = table.find(Targets, Player)
	if LocalIndex then
		table.remove(Targets, LocalIndex)
	end
	table.sort(Targets, function(A: Player, B: Player): boolean
		return string.lower(A.Name) < string.lower(B.Name)
	end)
	return Targets
end

local function MatchTarget(Text: string): (Player?, string?)
	local Prefix = string.lower(Text:match("^%s*(.-)%s*$") or ""):gsub("^@", "")
	if Prefix == "" then
		return nil, nil
	end

	local Best, Completion = nil, nil
	local BestRank = math.huge
	for _, Candidate in GetTargets() do
		local Name = string.lower(Candidate.Name)
		local DisplayName = string.lower(Candidate.DisplayName)
		if Name == Prefix then
			return Candidate, Candidate.Name
		end

		local Rank = if DisplayName == Prefix then 1
			elseif Name:sub(1, #Prefix) == Prefix then 2
			elseif DisplayName:sub(1, #Prefix) == Prefix then 3
			elseif Name:find(Prefix, 1, true) or DisplayName:find(Prefix, 1, true) then 4
			else math.huge
		if Rank < BestRank then
			BestRank = Rank
			Best = Candidate
			Completion = if Rank == 1 or Rank == 3 then Candidate.DisplayName else Candidate.Name
		end
	end
	return Best, Completion
end

local function SetTarget(NewTarget: Player?)
	Target = NewTarget
	LastText = if NewTarget then NewTarget.Name else ""
	Query = LastText
	if Search then
		Search.Text = LastText
	end
end

local function CompleteSearch()
	if not Search or Search.Text == LastText then
		return
	end

	local Text = Search.Text
	local GoingBack = #Text <= #Query
	Query = Text
	local Completion
	Target, Completion = MatchTarget(Text)
	LastText = Text

	if not GoingBack and Completion and #Completion > #Text and string.lower(Text) == string.lower(Completion:sub(1, #Text))
		and Search:IsFocused() and Search.CursorPosition == #Text + 1 then
		LastText = Completion
		Search.Text = Completion
		Search.CursorPosition = #Completion + 1
		Search.SelectionStart = #Text + 1
	end
end

local function CycleTarget(Direction: number)
	local Targets = GetTargets()
	if #Targets == 0 then
		SetTarget(nil)
		return
	end

	local Index = Target and table.find(Targets, Target)
	local NextIndex = if Index then (Index - 1 + Direction) % #Targets + 1 elseif Direction > 0 then 1 else #Targets
	SetTarget(Targets[NextIndex])
end

local function Transform()
	local Character = Player.Character
	if not Gui or not Gui.Enabled or not Character or not Appearance.IsEquipped(Character) then
		return
	end

	CompleteSearch()
	if Target and Target.Parent == Players then
		local UserId = Target.UserId
		if Search and Search:IsFocused() then
			Search:ReleaseFocus()
		end
		ShapeshiftService.Transform:Fire(UserId)
	end
end

local function UpdateVisibility()
	if not Gui then
		return
	end
	local Character = Player.Character
	local Enabled = Character ~= nil and Appearance.IsEquipped(Character)
	if Gui.Enabled == Enabled then
		return
	end

	Gui.Enabled = Enabled
	local ControlHintsController = Knit.GetController("ControlHintsController")
	if Enabled then
		ControlHintsController:Set("Shapeshift", { ControlBindings.Movement.Shapeshift }, { Priority = 4 })
	else
		ControlHintsController:Clear("Shapeshift")
	end
	if Enabled then
		SetTarget(GetTargets()[1])
	elseif Search and Search:IsFocused() then
		Search:ReleaseFocus()
	end
end

local function BindGui(NewGui: Instance)
	if NewGui.Name ~= "Shapeshift" or not NewGui:IsA("ScreenGui") then
		return
	end

	NewGui.Enabled = false
	local Background = NewGui:WaitForChild("background")
	local SearchBox = Background:WaitForChild("Search"):WaitForChild("Search") :: TextBox
	local Previous = Background:WaitForChild("Previous") :: GuiButton
	local Next = Background:WaitForChild("Next") :: GuiButton
	local Shift = Background:WaitForChild("Shift") :: GuiButton

	Gui = NewGui
	Search = SearchBox
	SearchBox:GetPropertyChangedSignal("Text"):Connect(CompleteSearch)
	SearchBox.FocusLost:Connect(function()
		CompleteSearch()
		SetTarget(Target)
	end)
	Previous.Activated:Connect(function()
		CycleTarget(-1)
	end)
	Next.Activated:Connect(function()
		CycleTarget(1)
	end)
	Shift.Activated:Connect(Transform)
	UpdateVisibility()
end

local function BindCharacter(Character: Model?)
	for _, Connection in CharacterConnections do
		Connection:Disconnect()
	end
	table.clear(CharacterConnections)

	if Character then
		table.insert(CharacterConnections, Character.ChildAdded:Connect(UpdateVisibility))
		table.insert(CharacterConnections, Character.ChildRemoved:Connect(UpdateVisibility))
	end
	UpdateVisibility()
end

function ShapeshiftController.KnitStart()
	ShapeshiftService = Knit.GetService("ShapeshiftService")

	PlayerGui.ChildAdded:Connect(BindGui)
	local ExistingGui = PlayerGui:FindFirstChild("Shapeshift")
	if ExistingGui then
		BindGui(ExistingGui)
	end
	Player.CharacterAdded:Connect(BindCharacter)
	Player.CharacterRemoving:Connect(function()
		BindCharacter(nil)
		if Gui then
			Gui.Enabled = false
		end
		Knit.GetController("ControlHintsController"):Clear("Shapeshift")
	end)
	BindCharacter(Player.Character)

	Players.PlayerRemoving:Connect(function(Leaving: Player)
		if Leaving == Target then
			SetTarget(nil)
		end
	end)
	UserInputService.InputBegan:Connect(function(Input: InputObject, Processed: boolean)
		if (Input.KeyCode == Enum.KeyCode.LeftShift or Input.KeyCode == Enum.KeyCode.RightShift)
			and (not Processed or Search and Search:IsFocused()) then
			Transform()
		end
	end)
end

local ExistingGui = PlayerGui:FindFirstChild("Shapeshift")
if ExistingGui and ExistingGui:IsA("ScreenGui") then
	ExistingGui.Enabled = false
end

return ShapeshiftController
