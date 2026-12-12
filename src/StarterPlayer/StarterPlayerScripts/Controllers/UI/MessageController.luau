local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local MessageConfig = require(ReplicatedStorage.Shared.MessageConfig)
local Theme = require(ReplicatedStorage.Shared.UIComponents.Theme)

-- The central message box (ReplicatedStorage.Assets.UIS.Message): one card in the middle of the
-- screen for errors and important news. Messages wait in line and show one at a time; the player
-- closes each with its button, the X, or the confirm and back buttons.
local MessageController = Knit.CreateController({ Name = "MessageController" })

type View = {
	Gui: ScreenGui,
	Overlay: Frame,
	Card: CanvasGroup,
	CardScale: UIScale,
	Accent: Frame,
	Title: TextLabel,
	Body: TextLabel,
	Close: TextButton,
	Confirm: TextButton,
	ConfirmIcon: Frame,
	ConfirmLabel: TextLabel,
}

local INPUT_ACTION = "MessageClose"
local INPUT_PRIORITY = Enum.ContextActionPriority.High.Value + 100
local CLOSE_INPUTS = { Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB, Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter }
local REFERENCE_HEIGHT = 1080
local TOUCH_REFERENCE_HEIGHT = 620
local OVERLAY_TRANSPARENCY = 0.45
local OPEN_SCALE = 0.85
local ICON_SIZE = 32
local SHAKE_OFFSET = 14
local SHAKE_INFO = TweenInfo.new(0.06, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true)
local KIND_COLORS: { [MessageConfig.Kind]: Color3 } = {
	Info = Theme.Text,
	Warning = Theme.Accent,
	Error = Theme.Danger,
}

local Player = Players.LocalPlayer
local InputGlyphController

local View: View
local Queue: { MessageConfig.Message } = {}
local Current: MessageConfig.Message? = nil
local Closing = false
local FitScale = 1

local function IsSame(A: MessageConfig.Message, B: MessageConfig.Message): boolean
	return A.Title == B.Title and A.Body == B.Body
end

local function IsWaiting(Message: MessageConfig.Message): boolean
	if Current and IsSame(Current, Message) then
		return true
	end

	for _, Waiting in Queue do
		if IsSame(Waiting, Message) then
			return true
		end
	end

	return false
end

-- Sizes the card from the viewport, since a hidden ScreenGui does not keep its size up to date.
local function Fit()
	local Camera = workspace.CurrentCamera
	local Screen = if Camera then Camera.ViewportSize else View.Gui.AbsoluteSize
	if Screen.Y <= 0 then
		return
	end

	local Touch = InputGlyphController:GetDevice() == "Touch"
	FitScale = Screen.Y / (if Touch then TOUCH_REFERENCE_HEIGHT else REFERENCE_HEIGHT)
	if not Closing then
		View.CardScale.Scale = FitScale
	end
end

local function RenderIcon()
	for _, Child in View.ConfirmIcon:GetChildren() do
		Child:Destroy()
	end

	if InputGlyphController:GetDevice() == "Gamepad" then
		InputGlyphController:CreateIcon(Enum.KeyCode.ButtonA, ICON_SIZE).Parent = View.ConfirmIcon
	end
end

local function Render(Message: MessageConfig.Message)
	local Color = KIND_COLORS[Message.Kind or "Info"]
	View.Title.Text = Message.Title
	View.Body.Text = Message.Body
	View.ConfirmLabel.Text = string.upper(Message.Button or "OK")
	View.Accent.BackgroundColor3 = if Message.Kind == "Info" then Theme.Accent else Color
	View.Title.TextColor3 = Color
	RenderIcon()
end

local function Shake()
	local Card = View.Card
	Card.Position = UDim2.new(0.5, -SHAKE_OFFSET, 0.5, 0)
	Theme.Tween(Card, SHAKE_INFO, { Position = UDim2.new(0.5, SHAKE_OFFSET, 0.5, 0) }).Completed:Once(function()
		Card.Position = UDim2.fromScale(0.5, 0.5)
	end)
end

