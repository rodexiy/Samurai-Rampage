local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local LayerUtil = require(ReplicatedStorage.Shared.Utils.LayerUtil)
local Validate = require(ReplicatedStorage.Shared.Validate)

local Tuition = 1200
local Lessons = {
	{ Item = "Barrage", Name = "Barrage", Reward = "You learned Barrage." },
	{ Item = "ShinkageCounter", Name = "Shinkage Counter", Reward = "You learned Shinkage Counter." },
	{ Item = "FloatingPassage", Name = "Floating Passage", Reward = "You learned Floating Passage." },
}

local YagyuTrainingService = Knit.CreateService({ Name = "YagyuTrainingService", Client = {} })

local PublicLayer = LayerUtil.PublicLayerId
local SwordStyle = "Shinkage-ryu"
local YieldHealth = 0.1
local HealthMultiplier = 1.5
local ReferenceHealth = 100
local AttackRange = 4.5
local KickRange = 3.75
local ReadyRange = 12
local LeaveRange = 300
local MarkerTolerance = 4
local SkillInterval = 5.5
local WeaponAttackInterval = 1.35
local DuelTimeout = 180
local ResultDuration = 2.5
local StandDuration = 1.17
local DrawDuration = 0.65
local StandAnimation = ReplicatedStorage.Assets.Animations.Emotes.Sitting.Start :: Animation
local DrawAnimation = ReplicatedStorage.Assets.Animations.Combat.Default.EquipDraw :: Animation
local Defense = { Parry = NumberRange.new(27, 32), BlockMargin = NumberRange.new(3, 5) }
local KickReaction = { ActionChance = 55, DeflectChance = 35, RollChance = 45, Actions = { "Roll" } }
local HitStunSeconds = 0.24
local RecoveryGuardDuration = 1.1
local RecoveryParryCooldown = 3
local Rolls = Random.new()

type Progress = { Paid: boolean, Completed: number, RewardPending: boolean }
type ReturnState = { Health: number, Stamina: number, Posture: number, ForceField: boolean }
type Fight = {
	Player: Player,
	Character: Model,
	Layer: number,
	Lesson: number,
	Fighter: Model?,
	Return: ReturnState?,
	PlayerDamageScale: number,
	RecoveryGuardUntil: number,
	Phase: "Preparing" | "Waiting" | "Fighting",
	Outcome: ("Won" | "Lost")?,
	Update: RBXScriptConnection?,
}

local Fights: { [Player]: Fight } = {}
local Combatants: { [Model]: Fight } = {}

local AIService
local AlertService
local CharacterService
local CombatTurnService
local DamageService
local DataService
local DebounceService
local DialogService
local EnemyReactionService
local HitboxService
local HitService
local InCombatService
local InventoryService
local ItemService
local KickService
local LayerService
local MobService
local NpcPathService
local NpcRoutineService
local NpcSpeechService
local PostureService
local SkillService
local SkillTreeService
local StanceService
local TetsuService
local ValuesService
local WeaponService

local function GetProgress(Player: Player): Progress?
	local Data = DataService:GetData(Player)
	if not Data then
		return nil
	end

	local Progress = Data.NPCs.YagyuTraining
	if not Progress then
		Progress = { Paid = false, Completed = 0, RewardPending = false }
		Data.NPCs.YagyuTraining = Progress
	end
	return Progress
end

function YagyuTrainingService:GetLesson(Player: Player): (number, boolean, boolean)
	local Progress = GetProgress(Player)
	if not Progress then
		return 1, false, false
	end

	local Index = if Progress.RewardPending then Progress.Completed else Progress.Completed + 1
	return Index, Progress.Paid, Progress.RewardPending
end

function YagyuTrainingService:GetOpponent(Player: Player): Model?
	local Fight = Fights[Player]
	return if Fight and Fight.Update and not Fight.Outcome then Fight.Fighter else nil
end

function YagyuTrainingService:CanTeach(Teacher: Model?): boolean
	if not Teacher or Teacher.Name ~= "Yagyu" or Teacher.Parent ~= workspace:FindFirstChild("NPCs")
		or Teacher:GetAttribute("Died") or Teacher:GetAttribute("Downed") or Teacher:GetAttribute("InCombat") then
		return false
	end

	-- The routine publishes these activities after reaching the Dojo's corresponding markers.
	local Activity = Teacher:GetAttribute("RoutineActivity")
	return Activity == "Meditating" or Activity == "Resting"
