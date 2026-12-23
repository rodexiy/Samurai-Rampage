export type Requirement = { Name: string, Amount: number }
export type Upgrade = { Name: string, Requirements: { Requirement } }
export type State = { Tier: number, Counts: { [string]: number }, Revision: number }

local BackpackUpgradeConfig = {}

BackpackUpgradeConfig.MaxTier = 3
BackpackUpgradeConfig.Upgrades = {
	[2] = {
		Name = "Makeshift Bag",
		Requirements = {
			{ Name = "Cloth", Amount = 10 },
			{ Name = "Leather", Amount = 3 },
			{ Name = "StrongRope", Amount = 2 },
		},
	},
	[3] = {
		Name = "Reinforced Bag",
		Requirements = {
			{ Name = "Cloth", Amount = 30 },
			{ Name = "ReinforcedLeather", Amount = 10 },
			{ Name = "StrongRope", Amount = 10 },
			{ Name = "ReinforcedBagBlueprint", Amount = 1 },
		},
	},
} :: { [number]: Upgrade }

function BackpackUpgradeConfig.CanUpgrade(State: State): boolean
	local Upgrade = BackpackUpgradeConfig.Upgrades[State.Tier + 1]
	if not Upgrade then
		return false
	end

	for _, Requirement in Upgrade.Requirements do
		if (State.Counts[Requirement.Name] or 0) < Requirement.Amount then
			return false
		end
	end

	return true
end

return BackpackUpgradeConfig
