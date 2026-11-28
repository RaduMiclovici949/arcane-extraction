--!strict
-- Squads (DESIGN §3 squad rule, §10 friends). [DEFAULT] values.

return table.freeze({
	MaxSize = 4,
	InviteSeconds = 30, -- an invite expires after this
	-- Later: SellBonus = 0.10 when the whole squad extracts together (DESIGN §10)
})
