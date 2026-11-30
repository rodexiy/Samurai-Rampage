local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local DamagedAnimationController = Knit.CreateController({ Name = "DamagedAnimationController" })
local Player = Players.LocalPlayer

local HEALTH_THRESHOLD = 0.30
local FADE_TIME = 0.15
local BlockingAttributes = { "WeaponEquipped", "BowEquipped", "Died", "Downed", "Ragdoll", "RagdollRecoveryId" }

local Animation = Instance.new("Animation")
Animation.Name = "Damaged"
Animation.AnimationId = "rbxassetid://103885487113083"

local BoundCharacter: Model?
local Track: AnimationTrack?
local Connections: { RBXScriptConnection } = {}

local function ShouldPlay(Character: Model): boolean
	local Health = Character:GetAttribute("Health")
	local MaxHealth = Character:GetAttribute("MaxHealth")
	if typeof(Health) ~= "number" or typeof(MaxHealth) ~= "number" or Health <= 0 or Health > MaxHealth * HEALTH_THRESHOLD then
		return false
	end

	for _, Attribute in BlockingAttributes do
		if Character:GetAttribute(Attribute) then
			return false
		end
	end

	return Character:IsDescendantOf(workspace)
end

local function UnbindCharacter(Character: Model)
	if BoundCharacter ~= Character then
		return
	end

	BoundCharacter = nil
	for _, Connection in Connections do
		Connection:Disconnect()
	end
	table.clear(Connections)

	if Track then
		Track:Stop(0)
		Track:Destroy()
		Track = nil
	end
end

local function BindCharacter(Character: Model)
	if BoundCharacter then
		UnbindCharacter(BoundCharacter)
	end
	BoundCharacter = Character

	local function Refresh()
		if BoundCharacter ~= Character then
			return
		end

		if not ShouldPlay(Character) then
			if Track and Track.IsPlaying then
				Track:Stop(FADE_TIME)
			end
			return
		end

		if not Track then
			local Humanoid = Character:FindFirstChildWhichIsA("Humanoid")
			local Animator = Humanoid and Humanoid:FindFirstChildWhichIsA("Animator")
			if not Animator then
				return
			end

			local DamagedTrack = Animator:LoadAnimation(Animation)
			DamagedTrack.Name = Animation.Name
			DamagedTrack.Looped = true
			DamagedTrack.Priority = Enum.AnimationPriority.Idle
			Track = DamagedTrack
		end

		if not Track.IsPlaying then
			Track:Play(FADE_TIME)
		end
	end

	local function ScheduleRefresh()
		-- Let the ragdoll controller release the Animator before playback resumes.
		task.defer(Refresh)
	end

	for _, Attribute in BlockingAttributes do
		table.insert(Connections, Character:GetAttributeChangedSignal(Attribute):Connect(ScheduleRefresh))
	end
	table.insert(Connections, Character:GetAttributeChangedSignal("Health"):Connect(ScheduleRefresh))
	table.insert(Connections, Character:GetAttributeChangedSignal("MaxHealth"):Connect(ScheduleRefresh))
	table.insert(Connections, Character.AncestryChanged:Connect(ScheduleRefresh))
	table.insert(Connections, Character.DescendantAdded:Connect(function(Descendant: Instance)
		if Descendant:IsA("Animator") then
			ScheduleRefresh()
		end
	end))
	ScheduleRefresh()
end

function DamagedAnimationController.KnitStart()
	Player.CharacterAdded:Connect(BindCharacter)
	Player.CharacterRemoving:Connect(UnbindCharacter)
	if Player.Character then
		BindCharacter(Player.Character)
	end
end

return DamagedAnimationController
