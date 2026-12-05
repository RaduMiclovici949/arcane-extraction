--!strict
-- 0.48 final corrections: the readable name of a stat key (Config/GearStats
-- keys, Path / lineage stats, achievement counters). Every player-facing
-- surface that lists stats goes through here, so no raw key such as
-- "healBonus" ever reaches the screen. Names live in Config/Strings048/Ui
-- ("Ui.Stat.<key>", "Ui.Stat.Feat.<stat>"); a key with no entry falls back
-- to its words ("someNewStat" -> "Some new stat"), never the raw key.

local Text = require(script.Parent.Text)

local StatNames = {}

local function words(key: string): string
	local spaced = string.gsub(key, "(%l)(%u)", "%1 %2")
	spaced = string.lower(spaced)
	return (string.gsub(spaced, "^%l", string.upper))
end

local function lookup(textKey: string, key: string): string
	local text = Text.get(textKey)
	return if text ~= textKey then text else words(key)
end

-- "healBonus" -> "Spell healing".
function StatNames.label(key: string): string
	return lookup(`Ui.Stat.{key}`, key)
end

-- An achievement counter: "CleanExtractions" -> "clean extractions".
function StatNames.feat(stat: string): string
	local textKey = `Ui.Stat.Feat.{stat}`
	local text = Text.get(textKey)
	return if text ~= textKey then text else string.lower(words(stat))
end

-- "Spell healing: +12%".
function StatNames.line(key: string, value: string): string
	return Text.format("Ui.Stat.Line", { name = StatNames.label(key), value = value })
end

-- True when the key has an authored name (tests).
function StatNames.has(key: string): boolean
	return Text.get(`Ui.Stat.{key}`) ~= `Ui.Stat.{key}`
end

return StatNames
