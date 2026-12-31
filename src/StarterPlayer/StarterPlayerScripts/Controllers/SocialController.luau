local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local SetAutoRotate = require(ReplicatedStorage.Shared.Utils.SetAutoRotate)
local SettingsConfig = require(ReplicatedStorage.Shared.SettingsConfig)

-- Talking to village NPCs, as in open world games: unarmed, press or hold the block input (F / L2)
-- while facing an NPC to focus on it (the Talk Focus setting picks toggle or hold for each device), and
-- pick what to say from the options in the box at the bottom of the screen (NpcTalkController).
-- On touch, whoever is in reach shows a button to tap instead (PromptController), and "Leave" ends the talk.
-- Anyone lying beaten on the ground can be talked to the same way. Someone who waits for the player
-- (a guard asking for their side) is the one focused, wherever the camera looks.
-- A ronin met on the road is talked to the same way (RoninTalkService), even sword in hand.
-- Letting go (or pressing again, in toggle mode) pauses the conversation: focusing the same NPC again
-- shortly after picks it up where it was. The server (NpcSocialService) runs the conversation itself.
-- An NPC may hand over a letter: it opens on the screen (LetterController) and the talk waits for the
-- player to put it down.
local SocialController = Knit.CreateController({ Name = "SocialController" })
local FocusChanged = Instance.new("BindableEvent")
-- Fires with the NPC the player now talks to, or nil when the talk ends or pauses.
SocialController.FocusChanged = FocusChanged.Event

type OptionInfo = { Id: string, Label: string }
type FocusInfo = { Name: string, Title: string, Options: { OptionInfo }, Busy: boolean }
type LetterInfo = { Recipient: string, Message: string, Signature: string }
type ChoiceResult = { Name: string, Title: string, Options: { OptionInfo }, Letter: LetterInfo? }
type Slot = { Keyboard: Enum.KeyCode, Gamepad: Enum.KeyCode }
-- The talk with one NPC, kept while the player lets go and comes back.
type Conversation = { Npc: Model, Options: { OptionInfo }, Busy: boolean, Picked: number? }
type Header = { Name: string, Title: string }
-- Pause keeps the conversation for a while, End finishes it, Silent drops it (the server ended it).
type StopMode = "Pause" | "End" | "Silent"

local SCAN_SECONDS = 0.2
local TALK_RANGE = 12
local FRONT_DOT = 0.35
local TURN_SPEED = 10
local HINT_ID = "Social"
local SUMMON_SECONDS = 12
local HINT_PRIORITY = 5
local FOCUS_ACTION = "SocialFocus"
local OPTION_ACTION = "SocialOption"
local FOCUS_PRIORITY = Enum.ContextActionPriority.High.Value + 20
local HIGHLIGHT_COLOR = Color3.fromRGB(232, 205, 150)
-- Turning to someone else in the group while focused works like switching a lock-on target: a right
-- stick push or a mouse flick to one side, with the same sensitivity settings.
local GROUP_RANGE = TALK_RANGE * 1.5
local SWITCH_COOLDOWN = 0.3
local MOUSE_SWIPE_DECAY = 8
local STICK_REARM = 0.3
-- How long the one switched to stays the target while the camera comes around to it.
local SWITCH_PIN_SECONDS = 1.2
-- One button per option, in the order the options come.
local SLOTS: { Slot } = {
	{ Keyboard = Enum.KeyCode.One, Gamepad = Enum.KeyCode.ButtonY },
	{ Keyboard = Enum.KeyCode.Two, Gamepad = Enum.KeyCode.ButtonX },
	{ Keyboard = Enum.KeyCode.Three, Gamepad = Enum.KeyCode.ButtonA },
	{ Keyboard = Enum.KeyCode.Four, Gamepad = Enum.KeyCode.ButtonB },
}
-- While any of these character attributes is set, the player can't stop to talk.
local BUSY_ATTRIBUTES = {
	"Died", "Downed", "Ragdoll", "Mounted", "Carried", "Meditating", "Climbing", "Fishing", "RealmEditing", "InWater",
	"Kicking",
}
-- These keep the player from talking to anyone but someone lying on the ground: right after a fight,
-- sword still in hand, is when they stand over the one they beat. Not while others are still on them.
local CALM_ATTRIBUTES = { "InCombat", "WeaponEquipped", "BowEquipped" }

