local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.Knit)
local KawashiriService = Knit.GetService("KawashiriService")
local QuestService = Knit.GetService("QuestService")
local ReputationService = Knit.GetService("ReputationService")
local WeatherService = Knit.GetService("WeatherService")
local Mission = QuestService:GetQuestData("ShrineOffering")
local ShipwreckCleanup = QuestService:GetQuestData("ShipwreckCleanup")

local NPC = "Kawashiri"
local FISHING = "Fishing"
local WORK_ACTIVITIES = { "MessingWithHay", "HangingLaundry" }

local HONORED_REPUTATION = 75
local DISHONORED_REPUTATION = 40
-- How often he is too lost in the ocean to answer.
local SILENCE_CHANCE = 0.4
-- How often he talks to an honored player about Takehime.
local TAKEHIME_CHANCE = 1 / 3

type Answer = { [string]: any }
type Node = { npcName: string, npcText: string, answers: { Answer } }
type Tree = { [string | number]: any }
-- What he says first. Reply is an answer only this opening has.
type Opening = { Text: string, Reply: Answer? }
-- One line of a talk that goes on for as long as the player gives its Reply.
type Step = { Text: string, Reply: string? }

local Rolls = Random.new()

local QUIET_MOMENT = "A quiet moment by the water always helps me clear my head."
local TROUBLED_YEARS = "The years grow more troubled, one after another. Be careful out there."
local THANK_EBISU = "Thank Ebisu before you cast your line."

-- Said anywhere, at any time.
local WarriorOpenings: { Opening } = {
	{ Text = "A sword does not cut a storm." },
	{ Text = "I've seen men in better armor sink faster." },
	{ Text = "A good warrior knows when not to fight." },
	{ Text = "I don't trust men who have never looked back." },
	{ Text = "The sea recognizes no titles. No crests, either." },
}

local OceanOpenings: { Opening } = {
	{ Text = "I came down to the pier to fish. If you have a rod, come and fish with me.", Reply = { text = "I'll fish with you.", nextDialog = "Ebisu" } },
	{ Text = "The ocean has a will of its own. We must respect it." },
	{ Text = "There are things in the ocean that I cannot explain." },
	{ Text = "He's still there... waiting for me.", Reply = { text = "Who is waiting for you?", nextDialog = "NoAnswer" } },
	{ Text = "The sea is calm today, like a heart that has learned to forgive." },
	{ Text = "The sea is restless today. Something weighs on it." },
	{ Text = "The sea is lonely today. It keeps coming back to the shore." },
	{ Text = THANK_EBISU },
	{ Text = TROUBLED_YEARS },
}

local ShoreOpenings: { Opening } = {
	{ Text = QUIET_MOMENT },
	{ Text = TROUBLED_YEARS },
}

for _, Opening in WarriorOpenings do
	table.insert(OceanOpenings, Opening)
	table.insert(ShoreOpenings, Opening)
end

local WorkOpenings: { Opening } = {
	{ Text = "Hold this end." },
	{ Text = "Not like that. You'll snap the rope." },
	{ Text = "A badly made net lets more fish escape than a small one." },
	{ Text = "You don't need to be strong. You need to know where to pull." },
	{ Text = "If you can't tie a knot, you shouldn't be holding a rope." },
}

local ReturnOpenings: { Opening } = {
	{ Text = "Still alive. Good sign." },
	{ Text = "You have a habit of coming back to places you shouldn't." },
	{ Text = "What was it this time?" },
	{ Text = "Hah. I thought you had found a better place to die." },
	{ Text = "You smell of the road. Or of trouble." },
}

local STRANGE_QUESTION = "Have you ever seen anything strange at sea?"
local StrangeAnswers: { Step } = {
	{ Text = "Strange fish? Every day.", Reply = "I don't mean fish." },
	{ Text = "The sea has things that were not made to be seen.", Reply = "What kind of things?" },
}
local InsistSteps: { Step } = {
	{ Text = "Young one, some questions don't get better when they are answered.", Reply = "Please, tell me." },
	{ Text = "I've lost friends to less curiosity than that.", Reply = "I won't stop asking." },
	{ Text = "Go to sleep. Tomorrow the world will still be strange." },
}

