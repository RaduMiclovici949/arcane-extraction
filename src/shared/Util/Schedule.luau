--!strict
-- Resolves an NPC schedule row at a world time (Update 0.3 WP4). Pure.
-- The row in effect is the last one at or before HH:MM; before the first
-- row of the day, yesterday's last row still applies (wraps midnight).

local Schedule = {}

export type Row = { at: string, activity: string, anchor: string, critical: boolean? }

function Schedule.at(rows: { Row }, hhmm: string): Row?
	if #rows == 0 then
		return nil
	end
	local current = rows[#rows]
	for _, row in rows do
		if row.at <= hhmm then
			current = row
		end
	end
	return current
end

return Schedule
