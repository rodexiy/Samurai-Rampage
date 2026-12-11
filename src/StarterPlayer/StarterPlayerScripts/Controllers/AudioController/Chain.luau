-- Builds an audio chain with Roblox's audio API: AudioPlayer -> effects -> target, joined by Wires.
local Chain = {}

export type Effect = { ClassName: string, Properties: { [string]: any }? }
export type Nodes = {
	Player: AudioPlayer,
	-- Effect instances by class name, so their settings can be changed later.
	Effects: { [string]: Instance },
}

local function Wire(Source: Instance, Target: Instance, Parent: Instance)
	local Connection = Instance.new("Wire")
	Connection.SourceInstance = Source
	Connection.TargetInstance = Target
	Connection.Parent = Parent
end

function Chain.SetProperties(Target: Instance, Properties: { [string]: any }?)
	for Key, Value in Properties or {} do
		(Target :: any)[Key] = Value
	end
end

-- Creates the player and effects inside Container and wires them, in order, into Target.
function Chain.Build(Effects: { Effect }, Target: Instance, Container: Instance): Nodes
	local Player = Instance.new("AudioPlayer")
	Player.Parent = Container

	local Nodes: Nodes = { Player = Player, Effects = {} }
	local Previous: Instance = Player
	for _, Effect in Effects do
		local Node = Instance.new(Effect.ClassName)
		Chain.SetProperties(Node, Effect.Properties)
		Node.Parent = Container
		Nodes.Effects[Effect.ClassName] = Node
		Wire(Previous, Node, Container)
		Previous = Node
	end

	Wire(Previous, Target, Container)

	return Nodes
end

-- Copies new settings onto effects built earlier with the same classes.
function Chain.UpdateEffects(Nodes: Nodes, Effects: { Effect })
	for _, Effect in Effects do
		local Node = Nodes.Effects[Effect.ClassName]
		if Node then
			Chain.SetProperties(Node, Effect.Properties)
		end
	end
end

-- Plays as soon as the asset has loaded. Gives up after Timeout seconds. Returns a function
-- that cancels the play if it hasn't started yet.
function Chain.PlayWhenReady(Player: AudioPlayer, Timeout: number, TimePosition: number?): () -> ()
	local function Start()
		if TimePosition then
			Player.TimePosition = TimePosition
		end
		Player:Play()
	end

	if Player.IsReady then
		Start()
		return function() end
	end

	local Connection: RBXScriptConnection
	Connection = Player:GetPropertyChangedSignal("IsReady"):Connect(function()
		if Player.IsReady then
			Connection:Disconnect()
			Start()
		end
	end)
	task.delay(Timeout, function()
		Connection:Disconnect()
	end)

	return function()
		Connection:Disconnect()
	end
end

return Chain
