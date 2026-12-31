local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BubbleConfig = require(ReplicatedStorage.Shared.BubbleConfig)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local HyperText = require(ReplicatedStorage.Shared.Vendor.HyperText)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local SpeechText = require(ReplicatedStorage.Shared.Utils.SpeechText)

local DialogController = Knit.CreateController({ Name = "DialogController" })

type DialogAnswer = {
	index: number,
	text: string?,
	actionType: string?,
	isExit: boolean?,
}

type DialogBody = {
	NPC: string,
	target: Model?,
	model: Model?,
	range: number?,
	npcName: string?,
	npcText: string?,
	autoAnswer: number?,
	hideExit: boolean?,
	answers: { DialogAnswer },
}

type DialogState = {
	Body: DialogBody,
	Answers: { DialogAnswer },
	IntimidationAnswer: DialogAnswer?,
	EndConversationAnswer: DialogAnswer?,
	FirstAnswerIndex: number,
	Answering: boolean,
	AnswersReady: boolean,
	ReadyAt: number,
	Closing: boolean,
	SkipTyping: boolean,
	PreviousSelection: GuiObject?,
	Typing: boolean,
	Tweens: { Tween },
	Prompt: ProximityPrompt?,
	DistanceConnection: RBXScriptConnection?,
}

-- An answer button, with the input that picks it on the device in use.
type Choice = { Button: ImageButton, Key: ImageLabel, Label: TextLabel, Binding: ControlBindings.Binding }

