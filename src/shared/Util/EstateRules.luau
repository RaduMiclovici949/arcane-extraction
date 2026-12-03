--!strict
-- Estate rules (0.46 WP11): themes (M8.6), visit permission previews and
-- visiting controls (QOL.62, CAT.nb.2), showcase + recommendations (M8.14,
-- CAT.nb.4), the property directory (FD42.40.b), the noticeboard and the
-- community activity (CAT.nb.1, WS.18) and the construction preview
-- (CAT.nb.3). Pure: EstateService / DecorService / PropertyService decide
-- with it, the Property Row and Community Hall windows preview with it.

local HouseThemes = require(script.Parent.Parent.Config.HouseThemes)
local Buildings = require(script.Parent.Parent.Config.Buildings)
local Community = require(script.Parent.Parent.Config.Community)

local EstateRules = {}

---------------------------------------------------------------------------
-- Themes (M8.6)
---------------------------------------------------------------------------

-- The theme worn in a slot ("" / unknown = the free one).
function EstateRules.themeOf(chosen: { [string]: string }?, slot: string): HouseThemes.Theme
	local id = chosen and chosen[slot]
	local theme = id and HouseThemes.ById[id]
	if theme and theme.slot == slot then
		return theme
	end
	return HouseThemes.ById[HouseThemes.Default[slot]]
end

-- Whether a player with these unlocks and level may use this theme.
function EstateRules.themeOwned(theme: HouseThemes.Theme, unlocks: { [string]: any }, level: number): boolean
	local source = theme.source
	if source.kind == "Free" then
		return true
	elseif source.kind == "Level" then
		return level >= (source.level or math.huge)
	end
	return unlocks[`Theme_{theme.id}`] == true
end

---------------------------------------------------------------------------
-- Visits (QOL.62, CAT.nb.2)
---------------------------------------------------------------------------

export type VisitMode = "Public" | "Friends" | "Private"
export type Relation = "Owner" | "Friend" | "Other"
export type VisitPreview = {
	mode: VisitMode,
	canEnter: boolean,
	reason: string?,
	can: { look: boolean, recommend: boolean, store: boolean, take: boolean, edit: boolean },
	lines: { string },
}

EstateRules.VisitModes = table.freeze({ "Public", "Friends", "Private" })

function EstateRules.validMode(mode: any): boolean
	return mode == "Public" or mode == "Friends" or mode == "Private"
end

-- What a visitor may do at this estate, shown BEFORE visiting (and to the
-- owner before granting a mode). Visitors never store, take or edit.
function EstateRules.visitPreview(mode: VisitMode, relation: Relation, ownerHere: boolean): VisitPreview
	local open = relation == "Owner" or mode == "Public" or (mode == "Friends" and relation == "Friend")
	local reason: string? = nil
	if not ownerHere then
		reason = "The owner isn't in this neighborhood server."
	elseif not open then
		reason = if mode == "Friends" then "Only the owner's friends may visit." else "This estate is private."
	end
	local canEnter = reason == nil
	local visitor = relation ~= "Owner"
	local lines = {
		`Visits: {mode}{if mode == "Friends" then " (owner's Roblox friends)" else ""}`,
		if canEnter then "You can enter and look around." else `You can't enter: {reason}`,
		if visitor then "You can recommend the estate (once a day)." else "Owners can't recommend themselves.",
		"Visitors never store, take or move anything.",
	}
	return {
		mode = mode,
		canEnter = canEnter,
		reason = reason,
		can = {
			look = canEnter,
			recommend = canEnter and visitor,
			store = not visitor,
			take = not visitor,
			edit = not visitor,
		},
		lines = lines,
	}
end

---------------------------------------------------------------------------
-- Recommendations (M8.14): fixed action, no text; once per owner per day
---------------------------------------------------------------------------

function EstateRules.day(now: number): number
	return math.floor(now / 86400)
end

function EstateRules.canRecommend(
	recommended: { [string]: number },
	ownerUserId: number,
	day: number,
	showcased: boolean,
	visitorIsOwner: boolean
): string?
	if visitorIsOwner then
		return "You can't recommend your own estate."
	end
	if not showcased then
		return "That estate isn't in the showcase."
	end
	if recommended[tostring(ownerUserId)] == day then
		return "You already recommended that estate today."
	end
	return nil
end

