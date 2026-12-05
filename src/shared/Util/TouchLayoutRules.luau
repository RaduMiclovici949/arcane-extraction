--!strict
-- 0.48 WP09 touch layout rules (flag Access048; PX06-12..15, 20, 63). Pure:
-- SettingsRules (server validation), TouchLayoutController (client) and
-- tests/Access048 share them. Data: Config/TouchLayout.
--
--   validEntry(id, entry)     one saved { X, Y, S } (known control, finite, in range)
--   validate(layout)          a whole layout from a request: all valid or refused
--   clean(stored)             a saved layout with every bad entry dropped (its
--                             control falls back to the default; nothing else lost)
--   mirror(layout)            left-handed preset: X -> 1 - X
--   legacy(prefs)             0.46 TouchCast* / TouchSwap* prefs as Cast / Swap entries
--   safeArea(view, insets)    the usable rect inside device insets
--   reserved(view, opts)      platform + HUD areas no control may cover
--   resolve(input)            pixel rects for every present control: safe bounds,
--                             no overlap, deterministic fallbacks; never errors
--   entryFor(rect, view, base, hand)  a placed rect back to a saved entry

local Config = require(script.Parent.Parent.Config.TouchLayout)

local TouchLayoutRules = {}

export type Entry = { X: number, Y: number, S: number? }
export type Layout = { [string]: Entry }
export type Rect = { x: number, y: number, w: number, h: number }
export type View = { w: number, h: number }
export type Source = "custom" | "legacy" | "default" | "fallback" | "moved" | "conflict"
export type Placed = { id: string, rect: Rect, scale: number, source: Source }
export type ResolveInput = {
	view: View,
	layout: Layout?,
	hand: string?, -- "Right" (default) | "Left"
	moveSide: string?, -- where Roblox's movement controls really are ("Left" default)
	hotbarSlots: number?,
	present: { string }, -- controls that exist on this device right now
	sizes: { [string]: { w: number, h: number } }?, -- measured base sizes (the bar)
	legacy: Layout?, -- from TouchLayoutRules.legacy(prefs)
}
export type Resolved = { placed: { [string]: Placed }, conflicts: { string }, reserved: { Rect } }

local function finite(n: unknown): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function round(n: number): number
	return math.floor(n * 1000 + 0.5) / 1000
end

-- One saved entry. Returns ok and the normalized entry ({ X, Y, S? } only).
function TouchLayoutRules.validEntry(id: unknown, entry: unknown): (boolean, Entry?)
	if type(id) ~= "string" or Config.Controls[id] == nil or type(entry) ~= "table" then
		return false, nil
	end
	local e = entry :: { [any]: any }
	local x, y, s = e.X, e.Y, e.S
	if not finite(x) or not finite(y) or x < 0 or x > 1 or y < 0 or y > 1 then
		return false, nil
	end
	if s ~= nil and (not finite(s) or s < Config.MinScale - 1e-9 or s > Config.MaxScale + 1e-9) then
		return false, nil
	end
	for key in e do
		if key ~= "X" and key ~= "Y" and key ~= "S" then
			return false, nil -- no extra fields are ever stored
		end
	end
	local out: Entry = { X = round(x :: number), Y = round(y :: number) }
	if s ~= nil and math.abs((s :: number) - 1) > 1e-9 then
		out.S = round(s :: number)
	end
	return true, out
end

-- A whole layout from a request: every entry valid, or the request is refused
-- (the saved layout stays as it was).
function TouchLayoutRules.validate(layout: unknown): (boolean, Layout?)
	if type(layout) ~= "table" then
		return false, nil
	end
	local out: Layout = {}
	local count = 0
	for id, entry in layout :: { [any]: any } do
		count += 1
		if count > Config.MaxEntries then
			return false, nil
		end
		local ok, normalized = TouchLayoutRules.validEntry(id, entry)
		if not ok then
			return false, nil
		end
		out[id :: string] = normalized :: Entry
	end
	return true, out
end

