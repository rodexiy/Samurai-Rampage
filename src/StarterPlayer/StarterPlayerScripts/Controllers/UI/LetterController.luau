local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local HyperText = require(ReplicatedStorage.Shared.Vendor.HyperText)
local SpeechText = require(ReplicatedStorage.Shared.Utils.SpeechText)

-- The letter the player carries for a villager (NpcFavorService): a button that opens it for as long as
-- they have it, and the letter itself (StarterGui.Letter). While it is open the letter is all there is:
-- the world blurs, the other screens go away and what is playing sounds muffled. A letter an NPC hands
-- over in a talk (SocialController) is read the same way, with Read.
local LetterController = Knit.CreateController({ Name = "LetterController" })
local Closed = Instance.new("BindableEvent")
-- Fires when the player puts the letter down, whichever it was.
LetterController.Closed = Closed.Event

export type Letter = { Recipient: string, Message: string, Signature: string }

local READ_ACTION = "ReadLetter"
local CLOSE_ACTION = "CloseLetter"
local PRIORITY = Enum.ContextActionPriority.High.Value + 10
local SHOW = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local HIDE = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
-- How far below its place the paper starts, in screen heights.
local SLIDE = 0.03
local BLUR_SIZE = 18
-- The first time, the message is written letter by letter, each one rising into its line; after that
-- it is already there.
local WRITING = '<interval=0.014><anim=slide dir=up dur=0.35 offset=0.35 rot=0>%s</anim>'
local WRITTEN = '<interval=0><anim=/>%s'
local MIN_TEXT_SIZE = 8
-- How wide a Japanese character is in the font of the letter, in text sizes.
local JAPANESE_WIDTH = 0.75
-- While any of these player attributes is set, the letter stays put away.
local HIDING_ATTRIBUTES = { "InDialog", "InIntroCutscene" }
-- So it does while any of these is set on the character: nobody reads with a sword in hand, and the
-- key may be one the player fights with.
local CHARACTER_ATTRIBUTES = { "InCombat", "WeaponEquipped", "BowEquipped", "Downed", "Died", "RealmEditing" }

local Player = Players.LocalPlayer
local Binding = ControlBindings.Combat.ReadLetter

local AudioController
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
-- The letter the player carries, and the one on the screen: that or one handed over in a talk.
local Current: Letter? = nil
local Opened: Letter? = nil
-- The messages the player has already opened once.
local SeenMessages: { [string]: boolean } = {}
local Fade: Tween? = nil
local Markups = HyperText.newMarkups()
local Writer
local Blur: BlurEffect
local BindRead: () -> ()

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

-- Everything around the letter: the blur, the other screens and the sound. ReadingLetter also puts away
-- the control hints and ends a talk, unless the letter is part of it.
local function SetReading(Active: boolean)
	TweenService:Create(Blur, if Active then SHOW else HIDE, { Size = if Active then BLUR_SIZE else 0 }):Play()
	MenuController:SetReadingHudFocus(Active)
	AudioController:SetMuffled(Active)
	Player:SetAttribute("ReadingLetter", if Active then true else nil)
	ReadButton.Visible = not Active and Current ~= nil and not IsHidden()
end

-- HyperText reads every "<" as the start of a tag, and does not break Japanese lines on its own.
local function LayOut(Text: string, Size: number): string
	local Limit = Message.AbsoluteSize.X / (Size * JAPANESE_WIDTH)
	local Clean = Text:gsub("[<>]", "")

	return (Clean:gsub("[^\n]+", function(Line: string): string
		return SpeechText.WrapJapanese(Line, Limit)
	end))
end

-- The largest text that keeps the whole message above the signature, as TextScaled would pick.
local function FitText(Text: string): string
	local Constraint = Message:FindFirstChildWhichIsA("UITextSizeConstraint")
	local Size = if Constraint then Constraint.MaxTextSize else 28
	local Height = Message.AbsoluteSize.Y

	while true do
		Markups.size.value = Size
		Writer:UpdateDefaultMarkups(Markups)
		local Fitted = LayOut(Text, Size)
		Writer:Render(Fitted, true, true, true)

		local Used = Writer:GetConstructionSize().Y
		if Used <= Height or Size <= MIN_TEXT_SIZE then
			return Fitted
		end
		-- Smaller letters also mean fewer lines, so the height goes down with the square of the size.
		Size = math.max(MIN_TEXT_SIZE, math.min(Size - 1, math.floor(Size * math.sqrt(Height / Used))))
	end