end

local function GrantLesson(Player: Player, Progress: Progress)
	local Lesson = Lessons[Progress.Completed]
	if not InventoryService:GetRawPlayerItemByName(Player, Lesson.Item) then
		local Item = ItemService:CreateItem(Lesson.Item, 1)
		if InventoryService:GiveItemToPlayer(Player, Item) == 0 then
			AlertService:AlertPlayer(Player, "Make room in your backpack, then speak with Yagyu to claim your technique.", "Warn")
			return
		end
	end

	if not SkillTreeService:IsSkillUnlocked(Player, Lesson.Name) then
		SkillTreeService:LearnOtherSkill(Player, Lesson.Name)
	end
	local Data = DataService:GetData(Player)
	Data.SwordStyle = SwordStyle
	Player:SetAttribute("SwordStyle", SwordStyle)
	Progress.RewardPending = false
	DataService:Checkpoint(Player)
	AlertService:AlertPlayer(Player, Lesson.Reward, "Success")
end

local function CanTalkToTeacher(Player: Player, Teacher: Model): boolean
	return YagyuTrainingService:CanTeach(Teacher) and LayerService:GetLayer(Player) == PublicLayer
		and DialogService:IsTalkingTo(Player, Teacher)
end

function YagyuTrainingService:ClaimLesson(Player: Player, Teacher: Model)
	local Progress = GetProgress(Player)
	if not Progress or not Progress.RewardPending or Fights[Player] or not CanTalkToTeacher(Player, Teacher) then
		return
	end

	GrantLesson(Player, Progress)
end

local function Cleanup(Fight: Fight)
	local Player, Character, Fighter = Fight.Player, Fight.Character, Fight.Fighter
	if Fights[Player] ~= Fight then
		return
	end

	Fights[Player] = nil
	if Fight.Update then
		Fight.Update:Disconnect()
	end
	Combatants[Character] = nil
	if Fighter then
		Combatants[Fighter] = nil
		NpcPathService:Cancel(Fighter)
		SkillService:ClearSkillData(Fighter)
		DebounceService:RemoveCharacterDebounces(Fighter)
	end

	local Return = Fight.Return
	if Return then
		if Player.Character == Character and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died") then
			if not Character:GetAttribute("Downed") then
				Character:SetAttribute("Health", math.min(Return.Health, Character:GetAttribute("MaxHealth") :: number))
				Character:SetAttribute("Stamina", math.min(Return.Stamina, Character:GetAttribute("MaxStamina") :: number))
				Character:SetAttribute("Posture", math.min(Return.Posture, Character:GetAttribute("MaxPosture") :: number))
			end
			if Return.ForceField and not Character:GetAttribute("ForceField") then
				CharacterService:EnableForceField(Character, true)
			end
			InCombatService:SetInCombat(Character, false)
		end
		Player:SetAttribute("InDojo", nil)
	end
	LayerService:DestroyLayer(Fight.Layer)
end

local function PresentOutcome(Fight: Fight)
	if Fights[Fight.Player] ~= Fight then
		return
	end

	local Player, Fighter = Fight.Player, Fight.Fighter
	if not Fighter or not Fighter:IsDescendantOf(workspace) or Player.Character ~= Fight.Character
		or LayerService:GetLayer(Player) ~= Fight.Layer then
		Cleanup(Fight)
		return
	end

	local Humanoid = Fighter:FindFirstChildWhichIsA("Humanoid")
	if Humanoid then
		Humanoid:Move(Vector3.zero)
	end
	KickService:Stop(Fighter)
	if Fight.Outcome == "Won" then
		PostureService:Clash(Fighter, Fight.Character)
		NpcSpeechService:Say(Fighter, "You fought well.", nil, true)
	else
		NpcSpeechService:Say(Fighter, "That is enough for today. Come back when you're ready to try again.", nil, true)
	end

	task.delay(ResultDuration, function()
		if Fights[Player] ~= Fight then
			return
		end
		Cleanup(Fight)
		if Fight.Outcome == "Won" and Player.Parent == Players then
			local Progress = GetProgress(Player)
			if Progress and Progress.RewardPending then
				GrantLesson(Player, Progress)
			end
		end
	end)
