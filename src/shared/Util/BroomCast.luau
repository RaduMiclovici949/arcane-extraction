--!strict
-- 0.46 M5.6: the limited set of spells castable while flying a broom.
-- Defensive / support kinds only (heals and buffs on yourself, shields,
-- light utility); offence needs your feet on the ground. Shared by the
-- server (SpellService enforces) and the client (hotbar hint, no request).
local BroomCast = {}

BroomCast.Kinds = table.freeze({ Self = true, Shield = true, Utility = true })

function BroomCast.allowed(spell: any): boolean
	return BroomCast.Kinds[spell.kind] == true
end

return table.freeze(BroomCast)
