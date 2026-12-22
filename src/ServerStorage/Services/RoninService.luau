local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local NameGenerator = require(ReplicatedStorage.Shared.Utils.NameGenerator)
local Water = require(ReplicatedStorage.Shared.Utils.Water)
local RoninConfig = require(ServerStorage.Services.Services.AIService.Configs.Ronin)

local RoninService = Knit.CreateService({ Name = "RoninService", Client = {} })

local MAX_RONINS = 6
local SPAWN_CHANCE = 0.35
local SPAWN_TRAVEL = 55
local SPAWN_COOLDOWN = 75
local MIN_SPAWN_DISTANCE = 110
local SPAWN_AHEAD_MIN = 125
local SPAWN_AHEAD_MAX = 175
local RONIN_SPACING = 145
local CHALLENGE_CHANCE = 0.2
local TALK_DISTANCE = 8
local DIALOG_DURATION = 20
local CHASE_TIMEOUT = 120
local ROAM_TIMEOUT = 180
local EMPTY_ROAD_TIMEOUT = 35
local Randomizer = Random.new()

local DeclineLines = {
	"Coward!",
	"All that steel and no spine.",
	"Keep walking, then.",
	"I thought you'd have the courage.",
}
local DrawLines = {
	"Draw your sword.",
	"Show me your blade, traveler.",
	"Steel drawn, then we begin.",
	"I'll wait until your blade is ready.",
}
local UnchallengedAttackLines = {
	"Coward! Face me properly!",
	"A coward's strike!",
	"You strike without warning, coward!",
}
local UnchallengedDefeatLines = {
	"Coward... you could have faced me fairly.",
	"A coward's victory.",
	"You struck first, coward...",
}
local PlayerWinLines = {
	"I yield. The road is yours.",
	"Well fought. The road is yours.",
	"Your blade was quicker than mine.",
	"I underestimated you, traveler.",
	"I'll remember that strike.",
}
local PlayerLossLines = {
	"You're beaten. Catch your breath.",
	"Come back when your blade is ready.",
	"Watch your footing next time.",
	"You fought well. Keep training.",
}
local PlayerYieldLines = {
	"You yield. So be it.",
	"Keep your blade sheathed, then.",
	"This fight is over. Farewell.",
}

type Traveler = { Character: Model, Position: Vector3?, Travel: number, NextSpawn: number, NextChallenge: number }
type Retreat = { From: Vector3, Until: number, Walking: boolean, NextWalk: number }
type Encounter = {
	Mob: Model,
	Prompt: ProximityPrompt,
	Target: ObjectValue,
	Spawn: Vector3,
	Goal: Vector3,
	RoamUntil: number,
	LastNearby: number,
	LastHit: number,
	Seen: { [number]: boolean },
	Speaker: Player?,
	TalkUntil: number,
	Opponent: Player?,
	AwaitingDraw: Model?,
	WeaponConnection: RBXScriptConnection?,
	Duel: boolean,
	UnchallengedAttackers: { [number]: boolean },
	LastFightOutcome: boolean?,
	RemoveAt: number?,
	Retreat: Retreat?,
	Walking: boolean,
	NextWalk: number,
}

local AIService
local AlertService
local AnimationService
local BuffService
local DamageService
local DialogService
local InteractionService
local InCombatService
local LayerService
local MobService
local NpcPathService
local ReputationService
local RagdollService
local RenderService
local StatService
local ValuesService
local WeaponService

local Road: Folder
local Guides: { BasePart } = {}
local Travelers: { [Player]: Traveler } = {}
local Encounters: { [Model]: Encounter } = {}
local Duels: { [Player]: Encounter } = {}
local GroundProbe = RaycastParams.new()
GroundProbe.RespectCanCollide = true
local SightProbe = RaycastParams.new()
SightProbe.RespectCanCollide = true

local function Flat(Vector: Vector3): Vector3
	return Vector3.new(Vector.X, 0, Vector.Z)
end

