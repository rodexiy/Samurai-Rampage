local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

type Binding = ControlBindings.Binding
type Context = { Entries: { Binding }, Priority: number, Scale: number, Order: number, Left: boolean }
type Row = { Binding: Binding, Frame: Frame }
export type Options = {
	Priority: number?, -- The highest priority context is shown; the latest one wins ties.
	Scale: number?, -- Multiplies the bar size while this context is shown.
	Left: boolean?, -- Puts the bar in the bottom left corner while this context is shown.
}

local ControlHintsController = Knit.CreateController({ Name = "ControlHintsController" })
local Player = Players.LocalPlayer

local BAR_ICON_SIZE = 24
local CALLOUT_ICON_SIZE = 52
local TEXT_COLOR = Color3.new(1, 1, 1)
local HIGHLIGHT_COLOR = Color3.fromRGB(160, 131, 82)
-- The bar hides while these player attributes are set; the tutorial callout stays.
local HIDING_ATTRIBUTES = { "InDialog", "InIntroCutscene", "ReadingLetter" }
local PULSE = TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
-- While any of these character attributes is set, the sword and the bow can't be drawn.
local BUSY_ATTRIBUTES = {
	"Died", "Downed", "Ragdoll", "Mounted", "Carried", "Meditating", "Climbing", "Fishing", "RealmEditing", "InWater",
}

local Combat = ControlBindings.Combat

local function IsBusy(Character: Model): boolean
	for _, Attribute in BUSY_ATTRIBUTES do
		if Character:GetAttribute(Attribute) then
			return true
		end
	end

	return false
end

-- Tools have to be put away before drawing a weapon, unless they're made to be held with one.
local function CanDrawWeapon(Character: Model): boolean
	local Tool = Character:FindFirstChildWhichIsA("Tool")

	return not IsBusy(Character) and (Tool == nil or Tool:GetAttribute("CanBeEquippedWithWeapon") == true)
end

-- Bindings that can only be used in some situations. Hints for them are hidden otherwise.
local CONDITIONS: { [Binding]: (Character: Model) -> boolean } = {
	[Combat.EquipWeapon] = function(Character: Model): boolean
		return Character:GetAttribute("Weapon") ~= nil and CanDrawWeapon(Character)
	end,
	[Combat.Ranged] = function(Character: Model): boolean
		return Character:GetAttribute("Bow") ~= nil and CanDrawWeapon(Character)
	end,
	[ControlBindings.Tools.CoatBlade] = function(Character: Model): boolean
		return Character:GetAttribute("WeaponEquipped") == true
	end,
	-- Hidden until SocialController finds someone to talk to.
	[Combat.Talk] = function(): boolean
		return false
	end,
}
-- Character attributes the conditions read; hints refresh when they change.
local CONDITION_ATTRIBUTES = { "Weapon", "Bow", "WeaponEquipped", table.unpack(BUSY_ATTRIBUTES) }

local InputGlyphController
local Gui: ScreenGui
local Bar: Frame
local BarLayout: UIListLayout
local Callout: Frame
local Contexts: { [string]: Context } = {}
local ContextOrder = 0
local Rows: { Row } = {}
local Highlighted: Binding? = nil
local CalloutBinding: Binding? = nil
local CalloutText: string? = nil

local function Create(ClassName: string, Properties: { [string]: any }, Parent: Instance?): any
	local Object = Instance.new(ClassName)
	for Name, Value in Properties do
		(Object :: any)[Name] = Value
	end
	Object.Parent = Parent

	return Object
end

local function CreateLabel(Text: string, TextSize: number, Order: number, Parent: Instance): TextLabel
	return Create("TextLabel", {
		Name = "Label",
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		FontFace = Font.fromEnum(Enum.Font.GothamBold),
		LayoutOrder = Order,
		Text = Text,
		TextColor3 = TEXT_COLOR,
		TextSize = TextSize,
		TextStrokeTransparency = 0.4,
	}, Parent)
end

local function Pulse(Image: ImageLabel, IconSize: number)
	local Grown = math.round(IconSize * 1.12)
	TweenService:Create(Image, PULSE, { ImageColor3 = HIGHLIGHT_COLOR, Size = UDim2.fromOffset(Grown, Grown) }):Play()
end