end

local function SetOutcome(Fight: Fight, Outcome: "Won" | "Lost")
	if Fight.Outcome then
		return
	end

	Fight.Outcome = Outcome
	if Outcome == "Won" then
		local Progress = GetProgress(Fight.Player)
		if Progress then
			Progress.Completed = Fight.Lesson
			Progress.RewardPending = true
			DataService:Checkpoint(Fight.Player)
		end
	end
	task.defer(PresentOutcome, Fight)
end

-- Only the two sparring partners can damage each other. Environmental damage can end the player's attempt.
function YagyuTrainingService:AllowsDamage(Victim: Model, Attacker: Model?): boolean
	local Fight = Combatants[Victim] or (Attacker and Combatants[Attacker])
	if not Fight then
		return true
	end
	if Fight.Outcome then
		return false
	end
	if Fight.Phase ~= "Fighting" then
		return Victim == Fight.Character and Attacker == nil
	end
	if Victim == Fight.Character then
		return not Attacker or Attacker == Fight.Fighter
	end
	return Victim == Fight.Fighter and Attacker == Fight.Character
end

function YagyuTrainingService:AdjustDamage(Victim: Model, Amount: number): number
	local Fight = Combatants[Victim]
	if not Fight then
		return Amount
	end

	local IsFighter = Victim == Fight.Fighter
	if IsFighter then
		Amount *= Fight.PlayerDamageScale
	end
	local Health = Victim:GetAttribute("Health") :: number
	local Floor = if IsFighter then (Victim:GetAttribute("MaxHealth") :: number) * YieldHealth else 1
	if Health - Amount <= Floor then
		SetOutcome(Fight, if IsFighter then "Won" else "Lost")
		return math.max(0, Health - Floor)
	end
	return Amount
end

local function IsCommitted(Fighter: Model): boolean
	return Fighter:GetAttribute("SkillState") ~= nil or Fighter:GetAttribute("Attacking") == true
		or Fighter:GetAttribute("Attack") == true or Fighter:GetAttribute("StrongAttack") == true
		or Fighter:GetAttribute("Kicking") == true or Fighter:GetAttribute("Rolling") == true
end

local function BindDefense(Fight: Fight, Fighter: Model)
	local Detection = Fighter:FindFirstChild("HitboxDetected") :: BindableEvent
	EnemyReactionService:DrawDefense(Fighter, Defense)
	local NextRecoveryParry = 0
	Fighter:GetAttributeChangedSignal("BeenHitted"):Connect(function()
		if Fight.Phase ~= "Fighting" or Fight.Outcome or not Fighter:GetAttribute("BeenHitted") then
			return
		end
		local Now = workspace:GetServerTimeNow()
		if Now >= NextRecoveryParry then
			Fight.RecoveryGuardUntil = Now + RecoveryGuardDuration
			NextRecoveryParry = Now + RecoveryParryCooldown
		end
	end)

	Detection.Event:Connect(function(Attacker: Model, Data: { Action: string?, TimeUntilHit: number?, DodgeOnly: boolean? })
		if Attacker ~= Fight.Character or Fight.Outcome or Combatants[Fighter] ~= Fight or IsCommitted(Fighter)
			or not Fighter.PrimaryPart or Fighter.PrimaryPart.Anchored or Fighter:GetAttribute("BeenHitted")
			or Fighter:GetAttribute("Clashed")
			or not DamageService:CanDamage(Fighter, Attacker) then
			return
		end

		if Data.Action == "Kick" then
			EnemyReactionService:ReactToKick(Fighter, Attacker, KickReaction, Data.TimeUntilHit or 0)
			return
		end

		if not HitService:IsInFront(Attacker, Fighter) then
			return
		end
		if not Data.DodgeOnly and workspace:GetServerTimeNow() < Fight.RecoveryGuardUntil and Validate:CanBlock(Fighter)
			and EnemyReactionService:Parry(Fighter) then
			Fight.RecoveryGuardUntil = 0
			return
		end
		if Rolls:NextNumber() < 0.18 then
			EnemyReactionService:Dodge(Fighter)
			if Fighter:GetAttribute("Rolling") then
				return
			end
		end
		if not Data.DodgeOnly and Validate:CanBlock(Fighter) then
			EnemyReactionService:Defend(Fighter)
		end
	end)