local function SayTo(Mob: Model, Player: Player, Lines: { string })
	if Player.Parent == Players then
		RenderService:RenderForPlayer(Player, "Misc", "SpeechBubble", {
			Character = Mob,
			Text = Lines[Randomizer:NextInteger(1, #Lines)],
		})
	end
end

local function GetFighter(Player: Player): Model?
	local Character = Player.Character
	if Character and Character.PrimaryPart and Character:IsDescendantOf(workspace)
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Downed") then
		return Character
	end
	return nil
end

local function GetGuide(Position: Vector3, Margin: number): BasePart?
	for _, Guide in Guides do
		local Offset = Guide.CFrame:PointToObjectSpace(Position)
		local Half = Guide.Size / 2
		if math.abs(Offset.X) <= Half.X + Margin and math.abs(Offset.Z) <= Half.Z + Margin
			and math.abs(Offset.Y) <= Half.Y + 12 then
			return Guide
		end
	end
	return nil
end

local function GroundOnRoad(Guide: BasePart, Position: Vector3): Vector3?
	local Offset = Guide.CFrame:PointToObjectSpace(Position)
	local Half = Guide.Size / 2
	local Point = Guide.CFrame * Vector3.new(
		math.clamp(Offset.X, -math.max(0, Half.X - 3), math.max(0, Half.X - 3)), 0,
		math.clamp(Offset.Z, -math.max(0, Half.Z - 3), math.max(0, Half.Z - 3))
	)
	local Hit = workspace:Raycast(Point + Vector3.yAxis * (Half.Y + 5), -Vector3.yAxis * (Guide.Size.Y + 14), GroundProbe)
	return if Hit and Hit.Material ~= Enum.Material.Water and Hit.Normal.Y > 0.55 then Hit.Position else nil
end

local function ClearSpeaker(State: Encounter)
	local Speaker = State.Speaker
	State.Speaker = nil
	if Speaker then
		DialogService:CloseModelDialog(Speaker, State.Mob)
	end
end

local function ReleaseDuel(State: Encounter): boolean
	State.AwaitingDraw = nil
	if State.WeaponConnection then
		State.WeaponConnection:Disconnect()
		State.WeaponConnection = nil
	end

	local Player = State.Opponent
	if Player and Duels[Player] == State then
		Duels[Player] = nil
		return true
	end
	return false
end

local function Remove(State: Encounter)
	Encounters[State.Mob] = nil
	ReleaseDuel(State)
	ClearSpeaker(State)
	NpcPathService:Cancel(State.Mob)
	if State.Mob.Parent then
		State.Mob:SetAttribute("Running", false)
		State.Mob:Destroy()
	end
end

local function BeginRetreat(State: Encounter, Opponent: Model?): boolean
	local Mob = State.Mob
	local Config = RoninConfig.Surrender
	local EndedDuel = ReleaseDuel(State)
	local Now = os.clock()
	local Retreat: Retreat = {
		From = if Opponent then Opponent:GetPivot().Position else Mob:GetPivot().Position,
		Until = Now + Config.YieldDuration + Config.RetreatDuration,
		Walking = false,
		NextWalk = Now + Config.YieldDuration,
	}
	State.Retreat = Retreat
	State.LastHit = Now
	State.Opponent = nil
	State.Target.Value = nil
	State.Prompt.Enabled = false
	State.Duel = false
	if EndedDuel then
		Mob:SetAttribute("RoninAfterDuel", true)
	end
	Mob:SetAttribute("NpcRetreating", true)
	Mob:SetAttribute("RoninYielding", true)
	Mob:SetAttribute("RoninCanSurrender", nil)
	Mob:SetAttribute("RoninDueling", nil)
	Mob:SetAttribute("Running", false)
	Mob:SetAttribute("InCombat", false)
	Mob:SetAttribute("Blocking", false)
	ClearSpeaker(State)
	NpcPathService:Cancel(Mob)
	if Opponent and Opponent:IsDescendantOf(workspace) then
		InCombatService:SetInCombat(Opponent, false, Mob)
	end

	task.defer(function()
		if not Mob:IsDescendantOf(workspace) then
			return
		end
		Mob:SetAttribute("Health", Mob:GetAttribute("MaxHealth"))
		BuffService:RemoveBuffsByType(Mob, "Burn")
		AnimationService:StopAttackAnimations(Mob)
		if Mob:GetAttribute("Ragdoll") then
			RagdollService:Unragdoll(Mob)
		end
		WeaponService:Equip(Mob, false)
	end)
	task.delay(Config.YieldDuration, function()
		if State.Retreat == Retreat and Mob:IsDescendantOf(workspace) then
			Mob:SetAttribute("RoninYielding", nil)
		end
	end)
	return EndedDuel
end

local function WatchWeapon(State: Encounter, Player: Player, Character: Model)
	local DrewWeapon = Character:GetAttribute("WeaponEquipped") == true
	State.WeaponConnection = Character:GetAttributeChangedSignal("WeaponEquipped"):Connect(function()
		if State.Opponent ~= Player or Player.Character ~= Character
			or State.Mob:GetAttribute("Died") or State.Mob:GetAttribute("Downed") then
			return
		end
		local WeaponDrawn = Character:GetAttribute("WeaponEquipped") == true
		if State.AwaitingDraw == Character then
			if WeaponDrawn and GetFighter(Player) == Character then
				DrewWeapon = true
				State.AwaitingDraw = nil
				State.LastHit = os.clock()
				State.Target.Value = Character
			end
			return
		end
		if State.Target.Value ~= Character then
			return
		end

		if WeaponDrawn then
			DrewWeapon = true
		elseif DrewWeapon and not Character:GetAttribute("Downed") and not Character:GetAttribute("Died") then
			local EndedDuel = BeginRetreat(State, Character)
			if Player.Parent == Players then
				AlertService:AlertPlayer(Player, if EndedDuel then "You yielded the duel." else "You yielded the fight.")
			end
			SayTo(State.Mob, Player, PlayerYieldLines)
		end
	end)
end

local function ApplyDuelScaling(Mob: Model, Player: Player, Character: Model)
	local Config = RoninConfig.Duel
	for _, Name in Config.ScaledStats do
		StatService:SetNpcLevel(Mob, Name, StatService:GetLevel(Player, Name) * Config.StatScale)
	end

	ValuesService:UpdateAll(Mob, false)
	local MaxHealth = Mob:GetAttribute("MaxHealth") :: number
	local Health = Mob:GetAttribute("Health") :: number
	local PlayerMaxHealth = Character:GetAttribute("MaxHealth")
	if typeof(PlayerMaxHealth) == "number" and PlayerMaxHealth > 0 then
		local DuelHealth = math.clamp(PlayerMaxHealth, Config.MinHealth, Config.MaxHealth)
		Mob:SetAttribute("MaxHealth", DuelHealth)
		Mob:SetAttribute("Health", DuelHealth * math.clamp(Health / MaxHealth, 0, 1))
	end
end

local function BeginFight(State: Encounter, Player: Player, Character: Model, Duel: boolean)
	if Duel then
		ApplyDuelScaling(State.Mob, Player, Character)
	else
		ClearSpeaker(State)
	end
	if State.Retreat then
		State.Retreat = nil
		State.Mob:SetAttribute("NpcRetreating", nil)
	end
	NpcPathService:Cancel(State.Mob)
	State.Opponent = Player
	State.LastHit = os.clock()
	State.LastFightOutcome = nil
	State.Duel = Duel
	State.Prompt.Enabled = false
	local Waiting = Duel and Character:GetAttribute("WeaponEquipped") ~= true
	State.Target.Value = if Waiting then nil else Character
	if Duel then
		Duels[Player] = State
		State.Mob:SetAttribute("RoninCanSurrender", true)
		State.Mob:SetAttribute("RoninDueling", true)
	end
	if Waiting then
		State.AwaitingDraw = Character
		SayTo(State.Mob, Player, DrawLines)
	end
	WatchWeapon(State, Player, Character)
end

local function Retaliate(State: Encounter, Attacker: Model, LandedHit: boolean?)
	if State.Duel or State.RemoveAt or (State.Mob:GetAttribute("Downed") and not LandedHit)
		or not DamageService:CanDamage(State.Mob, Attacker) then
		return
	end

	local Player = Players:GetPlayerFromCharacter(Attacker)
	if not Player or GetFighter(Player) ~= Attacker then
		return
	end

	if not State.Mob:GetAttribute("RoninAfterDuel") and not State.UnchallengedAttackers[Player.UserId] then
		State.UnchallengedAttackers[Player.UserId] = true
		ReputationService:RecordAction(Player, "UnchallengedRoninAttack")
	end

	if not State.Opponent then
		BeginFight(State, Player, Attacker, false)
		SayTo(State.Mob, Player, UnchallengedAttackLines)
	end
end

local function CanTalk(State: Encounter, Player: Player, Distance: number): Model?
	local Character = GetFighter(Player)
	if not Character or not LayerService:CanInteract(Player, State.Mob)
		or State.RemoveAt or State.Retreat or State.Opponent or State.Mob:GetAttribute("Downed")
		or State.Mob:GetAttribute("Died") or Duels[Player] or Player:GetAttribute("InCombat")
		or Player:GetAttribute("InDojo") or Player:GetAttribute("InIntroCutscene") or Water.BlocksActions(Character) then
		return nil
	end

	local Position = State.Mob:GetPivot().Position
	local Offset = Character:GetPivot().Position - Position
	if Offset.Magnitude > Distance or workspace:Raycast(Position, Offset, SightProbe) then
		return nil
	end
	return Character
end

local function OfferDuel(State: Encounter, Player: Player, Auto: boolean): boolean
	if State.Speaker or DialogService:IsInDialog(Player) or not CanTalk(State, Player, TALK_DISTANCE) then
		return false
	end

	local Started = DialogService:StartModelDialog(Player, State.Mob, {
		[1] = {
			npcName = State.Mob:GetAttribute("DisplayName"),
			npcText = if Auto then "Traveler, will you cross blades with me?" else "Would you like to duel?",
			answers = {
				[1] = { text = "Accept", callback = function(Speaker: Player)
					local Character = CanTalk(State, Speaker, 12)
					if State.Speaker == Speaker and Character and os.clock() < State.TalkUntil then
						State.Speaker = nil
						BeginFight(State, Speaker, Character, true)
					end
				end },
				[2] = { text = "Decline", callback = function(Speaker: Player)
					if State.Speaker == Speaker and os.clock() < State.TalkUntil then
						SayTo(State.Mob, Speaker, DeclineLines)
					end
				end },
			},
		},
	})
	if Started then
		State.Speaker = Player
		State.Seen[Player.UserId] = true
		State.TalkUntil = os.clock() + DIALOG_DURATION
		NpcPathService:Cancel(State.Mob)
	end
	return Started
end

function RoninService:Talk(Player: Player, Prompt: ProximityPrompt)
	local Mob = Prompt.Parent
	if not Mob or not Mob:IsA("Model") then
		return
	end

	local State = Encounters[Mob]
	if State and State.Prompt == Prompt and Prompt.Enabled then
		OfferDuel(State, Player, false)
	end
end

local function FinishDuel(State: Encounter, Won: boolean, Now: number)
	local Player = State.Opponent
	if ReleaseDuel(State) and Player and Player.Parent == Players then
		ReputationService:RecordAction(Player, "FairDuel")
		AlertService:AlertPlayer(Player, if Won then "You won the duel." else "The ronin won the duel.")
	end

	State.Target.Value = nil
	State.RemoveAt = Now + 4
	State.Mob:SetAttribute("RoninAfterDuel", true)
	State.Mob:SetAttribute("RoninDuelFinished", true)
	State.Mob:SetAttribute("RoninDueling", nil)
	State.Mob:SetAttribute("RoninCanSurrender", nil)
	State.Mob:SetAttribute("Running", false)
	State.Mob:SetAttribute("InCombat", false)
	if not Won and not State.Mob:GetAttribute("Downed") then
		WeaponService:Equip(State.Mob, false)
	end
end

function RoninService:TrySurrender(Mob: Model, Attacker: Player?, NextHealth: number): number?
	local State = Encounters[Mob]
	if not State or not State.Duel or State.RemoveAt or State.Retreat or Mob:GetAttribute("Downed")
		or not Mob:GetAttribute("RoninCanSurrender") then
		return nil
	end

	local Config = RoninConfig.Surrender
	local MaxHealth = Mob:GetAttribute("MaxHealth") :: number
	local SurrenderHealth = MaxHealth * Config.HealthFraction
	if NextHealth > SurrenderHealth then
		return nil
	end

	local Player = State.Opponent or Attacker
	local EndedDuel = BeginRetreat(State, Player and Player.Character)
	if Player then
		if EndedDuel and Player.Parent == Players then
			ReputationService:RecordAction(Player, "FairDuel")
			AlertService:AlertPlayer(Player, "You won the duel. The ronin yielded.")
		end
		SayTo(Mob, Player, PlayerWinLines)
	end
	return SurrenderHealth
end

local function WalkAway(State: Encounter, Retreat: Retreat)
	local Mob = State.Mob
	local Pivot = Mob:GetPivot()
	local Offset = Flat(Pivot.Position - Retreat.From)
	local Away = if Offset.Magnitude > 0.1 then Offset.Unit else -Flat(Pivot.LookVector).Unit
	local Side = Away:Cross(Vector3.yAxis)
	local Distance = RoninConfig.Surrender.RetreatDistance
	local function CanContinue(): boolean
		return State.Retreat == Retreat and Mob:IsDescendantOf(workspace)
			and not Mob:GetAttribute("Downed") and not Mob:GetAttribute("Died")
	end

	for _, Step in { Away * Distance, (Away + Side) * Distance * 0.6, (Away - Side) * Distance * 0.6, Away * Distance * 0.4 } do
		if not CanContinue() then
			break
		end
		local Point = Pivot.Position + Step
		local Ground = workspace:Raycast(Point + Vector3.yAxis * 15, -Vector3.yAxis * 32, GroundProbe)
		if Ground and Ground.Material ~= Enum.Material.Water and Ground.Normal.Y > 0.55
			and NpcPathService:WalkToPosition(Mob, Ground.Position, CanContinue) then
			break
		end
	end
	Retreat.Walking = false
	Retreat.NextWalk = os.clock() + 1
end

local function UpdateRetreat(State: Encounter, Retreat: Retreat, Now: number)
	local Mob = State.Mob
	if Now >= Retreat.Until and Now - State.LastHit >= RoninConfig.Surrender.ExecutionWindow then
		Remove(State)
	elseif Mob:GetAttribute("Downed") then
		NpcPathService:Cancel(Mob)
	elseif not Mob:GetAttribute("RoninYielding") and not Mob:GetAttribute("Ragdoll")
		and not Retreat.Walking and Now >= Retreat.NextWalk then
		Retreat.Walking = true
		task.spawn(WalkAway, State, Retreat)
	end
end

local function UpdateEncounter(State: Encounter, Now: number)
	local Mob = State.Mob
	local Position = Mob:GetPivot().Position
	if not Mob:IsDescendantOf(workspace) or Position.Y < 0 or Position.Magnitude ~= Position.Magnitude then
		Remove(State)
		return
	end
	if State.RemoveAt then
		if Now >= State.RemoveAt then
			Remove(State)
		end
		return
	end
	if Mob:GetAttribute("Died") then
		ClearSpeaker(State)
		return
	end
	if State.Retreat then
		UpdateRetreat(State, State.Retreat, Now)
		return
	end
	if State.AwaitingDraw then
		local Player = State.Opponent
		if not Player or GetFighter(Player) ~= State.AwaitingDraw or Now - State.LastHit >= CHASE_TIMEOUT
			or not LayerService:CanSee(Player, Mob) then
			Remove(State)
		end
		return
	end
	if State.Opponent then
		local Opponent = State.Target.Value
		local Won = if Mob:GetAttribute("Downed") then true
			elseif Opponent and (Opponent:GetAttribute("Downed") or Opponent:GetAttribute("Died")) then false
			else nil
		if Won ~= nil and State.LastFightOutcome ~= Won then
			local Lines = if not Won then PlayerLossLines elseif State.Duel then PlayerWinLines else UnchallengedDefeatLines
			SayTo(Mob, State.Opponent, Lines)
		end
		State.LastFightOutcome = Won

		if State.Duel and Won ~= nil then
			FinishDuel(State, Won, Now)
		elseif not Opponent or State.Opponent.Character ~= Opponent or not Opponent:IsDescendantOf(workspace)
			or Opponent:GetAttribute("Died") or Now - State.LastHit >= CHASE_TIMEOUT
			or not LayerService:CanSee(Opponent, Mob) then
			Remove(State)
		end
		return
	end

	local Speaker = State.Speaker
	if Speaker and (Now >= State.TalkUntil or not DialogService:IsTalkingTo(Speaker, Mob) or Mob:GetAttribute("Downed")) then
		ClearSpeaker(State)
	end
	for Player, Traveler in Travelers do
		local Character = if LayerService:CanSee(Player, Mob) then GetFighter(Player) else nil
		local Distance = Character and (Character:GetPivot().Position - Position).Magnitude
		if Distance and Distance < 105 then
			State.LastNearby = Now
		end
		if Distance and Distance <= TALK_DISTANCE and not State.Speaker and not State.Seen[Player.UserId]
			and Now >= Traveler.NextChallenge and CanTalk(State, Player, TALK_DISTANCE) then
			State.Seen[Player.UserId] = true
			if Randomizer:NextNumber() < CHALLENGE_CHANCE and OfferDuel(State, Player, true) then
				Traveler.NextChallenge = Now + SPAWN_COOLDOWN
			end
		end
	end

	if (Now >= State.RoamUntil or Now - State.LastNearby >= EMPTY_ROAD_TIMEOUT) and not State.Speaker then
		Remove(State)
	elseif not State.Speaker and not State.Walking and Now >= State.NextWalk and not Mob:GetAttribute("Downed")
		and not Mob:GetAttribute("Ragdoll") then
		State.Walking = true
		task.spawn(function()
			local Reached = NpcPathService:WalkTo(Mob, Road, State.Goal)
			State.Walking = false
			State.NextWalk = os.clock() + (if Reached then 1 else 4)
			if Reached then
				State.Goal, State.Spawn = State.Spawn, State.Goal
			end
		end)
	end
end

local function FindSpawn(Position: Vector3, Direction: Vector3, Passers: { Vector3 }): (Vector3?, Vector3?)
	local Count = 0
	for _ in Encounters do
		Count += 1
	end
	if Count >= MAX_RONINS then
		return nil, nil
	end

	local GoalGuide = GetGuide(Position, 5)
	local Goal = GoalGuide and GroundOnRoad(GoalGuide, Position - Direction * 16)
	if not Goal then
		return nil, nil
	end

	local Side = Direction:Cross(Vector3.yAxis)
	for Attempt = 1, 8 do
		local Spread = math.rad(if Attempt <= 4 then 10 else 45)
		local Angle = Randomizer:NextNumber(-Spread, Spread)
		local Heading = Direction * math.cos(Angle) + Side * math.sin(Angle)
		local Ahead = Position + Heading * Randomizer:NextNumber(SPAWN_AHEAD_MIN, SPAWN_AHEAD_MAX)
		local Guide = GetGuide(Ahead, 4)
		if not Guide then
			continue
		end
		local Spawn = GroundOnRoad(Guide, Ahead)
		if not Spawn then
			continue
		end
		local Clear = true
		for _, Nearby in Passers do
			if Flat(Spawn - Nearby).Magnitude < MIN_SPAWN_DISTANCE then
				Clear = false
				break
			end
		end
		for Mob in Encounters do
			if (Mob:GetPivot().Position - Spawn).Magnitude < RONIN_SPACING then
				Clear = false
				break
			end
		end
		if Clear and NpcPathService:CanWalkBetween(Road, Spawn, Goal) then
			return Spawn, Goal
		end
	end
	return nil, nil
end

-- A Ronin lives in the Layer of the traveler it spawned for.
local function SpawnRonin(Spawn: Vector3, Goal: Vector3, Now: number, LayerId: number?): boolean
	local Position = Spawn + Vector3.yAxis * 3
	local Mob = MobService:CreateMob("Ronin", "Ronin", LayerId)
	if not Mob then
		return false
	end

	Mob:SetAttribute("AssignedTargetAI", true)
	Mob:SetAttribute("DisplayName", NameGenerator:Male(true))
	local Target = Instance.new("ObjectValue")
	Target.Name = "RoninTarget"
	Target.Parent = Mob
	local Prompt = InteractionService:CreateButton(Mob, Enum.KeyCode.F, "RoninDialog", "DialogPrompt", TALK_DISTANCE, "Talk")
	Prompt.Style = Enum.ProximityPromptStyle.Custom
	Prompt.ObjectText = Mob:GetAttribute("DisplayName")
	local State: Encounter = {
		Mob = Mob, Prompt = Prompt, Target = Target, Spawn = Spawn, Goal = Goal, Seen = {},
		RoamUntil = Now + ROAM_TIMEOUT, LastNearby = Now, LastHit = Now, TalkUntil = 0,
		Duel = false, UnchallengedAttackers = {}, Walking = false, NextWalk = Now,
	}
	Encounters[Mob] = State
	Mob:PivotTo(CFrame.lookAlong(Position, Flat(Goal - Spawn)))
	Mob.Parent = workspace.Entity
	AIService:AddAI(Mob, "Bandit", "Ronin")
	local HitboxDetected = Mob:FindFirstChild("HitboxDetected") :: BindableEvent?
	if HitboxDetected then
		HitboxDetected.Event:Connect(function(Attacker: Model)
			Retaliate(State, Attacker)
		end)
	end
	return true
end

local function CheckTravelers(Now: number)
	local Passers = {}
	for _, Player in Players:GetPlayers() do
		local Character = Player.Character
		if Character and Character.PrimaryPart and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died") then
			table.insert(Passers, Character:GetPivot().Position)
		end
	end

	for _, Player in Players:GetPlayers() do
		local Character = if Player:GetAttribute("FirstMissionActive") then nil else GetFighter(Player)
		if not Character then
			Travelers[Player] = nil
			continue
		end
		local Traveler = Travelers[Player]
		if not Traveler or Traveler.Character ~= Character then
			Traveler = { Character = Character, Travel = 0, NextSpawn = 0, NextChallenge = 0 }
			Travelers[Player] = Traveler
		end
		local Position = Character:GetPivot().Position
		local Previous = Traveler.Position
		Traveler.Position = if GetGuide(Position, 5) and not Water.BlocksActions(Character) then Position else nil
		if not Previous or not Traveler.Position then
			Traveler.Travel = 0
			continue
		end

		local Delta = Flat(Position - Previous)
		local Distance = Delta.Magnitude
		if Distance > 90 then
			Traveler.Travel = 0
			continue
		elseif Distance < 3 or Now < Traveler.NextSpawn then
			continue
		end
		Traveler.Travel += Distance
		if Traveler.Travel >= SPAWN_TRAVEL then
			Traveler.Travel = 0
			if Randomizer:NextNumber() < SPAWN_CHANCE then
				local Spawn, Goal = FindSpawn(Position, Delta.Unit, Passers)
				if Spawn and Goal and SpawnRonin(Spawn, Goal, Now, LayerService:GetLayer(Player)) then
					Traveler.NextSpawn = Now + SPAWN_COOLDOWN
				end
			end
		end
	end
end

function RoninService.KnitInit()
	AIService = Knit.GetService("AIService")
	AlertService = Knit.GetService("AlertService")
	AnimationService = Knit.GetService("AnimationService")
	BuffService = Knit.GetService("BuffService")
	DamageService = Knit.GetService("DamageService")
	DialogService = Knit.GetService("DialogService")
	InteractionService = Knit.GetService("InteractionService")
	InCombatService = Knit.GetService("InCombatService")
	LayerService = Knit.GetService("LayerService")
	MobService = Knit.GetService("MobService")
	NpcPathService = Knit.GetService("NpcPathService")
	ReputationService = Knit.GetService("ReputationService")
	RagdollService = Knit.GetService("RagdollService")
	RenderService = Knit.GetService("RenderService")
	StatService = Knit.GetService("StatService")
	ValuesService = Knit.GetService("ValuesService")
	WeaponService = Knit.GetService("WeaponService")
end

function RoninService.KnitStart()
	local Paths = NpcPathService:GetPathsFolder()
	local MainRoad = Paths and Paths:FindFirstChild("MainRoad")
	if not MainRoad or not MainRoad:IsA("Folder") then
		return
	end
	Road = MainRoad
	for _, Guide in Road:GetChildren() do
		if Guide:IsA("BasePart") then
			table.insert(Guides, Guide)
		end
	end
	local Excluded = { Road, workspace.Entity, workspace:FindFirstChild("NPCs") }
	GroundProbe.FilterDescendantsInstances = Excluded
	SightProbe.FilterDescendantsInstances = Excluded

	Players.PlayerRemoving:Connect(function(Player: Player)
		Travelers[Player] = nil
	end)
	DamageService:ObserveDamage(function(Victim: Model, Attacker: Model?)
		local AttackingRonin = Attacker and Encounters[Attacker]
		if AttackingRonin and AttackingRonin.Target.Value == Victim then
			AttackingRonin.LastHit = os.clock()
		end
		local HitRonin = Encounters[Victim]
		if not HitRonin or HitRonin.RemoveAt then
			return
		end
		if HitRonin.Retreat or (HitRonin.Opponent and Attacker) then
			HitRonin.LastHit = os.clock()
		end
		if Attacker then
			Retaliate(HitRonin, Attacker, true)
		end
	end)

	local NextUpdate, NextTravel = 0, 0
	RunService.Heartbeat:Connect(function()
		local Now = os.clock()
		if Now < NextUpdate then
			return
		end
		NextUpdate = Now + 0.25
		if Now >= NextTravel then
			NextTravel = Now + 1
			CheckTravelers(Now)
		end
		for _, State in Encounters do
			UpdateEncounter(State, Now)
		end
	end)
end

return RoninService