local function BuildRow(
	Binding: Binding,
	IconSize: number,
	Parent: Instance,
	Order: number,
	ForceHighlight: boolean,
	Text: string?
): Row?
	local Inputs = InputGlyphController:GetInputs(Binding)
	if not Inputs or #Inputs == 0 then
		return nil
	end

	local IsHighlighted = ForceHighlight or Binding == Highlighted
	local Frame = Create("Frame", {
		Name = Binding.Label,
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		LayoutOrder = Order,
	}, Parent) :: Frame
	Create("UICorner", { CornerRadius = UDim.new(0, 8) }, Frame)
	Create("UIPadding", {
		PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4),
	}, Frame)
	Create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, Frame)

	local TextSize = math.floor(IconSize * 0.55)
	for Index, Input in Inputs do
		if Input == "+" or Input == "/" then
			CreateLabel(Input, TextSize, Index * 2, Frame)
			continue
		end
		if Index > 1 and Binding.Combo then
			CreateLabel("+", TextSize, Index * 2 - 1, Frame)
		end
		local Icon = InputGlyphController:CreateIcon(Input, IconSize, if IsHighlighted then "Filled" else "Outline")
		Icon.LayoutOrder = Index * 2
		Icon.Parent = Frame
		if IsHighlighted then
			Pulse(Icon, IconSize)
		end
	end
	local Label = Text or (if Binding.Hold then Binding.Label .. " (hold)" else Binding.Label)
	CreateLabel(Label, TextSize, #Inputs * 2 + 1, Frame).Size = UDim2.fromOffset(0, IconSize)

	return { Binding = Binding, Frame = Frame }
end

local function CanUse(Binding: Binding): boolean
	local Condition = CONDITIONS[Binding]
	local Character = Player.Character

	return Condition == nil or (Character ~= nil and Condition(Character))
end

local function IsBarHidden(): boolean
	if SettingsConfig.Read(Player, "ControlHints") == false then
		return true
	end

	for _, Attribute in HIDING_ATTRIBUTES do
		if Player:GetAttribute(Attribute) then
			return true
		end
	end

	return false
end

local function GetActiveContext(): Context?
	local Best: Context? = nil
	for _, Context in Contexts do
		if not Best or Context.Priority > Best.Priority
			or (Context.Priority == Best.Priority and Context.Order > Best.Order) then
			Best = Context
		end
	end

	return Best
end

local function PlaceBar(Left: boolean)
	Bar.AnchorPoint = Vector2.new(if Left then 0 else 1, 1)
	Bar.Position = if Left then UDim2.new(0, 16, 1, -16) else UDim2.new(1, -16, 1, -16)
	BarLayout.HorizontalAlignment = if Left
		then Enum.HorizontalAlignment.Left
		else Enum.HorizontalAlignment.Right
end

local function Render()
	if not Gui then
		return
	end
	for _, Row in Rows do
		Row.Frame:Destroy()
	end
	table.clear(Rows)

	local Context = if IsBarHidden() then nil else GetActiveContext()
	if Context then
		PlaceBar(Context.Left)
		local IconSize = math.round(BAR_ICON_SIZE * Context.Scale)
		for Index, Binding in Context.Entries do
			local Row = CanUse(Binding) and BuildRow(Binding, IconSize, Bar, Index, false)
			if Row then
				table.insert(Rows, Row)
			end
		end
	end
	Bar.Visible = #Rows > 0

	for _, Child in Callout:GetChildren() do
		if Child:IsA("Frame") then
			Child:Destroy()
		end
	end
	local CalloutRow = CalloutBinding and BuildRow(CalloutBinding, CALLOUT_ICON_SIZE, Callout, 1, true, CalloutText)
	if CalloutRow then
		table.insert(Rows, CalloutRow)
	end
	Callout.Visible = CalloutRow ~= nil
end

-- Shows these hints while the context is the highest priority one.
function ControlHintsController:Set(Id: string, Entries: { Binding }, Options: Options?)
	local Existing = Contexts[Id]
	if not Existing then
		ContextOrder += 1
	end
	Contexts[Id] = {
		Entries = Entries,
		Priority = Options and Options.Priority or 0,
		Scale = Options and Options.Scale or 1,
		Order = if Existing then Existing.Order else ContextOrder,
		Left = Options ~= nil and Options.Left == true,
	}
	Render()
end

function ControlHintsController:Clear(Id: string)
	if Contexts[Id] then
		Contexts[Id] = nil
		Render()
	end
end

-- Shows Binding only while Condition is true for the character; call Refresh when the answer changes.
function ControlHintsController:SetCondition(Binding: Binding, Condition: (Character: Model) -> boolean)
	CONDITIONS[Binding] = Condition
	Render()
end

function ControlHintsController:Refresh()
	Render()
end

-- Pulses the binding wherever it is shown; nil stops highlighting.
function ControlHintsController:Highlight(Binding: Binding?)
	if Highlighted ~= Binding then
		Highlighted = Binding
		Render()
	end
end

-- A large highlighted hint in the middle of the screen, for tutorials.
function ControlHintsController:ShowCallout(Binding: Binding, Text: string?)
	CalloutBinding, CalloutText = Binding, Text
	Render()
end

function ControlHintsController:HideCallout()
	if CalloutBinding then
		CalloutBinding, CalloutText = nil, nil
		Render()
	end
end

local function WatchCharacter(Character: Model)
	for _, Attribute in CONDITION_ATTRIBUTES do
		Character:GetAttributeChangedSignal(Attribute):Connect(Render)
	end

	local function OnChild(Child: Instance)
		if Child:IsA("Tool") then
			Render()
		end
	end
	Character.ChildAdded:Connect(OnChild)
	Character.ChildRemoved:Connect(OnChild)
	Render()
end

function ControlHintsController.KnitInit()
	InputGlyphController = Knit.GetController("InputGlyphController")
end

function ControlHintsController.KnitStart()
	Gui = Create("ScreenGui", {
		Name = "ControlHints",
		DisplayOrder = 50,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	Bar = Create("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(1, 1),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -16, 1, -16),
		Visible = false,
	}, Gui)
	BarLayout = Create("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, Bar)
	Callout = Create("Frame", {
		Name = "Callout",
		AnchorPoint = Vector2.new(0.5, 1),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.7),
		Visible = false,
	}, Gui)
	Create("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, Callout)
	Gui.Parent = Player:WaitForChild("PlayerGui")

	InputGlyphController.Changed:Connect(Render)
	Knit.GetController("KeybindController").Changed:Connect(Render)
	for _, Attribute in HIDING_ATTRIBUTES do
		Player:GetAttributeChangedSignal(Attribute):Connect(Render)
	end
	Player:GetAttributeChangedSignal("ControlHints"):Connect(Render)
	Player.CharacterAdded:Connect(WatchCharacter)
	if Player.Character then
		WatchCharacter(Player.Character)
	end
	Render()
end

return ControlHintsController
