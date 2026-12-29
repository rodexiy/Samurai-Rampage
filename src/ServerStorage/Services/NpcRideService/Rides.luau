-- The rides villagers ask the player for (NpcFavorService, NpcRideService), always to someone who is really
-- there: the people of the story in workspace.NPCs.
--
-- Ask is how the villager asks for it, during a talk; {Sir} and {Direction} only work there. Way is what it
-- says about its errand while they travel, in order. Thanks is for the player, once it got off, and Talk is
-- what the two say once it is there. All are templates as in NpcFavorService/Favors.
--
-- Chats are what they talk about after that, while the host works: one is drawn, so none may depend on the
-- errand, on the hour or on what the host is doing. Whoever says them, {N} is always the villager.
export type Line = {
	-- Who says it: one of the two.
	Guest: string?,
	Host: string?,
	-- After this one the host goes back to work, still talking.
	Works: boolean?,
}

export type Ride = {
	Ask: { string },
	Way: { string },
	Thanks: string,
	Talk: { Line },
	-- Asked how it goes before it is done there, and how it went after that; {Sir} works in these.
	Busy: string,
	Done: string,
	-- For whoever takes it home, in order.
	Back: { string },
	-- Trades it makes no sense for.
	Except: { string }?,
}

export type Host = {
	-- The names its model may have in workspace.NPCs.
	Models: { string },
	Name: string,
	Gender: string,
	Rides: { Ride },
	Chats: { { Line } },
	-- What a visitor tells the player about the place, and about the host once it met them.
	Place: { string },
	About: { string },
}

local Rides = {}

