local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local IntroCutsceneConfig = require(ReplicatedStorage.Shared.IntroCutsceneConfig)
local ControlBindings = require(ReplicatedStorage.Shared.ControlBindings)
local Config = IntroCutsceneConfig.CombatTutorial
local IntroCombatTutorialController = Knit.CreateController({ Name = "IntroCombatTutorialController" })

type Scene = {
	Token: string,
	Attempt: number,
	Step: number,
	Stage: string,
	Character: Model,
	Boss: Model,
	Ship: Model,
	Attack: AnimationTrack?,
	OwnsAttack: boolean,
	Animation: Animation?,
}

type Instruction = { Binding: ControlBindings.Binding, Text: string, Touch: string, Action: string }

local Player = Players.LocalPlayer
local Combat = ControlBindings.Combat
-- Keyboard and gamepad read the bind from the highlighted callout; touch keeps naming its buttons.
local INSTRUCTIONS: { Instruction } = {
	{ Binding = Combat.Parry, Text = "Parry the attack.", Touch = "Tap Block to parry.", Action = "Block" },
	{ Binding = Combat.Attack, Text = "Attack.", Touch = "Tap Attack.", Action = "Attack" },
	{ Binding = Combat.Dodge, Text = "Move sideways and dodge.", Touch = "Move sideways and tap Roll.", Action = "Roll" },
	{
		Binding = Combat.KickClimb,
		Text = "Move close and kick your opponent away.",
		Touch = "Move close and tap Kick to push your opponent away.",
		Action = "Kick",
	},
}
local Active: Scene?
local Service
local AnimationController
local CutsceneController
local IntroScenePauseController
local InputGlyphController
local ControlHintsController
local DeviceController
local HotbarController

local function HideInstruction()
	ControlHintsController:HideCallout()
	CutsceneController:HideInstruction()
end

