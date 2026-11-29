--!strict
-- Lore pages (UPDATE_0.2 §3.6): 20 pages of Hollowmere's story, found as
-- common loot ("Lore_<n>" items), turned into unlocks when you get home.
-- The collection book is in the Tavern; all 20 gives the Lorekeeper title.
-- [DEFAULT] placeholder story, written for Radu to replace.

export type Page = { title: string, text: string }

local Pages: { Page } = {
	{
		title = "The Founding",
		text = "Hollowmere was founded by six families who followed a falling star to the river bend.",
	},
	{
		title = "The Star Stone",
		text = "The star never burned out. They buried it under the chapel and built the village on its warmth.",
	},
	{
		title = "Mayor Aldous",
		text = "Mayor Aldous keeps a ledger nobody is allowed to read. The strongroom key never leaves his desk.",
	},
	{
		title = "The Crooked Inn",
		text = "The inn leans because the cellar under it was dug twice: once for ale, once for something else.",
	},
	{
		title = "Pip's Promise",
		text = "Pip the Fence says he only buys what the owners no longer need. The owners rarely agree.",
	},
	{
		title = "The Library Wardens",
		text = "The library's wardens were hired after a scholar read a page aloud and the bookshelves walked.",
	},
	{
		title = "Old Marta",
		text = "Old Marta lived in the swamp before there was a village. She says the village moved next to her.",
	},
	{
		title = "The Chapel Bell",
		text = "The chapel bell rings by itself whenever a thief turns Red. The priests call it a blessing.",
	},
	{ title = "The Crypt Candle", text = "One candle in the crypt never melts. Lift it, and the dead make room." },
	{
		title = "The Old Mill",
		text = "The mill stopped turning the night the smugglers found the river tunnel beneath it.",
	},
	{
		title = "Constable Post",
		text = "The constables wear arcane badges that hum near stolen goods. Most of them have learned to ignore it.",
	},
	{
		title = "Watchtower Hill",
		text = "From the watchtower you can see every roof in Hollowmere, and every roof can see you.",
	},
	{
		title = "The Bandit King",
		text = "The bandits in the western woods answer to a chief who once was the mayor's brother.",
	},
	{ title = "The Lord's Manor", text = "The lord on the hill pays his guards in silver and his hounds in thieves." },
	{
		title = "The Deep Mine",
		text = "The miners sealed the deep chamber after the golem woke up. The ore carts still roll at night.",
	},
	{
		title = "The Sewers",
		text = "Under Hollowmere runs a sewer older than the village, built by someone who expected visitors.",
	},
	{
		title = "The Fairy Jar",
		text = "A fairy in a jar is worth a fortune. Nobody asks the fairy what she thinks it is worth.",
	},
	{
		title = "Cursed Things",
		text = "Some treasures glow for everyone to see. They want to be found, and they want you to be found too.",
	},
	{
		title = "The Ghost Road",
		text = "Wizards who scout as ghosts leave no footprints, but the village dogs always know.",
	},
	{
		title = "The Star Returns",
		text = "On some nights a second star falls. The village holds its breath and every wizard flies toward it.",
	},
}

for _, page in Pages do
	table.freeze(page)
end

return table.freeze(Pages)