-- A saved layout, cleaned: a corrupt or unknown entry is dropped (that
-- control uses its default), every valid one is kept.
function TouchLayoutRules.clean(stored: unknown): Layout
	local out: Layout = {}
	if type(stored) ~= "table" then
		return out
	end
	local count = 0
	for id, entry in stored :: { [any]: any } do
		local ok, normalized = TouchLayoutRules.validEntry(id, entry)
		if ok and count < Config.MaxEntries then
			count += 1
			out[id :: string] = normalized :: Entry
		end
	end
	return out
end

-- Left-handed preset: the mirror image (applied at display time; saved
-- entries stay right-handed so the hand can change back and forth freely).
function TouchLayoutRules.mirror(layout: Layout): Layout
	local out: Layout = {}
	for id, entry in layout do
		out[id] = { X = round(1 - entry.X), Y = entry.Y, S = entry.S }
	end
	return out
end

-- 0.46 Cast / Swap prefs (screen fractions + px size) as entries, only when
-- the player changed them from the defaults.
function TouchLayoutRules.legacy(prefs: { [string]: any }, defaults: { [string]: any }): Layout
	local out: Layout = {}
	for id, keys in Config.Legacy do
		local x, y, size = prefs[keys.x], prefs[keys.y], prefs[keys.size]
		local changed = x ~= defaults[keys.x] or y ~= defaults[keys.y] or size ~= defaults[keys.size]
		if changed and finite(x) and finite(y) and finite(size) then
			local s = math.clamp((size :: number) / keys.default, Config.MinScale, Config.MaxScale)
			local ok, entry =
				TouchLayoutRules.validEntry(id, { X = math.clamp(x, 0, 1), Y = math.clamp(y, 0, 1), S = s })
			if ok then
				out[id] = entry :: Entry
			end
		end
	end
	return out
end

-- The usable rect inside the device insets (notch, home indicator, Roblox's
-- top bar). Negative or non-finite insets count as 0; never a negative size.
function TouchLayoutRules.safeArea(
	view: View,
	insets: { left: number, top: number, right: number, bottom: number }
): Rect
	local function inset(n: number): number
		return if finite(n) and n > 0 then n else 0
	end
	local left, top = inset(insets.left), inset(insets.top)
	local w = math.max(0, view.w - left - inset(insets.right))
	local h = math.max(0, view.h - top - inset(insets.bottom))
	return { x = left, y = top, w = w, h = h }
end

local function overlaps(a: Rect, b: Rect, gap: number): boolean
	return a.x < b.x + b.w + gap and b.x < a.x + a.w + gap and a.y < b.y + b.h + gap and b.y < a.y + a.h + gap
end
TouchLayoutRules.overlaps = overlaps

-- Areas no control may cover, in safe-area pixels.
function TouchLayoutRules.reserved(view: View, opts: { moveSide: string?, hotbarSlots: number? }?): { Rect }
	local o: { moveSide: string?, hotbarSlots: number? } = opts or {}
	local r = Config.Reserved
	local W, H = view.w, view.h
	local left = (o.moveSide or "Left") == "Left"
	local out: { Rect } = {}
	-- movement thumbstick area
	local mx = if left then r.Move.fx * W else W - (r.Move.fx + r.Move.fw) * W
	table.insert(out, { x = mx, y = r.Move.fy * H, w = r.Move.fw * W, h = r.Move.fh * H })
	-- jump button
	local jump = if math.min(W, H) <= r.SmallScreen then r.JumpSmall else r.JumpLarge
	local jx = if left then W - jump.right else jump.right - jump.size
	table.insert(out, { x = jx, y = H - jump.bottom, w = jump.size, h = jump.size })
	-- hotbar + vitals (bottom centre)
	local slots = math.clamp(o.hotbarSlots or 4, 1, 6)
	local half = math.max(r.HotbarMinHalf, (slots * 64 + (slots - 1) * 8) / 2)
	table.insert(out, { x = W / 2 - half, y = H - r.HotbarBottom, w = half * 2, h = r.HotbarBottom })
	-- compass (top centre)
	table.insert(out, { x = W / 2 - r.Compass.half, y = 0, w = r.Compass.half * 2, h = r.Compass.h })
	return out