local StormReply: Answer = { text = STRANGE_QUESTION, nextDialog = "Eyes" }
local StormOpenings: { Opening } = {
	{ Text = "Don't go fishing at sea in this storm. The sea is furious today.", Reply = StormReply },
	{ Text = "Don't stare too long into the deep. The sea plays tricks, and it likes to draw in careless fishermen.", Reply = StormReply },
}

local RainComingOpenings: { Opening } = {
	{ Text = "The winds are blowing toward a storm." },
	{ Text = "The sea is uneasy, and the wind has turned. A storm is on its way." },
}

-- He cares for her like a father, but he never says so.
local ProtectReply: Answer = { text = "Why should I protect Takehime?", nextDialog = "Protect1" }
local TakehimeOpenings: { Opening } = {
	{
		Text = "If you can, look in on Takehime now and then. She lives alone, and she has been through hard things.",
		Reply = { text = "Would she want visitors?", nextDialog = "Takehime" },
	},
	{ Text = "You seem to have good principles. Do me a favor: take care of Takehime.", Reply = ProtectReply },
	{ Text = "That girl carries more weight than she should. Don't let her carry any more.", Reply = ProtectReply },
	{ Text = "If you ever have to choose between your honor and her safety... think hard before you choose.", Reply = ProtectReply },
	{ Text = "You don't have to be her guard. Just don't let her be alone when things get worse.", Reply = ProtectReply },
	{ Text = "She trusts people easily. I hope that isn't a mistake.", Reply = ProtectReply },
	{ Text = "You seem like someone she could trust. Don't waste that.", Reply = ProtectReply },
}
local ProtectSteps: { Step } = {
	{ Text = "Because someone has to.", Reply = "But why?" },
	{ Text = "She isn't as strong as she thinks.", Reply = "But why?" },
	{ Text = "I've seen good people disappear because they had no one beside them.", Reply = "But why?" },
	{ Text = "I don't need to explain my reasons to ask a favor." },
}
local WarningSteps: { Step } = {
	{ Text = "No. Not you.", Reply = "Why not me?" },
	{ Text = "I've seen what happens when you trust the wrong person.", Reply = "And if I visit her?" },
	{ Text = "Keep your distance from her.", Reply = "Are you asking me?" },
	{ Text = "I'm not asking. I'm warning you." },
}

local FishFacts = {
	"Ebisu carries a red snapper under his arm. That is why people serve it on happy days.",
	"The salmon leaves its river young and crosses the sea. Then it comes home to the same water to die.",
	"The knifejaw's teeth are joined like a beak. It cracks shells the way we crack nuts.",
	"The swordfish hunts alone and strikes with its bill. If you hook one, it will fight you to the end.",
	"Every sheephead is born female. The largest of them turns male and rules the reef.",
	"A koi can live longer than the man who feeds it.",
}

local LeaveAnswer: Answer = { text = "See you around." }
local MenuAnswer: Answer = { text = "Can I ask you something else?", nextDialog = "Menu" }
local WorkAnswer: Answer = {
	text = "Do you need a hand with anything?",
	nextDialog = "Work",
	validateAnswer = function(Player: Player): boolean
		return ShipwreckCleanup:CanAskForWork(Player)
	end,
}

-- The first active one replaces the usual talk.
local Missions = {
	{
		IsActive = function(Player: Player, _Model: Model?): boolean
			return Mission:GetStage(Player) == "Talk"
		end,
		[1] = {
			npcName = NPC,
			npcText = "I promised the shrine keeper the first catch of the day. Would you take this basket to Kawasaki Shrine? It's just up the hill.",
			answers = {
				{ text = "Where should I leave it?", nextDialog = 2 },
			},
		},
		[2] = {
			npcName = NPC,
			npcText = "Leave it by the prayer rug. While you're there, take a moment to meditate. I'll show you what to look for.",
			answers = {
				{ text = "I'll take it.", callback = function(Player: Player)
					Mission:GiveBasket(Player)
				end },
			},
		},
	},
	{
		IsActive = function(Player: Player, _Model: Model?): boolean
			return Mission:GetStage(Player) == "Return"
		end,
		[1] = {
			npcName = NPC,
			npcText = "You made the delivery! Thank you. Here's some Tetsu for the road ahead.",
			answers = {
				{ text = "Thank you, Kawashiri.", callback = function(Player: Player)
					Mission:Finish(Player)
				end },
			},
		},
	},
	{
		IsActive = function(Player: Player, Model: Model?): boolean
			return ShipwreckCleanup:CanTurnIn(Player, Model)
		end,
		[1] = {
			npcName = NPC,
			npcText = "The shore looks better already. Thank you. Here are my plans for making a fishing rod. You'll need two wood logs and five strong rope.",
			answers = {
				{ text = "Thank you, Kawashiri.", callback = function(Player: Player)
					ShipwreckCleanup:Finish(Player)
				end },
			},
		},
	},
	{
		IsActive = function(Player: Player, _Model: Model?): boolean
			return Mission:GetStage(Player) ~= nil
		end,
		[1] = {
			npcName = NPC,
			customText = function(Player: Player): string
				local Stage = Mission:GetStage(Player)
				if Stage == "Deliver" then
					return "Take the basket to the prayer rug at Kawasaki Shrine."
				elseif Stage == "Meditate" then
					return "Stand on the rug at Kawasaki Shrine and choose Meditate from the action wheel."
				end
				return "Meditate and open your Mental Realm. Build a chest there, then come back and see me."
			end,
			answers = { { text = "I'll be back." } },
		},
	},
}