local Player = Players.LocalPlayer
local MAX_DIALOG_DISTANCE = 12
local ANSWER_ACTION = "DialogAnswer"
local INPUT_PRIORITY = Enum.ContextActionPriority.High.Value + 50
-- The button that skips the text also picks an answer: right after they show up, it is still skipping.
local SKIP_GRACE = 0.35
local WAVES_ENTRANCE = TweenInfo.new(0.68, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local TEXT_ENTRANCE = TweenInfo.new(0.44, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, 0.08)
local WAVES_EXIT = TweenInfo.new(0.48, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local TEXT_EXIT = TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local LOWER_ANSWERS_ENTRANCE = TweenInfo.new(0.34, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local UPPER_ANSWERS_ENTRANCE = TweenInfo.new(0.34, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, 0.055)
local UPPER_ANSWERS_EXIT = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local LOWER_ANSWERS_EXIT = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, 0, false, 0.045)

local DialogService
local HotbarController
local InputGlyphController
local LocalizationController
local CameraController
local KanedaQuestController
local MenuController

local DialogueUI: ScreenGui
local WavesFrame: Frame
local Holder: Frame
local NPCHeader: Frame
local TextContainer: Frame
local WavesPosition: UDim2
local HolderPosition: UDim2
local DialogText: TextLabel
local DialogWriter: HyperText.classType
local MaxTextSize: number
local NPCNameLabel: TextLabel
local Answer1: ImageButton
local Answer2: ImageButton
local Intimidate: ImageButton
local LeaveButton: ImageButton
local LeaveKey: ImageLabel
local AnswerButtons: { ImageButton }
-- The answers of the page shown, in order.
local Replies: { Choice }
local IntimidateChoice: Choice
local MoreChoice: Choice
local AnswerPositions: { [ImageButton]: UDim2 } = {}
local ActiveDialog: DialogState?
local ChooseAnswer: (DialogState, DialogAnswer?) -> ()

local function TweenPosition(State: DialogState, Object: GuiObject, Position: UDim2, Info: TweenInfo): Tween
	local Tween = TweenService:Create(Object, Info, { Position = Position })
	table.insert(State.Tweens, Tween)
	Tween:Play()
	return Tween
end

local function CancelTweens(State: DialogState)
	for _, Tween in State.Tweens do
		Tween:Cancel()
	end
	table.clear(State.Tweens)
end

local function HideAnswers()
	LeaveButton.Visible = false
	for _, Button in AnswerButtons do
		Button.Visible = false
		Button.Interactable = false
		Button.Position = AnswerPositions[Button]
	end
end

local function GetOffscreenPositions(): (UDim2, UDim2)
	local Camera = workspace.CurrentCamera
	local WaveOffset = WavesFrame.Position.Y.Offset - WavesPosition.Y.Offset
	local LayoutBottom = WavesFrame.AbsolutePosition.Y - WaveOffset + WavesFrame.AbsoluteSize.Y
	local ScreenBottom = math.max(LayoutBottom, if Camera then Camera.ViewportSize.Y else 0)
	local WaveTop: number? = nil
	for _, Child in WavesFrame:GetChildren() do
		if Child:IsA("ImageLabel") then
			local Top = Child.AbsolutePosition.Y
			WaveTop = if WaveTop then math.min(WaveTop, Top) else Top
		end
	end

	local HolderTop = math.min(NPCHeader.AbsolutePosition.Y, TextContainer.AbsolutePosition.Y)
	local WaveTravel = math.max(0, ScreenBottom - (WaveTop or ScreenBottom) + 20)
	local HolderTravel = math.max(0, ScreenBottom - HolderTop + 12)
	return WavesFrame.Position + UDim2.fromOffset(0, WaveTravel), Holder.Position + UDim2.fromOffset(0, HolderTravel)
end

local function AnimateEntrance(State: DialogState): Tween
	WavesFrame.Position, Holder.Position = GetOffscreenPositions()
	DialogueUI.Enabled = true

	TweenPosition(State, WavesFrame, WavesPosition, WAVES_ENTRANCE)
	return TweenPosition(State, Holder, HolderPosition, TEXT_ENTRANCE)
end

local function BindWaveAnimation(Waves: Frame)
	local Layers = {}
	for _, Child in Waves:GetChildren() do
		if Child:IsA("ImageLabel") then
			local Index = #Layers + 1
			local Depth = math.clamp((Child.ZIndex + 1) / 3, 0, 1)
			table.insert(Layers, {
				Image = Child,
				Position = Child.Position,
				Rotation = Child.Rotation,
				Phase = Child.Position.X.Scale * math.pi * 1.4 + Index * 0.27,
				Speed = 0.45 + Index * 0.035,
				Sweep = 14 + Depth * 12,
				Lift = 6 + Depth * 5,
				Tilt = 2 + Depth * 1.25,
			})
		end
	end

	local Connection: RBXScriptConnection?
	DialogueUI:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not DialogueUI.Enabled then
			if Connection then
				Connection:Disconnect()
				Connection = nil
			end

			for _, Layer in Layers do
				Layer.Image.Position = Layer.Position
				Layer.Image.Rotation = Layer.Rotation
			end
			return
		end

		if Connection or #Layers == 0 then
			return
		end

		local Elapsed = 0
		Connection = RunService.PreRender:Connect(function(DeltaTime: number)
			Elapsed += DeltaTime
			local Blend = math.min(Elapsed / 0.6, 1)

			for _, Layer in Layers do
				local Cycle = Elapsed * Layer.Speed + Layer.Phase
				local Sway = math.sin(Cycle) * Blend
				local Lift = math.sin(Cycle - math.pi / 2) * Blend
				local Tilt = Sway * Layer.Tilt

				-- Offset the center so the painted panel rocks from its base.
				local Angle = math.rad(Tilt)
				local PivotHeight = Layer.Image.AbsoluteSize.Y * 0.5
				local X = Sway * Layer.Sweep + math.sin(Angle) * PivotHeight
				local Y = Lift * Layer.Lift + (1 - math.cos(Angle)) * PivotHeight
				Layer.Image.Position = Layer.Position + UDim2.fromOffset(X, Y)
				Layer.Image.Rotation = Layer.Rotation + Tilt
			end
		end)
	end)
end

local function OffersDialog(Candidate: Instance, NPCName: string): boolean
	if Candidate.Name == NPCName then
		return true
	end

	local Prompt = Candidate:FindFirstChildWhichIsA("ProximityPrompt", true)
	return Prompt ~= nil and Prompt:GetAttribute("NPC") == NPCName
end

-- Fallback for when the server did not send the instance (or it is not streamed in): several NPCs
-- can share a name, so pick the closest one this player's Layer can see.
local function FindDialogNPC(NPCName: string): PVInstance?
	local NPCs = workspace:FindFirstChild("NPCs")
	local Candidates = CollectionService:GetTagged("NPCs")
	for _, Child in if NPCs then NPCs:GetChildren() else {} do
		table.insert(Candidates, Child)
	end

	local Character = Player.Character
	local Origin = if Character then Character:GetPivot().Position else nil
	local Nearest: PVInstance? = nil
	local NearestDistance = math.huge
	for _, Candidate in Candidates do
		if not Candidate:IsA("PVInstance") or not OffersDialog(Candidate, NPCName)
			or not LayerUtil.CanLocalPlayerSee(Candidate) then
			continue
		end

		local Distance = if Origin then (Candidate:GetPivot().Position - Origin).Magnitude else 0
		if Distance < NearestDistance then
			Nearest, NearestDistance = Candidate, Distance
		end
	end

	return Nearest
end

local function FinishDialog(NotifyServer: boolean?)
	local State = ActiveDialog
	if not State then
		return
	end

	ContextActionService:UnbindAction(ANSWER_ACTION)
	local Previous = State.PreviousSelection
	if not GuiService.SelectedObject and Previous and Previous.Parent then
		GuiService.SelectedObject = Previous
	end
	ActiveDialog = nil
	DialogueUI.Enabled = false
	CancelTweens(State)
	DialogWriter:Clear(true)
	DialogText.Text = ""
	HideAnswers()
	WavesFrame.Position = WavesPosition
	Holder.Position = HolderPosition

	if State.DistanceConnection then
		State.DistanceConnection:Disconnect()
	end
	if State.Prompt and State.Prompt.Parent then
		State.Prompt.Enabled = true
	end

	Player:SetAttribute("InDialog", false)
	MenuController:SetDialogHudFocus(false)
	HotbarController:SetDialogHidden(false)
	CameraController:SetDialogTarget(nil)

	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	if Root then
		Root.Anchored = false
	end

	if NotifyServer then
		DialogService:LeaveDialog()
	end
end

local function EndDialog(NotifyServer: boolean?, Immediately: boolean?)
	local State = ActiveDialog
	if not State then
		return
	end
	if State.Body.NPC == "Kaneda" then
		KanedaQuestController:StopAttack()
	end

	if Immediately or not DialogueUI.Enabled then
		FinishDialog(NotifyServer)
		return
	end
	if State.Closing then
		return
	end

	State.Closing = true
	State.AnswersReady = false
	if State.Typing then
		DialogWriter:PauseRender()
	end
	if State.DistanceConnection then
		State.DistanceConnection:Disconnect()
		State.DistanceConnection = nil
	end
	CancelTweens(State)
	HideAnswers()
	local WavesExitPosition, HolderExitPosition = GetOffscreenPositions()
	TweenPosition(State, Holder, HolderExitPosition, TEXT_EXIT)
	local WaveTween = TweenPosition(State, WavesFrame, WavesExitPosition, WAVES_EXIT)
	WaveTween.Completed:Once(function()
		if ActiveDialog == State then
			FinishDialog(NotifyServer)
		end
	end)
end

local function TypeDialogText(State: DialogState, Body: DialogBody)
	local function IsCurrent(): boolean
		return ActiveDialog == State and not State.Closing and State.Body == Body
	end
	if not IsCurrent() then
		return
	end

	local Text = LocalizationController:Translate(Body.npcText or "")
	if Text == "" then
		return
	end
	local Bounds = DialogText.AbsoluteSize
	if Bounds.X <= 0 or Bounds.Y <= 0 then
		DialogText.Text = Text
		return
	end

	local Message = Text:gsub('<font color="rgb%(([0-9, ]+)%)">(.-)</font>', function(Color: string, Inner: string): string
		return `<color={Color:gsub(" ", "")}>{Inner}</color>`
	end)
	local Tone = BubbleConfig.Tones.Calm
	local HasMarkup = Message:find("<", 1, true) ~= nil
	local Markup = ""
	local Size = math.min(MaxTextSize, math.floor(Bounds.Y))
	while Size > 0 do
		local Wrapped = if HasMarkup then Message else SpeechText.WrapJapanese(Message, Bounds.X / Size - 1)
		Markup = `<size={Size}>{Tone.Open}{Wrapped}{Tone.Close}</size>`
		DialogWriter:Render(Markup, true, true, true)
		if not IsCurrent() then
			return
		end
		local Measured = DialogWriter:GetConstructionSize()
		if Measured and Measured.X <= Bounds.X and Measured.Y <= Bounds.Y then
			break
		end
		Size = if Measured and Measured.Y > 0 then math.min(Size - 1, math.floor(Size * Bounds.Y / Measured.Y)) else 0
	end
	if Size < 1 then
		DialogText.Text = Text
		return
	end

	local Interval = if State.SkipTyping then 0 else Tone.Interval
	State.Typing = true
	DialogWriter:Render(`<interval={Interval}>{Markup}`, true)
	State.Typing = false
end

local function GetAnswerSlots(State: DialogState): number
	return if State.IntimidationAnswer then 2 else 3
end

-- Draws the input of the device in use, or hides the icon when it has none (touch).
local function DrawKey(Image: ImageLabel, Binding: ControlBindings.Binding)
	local Inputs = InputGlyphController:GetInputs(Binding)
	local Input = Inputs and Inputs[1]
	Image.Visible = Input ~= nil and InputGlyphController:Apply(Image, Input, "Outline")
end

local function DrawKeys()
	for _, Choice in Replies do
		DrawKey(Choice.Key, Choice.Binding)
	end
	DrawKey(IntimidateChoice.Key, IntimidateChoice.Binding)
	DrawKey(MoreChoice.Key, MoreChoice.Binding)
	DrawKey(LeaveKey, ControlBindings.Dialog.Leave)
end

local function RenderAnswers(State: DialogState)
	local Slots = GetAnswerSlots(State)
	for Slot, Choice in Replies do
		local Answer = if Slot <= Slots then State.Answers[State.FirstAnswerIndex + Slot - 1] else nil
		Choice.Button.Visible = Answer ~= nil
		Choice.Button.Interactable = State.AnswersReady and Answer ~= nil
		if Answer then
			Choice.Label.Text = LocalizationController:Translate(Answer.text or "")
		end
	end

	Intimidate.Visible = State.IntimidationAnswer ~= nil

	local Pages = math.ceil(#State.Answers / Slots)
	MoreChoice.Button.Visible = Pages > 1
	if Pages > 1 then
		local Page = math.ceil(State.FirstAnswerIndex / Slots)
		MoreChoice.Label.Text = `{LocalizationController:Translate("More options")} ({Page}/{Pages})`
	end
end

local function GetHiddenAnswerPosition(Button: ImageButton): UDim2
	local TextBottom = TextContainer.AbsolutePosition.Y + TextContainer.AbsoluteSize.Y
	local HiddenTop = TextBottom - Button.AbsoluteSize.Y - 4
	return Button.Position + UDim2.fromOffset(0, HiddenTop - Button.AbsolutePosition.Y)
end

local function RevealAnswers(State: DialogState, Body: DialogBody)
	RenderAnswers(State)
	LeaveButton.Visible = not Body.hideExit

	local LastTween: Tween?
	for _, Button in AnswerButtons do
		if Button.Visible then
			Button.Position = GetHiddenAnswerPosition(Button)

			local Info = if Button == Answer1 or Button == Answer2 then UPPER_ANSWERS_ENTRANCE else LOWER_ANSWERS_ENTRANCE
			LastTween = TweenPosition(State, Button, AnswerPositions[Button], Info)
		end
	end

	if LastTween then
		LastTween.Completed:Wait()
	end
	if ActiveDialog ~= State or State.Closing or State.Body ~= Body then
		return
	end

	table.clear(State.Tweens)
	State.AnswersReady = true
	State.ReadyAt = os.clock()
	for _, Button in AnswerButtons do
		Button.Interactable = Button.Visible
	end
end

local function RetractAnswers(State: DialogState): boolean
	State.AnswersReady = false
	LeaveButton.Visible = false
	local LastTween: Tween?
	for Index = #AnswerButtons, 1, -1 do
		local Button = AnswerButtons[Index]
		Button.Interactable = false
		if Button.Visible then
			local Info = if Button == Answer1 or Button == Answer2 then UPPER_ANSWERS_EXIT else LOWER_ANSWERS_EXIT
			LastTween = TweenPosition(State, Button, GetHiddenAnswerPosition(Button), Info)
		end
	end

	if LastTween then
		LastTween.Completed:Wait()
	end
	if ActiveDialog ~= State or State.Closing then
		return false
	end

	table.clear(State.Tweens)
	HideAnswers()
	return true
end

local function ShowDialogBody(State: DialogState, Body: DialogBody, Entrance: Tween?)
	State.Body = Body
	State.FirstAnswerIndex = 1
	State.AnswersReady = false
	State.SkipTyping = false
	State.Typing = false
	State.IntimidationAnswer = nil
	State.EndConversationAnswer = nil
	table.clear(State.Answers)
	HideAnswers()

	local ExitAnswer: DialogAnswer? = nil
	for _, Answer in Body.answers do
		if Answer.actionType == "intimidate" then
			State.IntimidationAnswer = Answer
		elseif Answer.actionType == "exit" then
			State.EndConversationAnswer = Answer
		elseif Answer.isExit then
			ExitAnswer = ExitAnswer or Answer
		else
			table.insert(State.Answers, Answer)
		end
	end

	if #State.Answers == 0 and ExitAnswer then
		table.insert(State.Answers, ExitAnswer)
	end

	NPCNameLabel.Text = Body.npcName or ""
	DialogWriter:Clear(true)
	DialogText.Text = ""
	task.spawn(function()
		if Entrance then
			Entrance.Completed:Wait()
		end

		TypeDialogText(State, Body)
		if ActiveDialog == State and not State.Closing and State.Body == Body then
			if Body.autoAnswer then
				for _, Answer in Body.answers do
					if Answer.index == Body.autoAnswer then
						State.AnswersReady = true
						ChooseAnswer(State, Answer)
						return
					end
				end
			end
			RevealAnswers(State, Body)
		end
	end)
end

function ChooseAnswer(State: DialogState, Answer: DialogAnswer?)
	if State.Answering or not State.AnswersReady or not Answer then
		return
	end

	State.Answering = true
	if not RetractAnswers(State) then
		return
	end

	local Success, Result = pcall(function()
		return DialogService:Answer(Answer.index)
	end)
	if ActiveDialog ~= State or State.Closing then
		return
	end

	State.Answering = false
	if Success and typeof(Result) == "table" then
		ShowDialogBody(State, Result)
	else
		EndDialog(not Success or Result ~= "EndDialog")
	end
end

local function PickReply(Slot: number)
	local State = ActiveDialog
	if State and Slot <= GetAnswerSlots(State) then
		ChooseAnswer(State, State.Answers[State.FirstAnswerIndex + Slot - 1])
	end
end

local function PickIntimidate()
	local State = ActiveDialog
	if State then
		ChooseAnswer(State, State.IntimidationAnswer)
	end
end

-- Goes to the next page of answers, and from the last one back to the first.
local function ShowMoreAnswers()
	local State = ActiveDialog
	if not State or State.Answering or not State.AnswersReady then
		return
	end

	local NextIndex = State.FirstAnswerIndex + GetAnswerSlots(State)
	State.FirstAnswerIndex = if NextIndex <= #State.Answers then NextIndex else 1
	RenderAnswers(State)
end

local function LeaveConversation()
	local State = ActiveDialog
	if not State or not State.AnswersReady or State.Answering or State.Body.hideExit then
		return
	end

	if State.EndConversationAnswer then
		ChooseAnswer(State, State.EndConversationAnswer)
	elseif RetractAnswers(State) then
		EndDialog(true)
	end
end

local function IsBoundTo(Binding: ControlBindings.Binding, KeyCode: Enum.KeyCode): boolean
	return (Binding.Keyboard ~= nil and table.find(Binding.Keyboard, KeyCode) ~= nil)
		or (Binding.Gamepad ~= nil and table.find(Binding.Gamepad, KeyCode) ~= nil)
end

local function PickByInput(KeyCode: Enum.KeyCode)
	if IsBoundTo(ControlBindings.Dialog.Leave, KeyCode) then
		LeaveConversation()
	elseif IsBoundTo(MoreChoice.Binding, KeyCode) then
		ShowMoreAnswers()
	elseif Intimidate.Visible and IsBoundTo(IntimidateChoice.Binding, KeyCode) then
		PickIntimidate()
	else
		for Slot, Choice in Replies do
			if IsBoundTo(Choice.Binding, KeyCode) then
				PickReply(Slot)
				return
			end
		end
	end
end

local function OnAnswerInput(_: string, InputState: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	local State = ActiveDialog
	if not State or InputState ~= Enum.UserInputState.Begin or GuiService.MenuIsOpen
		or UserInputService:GetFocusedTextBox() then
		return Enum.ContextActionResult.Pass
	end

	-- While the NPC talks, the skip input goes on to "SkipDialogText".
	if not State.AnswersReady then
		return Enum.ContextActionResult.Pass
	end
	if Input.KeyCode ~= Enum.KeyCode.ButtonA or os.clock() - State.ReadyAt >= SKIP_GRACE then
		task.spawn(PickByInput, Input.KeyCode)
	end
	return Enum.ContextActionResult.Sink
end

local function BindAnswerInputs()
	local Inputs: { Enum.KeyCode } = {}
	for _, Binding in ControlBindings.Dialog do
		for _, Device in { Binding.Keyboard or {}, Binding.Gamepad or {} } do
			for _, Input in Device do
				table.insert(Inputs, Input :: Enum.KeyCode)
			end
		end
	end
	ContextActionService:BindActionAtPriority(ANSWER_ACTION, OnAnswerInput, false, INPUT_PRIORITY, table.unpack(Inputs))
end

local function StartDialog(Body: DialogBody)
	if ActiveDialog then
		if not ActiveDialog.Closing then
			return
		end
		FinishDialog()
	end

	local State: DialogState = {
		Body = Body,
		Answers = {},
		FirstAnswerIndex = 1,
		Answering = false,
		AnswersReady = false,
		ReadyAt = 0,
		Closing = false,
		SkipTyping = false,
		PreviousSelection = GuiService.SelectedObject,
		Typing = false,
		Tweens = {},
	}
	ActiveDialog = State
	-- The answers have buttons of their own, so nothing is left selected for the gamepad to press.
	GuiService.SelectedObject = nil
	BindAnswerInputs()
	if Body.NPC == "Kaneda" and Player.Character then
		KanedaQuestController:PreloadTurn(Player.Character)
	end

	local NPC = Body.target or Body.model or FindDialogNPC(Body.NPC)
	if NPC then
		local Prompt = NPC:FindFirstChildWhichIsA("ProximityPrompt", true)
		if Prompt and Prompt.Enabled and not Body.target then
			State.Prompt = Prompt
			Prompt.Enabled = false
		end

		State.DistanceConnection = RunService.Heartbeat:Connect(function()
			local CurrentCharacter = Player.Character
			if not CurrentCharacter or not NPC.Parent
				or (NPC:GetPivot().Position - CurrentCharacter:GetPivot().Position).Magnitude > (Body.range or MAX_DIALOG_DISTANCE)
			then
				EndDialog(true)
			end
		end)
	end

	Player:SetAttribute("InDialog", true)
	MenuController:SetDialogHudFocus(true)
	HotbarController:SetDialogHidden(true)
	CameraController:SetDialogTarget(NPC)
	ShowDialogBody(State, Body, AnimateEntrance(State))
end

local function GetChoice(Button: ImageButton, Binding: ControlBindings.Binding): Choice
	local Content = Button:WaitForChild("Content") :: Frame
	return {
		Button = Button,
		Key = Content:WaitForChild("Key") :: ImageLabel,
		Label = Content:WaitForChild("TextLabel") :: TextLabel,
		Binding = Binding,
	}
end

function DialogController:IsTalkingTo(Npc: string): boolean
	return ActiveDialog ~= nil and not ActiveDialog.Closing and ActiveDialog.Body.NPC == Npc
end

function DialogController.KnitStart()
	local PlayerGui = Player:WaitForChild("PlayerGui")
	local Menu = PlayerGui:WaitForChild("Menu")
	DialogueUI = Menu:WaitForChild("Dialog") :: ScreenGui
	WavesFrame = DialogueUI:WaitForChild("Waves") :: Frame
	Holder = DialogueUI:WaitForChild("Holder") :: Frame
	NPCHeader = Holder:WaitForChild("NPC") :: Frame
	TextContainer = Holder:WaitForChild("Text") :: Frame
	NPCNameLabel = NPCHeader:WaitForChild("NPCName") :: TextLabel
	DialogText = TextContainer:WaitForChild("TextLabel") :: TextLabel
	DialogText.Text = ""
	DialogText:SetAttribute("NoTranslate", true)
	local TextLimit = DialogText:FindFirstChildWhichIsA("UITextSizeConstraint")
	MaxTextSize = if TextLimit then math.min(TextLimit.MaxTextSize, 100) else DialogText.TextSize
	local Markups = HyperText.newMarkups()
	Markups.font.value = DialogText.FontFace.Family
	Markups.weight.value = DialogText.FontFace.Weight
	Markups.color.value = DialogText.TextColor3
	Markups.ZIndex.value = DialogText.ZIndex
	local Stroke = DialogText:FindFirstChildWhichIsA("UIStroke")
	if Stroke and Stroke.Enabled then
		Markups.stroke.value = true
		Markups.stroke.attributes.color = Stroke.Color
		Markups.stroke.attributes.thickness = Stroke.Thickness
		Markups.stroke.attributes.trans = Stroke.Transparency
	end
	local TypewriterSound = SoundService.SoundServicePackage.UI.Dialog.DialogTypewriter :: Sound
	Markups.soundId.value = TypewriterSound.SoundId
	Markups.soundId.attributes.volume = 0.25
	DialogWriter = HyperText.new(DialogText, Markups)

	Answer1 = Holder:WaitForChild("Answer1") :: ImageButton
	Answer2 = Holder:WaitForChild("Answer2") :: ImageButton
	local Answer3 = Holder:WaitForChild("Answer3") :: ImageButton
	Intimidate = Holder:WaitForChild("Intimidate") :: ImageButton
	local MoreOptions = Holder:WaitForChild("MoreOptions") :: ImageButton
	LeaveButton = NPCHeader:WaitForChild("Leave") :: ImageButton
	LeaveKey = LeaveButton:WaitForChild("Key") :: ImageLabel
	Replies = {
		GetChoice(Answer1, ControlBindings.Dialog.Answer1),
		GetChoice(Answer2, ControlBindings.Dialog.Answer2),
		GetChoice(Answer3, ControlBindings.Dialog.Answer3),
	}
	-- Takes the place of the third answer.
	IntimidateChoice = GetChoice(Intimidate, ControlBindings.Dialog.Answer3)
	MoreChoice = GetChoice(MoreOptions, ControlBindings.Dialog.More)
	AnswerButtons = { Intimidate, Answer3, MoreOptions, Answer1, Answer2 }
	WavesPosition = WavesFrame.Position
	HolderPosition = Holder.Position
	for _, Button in AnswerButtons do
		AnswerPositions[Button] = Button.Position
		TextContainer.ZIndex = math.max(TextContainer.ZIndex, Button.ZIndex + 1)
	end
	DialogueUI.Enabled = false
	HideAnswers()
	BindWaveAnimation(WavesFrame)

	DialogService = Knit.GetService("DialogService")
	HotbarController = Knit.GetController("HotbarController")
	InputGlyphController = Knit.GetController("InputGlyphController")
	LocalizationController = Knit.GetController("LocalizationController")
	CameraController = Knit.GetController("CameraController")
	KanedaQuestController = Knit.GetController("KanedaQuestController")
	MenuController = Knit.GetController("MenuController")

	DrawKeys()
	InputGlyphController.Changed:Connect(DrawKeys)

	for Slot, Choice in Replies do
		Choice.Button.Activated:Connect(function()
			PickReply(Slot)
		end)
	end
	Intimidate.Activated:Connect(PickIntimidate)
	MoreOptions.Activated:Connect(ShowMoreAnswers)
	MenuController:BindCloseButton(LeaveButton, function()
		task.spawn(LeaveConversation)
	end)

	local SkipInput: Enum.UserInputType?
	ContextActionService:BindActionAtPriority("SkipDialogText", function(_, InputState: Enum.UserInputState, Input: InputObject)
		if SkipInput == Input.UserInputType and (InputState == Enum.UserInputState.End or InputState == Enum.UserInputState.Cancel) then
			SkipInput = nil
			return Enum.ContextActionResult.Sink
		end
		local State = ActiveDialog
		if InputState == Enum.UserInputState.Begin and State and not State.AnswersReady and not State.Closing
			and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox() then
			SkipInput = Input.UserInputType
			State.SkipTyping = true
			if State.Typing then
				DialogWriter:CompleteRender()
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, INPUT_PRIORITY, Enum.KeyCode.ButtonA)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		if SkipInput == Gamepad then
			SkipInput = nil
		end
	end)
	Player:GetMouse().Button1Down:Connect(function()
		if ActiveDialog then
			ActiveDialog.SkipTyping = true
			if ActiveDialog.Typing and not ActiveDialog.Closing then
				DialogWriter:CompleteRender()
			end
		end
	end)
	Player.CharacterRemoving:Connect(function()
		EndDialog(true, true)
	end)
	DialogueUI:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not DialogueUI.Enabled then
			EndDialog(true)
		end
	end)
	DialogService.CloseDialogEvent:Connect(function()
		EndDialog()
	end)
	DialogService.StartDialogEvent:Connect(StartDialog)
end

return DialogController
