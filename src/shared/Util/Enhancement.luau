--!strict
-- Equipment enhancement rules (Update 0.3 WP2, EQUIPMENT_BALANCE_v0.1 +
-- A04/A05). Pure; no service grants enhancements until the WP6 economy sets
-- materials and prices.
--
-- Levels +1..+5. Success chance per attempt 100/85/65/45/30 %; guaranteed
-- (pity) on attempt 1/3/4/5/6 for that level. A failure costs only the
-- inputs: the item keeps its level. The failure counter is per item
-- instance and per next level, travels with the item, and clears on success.
-- Effects: wand multiplier x (1 + 0.02 level); armor +1 HP buffer per plate
-- per level (base plates stay 25 HP, A04); trinket numeric secondaries
-- x (1 + 0.02 level) relative (A05). Bags, brooms, tomes: no enhancement.

local Enhancement = {}

Enhancement.MaxLevel = 5
Enhancement.SuccessChance = table.freeze({ 1.00, 0.85, 0.65, 0.45, 0.30 })
Enhancement.GuaranteedAttempt = table.freeze({ 1, 3, 4, 5, 6 })
Enhancement.Kinds = table.freeze({ Wand = true, Armor = true, Trinket = true })

export type State = { level: number, fails: number }

-- Outcome of one attempt. `roll` is in [0, 1) from the server's RNG.
-- Returns the new state and whether it succeeded. Invalid input = no change.
function Enhancement.attempt(state: State, roll: number): (State, boolean)
	local level = state.level
	if level >= Enhancement.MaxLevel or level < 0 or roll ~= roll then
		return state, false
	end
	local nextLevel = level + 1
	local attemptNumber = state.fails + 1
	local guaranteed = attemptNumber >= Enhancement.GuaranteedAttempt[nextLevel]
	if guaranteed or roll < Enhancement.SuccessChance[nextLevel] then
		return { level = nextLevel, fails = 0 }, true
	end
	return { level = level, fails = state.fails + 1 }, false
end

-- Cost of one attempt at `nextLevel` (candidate, pending the economy pass):
-- 100 x next level gold + next level Essence. Shared so the menu shows the
-- same price the server takes (EnhancementService).
function Enhancement.cost(nextLevel: number): (number, number)
	return 100 * nextLevel, nextLevel
end

-- Attempts left until `nextLevel` is guaranteed, after `fails` failures.
function Enhancement.attemptsToGuarantee(nextLevel: number, fails: number): number
	local at = Enhancement.GuaranteedAttempt[nextLevel]
	if not at then
		return 0
	end
	return math.max(1, at - fails)
end

-- Expected attempts to reach `nextLevel` from the level below (capped geometric).
function Enhancement.expectedAttempts(nextLevel: number): number
	local p = Enhancement.SuccessChance[nextLevel]
	local cap = Enhancement.GuaranteedAttempt[nextLevel]
	local expected, stillFailing = 0, 1
	for attempt = 1, cap do
		local succeedHere = if attempt == cap then stillFailing else stillFailing * p
		expected += attempt * succeedHere
		stillFailing -= succeedHere
	end
	return expected
end

function Enhancement.wandMultiplier(base: number, level: number): number
	return base * (1 + 0.02 * math.clamp(level, 0, Enhancement.MaxLevel))
end

function Enhancement.armorBuffer(plates: number, level: number): number
	return plates * math.clamp(level, 0, Enhancement.MaxLevel)
end

function Enhancement.trinketScale(level: number): number
	return 1 + 0.02 * math.clamp(level, 0, Enhancement.MaxLevel)
end

return Enhancement