local Player = Players.LocalPlayer
local Talk = ControlBindings.Combat.Talk

local CameraController
local ControlHintsController
local KeybindController
local LetterController
local NpcSocialService
local NpcTalkController
local PromptController

local Target: Model? = nil
local Focused: Model? = nil
-- True while the talk input keeps the focus on: held down, or pressed once in toggle mode (Toggled).
local Holding = false
local Toggled = false
-- The talk input's press was taken here, so its release is too.
local PressTaken = false
local Current: Conversation? = nil
local Header: Header? = nil
-- Someone waiting for the player to talk to them: the talk hint points at them for a while.
local Summoner: Model? = nil
local SummonedUntil = 0
-- The last one who called: a guard asking about the bow in the player's hands is answered with it still
-- there. The server ends the talk once they have no more questions.
local Asker: Model? = nil
local Highlight: Highlight? = nil
local TurnConnection: RBXScriptConnection? = nil
local FocusRevision = 0
-- Set while a focus request is on its way, so a held key and a calling NPC never start two at once.
local Requesting = false
-- While the player reads a letter of the talk.
local Reading = false
local Pinned: Model? = nil
local PinnedUntil = 0
local MouseSwipe = 0
local StickArmed = true
local LastSwitch = 0
local ShownPrompts: { [ProximityPrompt]: boolean } = {}

local function CanTalk(Character: Model, Other: Model?): boolean
	if Player:GetAttribute("InDialog") or (Player:GetAttribute("ReadingLetter") and not Reading) then
		return false
	end
	for _, Attribute in BUSY_ATTRIBUTES do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	if Other and Other:GetAttribute("Downed") then
		return not Character:GetAttribute("UnderAttack")
	end
	if Other and Other:GetAttribute("RoadTalk") then
		return not Character:GetAttribute("InCombat")
	end
	-- The one fishing with the player doesn't mind the rod in their hands.
	local Tool = Character:FindFirstChildWhichIsA("Tool")
	local IsRod = Tool ~= nil and Tool.Name == FishingConfig.ToolName
	if Tool and not (IsRod and Other and Other:GetAttribute("CompanionUserId") == Player.UserId) then
		return false
	end
	for _, Attribute in CALM_ATTRIBUTES do
		local Answering = Attribute == "BowEquipped" and Other ~= nil and Other == Asker
		if Character:GetAttribute(Attribute) and not Answering then
			return false
		end
	end

	return true
end

-- Village NPCs, and anyone (players and fighters too) lying beaten on the ground.
local function IsTalkable(Other: Model): boolean
	if Other == Player.Character or Other:GetAttribute("Died") or Other.PrimaryPart == nil then
		return false
	end

	if Other:GetAttribute("Downed") then
		return Other:GetAttribute("WanderingNpc") == true or Other:GetAttribute("IsAI") == true
			or Players:GetPlayerFromCharacter(Other) ~= nil
	end
	return (Other:GetAttribute("WanderingNpc") == true or Other:GetAttribute("RoadTalk") == true)
		and not Other:GetAttribute("InCombat")
end

