local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Village guard. Post guards hold a post for a while and then move to the post that has been empty
-- the longest; patrollers walk the streets. Either one drops its duty to hunt an attacker it has
-- heard about through CrimeService, and goes back to it once the attacker is gone or lost.
-- A ronin (Kind = "Ronin" in its config) walks the streets and fights the same way, for itself; one that
-- camps (GuardRole "Camp", RoninCampService) stays where it spawned.
local Guard = {}

type Duty = {
	PostSeconds: NumberRange,
	WalkSpeed: NumberRange,
	RunSpeed: NumberRange,
	MinTripDistance: number,
	RestSeconds: NumberRange,
	ActiveDistance: number,
	RetrySeconds: number,
	LaneSpread: NumberRange,
	SightDistance: number,
	SearchSeconds: number,
}

local DefaultDuty: Duty = {
	PostSeconds = NumberRange.new(60, 120),
	WalkSpeed = NumberRange.new(8, 10),
	RunSpeed = NumberRange.new(18, 21),
	MinTripDistance = 180,
	RestSeconds = NumberRange.new(4, 10),
	ActiveDistance = 450,
	RetrySeconds = 3,
	LaneSpread = NumberRange.new(-0.2, 0.85),
	SightDistance = 60,
	SearchSeconds = 20,
}

local InactiveCheckSeconds = 5
local SpotCheckSeconds = 0.3
local LostCheckSeconds = 0.5
local ArriveDistance = 3
local LookDistance = 10

local Character: Model
local Humanoid: Humanoid
local Root: BasePart
local Align: AlignOrientation
local Paths: Folder
local Posts: Folder? = nil
local Role = "Patrol"
local Kind = "Guard"
local Duty: Duty = DefaultDuty
local Config: { [string]: any } = {}
local Actions: { [string]: any } = {}
local CombatAnimations: any

local AnimationService
local CombatStanceService
local CombatTurnService
local CrimeService
local DashSlashService
local EnemyReactionService
local FinderService
local GuardPostService
local MovementService
local NpcCrowdService
local NpcChatterService
local NpcPathService
local NpcSpeechService
local NpcTemperService
local PostureService
local RenderService
local SkillService
local ThreatService
local WeaponService

local Rolls = Random.new()
local Revision = 0
local Target: Model? = nil
local BoundTarget: Model? = nil
local Attacking = false
local TargetConnections: { RBXScriptConnection } = {}
local OnWatch: BasePart? = nil
local PatrolGoal: Vector3? = nil

local DoDuty: (Expected: number) -> ()
local Respond: (Attacker: Model) -> ()

local function Flat(Offset: Vector3): Vector3
	return Vector3.new(Offset.X, 0, Offset.Z)
end

local function IsCurrent(Expected: number): boolean
	return Revision == Expected and script:GetAttribute("Enabled") == true
		and Character:IsDescendantOf(workspace) and not Character:GetAttribute("Died")
end

local function CanMove(): boolean
	return not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Downed")
		and not Character:GetAttribute("Clashed")
end

local function IsAlive(Other: Model): boolean
	return Other:IsDescendantOf(workspace) and not Other:GetAttribute("Died")
end

local function IsAt(Position: Vector3): boolean
	return Flat(Root.Position - Position).Magnitude <= ArriveDistance
end

local function StopWalking()
	NpcCrowdService:Cancel(Character)
	NpcPathService:Cancel(Character)
end

-- Off the road to the nearest street, along the streets with the crowd, then off the road again
-- to spots like posts or the place a crime was seen.
local function GoTo(Goal: Vector3, Run: boolean): boolean
	Align.Enabled = false

	local Exit = NpcPathService:GetNearestAreaPoint(Paths, Root.Position)
	if Exit and not IsAt(Exit) and not NpcPathService:WalkToPosition(Character, Exit, nil, Run) then
		return false
	end

	local Entry = NpcPathService:GetNearestAreaPoint(Paths, Goal) or Goal
	local Lane = Rolls:NextNumber(Duty.LaneSpread.Min, Duty.LaneSpread.Max)
	if not IsAt(Entry) and not NpcCrowdService:WalkTo(Character, Paths, Entry, Run, Lane) then
		return false
	end

	if IsAt(Goal) then
		return true
	end

	return NpcPathService:WalkToPosition(Character, Goal, nil, Run)
end

local function FaceAlong(Direction: Vector3)
	local Facing = Flat(Direction)
	if Facing.Magnitude < 0.05 then
		return
	end

	Align.LookAtPosition = Root.Position + Facing.Unit * LookDistance
	Align.Enabled = true
