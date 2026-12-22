-- What a village NPC says first when the player walks up, reacting to what the player did.
--
-- Deeds holds one list per kind of deed (Murder, Assault, Kick, DuelWon, DuelLost, Arrest, Rescue, Favor,
-- Gift, Apology); Repute greets the player by their standing in this village when no deed is fresh.
-- A line fits only an NPC whose Nature and Role are in its lists (a missing list fits anyone).
-- Witnessed true means the NPC saw the deed itself, false that it only heard of it, nil either.
--
-- Answers are the replies the player is offered to that very line, ids of Dialogue.Options (4 at most):
-- they must make sense right after it. With none, the line opens no subject and the talk goes on as usual.
--
-- Lines are the NPC's first bubble: short (90 characters at most) and reactive. They can use
-- {Victim} (who was killed, struck, kicked or bowed to), {Target} (who was helped or given a gift),
-- {Winner} and {Loser} for duels, {Culprit} for the robber of a Rescue, and {N}, {Headman}, {Priest}, {Doctor}, {Magistrate}, {Lender},
-- {Okami}, {Someone}, {Woman}, {Village} and {Sir}. Victims and targets may be women: use their name
-- or their pronouns ({Victim.He}, {Target.Him}, {Victim.HisCap}...), never a plain "he" or "him".
export type Line = {
	Text: string,
	Nature: { string }?,
	Role: { string }?,
	Witnessed: boolean?,
	Answers: { string },
}

export type Deeds = {
	Deeds: { [string]: { Line } },
	Repute: { [string]: { Line } },
}

local Guard = { "Guard" }
local Villager = { "Villager" }
local Shy = { "Coward", "Timid", "Meek" }
local Bold = { "Proud", "Brave" }

