local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)

-- The small box at the bottom of the screen with who the player talks to and what they can say
-- (StarterGui.NpcTalk). It only draws: SocialController decides what is in it and when.
local NpcTalkController = Knit.CreateController({ Name = "NpcTalkController" })
local Chosen = Instance.new("BindableEvent")
local Left = Instance.new("BindableEvent")
-- Fires with the index of an option when it is clicked or tapped.
NpcTalkController.Chosen = Chosen.Event
-- Fires when "Leave" is clicked or tapped.
NpcTalkController.Left = Left.Event

export type Talk = {
	Name: string,
	Title: string,
	-- What each option says and the input that picks it.
	Options: { ControlBindings.Binding },
	-- The input that ends the talk, when it is pressed instead of held.
	Leave: ControlBindings.Binding?,
	-- The NPC is still answering: nothing can be picked.
	Busy: boolean,
	-- The option it is answering.
	Picked: number?,
}
type Slot = { Button: ImageButton, Key: ImageLabel, Label: TextLabel }

local SHOW = TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local HIDE = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local PICK = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- How far below its place the box starts, in screen heights.
local SLIDE = 0.02
local COLUMNS = 2
-- How much of the box each number of option rows fills, from none to two.
local BOX_HEIGHTS = { 0.42, 0.71, 1 }
local CORNER_BORDER_INSET = 48
local TITLE_COLOR = "#A8A8A8"
local TEXT_COLOR = Color3.fromRGB(241, 241, 241)
local PICKED_COLOR = Color3.fromRGB(225, 183, 116)
local IDLE_TRANSPARENCY = 0.94
local HOVER_TRANSPARENCY = 0.84
local BUSY_TEXT_TRANSPARENCY = 0.6

local InputGlyphController
local Gui: ScreenGui
local Holder: GuiObject
local Box: Frame
local NameLabel: TextLabel
local LeaveButton: GuiButton
local LeaveKey: ImageLabel
local Rows: { Frame } = {}
local Slots: { Slot } = {}
local ShownPosition: UDim2
local Current: Talk? = nil
local Fade: Tween? = nil