end

local function Patrol(Expected: number)
	local Reached = false
	if CanMove() then
		local Goal = PatrolGoal or NpcPathService:GetRandomPoint(Paths, Root.Position, Duty.MinTripDistance)
		if Goal then
			if Kind == "Ronin" then
				PatrolGoal = Goal
			end
			Reached = GoTo(Goal, false)
		end
	end

	if not IsCurrent(Expected) then
		return
	end

	if Reached then
		PatrolGoal = nil
	end
	local Pause = if Reached then Rolls:NextNumber(Duty.RestSeconds.Min, Duty.RestSeconds.Max) else Duty.RetrySeconds
	task.delay(Pause, DoDuty, Expected)
end

local function StandWatch(Post: BasePart, Expected: number)
	OnWatch = Post
	FaceAlong(Post.CFrame.LookVector)
	task.delay(Rolls:NextNumber(Duty.PostSeconds.Min, Duty.PostSeconds.Max), DoDuty, Expected)
end

-- Stands on the post it already holds (it spawned there or just walked there), otherwise claims
-- the post that has been empty the longest and walks to it. With every post taken it patrols.
local function KeepPost(Expected: number)
	local Held = GuardPostService:GetPost(Character)
	if Held and Held ~= OnWatch and IsAt(Held.Position) then
		StandWatch(Held, Expected)
		return
	end

	local Post = if Posts then GuardPostService:Claim(Character, Posts, Root.Position) else nil
	OnWatch = nil
	if not Post then
		Patrol(Expected)
		return
	end

	local Reached = CanMove() and GoTo(Post.Position, false)
	if not IsCurrent(Expected) then
		return
	end

	if Reached then
		StandWatch(Post, Expected)
	else
		GuardPostService:Release(Character)
		task.delay(Duty.RetrySeconds, DoDuty, Expected)
	end
end

-- Stands at its camp, walking back to it first when something led it away.
local function KeepCamp(Expected: number)
	local Camp = Character:GetAttribute("SpawnCFrame") :: CFrame
	local Reached = IsAt(Camp.Position) or (CanMove() and NpcPathService:WalkToPosition(Character, Camp.Position))
	if not IsCurrent(Expected) then
		return
	end

	if Reached then
		FaceAlong(Camp.LookVector)
	else
		task.delay(Duty.RetrySeconds, DoDuty, Expected)
	end
end

function DoDuty(Expected: number)
	if not IsCurrent(Expected) or Target then
		return
	end

	-- Talking to a player or dealing with one: duty waits until that is over.
	if Character:GetAttribute("Chatting") then
		Character:GetAttributeChangedSignal("Chatting"):Once(function()
			task.delay(1, DoDuty, Expected)
		end)
		return
	end

	if not NpcPathService:IsPlayerNearAreas(Paths, Duty.ActiveDistance) then
		task.delay(InactiveCheckSeconds, DoDuty, Expected)
		return
	end

	if Role == "Camp" then
		KeepCamp(Expected)
	elseif Role == "Post" then
		KeepPost(Expected)
	else
		Patrol(Expected)
	end
end

local function Restart()
	Revision += 1
	StopWalking()

	if script:GetAttribute("Enabled") and not Target then
		task.defer(DoDuty, Revision)
	end
end

local function UnbindTarget()
	MovementService:SetNpcRunning(Character, false)
	if not BoundTarget then
		return
	end

	for Index, Connection in TargetConnections do
		Connection:Disconnect()
		TargetConnections[Index] = nil
	end

	Humanoid:MoveTo(Root.Position)
	Align.Enabled = false
	BoundTarget = nil
end

local function Roll()
	local Direction = if Rolls:NextInteger(1, 2) == 1 then "Left" else "Right"
	Direction = if Rolls:NextInteger(1, 2) == 1 then Direction else "Backward"
	Actions.Roll:Roll(Direction)
end

local function LookAtTarget()
	if not Target or not CanMove() then
		return
	end

	local Pivot = Target:GetPivot()
	Character:SetAttribute("MousePosition", Pivot.Position)
	Align.LookAtPosition = Vector3.new(Pivot.Position.X, Root.Position.Y, Pivot.Position.Z)
end