Rides.Hosts = {
	{
		Models = { "Takehime", "Taki-hime", "Take-Hime" },
		Name = "Takehime",
		Gender = "Female",
		Rides = {
			{
				Ask = {
					"Forgive me, {Sir}... The whole street has been spinning since dawn, and my legs will not hold me.",
					"Takehime, the healer, lives {Direction} of here, and I would never get there alone. Would you take me to her?",
				},
				Way = {
					"Do not mind me if I go quiet. I am only keeping my breakfast where it belongs.",
					"My {N.SpouseWord} wanted to call the priest. I said the healer first. The priest can wait.",
					"They say her medicine tastes of mud. Today I would drink the whole river.",
				},
				Thanks = "We made it... I could kiss the ground, and I may yet fall on it. Thank you. Take this, for your trouble.",
				Talk = {
					{ Host = "Sit down, {N}, before you fall down. When did you last drink water? ...I thought so." },
					{ Guest = "This morning... No. Yesterday?" },
					{ Host = "And you came all this way under the sun. Drink this, slowly." },
					{ Guest = "It does taste of mud..." },
					{ Host = "That is how you know it works. Stay in the shade while I see to my herbs.", Works = true },
					{ Guest = "The street has stopped spinning. Now it only sways." },
					{ Host = "When it stands still, you may go home. Not before." },
				},
				Busy = "She says I can leave when the ground stops moving, {Sir}. It is still moving a little.",
				Done = "Water, {Sir}. All that, and what I needed was water. And that awful tea.",
				Back = {
					"The trees stay where they are now. It is a wonderful thing, a tree that stays.",
					"If my {N.SpouseWord} asks, it was something far worse than thirst.",
				},
			},
			{
				Ask = {
					"I cut my hand on a rusty nail, {Sir}, and now it is hot and will not close. The left hand, look. The left!",
					"People see the bandage and cross the street. Takehime will not. She lives {Direction} of here. Would you take me to her?",
				},
				Way = {
					"I showed it to a guard, to be safe. He looked into my eyes for a long time before he let me go.",
					"It throbs with every step. That means it is still mine, does it not?",
					"You did not ask which hand it was before you said yes. Not many would do that.",
				},
				Thanks = "You brought me all this way, and never once looked at my hand as if it would bite. Thank you.",
				Talk = {
					{ Host = "The left one, and only a fever in it. You can breathe, {N}. Come, I will clean it." },
					{ Guest = "Everyone looked at me as if I were about to grow horns." },
					{ Host = "Fear looks at the bandage. I look at the wound." },
					{ Guest = "Ow! ...Forgive me. It stings." },
					{ Host = "If it stings, the hand is alive. Hold the cloth tight while I go back to my herbs.", Works = true },
					{ Guest = "How long must I keep it covered?" },
					{ Host = "Five days. And tell people it was a nail before they ask." },
				},
				Busy = "She is still cleaning it. Do not look, {Sir}. I am not looking either.",
				Done = "Five days under the cloth, and it is mine to keep! It was only a nail, {Sir}. Only ever a nail.",
				Back = {
					"I am going to wave at everyone in the street. With the left one.",
					"If we pass a guard, slow down. I want to show off my bandage.",
				},
			},
			{
				Ask = {
					"A stranger on the forest road told me to listen more, {Sir}. I have not slept since. Six nights now.",
					"Takehime has herbs for sleep, {Direction} of here, but I will not walk that road alone again. Would you take me to her?",
				},
				Way = {
					"If you see someone standing among the trees, do not stop. Please.",
					"I tried to listen, the first night. There was only the roof. Then I could not stop hearing the roof.",
					"The guards say those people are mad, and to keep away from them. I did not know I was meant to run.",
				},
				Thanks = "I see her door. I think I could sleep right here on the road... Thank you. Truly. Take this.",
				Talk = {
					{ Host = "Six nights? Drink this and lie down, {N}. And when someone in the woods tells you to listen, walk faster." },
					{ Guest = "What did they want me to hear?" },
					{ Host = "I do not know. Nobody who stayed to find out has come to tell me." },
					{ Guest = "That does not help me sleep, Takehime." },
					{ Host = "The tea will. I will be working right here, so listen to me instead of the roof.", Works = true },
					{ Guest = "...Leaves. Only leaves. It is a good sound." },
					{ Host = "There. That is all you need to hear tonight." },
				},
				Busy = "The tea is not working yet, {Sir}. She says I ask too many questions for a tired person.",
				Done = "I closed my eyes for a moment, {Sir}, and there was nothing there. Nothing at all. It was wonderful.",
				Back = {
					"I can hear the road, and that is all I hear. Good.",
					"If I stop answering, do not worry. It only means that the tea works.",
				},
			},
		},
		Place = {
			"It smells of ten things at once in here, {Sir}, and I only know the mint.",
			"So many herbs, {Sir}. I asked what one of them was for, and she moved it out of my reach.",
		},
		About = {
			"She scolds like my mother, {Sir}, and her hands are just as careful.",
			"She knew what I had before I opened my mouth. It is a little frightening, {Sir}.",
		},
		Chats = {
			{
				{ Guest = "Is it true that you can smell a sickness?" },
				{ Host = "I can smell who has not washed. It is a good beginning." },
				{ Guest = "...I will stand over there." },
				{ Host = "Not you, {N}. The one before you." },
			},
			{
				{ Guest = "Do people come to you about the corrupted?" },
				{ Host = "They come with a sore arm and a great deal of fear. Most leave with only the sore arm." },
				{ Guest = "And the rest?" },
				{ Host = "For the rest, I call the guards. My herbs do nothing for that." },
			},
			{
				{ Guest = "Which of your herbs is the best one?" },
				{ Host = "The one that everybody takes for a weed." },
				{ Guest = "I pulled a whole basket of those last week!" },
				{ Host = "Next time, {N}, bring me the basket." },
			},
		},
	},
	{
		Models = { "Kawashiri" },
		Name = "Kawashiri",
		Gender = "Male",
		Rides = {
			{
				Ask = {
					"My father {N.Father} used to fish with Kawashiri, {Sir}. His knees will not take him to the sea any more.",
					"He sends me to say hello in his place, and to come back with a story. Would you take me there, {Direction} of here?",
				},
				Way = {
					"My father says Kawashiri once carried a fish home on his back, because it would not fit in the cart.",
					"Kaigan sells the fish and never talks about the sea. His father, they say, talks about nothing else.",
					"I have seen the sea twice in my life. Is it still that loud?",
				},
				Thanks = "Smell that? Salt! My father will ask me about every single wave. Thank you for bringing me. Here.",
				Talk = {
					{ Host = "You are {N.Father}'s, aren't you? The same ears! Sit down, {N}, and tell me how the old man is." },
					{ Guest = "His knees are bad, but his mouth is fine. He told me about the fish on your back." },
					{ Host = "On my back? It was that fish that carried me! He always tells it wrong." },
					{ Guest = "He asked me to bring home a new one." },
					{ Host = "Then listen while I work, and do not make it smaller when you tell it.", Works = true },
					{ Host = "One night with no moon, something pulled my boat against the wind until dawn." },
					{ Guest = "What was it?" },
					{ Host = "Tell him I never found out. The old fool will not sleep for a week!" },
				},
				Busy = "He has told me three stories, and the fish gets bigger in each one. I cannot leave before the end, {Sir}.",
				Done = "I have my story, {Sir}! My father will call it a lie, and then ask to hear it again.",
				Back = {
					"Something pulled his boat against the wind until dawn. Would you believe that? My father will.",
					"He asked about my father twice. Those two miss each other, and neither will say it.",
				},
			},
			{
				Except = { "fisherman" },
				Ask = {
					"I want to learn to fish, {Sir}. Do not laugh. The river is cheaper than the market.",
					"Kaigan told me to ask his father, Kawashiri, {Direction} of here. Would you take me to him?",
				},
				Way = {
					"I bought a hook yesterday. It is already stuck in my sleeve.",
					"Kaigan says his father has the patience of a stone. He is going to need it.",
					"Is it true that you have to stay quiet? Nobody told me that.",
				},
				Thanks = "Here already! If I catch anything, half of it is yours. If not, forget I said so. Thank you!",
				Talk = {
					{ Host = "Kaigan sent you? Ha! Then wash your hands, {N}. The fish can smell a beginner." },
					{ Guest = "Can they, really?" },
					{ Host = "And hear one. The first lesson is to sit down. The second is to stay there." },
					{ Guest = "Is that all?" },
					{ Host = "It took me ten years. Watch my hands, and keep yours away from the hooks.", Works = true },
					{ Guest = "There is already one in my sleeve..." },
					{ Host = "Then the first catch of the day is you, {N}!" },
				},
				Busy = "I am on the second lesson, {Sir}. It is sitting. So was the first.",
				Done = "I caught my own sleeve, {Sir}. He says that everyone starts somewhere.",
				Back = {
					"Sitting still is harder than it looks. I sneezed once, and he counted the fish that left.",
					"Tomorrow I will try the river. Please do not come and watch.",
				},
			},
		},
		Place = {
			"The sea never stops talking, {Sir}. No wonder he speaks so loudly.",
			"Everything here is salt, {Sir}. The ropes, the wind, even my lips.",
		},
		About = {
			"He lies about every fish and never about the sea. That is what I think, {Sir}.",
			"He shouts when he is happy, {Sir}. It took me a while to understand that.",
		},
		Chats = {
			{
				{ Guest = "Does Kaigan never come to help you?" },
				{ Host = "I catch them, he sells them. If we traded places, we would both go hungry." },
				{ Guest = "He speaks well of you, you know." },
				{ Host = "Does he? ...Say that again, but slower." },
			},
			{
				{ Guest = "Have you ever seen something in the water that was not a fish?" },
				{ Host = "Twice. Both times I said good evening and rowed home." },
				{ Guest = "You said good evening to it?" },
				{ Host = "If it eats me, it will not be because I was rude!" },
			},
			{
				{ Guest = "How do you know when the weather will turn?" },
				{ Host = "My knees. The left one is for rain, and the right one is for wind." },
				{ Guest = "And when they both hurt?" },
				{ Host = "Then it is not the weather, {N}. It is my age." },
			},
		},
	},
	{
		Models = { "Kotetsu" },
		Name = "Kotetsu",
		Gender = "Male",
		Rides = {
			{
				Ask = {
					"I heard something behind the house last night, {Sir}, so I dug up my grandfather's short sword.",
					"It is more rust than steel. Only Kotetsu could save it. Would you take me to his forge, {Direction} of here?",
				},
				Way = {
					"Something scratched at the shutters, twice. My {N.SpouseWord} says it was a cat. We have no cats any more.",
					"The guards say there are more of them every year. I believe the guards. They sleep less than I do.",
					"I do not want to fight anyone. I only want something by the door.",
				},
				Thanks = "I can hear the hammer from here! Tonight I will sleep, thanks to you. Please, take this.",
				Talk = {
					{ Host = "You call this rust, {N}? I call it neglect. Leave it with me." },
					{ Guest = "Can it be saved? It was my grandfather's." },
					{ Host = "The heart of it is still good. The rust only ate the skin." },
					{ Host = "Stand back from the sparks. We can talk while I work.", Works = true },
					{ Guest = "Will it stop whatever scratches at my shutters?" },
					{ Host = "Steel stops what bleeds. For the rest, keep the door shut and a light on." },
					{ Guest = "And if it was only a cat?" },
					{ Host = "Then no cat in Mibu ever met a better sword." },
				},
				Busy = "He is still working on it, {Sir}. I do not dare tell him to hurry. Look at that hammer.",
				Done = "It needs a few days, {Sir}, but he can save it. Until then I have a shut door, a lamp and his advice.",
				Back = {
					"There was a mark under the rust. My grandfather never told us that the sword had a name.",
					"If it turns out to be a cat after all, I am giving it a very good dinner.",
				},
			},
			{
				Ask = {
					"My son {N.Son} is leaving home, {Sir}, and I saved for two years to send him off with a good knife.",
					"Kotetsu wants to see who he is selling to. His forge is {Direction} of here. Would you take me to him?",
				},
				Way = {
					"{N.Son} says he will be back before the snow. I said the same to my own father.",
					"A good knife cuts bread, rope and fish. I hope it never has to cut anything else.",
					"He will ask what it is for. I have been practicing the answer all night.",
				},
				Thanks = "There is the smoke of the forge. I would have turned back at the first hill without you. Thank you.",
				Talk = {
					{ Host = "A knife for a boy leaving home? Come in, {N}. Tell me about his hands." },
					{ Guest = "Small, but they never shake. He ties knots that I cannot undo." },
					{ Host = "Then a short blade and a long handle. He will grow into it." },
					{ Host = "I will start now, while I can still picture those hands.", Works = true },
					{ Guest = "I had an answer ready for when you asked what the knife was for." },
					{ Host = "You told me about his hands before you asked the price. That was the answer." },
					{ Guest = "...Then I practiced all night for nothing." },
				},
				Busy = "He is asking me about the boy's hands again, {Sir}. I did not know there was so much to say about hands.",
				Done = "The handle will be a little too long, {Sir}. He wants {N.Son} to grow into it.",
				Back = {
					"I was going to hand it to him at the door. Now I think I will hide it in his bag.",
					"I saved for two years, and he nearly forgot to ask for the money.",
				},
			},
		},
		Place = {
			"Come closer to the fire, {Sir}. It is like a summer that somebody keeps in a box.",
			"I have started counting the blows, {Sir}. My heart is trying to keep up with them.",
		},
		About = {
			"He looks at your hands before he looks at your face, {Sir}. I hid mine.",
			"He says more to the iron than to me, {Sir}. I think that the iron listens better.",
		},
		Chats = {
			{
				{ Guest = "How do you know when the iron is ready?" },
				{ Host = "By the color. Like the sky just before the sun comes up." },
				{ Guest = "And if you miss it?" },
				{ Host = "I heat it again. Iron forgives. Customers do not." },
			},
			{
				{ Guest = "Do the guards bring you their swords?" },
				{ Host = "More every month. Chipped, bent, and once only the hilt." },
				{ Guest = "What does that to a sword?" },
				{ Host = "I asked, the first time. Now I only mend them." },
			},
			{
				{ Guest = "Does your arm never get tired?" },
				{ Host = "Every day. Then I look at what is left to do, and it gets over it." },
				{ Guest = "People say they can hear you from the road." },
				{ Host = "Good. The day they do not, somebody should come and look." },
			},
		},
	},
	{
		Models = { "Yagyu" },
		Name = "Yagyu",
		Gender = "Male",
		Rides = {
			{
				Ask = {
					"I was robbed twice this year, {Sir}, and both times I froze. I want to learn how not to.",
					"They say master Yagyu turns nobody away. His dojo is {Direction} of here. Would you take me, before I lose my nerve?",
				},
				Way = {
					"The first time they took my money. The second time I handed it over before they asked.",
					"Does it pass, the fear? ...No, do not answer. Just say yes.",
					"Some say Ittosai has the better sword. But Ittosai frightens me, and that is the whole problem.",
				},
				Thanks = "My knees are shaking, but I am here. That is more than I managed last time. Thank you.",
				Talk = {
					{ Host = "You were afraid, {N}, and you came all the same. That was the first lesson. Come in for the second." },
					{ Guest = "What is the second?" },
					{ Host = "Breathe out. You have been holding it since the gate." },
					{ Guest = "...Oh." },
					{ Host = "Good. Now stay, and watch. Stillness teaches as much as the sword.", Works = true },
					{ Guest = "And if I freeze again?" },
					{ Host = "Then freeze facing them. That is already half a stance." },
				},
				Busy = "I am learning to breathe, {Sir}. It seems that I was doing it wrong.",
				Done = "I froze again, {Sir}, but facing him this time. He says that it counts.",
				Back = {
					"Look, my knees are not shaking! ...Now they are, but only because you looked.",
					"If someone robs me now, they will find me standing. Frozen, perhaps, but standing.",
				},
			},
			{
				Ask = {
					"My son {N.Son} sweeps the floors at master Yagyu's dojo, {Sir}. He has not been home since the last moon.",
					"I made him rice cakes. They will not last, and neither will I. Would you take me there, {Direction} of here?",
				},
				Way = {
					"He wrote that they let him hold a wooden sword now. He underlined it three times.",
					"If I cry when I see him, tell him it was the dust on the road.",
					"You can smell them, can't you? Do not touch. I counted them.",
				},
				Thanks = "The dojo! It is bigger than he said. Thank you. Take this, and one rice cake. Only one.",
				Talk = {
					{ Host = "{N.Son} went for water. Sit, {N}. He talks about your rice cakes in his sleep." },
					{ Guest = "Is he eating? Is he any good?" },
					{ Host = "He eats for two. With the sword, he also falls for two." },
					{ Guest = "And you still let him stay?" },
					{ Host = "He gets up every time. That is the part I cannot teach. Wait for him here with me.", Works = true },
					{ Guest = "I counted the rice cakes, master. One of them is yours." },
					{ Host = "Then I will try not to talk about it in my sleep." },
				},
				Busy = "{N.Son} is not back with the water yet. I am not leaving before I see him, {Sir}.",
				Done = "He has grown, {Sir}! He bowed to me like a swordsman, and then he ate four rice cakes.",
				Back = {
					"It was the dust on the road. You know how much dust there is.",
					"His hands are hard now. I held one, and for a moment I did not know whose it was.",
				},
			},
		},
		Place = {
			"It is so quiet here, {Sir}. I can hear my own sandals, and they sound sorry.",
			"Nobody has raised their voice since I came, {Sir}. I keep waiting for it.",
		},
		About = {
			"He hardly moves, {Sir}, and still I would not try to walk past him.",
			"He never told me I was wrong, {Sir}. He only waited until I noticed.",
		},
		Chats = {
			{
				{ Guest = "Is it true that you turn nobody away?" },
				{ Host = "I did, once. He was never wrong, so he had nothing to learn here." },
				{ Guest = "What became of him?" },
				{ Host = "He opened a dojo of his own." },
			},
			{
				{ Guest = "Who is better, master, you or Ittosai?" },
				{ Host = "Ask Ittosai. He will say it is him, and he will be pleased." },
				{ Guest = "And what do you say?" },
				{ Host = "That one of us is pleased, and the other is at peace." },
			},
			{
				{ Guest = "How long does it take to be good with a sword?" },
				{ Host = "When you stop asking, you are close." },
				{ Guest = "And how long until I stop asking?" },
				{ Host = "...The broom is by the door, {N}." },
			},
		},
	},
	{
		Models = { "Minokichi" },
		Name = "Minokichi",
		Gender = "Male",
		Rides = {
			{
				Except = { "woodcutter" },
				Ask = {
					"The beam over our bed cracked last night, {Sir}. We all slept in the yard, under the cart.",
					"Minokichi cuts the best timber there is, and I have to choose the new one myself. Would you take me to him, {Direction} of here?",
				},
				Way = {
					"I measured it with my own arms. Four arms and a hand. Do not let me forget.",
					"My {N.SpouseWord} says the house is trying to tell us something. I say it is telling us it is old.",
					"I do not like these woods. People go in for mushrooms and come out talking about what lies beyond.",
				},
				Thanks = "Smell that? Fresh cedar. Four arms and a hand, four arms and a hand... Thank you! Here, before I forget.",
				Talk = {
					{ Host = "Four arms and a hand? Whose arms, {N}? ...Come here, let me measure them." },
					{ Guest = "They are the only ones I have!" },
					{ Host = "Short. Your new beam would have ended in the middle of the room." },
					{ Guest = "Can you make me one that reaches the wall?" },
					{ Host = "In three days. Now tell me about the rest of the roof, before I cut anything.", Works = true },
					{ Guest = "Three more nights under the cart..." },
					{ Host = "The cart is not going to fall on you. That is already an improvement." },
				},
				Busy = "We are still choosing the wood, {Sir}. He knocks on it and listens. I knock too, to be polite.",
				Done = "In three days I will have a beam, {Sir}. Four arms and a hand. His arms, this time.",
				Back = {
					"Three more nights under the cart. I am beginning to grow fond of the cart.",
					"That old beam held longer than I have been alive. I should have thanked it before it cracked.",
				},
			},
			{
				Except = { "woodcutter" },
				Ask = {
					"Minokichi lent me an axe for three days, {Sir}. That was two winters ago.",
					"I have to give it back, and I would rather not face him alone. Would you take me to him, {Direction} of here?",
				},
				Way = {
					"Do you think he remembers? He remembers every tree he ever cut. He remembers.",
					"It is a very good axe. That is why I kept forgetting.",
					"If he shouts, you may leave. If he goes quiet, please stay.",
				},
				Thanks = "There he is. He has another axe... That is good, is it not? Thank you. Wish me luck.",
				Talk = {
					{ Host = "My axe! Two winters, {N}! ...You sharpened it. Fine. Come and have some tea." },
					{ Guest = "You are not angry?" },
					{ Host = "The first winter, I was. By the second, I was curious." },
					{ Guest = "I cut my firewood with it. Then the whole street's." },
					{ Host = "Then it worked more than I did. Let me finish here, and we will have that tea.", Works = true },
					{ Guest = "I could help. I know that axe well by now." },
					{ Host = "Leave it where I can see it, {N}. That is help enough." },
				},
				Busy = "He wants to finish his work before the tea, {Sir}. I am not going to rush him.",
				Done = "Two winters I was afraid of that man, {Sir}, and all he wanted to know was whether I had sharpened it.",
				Back = {
					"I feel lighter without that axe. It was heavy in more ways than one.",
					"Do you know anyone who would lend me an axe? ...I am joking. Mostly.",
				},
			},
		},
		Place = {
			"Sawdust and birds, {Sir}. I could live here, if it were not for the woods.",
			"He remembers every stump here, {Sir}. I stopped asking after the ninth.",
		},
		About = {
			"He measures everything with his eyes, {Sir}. By now he must know how long my coffin should be.",
			"He looks angry, {Sir}, but that is only how his eyebrows grow.",
		},
		Chats = {
			{
				{ Guest = "Do you never get lost in these woods?" },
				{ Host = "I know every tree. If one is out of its place, I go home." },
				{ Guest = "Out of its place? Has that ever happened?" },
				{ Host = "Once. I went home." },
			},
			{
				{ Guest = "Is it true that you talk to the trees?" },
				{ Host = "I tell them what they are going to be. A door, a boat, a bridge." },
				{ Guest = "And what do they say?" },
				{ Host = "They fall. I take it as a yes." },
			},
			{
				{ Guest = "Do many strangers come through here?" },
				{ Host = "Some. They stand very still and ask me if I can hear it." },
				{ Guest = "Hear what?" },
				{ Host = "I never let them finish. I hit the tree harder." },
			},
		},
	},
} :: { Host }

