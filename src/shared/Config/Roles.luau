--!strict
-- Roles chosen at the Tavern map board (DESIGN §5). [DEFAULT] values.
--
-- Police use an ISSUED loadout instead of their own gear, so they have
-- nothing to lose. They can only fight Red players, can't break in, loot or
-- sell, and earn bounties for taking Red players down.

export type Role = "Wizard" | "Police"

return table.freeze({
	Police = table.freeze({
		spells = table.freeze({ "Fireball", "FrostBolt" }), -- by slot
		plates = 2,
		maxShare = 0.25, -- at most this share of a server's players
		minSlots = 1, -- always room for at least this many police
		bountyBase = 100, -- gold per Red takedown
		bountyShare = 0.25, -- plus this share of what the Red player carried (item gold values + coins)
		killCreditSeconds = 10, -- the last police hit within this window gets the bounty
	}),
})
