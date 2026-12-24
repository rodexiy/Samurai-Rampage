local ServerStorage = game:GetService("ServerStorage")

local Dialogue = require(ServerStorage.Services.Services.NpcSocialService.Dialogue)

-- The letters villagers got and can't read (the VL_Letter scene of Scenes/VillageLife), by kind. The
-- player reads one for real, in the letter screen, and then tells the villager what it says, or not.
--
-- Message and Signature are templates about the villager as {N}, like any line. What each says has to
-- agree with what the player can answer in its node: the uncle who died in his sleep in the spring, the
-- forty Tetsu by the new moon, the shrine gate at dusk after three summers.
export type Letter = {
	Message: string,
	Signature: string,
	-- What the villager asks when the player puts the letter down.
	Asks: { string },
	When: Dialogue.Condition?,
}

local DeathAsks = { "Well? What does it say? Don't keep me waiting!", "...Well? Your face... is it bad?" }
local DebtAsks = { "Well? Read it out! All of it!", "What is it? Is it trouble? It's trouble, isn't it." }
local LoveAsks = { "Who's it from? Go on, go on!", "Why are you smiling like that? What does it say?" }

local FirstLove = "My dearest,\n\nI have started this letter eleven times and burned ten of them. You pass my door every morning, and every morning I sweep a step that is already clean.\n\nMeet me by the shrine gate at dusk. I've waited three summers. I can wait one more afternoon."
local SecondLove = "My dearest,\n\nDo you remember the night the lanterns blew out at the festival, and someone held your sleeve in the dark? It was me. I never found the courage to say so.\n\nI've waited three summers. Meet me by the shrine gate at dusk. If you do not come, I will understand, and never speak of it."

local ReceivedLetters: { [string]: { Letter } } = {
	Death = {
		{
			Message = "Dear cousin,\n\nI am sorry to send this by a stranger's hand. Uncle passed in the spring, when the plum blossoms fell. It was in his sleep, and the doctor says he did not suffer.\n\nHe spoke of you often, and of how badly you tied your sandals. We kept his pipe for you.",
			Signature = "Your cousin",
			Asks = DeathAsks,
		},
		{
			Message = "Dear cousin,\n\nThe snow kept the road closed, and then I could not find the words. Our uncle died in the spring. He went to bed after supper and did not wake. He did not suffer.\n\nHe is buried beside grandmother, under the persimmon tree. Come when you can. There is no hurry now.",
			Signature = "Your cousin",
			Asks = DeathAsks,
		},
	},
	Debt = {
		{
			Message = "To the house of {N},\n\nThe ten Tetsu lent to your family have not been returned. With the interest of these years, the debt now stands at forty Tetsu.\n\nPay it by the new moon. If you do not, my men will come for the field, and they will not come to talk.",
			Signature = "The lender of the post town",
			Asks = DebtAsks,
		},
		{
			Message = "Second notice.\n\nYou did not answer the first, so I will write plainly. Ten Tetsu were borrowed. Forty are owed. That is how interest works.\n\nI expect all of it by the new moon. After that, the field is mine, and whatever grows on it.",
			Signature = "The lender of the post town",
			Asks = DebtAsks,
		},
	},
	Love = {
		{ Message = FirstLove, Signature = "{Someone}", Asks = LoveAsks, When = { Gender = { "Female" } } },
		{ Message = SecondLove, Signature = "{Someone}", Asks = LoveAsks, When = { Gender = { "Female" } } },
		{ Message = FirstLove, Signature = "{Woman}", Asks = LoveAsks, When = { Gender = { "Male" } } },
		{ Message = SecondLove, Signature = "{Woman}", Asks = LoveAsks, When = { Gender = { "Male" } } },
	},
}

return ReceivedLetters
