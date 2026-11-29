--!strict
-- Encodes the active spell loadout as a string so it can be replicated with a
-- Player attribute ("Loadout"). Empty slots are "". Example: "Fireball,".
-- Server writes it (PlayerStateService), client reads it (Hud, Spell, Input).

local PlayerConfig = require(script.Parent.Parent.Config.Player)

local Loadout = {}

function Loadout.encode(spellIds: { string }): string
	local parts = table.create(PlayerConfig.MaxSpellSlots, "")
	for i = 1, PlayerConfig.MaxSpellSlots do
		parts[i] = spellIds[i] or ""
	end
	return table.concat(parts, ",")
end

-- Always returns exactly MaxSpellSlots entries (locked slots are "" too) ("" = empty slot).
function Loadout.decode(encoded: string?): { string }
	local result = table.create(PlayerConfig.MaxSpellSlots, "")
	if encoded then
		local parts = string.split(encoded, ",")
		for i = 1, PlayerConfig.MaxSpellSlots do
			result[i] = parts[i] or ""
		end
	end
	return result
end

-- The loadout a player has with nothing equipped: every slot empty.
function Loadout.empty(): { string }
	return table.create(PlayerConfig.MaxSpellSlots, "")
end

return Loadout