end

local function TryWeaponAction(Fighter: Model, Opponent: Model, Distance: number): boolean
	local Guarding = Opponent:GetAttribute("Blocking")
	if Distance <= KickRange and (Guarding or Rolls:NextNumber() < 0.23) and Validate:CanKick(Fighter) then
		KickService:Kick(Fighter)
		return true
	end

	if (Guarding or Rolls:NextNumber() < 0.18) and Validate:CanStrongAttack(Fighter) then
		WeaponService:WeaponInput(Fighter, "StrongAttack", { RootCFrame = Fighter:GetPivot() })
		return true
	end
	if Validate:CanAttack(Fighter) then
		WeaponService:WeaponInput(Fighter, "Attack", { RootCFrame = Fighter:GetPivot() })
		return true
	end
	return false
end

local function HasDrawnSword(Character: Model): boolean
	return Character:GetAttribute("WeaponType") == "Katana" and Character:GetAttribute("WeaponEquipped") == true
end

local function CanBeginDuel(Fighter: Model, PlayerCharacter: Model, FighterRoot: BasePart, PlayerRoot: BasePart): boolean
	if not HasDrawnSword(PlayerCharacter) or (PlayerRoot.Position - FighterRoot.Position).Magnitude > ReadyRange then
		return false
	end
	local Params = RaycastParams.new()
	Params.RespectCanCollide = true
	Params.FilterDescendantsInstances = { Fighter, PlayerCharacter }
	return HitboxService:LayerRaycast(Fighter, FighterRoot.Position, PlayerRoot.Position - FighterRoot.Position, Params) == nil
end

local function RunFight(Fight: Fight, Humanoid: Humanoid)
	local Fighter = Humanoid.Parent :: Model
	local Character = Fight.Character
	local NextAttack = 0
	local Deadline = 0
	local NextTechnique = 0
	local NextSkill = 1
	local Elapsed = 0

	Fight.Update = RunService.Heartbeat:Connect(function(Delta: number)
		Elapsed += Delta
		if Elapsed < 0.15 then
			return
		end
		Elapsed = 0

		local FighterRoot, PlayerRoot = Fighter.PrimaryPart, Character.PrimaryPart
		if not FighterRoot or not PlayerRoot or not Fighter:IsDescendantOf(workspace) or not Character:IsDescendantOf(workspace)
			or Fight.Player.Character ~= Character or Character:GetAttribute("Died") or Fighter:GetAttribute("Died") then
			Cleanup(Fight)
			return
		end
		if Fight.Outcome then
			return
		end

		local Now = workspace:GetServerTimeNow()
		local Offset = PlayerRoot.Position - FighterRoot.Position
		local Distance = Offset.Magnitude
		if Distance >= LeaveRange then
			Cleanup(Fight)
			AlertService:AlertPlayer(Fight.Player, "You went too far from Yagyu. The duel was canceled.", "Warn")
			return
		end
		if Character:GetAttribute("Downed") then
			SetOutcome(Fight, "Lost")
			return
		end
		if Fight.Phase == "Waiting" and CanBeginDuel(Fighter, Character, FighterRoot, PlayerRoot) then
			Fight.Phase = "Fighting"
			NpcRoutineService:SetAnimation(Fighter, "Dueling")
			Fighter:AddTag("Boss")
			ValuesService:RestoreCombatResources(Character)
			InCombatService:SetInCombat(Character, true, Fighter)
			NextAttack = Now + 1
			NextTechnique = Now + 3
			Deadline = Now + DuelTimeout
		end
		if Fight.Phase ~= "Fighting" then
			return
		end
		if Now >= Deadline then
			SetOutcome(Fight, "Lost")
			return
		end

		if FighterRoot.Anchored or IsCommitted(Fighter) or Fighter:GetAttribute("Ragdoll")
			or Fighter:GetAttribute("Blocking") or Fighter:GetAttribute("Clashed") or Fighter:GetAttribute("BeenHitted")
			or Fighter:GetAttribute("PostureBreak") or Fighter:GetAttribute("HeavyDeflect") then
			return
		end
		if Distance > AttackRange then
			Humanoid:MoveTo(PlayerRoot.Position)
			return
		end
		Humanoid:Move(Vector3.zero)
		local Direction = Offset * Vector3.new(1, 0, 1)
		if Direction.Magnitude < 0.01 then
			return
		end
		if FighterRoot.CFrame.LookVector:Dot(Direction.Unit) < 0.995 then
			Fighter:PivotTo(CFrame.lookAlong(FighterRoot.Position, Direction) * FighterRoot.CFrame:ToObjectSpace(Fighter:GetPivot()))
		end
		if Now < Fight.RecoveryGuardUntil then
			return
		end
		local CounterStarted = CombatTurnService:TryParryCounter(Fighter, Character, AttackRange)
		if CounterStarted ~= nil then
			if CounterStarted then
				NextAttack = Now + WeaponAttackInterval
			end
			return
		end
		if Now < NextAttack then
			return
		end

		if Now >= NextTechnique then
			local Skill = Lessons[NextSkill].Item
			DebounceService:RemoveDebounce(Fighter, Skill .. "Debounce")
			if SkillService:UseSkill(Fighter, Skill, { InputState = Enum.UserInputState.Begin, MousePosition = PlayerRoot.Position }) then
				NextSkill = NextSkill % Fight.Lesson + 1
				NextTechnique = Now + SkillInterval
				NextAttack = Now + 1.2
				return
			end
		end
		if TryWeaponAction(Fighter, Character, Distance) then
			NextAttack = Now + WeaponAttackInterval
		end
	end)
