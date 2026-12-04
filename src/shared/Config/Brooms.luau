--!strict
-- Brooms (DESIGN §6): permanent purchases, never lost, summoned anywhere in
-- maps. Faster per tier. You always fly your fastest owned broom.
-- New broom = new entry here.

export type BroomDef = {
	id: string,
	displayName: string,
	tier: number,
	speed: number, -- studs/second while flying (walking is Config/Player.BaseWalkSpeed)
	price: number, -- Tavern price in gold (0 = everyone owns it)
	color: Color3, -- placeholder visual
}

local list: { BroomDef } = {
	-- [DEFAULT] speeds and prices
	{
		id = "Broom_T1",
		displayName = "Twig Broom",
		tier = 1,
		speed = 40,
		price = 0,
		color = Color3.fromRGB(150, 110, 60),
	},
	{
		id = "Broom_T2",
		displayName = "Oak Broom",
		tier = 2,
		speed = 55,
		price = 1500,
		color = Color3.fromRGB(110, 75, 40),
	},
	{
		id = "Broom_T3",
		displayName = "Silverbirch Broom",
		tier = 3,
		speed = 70,
		price = 6000,
		color = Color3.fromRGB(210, 210, 220),
	},
	{
		id = "Broom_T4",
		displayName = "Comet Broom",
		tier = 4,
		speed = 90,
		price = 20000,
		color = Color3.fromRGB(120, 80, 220),
	},
}

local byId: { [string]: BroomDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate broom id {def.id}`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(list), -- in tier order
	ById = table.freeze(byId),
	Free = "Broom_T1", -- owned by everyone

	SummonCooldown = 1.5, -- seconds between summon/dismiss
	MaxAltitude = 160, -- studs above the map origin; flight stops climbing here
	VerticalSpeed = 0.6, -- climb/drop speed as a fraction of the broom's speed
	-- 0.47 E special loot (FA-0.47-05): broom ITEMS (Config/Items kind "Broom",
	-- flown while carried in the bag, BroomService). Base speed = this list's
	-- broom of the item's tier; its `broom` trait scales speed, turn,
	-- acceleration and landing. [DEFAULT] (0.47 autonomous design)
	ItemHandling = table.freeze({
		turnResponsiveness = 25, -- AlignOrientation responsiveness (owned brooms keep this)
		accelRate = 6, -- per second: how fast an item broom reaches its wanted velocity
		landingWindow = 8, -- seconds after a dismount in which a fall counts as a broom landing
	}),
})