-- Fades the screen behind the card and springs the card up from a smaller size.
local function PlayOpen(Message: MessageConfig.Message)
	View.Overlay.BackgroundTransparency = 1
	View.Card.GroupTransparency = 1
	View.Card.Position = UDim2.fromScale(0.5, 0.5)
	View.CardScale.Scale = FitScale * OPEN_SCALE

	Theme.Tween(View.Overlay, Theme.Smooth, { BackgroundTransparency = OVERLAY_TRANSPARENCY })
	Theme.Tween(View.Card, Theme.Smooth, { GroupTransparency = 0 })
	Theme.Tween(View.CardScale, Theme.Spring, { Scale = FitScale }).Completed:Once(function()
		if Message.Kind == "Error" and Current == Message then
			Shake()
		end
	end)
end

local function CloseInput(_Name: string, State: Enum.UserInputState, _Input: InputObject): Enum.ContextActionResult
	if State == Enum.UserInputState.Begin then
		MessageController:Close()
	end

	return Enum.ContextActionResult.Sink
end

local function ShowNext()
	local Message = table.remove(Queue, 1)
	Current = Message
	if not Message then
		View.Gui.Enabled = false
		return
	end

	Render(Message)
	Fit()
	View.Gui.Enabled = true
	PlayOpen(Message)
	ContextActionService:BindActionAtPriority(INPUT_ACTION, CloseInput, false, INPUT_PRIORITY, table.unpack(CLOSE_INPUTS))
end

-- Queues a message. The same message is not queued twice while it is waiting or showing.
function MessageController:Show(Message: MessageConfig.Message)
	local Sanitized = MessageConfig.Sanitize(Message)
	if not Sanitized or IsWaiting(Sanitized) then
		return
	end

	table.insert(Queue, Sanitized)
	if not Current then
		ShowNext()
	end
end

-- Closes the message on screen and shows the next one in line.
function MessageController:Close()
	if not Current or Closing then
		return
	end

	Closing = true
	ContextActionService:UnbindAction(INPUT_ACTION)
	Theme.Tween(View.Overlay, Theme.Fast, { BackgroundTransparency = 1 })
	Theme.Tween(View.CardScale, Theme.Fast, { Scale = FitScale * OPEN_SCALE })
	Theme.Tween(View.Card, Theme.Fast, { GroupTransparency = 1 }).Completed:Once(function()
		Closing = false
		View.CardScale.Scale = FitScale
		ShowNext()
	end)
end

function MessageController:IsOpen(): boolean
	return Current ~= nil
end

-- Gives a button a hover tint and a squash when pressed.
local function AnimateButton(Button: TextButton, Color: Color3, HoverColor: Color3)
	local Scale = Button:FindFirstChildWhichIsA("UIScale") :: UIScale
	Button.MouseEnter:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = HoverColor })
	end)
	Button.MouseLeave:Connect(function()
		Theme.Tween(Button, Theme.Fast, { BackgroundColor3 = Color })
	end)
	Button.Activated:Connect(function()
		Theme.Pop(Scale, 0.9)
		MessageController:Close()
	end)
end

local function Bind(Gui: ScreenGui): View
	local Card = Gui:WaitForChild("Card") :: CanvasGroup
	local Content = Card:WaitForChild("Content") :: Frame
	local Header = Content:WaitForChild("Header") :: Frame
	local Confirm = (Content:WaitForChild("Footer") :: Frame):WaitForChild("Confirm") :: TextButton

	return {
		Gui = Gui,
		Overlay = Gui:WaitForChild("Overlay") :: Frame,
		Card = Card,
		CardScale = Card:FindFirstChildWhichIsA("UIScale") :: UIScale,
		Accent = Card:WaitForChild("Accent") :: Frame,
		Title = Header:WaitForChild("Title") :: TextLabel,
		Body = Content:WaitForChild("Body") :: TextLabel,
		Close = Header:WaitForChild("Close") :: TextButton,
		Confirm = Confirm,
		ConfirmIcon = Confirm:WaitForChild("Icon") :: Frame,
		ConfirmLabel = Confirm:WaitForChild("Label") :: TextLabel,
	}
end

function MessageController.KnitInit()
	InputGlyphController = Knit.GetController("InputGlyphController")
end

function MessageController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui") :: PlayerGui
	View = Bind(PlayerGui:WaitForChild("Message") :: ScreenGui)

	AnimateButton(View.Close, Theme.SurfaceRaised, Theme.Track)
	AnimateButton(View.Confirm, Theme.Accent, Theme.Text)
	View.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(Fit)
	InputGlyphController.Changed:Connect(function()
		Fit()
		RenderIcon()
	end)
	Fit()

	Knit.GetService("MessageService").Show:Connect(function(Message: any)
		MessageController:Show(Message)
	end)
end

return MessageController
