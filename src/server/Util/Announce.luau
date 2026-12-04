--!strict
-- 0.46 M7.9: announcements of great finds, never with a location. Pure.
--   * local (this server): when found, Legendary and above; several in one
--     search collapse into one line.
--   * universe-wide: only Mythical / Divine, only after the run is extracted
--     and settled (the find is committed), one message per run, and at most
--     one per user every UniverseCooldown seconds (rate limit, collapsed).

--   * 0.47 C03 privacy: the finder's AnnounceFinds pref (Config/Settings)
--     decides the name: "Name" = display name, "Anonymous" = a fixed
--     "A wizard", "Off" = no announcement of their finds at all (`who`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Announce = {}

Announce.UniverseCooldown = 300 -- [DEFAULT] (0.46 autonomous design)
Announce.MaxNames = 3

-- The name to announce a finder by, from their AnnounceFinds pref (nil =
-- they opted out: announce nothing). Unknown values fall back to Anonymous.
function Announce.who(mode: unknown, displayName: string): string?
	if mode == "Off" then
		return nil
	elseif mode == "Name" or mode == nil then
		return displayName
	end
	return Text.get("Announce.AWizard")
end

local function rank(order: any, rarity: string): number
	return table.find(order, rarity) or 1
end

-- One line for several finds (nil = nothing to announce).
function Announce.line(who: string, finds: { { name: string, rarity: string } }, verb: string): string?
	if #finds == 0 then
		return nil
	end
	if #finds == 1 then
		return `{who} {verb} a {finds[1].rarity} {finds[1].name}!`
	end
	local names: { string } = {}
	for index, find in finds do
		if index > Announce.MaxNames then
			table.insert(names, `{#finds - Announce.MaxNames} more`)
			break
		end
		table.insert(names, find.name)
	end
	return `{who} {verb} {#finds} great finds: {table.concat(names, ", ")}!`
end

-- The finds at or above `minimum` (Rarity.Order ranks), best first.
function Announce.select(
	items: { { name: string, rarity: string } },
	order: any,
	minimum: string
): { { name: string, rarity: string } }
	local result = {}
	for _, item in items do
		if rank(order, item.rarity) >= rank(order, minimum) then
			table.insert(result, item)
		end
	end
	table.sort(result, function(a, b)
		return rank(order, a.rarity) > rank(order, b.rarity)
	end)
	return result
end

-- Universe message for a settled run (nil = none): extracted only, Mythical+,
-- and not within the cooldown of this user's last universe announcement.
function Announce.universe(
	outcome: string,
	who: string,
	items: { { name: string, rarity: string } },
	order: any,
	now: number,
	lastAt: number?
): string?
	if outcome ~= "Extracted" then
		return nil
	end
	if lastAt and now - lastAt < Announce.UniverseCooldown then
		return nil
	end
	return Announce.line(who, Announce.select(items, order, "Mythical"), "extracted")
end

return Announce
