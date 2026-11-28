--!strict
-- Research recipes (DESIGN §8, §12 "Research needs valuables, not just gold").
-- Research runs in an Arcane Library, one at a time, in real time (also
-- while offline). Finishing it unlocks `unlocksItem` in the home shop.

export type ResearchDef = {
	id: string,
	displayName: string,
	minHouseTier: number,
	gold: number,
	valuables: { { templateId: string, count: number } }, -- taken from the stash when research starts
	seconds: number,
	unlocksItem: string, -- Config/Items id that becomes buyable in the home shop
}

local list: { ResearchDef } = {
	-- [DEFAULT] all numbers
	{
		id = "ArcaneMissile",
		displayName = "Arcane Missile",
		minHouseTier = 1,
		gold = 500,
		valuables = { { templateId = "Val_SilverChalice", count = 2 } },
		seconds = 10 * 60,
		unlocksItem = "Spell_ArcaneMissile",
	},
	{
		id = "Thunderbolt",
		displayName = "Thunderbolt",
		minHouseTier = 2,
		gold = 2000,
		valuables = { { templateId = "Val_AncientTome", count = 3 } },
		seconds = 30 * 60,
		unlocksItem = "Spell_Thunderbolt",
	},
}

local byId: { [string]: ResearchDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate research id {def.id}`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