end

local function mirrorAnchor(a: Config.Anchor): Config.Anchor
	return { ax = 1 - a.ax, ay = a.ay, px = 1 - a.px, py = a.py, ox = -a.ox, oy = a.oy }
end

local function anchorCentre(a: Config.Anchor, view: View, w: number, h: number): (number, number)
	return a.ax * view.w + a.ox - (a.px - 0.5) * w, a.ay * view.h + a.oy - (a.py - 0.5) * h
end

local function clampRect(cx: number, cy: number, w: number, h: number, view: View): Rect
	local m = Config.Margin
	local x = cx - w / 2
	local y = cy - h / 2
	x = if view.w - 2 * m >= w then math.clamp(x, m, view.w - m - w) else m
	y = if view.h - 2 * m >= h then math.clamp(y, m, view.h - m - h) else m
	return { x = x, y = y, w = w, h = h }
end

local function free(rect: Rect, taken: { Rect }): boolean
	for _, other in taken do
		if overlaps(rect, other, Config.Gap) then
			return false
		end
	end
	return true
end

-- Nearest free spot to (cx, cy) on the search grid, or nil.
local function search(cx: number, cy: number, w: number, h: number, view: View, taken: { Rect }): Rect?
	local m, step = Config.Margin, Config.SearchStep
	if view.w - 2 * m < w or view.h - 2 * m < h then
		return nil
	end
	local spots: { { x: number, y: number, d: number } } = {}
	local x = m
	while x <= view.w - m - w do
		local y = m
		while y <= view.h - m - h do
			local dx, dy = x + w / 2 - cx, y + h / 2 - cy
			table.insert(spots, { x = x, y = y, d = dx * dx + dy * dy })
			y += step
		end
		x += step
	end
	table.sort(spots, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		end
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.y < b.y
	end)
	for _, spot in spots do
		local rect = { x = spot.x, y = spot.y, w = w, h = h }
		if free(rect, taken) then
			return rect
		end
	end
	return nil
end