end

local function WriteMessage(Letter: Letter)
	local Fitted = FitText(Letter.Message)
	if Opened ~= Letter then
		return
	end

	local Style = if SeenMessages[Letter.Message] then WRITTEN else WRITING
	SeenMessages[Letter.Message] = true
	Writer:Render(Style:format(Fitted))
end

function LetterController:Close()
	if not Opened then
		return
	end

	Opened = nil
	ContextActionService:UnbindAction(CLOSE_ACTION)
	SetReading(false)
	BindRead()
	FadeTo(HIDE, 1, ShownPosition + UDim2.fromScale(0, SLIDE)).Completed:Once(function(State: Enum.PlaybackState)
		if State == Enum.PlaybackState.Completed and not Opened then
			Paper.Visible = false
			Writer:Clear(true)
			Gui.Enabled = Current ~= nil and not IsHidden()
		end
	end)
	Closed:Fire()
end

local function OnClose(_: string, State: Enum.UserInputState): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		LetterController:Close()
	end

	return Enum.ContextActionResult.Sink
end

-- Opens Letter; false if the player can't read now.
function LetterController:Read(Letter: Letter): boolean
	if Opened or IsHidden() then
		return false
	end

	MenuController:CloseAllMenus()
	Opened = Letter
	Gui.Enabled = true
	SetReading(true)
	BindRead()
	Recipient.Text = Letter.Recipient
	Signature.Text = Letter.Signature
	if not Paper.Visible then
		Paper.GroupTransparency = 1
		Paper.Position = ShownPosition + UDim2.fromScale(0, SLIDE)
		Paper.Visible = true
	end
	FadeTo(SHOW, 0, ShownPosition)
	ContextActionService:BindActionAtPriority(CLOSE_ACTION, OnClose, false, PRIORITY, Enum.KeyCode.ButtonB)
	WriteMessage(Letter)
	return true
end

local function Toggle()
	if Opened then
		LetterController:Close()
	elseif Current then
		LetterController:Read(Current)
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

-- The key only does this while there is a letter to read or to put down; it can be rebound.
function BindRead()
	ContextActionService:UnbindAction(READ_ACTION)
	if not Current and not Opened then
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
	local Hidden = IsHidden()
	ReadButton.Visible = Current ~= nil and not Hidden and not Opened
	if not Hidden and (Current or Opened) then
		Gui.Enabled = true
	elseif Opened then
		LetterController:Close()
	else
		Gui.Enabled = false
	end
end

local function SetLetter(Letter: Letter?)
	local Previous = Current
	Current = Letter
	if Previous and not Letter then
		SeenMessages[Previous.Message] = nil
	end
	if Previous and Opened == Previous then
		LetterController:Close()
	end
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
	-- Area keeps the proportions of the objective list (Hud.Objective), so the button stays right above it.
	ReadButton = Gui:WaitForChild("Area"):WaitForChild("Read") :: ImageButton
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

-- The message is written over its own label, in the font and color the label has in Studio.
local function CreateWriter()
	Message.Text = ""
	Markups.font.value = Message.FontFace.Family
	Markups.weight.value = Message.FontFace.Weight
	Markups.color.value = Message.TextColor3
	Writer = HyperText.new(Message, Markups)
end

local function CreateBlur()
	Blur = Instance.new("BlurEffect")
	Blur.Name = "LetterBlur"
	Blur.Size = 0
	Blur.Parent = Lighting
end

function LetterController.KnitInit()
	AudioController = Knit.GetController("AudioController")
	InputGlyphController = Knit.GetController("InputGlyphController")
	KeybindController = Knit.GetController("KeybindController")
	MenuController = Knit.GetController("MenuController")
	NpcFavorService = Knit.GetService("NpcFavorService")
end

function LetterController.KnitStart()
	FindGui()
	CreateWriter()
	CreateBlur()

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
	MenuController.MenuOpened:Connect(function()
		LetterController:Close()
	end)
	NpcFavorService.LetterChanged:Connect(SetLetter)
end

return LetterController
