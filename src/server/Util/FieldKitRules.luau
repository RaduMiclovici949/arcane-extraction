--!strict
-- 0.47 E closure (OB-D-02): pure rules of the field kit's route marks and
-- site tools (Config/FieldKit047). No engine calls; unit-tested in
-- tests/ItemSeams047E.spec.luau. FieldKitService / SiteToolService run them.
--   Route marks: per owner, at most MarkCap live (placing one more drops the
--   oldest); a mark with expiresAt passes at that time, otherwise it lasts
--   until the run ends (clear). Only the owner's own marks are ever listed
--   by visibleTo; visibleFor adds the squad marks (chalk `squad`, bible
--   "owner/squad", OB-E-19) of the viewer's squadmates in the same run
--   (the caller passes them from SquadService:GetSquadmatesHere).
--   Site tools: each server session draws the fixtures' readings once
--   (one damaged seal; one orientation per anchor).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FieldKit = require(ReplicatedStorage.Shared.Config.FieldKit047)

local FieldKitRules = {}

export type Mark = { id: number, at: Vector3, expiresAt: number?, item: string, owner: number, squad: boolean }
export type Ledger = { seq: number, byOwner: { [number]: { Mark }? } }

function FieldKitRules.newLedger(): Ledger
	return { seq = 0, byOwner = {} }
end

local function finite(v: Vector3): boolean
	for _, n in { v.X, v.Y, v.Z } do
		if n ~= n or n == math.huge or n == -math.huge then
			return false
		end
	end
	return true
end

-- May a mark stand at `point` for a player standing at `from`?
function FieldKitRules.inReach(from: Vector3, point: Vector3): boolean
	if not finite(point) then
		return false
	end
	local flat = Vector3.new(point.X - from.X, 0, point.Z - from.Z).Magnitude
	return flat <= FieldKit.MarkRange and math.abs(point.Y - from.Y) <= FieldKit.MarkHeightSlack
end

-- anchorOnly chalk: is `point` close to one of the built site anchors?
function FieldKitRules.nearAnchor(point: Vector3, anchors: { Vector3 }): boolean
	for _, at in anchors do
		if Vector3.new(point.X - at.X, 0, point.Z - at.Z).Magnitude <= FieldKit.AnchorRadius then
			return true
		end
	end
	return false
end

-- Drops this owner's expired marks; true when something changed.
function FieldKitRules.prune(ledger: Ledger, owner: number, now: number): boolean
	local marks = ledger.byOwner[owner]
	if not marks then
		return false
	end
	local kept: { Mark } = {}
	for _, mark in marks do
		if mark.expiresAt == nil or mark.expiresAt > now then
			table.insert(kept, mark)
		end
	end
	local changed = #kept ~= #marks
	ledger.byOwner[owner] = if #kept > 0 then kept else nil
	return changed
end

-- Places a mark (duration 0 = until the run ends). Returns it.
function FieldKitRules.place(
	ledger: Ledger,
	owner: number,
	at: Vector3,
	now: number,
	duration: number,
	item: string,
	squad: boolean?,
	itemCap: number? -- 0.47 F: at most this many live marks of this chalk (bible marker_cap)
): Mark
	FieldKitRules.prune(ledger, owner, now)
	local marks = ledger.byOwner[owner] or {}
	ledger.byOwner[owner] = marks
	ledger.seq += 1
	local mark: Mark = {
		id = ledger.seq,
		at = at,
		expiresAt = if duration > 0 then now + duration else nil,
		item = item,
		owner = owner,
		squad = squad == true,
	}
	table.insert(marks, mark)
	if itemCap then
		local same = 0
		for i = #marks, 1, -1 do
			if marks[i].item == item then
				same += 1
				if same > itemCap then
					table.remove(marks, i) -- the oldest of this chalk gives way
				end
			end
		end
	end
	while #marks > FieldKit.MarkCap do
		table.remove(marks, 1) -- the oldest gives way
	end
	return mark