end

local function IsReady(Player: Player, Character: Model, Teacher: Model): boolean
	return Player.Parent == Players and Player.Character == Character and CanTalkToTeacher(Player, Teacher)
		and Character:IsDescendantOf(workspace) and Character.PrimaryPart ~= nil and not Character.PrimaryPart.Anchored
		and (Teacher:GetPivot().Position - Character:GetPivot().Position).Magnitude <= 12
		and not Player:GetAttribute("InCombat") and not Player:GetAttribute("InDojo")
		and not Character:GetAttribute("Died") and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Mounted")
end

local function PrepareFighter(Fight: Fight, StartFrame: CFrame): Model
	local Fighter = assert(MobService:CreateMob("Default", "YagyuTraining", Fight.Layer), "Missing Yagyu sparring rig") :: Model
	Fight.Fighter = Fighter
	assert(Fighter.PrimaryPart, "Yagyu's sparring rig needs a root")
	Fighter.Name = "Yagyu"
	Fighter:SetAttribute("DisplayName", "Yagyu")
	Fighter:SetAttribute("NoRewards", true)
	Fighter:SetAttribute("AssignedTargetAI", true)
	Fighter:SetAttribute("DisableNpcRoutine", true)
	Fighter:SetAttribute("YagyuTrainingFighter", true)
	Fighter:SetAttribute("HitStunSeconds", HitStunSeconds)
	Fighter:SetAttribute("Lifes", 1)
	Fighter:SetAttribute("TotalLifes", 1)
	Fighter:SetAttribute("HideName", false)
	Fighter:SetAttribute("InCombat", true)
	local Target = Instance.new("ObjectValue")
	Target.Name = "RoninTarget"
	Target.Value = Fight.Character
	Target.Parent = Fighter
	AIService:PrepareMob(Fighter)
	BindDefense(Fight, Fighter)
	Fighter:PivotTo(StartFrame)
	return Fighter
end

