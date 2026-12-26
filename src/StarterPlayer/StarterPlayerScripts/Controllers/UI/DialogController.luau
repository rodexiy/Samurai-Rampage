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
	Closing: boolean,
	SkipTyping: boolean,
	PreviousSelection: GuiObject?,
	Typing: boolean,
	Tweens: { Tween },
	Prompt: ProximityPrompt?,
	DistanceConnection: RBXScriptConnection?,
}

local Player = Players.LocalPlayer
local MAX_DIALOG_DISTANCE = 12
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
local EndConversation: ImageButton
local AnswerButtons: { ImageButton }
local ReplyButtons: { ImageButton }
local ReplyLabels: { TextLabel }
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
	local Selected = GuiService.SelectedObject
	if Selected and Selected:IsDescendantOf(DialogueUI) then
		GuiService.SelectedObject = nil
	end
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

	local Selected = GuiService.SelectedObject
	if not Selected or Selected:IsDescendantOf(DialogueUI) then
		local Previous = State.PreviousSelection
		GuiService.SelectedObject = if Previous and Previous.Parent then Previous else nil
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

local function RenderAnswers(State: DialogState)
	local Slots = GetAnswerSlots(State)
	local HasMore = #State.Answers > Slots
	Intimidate.Visible = State.IntimidationAnswer ~= nil
	for Slot, Button in ReplyButtons do
		local IsMore = HasMore and Slot == Slots
		local Answer = State.Answers[State.FirstAnswerIndex + Slot - 1]
		Button.Visible = Slot <= Slots and (IsMore or Answer ~= nil)
		if Button.Visible then
			ReplyLabels[Slot].Text = LocalizationController:Translate(if IsMore then "More options" else (Answer and Answer.text) or "")
		end
		Button.Interactable = State.AnswersReady and Button.Visible
	end
end

local function FocusAnswer(State: DialogState, Reset: boolean?)
	if not State.AnswersReady or UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
		return
	end
	local Selected = GuiService.SelectedObject
	if not Reset and Selected and Selected:IsDescendantOf(DialogueUI) and Selected.Visible then
		return
	end
	for _, Button in { ReplyButtons[1], ReplyButtons[2], ReplyButtons[3], Intimidate, EndConversation } do
		if Button.Visible and Button.Interactable then
			GuiService.SelectedObject = Button
			return
		end
	end
end

local function GetHiddenAnswerPosition(Button: ImageButton): UDim2
	local TextBottom = TextContainer.AbsolutePosition.Y + TextContainer.AbsoluteSize.Y
	local HiddenTop = TextBottom - Button.AbsoluteSize.Y - 4
	return Button.Position + UDim2.fromOffset(0, HiddenTop - Button.AbsolutePosition.Y)
end

local function RevealAnswers(State: DialogState, Body: DialogBody)
	RenderAnswers(State)
	EndConversation.Visible = not Body.hideExit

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
	for _, Button in AnswerButtons do
		Button.Interactable = Button.Visible
	end
	FocusAnswer(State)
end

local function RetractAnswers(State: DialogState): boolean
	State.AnswersReady = false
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
		Closing = false,
		SkipTyping = false,
		PreviousSelection = GuiService.SelectedObject,
		Typing = false,
		Tweens = {},
	}
	ActiveDialog = State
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
	EndConversation = Holder:WaitForChild("EndConversation") :: ImageButton
	ReplyButtons = { Answer1, Answer2, Answer3 }
	ReplyLabels = {}
	for Slot, Button in ReplyButtons do
		ReplyLabels[Slot] = Button:WaitForChild("TextLabel") :: TextLabel
	end
	AnswerButtons = { Intimidate, Answer3, EndConversation, Answer1, Answer2 }
	WavesPosition = WavesFrame.Position
	HolderPosition = Holder.Position
	for _, Button in AnswerButtons do
		Button.Selectable = true
		AnswerPositions[Button] = Button.Position
		TextContainer.ZIndex = math.max(TextContainer.ZIndex, Button.ZIndex + 1)
	end
	DialogueUI.Enabled = false
	HideAnswers()
	BindWaveAnimation(WavesFrame)

	DialogService = Knit.GetService("DialogService")
	HotbarController = Knit.GetController("HotbarController")
	LocalizationController = Knit.GetController("LocalizationController")
	CameraController = Knit.GetController("CameraController")
	KanedaQuestController = Knit.GetController("KanedaQuestController")
	MenuController = Knit.GetController("MenuController")

	for Slot, Button in ReplyButtons do
		Button.Activated:Connect(function()
			local State = ActiveDialog
			if not State or State.Answering or not State.AnswersReady or not Button.Visible then
				return
			end

			local Slots = GetAnswerSlots(State)
			if Slot == Slots and #State.Answers > Slots then
				local NextIndex = State.FirstAnswerIndex + Slots - 1
				State.FirstAnswerIndex = if NextIndex <= #State.Answers then NextIndex else 1
				RenderAnswers(State)
				FocusAnswer(State, true)
			else
				ChooseAnswer(State, State.Answers[State.FirstAnswerIndex + Slot - 1])
			end
		end)
	end
	Intimidate.Activated:Connect(function()
		local State = ActiveDialog
		if State then
			ChooseAnswer(State, State.IntimidationAnswer)
		end
	end)
	MenuController:BindCloseButton(EndConversation, function()
		local State = ActiveDialog
		if not State or not State.AnswersReady or State.Answering or State.Body.hideExit then
			return
		end

		if State.EndConversationAnswer then
			task.spawn(ChooseAnswer, State, State.EndConversationAnswer)
		else
			task.spawn(function()
				if RetractAnswers(State) then
					EndDialog(true)
				end
			end)
		end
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
	end, false, Enum.ContextActionPriority.High.Value + 50, Enum.KeyCode.ButtonA)
	UserInputService.GamepadDisconnected:Connect(function(Gamepad: Enum.UserInputType)
		if SkipInput == Gamepad then
			SkipInput = nil
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		if ActiveDialog then
			FocusAnswer(ActiveDialog)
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
