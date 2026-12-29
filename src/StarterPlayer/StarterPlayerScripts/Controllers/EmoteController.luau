local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local BubbleConfig = require(ReplicatedStorage.Shared.BubbleConfig)
local CharacterShared = require(ReplicatedStorage.Shared.CharacterShared)

-- Emotes of ReplicatedStorage.Assets.Animations.Emotes: the ones the player picks on the emote wheel, and
-- the gestures that go with what is said in a conversation (NpcSpeechService). One that is a folder is a pose
-- to stay in: Start goes into it, Loop holds it, and Start played backwards gets out of it.
-- An NPC also moves its hands while it talks (ReplicatedStorage.Assets.Animations.Misc.Talk).
local EmoteController = Knit.CreateController({ Name = "EmoteController" })

type Performance = {
	Name: string,
	Humanoid: Humanoid,
	Main: AnimationTrack,
	-- Only for a pose.
	Loop: AnimationTrack?,
	-- Only the hands of someone talking: any gesture takes its place.
	Talking: boolean,
	Leaving: boolean,
	-- The player has to do it: moving doesn't get them out of it.
	Compelled: boolean,
	Connections: { RBXScriptConnection },
	-- Parts of the player's own body that don't collide during the emote.
	Sunk: { BasePart },
}

local FADE_TIME = 0.2
local LEAVE_SPEED = 1.4
local NPC_WALK_SPEED = 1
-- How long the ones that repeat go on in a conversation. Picked on the wheel, a pose lasts until the player moves.
local HOLD_SECONDS: { [string]: number } = { Kneel = 4.5, Cry = 3 }
-- With any of these set the body is busy with something else.
local BLOCKING_ATTRIBUTES: { [string]: boolean } = {
	Died = true, Downed = true, Ragdoll = true, RagdollRecoveryId = true, Climbing = true, Mounted = true,
	InHorse = true, Meditating = true, Fishing = true, Carried = true, InWater = true, BeenHitted = true,
	Attack = true, Attacking = true, StrongAttack = true, Blocking = true, PostureBreak = true, HeavyDeflect = true,
	Kicking = true, BowDrawing = true, Rolling = true, Bandaging = true, EgoCutscene = true, RealmEditing = true,
	RoutineAnimation = true,
}
-- And these for an NPC, who doesn't bow sword in hand.
local NPC_BLOCKING_ATTRIBUTES: { [string]: boolean } = { WeaponEquipped = true, BowEquipped = true, InCombat = true }
-- Nobody chats with their hands while they scream or cower (BubbleConfig.Tones).
local SILENT_TONES: { [string]: boolean } = { Scared = true, Shout = true }
-- How long the hands go on once the line is written.
local TALK_TAIL_SECONDS = 0.6
-- A bow the player has to return never holds them longer than this.
local RETURN_BOW_SECONDS = 4

local EmoteService

local Player = Players.LocalPlayer
local Animations = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Animations")
local Emotes = Animations:WaitForChild("Emotes") :: Folder
local Talks = Animations:WaitForChild("Misc"):WaitForChild("Talk") :: Folder

local Performances: { [Model]: Performance } = {}
local Watcher: RBXScriptConnection? = nil

local function IsBlocking(Character: Model, Attribute: string): boolean
	return BLOCKING_ATTRIBUTES[Attribute]
		or (NPC_BLOCKING_ATTRIBUTES[Attribute] and Players:GetPlayerFromCharacter(Character) == nil)
		or false
end

local function IsBusy(Character: Model): boolean
	for Attribute, Value in Character:GetAttributes() do
		if Value and IsBlocking(Character, Attribute) then
			return true
		end
	end
	return false
end

local function IsMoving(Character: Model, Humanoid: Humanoid): boolean
	if Character == Player.Character then
		return Humanoid.MoveDirection.Magnitude > 0
	end

	local Root = Character.PrimaryPart
	local Velocity = if Root then Root.AssemblyLinearVelocity else Vector3.zero
	return Vector2.new(Velocity.X, Velocity.Z).Magnitude > NPC_WALK_SPEED
end

-- The player's own body stays put while in a pose.
local function SetRooted(Character: Model, Rooted: boolean)
	if Character == Player.Character and (Character:GetAttribute("Emoting") == true) ~= Rooted then
		Character:SetAttribute("Emoting", if Rooted then true else nil)
		CharacterShared:UpdateBoth(Character)
	end