-- Who is closest to where the camera looks, among those in reach in front of the player.
-- The NPC in front of the camera that is closest to its center. Preferred (someone calling the
-- player over) wins over anyone else in front and is found a little farther away, but only when the
-- player looks its way: aiming at nobody targets nobody.
local function FindTarget(Character: Model, Preferred: Model?): Model?
	local Root = Character.PrimaryPart
	local Camera = workspace.CurrentCamera
	local Entities = workspace:FindFirstChild("Entity")
	if not Root or not Camera or not Entities then
		return nil
	end

	local Look = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
	if Look.Magnitude < 0.01 then
		return nil
	end
	Look = Look.Unit

	local Best: Model? = nil
	local BestScore = -math.huge
	for _, Npc in Entities:GetChildren() do
		if not Npc:IsA("Model") or not IsTalkable(Npc) or not CanTalk(Character, Npc) then
			continue
		end

		local Offset = Npc:GetPivot().Position - Root.Position
		local Flat = Vector3.new(Offset.X, 0, Offset.Z)
		local Distance = Flat.Magnitude
		local Range = if Npc == Preferred then TALK_RANGE * 1.5 else TALK_RANGE
		if Distance > Range or Distance < 0.1 then
			continue
		end

		local Dot = Look:Dot(Flat.Unit)
		local Score = Dot - Distance / TALK_RANGE * 0.5 + (if Npc == Preferred then 1 else 0)
		if Dot >= FRONT_DOT and Score > BestScore then
			Best, BestScore = Npc, Score
		end
	end

	return Best
end

local TalkByTap: () -> ()

local function SetTarget(Npc: Model?)
	if Target ~= Npc then
		Target = Npc
		PromptController:SetTapPrompt(Npc and Npc.PrimaryPart, Talk.Label, TalkByTap)
		ControlHintsController:Refresh()
	end
end

local function IsGamepadInput(InputType: Enum.UserInputType): boolean
	return string.find(InputType.Name, "Gamepad") ~= nil
end

-- Whether the talk input is pressed once (true) or held down (false) on that kind of device.
local function IsToggleMode(Gamepad: boolean): boolean
	return SettingsConfig.Read(Player, if Gamepad then "TalkModeGamepad" else "TalkModeKeyboard") == "Toggle"
end

local function IsTogglingNow(): boolean
	return IsToggleMode(IsGamepadInput(UserInputService:GetLastInputType()))
end

-- Name and trade once introduced; "???" before.
local function SetHeader(Name: string, Title: string)
	Header = { Name = Name, Title = Title }
end

-- Draws the talk in its box. What was offered stays, dimmed, while the NPC answers.
local function ShowTalk()
	if not Header or Reading then
		return
	end

	local Chat = if Current and Current.Npc == Focused then Current else nil
	local Options: { ControlBindings.Binding } = {}
	for Index, Option in if Chat then Chat.Options else {} do
		local Slot = SLOTS[Index]
		if Slot then
			table.insert(Options, { Label = Option.Label, Keyboard = { Slot.Keyboard }, Gamepad = { Slot.Gamepad } })
		end
	end

	NpcTalkController:Show({
		Name = Header.Name,
		Title = Header.Title,
		Options = Options,
		Leave = if Toggled then Talk else nil,
		Busy = Chat ~= nil and Chat.Busy,
		Picked = if Chat then Chat.Picked else nil,
	})
end

-- The talk hint says "(hold)" only where the input is held.
local function RefreshHoldLabels()
	local Hold = not IsTogglingNow()
	if Talk.Hold ~= Hold then
		Talk.Hold = Hold
		ControlHintsController:Refresh()
	end
end

-- Keeps the character turned toward the NPC while focusing on it.
local UpdateMouseSwitch: (DeltaTime: number) -> ()

local function TurnToward(DeltaTime: number)
	UpdateMouseSwitch(DeltaTime)
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local NpcRoot = Focused and Focused.PrimaryPart
	if not Root or not NpcRoot then
		return
	end

	local Offset = NpcRoot.Position - Root.Position
	local Flat = Vector3.new(Offset.X, 0, Offset.Z)
	if Flat.Magnitude < 0.1 then
		return
	end

	local Goal = CFrame.lookAt(Root.Position, Root.Position + Flat)
	Root.CFrame = Root.CFrame:Lerp(Goal, math.min(1, DeltaTime * TURN_SPEED))
end

-- Opens the letter the NPC handed over. Nobody holds a key down to read, so the talk stays on by itself.
local function ReadLetter(Letter: LetterInfo)
	Reading = true
	if LetterController:Read(Letter) then
		Toggled = true
		NpcTalkController:Hide()
	else
		Reading = false
	end
end

