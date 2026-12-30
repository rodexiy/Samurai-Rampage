-- The engine groups the skinned meshes of a model without a Humanoid by where they are in the map, and
-- rebuilds those groups as they move. On a slow device the mesh stays frozen in place meanwhile.
-- An inert Humanoid next to the meshes keeps them in a group of their own. Create it on clients only, so
-- the server never takes the model for a character.
-- Parent is the model that holds the bones too: meshes in a model of their own never bend. The Humanoid
-- takes the Animator and replaces the AnimationController: with both in the model, no animation advances.
return function(Parent: Model, Controller: AnimationController, Animator: Animator): Humanoid
	local Humanoid = Instance.new("Humanoid")
	Humanoid.EvaluateStateMachine = false
	Humanoid.RequiresNeck = false
	Humanoid.BreakJointsOnDeath = false
	Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	Humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	Humanoid.Parent = Parent
	Animator.Parent = Humanoid
	Controller:Destroy()

	return Humanoid
end
