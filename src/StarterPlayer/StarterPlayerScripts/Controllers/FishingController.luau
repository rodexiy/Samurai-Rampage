local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local FishingConfig = require(ReplicatedStorage.Shared.FishingConfig)
local FishingMinigame = require(ReplicatedStorage.Shared.FishingMinigame)

-- The local player's fishing rod. The fishing action drives the whole sequence:
--   hold and release to cast, press while waiting to reel in, press on a bite to hook the fish,
--   then hold to raise the green bar during the minigame.
-- FishingService decides where the bobber lands, when fish bite and which fish it is; this
-- controller runs the minigame, the animations and asks FishingUIController to draw the UI.
local FishingController = Knit.CreateController({ Name = "FishingController" })

type Binding = ControlBindings.Binding
type Phase = "None" | "Ready" | "Charging" | "Casting" | "Waiting" | "Bite" | "Pulling" | "Reeling" | "Result"

type Tracks = {
	Cast: AnimationTrack,
	IdleFishing: AnimationTrack,
	Reel: AnimationTrack,
	Struggle: AnimationTrack,
}

local RENDER_STEP = "FishingMinigame"
local CHARGE_STEP = "FishingCharge"
local INPUT_PRIORITY = 2000
local MOBILE_ACTION = "FishingCast"
local MOBILE_POSITION = UDim2.fromScale(0.775, 0.4)
-- Control hints shown while fishing, over the base hints that show the rod's Cast binding.
local HINT_CONTEXT = "Fishing"
local HINT_PRIORITY = 2
-- Point of the cast animation where the rod is drawn back, held while charging.
local CAST_WINDUP_TIME = 0.22
local RESULT_HOLD = 1.2
local FAIL_HINT_TIME = 1.6
local REEL_SPEED_HOLDING = 1.4
local REEL_SPEED_IDLE = 0.6
local FADE = 0.15
local FAIL_HINTS = {
	NoWater = "Cast into water.",
	Busy = "You can't fish right now.",
}

local Player = Players.LocalPlayer
local FishingService
local FishingUIController
local ControlHintsController
local AnimationController
local AudioController
local DeviceController

local UseAction: InputAction
local Context: InputContext
local MobileInput: (Enum.UserInputState) -> ()
local MobileHolding = false

local Phase: Phase = "None"
local Character: Model? = nil
local Rod: Tool? = nil
local Tracks: Tracks? = nil
local ChargeStartedAt = 0
local Minigame: FishingMinigame.State? = nil
local ReelToken: number? = nil
local ReelInputs: { number } = {}
local FirstHolding: boolean? = nil
local LastHolding: boolean? = nil
local ReelSound: AudioPlayer? = nil
local Busy = false
-- Bumped whenever fishing resets, so late replies from the server are ignored.
local Generation = 0
local Highlighting = false
local Fishing = ControlBindings.Fishing

-- Shows these bindings in the control hints, or the base hints when nil. Highlight pulses one.
local function SetControls(Entries: { Binding }?, Highlight: Binding?)
	if Entries then
		ControlHintsController:Set(HINT_CONTEXT, Entries, { Priority = HINT_PRIORITY })
	else
		ControlHintsController:Clear(HINT_CONTEXT)
	end

	if Highlight or Highlighting then
		Highlighting = Highlight ~= nil
		ControlHintsController:Highlight(Highlight)
	end
end

local function PlaySound(Name: FishingConfig.SoundName, Looping: boolean?): AudioPlayer
	return AudioController:Play2D(FishingConfig.Sounds[Name], { Looping = Looping })
end

local function StopReelSound()
	local Sound = ReelSound
	if not Sound then
		return
	end

	ReelSound = nil
	Sound:Stop()
	if Sound.Parent then
		Sound.Parent:Destroy()
	end
end

local function GetPower(): number
	local Cycle = ((os.clock() - ChargeStartedAt) / FishingConfig.Cast.ChargeTime) % 2

	return if Cycle <= 1 then Cycle else 2 - Cycle
end

local function StopTrack(Track: AnimationTrack?)
	if Track and Track.IsPlaying then
		Track:Stop(FADE)
	end
end

local function StopFishingTracks()
	if not Tracks then
		return
	end

	StopTrack(Tracks.Cast)
	StopTrack(Tracks.IdleFishing)
	StopTrack(Tracks.Reel)
	StopTrack(Tracks.Struggle)
end