local function CreateNode(Text: string, Answers: { Answer }): Node
	return { npcName = NPC, npcText = Text, answers = Answers }
end

local function CreateTopicAnswers(Reply: Answer?): { Answer }
	local Answers: { Answer } = {
		{ text = "How long have you been fishing?", nextDialog = "Years" },
		{ text = "What can you tell me about fish?", nextDialog = "Fish1" },
		{ text = "How do you tie a fishing net?", nextDialog = "Knot" },
		WorkAnswer,
		LeaveAnswer,
	}
	-- In a storm the same question gets another answer.
	if Reply ~= StormReply then
		table.insert(Answers, 3, { text = STRANGE_QUESTION, nextDialog = "Strange" })
	end
	if Reply then
		table.insert(Answers, 1, Reply)
	end
	return Answers
end

-- The steps as nodes Name1, Name2 and so on, each reached by the Reply of the one before.
local function AddSteps(Tree: Tree, Name: string, Steps: { Step }, Exits: { Answer })
	for Index, Step in Steps do
		local Answers = table.clone(Exits)
		if Step.Reply then
			table.insert(Answers, 1, { text = Step.Reply, nextDialog = Name .. Index + 1 })
		end
		Tree[Name .. Index] = CreateNode(Step.Text, Answers)
	end
end

