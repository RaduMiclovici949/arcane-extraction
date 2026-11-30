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
			{ kind = "World", detail = "pull the lever behind the grain sacks" },
			{ kind = "Spell", detail = "Telekinesis on the floor ring" },
		},
	},
	{
		id = "SEC.H.02",
		region = "H",
		displayName = "Chapel Bell Cipher",
		solutions = { { kind = "World", detail = "ring the three bells in the order on the lore page" } },
	},
}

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