local function PrepareDuel(Fight: Fight, Fighter: Model, Humanoid: Humanoid, MeditationStop: CFrame)
	local Root = Fighter.PrimaryPart
	if not Root then
		Cleanup(Fight)
		return
	end

	local function IsPreparing(): boolean
		return Fights[Fight.Player] == Fight and not Fight.Outcome and Fighter:IsDescendantOf(workspace)
	end

	local Offset = (Root.Position - MeditationStop.Position) * Vector3.new(1, 0, 1)
	local NeedsWalk = Offset.Magnitude > MarkerTolerance
	Root.Anchored = true
	NpcRoutineService:SetAnimation(Fighter, "StandingUp", StandAnimation.AnimationId, false, -1)
	if NeedsWalk then
		NpcSpeechService:Say(Fighter, "Follow me. We'll spar where I meditate.", nil, true)
	end
	task.wait(StandDuration)
	if not IsPreparing() then
		return
	end
	Root.Anchored = false

	if NeedsWalk then
		NpcRoutineService:SetAnimation(Fighter, "Walking")
		local Paths = NpcPathService:GetPathsFolder()
		local Reached = Paths and NpcPathService:WalkTo(Fighter, Paths, MeditationStop.Position)
		if IsPreparing() and not Reached then
			Reached = NpcPathService:WalkToPosition(Fighter, MeditationStop.Position, IsPreparing)
		end
		if not IsPreparing() then
			return
		end
		if not Reached then
			Cleanup(Fight)
			AlertService:AlertPlayer(Fight.Player, "Yagyu couldn't reach his meditation spot. Talk to him to try again.", "Warn")
			return
		end
	end

	Humanoid:Move(Vector3.zero)
	local Forward = MeditationStop.LookVector * Vector3.new(1, 0, 1)
	Fighter:PivotTo(CFrame.lookAlong(Root.Position, Forward) * Root.CFrame:ToObjectSpace(Fighter:GetPivot()))
	NpcRoutineService:SetAnimation(Fighter, "DrawingSword", DrawAnimation.AnimationId, false)
	task.wait(DrawDuration)
	if not IsPreparing() then
		return
	end

	WeaponService:Equip(Fighter, true)
	assert(Fighter:GetAttribute("WeaponEquipped"), "Yagyu could not draw his sword")
	NpcRoutineService:SetAnimation(Fighter, "WaitingForDuel")
	local Line = if HasDrawnSword(Fight.Character) then "Come closer when you're ready."
		else "Draw your sword when you're ready."
	NpcSpeechService:Say(Fighter, Line, LeaveRange, true)
	Fight.Phase = "Waiting"
end

