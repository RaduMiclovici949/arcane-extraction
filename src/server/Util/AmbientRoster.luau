--!strict
-- Ambient townsfolk identities (0.4.2 W&S §NPCs: "Ambient pools cross
-- regional given names ... with local surnames ... Combine household,
-- profession (runner, tender, clerk, keeper), traits (careful, skeptical,
-- outgoing, reserved) and four schedule offsets. Seed per
-- region/household/version; persist assigned identity, avoiding collisions
-- with authored names. Example topic prompts are route conditions, shift
-- news, legal gatherings and public history. Use named NPC dialogue for
-- consequential lore."). Pure, unit-tested; TownsfolkService uses it.
--
-- The roster is a pure function of (region, version): the same region gets
-- the same people on every server and every visit, which is how the
-- identity persists (nothing to save). Bumping VERSION re-seeds.
-- A household is the surname family. Lines are Claude 0.46 small talk:
-- everyday and inconsequential, never lore or secrets.

local AmbientRoster = {}

AmbientRoster.VERSION = 1

local GIVEN = table.freeze({
	H = { "Hett", "Norr", "Ada", "Ced" },
	S = { "Nim", "Rua", "Etta", "Arr" },
	M = { "Tavi", "Galen", "Pella", "Linn" },
	A = { "Via", "Reva", "Sio", "Dara" },
})
local SURNAMES = table.freeze({
	H = { "Reed", "Vale", "Bramble", "Crust" },
	S = { "Keel", "Writ", "Gale", "Pane" },
	M = { "Fold", "Cairn", "Chalk", "Margin" },
	A = { "Moor", "Gleam", "Span", "Plate" },
})
AmbientRoster.Professions = table.freeze({ "runner", "tender", "clerk", "keeper" })
AmbientRoster.Traits = table.freeze({ "careful", "skeptical", "outgoing", "reserved" })
AmbientRoster.Offsets = table.freeze({ 0, 10, 20, 30 }) -- minutes added to the profession schedule
AmbientRoster.Topics = table.freeze({ "route", "shift", "legal", "history" })

local OPENERS = table.freeze({
	careful = "Mind your step.",
	skeptical = "Don't quote me.",
	outgoing = "Oh, hello there!",
	reserved = "Hm. Hello.",
})
local TOPIC_LINES = table.freeze({
	route = {
		"The low road floods after rain; take the high path.",
		"A cart lost a wheel by the bridge. Go around.",
		"Someone keeps moving the waystones. Count the turns yourself.",
	},
	shift = {
		"The Watch changed shifts early today.",
		"The market opens late; the scales are being checked.",
		"Half the clerks are out with a cold. Expect queues.",
	},
	legal = {
		"There's a public reading of new permits at noon.",
		"Licensed traders meet by the notice board after work.",
		"The Watch takes complaints at the post. In writing, mind.",
	},
	history = {
		"My grandmother says this square used to be a pond.",
		"The old sign over the inn has been repainted four times.",
		"These cobbles are older than the Watch. Older than the complaints, too.",
	},
})
local REACTIONS = table.freeze({
	careful = "Stay back! I'm calling the Watch!",
	skeptical = "I saw that. Everyone saw that.",
	outgoing = "Help! Thief!",
	reserved = "...!",
})

export type Identity = {
	name: string,
	given: string,
	household: string,
	profession: string,
	trait: string,
	offsetMinutes: number,
	topic: string,
	seed: number,
}

local function seedOf(regionId: string, version: number): number
	local h = 2166136261
	for i = 1, #regionId do
		h = bit32.bxor(h, string.byte(regionId, i))
		h = (h * 16777619) % 4294967296
	end
	return (h + version * 7919) % 2147483647
end

-- Every identity of the region, in roster order (up to 16 unique names,
-- minus any that an authored NPC already uses).
function AmbientRoster.roster(regionId: string, authoredNames: { [string]: boolean }?, version: number?): { Identity }
	local given = GIVEN[regionId] or GIVEN.H
	local surnames = SURNAMES[regionId] or SURNAMES.H
	local seed = seedOf(regionId, version or AmbientRoster.VERSION)
	local rng = Random.new(seed)
	local combos: { { string } } = {}
	for _, surname in surnames do
		for _, first in given do
			local name = `{first} {surname}`
			if not (authoredNames and authoredNames[name]) then
				table.insert(combos, { first, surname })
			end
		end
	end
	for i = #combos, 2, -1 do -- seeded shuffle
		local j = rng:NextInteger(1, i)
		combos[i], combos[j] = combos[j], combos[i]
	end
	local out: { Identity } = {}
	for index, combo in combos do
		table.insert(out, {
			name = `{combo[1]} {combo[2]}`,
			given = combo[1],
			household = `{combo[2]} household`,
			profession = AmbientRoster.Professions[rng:NextInteger(1, 4)],
			trait = AmbientRoster.Traits[rng:NextInteger(1, 4)],
			offsetMinutes = AmbientRoster.Offsets[rng:NextInteger(1, 4)],
			topic = AmbientRoster.Topics[(index - 1) % 4 + 1],
			seed = rng:NextInteger(1, 1000000),
		})
	end
	return out
end

-- The `n`-th ambient body of a region (bodies beyond the roster size are the
-- next generation of the same household: "the Younger").
function AmbientRoster.identity(roster: { Identity }, n: number): Identity
	local base = roster[(n - 1) % #roster + 1]
	if n <= #roster then
		return base
	end
	local younger = table.clone(base)
	younger.name = `{base.name} the Younger`
	return younger
end

-- A short exchange: the trait's opener and one line of the identity's topic.
function AmbientRoster.chat(identity: Identity, n: number): string
	local lines = TOPIC_LINES[identity.topic]
	local line = lines[(identity.seed + n - 1) % #lines + 1]
	return `{OPENERS[identity.trait]} {line}`
end

-- What they shout when a crime happens near them.
function AmbientRoster.reaction(identity: Identity): string
	return REACTIONS[identity.trait]
end

return table.freeze(AmbientRoster)
