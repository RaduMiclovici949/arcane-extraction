--!strict
-- Encodes the active spell loadout as a string so it can be replicated with a
-- Player attribute ("Loadout"). Empty slots are "". Example: "Fireball,".
-- Server writes it (PlayerStateService), client reads it (Hud, Spell, Input).

local PlayerConfig = require(script.Parent.Parent.Config.Player)

local Loadout = {}

function Loadout.encode(spellIds: { string }): string
	local parts = table.create(PlayerConfig.SpellSlots, "")
	for i = 1, PlayerConfig.SpellSlots do
		parts[i] = spellIds[i] or ""
	end
	return table.concat(parts, ",")
end

-- Always returns exactly SpellSlots entries ("" = empty slot).
function Loadout.decode(encoded: string?): { string }
	local result = table.create(PlayerConfig.SpellSlots, "")
	if encoded then
		local parts = string.split(encoded, ",")
		for i = 1, PlayerConfig.SpellSlots do
			result[i] = parts[i] or ""
		end
	end
	return result
end

-- The loadout a player has with nothing equipped (starter kit).
function Loadout.starter(): { string }
	local result = table.create(PlayerConfig.SpellSlots, "")
	for i, spellId in PlayerConfig.Starter.Spells do
		if i <= PlayerConfig.SpellSlots then
			result[i] = spellId
		end
	end
	return result
end

return Loadout
