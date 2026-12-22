local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BubbleConfig = require(ReplicatedStorage.Shared.BubbleConfig)
local HyperText = require(ReplicatedStorage.Shared.Vendor.HyperText)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)

-- The speech bubbles above village NPCs (and the player's own lines in a conversation): one bubble
-- per speaker, built from ReplicatedStorage.Assets.UIS.NpcBubble, its line written by HyperText in
-- the colors and motion of its tone (BubbleConfig). While the player talks to someone, that one's
-- bubbles stand out and everyone else's fade to half.
local NpcBubbleController = Knit.CreateController({ Name = "NpcBubbleController" })

type Bubble = {
	Speaker: Model,
	Gui: BillboardGui,
	Group: CanvasGroup,
	Panel: Frame,
	Stroke: UIStroke,
	Tail: TextLabel,
	Tone: BubbleConfig.Tone,
	Tween: Tween?,
	Leaving: boolean,
}

local NAME_SCAN_SECONDS = 3
-- Letters, apostrophes and the bytes of accented letters (Kyūzō), without the Japanese that may follow.
local WORD_PATTERN = "[%a\xC3-\xC5][%a'\x80-\xBF\xC3-\xC5]*"
-- The bytes that start a kana, a kanji or a full-width sign (U+3000 and up).
local JAPANESE_PATTERN = "[\xE3-\xE9]"
local FIRST_WIDE_CODE = 0x2000
local LATIN_WIDTH = 0.55
local NO_LINE_START = "、。，．！？!?」』）)…ー〜ぁぃぅぇぉっゃゅょァィゥェォッャュョ　*"

local Player = Players.LocalPlayer
local Template = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("UIS"):WaitForChild("NpcBubble") :: BillboardGui

local SocialController
local Folder: Folder? = nil
local Bubbles: { [Model]: Bubble } = {}
local Focused: Model? = nil
local KeywordColors: { [string]: Color3 } = {}
local Names: { [string]: boolean } = {}
local LastNameScan = -math.huge
local Markups = HyperText.newMarkups()

local function ToTag(Color: Color3): string
	return string.format("%d,%d,%d", Color.R * 255, Color.G * 255, Color.B * 255)
end

local function GetFolder(): Folder
	if Folder and Folder.Parent then
		return Folder
	end

	local Created = Instance.new("Folder")
	Created.Name = "NpcBubbles"
	-- What NPCs say comes from the server in the player's language.
	Created:SetAttribute("NoTranslate", true)
	Created.Parent = Player:WaitForChild("PlayerGui")
	Folder = Created
	return Created
end

-- The names worth coloring: the player's own and every village NPC's.
local function RefreshNames()
	if os.clock() - LastNameScan < NAME_SCAN_SECONDS then
		return
	end
	LastNameScan = os.clock()

	Names[Player.DisplayName] = true
	Names[Player.Name] = true
	local Entities = workspace:FindFirstChild("Entity")
	if not Entities then
		return
	end
	for _, Npc in Entities:GetChildren() do
		local Name = Npc:GetAttribute("NpcName")
		if typeof(Name) == "string" then
			Names[Name] = true
		end
	end
end

-- Splits a line into what must stay together: a Latin word, or one Japanese character along with the
-- punctuation that may not start a line. Returns each piece with its width in full-width characters.
local function SplitPieces(Message: string): { { Text: string, Width: number } }
	local Pieces: { { Text: string, Width: number } } = {}
	local WasLatin = false
	for _, Code in utf8.codes(Message) do
		local Letter = utf8.char(Code)
		local IsLatin = Code < FIRST_WIDE_CODE
		local Width = if IsLatin then LATIN_WIDTH else 1
		local Last = Pieces[#Pieces]

		if Last and ((IsLatin and WasLatin) or string.find(NO_LINE_START, Letter, 1, true)) then
			Last.Text ..= Letter
			Last.Width += Width
		else
			table.insert(Pieces, { Text = Letter, Width = Width })
		end
		WasLatin = IsLatin
	end

	return Pieces
end

-- HyperText only breaks a line at a space, and Japanese has none: this puts the line breaks in.
local function WrapJapanese(Message: string): string
	if not string.find(Message, JAPANESE_PATTERN) then
		return Message
	end

	local Limit = BubbleConfig.MaxWidth / BubbleConfig.TextSize - 1
	local Wrapped, Width = "", 0
	for _, Piece in SplitPieces(Message) do
		if Width > 0 and Width + Piece.Width > Limit then
			Wrapped ..= "\n"
			Width = 0
		end
		Wrapped ..= Piece.Text
		Width += Piece.Width
	end

	return Wrapped
end

-- Paints names and keywords in their colors; the tone's own tags wrap the whole line.
local function Format(Message: string, Tone: BubbleConfig.Tone): string
	-- HyperText reads every "<" as the start of a tag.
	local Clean = WrapJapanese((Message:gsub("[<>]", "")))
	local Painted = Clean:gsub(WORD_PATTERN, function(Word: string): string?
		if Names[Word] then
			return `<color={ToTag(BubbleConfig.NameHighlight)}><weight=bold>{Word}</weight></color>`
		end
		local Color = Tone.Keywords and KeywordColors[Word:lower()]
		if Color then
			return `<color={ToTag(Color)}>{Word}</color>`
		end
		return nil
	end)

	return `<interval={Tone.Interval}>{Tone.Open}{Painted}{Tone.Close}`
end

local function IsOwnSide(Speaker: Model): boolean
	return Speaker == Focused or Speaker == Player.Character
end

local function GetTargetTransparency(Speaker: Model): number
	return if Focused and not IsOwnSide(Speaker) then BubbleConfig.BackgroundTransparency else 0
end

local function GetStrokeColor(Bubble: Bubble): Color3
	return if Focused and Bubble.Speaker == Focused then BubbleConfig.FocusStroke else Bubble.Tone.Stroke
end

local function FadeTo(Bubble: Bubble, Transparency: number, Seconds: number): Tween
	if Bubble.Tween then
		Bubble.Tween:Cancel()
	end

	local Tween = TweenService:Create(Bubble.Group, TweenInfo.new(Seconds, Enum.EasingStyle.Quad), {
		GroupTransparency = Transparency,
	})
	Bubble.Tween = Tween
	Tween:Play()
	return Tween
end

local function Remove(Bubble: Bubble)
	if Bubbles[Bubble.Speaker] == Bubble then
		Bubbles[Bubble.Speaker] = nil
	end
	Bubble.Gui:Destroy()
end

local function Dismiss(Bubble: Bubble)
	if Bubble.Leaving then
		return
	end
	Bubble.Leaving = true

	FadeTo(Bubble, 1, BubbleConfig.FadeOutSeconds).Completed:Once(function()
		Remove(Bubble)
	end)
end

local function GetSpeakerInfo(Speaker: Model, Unknown: boolean?): (string?, Color3)
	if Speaker == Player.Character then
		return Player.DisplayName, BubbleConfig.NameColors.Player
	end

	local Other = Players:GetPlayerFromCharacter(Speaker)
	if Other then
		return Other.DisplayName, BubbleConfig.NameColors.Player
	end

	local Name = if Unknown then BubbleConfig.UnknownName else Speaker:GetAttribute("NpcName")
	local IsGuard = string.find(Speaker.Name, "Guard") ~= nil
	return if typeof(Name) == "string" then Name else nil,
		if IsGuard then BubbleConfig.NameColors.Guard else BubbleConfig.NameColors.Villager
end

local function Build(Speaker: Model, Head: BasePart, Tone: BubbleConfig.Tone, Unknown: boolean?): Bubble
	local Gui = Template:Clone()
	local Group = Gui:FindFirstChild("Bubble") :: CanvasGroup
	local Panel = Group:FindFirstChild("Panel") :: Frame
	local Tail = Group:FindFirstChild("Tail") :: TextLabel
	local SpeakerLabel = Panel:FindFirstChild("Speaker") :: TextLabel

	local Name, NameColor = GetSpeakerInfo(Speaker, Unknown)
	SpeakerLabel.Visible = Name ~= nil
	SpeakerLabel.Text = Name or ""
	SpeakerLabel.TextColor3 = NameColor
	Panel.BackgroundColor3 = Tone.Panel
	Tail.TextColor3 = Tone.Panel

	Group.GroupTransparency = 1
	Group.Position = UDim2.new(0.5, 0, 1, BubbleConfig.RiseOffset)
	Gui.Adornee = Head
	Gui.Parent = GetFolder()

	local Bubble: Bubble = {
		Speaker = Speaker,
		Gui = Gui,
		Group = Group,
		Panel = Panel,
		Stroke = Panel:FindFirstChildWhichIsA("UIStroke") :: UIStroke,
		Tail = Tail,
		Tone = Tone,
		Tween = nil,
		Leaving = false,
	}
	Bubble.Stroke.Color = GetStrokeColor(Bubble)
	return Bubble
end

local function GetHoldSeconds(Message: string): number
	return math.min(BubbleConfig.HoldMax, BubbleConfig.HoldBase + (utf8.len(Message) or #Message) * BubbleConfig.HoldPerLetter)
end

-- Measures the line, fits the bubble to it, then writes it out letter by letter.
local function Write(Bubble: Bubble, Message: string)
	local Body = Bubble.Panel:FindFirstChild("Body") :: Frame
	local Markup = Format(Message, Bubble.Tone)
	local Writer = HyperText.new(Body, Markups)
	if Bubbles[Bubble.Speaker] ~= Bubble then
		return
	end

	Body.Size = UDim2.fromOffset(BubbleConfig.MaxWidth, BubbleConfig.MaxWidth)
	Writer:Render(Markup, true, true, true)
	local Size = Writer:GetConstructionSize()
	if Bubbles[Bubble.Speaker] ~= Bubble or not Size then
		return
	end
	Body.Size = UDim2.fromOffset(math.ceil(Size.X) + 2, math.ceil(Size.Y) + 2)

	TweenService:Create(Bubble.Group, TweenInfo.new(BubbleConfig.FadeInSeconds * 2, Enum.EasingStyle.Back), {
		Position = UDim2.fromScale(0.5, 1),
	}):Play()
	FadeTo(Bubble, GetTargetTransparency(Bubble.Speaker), BubbleConfig.FadeInSeconds)

	Writer.onRenderEnded:Once(function()
		task.delay(GetHoldSeconds(Message), function()
			if Bubbles[Bubble.Speaker] == Bubble then
				Dismiss(Bubble)
			end
		end)
	end)
	Writer:Render(Markup)
end

function NpcBubbleController:Show(Character: Model, Message: string, ToneName: string?, Unknown: boolean?): boolean
	local Head = Character:FindFirstChild("Head")
	if not Head or not Head:IsA("BasePart") or not Head:IsDescendantOf(workspace) then
		return false
	end
	if not LayerUtil.CanLocalPlayerSee(Character) then
		return false
	end

	-- A new line replaces whatever the speaker was saying.
	local Previous = Bubbles[Character]
	if Previous then
		Remove(Previous)
	end

	RefreshNames()
	local Tone = BubbleConfig.Tones[ToneName or BubbleConfig.DefaultTone] or BubbleConfig.Tones[BubbleConfig.DefaultTone]
	local Bubble = Build(Character, Head, Tone, Unknown)
	Bubbles[Character] = Bubble
	task.spawn(Write, Bubble, Message)
	return true
end

-- The one the player talks to stands out; everyone else fades to half until the talk ends.
local function OnFocusChanged(Npc: Model?)
	Focused = Npc
	for Speaker, Bubble in Bubbles do
		if not Bubble.Leaving then
			Bubble.Stroke.Color = GetStrokeColor(Bubble)
			FadeTo(Bubble, GetTargetTransparency(Speaker), BubbleConfig.FocusFadeSeconds)
		end
	end
end

function NpcBubbleController.KnitInit()
	SocialController = Knit.GetController("SocialController")

	for _, Group in BubbleConfig.KeywordGroups do
		for _, Word in Group.Words do
			KeywordColors[Word] = Group.Color
		end
	end
	Markups.font.value = BubbleConfig.FontFamily
	Markups.size.value = BubbleConfig.TextSize
	Markups.color.value = BubbleConfig.TextColor
end

function NpcBubbleController.KnitStart()
	SocialController.FocusChanged:Connect(OnFocusChanged)

	-- The server already paces what each NPC says; an NPC streamed out arrives as nil.
	Knit.GetService("NpcSpeechService").Speak:Connect(function(Character: Model?, Message: string, Tone: string?, Unknown: boolean?, Answered: { Model }?)
		-- Whoever it answers has had their turn, so only one bubble of a conversation shows at a time.
		for _, Speaker in Answered or {} do
			local Bubble = Bubbles[Speaker]
			if Bubble and Speaker ~= Character then
				Dismiss(Bubble)
			end
		end

		if Character then
			NpcBubbleController:Show(Character, Message, Tone, Unknown)
		end
	end)
end

return NpcBubbleController