local function LoadTracks(Tool: Tool): Tracks?
	local Animator = Character and AnimationController:GetAnimator(Character) :: Animator?
	local Folder = Tool:FindFirstChild("Animations")
	if not Animator or not Folder then
		return nil
	end

	local function Load(Name: string, Looped: boolean): AnimationTrack
		local Track = Animator:LoadAnimation(Folder:FindFirstChild(Name) :: Animation)
		Track.Priority = Enum.AnimationPriority.Action2
		Track.Looped = Looped
		return Track
	end

	return {
		Cast = Load("Cast", false),
		IdleFishing = Load("IdleFishing", true),
		Reel = Load("Reel", true),
		Struggle = Load("Struggle", true),
	}
end

local function ShowReady()
	SetControls(nil)
	FishingUIController:SetHint(nil)
	DeviceController:BindAction(MOBILE_ACTION, MobileInput, "Cast", MOBILE_POSITION)
	DeviceController:SetActionLabel(MOBILE_ACTION, "Cast")
end

local function StopMinigame()
	RunService:UnbindFromRenderStep(RENDER_STEP)
	StopReelSound()
	Minigame = nil
	ReelToken = nil
	ReelInputs = {}
	FirstHolding = nil
	LastHolding = nil
	FishingUIController:CloseMinigame()
end

-- Back to holding the rod with nothing cast.
local function ResetToReady()
	Generation += 1
	Busy = false
	RunService:UnbindFromRenderStep(CHARGE_STEP)
	StopMinigame()
	StopFishingTracks()
	FishingUIController:SetPower(nil)
	FishingUIController:SetAlert(false)

	if Rod then
		Phase = "Ready"
		ShowReady()
	else
		Phase = "None"
		SetControls(nil)
		FishingUIController:HideAll()
	end
end

local function ShowWaiting()
	Phase = "Waiting"
	FishingUIController:SetAlert(false)
	SetControls({ Fishing.ReelIn })
	FishingUIController:SetHint("Waiting for a bite...")
	DeviceController:SetActionLabel(MOBILE_ACTION, "Reel in")
	if Tracks then
		StopTrack(Tracks.Struggle)
		if not Tracks.Cast.IsPlaying then
			Tracks.IdleFishing:Play(FADE)
		end
	end
end

local function ShowBite()
	Phase = "Bite"
	FishingUIController:SetAlert(true)
	PlaySound("ShakePop")
	SetControls({ Fishing.Hook }, Fishing.Hook)
	FishingUIController:SetHint(nil)
	DeviceController:SetActionLabel(MOBILE_ACTION, "Hook")
	if Tracks then
		Tracks.Struggle:Play(FADE)
	end
end

local function SubmitReel()
	RunService:UnbindFromRenderStep(RENDER_STEP)
	StopReelSound()
	Phase = "Result"

	SetControls({})
	FishingUIController:SetHint(nil)
	DeviceController:UnbindAction(MOBILE_ACTION)
	if Tracks then
		StopTrack(Tracks.Reel)
		StopTrack(Tracks.Struggle)
	end

	FishingService.SubmitReel:Fire(ReelToken, FirstHolding, ReelInputs)
end

local function ShowCatchResult(Token: number, Outcome: FishingMinigame.CatchOutcome, Name: string?)
	if Phase ~= "Result" or Token ~= ReelToken then
		return
	end
	local Current = Generation
	FishingUIController:CloseMinigame()
	FishingUIController:ShowResult(Outcome, Name)
	PlaySound(if Outcome == "Caught" then "Catch" else "Bad")

	task.delay(RESULT_HOLD, function()
		if Current == Generation then
			ResetToReady()
		end
	end)
end

local function RecordReelInput(Frames: number, Holding: boolean)
	if Frames == 0 then
		return
	end

	if LastHolding == Holding then
		ReelInputs[#ReelInputs] += Frames
	else
		if LastHolding == nil then
			FirstHolding = Holding
		end
		table.insert(ReelInputs, Frames)
		LastHolding = Holding
	end
end

local function StepMinigame(DeltaTime: number)
	local State = Minigame
	if not State then
		return
	end

	local Holding = MobileHolding or UseAction:GetState() == true
	local PreviousFrames = State.Frames
	FishingMinigame.Step(State, DeltaTime, Holding)
	RecordReelInput(State.Frames - PreviousFrames, Holding)
	FishingUIController:UpdateMinigame(State)
	if ReelSound then
		ReelSound.Volume = if Holding then 1 else 0
	end

	if Tracks then
		Tracks.Reel:AdjustSpeed(if Holding then REEL_SPEED_HOLDING else REEL_SPEED_IDLE)
		Tracks.Struggle:AdjustWeight(if State.InBar then 0.05 else 1, FADE)
	end

	if State.Result then
		SubmitReel()
	end
end

local function StartMinigame(Name: string, Token: number, Seed: number)
	local Fish = FishingConfig.GetFish(Name)
	if not Fish then
		ResetToReady()
		return
	end

	Phase = "Reeling"
	ReelToken = Token
	local State = FishingMinigame.new(Fish, Seed)
	Minigame = State
	ReelSound = PlaySound("Reel", true)
	ReelSound.Volume = 0
	FishingUIController:SetAlert(false)
	FishingUIController:UpdateMinigame(State)
	FishingUIController:OpenMinigame()
	SetControls({ Fishing.RaiseBar })
	FishingUIController:SetHint(nil)
	DeviceController:SetActionLabel(MOBILE_ACTION, "Reel")
	if Tracks then
		StopTrack(Tracks.IdleFishing)
		Tracks.Reel:Play(FADE)
		Tracks.Struggle:Play(FADE)
	end

	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Last.Value, StepMinigame)
