-- The letters villagers ask the player to carry (NpcFavorService), always to someone who is really there:
-- the people of the story in workspace.NPCs. The player can read the letter on the way.
--
-- Ask is how the villager asks for it, Message what is written, and Reply what the recipient says when it
-- arrives. All are templates as in Favors, about the villager as {N}; Message and Reply have no {Sir}.
export type Letter = {
	Ask: { string },
	Message: string,
	Reply: string,
	-- Written by a guard; the others are written by villagers.
	Guard: boolean?,
}

export type Recipient = {
	-- The names its model may have in workspace.NPCs.
	Models: { string },
	Name: string,
	Gender: string,
	Letters: { Letter },
}

local Letters: { Recipient } = {
	{
		Models = { "Takehime", "Taki-hime", "Take-Hime" },
		Name = "Takehime",
		Gender = "Female",
		Letters = {
			{
				Ask = {
					"I have been coughing for nine days, {Sir}, and last night there was blood on the cloth.",
					"Takehime, the healer, lives {Direction} of here. I cannot walk that far. Would you take her this letter?",
				},
				Message = "Honored Takehime,\n\nI have been coughing for nine days, and last night there was blood. My family thinks it is only a cold, and I let them think so.\n\nPlease come to {Village} when you can. I have little to pay with, but I never forget a kindness.",
				Reply = "Blood, after nine days? I will pack my herbs and go to {N} today.",
			},
			{
				Ask = {
					"My daughter {N.Daughter} burns with fever, {Sir}, and nothing brings it down.",
					"Takehime would know what to do. Would you carry this letter to her, {Direction} of here?",
				},
				Message = "Honored Takehime,\n\nMy daughter {N.Daughter} has had a fever for three nights. She drinks, but keeps no food down, and calls for her grandmother, who is long dead.\n\nTell me which herbs to boil, or come yourself if you can. I will leave a lamp at the door.",
				Reply = "Three nights is too long for a child. {N} did well to write. I am on my way.",
			},
			{
				Guard = true,
				Ask = {
					"Two of our men were cut on night patrol, {Sir}. By morning the wounds had turned black.",
					"Take this to Takehime, the healer {Direction} of here. And keep it to yourself.",
				},
				Message = "Lady Takehime,\n\nTwo of my men were cut on the night road. The wounds are black at the edges and cold to the touch. The ones who did it did not bleed when we struck them.\n\nI have told the others it was bandits. Please come after dark, and speak of this to no one.",
				Reply = "Black at the edges, and cold... I have seen this before. I will go after dark.",
			},
		},
	},
	{
		Models = { "Yagyu" },
		Name = "Yagyu",
		Gender = "Male",
		Letters = {
			{
				Ask = {
					"My son {N.Son} talks of nothing but the sword, {Sir}. He chases the hens with a broom.",
					"Would you take this letter to master Yagyu? His dojo is {Direction} of here.",
				},
				Message = "Master Yagyu,\n\nMy son {N.Son} wants to learn the sword. He is stubborn and eats too much, but he rises before the sun and has never told me a lie.\n\nI cannot pay your fee all at once. Would you take him if he swept the dojo floors?",
				Reply = "A boy who rises before the sun can learn. Tell {N} the dojo floor is waiting.",
			},
			{
				Ask = {
					"A stranger at the teahouse was asking about master Yagyu, {Sir}. Where he sleeps, and when he is alone.",
					"He did not look like a student. Would you take this warning to the dojo, {Direction} of here?",
				},
				Message = "Master Yagyu,\n\nA man with a scar on his lip has been asking about you at the teahouse. He wanted to know where you sleep and when your students go home.\n\nHe paid with new coins and left his tea untouched. Bar your door, master.",
				Reply = "A scar on his lip? So he is still alive. Thank {N} for me. I will sleep lightly.",
			},
			{
				Guard = true,
				Ask = {
					"We lose men at night, {Sir}. What they learned in the barracks is not enough.",
					"Master Yagyu teaches {Direction} of here. Put this letter in his hands.",
				},
				Message = "Master Yagyu,\n\nMy men know how to strike, but not how to wait. On the night road, that gets them killed.\n\nCome and teach them your counter, even for a single morning. The Shinsengumi will not forget it.",
				Reply = "One morning will not save them. Ten might. Tell {N} I will come.",
			},
		},
	},
	{
		Models = { "Kotetsu" },
		Name = "Kotetsu",
		Gender = "Male",
		Letters = {
			{
				Ask = {
					"My father's sickle broke in the field, {Sir}, and the harvest will not wait.",
					"Kotetsu's forge is {Direction} of here. Would you take him this letter?",
				},
				Message = "Master Kotetsu,\n\nMy father's sickle broke at the neck. He used it for thirty years, and his father before him.\n\nPlease do not make a new one. Mend the old one, even if it costs more. I would not know how to tell him.",
				Reply = "Thirty years? Then it was a good sickle. Tell {N} I will mend it, not replace it.",
			},
			{
				Ask = {
					"I owe Kotetsu, the smith, an apology, {Sir}, and I am too ashamed to go myself.",
					"Would you give him this letter? His forge is {Direction} of here.",
				},
				Message = "Kotetsu,\n\nIt was I who told everyone your blades were brittle. It was a lie. I was drunk, and angry that you would not lower the price.\n\nI have told the whole teahouse the truth. I do not ask you to forgive me, only to know it.",
				Reply = "Hah! So it was {N}! Well, it takes courage to write that down. We are even.",
			},
			{
				Guard = true,
				Ask = {
					"Our blades chip against the things we meet at night, {Sir}.",
					"Only Kotetsu can forge what we need. Take him this letter. His forge is {Direction} of here.",
				},
				Message = "Kotetsu,\n\nSix of our swords came back chipped this month, and one came back without its owner.\n\nSteel alone is not enough for what walks the road at night. Make me one blade the way your teacher did, and name your price.",
				Reply = "I swore I would never forge that way again... Tell {N} I will think about it.",
			},
		},
	},
	{
		Models = { "Kawashiri" },
		Name = "Kawashiri",
		Gender = "Male",
		Letters = {
			{
				Ask = {
					"My brother's boat has sat on the shore since he drowned, {Sir}. I cannot bear to look at it.",
					"Kawashiri, the fisherman {Direction} of here, could use it. Would you take him this letter?",
				},
				Message = "Kawashiri,\n\nMy brother's boat is still on the shore. He always said you were the only man who knew the water better than he did.\n\nTake it. A boat should not lie on dry land. When the fish are running, say his name once for me.",
				Reply = "His boat... Tell {N} it will be on the water by morning, and I will say his name.",
			},
			{
				Ask = {
					"The teahouse wants fish for the whole festival, {Sir}, and our river is nearly empty.",
					"Kawashiri fishes {Direction} of here. Would you take him this letter?",
				},
				Message = "Kawashiri,\n\nThe festival is near, and our river gives nothing but mud. Could you send three baskets of whatever is biting?\n\nCome along with them if you can. The children still talk about the great fish you carried in on your back.",
				Reply = "Three baskets? Tell {N} I'll bring four, and the biggest one on my back again.",
			},
		},
	},
	{
		Models = { "Minokichi" },
		Name = "Minokichi",
		Gender = "Male",
		Letters = {
			{
				Ask = {
					"The post under the old bridge is rotten, {Sir}. One good flood and it is gone.",
					"Minokichi cuts the best timber there is, {Direction} of here. Would you take him this letter?",
				},
				Message = "Minokichi,\n\nThe post under the old bridge is rotten to the heart, and children cross it every morning.\n\nI need one straight cedar, as thick as a man. Choose it yourself. You told me once that a tree lets you know if it wants to be a bridge. I laughed then. I am not laughing now.",
				Reply = "I know the very tree. Tell {N} it has been waiting years to be a bridge.",
			},
			{
				Ask = {
					"My mother wants to watch the snow once more, {Sir}, but our house is too cold for her.",
					"Minokichi, the woodcutter, lives {Direction} of here. Would you take him this letter?",
				},
				Message = "Minokichi,\n\nMy mother will not see another spring. She only asks to sit by the open door and watch the snow without shivering.\n\nPlease send dry oak, as much as you can spare. I will pay a little each month, for as long as it takes.",
				Reply = "Dry oak, then, and plenty of it. Tell {N} to put the money away. I had a mother too.",
			},
		},
	},
	{
		Models = { "WarashibeChoja", "Warashibe Choja" },
		Name = "Warashibe Choja",
		Gender = "Male",
		Letters = {
			{
				Ask = {
					"I dug up something strange behind the house, {Sir}. It rings when the moon is out.",
					"Warashibe Choja, the merchant, buys such things. Would you take him this letter, {Direction} of here?",
				},
				Message = "Warashibe Choja,\n\nI dug up a small bronze bell with no clapper. It rings anyway, always when the moon is out, and the dog will not enter the house any more.\n\nCome and take it. I do not want money. I only want to sleep.",
				Reply = "A bell with no clapper that rings at night? Ho ho! Tell {N} not to touch it until I arrive!",
			},
			{
				Ask = {
					"Last winter I sold my mother's comb to Warashibe Choja, {Sir}, so that we could buy rice.",
					"Now I can buy it back. Would you take him this letter? His shop is {Direction} of here.",
				},
				Message = "Warashibe Choja,\n\nLast winter I sold you a red comb with a crane on it. You said it was worth little, and then you paid me double.\n\nI have saved the money now. If you still have it, please keep it for me until the new moon. It was my mother's.",
				Reply = "The red comb? I never put it up for sale. I had a feeling {N} would write.",
			},
		},
	},
}

return Letters