-- There, but on a horse too fast to get off.
Rides.Near = {
	"It is right there! Slow down and I will get off.",
	"This is the place! You can stop the horse now.",
	"Whoa, whoa! We are here! Let me down!",
}

-- The player gets too far ahead.
Rides.Lagging = {
	"Wait! Not so fast!",
	"I am still back here!",
	"A little slower, please!",
}

-- The player left it behind.
Rides.Left = {
	"I cannot see them any more... I had better go home.",
	"Left on the road. I should have known.",
}

-- It has nothing left to do there.
Rides.Ready = {
	"I am all done here! Is anyone going back my way?",
	"Well, that is settled. Now there is only the long way home...",
	"All done! I would not say no to company on the way back.",
}

-- The villager leaves its host.
Rides.Goodbye = {
	"I have taken enough of your time. Thank you, for everything.",
	"It is time I started walking. Be well!",
	"I should go. They will be wondering about me at home.",
	"Next time, I will come only to visit. I promise.",
}

-- And the host answers.
Rides.Farewell = {
	"Go safely, {N}.",
	"Keep to the road, {N}, and come back when you want.",
}

-- Taken back, where it lives.
Rides.Home = {
	"Home! My own street never looked so good. Thank you.",
	"Here we are. Without you I would still be out there, counting stones. Thank you!",
	"I can find my door from here. Thank you. I owe you a cup of tea.",
}

-- Its host is in bed.
Rides.Asleep = {
	"Asleep... I will not be the one to wake them. I will rest here a little.",
	"Sound asleep. I will come back another day. At least I know the way now.",
}

return Rides