end

local function ShowCastFailure(Reason: string?)
	ResetToReady()
	local Hint = Reason and FAIL_HINTS[Reason]
	if not Hint then
		return
	end

	local Current = Generation
	FishingUIController:SetHint(Hint)
	task.delay(FAIL_HINT_TIME, function()
		if Current == Generation and Phase == "Ready" then
			ShowReady()
		end
	end)
end

local function StartCharging()
	Phase = "Charging"
	ChargeStartedAt = os.clock()
	FishingUIController:SetPower(0)
	RunService:BindToRenderStep(CHARGE_STEP, Enum.RenderPriority.Last.Value, function()
		FishingUIController:SetPower(GetPower())
	end)
	SetControls({ Fishing.Release })
	FishingUIController:SetHint(nil)
	if Tracks then
		Tracks.Cast:Play(FADE)
		Tracks.Cast.TimePosition = CAST_WINDUP_TIME
		Tracks.Cast:AdjustSpeed(0)
	end
end

local function Cast()
	local Power = GetPower()
	RunService:UnbindFromRenderStep(CHARGE_STEP)
	Phase = "Casting"
	Busy = true
	local Current = Generation
	FishingUIController:SetPower(nil)
	SetControls({})
	PlaySound("Cast")
	if Tracks then
		Tracks.Cast:AdjustSpeed(1)
	end

	local Success, Reason = FishingService:Cast(Power)
	if Current ~= Generation then
		return
	end
	Busy = false
	if not Success then
		ShowCastFailure(Reason)
		return
	end

	if Tracks then
		local Throw = Tracks.Cast
		local IdleFishing = Tracks.IdleFishing
		IdleFishing:Play(FADE)
		IdleFishing:AdjustWeight(0.01)
		-- Blend into the waiting pose as the throw finishes.
		task.delay(math.max(0, Throw.Length - Throw.TimePosition - FADE), function()
			if Current == Generation and IdleFishing.IsPlaying then
				IdleFishing:AdjustWeight(1, FADE)
			end
		end)
	end
	if Phase == "Casting" then
		ShowWaiting()
	end
end

local function PlayPullAnimation()
	local CurrentTracks = Tracks
	if not CurrentTracks or CurrentTracks.Cast.Length <= 0 then
		return
	end

	StopTrack(CurrentTracks.IdleFishing)
	StopTrack(CurrentTracks.Struggle)

	local Throw = CurrentTracks.Cast
	Throw:Play(FADE, 1, 0)
	Throw.TimePosition = Throw.Length
	Throw:AdjustSpeed(-1)
	Throw.Stopped:Wait()
end

local function Reel()
	Phase = "Pulling"
	Busy = true
	local Current = Generation

	local Result, Hook = FishingService:Reel()
	if Current ~= Generation then
		return
	end
	if Result == "Hooked" or Result == "ReeledIn" then
		SetControls({})
		FishingUIController:SetHint(nil)
		FishingUIController:SetAlert(false)
		PlayPullAnimation()
	end
	if Current ~= Generation then
		return
	end

	Busy = false
	if Result == "Hooked" and Hook and Character and Character:GetAttribute("FishingPhase") then
		StartMinigame(Hook.Name, Hook.Token, Hook.Seed)
	else
		ResetToReady()
	end
end

local function OnPressed()
	if Busy then
		return
	end

	if Phase == "Ready" then
		StartCharging()
	elseif Phase == "Waiting" or Phase == "Bite" then
		task.spawn(Reel)
	end
end

local function OnReleased()
	if Phase == "Charging" and not Busy then
		task.spawn(Cast)
	end
