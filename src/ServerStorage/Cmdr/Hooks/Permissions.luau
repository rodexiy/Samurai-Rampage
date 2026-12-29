local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CommandPermissions = require(ReplicatedStorage.Shared.CommandPermissions)

type Context = {
	Name: string,
	Executor: Player?,
	Arguments: { { GetValue: (any) -> any } },
}

local function IsOtherPlayer(Value: any, Executor: Player): boolean
	return typeof(Value) == "Instance" and Value:IsA("Player") and Value ~= Executor
end

local function TargetsOthers(Context: Context, Executor: Player): boolean
	for _, Argument in Context.Arguments do
		local Value = Argument:GetValue()
		for _, Item in if typeof(Value) == "table" then Value else { Value } do
			if IsOtherPlayer(Item, Executor) then
				return true
			end
		end
	end

	return false
end

-- Runs on the client and again on the server, which has the last word.
return function(Registry: any)
	Registry:RegisterHook("BeforeRun", function(Context: Context): string?
		local Executor = Context.Executor
		local Access = if Executor then CommandPermissions.GetAccess(Executor) else nil
		if Access == "Admin" then
			return nil
		end

		if not Executor or Access ~= "Tester" or not CommandPermissions.IsTesterCommand(Context.Name) then
			return "You don't have permission to run this command."
		end

		if TargetsOthers(Context, Executor) then
			return "Testers can only use this command on themselves."
		end

		return nil
	end)
end