-- Dodges the target's swings while it is bound.
local function OnTargetAttack(Bound: Model)
	if not Bound:GetAttribute("Attack") then
		AnimationService:StopAnimationFind(Character, "Block")
		return
	end

	task.delay(0.2, function()
		if Character:GetAttribute("PostureBreak") or Character:GetAttribute("Ragdoll")
			or Character:GetAttribute("UsingSkillCantAttack") or BoundTarget ~= Bound then
			return
		end

		local Distance = (Character:GetPivot().Position - Bound:GetPivot().Position).Magnitude
		if not Bound:GetAttribute("Attack") or Distance > Config.ActionDistance or Rolls:NextInteger(0, 100) > Config.ActionChance then
			return
		end

		if Actions.Roll and Rolls:NextInteger(0, 100) < Config.RollChance then
			Roll()
		end
	end)
end

local function BindTarget()
	if not Target or Target == BoundTarget then
		return
	end
	UnbindTarget()

	local Bound = Target
	BoundTarget = Bound

	table.insert(TargetConnections, Bound:GetAttributeChangedSignal("Attack"):Connect(function()
		OnTargetAttack(Bound)
	end))

	LookAtTarget()
	Align.Enabled = true
end

local function Block()
	if Character:GetAttribute("UsingSkillCantAttack") or not Target or Character:GetAttribute("Rolling") then
		return
	end
	if EnemyReactionService:Defend(Character) then
		return
	end

	if not AnimationService:GetAnimationFind(Character, "Block") then
		if Rolls:NextInteger(0, 100) < Config.ActionChance and Rolls:NextInteger(0, 100) < Config.DeflectChance then
			AnimationService:PlayAnimation(Character, CombatAnimations.Block)
		end
	end

	if not AnimationService:GetAnimationFind(Character, "Block") then
		return
	end

	PostureService:Block(Character, true)
	task.delay(0.2, function()
		PostureService:Block(Character, false)
	end)
end