end

-- A bowed head or a body on its knees would hit the ground, or who is in front, and push the player back. The
-- Humanoid still keeps the body standing on the ground.
local function SinkOwnBody(Character: Model, Performance: Performance)
	if Character ~= Player.Character then
		return
	end

	for _, Part in Character:QueryDescendants("> BasePart[CanCollide = true]") :: { BasePart } do
		Part.CanCollide = false
		table.insert(Performance.Sunk, Part)
	end
end

local function Finish(Character: Model, Performance: Performance)
	if Performances[Character] ~= Performance then
		return
	end

	Performances[Character] = nil
	for _, Connection in Performance.Connections do
		Connection:Disconnect()
	end
	for _, Track in { Performance.Main, Performance.Loop } :: { AnimationTrack } do
		Track:Stop(FADE_TIME)
		task.delay(FADE_TIME, Track.Destroy, Track)
	end
	for _, Part in Performance.Sunk do
		Part.CanCollide = true
	end
	SetRooted(Character, false)
end

-- Gets out of a pose the way it got into it; anything else just stops.
local function Leave(Character: Model, Performance: Performance)
	local Loop = Performance.Loop
	if not Loop or Performance.Main.Length <= 0 then
		Finish(Character, Performance)
		return
	elseif Performance.Leaving then
		return
	end

	Performance.Leaving = true
	local Main = Performance.Main
	local From = if Main.IsPlaying then Main.TimePosition else Main.Length - 0.01
	Main:Play(0.05, 1, -LEAVE_SPEED)
	Main.TimePosition = From
	Loop:Stop(FADE_TIME)
	task.delay(math.max(0, From / LEAVE_SPEED - FADE_TIME), Finish, Character, Performance)
end

local function Watch()
	for Character, Performance in Performances do
		if not Character:IsDescendantOf(workspace) then
			Finish(Character, Performance)
		elseif not Performance.Compelled and IsMoving(Character, Performance.Humanoid) then
			Leave(Character, Performance)
		end
	end

	if next(Performances) == nil and Watcher then
		Watcher:Disconnect()
		Watcher = nil
	end
end

local function Load(Animator: Animator, Animation: Animation, Priority: Enum.AnimationPriority, Looped: boolean): AnimationTrack
	local Track = Animator:LoadAnimation(Animation)
	Track.Name = "Emote_" .. Animation.Name
	Track.Priority = Priority
	Track.Looped = Looped
	return Track
end

local function Create(Emote: Instance, Humanoid: Humanoid, Animator: Animator): Performance?
	if Emote:IsA("Animation") then
		local Talking = Emote.Parent == Talks
		local Main = Load(Animator, Emote, Enum.AnimationPriority.Action2, Talking or HOLD_SECONDS[Emote.Name] ~= nil)
		return {
			Name = Emote.Name,
			Humanoid = Humanoid,
			Main = Main,
			Talking = Talking,
			Leaving = false,
			Compelled = false,
			Connections = {},
			Sunk = {},
		}
	end

	local Start = Emote:FindFirstChild("Start") :: Animation?
	local Loop = Emote:FindFirstChild("Loop") :: Animation?
	if not Start or not Loop then
		return nil
	end
	-- The loop plays below Start all along, so it is already there when Start ends.
	return {
		Name = Emote.Name,
		Humanoid = Humanoid,
		Main = Load(Animator, Start, Enum.AnimationPriority.Action3, false),
		Loop = Load(Animator, Loop, Enum.AnimationPriority.Action2, true),
		Talking = false,
		Leaving = false,
		Compelled = false,
		Connections = {},
		Sunk = {},
	}
end

