--!strict
-- How many spell slots a player has: Config/Player.BaseSpellSlots, raised
-- by finished research with `unlocksSpellSlots` (Third / Fourth Circle).
-- Pure function over the saved Research.Done list, shared by server
-- (InventoryService decides) and client (display).

local Config = script.Parent.Parent.Config
local PlayerConfig = require(Config.Player)
local Research = require(Config.Research)

local SpellSlots = {}

function SpellSlots.unlocked(researchDone: { string }?): number
	local slots = PlayerConfig.BaseSpellSlots
	for _, researchId in (researchDone or {}) :: { string } do
		local def = Research.ById[researchId]
		if def and def.unlocksSpellSlots then
			slots = math.max(slots, def.unlocksSpellSlots)
		end
	end
	return math.min(slots, PlayerConfig.MaxSpellSlots)
end

return SpellSlots
