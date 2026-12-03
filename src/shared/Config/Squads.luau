--!strict
-- Squads (DESIGN §3 squad rule, §10 friends). [DEFAULT] values.

return table.freeze({
	MaxSize = 3, -- 0.46: approved A12 / M3.9 (the 0.2 build allowed 4)
	InviteSeconds = 30, -- an invite expires after this
	-- Later: SellBonus = 0.10 when the whole squad extracts together (DESIGN §10)
})
