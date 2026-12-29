local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Types = require(ServerStorage.Services.Services.NpcRoutines.Types)

-- The pickaxe's swing fits the hammer he already holds. SmithController plays the blow on the client.
local Animations = ReplicatedStorage.Assets.Tools.Pickaxe.Animations
local Raised = Animations.Idle :: Animation
local Strike = Animations.Activated :: Animation

local StrikeSeconds = 0.67
local RaiseSeconds = NumberRange.new(0.45, 0.7)
local StrikesPerHeat = NumberRange.new(7, 13)
-- Looking the iron over while it heats up again.
local RestSeconds = NumberRange.new(4, 8)

local Rolls = Random.new()

local function StrikeIron(Context: Types.Work)
	for _ = 1, Rolls:NextInteger(StrikesPerHeat.Min, StrikesPerHeat.Max) do
		Context.Animate("Forging", Strike.AnimationId, false)
		task.wait(StrikeSeconds)
		if not Context.IsCurrent() then
			return
		end

		Context.Animate("Forging", Raised.AnimationId)
		task.wait(Rolls:NextNumber(RaiseSeconds.Min, RaiseSeconds.Max))
		if not Context.IsCurrent() then
			return
		end
	end
end

local function Forge(Context: Types.Work)
	-- Back to the anvil, wherever a talk had him turned.
	Context.Character:PivotTo(Context.Stop)
	while Context.IsCurrent() do
		StrikeIron(Context)
		if Context.IsCurrent() then
			Context.Animate("Idle")
			task.wait(Rolls:NextNumber(RestSeconds.Min, RestSeconds.Max))
		end
	end
end

local Definition: Types.Definition = {
	ModelNames = { "Kotetsu" },
	Stages = {
		{ Minute = 0, Activity = "Forging", Work = Forge },
	},
}

return Definition