-- The letter is put down, and the NPC wants to know what it said.
local function OnLetterClosed()
	if not Reading then
		return
	end

	Reading = false
	if Focused then
		ShowTalk()
		NpcSocialService:PutDownLetter()
	end
end

-- The reply is kept even if the player lets go before it comes, for when they hold again.
local function ChooseOption(Index: number)
	local Chat = Current
	local Option = Chat and Chat.Options[Index]
	if not Chat or not Option or Chat.Busy or Reading or Focused ~= Chat.Npc then
		return
	end

	Chat.Busy = true
	Chat.Picked = Index
	ShowTalk()
	task.spawn(function()
		local Result: ChoiceResult? = NpcSocialService:Choose(Chat.Npc, Option.Id)
		if Current ~= Chat then
			return
		end

		Chat.Busy = false
		Chat.Picked = nil
		Chat.Options = if Result then Result.Options else {}
		if Result and Focused == Chat.Npc then
			SetHeader(Result.Name, Result.Title)
		end
		if Focused == Chat.Npc then
			if Result and Result.Letter then
				ReadLetter(Result.Letter)
			end
			ShowTalk()
		end
	end)
end

local function OnOption(_: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	-- The button that puts a letter down is also one of the options'.
	if not Focused or (Reading and Input.KeyCode == Enum.KeyCode.ButtonB) then
		return Enum.ContextActionResult.Pass
	end

	if State == Enum.UserInputState.Begin then
		for Index, Slot in SLOTS do
			if Input.KeyCode == Slot.Keyboard or Input.KeyCode == Slot.Gamepad then
				ChooseOption(Index)
				break
			end
		end
	end

	return Enum.ContextActionResult.Sink
end

local function StopFocus(Mode: StopMode)
	FocusRevision += 1
	local Was = Focused
	Focused = nil
	Header = nil
	-- A talk that ends on its own also lets go of a toggled focus.
	if Toggled and Mode ~= "Pause" then
		Holding = false
		Toggled = false
	end
	if Was then
		FocusChanged:Fire(nil)
	end
	if Reading then
		LetterController:Close()
	end

	ContextActionService:UnbindAction(OPTION_ACTION)
	NpcTalkController:Hide()
	ControlHintsController:Clear(HINT_ID)
	CameraController:SetLookTarget(nil)
	if TurnConnection then
		TurnConnection:Disconnect()
		TurnConnection = nil
	end
	if Highlight then
		Highlight:Destroy()
		Highlight = nil
	end

	local Character = Player.Character
	if Character then
		SetAutoRotate(Character, true)
	end
	if Mode ~= "Pause" then
		Current = nil
	end
	if Was and Mode ~= "Silent" then
		task.spawn(function()
			if Mode == "Pause" then
				NpcSocialService:Pause()
			else
				NpcSocialService:Unfocus()
			end
		end)
	end
	ControlHintsController:Refresh()
end

local function BindOptions()
	local Keys: { Enum.KeyCode } = {}
	for _, Slot in SLOTS do
		table.insert(Keys, Slot.Keyboard)
		table.insert(Keys, Slot.Gamepad)
	end
	ContextActionService:BindActionAtPriority(OPTION_ACTION, OnOption, false, FOCUS_PRIORITY, table.unpack(Keys))
end

local function StartFocus(Npc: Model, Info: FocusInfo)
	local Character = Player.Character
	if not Character or Focused == Npc then
		return
	end
	-- Never two outlines or turn loops at once: whatever was focused lets go first.
	if Focused then
		StopFocus("Pause")
	end

	Focused = Npc
	SetTarget(nil)
	Pinned = nil
	MouseSwipe = 0
	if Current and Current.Npc == Npc then
		-- Picking a paused talk back up: a reply still on its way brings the next options itself.
		if not Current.Busy then
			Current.Options = Info.Options
		end
	else
		Current = { Npc = Npc, Options = Info.Options, Busy = Info.Busy }
	end
	SetHeader(Info.Name, Info.Title)
	if Npc == Summoner then
		Summoner = nil
		ControlHintsController:Highlight(nil)
	end

	SetAutoRotate(Character, false)
	TurnConnection = RunService.RenderStepped:Connect(TurnToward)
	-- The camera slowly comes around to the NPC.
	CameraController:SetLookTarget(Npc)

	local Outline = Instance.new("Highlight")
	Outline.FillTransparency = 1
	Outline.OutlineColor = HIGHLIGHT_COLOR
	Outline.OutlineTransparency = 0.3
	Outline.DepthMode = Enum.HighlightDepthMode.Occluded
	Outline.Adornee = Npc
	Outline.Parent = Npc
	Highlight = Outline

	BindOptions()
	ShowTalk()
	-- Nothing to hint at while talking: the box says it all.
	ControlHintsController:Set(HINT_ID, {}, { Priority = HINT_PRIORITY })
	FocusChanged:Fire(Npc)
end

local function TryFocus()
	local Npc = Target
	if not Npc or Focused or Requesting then
		return
	end

	Requesting = true
	local Revision = FocusRevision
	task.spawn(function()
		local Info = NpcSocialService:Focus(Npc)
		Requesting = false
		if not Info or not Holding or Revision ~= FocusRevision or Target ~= Npc then
			-- A toggled press that found nobody to talk to is spent.
			if Toggled and Revision == FocusRevision then
				Holding = false
				Toggled = false
			end
			if Info then
				if not Current or Current.Npc ~= Npc then
					Current = { Npc = Npc, Options = Info.Options, Busy = Info.Busy }
				end
				NpcSocialService:Pause()
			end
			return
		end

		StartFocus(Npc, Info)
	end)
end

-- A tap keeps the talk on by itself, like a press in toggle mode.
function TalkByTap()
	local Character = Player.Character
	if not Target or not Character or Focused or Requesting or not CanTalk(Character, Target) then
		return
	end

	Holding = true
	Toggled = true
	TryFocus()
end

local function GetSensitivity(Key: string): number
	local Value = SettingsConfig.Read(Player, Key)
	return if typeof(Value) == "number" then Value else 5
end

-- Someone else to talk to on the given side of the one focused (1 = right, -1 = left), closest in angle.
local function FindTalkerToward(Direction: number): Model?
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	local Camera = workspace.CurrentCamera
	local Entities = workspace:FindFirstChild("Entity")
	if not Focused or not Character or not Root or not Camera or not Entities then
		return nil
	end

	local CameraCFrame = Camera.CFrame
	local Facing = CameraCFrame:VectorToObjectSpace(Focused:GetPivot().Position - CameraCFrame.Position)
	local CurrentAngle = math.atan2(Facing.X, -Facing.Z)
	local Best: Model? = nil
	local BestAngle = math.huge
	for _, Npc in Entities:GetChildren() do
		if Npc == Focused or not Npc:IsA("Model") or not IsTalkable(Npc) or not CanTalk(Character, Npc) then
			continue
		end

		local Offset = Npc:GetPivot().Position - Root.Position
		if Vector3.new(Offset.X, 0, Offset.Z).Magnitude > GROUP_RANGE then
			continue
		end

		local Relative = CameraCFrame:VectorToObjectSpace(Npc:GetPivot().Position - CameraCFrame.Position)
		local Angle = math.atan2(Relative.X, -Relative.Z) - CurrentAngle
		Angle = math.atan2(math.sin(Angle), math.cos(Angle))
		if Angle * Direction > 0 and math.abs(Angle) < BestAngle then
			Best, BestAngle = Npc, math.abs(Angle)
		end
	end

	return Best
end

-- The focus moves to the next one on that side; the talk with the one before is kept for a while.
local function SwitchTalker(Direction: number)
	if not Focused or not Holding or Reading or os.clock() - LastSwitch < SWITCH_COOLDOWN then
		return
	end

	local Next = FindTalkerToward(Direction)
	if not Next then
		return
	end

	LastSwitch = os.clock()
	StopFocus("Pause")
	Pinned = Next
	PinnedUntil = os.clock() + SWITCH_PIN_SECONDS
	SetTarget(Next)
	TryFocus()
end

local function IsSwitchBlocked(): boolean
	return CameraController:IsMouseUnlocked()
		or Player:GetAttribute("ActionWheelOpen") == true
		or Player:GetAttribute("ConsoleHotbarOpen") == true
end

-- Mouse movement adds up and fades quickly, so only a flick switches, not a slow look around.
function UpdateMouseSwitch(DeltaTime: number)
	if not Focused or IsSwitchBlocked() then
		MouseSwipe = 0
		return
	end

	MouseSwipe = MouseSwipe * math.exp(-MOUSE_SWIPE_DECAY * DeltaTime) + UserInputService:GetMouseDelta().X
	if math.abs(MouseSwipe) >= 96 - GetSensitivity("LockSwitchMouse") * 8 then
		local Direction = math.sign(MouseSwipe)
		MouseSwipe = 0
		SwitchTalker(Direction)
	end
end

-- One push switches once; the stick must come back near the center before the next switch.
local function UpdateStickSwitch(X: number)
	if math.abs(X) < STICK_REARM then
		StickArmed = true
		return
	end

	if StickArmed and Focused and not IsSwitchBlocked() and math.abs(X) >= 0.96 - GetSensitivity("LockSwitchGamepad") * 0.06 then
		StickArmed = false
		SwitchTalker(math.sign(X))
	end
end

-- Another use of the same key wins: a shown proximity prompt bound to it.
local function IsKeyTaken(Input: InputObject): boolean
	for Prompt in ShownPrompts do
		if Prompt.KeyboardKeyCode == Input.KeyCode or Prompt.GamepadKeyCode == Input.KeyCode then
			return true
		end
	end

	return false
end

local function IsTalkInput(Input: InputObject): boolean
	local Device = if string.find(Input.UserInputType.Name, "Gamepad") then "Gamepad" else "Keyboard"
	return KeybindController:Matches(Input, "Block", Device)
end

-- The talk pauses, or the request to start it is dropped.
local function LetGo()
	Holding = false
	Toggled = false
	if Focused then
		StopFocus("Pause")
	else
		FocusRevision += 1
	end
end

local function OnFocusInput(_: string, State: Enum.UserInputState, Input: InputObject): Enum.ContextActionResult
	if not IsTalkInput(Input) then
		return Enum.ContextActionResult.Pass
	end

	if State == Enum.UserInputState.Begin then
		-- In toggle mode, the second press lets go; in hold mode, a talk a letter kept on is held again.
		if Toggled and Holding then
			PressTaken = true
			if Reading then
				return Enum.ContextActionResult.Sink
			elseif IsToggleMode(IsGamepadInput(Input.UserInputType)) then
				LetGo()
			else
				Toggled = false
				ShowTalk()
			end
			return Enum.ContextActionResult.Sink
		end

		local Character = Player.Character
		if not Target or not Character or not CanTalk(Character, Target) or IsKeyTaken(Input) then
			return Enum.ContextActionResult.Pass
		end

		Holding = true
		Toggled = IsToggleMode(IsGamepadInput(Input.UserInputType))
		PressTaken = true
		TryFocus()
		return Enum.ContextActionResult.Sink
	end

	if not PressTaken then
		return Enum.ContextActionResult.Pass
	end

	PressTaken = false
	if Holding and not Toggled then
		LetGo()
	end
	return Enum.ContextActionResult.Sink
end

-- The block input can be rebound; the focus action listens to whatever it is bound to.
local function BindFocus()
	local Inputs: { Enum.KeyCode | Enum.UserInputType } = {}
	for _, Device in { "Keyboard", "Gamepad" } do
		local Bound = KeybindController:Get("Block", Device)
		if Bound and typeof(Bound) == "EnumItem" then
			table.insert(Inputs, Bound :: any)
		end
	end

	ContextActionService:UnbindAction(FOCUS_ACTION)
	ContextActionService:BindActionAtPriority(FOCUS_ACTION, OnFocusInput, false, FOCUS_PRIORITY, table.unpack(Inputs))
end

local function Scan()
	local Character = Player.Character
	if Focused then
		local NpcRoot = Focused.PrimaryPart
		local Root = Character and Character.PrimaryPart
		local TooFar = not NpcRoot or not Root or (NpcRoot.Position - Root.Position).Magnitude > TALK_RANGE * 1.5
		if not Character or not CanTalk(Character, Focused) or not IsTalkable(Focused) or TooFar then
			StopFocus("End")
		end
	end

	local Summoned = Summoner
	if Summoned and (os.clock() > SummonedUntil or not IsTalkable(Summoned)) then
		Summoner = nil
		Summoned = nil
		ControlHintsController:Highlight(nil)
	end

	-- A guard asking for the player's side is the one to talk to when they look its way.
	local Found: Model? = nil
	if Pinned and (os.clock() > PinnedUntil or not Holding or not IsTalkable(Pinned)) then
		Pinned = nil
	end
	if Character and not Focused then
		Found = Pinned or FindTarget(Character, Summoned)
	end
	SetTarget(Found)
	-- Still holding when someone calls: the focus goes straight to them.
	-- So does one switched to whose request had to wait for another to come back.
	if Found and (Found == Summoned or Found == Pinned) and Holding and not Focused then
		TryFocus()
	end
	task.delay(SCAN_SECONDS, Scan)
end

-- The NPC the player is talking to right now, if any.
function SocialController:GetFocused(): Model?
	return Focused
end

function SocialController.KnitInit()
	CameraController = Knit.GetController("CameraController")
	ControlHintsController = Knit.GetController("ControlHintsController")
	KeybindController = Knit.GetController("KeybindController")
	LetterController = Knit.GetController("LetterController")
	NpcSocialService = Knit.GetService("NpcSocialService")
	NpcTalkController = Knit.GetController("NpcTalkController")
	PromptController = Knit.GetController("PromptController")
end

function SocialController.KnitStart()
	UserInputService.InputChanged:Connect(function(Input: InputObject)
		if Input.KeyCode == Enum.KeyCode.Thumbstick2 then
			UpdateStickSwitch(Input.Position.X)
		end
	end)
	ControlHintsController:SetCondition(Talk, function(): boolean
		return Target ~= nil and Focused == nil
	end)

	NpcTalkController.Chosen:Connect(ChooseOption)
	NpcTalkController.Left:Connect(LetGo)
	LetterController.Closed:Connect(OnLetterClosed)
	BindFocus()
	KeybindController.Changed:Connect(BindFocus)
	RefreshHoldLabels()
	UserInputService.LastInputTypeChanged:Connect(RefreshHoldLabels)
	Player:GetAttributeChangedSignal("TalkModeKeyboard"):Connect(RefreshHoldLabels)
	Player:GetAttributeChangedSignal("TalkModeGamepad"):Connect(RefreshHoldLabels)

	ProximityPromptService.PromptShown:Connect(function(Prompt: ProximityPrompt)
		ShownPrompts[Prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(Prompt: ProximityPrompt)
		ShownPrompts[Prompt] = nil
	end)

	NpcSocialService.Summoned:Connect(function(Npc: Model?)
		if not Npc then
			return
		end
		Asker = Npc

		-- Already talking to them: the talk moves on to what they want now.
		if Focused == Npc and Current and not Current.Busy then
			task.spawn(function()
				local Info = NpcSocialService:Focus(Npc)
				if Info and Focused == Npc and Current then
					Current.Options = Info.Options
					SetHeader(Info.Name, Info.Title)
					ShowTalk()
				end
			end)
			return
		end

		Summoner = Npc
		SummonedUntil = os.clock() + SUMMON_SECONDS
		ControlHintsController:Highlight(Talk)
	end)
	NpcSocialService.Ended:Connect(function(Npc: Model?)
		if Focused and Focused == Npc then
			StopFocus("Silent")
		elseif Current and Current.Npc == Npc then
			Current = nil
		end
	end)
	Player.CharacterAdded:Connect(function()
		Holding = false
		Toggled = false
		StopFocus("Silent")
	end)

	task.delay(SCAN_SECONDS, Scan)
end

return SocialController
