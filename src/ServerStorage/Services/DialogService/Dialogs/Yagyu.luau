local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Training = Knit.GetService("YagyuTrainingService")

local Greetings = {
	"Leave your sword where it is for a moment. What brought you to my dojo?",
	"Last time you found your footing in a flurry. I wonder what you'll do when I leave you an opening.",
	"You've learned when to press and when to wait. There's one more thing I want you to see.",
}

local Lessons = {
	"We begin with Barrage. Shinkage-ryu is built around counterattacks. When your opponent expects you to wait, a sudden flurry can catch them off guard.",
	"This time you'll face my Shinkage Counter. If I settle into my guard and leave an opening, see if you can resist taking it.",
	"Floating Passage is the last lesson. It's the pinnacle of Shinkage-ryu.",
}

local Main = 1
local TrainingOffer = 2
local Style = 3
local History = 4
local Tuition = 5

local Back = { text = "Can I ask you something else?", nextDialog = Main }
local Farewell = { text = "I'll leave you to it." }

local function Turn(Text: string, Answers: { [number]: any }): { [string]: any }
	return { npcName = "Yagyu", npcText = Text, answers = Answers }
end

local function BuildTree(Player: Player, Teacher: Model?): { [number]: any }
	if not Teacher or not Training:CanTeach(Teacher) then
		if Teacher and Teacher:GetAttribute("RoutineActivity") == "Sleeping" then
			return { Turn("(Yagyu is asleep.)", { { text = "Let him sleep." } }) }
		end
		return { Turn("Come see me at the dojo when I am meditating or resting.", { Farewell }) }
	end

	local Lesson, Paid, RewardPending = Training:GetLesson(Player)
	local Greeting = if RewardPending then "About that last bout. I still owe you a lesson."
		else Greetings[Lesson] or "Sit for a moment. Tell me what you've noticed since our last bout."
	local LessonChoice = if RewardPending then "I'm ready to learn the technique."
		elseif not Paid then "Will you take me as a student?" elseif Lessons[Lesson] then "Let's talk about my next lesson."
		else "What should I practice now?"

	local Tree = {
		[Main] = Turn(Greeting, {
			{ text = LessonChoice, nextDialog = TrainingOffer },
			{ text = "What is Shinkage-ryu?", nextDialog = Style },
			{ text = "Who taught you to fight?", nextDialog = History },
			Farewell,
		}),
		[Style] = Turn("In Shinkage-ryu, you learn to notice what your opponent is waiting for. A pause can tell you more than a dozen swings.", {
			{ text = "Is that how you learned?", nextDialog = History }, Back,
		}),
		[History] = Turn("I spent years as a soldier before I began teaching. My master, Hidetsuna, taught me to read an opponent before making a move. He founded Shinkage-ryu.", {
			{ text = "What did he teach you?", nextDialog = Style }, Back,
		}),
		[Tuition] = Turn("The Tetsu pays for mats and my food. Pay it once, and you can come back as many times as you need.", {
			{ text = "Back to the lesson.", nextDialog = TrainingOffer }, Back,
		}),
	}

	if RewardPending then
		Tree[TrainingOffer] = Turn("You earned that technique. There should be room in your pack before we go over it.", {
			{ text = "Teach me the technique.", callback = function(Speaker: Player)
				Training:ClaimLesson(Speaker, Teacher)
			end },
			Back,
		})
	elseif Lessons[Lesson] then
		local Options = {
			{ text = if Paid then "I am ready to spar." else "Pay " .. Training:GetTuition(Player) .. " Tetsu and begin training.", callback = function(Speaker: Player)
				Training:StartLesson(Speaker, Teacher, Lesson)
			end },
		}
		if not Paid then
			table.insert(Options, { text = "What does the fee cover?", nextDialog = Tuition })
		end
		table.insert(Options, Back)
		local Offer = if Paid then Lessons[Lesson]
			else "I can teach you. It's " .. Training:GetTuition(Player) .. " Tetsu for all three lessons."
		Tree[TrainingOffer] = Turn(Offer, Options)
	else
		Tree[TrainingOffer] = Turn("You know how to use all three techniques now. From here on, you'll only get better by using them in real fights.", { Back })
	end

	return Tree
end

return {
	NPCNames = { "Yagyu" },
	DisplayName = "Yagyu",
	SetHumanoidDisplayName = true,
	BuildTree = BuildTree,
}
