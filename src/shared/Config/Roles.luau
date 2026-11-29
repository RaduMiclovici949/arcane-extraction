--!strict
-- Roles chosen at the Tavern map board (DESIGN §5). [DEFAULT] values.
--
-- Police use an ISSUED loadout instead of their own gear, so they have
-- nothing to lose. They can only fight Red players, can't break in, loot or
-- sell, and earn bounties for taking Red players down.

export type Role = "Wizard" | "Police"

return table.freeze({
	Police = table.freeze({
		-- By slot. Police always get all 4 slots (issued gear, no research needed);
		-- Bind and Siren Light exist only here (Config/Spells/Extra).
		spells = table.freeze({ "Fireball", "FrostBolt", "Bind", "SirenLight" }),
		plates = 2,
		maxShare = 0.25, -- at most this share of a server's players
		minSlots = 1, -- always room for at least this many police
		-- Bounty = this share of what the Red player carried: coins + the gold
		-- value of UNBOUND Valuables (what a merchant would pay). No flat part,
		-- and the share is below 1, so a victim always loses more than the
		-- officer gains: farming a friend for bounties can never make gold.
		bountyShare = 0.5,
		killCreditSeconds = 10, -- the last police hit within this window gets the bounty
	}),
})
