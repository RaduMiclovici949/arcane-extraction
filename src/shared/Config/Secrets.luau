--!strict
-- Secret registry (Update 0.3 WP4). Representative Hollowmere fixture; the
-- 20 major secrets of 0.4 are authored by Codex in this shape.
-- Rule (QA acceptance): every secret is solvable without a specific spell,
-- so each needs at least one solution of kind "World" (lever, key, path...).
-- Discoveries are recorded in the Atlas (WP7).

export type Solution = { kind: "World" | "Spell", detail: string }
export type Secret = { id: string, region: string, displayName: string, solutions: { Solution } }

local list: { Secret } = {
	{
		id = "SEC.H.01",
		region = "H",
		displayName = "The Miller's False Floor",
		solutions = {
			{ kind = "World", detail = "lift the loose plank at the Old Mill" },
		},
	},
	{
		id = "SEC.H.02",
		region = "H",
		displayName = "Chapel Bell Cipher",
		solutions = { { kind = "World", detail = "ring the three bells in the order on the lore page" } },
	},
}

-- 0.47 D03: the exploration secrets (Config/Exploration047). Each is solved
-- in the world (three ordered steps); the first step also has a spell route
-- (its district rite) where one exists.
local Exploration = require(script.Parent.Exploration047)
local rites: { [string]: boolean } = {}
for _, rite in Exploration.Rites do
	rites[rite.secret] = true
end
for _, secret in Exploration.Secrets do
	local solutions: { Solution } = {
		{ kind = "World", detail = "examine the marking, search the rooftop, open the compartment, in order" },
	}
	if rites[secret.id] then
		table.insert(solutions, { kind = "Spell", detail = "complete the district rite for the first step" })
	end
	table.insert(list, { id = secret.id, region = secret.region, displayName = secret.name, solutions = solutions })
end

local byId: { [string]: Secret } = {}
for _, secret in list do
	assert(not byId[secret.id], `Duplicate secret {secret.id}`)
	byId[secret.id] = table.freeze(secret)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
})
