--!strict
-- 0.47 H02 property exhibition GDE.Exhibit.Property. Pure, unit-tested.
-- An owner opts in to the cross-server gallery list; a row carries fixed
-- facts only: the owner's id and display name, the neighborhood id, the
-- visit mode and the template ids of the Trophy Gallery displays. Never an
-- item UID (the items stay bound to their UID in the owner's stash: display
-- only), a position, a server id or any player-typed text.
-- A viewer sees a row only when the owner's visit rule would let them in
-- (Shared/Util/EstateRules.visitPreview), neither has blocked the other,
-- the viewer has not hidden it and fewer than ReportHide accounts have
-- reported it. Reports are fixed reason codes, one per reporter.

local Shared = game:GetService("ReplicatedStorage").Shared
local Social = require(Shared.Config.Social047)
local EstateRules = require(Shared.Util.EstateRules)

local ExhibitionRules = {}

export type Row = {
	userId: number,
	name: string,
	neighborhood: string,
	visits: string,
	displays: { string },
}

-- The fields a row may carry (a test pins that nothing else is published).
ExhibitionRules.Fields = table.freeze({ "userId", "name", "neighborhood", "visits", "displays" })

-- Why an owner can't open an exhibition (a Config/Strings key), or nil.
function ExhibitionRules.openProblem(houseTier: number, visits: string, displays: number): string?
	if houseTier <= 0 then
		return "Exhibition047.NeedHouse"
	elseif visits ~= "Public" and visits ~= "Friends" then
		return "Exhibition047.NeedVisits"
	elseif displays <= 0 then
		return "Exhibition047.NeedDisplays"
	end
	return nil
end

function ExhibitionRules.row(
	userId: number,
	name: string,
	neighborhood: string,
	visits: string,
	displays: { string }
): Row
	local list: { string } = {}
	for _, id in displays do
		if #list >= Social.Exhibition.MaxDisplays then
			break
		end
		table.insert(list, id)
	end
	table.sort(list)
	return { userId = userId, name = name, neighborhood = neighborhood, visits = visits, displays = list }
end

-- A stored value back to a well-formed row (anything else = nil).
function ExhibitionRules.read(value: any): Row?
	if
		type(value) ~= "table"
		or type(value.userId) ~= "number"
		or type(value.name) ~= "string"
		or type(value.neighborhood) ~= "string"
		or not EstateRules.validMode(value.visits)
		or type(value.displays) ~= "table"
	then
		return nil
	end
	local displays: { string } = {}
	for _, id in value.displays do
		if type(id) == "string" then
			table.insert(displays, id)
		end
	end
	return ExhibitionRules.row(value.userId, value.name, value.neighborhood, value.visits, displays)
end

export type Viewer = {
	userId: number,
	relation: EstateRules.Relation,
	blocked: boolean,
	hidden: { [number]: boolean },
	reports: number,
}

function ExhibitionRules.visible(row: Row, viewer: Viewer): boolean
	if viewer.blocked or viewer.hidden[row.userId] or viewer.reports >= Social.Exhibition.ReportHide then
		return false
	end
	if not EstateRules.validMode(row.visits) then
		return false
	end
	return EstateRules.visitPreview(row.visits :: EstateRules.VisitMode, viewer.relation, true).canEnter
end

function ExhibitionRules.validReason(reason: any): boolean
	return type(reason) == "string" and table.find(Social.Exhibition.ReportReasons, reason) ~= nil
end

-- Reports of one listing: { [reporter userId string] = at }. Adds one in
-- place (one per reporter), dropping expired ones. Returns the count.
function ExhibitionRules.report(reports: { [string]: number }, reporter: number, now: number): number
	for key, at in reports do
		if now - at > Social.Exhibition.ReportSeconds then
			reports[key] = nil
		end
	end
	reports[tostring(reporter)] = reports[tostring(reporter)] or now
	return ExhibitionRules.reportCount(reports, now)
end

function ExhibitionRules.reportCount(reports: any, now: number): number
	if type(reports) ~= "table" then
		return 0
	end
	local n = 0
	for _, at in reports do
		if type(at) == "number" and now - at <= Social.Exhibition.ReportSeconds then
			n += 1
		end
	end
	return n
end

return table.freeze(ExhibitionRules)
