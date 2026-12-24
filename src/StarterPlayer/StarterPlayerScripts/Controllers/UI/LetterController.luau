local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)

-- The letter the player carries for a villager (NpcFavorService): a button that opens it for as long as
-- they have it, and the letter itself (StarterGui.Letter).
local LetterController = Knit.CreateController({ Name = "LetterController" })

type Letter = { Recipient: string, Message: string, Signature: string }

local READ_ACTION = "ReadLetter"
local CLOSE_ACTION = "CloseLetter"
local PRIORITY = Enum.ContextActionPriority.High.Value + 10
local SHOW = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local HIDE = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
-- How far below its place the paper starts, in screen heights.
local SLIDE = 0.03
-- While any of these player attributes is set, the letter stays put away.
local HIDING_ATTRIBUTES = { "InDialog", "InIntroCutscene" }
-- So it does while any of these is set on the character: nobody reads with a sword in hand, and the
-- key may be one the player fights with.
local CHARACTER_ATTRIBUTES = { "InCombat", "WeaponEquipped", "BowEquipped", "Downed", "Died", "RealmEditing" }

local Player = Players.LocalPlayer
local Binding = ControlBindings.Combat.ReadLetter

local InputGlyphController
local KeybindController
local MenuController
local NpcFavorService

local Gui: ScreenGui
local ReadButton: ImageButton
local ReadKey: ImageLabel
local Paper: CanvasGroup
local Recipient: TextLabel
local Message: TextLabel
local Signature: TextLabel
local CloseButton: ImageButton
local CloseKey: ImageLabel
local ShownPosition: UDim2
local Current: Letter? = nil
local Opened = false
local Fade: Tween? = nil

local function IsHidden(): boolean
	for _, Attribute in HIDING_ATTRIBUTES do
		if Player:GetAttribute(Attribute) then
			return true
		end
	end

	local Character = Player.Character
	for _, Attribute in CHARACTER_ATTRIBUTES do
		if Character and Character:GetAttribute(Attribute) then
			return true
		end
	end

	return false
end

-- The icon of the device in use; none on touch, where the buttons are tapped.
local function DrawKeys()
	local Inputs = InputGlyphController:GetInputs(Binding)
	local Input = Inputs and Inputs[1]
	for _, Image in { ReadKey, CloseKey } do
		Image.Visible = Input ~= nil and InputGlyphController:Apply(Image, Input, "Outline")
	end
end

local function FadeTo(Info: TweenInfo, Transparency: number, Position: UDim2): Tween
	if Fade then
		Fade:Cancel()
	end

	local Tween = TweenService:Create(Paper, Info, { GroupTransparency = Transparency, Position = Position })
	Fade = Tween
	Tween:Play()
	return Tween
end

function LetterController:Close()
	if not Opened then
		return
	end

	Opened = false
	ContextActionService:UnbindAction(CLOSE_ACTION)
	FadeTo(HIDE, 1, ShownPosition + UDim2.fromScale(0, SLIDE)).Completed:Once(function(State: Enum.PlaybackState)
		if State == Enum.PlaybackState.Completed and not Opened then
			Paper.Visible = false
			Gui.Enabled = Current ~= nil and not IsHidden()
		end
	end)
end

local function OnClose(_: string, State: Enum.UserInputState): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		LetterController:Close()
	end

	return Enum.ContextActionResult.Sink
end

function LetterController:Open()
	local Letter = Current
	if Opened or not Letter or IsHidden() then
		return
	end

	Opened = true
	Recipient.Text = Letter.Recipient
	Message.Text = Letter.Message
	Signature.Text = Letter.Signature
	if not Paper.Visible then
		Paper.GroupTransparency = 1
		Paper.Position = ShownPosition + UDim2.fromScale(0, SLIDE)
		Paper.Visible = true
	end
	FadeTo(SHOW, 0, ShownPosition)
	ContextActionService:BindActionAtPriority(CLOSE_ACTION, OnClose, false, PRIORITY, Enum.KeyCode.ButtonB)
end

local function Toggle()
	if Opened then
		LetterController:Close()
	else
		LetterController:Open()
	end
end

local function OnRead(_: string, State: Enum.UserInputState): Enum.ContextActionResult
	if IsHidden() then
		return Enum.ContextActionResult.Pass
	end

	if State == Enum.UserInputState.Begin then
		Toggle()
	end

	return Enum.ContextActionResult.Sink
end

-- The key only does this while there is a letter to read; it can be rebound.
local function BindRead()
	ContextActionService:UnbindAction(READ_ACTION)
	if not Current then
		return
	end

	local Inputs: { Enum.KeyCode | Enum.UserInputType } = {}
	for _, Device in { "Keyboard", "Gamepad" } do
		local Bound = KeybindController:Get("ReadLetter", Device)
		if Bound then
			table.insert(Inputs, Bound)
		end
	end
	ContextActionService:BindActionAtPriority(READ_ACTION, OnRead, false, PRIORITY, table.unpack(Inputs))
end

local function Refresh()
	local Shown = Current ~= nil and not IsHidden()
	ReadButton.Visible = Shown
	if Shown then
		Gui.Enabled = true
	elseif Opened then
		LetterController:Close()
	else
		Gui.Enabled = false
	end
end

local function SetLetter(Letter: Letter?)
	Current = Letter
	BindRead()
	Refresh()
end

local function WatchCharacter(Character: Model)
	for _, Attribute in CHARACTER_ATTRIBUTES do
		Character:GetAttributeChangedSignal(Attribute):Connect(Refresh)
	end
	Refresh()
end

-- The screens arrive with the first character, so this waits for them.
local function FindGui()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	Gui = PlayerGui:WaitForChild("Letter") :: ScreenGui
	ReadButton = Gui:WaitForChild("Read") :: ImageButton
	ReadKey = ReadButton:WaitForChild("Key") :: ImageLabel
	Paper = Gui:WaitForChild("Paper") :: CanvasGroup
	Recipient = Paper:WaitForChild("Recipient") :: TextLabel
	Message = Paper:WaitForChild("Message") :: TextLabel
	Signature = Paper:WaitForChild("Signature") :: TextLabel
	CloseButton = Paper:WaitForChild("Close") :: ImageButton
	CloseKey = CloseButton:WaitForChild("Key") :: ImageLabel
	ShownPosition = Paper.Position
	Gui.Enabled = false
	Paper.Visible = false

	-- The server writes the letter in the player's language.
	for _, Label in { Recipient, Message, Signature } do
		Label:SetAttribute("NoTranslate", true)
	end
end

function LetterController.KnitInit()
	InputGlyphController = Knit.GetController("InputGlyphController")
	KeybindController = Knit.GetController("KeybindController")
	MenuController = Knit.GetController("MenuController")
	NpcFavorService = Knit.GetService("NpcFavorService")
end

function LetterController.KnitStart()
	FindGui()

	ReadButton.Activated:Connect(Toggle)
	MenuController:BindCloseButton(CloseButton, function()
		LetterController:Close()
	end)

	InputGlyphController.Changed:Connect(DrawKeys)
	KeybindController.Changed:Connect(function()
		BindRead()
		DrawKeys()
	end)
	DrawKeys()

	for _, Attribute in HIDING_ATTRIBUTES do
		Player:GetAttributeChangedSignal(Attribute):Connect(Refresh)
	end
	Player.CharacterAdded:Connect(WatchCharacter)
	if Player.Character then
		WatchCharacter(Player.Character)
	end
	Player.CharacterRemoving:Connect(function()
		LetterController:Close()
	end)
	NpcFavorService.LetterChanged:Connect(SetLetter)
end

return LetterController