-- One fact after another, in a new order each talk.
local function AddFishFacts(Tree: Tree)
	local Facts = table.clone(FishFacts)
	Rolls:Shuffle(Facts)

	for Index, Fact in Facts do
		Tree["Fish" .. Index] = CreateNode(Fact, {
			{ text = "Tell me about another one.", nextDialog = "Fish" .. Index % #Facts + 1 },
			MenuAnswer,
			LeaveAnswer,
		})
	end
end

local function CreateWorkNode(Exits: { Answer }): Node
	local Answers = table.clone(Exits)
	table.insert(Answers, 1, { text = "I'll clear the wreckage.", callback = function(Player: Player)
		ShipwreckCleanup:Accept(Player)
	end })
	return CreateNode(
		"I do, actually. The wreck of your boat is fouling the water and spoiling the view. Clear it away and I'll make it worth your while.",
		Answers
	)
end

local function CreateTalk(Opening: Opening): Tree
	local Strange = StrangeAnswers[Rolls:NextInteger(1, #StrangeAnswers)]
	local Tree: Tree = {
		[1] = CreateNode(Opening.Text, CreateTopicAnswers(Opening.Reply)),
		Menu = CreateNode(QUIET_MOMENT, CreateTopicAnswers()),
		Years = CreateNode(
			"Over forty years now. It's a quiet life here along the coast. Out at sea, the currents around Ganryujima make it dangerous.",
			{ { text = "Do you live alone?", nextDialog = "Family" }, MenuAnswer, LeaveAnswer }
		),
		Family = CreateNode(
			"No. I have a son named Kaigan. He spends most of his time in Mibu Village selling the fish we catch.",
			{ MenuAnswer, LeaveAnswer }
		),
		Work = CreateWorkNode({ MenuAnswer, LeaveAnswer }),
		Ebisu = CreateNode(THANK_EBISU, { MenuAnswer, LeaveAnswer }),
		NoAnswer = CreateNode("Kawashiri keeps his eyes on the water and does not answer.", { { text = "..." } }),
		Eyes = CreateNode(
			"Once, long ago, while I was fishing. Deep, piercing eyes. They have never left my mind.",
			{ { text = "What was it?", nextDialog = "Insist1" }, MenuAnswer, LeaveAnswer }
		),
		Takehime = CreateNode(
			"She won't say it, but deep down I think visits make her happy.",
			{ ProtectReply, MenuAnswer, LeaveAnswer }
		),
		Strange = CreateNode(Strange.Text, { { text = Strange.Reply, nextDialog = "Insist1" }, MenuAnswer, LeaveAnswer }),
		Knot = CreateNode(
			"Bring the cord up through the loop, pass it around behind, and tuck it under itself. That is the net knot.",
			{ { text = "And then?", nextDialog = "Mesh" }, MenuAnswer, LeaveAnswer }
		),
		Mesh = CreateNode(
			"Pull it tight before you start the next one, and keep every gap the same size. One loose knot can cost you the whole catch.",
			{ MenuAnswer, LeaveAnswer }
		),
	}
	AddFishFacts(Tree)
	AddSteps(Tree, "Insist", InsistSteps, { MenuAnswer, LeaveAnswer })
	AddSteps(Tree, "Protect", ProtectSteps, { MenuAnswer, LeaveAnswer })
	return Tree
end

local function CreateDishonoredTalk(): Tree
	local Tree: Tree = {
		[1] = CreateNode("If you came to fish, sit. If you came to talk, be quiet.", {
			{ text = "How is Takehime?", nextDialog = "Warning1" },
			WorkAnswer,
			LeaveAnswer,
		}),
		Work = CreateWorkNode({ LeaveAnswer }),
	}
	AddSteps(Tree, "Warning", WarningSteps, { LeaveAnswer })
	return Tree
end

-- For an honored player who comes back after he asked them to look after Takehime.
local function CreateThanks(): Tree
	return {
		CreateNode("She came back smiling today.", { { text = "Takehime?", nextDialog = 2 } }),
		CreateNode("It's been a long time since I've seen her like that.", { { text = "I'm glad.", nextDialog = 3 } }),
		CreateNode("Here. The fish is on me.", { { text = "Thank you, Kawashiri.", nextDialog = 4 } }),
		CreateNode("Don't get used to being thanked. But... thank you.", { LeaveAnswer }),
	}
end

local function IsHonored(Player: Player): boolean
	return ReputationService:GetReputation(Player) >= HONORED_REPUTATION
end

local function GetOpenings(Player: Player, Activity: string?, IsReturning: boolean): { Opening }
	if IsReturning then
		return ReturnOpenings
	elseif WeatherService:IsRaining() then
		return StormOpenings
	elseif WeatherService:IsRainComing() then
		return RainComingOpenings
	elseif IsHonored(Player) and Rolls:NextNumber() < TAKEHIME_CHANCE then
		KawashiriService:RememberFavor(Player)
		return TakehimeOpenings
	elseif Activity == FISHING then
		return OceanOpenings
	end

	return if table.find(WORK_ACTIVITIES, Activity) then WorkOpenings else ShoreOpenings
end

local function BuildTree(Player: Player, Model: Model?): Tree
	local IsReturning = KawashiriService:IsReturning(Player)
	KawashiriService:RememberTalk(Player)
	for _, Tree in Missions do
		if Tree.IsActive(Player, Model) then
			return Tree
		end
	end

	-- He always answers someone who just came back or who he has work for.
	local Activity = if Model then Model:GetAttribute("RoutineActivity") :: string? else nil
	if Activity == FISHING and not IsReturning and not ShipwreckCleanup:CanAskForWork(Player)
		and Rolls:NextNumber() < SILENCE_CHANCE then
		return { CreateNode("Kawashiri is contemplating the ocean.", { { text = "..." } }) }
	end

	if ReputationService:GetReputation(Player) < DISHONORED_REPUTATION then
		return CreateDishonoredTalk()
	end

	if IsReturning and IsHonored(Player) and KawashiriService:HasAskedFavor(Player) and Rolls:NextNumber() < TAKEHIME_CHANCE then
		return CreateThanks()
	end

	local Openings = GetOpenings(Player, Activity, IsReturning)
	return CreateTalk(Openings[Rolls:NextInteger(1, #Openings)])
end

return {
	NPCNames = { NPC },
	DisplayName = NPC,
	KeepRoutineActivity = FISHING,
	BuildTree = BuildTree,
}