local function Perform(Character: Model, Emote: Instance?, HoldSeconds: number?, Compelled: boolean?): boolean
	local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
	if not Emote or not Humanoid or not Animator or IsBusy(Character)
		or (not Compelled and IsMoving(Character, Humanoid)) then
		return false
	end

	local Performance = Create(Emote, Humanoid, Animator)
	if not Performance then
		return false
	end
	Performance.Compelled = Compelled == true
	local Previous = Performances[Character]
	if Previous then
		Finish(Character, Previous)
	end
	Performances[Character] = Performance

	table.insert(Performance.Connections, Character.AttributeChanged:Connect(function(Attribute: string)
		if Character:GetAttribute(Attribute) and IsBlocking(Character, Attribute) then
			Finish(Character, Performance)
		end
	end))
	if not Performance.Loop then
		table.insert(Performance.Connections, Performance.Main.Ended:Connect(function()
			Finish(Character, Performance)
		end))
	end

	SinkOwnBody(Character, Performance)
	if Performance.Loop then
		Performance.Loop:Play(FADE_TIME)
	end
	if Performance.Loop or Performance.Compelled then
		SetRooted(Character, true)
	end
	Performance.Main:Play(FADE_TIME)
	if HoldSeconds then
		task.delay(HoldSeconds, function()
			if Performances[Character] == Performance then
				Leave(Character, Performance)
			end
		end)
	end

	Watcher = Watcher or RunService.Heartbeat:Connect(Watch)
	return true
end

-- What someone does while they speak. Each client moves the NPCs it sees; a player's body is moved by its own.
local function OnGesture(Character: Model?, Name: string)
	if not Character then
		return
	end

	local IsOwn = Character == Player.Character
	if not IsOwn and Players:GetPlayerFromCharacter(Character) then
		return
	end
	-- Someone who sat down to talk doesn't get up to bow.
	local Current = Performances[Character]
	if IsOwn and Current and Current.Loop and not HOLD_SECONDS[Current.Name] then
		return
	end

	Perform(Character, Emotes:FindFirstChild(Name), HOLD_SECONDS[Name])
end

-- Someone bowed to the player's race, which always bows back (EmoteService).
local function OnReturnBow(Name: string, Toward: Model?)
	local Character = Player.Character
	local Root = Character and Character.PrimaryPart
	if not Character or not Root or not Perform(Character, Emotes:FindFirstChild(Name), RETURN_BOW_SECONDS, true) then
		return
	end

	local Offset = if Toward then (Toward:GetPivot().Position - Root.Position) * Vector3.new(1, 0, 1) else Vector3.zero
	if Offset.Magnitude > 0.05 then
		Root.CFrame = CFrame.lookAlong(Root.Position, Offset)
	end
end

-- An NPC moves its hands for as long as its line takes to be written, unless it is doing something else.
local function OnSpeak(Npc: Model?, Text: string, Tone: string?)
	if not Npc or Players:GetPlayerFromCharacter(Npc) or (Tone and SILENT_TONES[Tone]) then
		return
	end
	local Current = Performances[Npc]
	if Current and not Current.Talking then
		return
	end

	local Clips = Talks:GetChildren()
	if #Clips > 0 then
		Perform(Npc, Clips[math.random(#Clips)], BubbleConfig.GetWriteSeconds(Text, Tone) + TALK_TAIL_SECONDS)
	end
end

function EmoteController:CanPlay(): boolean
	local Character = Player.Character
	local Humanoid = Character and Character:FindFirstChildWhichIsA("Humanoid")
	return Character ~= nil and Humanoid ~= nil and Humanoid.FloorMaterial ~= Enum.Material.Air and not IsBusy(Character)
end

-- The player does an emote, or leaves the pose they are in if it is the same.
function EmoteController:Play(Name: string)
	local Character = Player.Character
	if not Character then
		return
	end

	local Current = Performances[Character]
	if Current and Current.Loop and Current.Name == Name then
		Leave(Character, Current)
	elseif self:CanPlay() and Perform(Character, Emotes:FindFirstChild(Name)) then
		EmoteService.Performed:Fire(Name)
	end
end

function EmoteController.KnitStart()
	local NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcSpeechService.Gesture:Connect(OnGesture)
	NpcSpeechService.Speak:Connect(OnSpeak)

	EmoteService = Knit.GetService("EmoteService")
	EmoteService.ReturnBow:Connect(OnReturnBow)

	UserInputService.JumpRequest:Connect(function()
		local Character = Player.Character
		local Performance = Character and Performances[Character]
		if Character and Performance and not Performance.Compelled then
			Leave(Character, Performance)
		end
	end)

	task.spawn(ContentProvider.PreloadAsync, ContentProvider, { Emotes, Talks } :: { Instance })
end

return EmoteController