local function Escape(Text: string): string
	return (Text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- Draws the input of the device in use, or hides the icon when it has none (touch).
local function DrawKey(Image: ImageLabel, Binding: ControlBindings.Binding)
	local Inputs = InputGlyphController:GetInputs(Binding)
	local Input = Inputs and Inputs[1]
	Image.Visible = Input ~= nil and InputGlyphController:Apply(Image, Input, "Outline")
end

local function DrawSlot(Slot: Slot, Index: number, Talk: Talk)
	local Option = Talk.Options[Index]
	Slot.Button.Visible = Option ~= nil
	if not Option then
		return
	end

	local Picked = Talk.Busy and Talk.Picked == Index
	local Faded = Talk.Busy and not Picked
	Slot.Label.Text = Option.Label
	Slot.Button.BackgroundTransparency = if Picked then HOVER_TRANSPARENCY else IDLE_TRANSPARENCY
	DrawKey(Slot.Key, Option)

	TweenService:Create(Slot.Label, PICK, {
		TextColor3 = if Picked then PICKED_COLOR else TEXT_COLOR,
		TextTransparency = if Faded then BUSY_TEXT_TRANSPARENCY else 0,
	}):Play()
	TweenService:Create(Slot.Key, PICK, {
		ImageColor3 = if Picked then PICKED_COLOR else Color3.new(1, 1, 1),
		ImageTransparency = if Faded then BUSY_TEXT_TRANSPARENCY else 0,
	}):Play()
end

local function Draw()
	local Talk = Current
	if not Talk then
		return
	end

	local Title = if Talk.Title ~= "" then ` <font color="{TITLE_COLOR}"> {Escape(Talk.Title)}</font>` else ""
	NameLabel.Text = Escape(Talk.Name) .. Title
	LeaveButton.Visible = Talk.Leave ~= nil
	if Talk.Leave then
		DrawKey(LeaveKey, Talk.Leave)
	end

	local RowCount = math.min(math.ceil(#Talk.Options / COLUMNS), #Rows)
	for Index, Row in Rows do
		Row.Visible = Index <= RowCount
	end
	Box.Size = UDim2.fromScale(1, BOX_HEIGHTS[RowCount + 1])

	for Index, Slot in Slots do
		DrawSlot(Slot, Index, Talk)
	end
end

local function FadeTo(Info: TweenInfo, Transparency: number, Position: UDim2): Tween
	if Fade then
		Fade:Cancel()
	end

	local Goals: { [string]: UDim2 | number } = { Position = Position }
	if Holder:IsA("CanvasGroup") then
		Goals.GroupTransparency = Transparency
	end

	local Tween = TweenService:Create(Holder, Info, Goals)
	Fade = Tween
	Tween:Play()
	return Tween
end

-- Shows the talk, or redraws the box if it is already open.
function NpcTalkController:Show(Talk: Talk)
	local WasOpen = Current ~= nil
	Current = Talk
	Draw()
	if WasOpen then
		return
	end

	if not Gui.Enabled then
		if Holder:IsA("CanvasGroup") then
			Holder.GroupTransparency = 1
		end
		Holder.Position = ShownPosition + UDim2.fromScale(0, SLIDE)
		Gui.Enabled = true
	end
	FadeTo(SHOW, 0, ShownPosition)
end

function NpcTalkController:Hide()
	if not Current then
		return
	end

	Current = nil
	FadeTo(HIDE, 1, ShownPosition + UDim2.fromScale(0, SLIDE)).Completed:Once(function(State: Enum.PlaybackState)
		if State == Enum.PlaybackState.Completed and not Current then
			Gui.Enabled = false
		end
	end)
end

local function BindSlot(Index: number, Button: ImageButton)
	Slots[Index] = {
		Button = Button,
		Key = Button:WaitForChild("Key") :: ImageLabel,
		Label = Button:WaitForChild("TextLabel") :: TextLabel,
	}

	Button.MouseEnter:Connect(function()
		if Current and not Current.Busy then
			Button.BackgroundTransparency = HOVER_TRANSPARENCY
		end
	end)
	Button.MouseLeave:Connect(function()
		if Current and not Current.Busy then
			Button.BackgroundTransparency = IDLE_TRANSPARENCY
		end
	end)
	Button.Activated:Connect(function()
		if Current and not Current.Busy then
			Chosen:Fire(Index)
		end
	end)
end

local function FitBoxCorner(Corner: ImageLabel)
	Corner.AnchorPoint = Vector2.new(0.5, 0.5)
	Corner.Position = UDim2.fromScale(0.5, 0.5)

	local function Resize()
		local Padding = 2 * CORNER_BORDER_INSET * Corner.SliceScale
		Corner.Size = UDim2.new(1, Padding, 1, Padding)
	end

	Corner:GetPropertyChangedSignal("SliceScale"):Connect(Resize)
	Resize()
end

-- The screen arrives with the first character, so this waits for it.
local function FindGui()
	local PlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	Gui = PlayerGui:WaitForChild("NpcTalk") :: ScreenGui
	Holder = Gui:WaitForChild("Holder") :: GuiObject
	Box = Holder:WaitForChild("Box") :: Frame
	ShownPosition = Holder.Position
	Gui.Enabled = false
	FitBoxCorner(Box:WaitForChild("Corner") :: ImageLabel)

	local Content = Holder:WaitForChild("Content") :: Frame
	local Header = Content:WaitForChild("Header") :: Frame
	NameLabel = Header:WaitForChild("NpcName") :: TextLabel
	LeaveButton = Header:WaitForChild("Leave") :: GuiButton
	LeaveKey = LeaveButton:WaitForChild("Key") :: ImageLabel
	-- The server sends names, trades and options in the player's language.
	NameLabel:SetAttribute("NoTranslate", true)

	for RowIndex = 1, #BOX_HEIGHTS - 1 do
		local Row = Content:WaitForChild(`Row{RowIndex}`) :: Frame
		Row:SetAttribute("NoTranslate", true)
		Rows[RowIndex] = Row
		for Column = 1, COLUMNS do
			local Index = (RowIndex - 1) * COLUMNS + Column
			BindSlot(Index, Row:WaitForChild(`Option{Index}`) :: ImageButton)
		end
	end
end

function NpcTalkController.KnitInit()
	InputGlyphController = Knit.GetController("InputGlyphController")
end

function NpcTalkController.KnitStart()
	FindGui()

	InputGlyphController.Changed:Connect(Draw)
	LeaveButton.Activated:Connect(function()
		Left:Fire()
	end)
end

return NpcTalkController