local function TryAttack()
	if not Target or DashSlashService:TryNpcAttack(Character, Target, Config.AttackDistance) then
		return
	end

	local Distance = (Target:GetPivot().Position - Root.Position).Magnitude
	if Distance > Config.AttackDistance then
		return
	end

	if Target:GetAttribute("Downed") then
		WeaponService:WeaponInput(Character, "StrongAttack", { RootCFrame = Character:GetPivot() })
		return
	end

	if Rolls:NextInteger(1, 5) > 1 then
		if not Target:GetAttribute("PostureBreak") then
			local AttackTarget = Target
			task.wait(Rolls:NextNumber(0.1, 0.4))
			if not Character.Parent or Target ~= AttackTarget then
				return
			end
		end
		WeaponService:WeaponInput(Character, "Attack", { RootCFrame = Character:GetPivot() })
		return
	end

	if Config.Skills and Rolls:NextInteger(0, 100) <= Config.SkillChance then
		local Skill = Config.Skills[Rolls:NextInteger(1, #Config.Skills)]
		if not SkillService:UseSkill(Character, Skill) then
			return
		end
	end

	WeaponService:WeaponInput(Character, "StrongAttack", { RootCFrame = Character:GetPivot() })
end

-- Swings on its own time: the wait before a blow must not keep it from turning and moving.
local function Attack()
	if Attacking or not Target then
		return
	end

	Attacking = true
	task.spawn(function()
		CombatTurnService:Take(Character, Target, Config, TryAttack)
		Attacking = false
	end)
end

local function Fight()
	if not Target then
		return
	end
	if not Character:GetAttribute("WeaponEquipped") then
		WeaponService:Equip(Character, true)
	end

	BindTarget()
	LookAtTarget()
	CombatStanceService:Approach(Character, Target, Config.TargetOffset)
	MovementService:RunTowardTarget(Character, Target, Config.RunDistance)
	Attack()
end

-- Runs to where the attacker was last reported, stopping early if it comes into sight.
local function SearchAt(Point: Vector3, Expected: number)
	local Searching = true

	local function Watch()
		if not Searching or Revision ~= Expected then
			return
		end
		if Target and CrimeService:CanSee(Character, Target, Duty.SightDistance) then
			StopWalking()
			return
		end
		task.delay(SpotCheckSeconds, Watch)
	end

	task.delay(SpotCheckSeconds, Watch)
	GoTo(Point, true)
	Searching = false
end

local function EndHunt(Expected: number)
	if Revision ~= Expected then
		return
	end

	local Finished = Target
	Target = nil
	UnbindTarget()

	local Next = CrimeService:GetFreshestAttacker(Character, Finished)
	if Next then
		Respond(Next)
		return
	end

	WeaponService:HolsterAfterFight(Character, function(): boolean
		return Target ~= nil
	end)
	Restart()
end

-- Everyone it is after that it can see.
local function GetFoesInSight(): { Model }
	local Foes: { Model } = {}
	for _, Attacker in CrimeService:GetAttackers(Character) do
		if FinderService:IsValidTarget(Character, Attacker) and CrimeService:CanSee(Character, Attacker, Duty.SightDistance) then
			table.insert(Foes, Attacker)
		end
	end
	return Foes
end

-- Fights the target while it is in sight, turning to whoever else it is after becomes the greater threat
-- (ThreatService), otherwise searches where it was last reported, and gives
-- up once it is dead, forgotten or out of sight for SearchSeconds.
local function Hunt(Expected: number)
	local Searched: Vector3? = nil
	local LostSince: number? = nil

	while Revision == Expected and Target and IsAlive(Target) and FinderService:IsValidTarget(Character, Target)
		and CrimeService:Knows(Character, Target) do
		if CanMove() then
			Target = ThreatService:Pick(Character, Target, GetFoesInSight)
		end

		if not CanMove() then
			task.wait(LostCheckSeconds)
		elseif CrimeService:CanSee(Character, Target, Duty.SightDistance) then
			CrimeService:Spot(Character, Target)
			Searched, LostSince = nil, nil
			Fight()
			task.wait()
		else
			UnbindTarget()

			local LastKnown = CrimeService:GetLastKnown(Character, Target)
			if LastKnown and LastKnown ~= Searched then
				Searched = LastKnown
				SearchAt(LastKnown, Expected)
			else
				LostSince = LostSince or os.clock()
				if os.clock() - LostSince > Duty.SearchSeconds then
					NpcSpeechService:SayLine(Character, Kind .. "GiveUp")
					break
				end
				task.wait(LostCheckSeconds)
			end
		end
	end

	EndHunt(Expected)
end

-- A hunt keeps its target while that target is in sight, unless Hunt finds the new one a greater threat;
-- otherwise the newest alarm takes over.
function Respond(Attacker: Model)
	if Target == Attacker or not FinderService:IsValidTarget(Character, Attacker)
		or (Target and CrimeService:CanSee(Character, Target, Duty.SightDistance)) then
		return
	end

	local Hunting = Target ~= nil
	Target = Attacker
	if Hunting then
		return
	end

	Revision += 1
	NpcChatterService:Leave(Character)
	StopWalking()
	GuardPostService:Release(Character)
	OnWatch = nil
	Align.Enabled = false

	local AttackerPlayer = Players:GetPlayerFromCharacter(Attacker)
	if AttackerPlayer then
		RenderService:RenderForPlayer(AttackerPlayer, "Enemy", "Detect", { Character = Character })
	end

	task.spawn(Hunt, Revision)
end

local function OnAlarm(Alarm: { Attacker: Model })
	Respond(Alarm.Attacker)
end

-- Being hit is a crime the guard witnessed itself; CrimeService turns it into an alarm.
local function OnAttacked(Attacker: Model, Data: { Action: string?, TimeUntilHit: number?, DodgeOnly: boolean? })
	if not FinderService:IsValidTarget(Character, Attacker) then
		return
	end

	-- A player's kick is a scuffle, not a crime: NpcTemperService handles it once it lands.
	if not (Data.Action == "Kick" and NpcTemperService:IsScuffle(Character, Attacker)) then
		CrimeService:Report(Character, Attacker)
	end

	if Data.Action == "Kick" then
		EnemyReactionService:ReactToKick(Character, Attacker, Config, Data.TimeUntilHit or 0)
	elseif Data.DodgeOnly then
		if Actions.Roll and Rolls:NextInteger(0, 100) < Config.RollChance then
			Roll()
		end
	else
		Block()
	end
end

local function ConfigureActions()
	local ActionsFolder = ServerStorage.Services.MobActions
	local Wanted = Config.Actions or {}

	for Name, Action in Actions do
		if not table.find(Wanted, Name) then
			Actions[Name] = nil
			Action:Destroy()
		end
	end

	for _, Name in Wanted do
		local Template = ActionsFolder:FindFirstChild(Name)
		if Name == "Run" or not Template or script:FindFirstChild(Name) then
			continue
		end

		local Action = Template:Clone()
		Action.Parent = script
		Actions[Name] = require(Action)
	end
end

local function GetServices()
	AnimationService = Knit.GetService("AnimationService")
	CombatStanceService = Knit.GetService("CombatStanceService")
	CombatTurnService = Knit.GetService("CombatTurnService")
	CrimeService = Knit.GetService("CrimeService")
	DashSlashService = Knit.GetService("DashSlashService")
	EnemyReactionService = Knit.GetService("EnemyReactionService")
	FinderService = Knit.GetService("FinderService")
	GuardPostService = Knit.GetService("GuardPostService")
	NpcSpeechService = Knit.GetService("NpcSpeechService")
	NpcTemperService = Knit.GetService("NpcTemperService")
	NpcChatterService = Knit.GetService("NpcChatterService")
	MovementService = Knit.GetService("MovementService")
	NpcCrowdService = Knit.GetService("NpcCrowdService")
	NpcPathService = Knit.GetService("NpcPathService")
	PostureService = Knit.GetService("PostureService")
	RenderService = Knit.GetService("RenderService")
	SkillService = Knit.GetService("SkillService")
	ThreatService = Knit.GetService("ThreatService")
	WeaponService = Knit.GetService("WeaponService")
end

function Guard.Start(GuardConfig: { Lifes: { [string]: any }, Duty: Duty?, Kind: string? })
	GetServices()

	Character = script.Parent :: Model
	Humanoid = Character:FindFirstChildWhichIsA("Humanoid") :: Humanoid
	Root = Character.PrimaryPart :: BasePart
	Align = Root:FindFirstChildWhichIsA("AlignOrientation", true) :: AlignOrientation
	Duty = GuardConfig.Duty or DefaultDuty
	Role = Character:GetAttribute("GuardRole") or "Patrol"
	Kind = GuardConfig.Kind or "Guard"

	local VillageName = Character:GetAttribute("NodeLocation")
	local PathsFolder = NpcPathService:GetPathsFolder()
	local Village = PathsFolder and PathsFolder:FindFirstChild(VillageName)
	if not Village or not Village:IsA("Folder") then
		warn(string.format("[Guard] Missing NPCPaths/%s for %s", tostring(VillageName), Character.Name))
		return
	end
	Paths = Village

	local PostsName = Character:GetAttribute("GuardPosts")
	local PostsFolder = if PostsName then Village:FindFirstChild(PostsName) else nil
	Posts = if PostsFolder and PostsFolder:IsA("Folder") then PostsFolder else nil

	Config = GuardConfig.Lifes[tostring(Character:GetAttribute("Lifes"))]
	ConfigureActions()
	if Config.Defense then
		EnemyReactionService:DrawDefense(Character, Config.Defense)
	end
	Character:GetAttributeChangedSignal("Lifes"):Connect(function()
		Config = GuardConfig.Lifes[tostring(Character:GetAttribute("Lifes"))]
		ConfigureActions()
	end)
	CombatAnimations = WeaponService:GetCombatAnimationFolder(Character)

	MovementService:SetNpcSpeeds(
		Character,
		Rolls:NextNumber(Duty.WalkSpeed.Min, Duty.WalkSpeed.Max),
		Rolls:NextNumber(Duty.RunSpeed.Min, Duty.RunSpeed.Max)
	)
	Character:SetAttribute("SpawnCFrame", Character:GetPivot())

	-- Back on its feet it faces the target or the post again, never a stale direction.
	Character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		Align.Enabled = not Character:GetAttribute("Ragdoll") and BoundTarget ~= nil
		if OnWatch and not BoundTarget and not Character:GetAttribute("Ragdoll") and not Character:GetAttribute("Chatting") then
			FaceAlong(OnWatch.CFrame.LookVector)
		end
	end)

	CrimeService:Register(Character, Kind, OnAlarm)
	NpcChatterService:Register(Character, VillageName, Kind)
	-- A ronin camping by a village lives off its people: whoever takes it on commits no crime.
	if Role == "Camp" then
		CrimeService:SetOutlaw(Character, true)
	end

	-- Done talking, a post guard looks out from its post again, or walks back to it if it was led away;
	-- so does one that camps.
	Character:GetAttributeChangedSignal("Chatting"):Connect(function()
		if Character:GetAttribute("Chatting") or Target then
			return
		elseif Role == "Camp" then
			Restart()
			return
		elseif not OnWatch then
			return
		end

		if IsAt(OnWatch.Position) then
			FaceAlong(OnWatch.CFrame.LookVector)
		else
			OnWatch = nil
			Restart()
		end
	end)

	local HitboxDetected = Character:FindFirstChild("HitboxDetected")
	if HitboxDetected and HitboxDetected:IsA("BindableEvent") then
		HitboxDetected.Event:Connect(OnAttacked)
	end

	script:GetAttributeChangedSignal("Enabled"):Connect(Restart)
end

return Guard