local function GetInstruction(Scene: Scene): Instruction
	return INSTRUCTIONS[Scene.Step] or INSTRUCTIONS[#INSTRUCTIONS]
end

local function UpdateTouchControls(Scene: Scene?)
	local Touch = Scene ~= nil and InputGlyphController:GetDevice() == "Touch"
	local Action = if Touch and Scene and (Scene.Stage == "Explain" or Scene.Stage == "Practice")
		then GetInstruction(Scene).Action else nil
	DeviceController:SetTutorialAction(Touch, Action)
	HotbarController:SetTutorialHidden(Touch)
end

local function IsActive(Scene: Scene): boolean
	return Active == Scene
		and Player.Character == Scene.Character
		and Scene.Character.Parent ~= nil
		and Scene.Boss.Parent ~= nil
end

local function ClearSwing(Scene: Scene)
	if Scene.Attack and Scene.OwnsAttack then
		Scene.Attack:Stop(0.1)
		Scene.Attack:Destroy()
	end
	Scene.Attack = nil
	Scene.OwnsAttack = false
end

local function Cancel()
	if not Active then
		return
	end
	local Scene = Active
	Active = nil
	IntroScenePauseController:Resume()
	ClearSwing(Scene)
	HideInstruction()
	UpdateTouchControls(nil)
end

local function CaptureTrack(Scene: Scene)
	if not Scene.Animation then
		return
	end
	local Humanoid = Scene.Boss:FindFirstChildWhichIsA("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	if Animator then
		for _, Track in Animator:GetPlayingAnimationTracks() do
			if Track.Animation and Track.Animation.AnimationId == Scene.Animation.AnimationId then
				Scene.Attack, Scene.OwnsAttack = Track, false
				return
			end
		end
	end
	Scene.Attack = AnimationController:PlayAnimation(Scene.Boss, Scene.Animation)
	Scene.OwnsAttack = true
	if Scene.Attack then
		Scene.Attack.Priority = Enum.AnimationPriority.Action2
	end
end

local function ShowAction(Scene: Scene)
	local Instruction = GetInstruction(Scene)
	if InputGlyphController:GetDevice() == "Touch" then
		CutsceneController:ShowInstruction("", Instruction.Touch)
		ControlHintsController:HideCallout()
		return
	end

	CutsceneController:ShowInstruction("", Instruction.Text)
	ControlHintsController:ShowCallout(Instruction.Binding)
end

function IntroCombatTutorialController:Update(
	Token: string,
	Attempt: number,
	Step: number,
	Stage: string,
	Character: Model,
	Boss: Model,
	ShipName: string,
	_Success: boolean?,
	Animation: Animation?,
	FreezeTime: number?
)
	if Player.Character ~= Character then
		return
	end
	local Scene = Active
	if Scene and Scene.Token == Token and Attempt < Scene.Attempt then
		return
	end
	if not Scene or Scene.Token ~= Token then
		local Ships = workspace:FindFirstChild(IntroCutsceneConfig.ShipsFolderName)
		local Ship = Ships and Ships:FindFirstChild(ShipName) :: Model?
		if not Ship then
			return
		end
		Cancel()
		Scene = {
			Token = Token,
			Attempt = Attempt,
			Step = Step,
			Stage = Stage,
			Character = Character,
			Boss = Boss,
			Ship = Ship,
			OwnsAttack = false,
		}
		Active = Scene
	end
	if not IsActive(Scene) then
		return
	end
	if Attempt ~= Scene.Attempt then
		IntroScenePauseController:Resume()
		ClearSwing(Scene)
	end
	Scene.Attempt, Scene.Step, Scene.Stage, Scene.Animation = Attempt, Step, Stage, Animation
	if Stage == "Incoming" then
		HideInstruction()
		CaptureTrack(Scene)
	elseif Stage == "Explain" then
		if Step == 1 or Step == 3 then
			if not Scene.Attack then
				CaptureTrack(Scene)
			end
			if Scene.Attack and FreezeTime then
				Scene.Attack.TimePosition = FreezeTime
			end
		end
		-- The player keeps the normal camera and can execute the requested native action.
		IntroScenePauseController:Pause(Scene.Ship, { Scene.Boss })
		ShowAction(Scene)
	else
		IntroScenePauseController:Resume()
		HideInstruction()
		if Stage == "Practice" and Scene.Attack then
			Scene.Attack:AdjustSpeed(Config.PauseBeforeHit / Config.ReactionReleaseTime)
		elseif Stage == "Result" then
			if Step == 3 and Scene.Attack then
				Scene.Attack:AdjustSpeed(1)
			else
				ClearSwing(Scene)
			end
		end
	end

	UpdateTouchControls(Scene)
end

function IntroCombatTutorialController.KnitInit()
	Service = Knit.GetService("IntroCombatTutorialService")
	AnimationController = Knit.GetController("AnimationController")
	CutsceneController = Knit.GetController("CutsceneController")
	IntroScenePauseController = Knit.GetController("IntroScenePauseController")
	InputGlyphController = Knit.GetController("InputGlyphController")
	ControlHintsController = Knit.GetController("ControlHintsController")
	DeviceController = Knit.GetController("DeviceController")
	HotbarController = Knit.GetController("HotbarController")
end

function IntroCombatTutorialController.KnitStart()
	InputGlyphController.Changed:Connect(function()
		local Scene = Active
		if Scene and IsActive(Scene) then
			if Scene.Stage == "Explain" then
				ShowAction(Scene)
			end
			UpdateTouchControls(Scene)
		end
	end)
	Service.StateChanged:Connect(
		function(
			Token: string,
			Attempt: number,
			Step: number,
			Stage: string,
			Character: Model,
			Boss: Model,
			ShipName: string,
			Success: boolean?,
			Animation: Animation?,
			FreezeTime: number?
		)
			IntroCombatTutorialController:Update(
				Token,
				Attempt,
				Step,
				Stage,
				Character,
				Boss,
				ShipName,
				Success,
				Animation,
				FreezeTime
			)
		end
	)
	Service.Ended:Connect(function(Token: string)
		if Active and Active.Token == Token then
			Cancel()
		end
	end)
	Player.CharacterRemoving:Connect(function(Character: Model)
		if Active and Active.Character == Character then
			Cancel()
		end
	end)
	Player:GetAttributeChangedSignal("InIntroCutscene"):Connect(function()
		if not Player:GetAttribute("InIntroCutscene") then
			Cancel()
		end
	end)
	task.spawn(function()
		local OneArm = ReplicatedStorage.Assets.Animations.Stances:FindFirstChild("OneArm")
		local Success, Error = pcall(function()
			ContentProvider:PreloadAsync(if OneArm then { OneArm } else {})
		end)
		if not Success then
			warn("Unable to preload intro training animations:", Error)
		end
	end)
end

return IntroCombatTutorialController