end

-- The run ended (or the owner left): every mark of this owner is gone.
function FieldKitRules.clear(ledger: Ledger, owner: number)
	ledger.byOwner[owner] = nil
end

-- The marks `viewer` owns (live ones), never another player's.
function FieldKitRules.visibleTo(ledger: Ledger, viewer: number, now: number): { Mark }
	local out: { Mark } = {}
	local marks: { Mark } = ledger.byOwner[viewer] or {}
	for _, mark in marks do
		if mark.expiresAt == nil or mark.expiresAt > now then
			table.insert(out, mark)
		end
	end
	return out
end

-- OB-E-19: everything `viewer` may see: their own marks, plus the squad
-- marks of `squadmates` (user ids of the viewer's squad in this run, from
-- SquadService). Owner-only marks of anyone else are never listed.
function FieldKitRules.visibleFor(ledger: Ledger, viewer: number, squadmates: { number }, now: number): { Mark }
	local out = FieldKitRules.visibleTo(ledger, viewer, now)
	for _, mate in squadmates do
		if mate ~= viewer then
			for _, mark in FieldKitRules.visibleTo(ledger, mate, now) do
				if mark.squad then
					table.insert(out, mark)
				end
			end
		end
	end
	return out
end

-- OB-E-19: who receives a new mark: its owner, plus the owner's squadmates
-- in this run when the chalk is a squad chalk; nobody else.
function FieldKitRules.recipients(owner: number, squad: boolean, squadmates: { number }): { number }
	local out = { owner }
	if squad then
		for _, mate in squadmates do
			if mate ~= owner and not table.find(out, mate) then
				table.insert(out, mate)
			end
		end
	end
	return out
end

-- A stable signature of a mark list (ids in order), to resend only changes.
function FieldKitRules.signature(marks: { Mark }): string
	local ids: { number } = {}
	for _, mark in marks do
		table.insert(ids, mark.id)
	end
	table.sort(ids)
	local parts: { string } = {}
	for _, id in ids do
		table.insert(parts, tostring(id))
	end
	return table.concat(parts, ",")
end

-- The readings of a site tool's fixtures for one server session (1-based
-- indexes into tool.readings). CargoSeal: exactly one damaged seal;
-- AnchorPlumb: any orientation per anchor.
function FieldKitRules.readings(tool: FieldKit.SiteTool, rng: Random): { number }
	local out: { number } = {}
	if tool.id == "CargoSeal" then
		local damaged = rng:NextInteger(1, tool.fixtures)
		for i = 1, tool.fixtures do
			out[i] = if i == damaged then 2 else 1
		end
	else
		for i = 1, tool.fixtures do
			out[i] = rng:NextInteger(1, #tool.readings)
		end
	end
	return out
end

-- Is this tool's survey done for a player who has read `read` (fixture
-- index -> true) given the session readings? CargoSeal: the damaged seal was
-- found; AnchorPlumb: every marked anchor was read.
function FieldKitRules.surveyDone(tool: FieldKit.SiteTool, readings: { number }, read: { [number]: boolean }): boolean
	if tool.id == "CargoSeal" then
		for i, value in readings do
			if value == 2 and read[i] then
				return true
			end
		end
		return false
	end
	for i = 1, tool.fixtures do
		if not read[i] then
			return false
		end
	end
	return true
end

-- Fixture positions inside the site room: spread along the room's long side.
function FieldKitRules.fixturePositions(roomAt: Vector3, roomSize: Vector3, count: number): { Vector3 }
	local out: { Vector3 } = {}
	local alongZ = roomSize.Z >= roomSize.X
	local length = if alongZ then roomSize.Z else roomSize.X
	for i = 1, count do
		local offset = (i / (count + 1) - 0.5) * length
		table.insert(out, roomAt + (if alongZ then Vector3.new(0, 1.25, offset) else Vector3.new(offset, 1.25, 0)))
	end
	return out
end

return FieldKitRules