local Deeds: Deeds = {
	Deeds = {
		Murder = {
			{ Text = "I saw what you did to {Victim}. Please, {Sir}, I will not say a word.", Role = Villager, Witnessed = true, Answers = { "AnswerNoHarm", "ReactMurderHush", "AnswerMurderRegret", "ReactLetItGo" } },
			{ Text = "Stay back! I saw the blood! I saw {Victim} fall!", Nature = Shy, Witnessed = true, Answers = { "AnswerNoHarm", "ReactMurderHush", "ReactMurderDeserved", "ReactLetItGo" } },
			{ Text = "They say {Victim} died by your hand, {Sir}. Is it true?", Witnessed = false, Answers = { "ReactMurderDeny", "AnswerMurderAdmit", "AnswerSource", "ReactLetItGo" } },
			{ Text = "{Victim} had a family. Did you think of that before you drew?", Nature = Bold, Answers = { "AnswerMurderRegret", "ReactMurderDeserved", "ReactMurderDeny", "ReactLetItGo" } },
			{ Text = "Hold there. I witnessed the killing of {Victim}. You will answer for it.", Role = Guard, Witnessed = true, Answers = { "ReactMurderDeny", "ReactMurderDeserved", "AnswerMurderRegret", "ReactLetItGo" } },
			{ Text = "The Shinsengumi has your name for the death of {Victim}. Keep your hands where I see them.", Role = Guard, Witnessed = false, Answers = { "ReactMurderDeny", "AnswerSource", "AnswerMurderRegret", "ReactLetItGo" } },
			{ Text = "{Victim}'s blood is still on the ground, {Sir}. And on your sleeve.", Nature = { "Stoic" }, Witnessed = true, Answers = { "AnswerMurderRegret", "ReactMurderDeserved", "ReactMurderHush", "ReactLetItGo" } },
			{ Text = "Everyone whispers about {Victim}. And about you. I... I have nothing to sell you.", Nature = { "Gossip", "Meek" }, Witnessed = false, Answers = { "ReactMurderDeny", "AnswerNoHarm", "AnswerSource", "ReactLetItGo" } },
		},
		Assault = {
			{ Text = "I saw you strike {Victim}, {Sir}. What did {Victim} ever do?", Role = Villager, Witnessed = true, Answers = { "ReactAssaultProvoked", "ReactAssaultSorry", "AnswerMindYours", "ReactLetItGo" } },
			{ Text = "Please, no more hitting! I will do whatever you say!", Nature = Shy, Witnessed = true, Answers = { "AnswerNoHarm", "ReactAssaultSorry", "AnswerStayClear", "ReactLetItGo" } },
			{ Text = "They say you beat {Victim} in the street, {Sir}. I hope that is a lie.", Witnessed = false, Answers = { "ReactAssaultDeny", "ReactAssaultSorry", "AnswerSource", "ReactLetItGo" } },
			{ Text = "Raising your hand to {Victim}? Try that with me, {Sir}, and see.", Nature = Bold, Role = Villager, Answers = { "AnswerBackDown", "AnswerTempt", "ReactAssaultProvoked", "ReactLetItGo" } },
			{ Text = "I saw that blow on {Victim}. The Shinsengumi does not allow brawling here.", Role = Guard, Witnessed = true, Answers = { "ReactAssaultProvoked", "ReactAssaultSorry", "AnswerBehave", "ReactLetItGo" } },
			{ Text = "{Victim} came to the Shinsengumi bruised and named you. Explain yourself.", Role = Guard, Witnessed = false, Answers = { "ReactAssaultProvoked", "ReactAssaultSorry", "ReactAssaultDeny", "ReactLetItGo" } },
			{ Text = "Everyone is talking about {Victim}'s black eye, {Sir}. And whose fist it was.", Nature = { "Gossip" }, Witnessed = false, Answers = { "ReactAssaultDeny", "ReactAssaultProvoked", "AnswerSource", "ReactLetItGo" } },
		},
		Kick = {
			{ Text = "You kicked {Victim} like a dog, {Sir}. I saw it.", Role = Villager, Witnessed = true, Answers = { "ReactKickSorry", "ReactKickProud", "AnswerMindYours", "ReactLetItGo" } },
			{ Text = "Please, not me! I will keep out of your way, I swear!", Nature = Shy, Witnessed = true, Answers = { "AnswerNoHarm", "ReactKickSorry", "AnswerStayClear", "ReactLetItGo" } },
			{ Text = "They say you kicked {Victim}, {Sir}. Is that how swordsmen greet people?", Witnessed = false, Answers = { "ReactKickSorry", "ReactKickProud", "ReactKickSource", "ReactLetItGo" } },
			{ Text = "Kicking {Victim}? Has your mother never taught you manners, {Sir}?", Nature = Bold, Role = Villager, Answers = { "ReactKickSorry", "ReactKickProud", "AnswerMindYours", "ReactLetItGo" } },
			{ Text = "I saw you kick {Victim}. One more and you will be explaining it to the captain.", Role = Guard, Witnessed = true, Answers = { "ReactKickSorry", "ReactKickProud", "AnswerBehave", "ReactLetItGo" } },
			{ Text = "Word is you kicked {Victim}. The Shinsengumi is keeping an eye on you.", Role = Guard, Witnessed = false, Answers = { "ReactKickSorry", "ReactKickProud", "ReactKickSource", "ReactLetItGo" } },
			{ Text = "{Victim} is still limping, {Sir}. Everyone knows why.", Nature = { "Gossip", "Stoic" }, Witnessed = false, Answers = { "ReactKickSorry", "ReactKickProud", "AnswerMindYours", "ReactLetItGo" } },
		},
		DuelWon = {
			{ Text = "I saw you beat {Loser}, {Sir}! Such speed! I could not even follow it!", Witnessed = true, Answers = { "ReactDuelWonFair", "AnswerTraining", "AnswerTooKind", "ReactLetItGo" } },
			{ Text = "They say you bested {Loser} in a duel. The children talk of nothing else.", Witnessed = false, Answers = { "ReactDuelWonFair", "ReactDuelWonSource", "AnswerChildren", "ReactLetItGo" } },
			{ Text = "Please do not challenge me, {Sir}. I only hold a hoe, not a sword.", Nature = Shy, Role = Villager, Answers = { "AnswerNoChallenge", "AnswerHoe", "ReactDuelWonDare", "ReactLetItGo" } },
			{ Text = "You beat {Loser}. Fine. A sword wins a fight, not respect.", Nature = { "Proud" }, Answers = { "AnswerAgree", "AnswerNotRespect", "ReactDuelWonDare", "ReactLetItGo" } },
			{ Text = "A clean victory over {Loser}. The Shinsengumi has no complaint. Fight fairly, always.", Role = Guard, Witnessed = true, Answers = { "AnswerThanks", "AnswerAlwaysFair", "AnswerTraining", "ReactLetItGo" } },
			{ Text = "Word of your duel with {Loser} has reached the guardhouse. Well fought, I hear.", Role = Guard, Witnessed = false, Answers = { "AnswerThanks", "ReactDuelWonFair", "ReactDuelWonSource", "ReactLetItGo" } },
			{ Text = "{Loser} did not stand a chance, they say! Tell me how it went, {Sir}!", Nature = { "Gossip" }, Witnessed = false, Answers = { "AnswerDuelTell", "ReactDuelWonFair", "AnswerDuelNothing", "ReactLetItGo" } },
			{ Text = "Strength like yours could protect {Village}, {Sir}. Or ruin it.", Nature = { "Stoic", "Brave" }, Answers = { "AnswerProtect", "AnswerNeither", "AnswerRuin", "ReactLetItGo" } },
		},
		DuelLost = {
			{ Text = "I saw {Winner} beat you, {Sir}. Are you hurt? You should sit down.", Nature = { "Meek", "Timid" }, Witnessed = true, Answers = { "AnswerHurtFine", "AnswerHurtYes", "ReactDuelLostNext", "ReactLetItGo" } },
			{ Text = "They say {Winner} bested you, {Sir}. Even the best have bad days.", Witnessed = false, Answers = { "ReactDuelLostFair", "ReactDuelLostNext", "ReactDuelLostDeny", "ReactLetItGo" } },
			{ Text = "Not so fearsome after {Winner} put you down, are you?", Nature = Bold, Answers = { "ReactDuelLostFair", "ReactDuelLostNext", "AnswerTongue", "ReactLetItGo" } },
			{ Text = "Losing to {Winner} is no shame, {Sir}. Losing badly would be. You did not.", Nature = { "Stoic" }, Answers = { "AnswerThanks", "ReactDuelLostFair", "ReactDuelLostNext", "ReactLetItGo" } },
			{ Text = "You lost to {Winner} fairly. Take it with grace, and keep the peace.", Role = Guard, Answers = { "ReactDuelLostFair", "ReactDuelLostNext", "ReactDuelLostDeny", "ReactLetItGo" } },
			{ Text = "Everyone saw {Winner} beat you, {Sir}! Well, everyone heard of it.", Nature = { "Gossip" }, Witnessed = false, Answers = { "ReactDuelLostFair", "ReactDuelLostNext", "ReactDuelLostDeny", "ReactLetItGo" } },
			{ Text = "Shall I fetch {Doctor}, {Sir}? {Winner} hit you rather hard.", Role = Villager, Witnessed = true, Answers = { "AnswerHurtFine", "AnswerHurtYes", "ReactDuelLostNext", "ReactLetItGo" } },
		},
		Arrest = {
			{ Text = "I saw you bring that wretch to the Shinsengumi, {Sir}! Thank you!", Role = Villager, Witnessed = true, Answers = { "ReactArrestDuty", "ReactArrestProud", "AnswerTooKind", "ReactLetItGo" } },
			{ Text = "They say you caught a criminal, {Sir}. {Village} sleeps easier tonight.", Witnessed = false, Answers = { "ReactArrestDuty", "ReactArrestProud", "ReactArrestSource", "ReactLetItGo" } },
			{ Text = "You have strong arms, {Sir}. I am glad they are on our side.", Nature = Shy, Answers = { "AnswerOurSide", "ReactArrestDuty", "AnswerTooKind", "ReactLetItGo" } },
			{ Text = "Good work at the guardhouse. The Shinsengumi remembers those who help it.", Role = Guard, Answers = { "ReactArrestDuty", "AnswerThanks", "ReactArrestProud", "ReactLetItGo" } },
			{ Text = "Catching criminals is the Shinsengumi's work, {Sir}. But I will not complain.", Role = Guard, Nature = { "Proud" }, Answers = { "ReactArrestDuty", "AnswerLeaveIt", "AnswerTooSlow", "ReactLetItGo" } },
			{ Text = "Everyone saw you drag that one in! Who was it? Tell me everything!", Nature = { "Gossip" }, Answers = { "AnswerArrestTell", "ReactArrestDuty", "ReactArrestProud", "ReactLetItGo" } },
		},
		Rescue = {
			{ Text = "I saw what you did for {Victim}, {Sir}. You drew on a robber for one of us.", Role = Villager, Witnessed = true, Answers = { "ReactRescueDuty", "ReactRescueProud", "AnswerThanks", "ReactLetItGo" } },
			{ Text = "They say you saved {Victim} from {Culprit}, {Sir}. Is it true he begged?", Role = Villager, Witnessed = false, Answers = { "ReactRescueDuty", "ReactRescueProud", "AnswerThanks", "ReactLetItGo" } },
			{ Text = "You put down that robber before we could. The Shinsengumi thanks you. This once.", Role = Guard, Answers = { "ReactRescueDuty", "ReactRescueProud", "AnswerThanks", "ReactLetItGo" } },
			{ Text = "{Victim} tells everyone about it, {Sir}! In every telling the robber gets taller!", Nature = { "Gossip" }, Answers = { "ReactRescueDuty", "ReactRescueProud", "AnswerThanks", "ReactLetItGo" } },
			{ Text = "I walk home easier since you dealt with {Culprit}, {Sir}.", Nature = Shy, Role = Villager, Answers = { "ReactRescueDuty", "ReactRescueProud", "AnswerThanks", "ReactLetItGo" } },
		},
		Favor = {
			{ Text = "You helped {Target}, {Sir}. That was a good thing you did.", Witnessed = true, Answers = { "ReactFavorNothing", "AnswerTooKind", "ReactFavorRepaid", "ReactLetItGo" } },
			{ Text = "They say you helped {Target}, {Sir}. Not many swordsmen trouble themselves for us.", Witnessed = false, Answers = { "ReactFavorNothing", "ReactFavorSource", "ReactFavorRepaid", "ReactLetItGo" } },
			{ Text = "{Target} cannot stop talking about you, {Sir}. Did you truly do it for nothing?", Nature = { "Gossip" }, Answers = { "AnswerForNothing", "ReactFavorRepaid", "ReactLetItGo" } },
			{ Text = "Kindness to {Target}. Even the gods notice such things, {Sir}.", Nature = { "Meek", "Stoic" }, Answers = { "ReactFavorNothing", "AnswerGods", "ReactFavorRepaid", "ReactLetItGo" } },
			{ Text = "Helping {Target}? Hm. Perhaps you are not like the other swords on the road.", Nature = Bold, Answers = { "AnswerNotAlike", "ReactFavorNothing", "ReactFavorRepaid", "ReactLetItGo" } },
			{ Text = "The Shinsengumi heard how you helped {Target}. Good. Keep it so.", Role = Guard, Answers = { "ReactFavorNothing", "AnswerThanks", "ReactFavorRepaid", "ReactLetItGo" } },
			{ Text = "Oh, {Sir}! You helped {Target}! I hope you will think of me too, one day.", Nature = { "Timid", "Coward" }, Role = Villager, Answers = { "AnswerAskMe", "AnswerBusy", "ReactFavorNothing", "ReactLetItGo" } },
		},
		Gift = {
			{ Text = "I saw you give {Target} a gift, {Sir}. How generous.", Witnessed = true, Answers = { "ReactGiftKind", "AnswerTooKind", "ReactGiftPrice", "ReactLetItGo" } },
			{ Text = "They say you gave {Target} something fine, {Sir}. Lucky {Target}.", Witnessed = false, Answers = { "ReactGiftKind", "ReactGiftSource", "ReactGiftPrice", "ReactLetItGo" } },
			{ Text = "A gift for {Target}! Is there something the village should know, {Sir}?", Nature = { "Gossip" }, Answers = { "AnswerNoRomance", "AnswerSecret", "ReactGiftKind", "ReactLetItGo" } },
			{ Text = "A gift for {Target}? Gifts from swordsmen usually come with a price.", Nature = { "Proud" }, Answers = { "AnswerNoPrice", "ReactGiftPrice", "AnswerMindYours", "ReactLetItGo" } },
			{ Text = "Generous to {Target}, I hear. Be careful, {Sir}. Everyone will want one now.", Nature = { "Stoic", "Brave" }, Answers = { "AnswerLetThemAsk", "AnswerPurse", "ReactGiftKind", "ReactLetItGo" } },
			{ Text = "Gifts among the villagers are fine. Bribes to the Shinsengumi are not. Just so you know.", Role = Guard, Answers = { "AnswerNoBribe", "ReactGiftKind", "AnswerHowMuch", "ReactLetItGo" } },
			{ Text = "You gave {Target} a present? Oh, {Sir}, that is so kind!", Nature = Shy, Role = Villager, Answers = { "AnswerTooKind", "ReactGiftKind", "ReactGiftPrice", "ReactLetItGo" } },
		},
		Apology = {
			{ Text = "I saw you bow, {Sir}. It takes a big person to bow so low.", Witnessed = true, Answers = { "ReactApologyMeant", "AnswerThanks", "AnswerForced", "ReactLetItGo" } },
			{ Text = "They say you apologized, {Sir}. Good. A bow costs nothing and mends much.", Witnessed = false, Answers = { "ReactApologyMeant", "ReactApologyDeny", "ReactApologySource", "ReactLetItGo" } },
			{ Text = "Bowing is easy, {Sir}. Not doing it again is the hard part.", Nature = Bold, Answers = { "AnswerBehave", "ReactApologyMeant", "AnswerNoPromise", "ReactLetItGo" } },
			{ Text = "An apology, I hear. The Shinsengumi prefers that to drawn blades. Keep it that way.", Role = Guard, Answers = { "ReactApologyMeant", "AnswerBehave", "AnswerForced", "ReactLetItGo" } },
			{ Text = "You apologized! The whole village is talking, {Sir}! Even {Okami} was surprised!", Nature = { "Gossip" }, Answers = { "ReactApologyMeant", "ReactApologyDeny", "ReactApologySource", "ReactLetItGo" } },
			{ Text = "A swordsman who apologizes to a farmer... I never thought I would see it.", Nature = Shy, Role = Villager, Witnessed = true, Answers = { "AnswerSamePeople", "ReactApologyMeant", "AnswerForced", "ReactLetItGo" } },
			{ Text = "A bow is a beginning, {Sir}. Time will tell the rest.", Nature = { "Stoic" }, Answers = { "AnswerBehave", "ReactApologyMeant", "AnswerForced", "ReactLetItGo" } },
		},
	},

	Repute = {
		Revered = {
			{ Text = "{Sir}! Welcome back! Please, will you take some tea? It is an honor.", Role = Villager, Answers = { "AnswerTea", "AnswerNoTea", "AnswerTooKind" } },
			{ Text = "The whole village speaks well of you, {Sir}. My children want to be like you.", Role = Villager, Answers = { "ReactReveredHumble", "AnswerBeBetter", "ReactReveredProud" } },
			{ Text = "Ah, the protector of {Village}! You honor me by stopping, {Sir}.", Nature = { "Gossip", "Meek" }, Answers = { "ReactReveredHumble", "ReactReveredProud", "AnswerTooKind" } },
			{ Text = "{Sir}. Your deeds are known even at the castle, I am sure of it.", Nature = Bold, Answers = { "ReactReveredHumble", "ReactReveredProud", "ReactReveredSource" } },
			{ Text = "{Sir}. The Shinsengumi is glad you walk these roads.", Role = Guard, Answers = { "AnswerGladRoads", "ReactReveredHumble", "ReactReveredProud" } },
			{ Text = "Welcome, {Sir}. If ever you need anything, you have only to ask.", Nature = { "Stoic", "Timid" }, Answers = { "AnswerMightAsk", "AnswerNeedNothing", "AnswerTooKind" } },
		},
		Respected = {
			{ Text = "{GoodDay}, {Sir}. People here speak well of you.", Role = Villager, Answers = { "ReactRespectedHumble", "ReactRespectedProud", "ReactRespectedSource" } },
			{ Text = "Ah, {Sir}. How may I help you today?", Nature = { "Meek", "Stoic" }, Answers = {} },
			{ Text = "You are the one they talk about, {Sir}. Good things, mostly!", Nature = { "Gossip" }, Answers = { "AnswerMostly", "ReactRespectedHumble", "ReactRespectedSource" } },
			{ Text = "{Sir}. The Shinsengumi has heard good reports of you. Carry on.", Role = Guard, Answers = { "AnswerThanks", "ReactRespectedHumble", "ReactRespectedProud" } },
			{ Text = "Welcome back, {Sir}. Not many swords are welcome in {Village}. Yours is.", Nature = Bold, Answers = { "ReactRespectedHumble", "ReactRespectedProud", "AnswerThanks" } },
			{ Text = "Oh, {Sir}! {GoodDay}. I hope the village treats you well.", Nature = { "Timid", "Coward" }, Answers = { "AnswerTreatsWell", "AnswerCouldBetter" } },
		},
		Distrusted = {
			{ Text = "What do you want, {Sir}? I have work to do.", Role = Villager, Answers = {} },
			{ Text = "Oh. It is you, {Sir}. Please do not cause trouble here.", Nature = Shy, Answers = { "AnswerNoTrouble", "ReactDistrustedChance", "AnswerStayClear" } },
			{ Text = "I have heard things about you, {Sir}. Not good things.", Nature = { "Gossip" }, Answers = { "ReactDistrustedDeny", "ReactDistrustedChance", "AnswerSource" } },
			{ Text = "The Shinsengumi has its eye on you, {Sir}. Mind your conduct.", Role = Guard, Answers = { "AnswerNoTrouble", "ReactDistrustedChance", "AnswerWatchAll" } },
			{ Text = "Say what you came to say, {Sir}. Quickly.", Nature = Bold, Answers = {} },
			{ Text = "People do not trust you here, {Sir}. You would do well to change that.", Nature = { "Stoic" }, Answers = { "ReactDistrustedChance", "ReactDistrustedDeny", "ReactDistrustedProud" } },
		},
		Infamous = {
			{ Text = "Please, {Sir}! I have nothing! Take what you want, but spare me!", Nature = Shy, Answers = { "AnswerNoHarm", "ReactInfamousFear", "ReactInfamousChange" } },
			{ Text = "You! Stay away from me! Stay away from my family!", Role = Villager, Answers = { "AnswerNoHarm", "ReactInfamousFear", "ReactInfamousChange" } },
			{ Text = "Everyone knows what you are, {Sir}. Leave {Village} in peace.", Nature = Bold, Answers = { "ReactInfamousChange", "ReactInfamousDeny", "AnswerStay" } },
			{ Text = "Halt. You are known to the Shinsengumi. One wrong move and you will be taken.", Role = Guard, Answers = { "ReactInfamousDeny", "AnswerNoTrouble", "ReactInfamousFear" } },
			{ Text = "Oh no. Oh no. It is you. I did not see anything, I swear!", Nature = { "Gossip", "Timid" }, Answers = { "AnswerNoHarm", "ReactInfamousFear", "ReactInfamousChange" } },
			{ Text = "Your name is spoken in {Village} like a curse, {Sir}. What do you want?", Nature = { "Stoic" }, Answers = { "ReactInfamousDeny", "ReactInfamousChange", "ReactInfamousFear" } },
		},
	},
}

return Deeds