-- Every present control placed on this screen. Order: Config order (Cast
-- first). For each control: its saved entry (or the 0.46 legacy prefs), else
-- the default; a spot that leaves the safe area is clamped in; a spot that
-- covers a reserved area or an earlier control falls back to the default,
-- then to the nearest free spot, then to the nearest free spot at the
-- smallest size; only if nothing fits is it a conflict (placed anyway,
-- reported so the device friction hook can count it).
function TouchLayoutRules.resolve(input: ResolveInput): Resolved
	local view = input.view
	local left = input.hand == "Left"
	local layout = input.layout or {}
	local legacy = input.legacy or {}
	local reservedRects = TouchLayoutRules.reserved(view, {
		moveSide = input.moveSide or (if left then "Right" else "Left"),
		hotbarSlots = input.hotbarSlots,
	})
	local taken: { Rect } = table.clone(reservedRects)
	local ids = table.clone(input.present)
	table.sort(ids, function(a, b)
		local ca, cb = Config.Controls[a], Config.Controls[b]
		local oa, ob = if ca then ca.order else 999, if cb then cb.order else 999
		if oa ~= ob then
			return oa < ob
		end
		return a < b
	end)
	local placed: { [string]: Placed } = {}
	local conflicts: { string } = {}
	for _, id in ids do
		local control = Config.Controls[id]
		if control == nil then
			continue
		end
		local base = (input.sizes and input.sizes[id]) or { w = control.w, h = control.h }
		if base.w <= 0 or base.h <= 0 then
			continue
		end
		local saved = layout[id]
		local source: Source = "custom"
		if saved == nil and legacy[id] then
			saved, source = legacy[id], "legacy"
		end
		if saved and left then
			saved = { X = 1 - saved.X, Y = saved.Y, S = saved.S }
		end
		local large = math.min(view.w, view.h) > Config.Reserved.SmallScreen
		local defaultAnchor = if large and control.large then control.large else control.default
		if defaultAnchor and left then
			defaultAnchor = mirrorAnchor(defaultAnchor)
		end
		if saved == nil and defaultAnchor == nil then
			continue -- a bar action that was never detached: it stays in the bar
		end
		local scale = if saved and saved.S then saved.S else 1
		local minScale = math.max(Config.MinScale, Config.MinTarget / math.max(1, math.min(base.w, base.h)))
		if not control.bar then
			scale = math.max(scale, minScale)
		end
		local function sized(s: number): (number, number)
			return base.w * s, base.h * s
		end
		local w, h = sized(scale)
		local rect: Rect
		if saved then
			rect = clampRect(saved.X * view.w, saved.Y * view.h, w, h, view)
		else
			source = "default"
			local cx, cy = anchorCentre(defaultAnchor :: Config.Anchor, view, w, h)
			rect = clampRect(cx, cy, w, h, view)
		end
		if not free(rect, taken) and saved and defaultAnchor then
			local cx, cy = anchorCentre(defaultAnchor, view, w, h)
			local fallback = clampRect(cx, cy, w, h, view)
			if free(fallback, taken) then
				rect, source = fallback, "fallback"
			end
		end
		if not free(rect, taken) then
			local cx, cy = rect.x + w / 2, rect.y + h / 2
			local found = search(cx, cy, w, h, view, taken)
			if not found and not control.bar and scale > minScale then
				local sw, sh = sized(minScale)
				found = search(cx, cy, sw, sh, view, taken)
				if found then
					scale = minScale
				end
			end
			if found then
				rect, source = found, "moved"
			else
				source = "conflict"
				table.insert(conflicts, id)
			end
		end
		table.insert(taken, rect)
		placed[id] = { id = id, rect = rect, scale = scale, source = source }
	end
	return { placed = placed, conflicts = conflicts, reserved = reservedRects }
end

-- A control placed at `rect` (current hand) as the entry to save
-- (right-handed form).
function TouchLayoutRules.entryFor(rect: Rect, view: View, scale: number, hand: string?): Entry
	local x = if view.w > 0 then (rect.x + rect.w / 2) / view.w else 0.5
	local y = if view.h > 0 then (rect.y + rect.h / 2) / view.h else 0.5
	if hand == "Left" then
		x = 1 - x
	end
	local entry: Entry = { X = round(math.clamp(x, 0, 1)), Y = round(math.clamp(y, 0, 1)) }
	local s = math.clamp(scale, Config.MinScale, Config.MaxScale)
	if math.abs(s - 1) > 1e-9 then
		entry.S = round(s)
	end
	return entry
end

-- Mirrors one horizontal UDim position of a GuiObject across its parent
-- (left-handed preset for Roblox's own thumbstick / jump frames): the
-- element's left edge L becomes W_parent - L - W_element, whatever its
-- AnchorPoint `a`. Returns the new (scale, offset).
function TouchLayoutRules.mirrorX(
	posScale: number,
	posOffset: number,
	sizeScale: number,
	sizeOffset: number,
	anchorX: number
): (number, number)
	local k = 1 - 2 * anchorX
	return 1 - posScale - k * sizeScale, -posOffset - k * sizeOffset
end

-- Every rect pair that overlaps (tests / the editor's warning).
function TouchLayoutRules.overlapping(resolved: Resolved): { string }
	local out: { string } = {}
	local ids: { string } = {}
	for id in resolved.placed do
		table.insert(ids, id)
	end
	table.sort(ids)
	for i, a in ids do
		local ra = resolved.placed[a].rect
		for j = i + 1, #ids do
			local b = ids[j]
			if overlaps(ra, resolved.placed[b].rect, 0) then
				table.insert(out, `{a}/{b}`)
			end
		end
		for index, zone in resolved.reserved do
			if overlaps(ra, zone, 0) then
				table.insert(out, `{a}/reserved{index}`)
			end
		end
	end
	return out
end

return table.freeze(TouchLayoutRules)