end

MobileInput = function(State: Enum.UserInputState)
	if State == Enum.UserInputState.Begin then
		MobileHolding = true
		if UseAction:GetState() ~= true then
			OnPressed()
		end
	elseif MobileHolding then
		MobileHolding = false
		if UseAction:GetState() == true then
			return
		end

		if State == Enum.UserInputState.Cancel or Player:GetAttribute("EditingMobileControls")
			or not DeviceController:IsMobile() or not Rod or Rod.Parent ~= Character or Character ~= Player.Character then
			if Phase == "Charging" then
				ResetToReady()
			end
			return
		end

		OnReleased()
	end
end

-- Follows the server's view of the session: bites, missed bites and sessions it ended.
local function OnServerPhase()
	local ServerPhase = Character and Character:GetAttribute("FishingPhase")
	if ServerPhase == "Bite" and Phase == "Waiting" then
		ShowBite()
	elseif ServerPhase == "Waiting" and Phase == "Bite" then
		ShowWaiting()
	elseif ServerPhase == nil and (Phase == "Waiting" or Phase == "Bite" or Phase == "Reeling") then
		ResetToReady()
	end
end

local function OnEquipped(Tool: Tool)
	Rod = Tool
	Tracks = LoadTracks(Tool)
	Context.Enabled = true
	ResetToReady()
end

local function OnUnequipped()
	local WasFishing = Phase ~= "Ready" and Phase ~= "None"
	Rod = nil
	ResetToReady()
	Tracks = nil
	Context.Enabled = false
	DeviceController:UnbindAction(MOBILE_ACTION)
	if WasFishing then
		FishingService:Stop()
	end
end

local function BindCharacter(NewCharacter: Model)
	if Rod then
		OnUnequipped()
	end
	Character = NewCharacter

	NewCharacter.ChildAdded:Connect(function(Child: Instance)
		if Child:IsA("Tool") and Child.Name == FishingConfig.ToolName then
			OnEquipped(Child)
		end
	end)
	NewCharacter.ChildRemoved:Connect(function(Child: Instance)
		if Child == Rod then
			OnUnequipped()
		end
	end)
	NewCharacter:GetAttributeChangedSignal("FishingPhase"):Connect(OnServerPhase)

	local Equipped = NewCharacter:FindFirstChildWhichIsA("Tool")
	if Equipped and Equipped.Name == FishingConfig.ToolName then
		OnEquipped(Equipped)
	end
end

local function CreateInput()
	Context = Instance.new("InputContext")
	Context.Name = "FishingContext"
	Context.Priority = INPUT_PRIORITY
	Context.Sink = true
	Context.Enabled = false

	UseAction = Instance.new("InputAction")
	UseAction.Name = "Use"
	UseAction.Type = Enum.InputActionType.Bool
	UseAction.Parent = Context

	local Mouse = Instance.new("InputBinding")
	Mouse.Name = "KeyboardBinding"
	Mouse.KeyCode = Enum.KeyCode.MouseLeftButton
	Mouse.Parent = UseAction

	local Gamepad = Instance.new("InputBinding")
	Gamepad.Name = "GamepadBinding"
	Gamepad.KeyCode = Enum.KeyCode.ButtonR2
	Gamepad.Parent = UseAction

	UseAction.Pressed:Connect(function()
		if not MobileHolding then
			OnPressed()
		end
	end)
	UseAction.Released:Connect(function()
		if not MobileHolding then
			OnReleased()
		end
	end)
	Context.Parent = Player:WaitForChild("PlayerScripts")
end

function FishingController.KnitInit()
	FishingService = Knit.GetService("FishingService")
	FishingUIController = Knit.GetController("FishingUIController")
	ControlHintsController = Knit.GetController("ControlHintsController")
	AnimationController = Knit.GetController("AnimationController")
	AudioController = Knit.GetController("AudioController")
	DeviceController = Knit.GetController("DeviceController")
end

function FishingController.KnitStart()
	-- StarterGui is copied when the first character spawns.
	FishingUIController:BindUI()
	CreateInput()
	DeviceController:RegisterAction(MOBILE_ACTION, "Cast", MOBILE_POSITION)
	FishingService.CatchResult:Connect(ShowCatchResult)

	Player.CharacterAdded:Connect(BindCharacter)
	Player.CharacterRemoving:Connect(function(OldCharacter: Model)
		if Character == OldCharacter then
			Character = nil
			if Rod then
				OnUnequipped()
			end
		end
	end)
	if Player.Character then
		BindCharacter(Player.Character)
	end
end

return FishingController