function YagyuTrainingService:StartLesson(Player: Player, Teacher: Model, Lesson: number)
	local Character, Progress = Player.Character, GetProgress(Player)
	if not Progress or Progress.RewardPending or Progress.Completed + 1 ~= Lesson or not Lessons[Lesson] or Fights[Player] then
		return
	end
	if not Character or not IsReady(Player, Character, Teacher) then
		AlertService:AlertPlayer(Player, "You cannot start Yagyu's lesson right now.", "Error")
		return
	end
	if not Progress.Paid and not TetsuService:HaveTetsu(Player, Tuition) then
		AlertService:AlertPlayer(Player, "You need 1200 Tetsu to train with Yagyu.", "Error")
		return
	end
	local MeditationStop = NpcRoutineService:GetActivityStop(Teacher, "Meditating")
	if not MeditationStop then
		AlertService:AlertPlayer(Player, "You cannot start Yagyu's lesson right now.", "Error")
		return
	end

	local Fight: Fight = {
		Player = Player,
		Character = Character,
		Layer = LayerService:CreateLayer("Yagyu Training"),
		Lesson = Lesson,
		PlayerDamageScale = 1,
		RecoveryGuardUntil = 0,
		Phase = "Preparing",
	}
	Fights[Player] = Fight
	local Success, Failure = pcall(function()
		local Fighter = PrepareFighter(Fight, Teacher:GetPivot())
		local Humanoid = assert(Fighter:FindFirstChildWhichIsA("Humanoid"), "Yagyu needs a Humanoid")
		if Fights[Player] ~= Fight or not IsReady(Player, Character, Teacher) or GetProgress(Player) ~= Progress then
			return
		end

		local PlayerMaxHealth = Character:GetAttribute("MaxHealth") :: number
		local FighterMaxHealth = PlayerMaxHealth * HealthMultiplier
		local BaseDamage = StanceService:GetStance("Beginner").BaseDamage
		local WeaponDamage = ValuesService:GetWeaponDamage(Character, "Right")
		local Strength = DamageService:GetMultiplierTotalFromEquipments(Character, "WeaponStrength") / 100
		Fight.PlayerDamageScale = PlayerMaxHealth / ReferenceHealth * BaseDamage / math.max(BaseDamage, WeaponDamage * (1 + Strength))
		Fighter:SetAttribute("OutgoingDamageMultiplier", PlayerMaxHealth / ReferenceHealth)
		Fighter:SetAttribute("MaxHealth", FighterMaxHealth)
		Fighter:SetAttribute("Health", FighterMaxHealth)

		assert(LayerService:HideSharedEntityForLayer(Teacher, Fight.Layer))
		Fight.Return = {
			Health = Character:GetAttribute("Health") :: number,
			Stamina = Character:GetAttribute("Stamina") :: number,
			Posture = Character:GetAttribute("Posture") :: number,
			ForceField = Character:GetAttribute("ForceField") == true,
		}
		assert(LayerService:SetLayer(Player, Fight.Layer))
		if not Progress.Paid then
			if not TetsuService:RemoveTetsu(Player, Tuition) then
				AlertService:AlertPlayer(Player, "You need 1200 Tetsu to train with Yagyu.", "Error")
				return
			end
			Progress.Paid = true
			DataService:Checkpoint(Player)
		end

		Player:SetAttribute("InDojo", true)
		if Fight.Return.ForceField then
			CharacterService:EnableForceField(Character, false)
		end
		Combatants[Character], Combatants[Fighter] = Fight, Fight
		Fighter.Parent = workspace.Entity
		RunFight(Fight, Humanoid)
		task.spawn(function()
			local Prepared, PreparationFailure = pcall(PrepareDuel, Fight, Fighter, Humanoid, MeditationStop)
			if not Prepared and Fights[Player] == Fight then
				warn("[YagyuTrainingService]", PreparationFailure)
				Cleanup(Fight)
				AlertService:AlertPlayer(Player, "You cannot start Yagyu's lesson right now.", "Error")
			end
		end)
	end)
	if not Success then
		warn("[YagyuTrainingService]", Failure)
		if Player.Parent == Players then
			AlertService:AlertPlayer(Player, "You cannot start Yagyu's lesson right now.", "Error")
		end
	end
	if not Fight.Update then
		Cleanup(Fight)
	end
end

function YagyuTrainingService.KnitInit()
	AIService = Knit.GetService("AIService")
	AlertService = Knit.GetService("AlertService")
	CharacterService = Knit.GetService("CharacterService")
	CombatTurnService = Knit.GetService("CombatTurnService")
	DamageService = Knit.GetService("DamageService")
	DataService = Knit.GetService("DataService")
	DebounceService = Knit.GetService("DebounceService")
	DialogService = Knit.GetService("DialogService")
	EnemyReactionService = Knit.GetService("EnemyReactionService")
	HitboxService = Knit.GetService("HitboxService")
	HitService = Knit.GetService("HitService")
	InCombatService = Knit.GetService("InCombatService")
	InventoryService = Knit.GetService("InventoryService")
	ItemService = Knit.GetService("ItemService")
	KickService = Knit.GetService("KickService")
	LayerService = Knit.GetService("LayerService")
	MobService = Knit.GetService("MobService")
	NpcPathService = Knit.GetService("NpcPathService")
	NpcRoutineService = Knit.GetService("NpcRoutineService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	PostureService = Knit.GetService("PostureService")
	SkillService = Knit.GetService("SkillService")
	SkillTreeService = Knit.GetService("SkillTreeService")
	StanceService = Knit.GetService("StanceService")
	TetsuService = Knit.GetService("TetsuService")
	ValuesService = Knit.GetService("ValuesService")
	WeaponService = Knit.GetService("WeaponService")
end

function YagyuTrainingService.KnitStart()
	Players.PlayerRemoving:Connect(function(Player: Player)
		local Fight = Fights[Player]
		if Fight then
			Cleanup(Fight)
		end
	end)
	LayerService:OnLayerChanged(function(Subject: Instance, OldLayer: number?, NewLayer: number?)
		local Fight = if Subject:IsA("Player") then Fights[Subject] else nil
		if Fight and Fight.Layer == OldLayer and Fight.Layer ~= NewLayer then
			task.defer(Cleanup, Fight)
		end
	end)
end

return YagyuTrainingService