-- Drops remembered recommendations older than RecommendDays and keeps at
-- most RecommendMemory (newest). Mutates.
function EstateRules.pruneRecommended(recommended: { [string]: number }, day: number)
	local keys: { string } = {}
	for key, at in recommended do
		if type(at) ~= "number" or day - at >= Community.RecommendDays then
			recommended[key] = nil
		else
			table.insert(keys, key)
		end
	end
	if #keys > Community.RecommendMemory then
		table.sort(keys, function(a, b)
			return recommended[a] > recommended[b]
		end)
		for i = Community.RecommendMemory + 1, #keys do
			recommended[keys[i]] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Directory + showcase (FD42.40.b, CAT.nb.4)
---------------------------------------------------------------------------

export type DirectoryRow = {
	userId: number,
	name: string, -- Roblox display name (already filtered by Roblox)
	neighborhood: string,
	house: string,
	interior: string,
	exterior: string,
	recommends: number,
	pieces: number,
	businesses: number,
	visits: string,
	server: string, -- JobId of the server the estate is in
}

-- Rows matching a search (name, neighborhood, house or theme; plain text,
-- case-insensitive), most recommended first.
function EstateRules.filterDirectory(rows: { DirectoryRow }, query: string): { DirectoryRow }
	local needle = string.lower(query)
	local out: { DirectoryRow } = {}
	for _, row in rows do
		local hay =
			string.lower(table.concat({ row.name, row.neighborhood, row.house, row.interior, row.exterior }, " "))
		if needle == "" or string.find(hay, needle, 1, true) then
			table.insert(out, row)
		end
	end
	table.sort(out, function(a, b)
		if a.recommends ~= b.recommends then
			return a.recommends > b.recommends
		end
		return a.name < b.name
	end)
	return out
end

---------------------------------------------------------------------------
-- Noticeboard + community activity (CAT.nb.1, WS.18)
---------------------------------------------------------------------------

-- Fills a fixed template ({1}, {2}, {3}); unknown templates give nil.
function EstateRules.notice(kind: string, args: { string | number }): string?
	local template = Community.Notices[kind]
	if not template then
		return nil
	end
	return (
		string.gsub(template, "{(%d)}", function(n: string): string
			local value = args[tonumber(n) :: number]
			return if value ~= nil then tostring(value) else ""
		end)
	)
end

export type CommunityState = { Day: number, Count: number }

-- Hand-ins left today for this player.
function EstateRules.handInsLeft(state: CommunityState, activity: Community.Activity, day: number): number
	local used = if state.Day == day then state.Count else 0
	return math.max(0, activity.dailyCap - used)
end

-- Why a hand-in is refused (nil = allowed).
function EstateRules.handInBlocked(
	state: CommunityState,
	activity: Community.Activity,
	day: number,
	have: number
): string?
	if EstateRules.handInsLeft(state, activity, day) <= 0 then
		return `You've helped {activity.dailyCap} times today. Come back tomorrow.`
	end
	if have < activity.per then
		return `Needs {activity.per} {activity.material} (you have {have}).`
	end
	return nil
end

-- Records one hand-in (mutates); returns today's count.
function EstateRules.recordHandIn(state: CommunityState, day: number): number
	if state.Day ~= day then
		state.Day = day
		state.Count = 0
	end
	state.Count += 1
	return state.Count
end

---------------------------------------------------------------------------
-- Construction preview (CAT.nb.3)
---------------------------------------------------------------------------

export type ConstructionPreview = {
	id: string,
	displayName: string,
	cost: number,
	slotsUsed: number, -- after building
	slots: number,
	effect: string,
	refund: number, -- gold back if demolished later
	blocked: string?,
}

function EstateRules.constructionPreview(
	buildingId: string,
	houseTier: number,
	facilityTier: number,
	builtTypes: { string },
	slots: number,
	gold: number,
	retired: boolean
): ConstructionPreview?
	local def = Buildings.ById[buildingId]
	if not def then
		return nil
	end
	local cost = def.levels[1].cost
	local blocked: string? = nil
	if def.disabled or retired then
		blocked = "can't be built"
	elseif houseTier <= 0 then
		blocked = "buy a house first"
	elseif facilityTier < def.minHouseTier then
		blocked = `needs facility tier {def.minHouseTier}`
	elseif table.find(builtTypes, def.id) then
		blocked = "you already have one"
	elseif #builtTypes >= slots then
		blocked = "no free building slot"
	elseif gold < cost then
		blocked = `needs {cost} gold`
	end
	return {
		id = def.id,
		displayName = def.displayName,
		cost = cost,
		slotsUsed = math.min(#builtTypes + 1, math.max(slots, 1)),
		slots = slots,
		effect = def.description,
		refund = math.floor(cost * Buildings.DemolishRefund),
		blocked = blocked,
	}
end

return EstateRules
